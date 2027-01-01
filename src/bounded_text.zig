//! Text formatted into a buffer of fixed size. Text that does not fit is cut
//! and ends in an ellipsis, so that the loss shows.
const std = @import("std");

const ellipsis = "...";

/// `buffer` holds at least the ellipsis.
pub fn print(buffer: []u8, comptime format: []const u8, args: anytype) []u8 {
    var writer: std.Io.Writer = .fixed(buffer);
    writer.print(format, args) catch return cut(buffer);
    return writer.buffered();
}

/// `buffer` holds at least the ellipsis and the 0.
pub fn printSentinel(buffer: []u8, comptime format: []const u8, args: anytype) [:0]u8 {
    const text = print(buffer[0 .. buffer.len - 1], format, args);
    buffer[text.len] = 0;
    return buffer[0..text.len :0];
}

/// A full buffer, with the ellipsis after its last whole character.
fn cut(buffer: []u8) []u8 {
    var end = buffer.len - ellipsis.len;
    // Not in the middle of a UTF-8 character.
    while (end > 0 and buffer[end] & 0xc0 == 0x80) end -= 1;
    @memcpy(buffer[end..][0..ellipsis.len], ellipsis);
    return buffer[0 .. end + ellipsis.len];
}

test {
    _ = @import("_test/bounded_text_test.zig");
}
