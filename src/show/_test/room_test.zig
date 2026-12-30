const std = @import("std");
const Bench = @import("Bench.zig");
const CoveLights = @import("../CoveLights.zig");
const Strobe = @import("../Strobe.zig");
const Room = @import("../room_buttons.zig").Room;
const room_buttons = @import("../room_buttons.zig");
const system_buttons = @import("../system_buttons.zig");
const room_lights = @import("room_lights");

const testing = std.testing;
const fade_seconds = room_lights.cove.fade_seconds;

test "cove lights: a press fades, stops, and turns back at the same rate" {
    var cove: CoveLights = .{};
    cove.press();
    cove.advance(0.6 * fade_seconds);
    try testing.expectApproxEqAbs(0.6, cove.level, 1e-9);
    cove.press();
    cove.advance(5);
    try testing.expectApproxEqAbs(0.6, cove.level, 1e-9);
    cove.press();
    cove.advance(0.5 * fade_seconds);
    try testing.expectApproxEqAbs(0.1, cove.level, 1e-9);
    cove.advance(0.1 * fade_seconds + 1e-6);
    try testing.expectEqual(0, cove.level);
    try testing.expect(!cove.fading);
    // From the end, it goes the other way.
    cove.press();
    cove.advance(fade_seconds + 1);
    try testing.expectEqual(1, cove.level);
    try testing.expectEqual(1, cove.light());
    cove.press();
    cove.advance(1);
    try testing.expectApproxEqAbs(0.9, cove.level, 1e-9);
}

test "strobe: one flash, seen even after a long step" {
    var strobe: Strobe = .flash(2);
    strobe.advance(0);
    strobe.advance(3);
    try testing.expectEqual(1, strobe.light());
    strobe.advance(room_lights.strobe.hold);
    try testing.expectEqual(1, strobe.light());
    var last = strobe.light();
    for (0..3) |_| {
        strobe.advance(0.5);
        try testing.expect(strobe.light() > 0 and strobe.light() < last);
        last = strobe.light();
    }
    strobe.advance(0.51);
    try testing.expectEqual(0, strobe.light());
    try testing.expectEqual(null, strobe.age);
    // Without a taper, it ends at once.
    strobe = .flash(0);
    strobe.advance(1);
    try testing.expectEqual(1, strobe.light());
    strobe.advance(room_lights.strobe.hold + 1e-6);
    try testing.expectEqual(0, strobe.light());
}

test "room buttons: they work while the show is paused, and a reset leaves them" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    const player = &bench.player;
    player.pauseFor(null);
    try Room.house.press(player, 1);
    try Room.cove.press(player, 1);
    try Room.strobe.press(player, 1);
    try testing.expect(Room.house.lit(player) and Room.cove.lit(player) and Room.strobe.lit(player));
    try player.advance(0.25 * fade_seconds);
    try player.advance(0.5 * fade_seconds);
    try bench.typeLine("reset");
    try testing.expect(player.paused);
    try testing.expect(!Room.strobe.lit(player));
    try testing.expect(Room.house.lit(player));
    try Room.house.press(player, 1);
    try testing.expect(!Room.house.lit(player));
    try testing.expectApproxEqAbs(0.5, player.stage.cove.level, 1e-9);
    try player.advance(2 * fade_seconds);
    try testing.expectEqual(100, room_buttons.percent(player));
    for (std.enums.values(Room)) |button| {
        var space: room_buttons.Space = undefined;
        var rows: usize = 0;
        var words = std.mem.splitScalar(u8, button.label(player, &space), '\n');
        while (words.next()) |row| : (rows += 1) try testing.expect(row.len <= system_buttons.label_columns);
        try testing.expect(rows <= system_buttons.label_rows);
    }
}
