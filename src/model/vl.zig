//! Reader for the compiled model format (`.vl`).
const std = @import("std");
const Model = @import("Model.zig");
const header = @import("header.zig");

pub const magic = 0x00853453;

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

/// The four record groups of a model, in file order.
pub const Counts = struct {
    dots: usize,
    parametric_dots: usize,
    lines: usize,
    parametric_lines: usize,

    /// Reads header words 7 to 10, or the same words of a packed frame.
    pub fn read(bytes: []const u8) error{NegativeCount}!Counts {
        return .{
            .dots = try header.count(bytes, 7),
            .parametric_dots = try header.count(bytes, 8),
            .lines = try header.count(bytes, 9),
            .parametric_lines = try header.count(bytes, 10),
        };
    }

    pub fn total(counts: Counts) usize {
        return counts.dots + counts.parametric_dots + counts.lines + counts.parametric_lines;
    }

    /// The size of the records, or null if it cannot fit in `limit` bytes.
    pub fn byteSize(counts: Counts, limit: usize) ?usize {
        if (counts.total() > limit / 16) return null;
        const bytes = 16 * counts.dots + 32 * counts.parametric_dots +
            20 * counts.lines + 36 * counts.parametric_lines;
        return if (bytes > limit) null else bytes;
    }
};

/// The model settings in header words 1 to 3.
pub fn readSettings(model: *Model, bytes: []const u8) void {
    model.parametric = header.word(bytes, 1) != 0;
    model.depth_cue = switch (header.word(bytes, 2)) {
        1 => 1,
        2 => 2,
        else => 0,
    };
    model.raw_depth_brightness = model.depth_cue != 0;
    // 1 and 2 are assumed to be galactic and precess in this order.
    model.frame = switch (header.word(bytes, 3)) {
        0 => .stellar,
        1 => .galactic,
        2 => .precess,
        3 => .obstinate,
        else => .unset,
    };
}

/// Reads the records at `at`; the caller has checked that they fit.
pub fn readRecords(
    arena: std.mem.Allocator,
    bytes: []const u8,
    at: usize,
    counts: Counts,
) error{ OutOfMemory, UnknownTypeCode }![]Model.Record {
    const records = try arena.alloc(Model.Record, counts.total());
    var reader: Reader = .{ .bytes = bytes, .at = at };
    var next: usize = 0;
    for (0..counts.dots) |_| {
        records[next] = .{ .kind = .dot, .point = reader.point() };
        next += 1;
    }
    for (0..counts.parametric_dots) |_| {
        records[next] = .{ .kind = .dot, .point = reader.point(), .delta = reader.point() };
        next += 1;
    }
    for (0..counts.lines + counts.parametric_lines) |i| {
        const kind: Model.Kind = switch (reader.word()) {
            1, 4 => .dot,
            2, 5 => .draw,
            3, 6 => .move,
            else => return error.UnknownTypeCode,
        };
        records[next] = .{ .kind = kind, .point = reader.point() };
        if (i >= counts.lines) records[next].delta = reader.point();
        next += 1;
    }
    return records;
}

/// Parses the bytes of a `.vl` file.
pub fn parse(gpa: std.mem.Allocator, bytes: []const u8) Error!Model {
    if (bytes.len > 0 and bytes[0] != 0) return error.IsText;
    if (bytes.len < header.size) return error.TooShort;
    if (header.word(bytes, 4) != magic) return error.WrongMagic;
    const data = try header.dataOffset(bytes);
    const counts: Counts = try .read(bytes);
    const size = counts.byteSize(bytes.len) orelse return error.SizeMismatch;
    if (data + size != bytes.len) return error.SizeMismatch;

    var model: Model = .init(gpa);
    errdefer model.deinit();
    const arena = model.arena.allocator();
    readSettings(&model, bytes);
    model.author = try header.string(arena, bytes, 32, data);
    model.site = try header.string(arena, bytes, 33, data);
    model.library_id = try header.string(arena, bytes, 34, data);
    var comments: std.ArrayList([]const u8) = .empty;
    var comment_lines = std.mem.splitScalar(u8, try header.string(arena, bytes, 35, data), '\n');
    while (comment_lines.next()) |line| {
        const comment = std.mem.trim(u8, line, " \r");
        if (comment.len > 0) try comments.append(arena, comment);
    }
    model.comments = try comments.toOwnedSlice(arena);
    model.records = try readRecords(arena, bytes, data, counts);
    return model;
}
