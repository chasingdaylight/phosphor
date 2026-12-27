//! The records of a compiled show (`.sf`). All numbers are big-endian. A
//! file is a header of 24 bytes, a record for each command, and 8 zero
//! bytes. A record begins with its length in bytes, a multiple of 8, the
//! start time and the number of the command.
const std = @import("std");
const codes = @import("../../constants/compiled_show.zig");

const Records = @This();

const most_command = @backingInt(codes.Command.initialize_memberships);

pub const Error = error{
    OutOfMemory,
    /// Shorter than a header and the zeros at the end.
    TooShort,
    WrongMagic,
};

list: []const []const u8,
/// The sizes and counts agree and every record follows the one before.
whole: bool,
/// Places where bytes had to be passed over.
gaps: usize = 0,

pub fn word(bytes: []const u8, at: usize) u32 {
    return if (at + 4 <= bytes.len) std.mem.readInt(u32, bytes[at..][0..4], .big) else 0;
}

pub fn float(bytes: []const u8, at: usize) f32 {
    return @bitCast(word(bytes, at));
}

/// The records point into `bytes`. Of a damaged file they are those that
/// can still be told apart.
pub fn read(arena: std.mem.Allocator, bytes: []const u8) Error!Records {
    if (bytes.len < codes.file.header_size + codes.file.trailer_size) return error.TooShort;
    if (word(bytes, 0) != codes.file.magic) return error.WrongMagic;
    var list: std.ArrayList([]const u8) = .empty;
    var gaps: usize = 0;
    var last: f32 = 0;
    var at: usize = codes.file.header_size;
    while (at + codes.size.least <= bytes.len) {
        if (recordAt(bytes, at, last)) |record| {
            try list.append(arena, record);
            last = float(record, codes.at.time);
            at += record.len;
            continue;
        }
        gaps += 1;
        at += 1;
        while (at + codes.size.least <= bytes.len and !(recordAt(bytes, at, last) != null and follows(bytes, at, last))) at += 1;
    }
    const whole = gaps == 0 and word(bytes, codes.file.size_at) == bytes.len and word(bytes, codes.file.count_at) == list.items.len and at + codes.file.trailer_size == bytes.len;
    return .{ .list = list.items, .whole = whole, .gaps = gaps };
}

/// The record that begins there, if one can.
fn recordAt(bytes: []const u8, at: usize, last: f32) ?[]const u8 {
    if (at + codes.size.least > bytes.len) return null;
    const rest = bytes[at..];
    const size = word(rest, codes.at.size);
    if (size < codes.size.least or size > codes.size.most or size % codes.size.multiple != 0 or size > rest.len) return null;
    const time = float(rest, codes.at.time);
    if (!(time >= last) or !std.math.isFinite(time)) return null;
    if (word(rest, codes.at.command) > most_command or word(rest, codes.at.zero) != 0) return null;
    return if (size == rest.len or isStart(rest[size..], time)) rest[0..size] else null;
}

/// Whether a record, or the zeros at the end, can begin there.
fn isStart(rest: []const u8, last: f32) bool {
    if (rest.len <= codes.file.trailer_size) return std.mem.allEqual(u8, rest, 0);
    if (rest.len < codes.size.least) return false;
    const size = word(rest, codes.at.size);
    return size >= codes.size.least and size <= codes.size.most and size % codes.size.multiple == 0 and
        float(rest, codes.at.time) >= last and word(rest, codes.at.command) <= most_command and word(rest, codes.at.zero) == 0;
}

/// After a gap one record alone is not trusted.
fn follows(bytes: []const u8, at: usize, last: f32) bool {
    const first = recordAt(bytes, at, last) orelse return false;
    const next = at + first.len;
    return next + codes.file.trailer_size >= bytes.len or recordAt(bytes, next, float(first, codes.at.time)) != null;
}
