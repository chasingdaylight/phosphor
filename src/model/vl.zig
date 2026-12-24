//! Reader for the compiled model format (`.vl`).
const std = @import("std");
const Model = @import("Model.zig");

pub const magic = 0x00853453;
pub const header_size = 160;

pub const Error = error{
    OutOfMemory,
    /// Shorter than the 160-byte header.
    TooShort,
    /// The file holds `.vla` text under a `.vl` name.
    IsText,
    WrongMagic,
    /// A string or data offset lies outside the file or out of order.
    OffsetOutOfRange,
    NegativeCount,
    /// The record counts do not add up to the file's size.
    SizeMismatch,
    UnknownTypeCode,
};

const Reader = struct {
    bytes: []const u8,
    at: usize,

    fn word(reader: *Reader) u32 {
        const value = std.mem.readInt(u32, reader.bytes[reader.at..][0..4], .big);
        reader.at += 4;
        return value;
    }

    fn float(reader: *Reader) f32 {
        return @bitCast(reader.word());
    }

    fn point(reader: *Reader) Model.Point {
        const xyz: [3]f64 = .{ reader.float(), reader.float(), reader.float() };
        return .{ .pos = Model.fromLeftMeters(xyz), .brightness = reader.float() };
    }
};

fn headerWord(bytes: []const u8, index: usize) i32 {
    return std.mem.readInt(i32, bytes[index * 4 ..][0..4], .big);
}

fn count(bytes: []const u8, index: usize) Error!usize {
    const value = headerWord(bytes, index);
    return if (value < 0) error.NegativeCount else @intCast(value);
}

/// The text at a header string offset: up to the first NUL, trimmed.
fn string(arena: std.mem.Allocator, bytes: []const u8, index: usize, end: usize) Error![]const u8 {
    const start = try count(bytes, index);
    if (start < header_size or start > end) return error.OffsetOutOfRange;
    const span = bytes[start..end];
    const stop = std.mem.findScalar(u8, span, 0) orelse span.len;
    return arena.dupe(u8, std.mem.trim(u8, span[0..stop], " \r\n"));
}

/// Parses the bytes of a `.vl` file.
pub fn parse(gpa: std.mem.Allocator, bytes: []const u8) Error!Model {
    if (bytes.len > 0 and bytes[0] != 0) return error.IsText;
    if (bytes.len < header_size) return error.TooShort;
    if (headerWord(bytes, 4) != magic) return error.WrongMagic;
    const data = try count(bytes, 36);
    if (data < header_size or data > bytes.len or data % 4 != 0) return error.OffsetOutOfRange;
    const dots = try count(bytes, 7);
    const parametric_dots = try count(bytes, 8);
    const lines = try count(bytes, 9);
    const parametric_lines = try count(bytes, 10);
    const total = dots + parametric_dots + lines + parametric_lines;
    if (total > bytes.len / 16) return error.SizeMismatch;
    if (data + 16 * dots + 32 * parametric_dots + 20 * lines + 36 * parametric_lines != bytes.len)
        return error.SizeMismatch;

    var model: Model = .init(gpa);
    errdefer model.deinit();
    const arena = model.arena.allocator();
    model.parametric = headerWord(bytes, 1) != 0;
    model.depth_cue = switch (headerWord(bytes, 2)) {
        1 => 1,
        2 => 2,
        else => 0,
    };
    model.raw_depth_brightness = model.depth_cue != 0;
    // 1 and 2 are assumed to be galactic and precess in this order.
    model.frame = switch (headerWord(bytes, 3)) {
        0 => .stellar,
        1 => .galactic,
        2 => .precess,
        3 => .obstinate,
        else => .unset,
    };
    model.author = try string(arena, bytes, 32, data);
    model.site = try string(arena, bytes, 33, data);
    model.library_id = try string(arena, bytes, 34, data);
    var comments: std.ArrayList([]const u8) = .empty;
    var comment_lines = std.mem.splitScalar(u8, try string(arena, bytes, 35, data), '\n');
    while (comment_lines.next()) |line| {
        const comment = std.mem.trim(u8, line, " \r");
        if (comment.len > 0) try comments.append(arena, comment);
    }
    model.comments = try comments.toOwnedSlice(arena);

    const records = try arena.alloc(Model.Record, total);
    var reader: Reader = .{ .bytes = bytes, .at = data };
    var next: usize = 0;
    for (0..dots) |_| {
        records[next] = .{ .kind = .dot, .point = reader.point() };
        next += 1;
    }
    for (0..parametric_dots) |_| {
        records[next] = .{ .kind = .dot, .point = reader.point(), .delta = reader.point() };
        next += 1;
    }
    for (0..lines + parametric_lines) |i| {
        const kind: Model.Kind = switch (reader.word()) {
            1, 4 => .dot,
            2, 5 => .draw,
            3, 6 => .move,
            else => return error.UnknownTypeCode,
        };
        records[next] = .{ .kind = kind, .point = reader.point() };
        if (i >= lines) records[next].delta = reader.point();
        next += 1;
    }
    model.records = records;
    return model;
}
