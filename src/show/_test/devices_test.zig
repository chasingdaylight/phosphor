const std = @import("std");
const Bench = @import("Bench.zig");
const Player = @import("../Player.zig");
const Stage = @import("../Stage.zig");
const physical = @import("../../constants/physical.zig");
const depth = @import("../../render/depth.zig");
const dome_text = @import("../dome_text.zig");
const paint = @import("../paint.zig");
const vec = @import("../../render/vec.zig");

const testing = std.testing;

test "devices: every form is taken" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    for ([_][]const u8{
        "dials on",                      "dials 1 at in /object sun", "dials 2 scale 5",          "dials off",
        "output",                        "output 1:00 /continuous",   "output stop",              "psun reset",
        "psun beam on",                  "psun attitude 1 2 3",       "psun attitude rate 1 2 3", "psun picture 4",
        "pmoon elevator up",             "pmoon color 10 20 30",      "pmoon autoiris off",       "main",
        "set target sun",                "set update 33",             "set advance 0.5",          "make sun",
        "synchronize lock",              "synchronize follow",        "clear",                    "clear /terminal 2",
        "buttons 1, 2 body mars orrery", "buttons 3 pause",           "buttons all clear",        "buttons level 2",
        "save",                          "initialize",                "initialize bodies",        "show message 'x' /terminal 2",
    }) |line| try bench.typeLine(line);
    try bench.expectNoNotes();
    const devices = &bench.player.devices;
    try testing.expectEqualStrings("sun", devices.dials.dials[0].object.?.name);
    try testing.expectEqual(5, devices.dials.scales[1].?);
    try testing.expect(!devices.dials.on and devices.output == null);
    try testing.expectEqualStrings("sun", devices.target.?);
    try bench.expectReply("psun", "sun projector: beam on, automatic iris off, elevator down, attitude 1 2 3, attitude_rate 1 2 3, picture 4");
    try bench.expectReply("pmoon status", "moon projector: beam off, automatic iris off, elevator up, color 10 20 30");
}

test "buttons: the orbit of a body, on and off" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    const stage = &bench.player.stage;
    try bench.typeLine("buttons 1 5 body mars orrery");
    try bench.typeLine("buttons 1 6 body moon orrery");
    try bench.player.press(5);
    const orbit = stage.find("orbit of mars").?;
    try testing.expect(stage.bodies.items[orbit].draw_frame == .stellar);
    const records = stage.bodies.items[orbit].shape.?.frames[0].?.records;
    try testing.expect(records.len > 170 and records.len < 200);
    const unit = physical.astronomical_unit / physical.light_year;
    for (records) |record| {
        const distance = vec.length(record.point.pos) / unit;
        try testing.expect(distance > 1.36 and distance < 1.69);
    }
    try bench.player.press(5);
    try testing.expect(stage.bodies.items[orbit].draw_frame == null);
    // The orbit of the Moon goes along with the Earth.
    try bench.player.press(6);
    try bench.typeLine("date rate 10");
    try bench.player.advance(3);
    try testing.expectEqual(bench.get("earth", .position), bench.get("orbit of moon", .position));
}

test "show /dome: text for the audience" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    const stage = &bench.player.stage;
    try bench.typeLine("show message 'welcome' /dome 1");
    try bench.typeLine("show date /dome 2");
    try bench.typeLine("show message 'nowhere' /dome 9");
    try testing.expectEqual(0, bench.player.messages.items.len);
    const first = &stage.bodies.items[stage.find("dome1").?];
    try testing.expect(first.draw_frame == .obstinate);
    // Upright at the front, from left to right.
    const map = paint.frameToDome(&stage.bodies.items[Stage.observer], .obstinate).after(stage.placement(first));
    const meter = 1.0 / physical.light_year;
    const left = vec.normalize(map.apply(.{ 0, 0, 0 })).?;
    const right = vec.normalize(map.apply(.{ 7 * meter, 0, 0 })).?;
    const top = vec.normalize(map.apply(.{ 0, 0, meter })).?;
    try testing.expect(left[1] < -0.7 and left[2] > 0.55);
    // The +x of the dome is on the left when looking to the front.
    try testing.expect(left[0] > 0 and right[0] < 0 and top[2] > left[2]);
    try bench.typeLine("clear /dome 1");
    try testing.expect(first.draw_frame == null);
    try testing.expect(stage.bodies.items[stage.find("dome2").?].draw_frame != null);
}

test "obstinate: +x to the right, +y up, -z to the front" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    try bench.typeLine("attitude inertial 5 40 20");
    const map = paint.frameToDome(&bench.player.stage.bodies.items[Stage.observer], .obstinate);
    try testing.expectEqual([3]f64{ 0, -10, 0 }, map.apply(.{ 0, 0, -10 }));
    try testing.expectEqual([3]f64{ 0, 0, 10 }, map.apply(.{ 0, 10, 0 }));
}

test "depth: brightness falls with the logarithm of the distance" {
    try testing.expectEqual(0.4, depth.apparentBrightness(0.4, 0, 1e6));
    try testing.expectEqual(1, depth.apparentBrightness(0.4, 2, 0));
    const near = depth.apparentBrightness(0.4, 2, 10);
    try testing.expect(near < 1);
    // The same step for each doubling, up to the dark.
    const step = near - depth.apparentBrightness(0.4, 2, 20);
    try testing.expect(step > 0.1);
    try testing.expectApproxEqAbs(near - 2 * step, depth.apparentBrightness(0.4, 2, 40), 1e-9);
    try testing.expectEqual(0, depth.apparentBrightness(0.4, 2, 1e6));
    try testing.expectApproxEqAbs(0.3, depth.apparentBrightness(depth.brightnessAt(0.3, 2, 50), 2, 50), 1e-3);
    for ([_]f32{ 0.1, 0.33, 0.5, 0.95, 1 }) |brightness| {
        try testing.expectApproxEqAbs(brightness, depth.brightnessOf(depth.strength(brightness)), 1e-3);
    }
}
