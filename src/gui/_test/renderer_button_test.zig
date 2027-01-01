const std = @import("std");
const State = @import("../renderer_button.zig").State;
const system_buttons = @import("../../show/system_buttons.zig");

const testing = std.testing;

test "renderer button: the labels fit" {
    for (std.enums.values(State)) |state| {
        var rows: usize = 0;
        var words = std.mem.splitScalar(u8, state.label(), '\n');
        while (words.next()) |row| : (rows += 1) try testing.expect(row.len <= system_buttons.label_columns);
        try testing.expect(rows <= system_buttons.label_rows);
    }
}

test "renderer button: when a press starts another" {
    for ([_]State{ .begins, .draws, .stuck, .down }) |state| try testing.expect(state.restarts());
    for ([_]State{ .none, .no_gpu }) |state| try testing.expect(!state.restarts());
    try testing.expect(State.stuck.warns() and !State.draws.warns());
}

test "renderer button: a fast show hides no trouble" {
    try testing.expectEqual(State.draws, State.withCatchUp(.draws, &.{}));
    try testing.expectEqual(State.forwards, State.withCatchUp(.draws, &.{ .remaining = 1 }));
    try testing.expectEqual(State.stuck, State.withCatchUp(.stuck, &.{ .remaining = 1 }));
}
