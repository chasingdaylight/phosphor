//! Messages through a pipe, for a program that shares no memory with us. As
//! in `Ring`, each is preceded by its length.
const std = @import("std");

const Pipe = @This();

in: *std.Io.Reader,
out: *std.Io.Writer,
/// Longest message to accept, in bytes.
most: usize,

/// The next message, in `room`; null once the other side has closed.
pub fn take(pipe: Pipe, gpa: std.mem.Allocator, room: *std.ArrayList(u8)) !?[]const u8 {
    const length = pipe.in.takeInt(u32, .little) catch |err| return if (err == error.EndOfStream) null else err;
    if (length > pipe.most) return error.BadMessage;
    try room.resize(gpa, length);
    try pipe.in.readSliceAll(room.items);
    return room.items;
}

pub fn send(pipe: Pipe, message: []const u8) std.Io.Writer.Error!void {
    try pipe.out.writeInt(u32, @intCast(message.len), .little);
    try pipe.out.writeAll(message);
    try pipe.out.flush();
}
