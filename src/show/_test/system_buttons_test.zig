const std = @import("std");
const Bench = @import("Bench.zig");
const system_buttons = @import("../system_buttons.zig");
const System = system_buttons.System;

const testing = std.testing;

fn expectLit(bench: *Bench, lens: bool, beam: bool) !void {
    try testing.expectEqual(lens, System.lens.lit(&bench.player));
    try testing.expectEqual(beam, System.beam.lit(&bench.player));
}

test "system buttons: lamps follow the commands, and a press does the same" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    try expectLit(&bench, false, true);
    try bench.typeLine("projector lenscover close");
    try expectLit(&bench, true, true);
    try bench.typeLine("projector beam off");
    try expectLit(&bench, true, false);
    try System.lens.press(&bench.player);
    try expectLit(&bench, false, false);
    try testing.expectEqual(.open, bench.player.stage.cover.wanted);
    try System.beam.press(&bench.player);
    try expectLit(&bench, false, true);
    try System.lens.press(&bench.player);
    try System.beam.press(&bench.player);
    try expectLit(&bench, true, false);
    // A reset moves neither.
    try bench.typeLine("reset");
    try expectLit(&bench, true, false);
    try bench.expectNoNotes();
}

test "system buttons: run and pause, stop and reset" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    const player = &bench.player;
    try testing.expect(!System.pause.lit(player));
    try bench.typeLine("pause");
    try testing.expect(System.pause.lit(player));
    try System.pause.press(player);
    try testing.expect(!System.pause.lit(player));
    try System.pause.press(player);
    try testing.expect(player.paused);

    try bench.show("x", "\tset brightness 20\n9:00\tend\n");
    try bench.typeLine("continue");
    try player.advance(1);
    try testing.expectEqual(1, player.playingCount());
    try testing.expectEqual(20, bench.get("", .brightness)[0]);
    try System.pause.press(player);
    try System.stop.press(player);
    try testing.expectEqual(0, player.playingCount());
    try testing.expect(!player.paused);
    try testing.expect(bench.get("", .brightness)[0] != 20);
    try testing.expect(!System.stop.lit(player));
    try bench.expectNoNotes();
}

test "system buttons: the labels fit" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    for ([_][]const u8{ "", "pause", "projector beam off", "projector lenscover close" }) |line| {
        try bench.typeLine(line);
        for (std.enums.values(System)) |button| {
            var rows: usize = 0;
            var words = std.mem.splitScalar(u8, button.label(&bench.player), '\n');
            while (words.next()) |row| : (rows += 1) try testing.expect(row.len <= system_buttons.label_columns);
            try testing.expect(rows <= system_buttons.label_rows);
        }
    }
}
