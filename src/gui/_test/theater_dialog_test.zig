const std = @import("std");
const TheaterDialog = @import("../TheaterDialog.zig");

const testing = std.testing;

test "theater dialog: the sliders reach every end, and their values are short" {
    for (TheaterDialog.rows) |it| for (it.number.range()) |end| {
        try testing.expectEqual(end, TheaterDialog.sliderValue(TheaterDialog.sliderPosition(end, it.step), it.step));
    };
    try testing.expectEqual(2.4, TheaterDialog.sliderValue(24, 0.1));
}
