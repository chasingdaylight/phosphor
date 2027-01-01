const std = @import("std");
const Bench = @import("Bench.zig");

const testing = std.testing;

fn expectClocks(bench: *Bench, render: []const u8, sync: []const u8) !void {
    _ = try bench.app.draw();
    const clocks = &bench.app.screen.?.clocks;
    try testing.expectEqualStrings(render, clocks.get(.render).text());
    try testing.expectEqualStrings(sync, clocks.get(.sync).text());
}

test "clocks: the pictures follow the update rate, and the sync code has its own" {
    var bench: Bench = undefined;
    try bench.init(1600, 900);
    defer bench.deinit();
    const player = &bench.player;
    try player.advance(1.5);
    try expectClocks(&bench, "Render SMPTE 50\n00:00:01:25", "Sync SMPTE 50\n--:--:--:--");
    try player.command("set update 40");
    try expectClocks(&bench, "Render SMPTE 25\n00:00:01:12", "Sync SMPTE 25\n--:--:--:--");
    // Nothing to follow yet.
    var settings = bench.app.theater.settings;
    settings.sync_fps = .@"24";
    try bench.app.setTheater(settings);
    try expectClocks(&bench, "Render SMPTE 25\n00:00:01:12", "Sync SMPTE 24\n--:--:--:--");
    // The same moment, by the frames of each.
    try player.command("synchronize 1:00.5");
    try expectClocks(&bench, "Render SMPTE 25\n00:01:00:12", "Sync SMPTE 24\n00:01:00:12");
    try player.advance(1.75);
    try expectClocks(&bench, "Render SMPTE 25\n00:01:00:18", "Sync SMPTE 24\n00:01:00:18");
    try player.command("set update 20");
    try expectClocks(&bench, "Render SMPTE 50\n00:01:00:37", "Sync SMPTE 24\n00:01:00:18");
    // A new rate in the theater counts at once.
    settings.render_fps = 60;
    settings.sync_fps = .render;
    try bench.app.setTheater(settings);
    try expectClocks(&bench, "Render SMPTE 60\n00:01:00:45", "Sync SMPTE 60\n00:01:00:45");
    settings.sync_fps = .@"25";
    try bench.app.setTheater(settings);
    try player.command("set update 40");
    try expectClocks(&bench, "Render SMPTE 25\n00:01:00:18", "Sync SMPTE 25\n00:01:00:18");
}

test "clocks: a sync code without drop-frame falls behind the show" {
    var bench: Bench = undefined;
    try bench.init(1600, 900);
    defer bench.deinit();
    const player = &bench.player;
    var settings = bench.app.theater.settings;
    settings.sync_fps = .@"29.97";
    try bench.app.setTheater(settings);
    try player.command("synchronize 1:00:00");
    try player.advance(3600);
    try expectClocks(&bench, "Render SMPTE 50\n02:00:00:00", "Sync SMPTE 29.97 DF\n02:00:00;00");
    // It goes on from there.
    settings.sync_dropframe = false;
    try bench.app.setTheater(settings);
    try expectClocks(&bench, "Render SMPTE 50\n02:00:00:00", "Sync SMPTE 29.97 NDF\n02:00:00:00");
    try player.advance(7200);
    _ = try bench.app.draw();
    try testing.expectEqualStrings("Sync SMPTE 29.97 NDF\n02:59:56:12", bench.app.screen.?.clocks.get(.sync).text());
}

test "clocks: the words are written smaller where they would reach into the dome circle" {
    var bench: Bench = undefined;
    try bench.init(1100, 700);
    defer bench.deinit();
    var settings = bench.app.theater.settings;
    settings.sync_fps = .@"29.97";
    settings.sync_dropframe = false;
    try bench.app.setTheater(settings);
    _ = try bench.app.draw();
    const screen = &bench.app.screen.?;
    for (&screen.clocks.values) |*clock| try testing.expect(clock.clearOfDome(clock.font));
    try testing.expectEqualStrings("Sync SMPTE 29.97 NDF\n--:--:--:--", screen.clocks.get(.sync).text());
    try testing.expect(screen.clocks.get(.sync).font.height < screen.font.height);
    // The same words at the height of the window font would reach into it.
    try testing.expect(!screen.clocks.get(.sync).clearOfDome(screen.font));
}

test "clocks: a large window writes the words as tall as the rest" {
    var bench: Bench = undefined;
    try bench.init(2400, 1500);
    defer bench.deinit();
    _ = try bench.app.draw();
    const screen = &bench.app.screen.?;
    for (&screen.clocks.values) |*clock| {
        try testing.expectEqual(screen.font.height, clock.font.height);
        try testing.expect(clock.clearOfDome(clock.font));
    }
}
