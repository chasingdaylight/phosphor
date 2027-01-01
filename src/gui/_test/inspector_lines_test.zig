const std = @import("std");
const Bench = @import("../../show/_test/Bench.zig");
const History = @import("../../show/History.zig");
const inspector = @import("../inspector_lines.zig");

const testing = std.testing;

test "inspector: the files playing, their objects, and the state" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    const lines = try testing.allocator.create(inspector.Lines);
    defer testing.allocator.destroy(lines);
    lines.* = .{};
    lines.fill(.playing, &bench.player, .{});
    try testing.expectEqual(1, lines.count);
    try testing.expectEqualStrings("nothing playing", lines.get(0));

    try bench.show("park", "0:00\tdeclare local shrub\n0:01\tdeclare global bush\n1:00\tstop\n");
    try bench.player.advance(2);
    lines.fill(.playing, &bench.player, .{});
    try testing.expect(std.mem.startsWith(u8, lines.get(0), "park: cmd "));

    try bench.typeLine("declare local tree");
    lines.fill(.objects, &bench.player, .{});
    var found: [4]bool = @splat(false);
    for (0..lines.count) |index| for (&found, [_][]const u8{ "typed commands", "  tree: no model", "shared by all files", "  bush: no model" }) |*seen, wanted| {
        if (std.mem.eql(u8, lines.get(index), wanted)) seen.* = true;
    };
    try testing.expectEqual([4]bool{ true, true, true, true }, found);

    lines.fill(.frames, &bench.player, .{});
    try testing.expectEqualStrings("Stellar", lines.get(0));
    try testing.expectEqualStrings("  (nothing drawn)", lines.get(1));
    try testing.expect(lines.isFaint(1) and !lines.isFaint(0));
    lines.fill(.galactic, &bench.player, .{});
    try testing.expectEqualStrings("(nothing drawn)", lines.get(0));
    try bench.typeLine("draw obstinate tree");
    lines.fill(.frames, &bench.player, .{});
    try testing.expectEqualStrings("Obstinate", lines.get(2));
    try testing.expectEqualStrings("  tree: no model", lines.get(3));

    lines.fill(.status, &bench.player, .{ .renderer = "Render\nOK", .rate = 60 });
    try testing.expectEqualStrings("Show time: 2.0 s", lines.get(0));
    try testing.expectEqualStrings("Renderer: Render OK, 60 fps", lines.get(lines.count - 1));
}

test "inspector: files that a file started are below it" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    const lines = try testing.allocator.create(inspector.Lines);
    defer testing.allocator.destroy(lines);
    lines.* = .{};
    try bench.show("park", "0:01\tdeclare global bush\n");
    try bench.show("ride", "1:00\tdeclare global rail\n");
    try bench.show("sign", "1:00\tdeclare global post\n");
    const runners = bench.player.runners.items;
    runners[runners.len - 2].parent = @intCast(runners.len - 3);
    try bench.player.advance(2);
    lines.fill(.playing, &bench.player, .{});
    try testing.expectEqual(3, lines.count);
    try testing.expect(std.mem.startsWith(u8, lines.get(0), "sign: cmd "));
    try testing.expectEqualStrings("park: ended", lines.get(1));
    try testing.expect(std.mem.startsWith(u8, lines.get(2), "\x03 ride: cmd "));
}

test "inspector: what is kept to step back, which a reset clears" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    const lines = try testing.allocator.create(inspector.Lines);
    defer testing.allocator.destroy(lines);
    lines.* = .{};
    lines.fill(.history, &bench.player, .{});
    try testing.expectEqualStrings("No history is kept here", lines.get(0));
    const show_history: *History = try .create(testing.allocator, &bench.player);
    defer show_history.destroy();
    lines.fill(.history, &bench.player, .{ .show_history = show_history });
    try testing.expectEqualStrings("Nothing is kept yet", lines.get(0));

    for (0..50) |_| try show_history.advance(bench.player.time + 0.1);
    _ = try show_history.submit(.{ .system = .pause });
    lines.fill(.history, &bench.player, .{ .show_history = show_history });
    try testing.expectEqualStrings("Begins at 0.0 s, show time 0.0 s: program start", lines.get(0));
    try testing.expect(std.mem.startsWith(u8, lines.get(1), "Snapshots: 3, 0.0 of 256 MiB"));
    try testing.expect(std.mem.startsWith(u8, lines.get(3), "Journal: 50 pictures, 1 inputs, "));
    try testing.expectEqualStrings("Can step back over 5.0 s", lines.get(4));
    try testing.expectEqualStrings("At the end of the journal", lines.get(5));
    try testing.expectEqual(9, lines.count);
    try testing.expect(std.mem.startsWith(u8, lines.get(6), "  4.0 s, show time 4.0 s, "));
    try testing.expect(std.mem.startsWith(u8, lines.get(8), "  0.0 s, show time 0.0 s, "));

    for (0..3) |_| _ = try show_history.step(0.1, false);
    lines.fill(.history, &bench.player, .{ .show_history = show_history });
    try testing.expectEqualStrings("3 pictures back, 0.30 s", lines.get(5));

    _ = try show_history.submit(.{ .command = "reset" });
    lines.fill(.history, &bench.player, .{ .show_history = show_history });
    try testing.expectEqualStrings("Begins at 4.7 s, show time 4.7 s: reset", lines.get(0));
    try testing.expect(std.mem.startsWith(u8, lines.get(1), "Snapshots: 1, "));
    try testing.expect(std.mem.startsWith(u8, lines.get(3), "Journal: 0 pictures, 0 inputs, "));
    try testing.expectEqual(7, lines.count);
}
