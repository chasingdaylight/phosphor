//! The records of a compiled show (`.sf`). All numbers are big-endian. A file
//! is a header of 24 bytes, a record per command, and 8 zero bytes. A record
//! begins with its length in bytes (a multiple of 8), the start time, and the
//! command number.
const std = @import("std");
const compiled_show = @import("../../constants/compiled_show.zig");

const Records = @This();

const max_command = @backingInt(compiled_show.Command.initialize_memberships);

pub const Error = error{
    OutOfMemory,
    /// Shorter than a header and the zeros at the end.
    TooShort,
    WrongMagic,
};

list: []const []const u8,
/// The sizes and counts agree, and the records follow without gaps.
complete: bool,
/// Places where bytes had to be skipped.
gaps: usize = 0,

pub fn word(bytes: []const u8, at: usize) u32 {
    return if (at + 4 <= bytes.len) std.mem.readInt(u32, bytes[at..][0..4], .big) else 0;
}

pub fn float(bytes: []const u8, at: usize) f32 {
    return @bitCast(word(bytes, at));
}

/// The records point into `bytes`. From a damaged file, returns those that
/// can still be told apart.
pub fn read(arena: std.mem.Allocator, bytes: []const u8) Error!Records {
    if (bytes.len < compiled_show.file.header_size + compiled_show.file.trailer_size) return error.TooShort;
    if (word(bytes, 0) != compiled_show.file.magic) return error.WrongMagic;
    var list: std.ArrayList([]const u8) = .empty;
    var gaps: usize = 0;
    var last: f32 = 0;
    var at: usize = compiled_show.file.header_size;
    while (at + compiled_show.size.min <= bytes.len) {
        if (recordAt(bytes, at, last)) |record| {
            try list.append(arena, record);
            last = float(record, compiled_show.at.time);
            at += record.len;
            continue;
        }
        gaps += 1;
        at += 1;
        while (at + compiled_show.size.min <= bytes.len and !(recordAt(bytes, at, last) != null and follows(bytes, at, last))) at += 1;
    }
    const complete = gaps == 0 and word(bytes, compiled_show.file.size_at) == bytes.len and word(bytes, compiled_show.file.count_at) == list.items.len and at + compiled_show.file.trailer_size == bytes.len;
    return .{ .list = list.items, .complete = complete, .gaps = gaps };
}

/// The record that begins at `at`, if one can.
fn recordAt(bytes: []const u8, at: usize, last: f32) ?[]const u8 {
    if (at + compiled_show.size.min > bytes.len) return null;
    const rest = bytes[at..];
    const size = word(rest, compiled_show.at.size);
    if (size < compiled_show.size.min or size > compiled_show.size.max or size % compiled_show.size.multiple != 0 or size > rest.len) return null;
    const time = float(rest, compiled_show.at.time);
    if (!(time >= last) or !std.math.isFinite(time)) return null;
    if (word(rest, compiled_show.at.command) > max_command or word(rest, compiled_show.at.zero) != 0) return null;
    return if (size == rest.len or isStart(rest[size..], time)) rest[0..size] else null;
}

/// Whether a record, or the zeros at the end, can begin there.
fn isStart(rest: []const u8, last: f32) bool {
    if (rest.len <= compiled_show.file.trailer_size) return std.mem.allEqual(u8, rest, 0);
    if (rest.len < compiled_show.size.min) return false;
    const size = word(rest, compiled_show.at.size);
    return size >= compiled_show.size.min and size <= compiled_show.size.max and size % compiled_show.size.multiple == 0 and
        float(rest, compiled_show.at.time) >= last and word(rest, compiled_show.at.command) <= max_command and word(rest, compiled_show.at.zero) == 0;
}

/// After a gap, a single record is not trusted.
fn follows(bytes: []const u8, at: usize, last: f32) bool {
    const first = recordAt(bytes, at, last) orelse return false;
    const next = at + first.len;
    return next + compiled_show.file.trailer_size >= bytes.len or recordAt(bytes, next, float(first, compiled_show.at.time)) != null;
}
