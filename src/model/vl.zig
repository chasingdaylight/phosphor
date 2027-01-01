//! Reader for the compiled model format (`.vl`).
const std = @import("std");
const compiled_model = @import("../constants/compiled_model.zig");
const Model = @import("Model.zig");
const header = @import("header.zig");
const depth = @import("../render/depth.zig");

pub const Error = error{
    OutOfMemory,
    /// Shorter than the 160-byte header.
    TooShort,
    /// The file holds `.vla` text under a `.vl` name.
    IsText,
    WrongMagic,
    /// A string or data offset is outside the file or out of order.
    OffsetOutOfRange,
    NegativeCount,
    /// The record counts do not match the file size.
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

    /// Reads the counts from the file header or that of a packed frame.
    pub fn read(bytes: []const u8) error{NegativeCount}!Counts {
        return .{
            .dots = try header.count(bytes, compiled_model.at.dots),
            .parametric_dots = try header.count(bytes, compiled_model.at.parametric_dots),
            .lines = try header.count(bytes, compiled_model.at.lines),
            .parametric_lines = try header.count(bytes, compiled_model.at.parametric_lines),
        };
    }

    pub fn total(counts: Counts) usize {
        return counts.dots + counts.parametric_dots + counts.lines + counts.parametric_lines;
    }

    /// The size of the records; null if over `limit` bytes.
    pub fn byteSize(counts: Counts, limit: usize) ?usize {
        if (counts.total() > limit / compiled_model.record_size.dot) return null;
        const bytes = compiled_model.record_size.dot * counts.dots + compiled_model.record_size.parametric_dot * counts.parametric_dots +
            compiled_model.record_size.line * counts.lines + compiled_model.record_size.parametric_line * counts.parametric_lines;
        return if (bytes > limit) null else bytes;
    }
};

/// The model settings in the header.
pub fn readSettings(model: *Model, bytes: []const u8) void {
    model.parametric = header.word(bytes, compiled_model.at.parametric) != 0;
    model.depth_cue = switch (header.word(bytes, compiled_model.at.depth_cue)) {
        1 => 1,
        2 => 2,
        else => 0,
    };
    model.frame = if (std.enums.fromInt(compiled_model.Frame, header.word(bytes, compiled_model.at.frame))) |frame| switch (frame) {
        .stellar => .stellar,
        .galactic => .galactic,
        .precess => .precess,
        .obstinate => .obstinate,
    } else .unset;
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
            compiled_model.kind.dot[0], compiled_model.kind.dot[1] => .dot,
            compiled_model.kind.draw[0], compiled_model.kind.draw[1] => .draw,
            compiled_model.kind.move[0], compiled_model.kind.move[1] => .move,
            else => return error.UnknownTypeCode,
        };
        records[next] = .{ .kind = kind, .point = reader.point() };
        if (i >= counts.lines) records[next].delta = reader.point();
        next += 1;
    }
    return records;
}

/// Depth-cued files store the strength of the light as brightness.
pub fn decodeDepth(model: *Model) void {
    if (model.depth_cue == 0) return;
    for (model.records) |*record| record.point.brightness = @floatCast(depth.brightnessOf(record.point.brightness));
}

/// Parses the bytes of a `.vl` file.
pub fn parse(gpa: std.mem.Allocator, bytes: []const u8) Error!Model {
    if (bytes.len > 0 and bytes[0] != 0) return error.IsText;
    if (bytes.len < compiled_model.header_size) return error.TooShort;
    if (header.word(bytes, compiled_model.at.magic) != compiled_model.magic.model) return error.WrongMagic;
    const data = try header.dataOffset(bytes);
    const counts: Counts = try .read(bytes);
    const size = counts.byteSize(bytes.len) orelse return error.SizeMismatch;
    if (data + size != bytes.len) return error.SizeMismatch;

    var model: Model = .init(gpa);
    errdefer model.deinit();
    const arena = model.arena.allocator();
    readSettings(&model, bytes);
    model.author = try header.string(arena, bytes, compiled_model.at.author, data);
    model.site = try header.string(arena, bytes, compiled_model.at.site, data);
    model.library_id = try header.string(arena, bytes, compiled_model.at.library_id, data);
    var comments: std.ArrayList([]const u8) = .empty;
    var comment_lines = std.mem.splitScalar(u8, try header.string(arena, bytes, compiled_model.at.comments, data), '\n');
    while (comment_lines.next()) |line| {
        const comment = std.mem.trim(u8, line, " \r");
        if (comment.len > 0) try comments.append(arena, comment);
    }
    model.comments = try comments.toOwnedSlice(arena);
    model.records = try readRecords(arena, bytes, data, counts);
    decodeDepth(&model);
    return model;
}
