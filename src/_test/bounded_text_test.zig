const std = @import("std");
const bounded_text = @import("../bounded_text.zig");

test "text that fits is whole" {
    var buffer: [8]u8 = undefined;
    try std.testing.expectEqualStrings("a 12", bounded_text.print(&buffer, "{s} {d}", .{ "a", 12 }));
    try std.testing.expectEqualStrings("12345678", bounded_text.print(&buffer, "{d}", .{12345678}));
}

test "text that does not fit ends in an ellipsis" {
    var buffer: [8]u8 = undefined;
    try std.testing.expectEqualStrings("12345...", bounded_text.print(&buffer, "{d}", .{123456789}));
}

test "the cut is not inside a character" {
    var buffer: [8]u8 = undefined;
    try std.testing.expectEqualStrings("abcd...", bounded_text.print(&buffer, "{s}", .{"abcdé-xyz"}));
}

test "with a sentinel" {
    var buffer: [8]u8 = undefined;
    const text = bounded_text.printSentinel(&buffer, "{d}", .{123456789});
    try std.testing.expectEqualStrings("1234...", text);
    try std.testing.expectEqual(0, text[text.len]);
}
