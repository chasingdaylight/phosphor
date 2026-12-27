const std = @import("std");
const buttons = @import("../renderer_buttons.zig");
const system_buttons = @import("../../show/system_buttons.zig");

const testing = std.testing;

test "renderer buttons: the labels fit" {
    for (std.enums.values(buttons.State)) |state| for ([_]u32{ 0, 60, 100000 }) |rate| for ([_]bool{ false, true }) |late| {
        for (std.enums.values(buttons.Renderer)) |button| {
            var room: buttons.Room = undefined;
            var rows: usize = 0;
            var words = std.mem.splitScalar(u8, button.label(.{ .state = state, .rate = rate, .late = late }, &room), '\n');
            while (words.next()) |row| : (rows += 1) try testing.expect(row.len <= system_buttons.label_columns);
            try testing.expect(rows <= system_buttons.label_rows);
        }
    };
}

test "renderer buttons: what can be pressed when" {
    const Renderer = buttons.Renderer;
    try testing.expectEqual(.restart, Renderer.restart.wish(.{ .state = .down }));
    try testing.expectEqual(.restart, Renderer.restart.wish(.{ .state = .stuck }));
    try testing.expectEqual(null, Renderer.restart.wish(.{ .state = .no_gpu }));
    try testing.expectEqual(.sync, Renderer.sync.wish(.{ .state = .draws }));
    try testing.expectEqual(null, Renderer.sync.wish(.{ .state = .down }));
    try testing.expectEqual(null, Renderer.rate.wish(.{ .state = .draws }));
    try testing.expect(Renderer.state.warns(.{ .state = .stuck }) and !Renderer.state.warns(.{ .state = .draws }));
}
