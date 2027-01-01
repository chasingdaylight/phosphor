//! The 160-byte header shared by `.vl` and `.af` files: forty big-endian
//! 32-bit words.
const std = @import("std");
const compiled_model = @import("../constants/compiled_model.zig");

pub const Error = error{
    OutOfMemory,
    NegativeCount,
    /// A string or data offset is outside the file or out of order.
    OffsetOutOfRange,
};

pub fn word(bytes: []const u8, index: usize) i32 {
    return std.mem.readInt(i32, bytes[index * 4 ..][0..4], .big);
}

pub fn count(bytes: []const u8, index: usize) error{NegativeCount}!usize {
    const value = word(bytes, index);
    return if (value < 0) error.NegativeCount else @intCast(value);
}

/// The offset of the first record or name; ends the string area.
pub fn dataOffset(bytes: []const u8) Error!usize {
    const data = try count(bytes, compiled_model.at.data);
    if (data < compiled_model.header_size or data > bytes.len or data % 4 != 0) return error.OffsetOutOfRange;
    return data;
}

/// The text at a header string offset: up to the first NUL, trimmed.
pub fn string(arena: std.mem.Allocator, bytes: []const u8, index: usize, end: usize) Error![]const u8 {
    const start = try count(bytes, index);
    if (start < compiled_model.header_size or start > end) return error.OffsetOutOfRange;
    const span = bytes[start..end];
    const stop = std.mem.findScalar(u8, span, 0) orelse span.len;
    return arena.dupe(u8, std.mem.trim(u8, span[0..stop], " \r\n"));
}
