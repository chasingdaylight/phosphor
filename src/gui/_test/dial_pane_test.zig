const std = @import("std");
const App = @import("../App.zig");
const Bench = @import("Bench.zig");
const Canvas = @import("../Canvas.zig");
const show_clock = @import("../show_clock.zig");
const dials_constants = @import("../../constants/dials.zig");
const Stage = @import("../../show/Stage.zig");

const testing = std.testing;

fn read(bench: *Bench, index: usize) f64 {
    return bench.player.devices.dials.read(&bench.player.stage, index).?;
}

test "dials: dragged sideways, wheeled, and turned off" {
    var bench: Bench = undefined;
    try bench.init(1600, 900);
    _ = try bench.app.draw();
    defer bench.deinit();
    const app = &bench.app;
    const dials = &bench.player.devices.dials;
    dials.choose(0, .diurnal, null);
    const before = read(&bench, 0);
    const box = app.screen.?.dials.knobBox(0);
    const middle_x = box.x + @divTrunc(box.width, 2);
    const middle_y = box.y + @divTrunc(box.height, 2);
    // To the right, past the dial: a quarter, clockwise.
    const quarter: i32 = @intFromFloat(dials_constants.drag_columns * @as(f64, @floatFromInt(app.screen.?.dials.small_font.width)) / 4);
    try app.handle(.{ .down = .{ .x = middle_x, .y = box.y + 2 } });
    try app.handle(.{ .move = .{ .x = middle_x + quarter, .y = box.y - 40 } });
    try testing.expectApproxEqAbs(before + dials_constants.diurnal / 4.0, read(&bench, 0), dials_constants.diurnal * 0.02);
    try testing.expectApproxEqAbs(0.25, dials.dials[0].angle, 0.02);
    // While it is held, the wheel turns it from anywhere.
    const held = read(&bench, 0);
    try app.handle(.{ .wheel = .{ .at = .{ .x = 5, .y = 5 }, .lines = 3 } });
    try testing.expectApproxEqAbs(held + dials_constants.diurnal * 3 * dials_constants.turn_per_wheel_line, read(&bench, 0), 1e-6);
    // Without the button nothing turns.
    try app.handle(.up);
    const there = read(&bench, 0);
    try app.handle(.{ .move = .{ .x = middle_x, .y = box.bottom() - 2 } });
    try testing.expectEqual(there, read(&bench, 0));
    try app.handle(.{ .wheel = .{ .at = .{ .x = middle_x, .y = middle_y }, .lines = 3 } });
    try testing.expectApproxEqAbs(there + dials_constants.diurnal * 3 * dials_constants.turn_per_wheel_line, read(&bench, 0), 1e-6);
    try bench.click(app.screen.?.dials.switchBox());
    try testing.expect(!dials.on);
    const off = read(&bench, 0);
    try app.handle(.{ .wheel = .{ .at = .{ .x = middle_x, .y = middle_y }, .lines = 3 } });
    try testing.expectEqual(off, read(&bench, 0));
}

test "dials: a value is typed, pasted, dropped, and applied on leaving" {
    var bench: Bench = undefined;
    try bench.init(1600, 900);
    _ = try bench.app.draw();
    defer bench.deinit();
    const app = &bench.app;
    bench.player.devices.dials.choose(4, .diurnal, null);
    const field = app.screen.?.dials.valueBox(4);
    try bench.click(field);
    for ("250") |char| try app.handle(.{ .char = char });
    // Not typed into the command line.
    try testing.expectEqual(0, app.console.line.items.len);
    try app.handle(.{ .key = .enter });
    try testing.expectApproxEqAbs(250, read(&bench, 4), 1e-9);
    try bench.click(field);
    const copied = (try app.copy(testing.allocator)).?;
    defer testing.allocator.free(copied);
    try testing.expectEqualStrings("250", copied);
    try app.paste("99");
    try app.handle(.{ .key = .escape });
    try testing.expectApproxEqAbs(250, read(&bench, 4), 1e-9);
    try bench.click(field);
    try app.paste("-40");
    try app.handle(.blur);
    try testing.expectApproxEqAbs(-40, read(&bench, 4), 1e-9);
    try bench.click(field);
    try app.paste("7");
    try bench.click(app.screen.?.console.box);
    try testing.expectApproxEqAbs(7, read(&bench, 4), 1e-9);
    // An invalid number is not taken.
    try bench.click(field);
    try app.paste("seven");
    try app.handle(.{ .key = .enter });
    try testing.expect(app.screen.?.dials.edit != null);
    try app.handle(.blur);
    try testing.expectApproxEqAbs(7, read(&bench, 4), 1e-9);
}

test "dials: the menus choose an object and a variable" {
    var bench: Bench = undefined;
    try bench.init(1600, 900);
    _ = try bench.app.draw();
    defer bench.deinit();
    const app = &bench.app;
    const dials = &bench.player.devices.dials;
    _ = try bench.player.stage.declare("ship");
    const pane = &app.screen.?.dials;
    try bench.click(pane.menuBox(1));
    _ = try app.draw();
    // The first entry leads to the objects, with the observer first.
    try app.handle(.{ .key = .home });
    try app.handle(.{ .key = .enter });
    try testing.expectEqual(.objects, pane.choice.?.page);
    try app.handle(.{ .key = .end });
    try app.handle(.{ .key = .enter });
    try testing.expectEqualStrings("ship", dials.dials[1].object.?.name);
    // Then the variables of the object are listed.
    try testing.expectEqual(.variables, pane.choice.?.page);
    _ = try app.draw();
    const list = pane.choice.?.list.box;
    try app.handle(.{ .down = .{ .x = list.x + 5, .y = list.y + pane.small_font.height + 2 } });
    try testing.expect(pane.choice == null);
    try testing.expectEqualStrings("ship", dials.dials[1].object.?.name);
    // A click elsewhere closes it.
    try bench.click(pane.menuBox(6));
    try bench.click(pane.knobBox(6));
    try testing.expect(pane.choice == null);
}

test "dials: what changes with each picture is drawn apart" {
    var bench: Bench = undefined;
    try bench.init(1600, 900);
    _ = try bench.app.draw();
    defer bench.deinit();
    const app = &bench.app;
    const stage = &bench.player.stage;
    bench.player.devices.dials.choose(0, .diurnal, null);
    bench.player.devices.dials.choose(1, .date, null);
    _ = try app.draw();
    try testing.expectEqual(null, try app.draw());
    _ = try bench.player.devices.dials.set(stage, 0, 12);
    const canvas = (try app.draw()).?;
    try testing.expectEqual(1, canvas.updated_boxes.?.len);
    try testing.expectEqual(app.screen.?.dials.box, canvas.updated_boxes.?[0]);
    // The clock follows the date.
    _ = try bench.player.devices.dials.set(stage, 1, 2460000);
    try testing.expectEqual(2, (try app.draw()).?.updated_boxes.?.len);
    var buffer: show_clock.Buffer = undefined;
    try testing.expectEqualStrings(show_clock.withJulian(&buffer, 2460000, .computer), app.screen.?.clocks.get(.sky).text());
}

test "dials: turned from another thread" {
    var bench: Bench = undefined;
    try bench.init(1600, 900);
    _ = try bench.app.draw();
    defer bench.deinit();
    const app = &bench.app;
    const dials = &bench.player.devices.dials;
    dials.choose(7, .diurnal, null);
    const before = read(&bench, 7);
    const Box8 = struct {
        fn run(app_there: *App) void {
            // One and a quarter turns, one count at a time.
            for (0..320) |_| app_there.dial_input.add(7, 1, 256);
            app_there.dial_input.add(8, 100, 256);
        }
    };
    const thread = try std.Thread.spawn(.{}, Box8.run, .{app});
    thread.join();
    bench.player.paused = true;
    try app.advance(0.1);
    try testing.expectApproxEqAbs(before + 1.25 * dials_constants.diurnal, read(&bench, 7), 1e-6);
    try testing.expectApproxEqAbs(0.25, dials.dials[7].angle, 1e-9);
    // While they are off, nothing is saved up.
    dials.on = false;
    app.dial_input.add(7, 64, 256);
    try app.advance(0.1);
    dials.on = true;
    try app.advance(0.1);
    try testing.expectApproxEqAbs(before + 1.25 * dials_constants.diurnal, read(&bench, 7), 1e-6);
}

/// Copies the new parts, as the window would show them.
fn copyUpdatedBoxes(window_pixels: []u32, canvas: *const Canvas) void {
    for (canvas.updated_boxes.?) |box| {
        const part = canvas.clipToCanvas(box);
        for (part.top..part.bottom) |y| {
            const from, const to = .{ y * canvas.width + part.left, y * canvas.width + part.right };
            @memcpy(window_pixels[from..to], canvas.pixels[from..to]);
        }
    }
}

test "dials: the window gets the same picture from the parts" {
    var bench: Bench = undefined;
    try bench.init(1600, 900);
    _ = try bench.app.draw();
    defer bench.deinit();
    const app = &bench.app;
    const dials = &bench.player.devices.dials;
    dials.choose(0, .diurnal, null);
    dials.choose(1, .date, null);
    try bench.click(app.screen.?.dials.menuBox(5));
    app.panes_need_redraw = true;
    const canvas = (try app.draw()).?;
    const before = try testing.allocator.dupe(u32, canvas.pixels);
    defer testing.allocator.free(before);
    const window_pixels = try testing.allocator.dupe(u32, before);
    defer testing.allocator.free(window_pixels);
    _ = try dials.turn(&bench.player.stage, 0, 0.2, 1000);
    _ = try dials.set(&bench.player.stage, 1, 2460000);
    _ = try app.draw();
    try testing.expectEqual(3, canvas.updated_boxes.?.len);
    copyUpdatedBoxes(window_pixels, canvas);
    app.panes_need_redraw = true;
    _ = try app.draw();
    try testing.expectEqual(null, canvas.updated_boxes);
    try testing.expect(!std.mem.eql(u32, before, window_pixels));
    try testing.expect(std.mem.eql(u32, canvas.pixels, window_pixels));
}
