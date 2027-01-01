//! Reader for the compiled animation format (`.af`) in its two forms: a
//! list of frame names, or frames packed into the file.
const std = @import("std");
const compiled_model = @import("../constants/compiled_model.zig");
const Animation = @import("Animation.zig");
const Model = @import("../model/Model.zig");
const header = @import("../model/header.zig");
const vl = @import("../model/vl.zig");

pub const Error = error{
    OutOfMemory,
    /// Shorter than the 160-byte header.
    TooShort,
    WrongMagic,
    OffsetOutOfRange,
    NegativeCount,
    /// The frames do not fit the file size.
    SizeMismatch,
    UnknownTypeCode,
};

/// Parses the bytes of an `.af` file.
pub fn parse(gpa: std.mem.Allocator, bytes: []const u8) Error!Animation {
    if (bytes.len < compiled_model.header_size) return error.TooShort;
    const magic: u32 = @bitCast(header.word(bytes, compiled_model.at.magic));
    if (magic != compiled_model.magic.frame_names and magic != compiled_model.magic.packed_frames) return error.WrongMagic;
    const count = try header.count(bytes, compiled_model.at.frames);
    if (count > bytes.len) return error.SizeMismatch;
    var animation: Animation = .init(gpa);
    errdefer animation.deinit();
    const arena = animation.arena.allocator();
    if (magic == compiled_model.magic.packed_frames) {
        animation.frames = .{ .models = try packedFrames(arena, bytes, count) };
        return animation;
    }
    const data = try header.dataOffset(bytes);
    animation.author = try header.string(arena, bytes, compiled_model.at.author, data);
    animation.site = try header.string(arena, bytes, compiled_model.at.site, data);
    const names = try arena.alloc([]const u8, count);
    var at = data;
    for (names) |*name| {
        const rest = bytes[at..];
        const end = std.mem.findScalar(u8, rest, 0) orelse return error.SizeMismatch;
        if (end == 0) return error.SizeMismatch;
        name.* = try arena.dupe(u8, std.mem.trim(u8, rest[0..end], " "));
        // Only the last name is padded to a full word.
        at += end + 1;
    }
    animation.frames = .{ .names = names };
    return animation;
}

fn packedFrames(arena: std.mem.Allocator, bytes: []const u8, count: usize) Error![]const Model {
    const models = try arena.alloc(Model, count);
    var at: usize = compiled_model.header_size;
    for (models) |*model| {
        if (bytes.len - at < compiled_model.packed_header_size) return error.SizeMismatch;
        const frame = bytes[at..];
        at += compiled_model.packed_header_size;
        model.* = .init(arena);
        vl.readSettings(model, frame);
        if (header.word(frame, compiled_model.at.empty) < 0) continue;
        const counts: vl.Counts = try .read(frame);
        const size = counts.byteSize(bytes.len - at) orelse return error.SizeMismatch;
        model.records = try vl.readRecords(arena, bytes, at, counts);
        vl.decodeDepth(model);
        at += size;
    }
    if (at != bytes.len) return error.SizeMismatch;
    return models;
}
