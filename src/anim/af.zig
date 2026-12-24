//! Reader for the compiled animation format (`.af`), in its two
//! forms: a list of frame names, and frames packed into the file.
const std = @import("std");
const Animation = @import("Animation.zig");
const Model = @import("../model/Model.zig");
const header = @import("../model/header.zig");
const vl = @import("../model/vl.zig");

pub const list_magic = 0xAFAFAFAF;
pub const packed_magic = 0xAAAAAAAA;
const frame_header_size = 44;

pub const Error = error{
    OutOfMemory,
    /// Shorter than the 160-byte header.
    TooShort,
    WrongMagic,
    OffsetOutOfRange,
    NegativeCount,
    /// The frames do not fit the file's size.
    SizeMismatch,
    UnknownTypeCode,
};

/// Parses the bytes of an `.af` file.
pub fn parse(gpa: std.mem.Allocator, bytes: []const u8) Error!Animation {
    if (bytes.len < header.size) return error.TooShort;
    const magic: u32 = @bitCast(header.word(bytes, 4));
    if (magic != list_magic and magic != packed_magic) return error.WrongMagic;
    const count = try header.count(bytes, 37);
    if (count > bytes.len) return error.SizeMismatch;
    var animation: Animation = .init(gpa);
    errdefer animation.deinit();
    const arena = animation.arena.allocator();
    if (magic == packed_magic) {
        animation.frames = .{ .models = try packedFrames(arena, bytes, count) };
        return animation;
    }
    const data = try header.dataOffset(bytes);
    animation.author = try header.string(arena, bytes, 32, data);
    animation.site = try header.string(arena, bytes, 33, data);
    const names = try arena.alloc([]const u8, count);
    var at = data;
    for (names) |*name| {
        const rest = bytes[at..];
        const end = std.mem.findScalar(u8, rest, 0) orelse return error.SizeMismatch;
        if (end == 0) return error.SizeMismatch;
        name.* = try arena.dupe(u8, std.mem.trim(u8, rest[0..end], " "));
        at += end + 1;
        while (at < bytes.len and at % 4 != 0) at += 1;
    }
    animation.frames = .{ .names = names };
    return animation;
}

fn packedFrames(arena: std.mem.Allocator, bytes: []const u8, count: usize) Error![]const Model {
    const models = try arena.alloc(Model, count);
    var at: usize = header.size;
    for (models) |*model| {
        if (bytes.len - at < frame_header_size) return error.SizeMismatch;
        const frame = bytes[at..];
        at += frame_header_size;
        model.* = .init(arena);
        vl.readSettings(model, frame);
        if (header.word(frame, 5) < 0) continue;
        const counts: vl.Counts = try .read(frame);
        const size = counts.byteSize(bytes.len - at) orelse return error.SizeMismatch;
        model.records = try vl.readRecords(arena, bytes, at, counts);
        at += size;
    }
    if (at != bytes.len) return error.SizeMismatch;
    return models;
}
