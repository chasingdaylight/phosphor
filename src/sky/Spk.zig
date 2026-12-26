//! A binary SPICE kernel of positions (SPK), such as JPL's DE405:
//! NAIF's DAF format with segments of Chebyshev polynomials (types 2
//! and 3), which is what the planets and their moons come in. Only
//! what is asked for is read from the file.
const std = @import("std");
const vec = @import("../render/vec.zig");

const Spk = @This();

pub const Error = error{ NotAKernel, UnknownNumberFormat, DamagedKernel, KernelNotRead, OutOfMemory };

const record_bytes = 1024;
/// Words of eight bytes in a segment's record; more than any has.
const max_record = 512;

pub const Segment = struct {
    target: i32,
    center: i32,
    /// 1 is the equator of J2000, 17 its ecliptic.
    frame: i32,
    kind: i32,
    /// Seconds from J2000.
    start: f64,
    end: f64,
    /// Of its first and last words, from 0.
    first: u64,
    last: u64,
    // The directory at its end, for the kinds that are read.
    from: f64 = 0,
    span: f64 = 0,
    words: u32 = 0,
    count: u32 = 0,
    /// The record in `held`.
    at: ?u32 = null,
    held: []f64 = &.{},

    pub fn readable(segment: *const Segment) bool {
        return (segment.kind == 2 or segment.kind == 3) and (segment.frame == 1 or segment.frame == 17);
    }

    pub fn covers(segment: *const Segment, seconds: f64) bool {
        return seconds >= segment.start and seconds <= segment.end;
    }
};

io: std.Io,
file: std.Io.File,
endian: std.lang.Endian,
segments: []Segment,

/// Whether the file's first bytes are those of a binary SPK.
pub fn is(head: []const u8) bool {
    return std.mem.startsWith(u8, head, "DAF/SPK") or std.mem.startsWith(u8, head, "NAIF/DAF");
}

/// Everything the kernel keeps in memory lives in `arena`.
pub fn open(arena: std.mem.Allocator, io: std.Io, path: []const u8) Error!Spk {
    const file = std.Io.Dir.cwd().openFile(io, path, .{}) catch return error.KernelNotRead;
    errdefer file.close(io);
    var spk: Spk = .{ .io = io, .file = file, .endian = .little, .segments = &.{} };
    var head: [record_bytes]u8 = undefined;
    try spk.bytesAt(0, &head);
    if (!is(&head)) return error.NotAKernel;
    if (std.mem.startsWith(u8, &head, "NAIF/DAF")) {
        // The older files do not say; the 2 that follows does.
        if (std.mem.readInt(i32, head[8..12], .big) == 2) spk.endian = .big;
    } else if (std.mem.eql(u8, head[88..96], "BIG-IEEE")) {
        spk.endian = .big;
    } else if (!std.mem.eql(u8, head[88..96], "LTL-IEEE")) return error.UnknownNumberFormat;
    // Two doubles and six integers for each segment.
    if (spk.int(head[8..12]) != 2 or spk.int(head[12..16]) != 6) return error.DamagedKernel;
    var list: std.ArrayList(Segment) = .empty;
    var record: i64 = spk.int(head[76..80]);
    // A chain that never ends is damaged.
    for (0..1 << 16) |_| {
        if (record <= 0) break;
        var page: [record_bytes]u8 = undefined;
        try spk.bytesAt(@as(u64, @intCast(record - 1)) * record_bytes, &page);
        const next = spk.double(page[0..8]);
        const held = spk.double(page[16..24]);
        if (!(held >= 0 and held <= 25) or !(next >= 0 and next < 1 << 31)) return error.DamagedKernel;
        for (0..@as(usize, @intFromFloat(held))) |i| try list.append(arena, try spk.segmentOf(arena, page[24 + 40 * i ..][0..40]));
        record = @intFromFloat(next);
    } else return error.DamagedKernel;
    spk.segments = list.items;
    return spk;
}

pub fn close(spk: *Spk) void {
    spk.file.close(spk.io);
}

fn segmentOf(spk: *const Spk, arena: std.mem.Allocator, summary: *const [40]u8) Error!Segment {
    const first = spk.int(summary[32..36]);
    const last = spk.int(summary[36..40]);
    if (first < 1 or last < first) return error.DamagedKernel;
    var segment: Segment = .{
        .start = spk.double(summary[0..8]),
        .end = spk.double(summary[8..16]),
        .target = spk.int(summary[16..20]),
        .center = spk.int(summary[20..24]),
        .frame = spk.int(summary[24..28]),
        .kind = spk.int(summary[28..32]),
        .first = @intCast(first - 1),
        .last = @intCast(last - 1),
    };
    if (!segment.readable()) return segment;
    if (segment.last - segment.first < 4) return error.DamagedKernel;
    var directory: [4]f64 = undefined;
    try spk.wordsAt(segment.last - 3, &directory);
    const words, const count = directory[2..4].*;
    const parts: f64 = if (segment.kind == 2) 3 else 6;
    if (!(directory[1] > 0) or !(words >= 2 + parts and words <= max_record) or @mod(words - 2, parts) != 0) return error.DamagedKernel;
    if (!(count >= 1 and words * count + 4 <= @as(f64, @floatFromInt(segment.last - segment.first + 1)))) return error.DamagedKernel;
    segment.from = directory[0];
    segment.span = directory[1];
    segment.words = @intFromFloat(words);
    segment.count = @intFromFloat(count);
    segment.held = try arena.alloc(f64, segment.words);
    return segment;
}

/// The target from the center in kilometers, in the segment's frame.
pub fn position(spk: *const Spk, segment: *Segment, seconds: f64) Error!vec.Vec {
    const place = @floor((seconds - segment.from) / segment.span);
    const index: u32 = @intFromFloat(std.math.clamp(place, 0, @as(f64, @floatFromInt(segment.count - 1))));
    if (segment.at != index) {
        segment.at = null;
        try spk.wordsAt(segment.first + @as(u64, index) * segment.words, segment.held);
        segment.at = index;
    }
    const middle, const radius = segment.held[0..2].*;
    if (!(radius > 0)) return error.DamagedKernel;
    const x = (seconds - middle) / radius;
    const terms = (segment.words - 2) / @as(u32, if (segment.kind == 2) 3 else 6);
    var found: vec.Vec = undefined;
    for (&found, 0..) |*slot, axis| slot.* = chebyshev(segment.held[2 + axis * terms ..][0..terms], x);
    return found;
}

fn chebyshev(factors: []const f64, x: f64) f64 {
    var one: f64 = 0;
    var two: f64 = 0;
    var i = factors.len;
    while (i > 1) {
        i -= 1;
        const next = 2 * x * one - two + factors[i];
        two = one;
        one = next;
    }
    return x * one - two + factors[0];
}

fn bytesAt(spk: *const Spk, offset: u64, buffer: []u8) Error!void {
    const count = spk.file.readPositionalAll(spk.io, buffer, offset) catch return error.KernelNotRead;
    if (count != buffer.len) return error.DamagedKernel;
}

fn wordsAt(spk: *const Spk, first: u64, words: []f64) Error!void {
    const bytes = std.mem.sliceAsBytes(words);
    try spk.bytesAt(first * 8, bytes);
    for (words, 0..) |*word, i| {
        const raw: [8]u8 = bytes[8 * i ..][0..8].*;
        word.* = spk.double(&raw);
    }
}

fn int(spk: *const Spk, bytes: *const [4]u8) i32 {
    return std.mem.readInt(i32, bytes, spk.endian);
}

fn double(spk: *const Spk, bytes: *const [8]u8) f64 {
    return @bitCast(std.mem.readInt(u64, bytes, spk.endian));
}
