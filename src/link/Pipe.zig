//! Messages through a pipe, for a program that shares no memory with us. As
//! in `Ring`, each is preceded by its length.
const std = @import("std");

const Pipe = @This();

in: *std.Io.Reader,
out: *std.Io.Writer,
/// Longest message to accept, in bytes.
max_length: usize,

/// The next message, in `buffer`; null once the other side has closed.
pub fn receive(pipe: Pipe, gpa: std.mem.Allocator, buffer: *std.ArrayList(u8)) !?[]const u8 {
    const length = pipe.in.takeInt(u32, .little) catch |err| return if (err == error.EndOfStream) null else err;
    if (length > pipe.max_length) return error.BadMessage;
    try buffer.resize(gpa, length);
    try pipe.in.readSliceAll(buffer.items);
    return buffer.items;
}

pub fn send(pipe: Pipe, message: []const u8) std.Io.Writer.Error!void {
    try pipe.out.writeInt(u32, @intCast(message.len), .little);
    try pipe.out.writeAll(message);
    try pipe.out.flush();
}
