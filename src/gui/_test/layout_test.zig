const std = @import("std");
const layout = @import("../layout.zig");
const share = @import("../../constants/layout.zig");

const testing = std.testing;

test "layout: the panes cover the window without overlap" {
    const all = layout.of(1920, 1200, 1);
    try testing.expectEqual(@as(i32, 900), all.dome.width);
    try testing.expectEqual(all.dome.width, all.messages.width);
    try testing.expectEqual(@as(i32, 1200), all.status.bottom());
    try testing.expectEqual(all.status.y, all.messages.bottom());
    try testing.expectEqual(all.status.y, all.console.bottom());
    try testing.expectEqual(@as(i32, 1920), all.console.right());
    try testing.expectEqual(@as(i32, 600), all.console.y);
    try testing.expectEqual(all.dome.right(), all.inspector.x);
    try testing.expectEqual(all.inspector.right(), all.console.x);
    try testing.expectEqual(all.console.y, all.inspector.y);
    try testing.expectEqual(all.status.y, all.inspector.bottom());
    try testing.expectEqual(all.theater.bottom(), all.console.y);
    try testing.expectEqual(all.theater.right(), all.buttons.x);
    try testing.expectEqual(all.buttons.bottom(), all.dials.y);
    try testing.expectEqual(all.dials.bottom(), all.console.y);
    try testing.expectEqual(@as(i32, 480), layout.of(800, 1000, 1).dome.width);
}

test "layout: the buttons and the dials keep their size down to the smallest window" {
    for ([_]f64{ 1, 1.5 }) |scale| for ([_][2]f64{ .{ share.least_width, share.least_height }, .{ 1600, 860 }, .{ 1920, 1000 } }) |size| {
        const all = layout.of(@intFromFloat(size[0] * scale), @intFromFloat(size[1] * scale), scale);
        try testing.expectEqual(@as(i32, @intFromFloat(share.controls_width * scale)), all.buttons.width);
        try testing.expectEqual(@as(i32, @intFromFloat(share.buttons_height * scale)), all.buttons.height);
        try testing.expectEqual(@as(i32, @intFromFloat(share.dials_height * scale)), all.dials.height);
        try testing.expect(all.theater.width > 0 and all.console.height > 0);
    };
}
