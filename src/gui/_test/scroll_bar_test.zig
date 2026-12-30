const std = @import("std");
const Box = @import("../Box.zig");
const scroll_bar = @import("../scroll_bar.zig");

const testing = std.testing;

test "scroll bar: the thumb goes from the top to the bottom of the bar" {
    const bar: Box = .{ .x = 5, .y = 10, .width = 4, .height = 200 };
    try testing.expectEqual(null, scroll_bar.thumb(bar, 50, 50, 0, 8));
    try testing.expectEqual(null, scroll_bar.thumb(.{ .width = 4 }, 100, 50, 0, 8));
    const first = scroll_bar.thumb(bar, 100, 50, 0, 8).?;
    try testing.expectEqual(Box{ .x = 5, .y = 10, .width = 4, .height = 100 }, first);
    const last = scroll_bar.thumb(bar, 100, 50, 50, 8).?;
    try testing.expectEqual(bar.bottom(), last.bottom());
    // A long text leaves a thumb that can still be seen.
    const small = scroll_bar.thumb(bar, 100000, 50, 99950, 8).?;
    try testing.expectEqual(8, small.height);
    try testing.expectEqual(bar.bottom(), small.bottom());
}
