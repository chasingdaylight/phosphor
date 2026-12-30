const std = @import("std");
const Bench = @import("Bench.zig");
const Stage = @import("../Stage.zig");
const Room = @import("../room_buttons.zig").Room;
const Record = @import("../change.zig").Record;

const testing = std.testing;

const lines = [_][]const u8{
    "declare global ship",
    "declare global crew",
    "declare global spare",
    "adjust ship definition picture ad:cube",
    "adjust crew definition characters 'crew'",
    "adjust spare definition ibid ship",
    "adjust ship membership add crew",
    "adjust ship membership add spare",
    "adjust ship membership remove spare",
    "adjust spare membership add crew",
    "adjust spare membership none",
    "adjust ship focus 1",
    "adjust ship sharp on",
    "adjust ship draw 2",
    "set blink 2 1 0.5 0",
    "adjust ship blink 2",
    "draw stellar ship",
    "goto cartesian 1 2 3 /object ship /until +4",
    "face cartesian 4 5 6 /object ship /until +2",
    "body mars rendering dot",
    "body mars trail on",
    "date rate 10",
    "tour begin",
    "goto cartesian 0 0 5 /until +3",
    "goto relative 0 1 0 /until +6",
    "tour end",
    "attitude relative 90 0 0 /until +5",
    "show message 'welcome' /dome 1",
    "projector beam off",
    "projector lenscover close",
};
const later = [_][]const u8{
    "face stop /object ship",
    "attitude relative rate 1 2 3 /object ship",
    "attitude stop /object ship /until +2",
    "goto relative rate 1 0 0 /object spare",
    "goto stop /object spare /until +1",
    "date step 1 /clock 0.5",
    "goto object mars /until +2",
    "face object vega /object crew",
    "clear /dome 1",
    "save ship",
    "projector beam on",
    "projector lenscover open",
};
const last = [_][]const u8{
    "reset crew",
    "initialize bodies",
    "initialize",
    "erase all",
    "reset",
    "draw stellar ship",
};

/// Applies the recorded changes to the other stage.
fn follow(record: *Record, stage: *const Stage, other: *Stage) !void {
    for (record.list.items) |it| {
        other.advance(it.time);
        try other.change(it.change);
    }
    record.list.clearRetainingCapacity();
    other.advance(stage.now);
}

fn expectSame(stage: *const Stage, other: *const Stage) !void {
    try testing.expectEqual(stage.bodies.items.len, other.bodies.items.len);
    for (stage.bodies.items, other.bodies.items) |*a, *b| {
        errdefer std.debug.print("{s}\n", .{a.name});
        try testing.expectEqualStrings(a.name, b.name);
        for (a.values.values, b.values.values) |one, two| {
            for (one, two) |x, y| try testing.expectApproxEqAbs(x, y, 1e-9 * @max(1, @abs(x)));
        }
        try testing.expectEqualSlices(u32, a.members.items, b.members.items);
        try testing.expectEqual(a.facing == null, b.facing == null);
        if (a.trail) |*trail| try testing.expect(trail.count > 0 and trail.count == b.trail.?.count) else try testing.expect(b.trail == null);
        inline for (.{ "owner", "shape", "draw_frame", "own_brightness", "blink", "builtin", "sky_body", "fixed", "rendering", "attached_to", "focus", "sharp", "passes", "saved" }) |name| {
            try testing.expectEqual(@field(a, name), @field(b, name));
        }
    }
    try testing.expectEqual(stage.tweens.items.len, other.tweens.items.len);
    try testing.expectEqual(stage.tours.items.len, other.tours.items.len);
    try testing.expectEqual(stage.beam_on, other.beam_on);
    try testing.expectEqual(stage.cover.wanted, other.cover.wanted);
    try testing.expectEqual(stage.house, other.house);
    try testing.expectEqual(stage.cove.up, other.cove.up);
}

test "change: a stage that is told every change stays the same" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    const player = &bench.player;
    var record: Record = .{ .gpa = bench.arena.allocator() };
    player.stage.record = &record;
    var other: Stage = try .init(bench.arena.allocator());
    var seen: std.EnumSet(std.meta.Tag(Stage.Change)) = .empty;

    try bench.show("show", "\tdeclare local own\n\tdraw stellar own\n0:01\tend\n");
    try player.stage.change(.{ .sky = .{} });
    for ([_][]const []const u8{ &lines, &later, &last }) |part| {
        for (part) |line| try bench.typeLine(line);
        _ = try player.devices.dials.turn(&player.stage, 0, 0.1, 100);
        for (std.enums.values(Room)) |button| try button.press(player, 1);
        // Exact times, so that both take the same steps.
        for (0..24) |_| {
            try player.advance(player.time + 0.125);
            for (record.list.items) |it| seen.insert(it.change);
            try follow(&record, &player.stage, &other);
            try expectSame(&player.stage, &other);
        }
    }
    try bench.expectNoNotes();
    // Occurs only with background reading.
    seen.insert(.awaited);
    var missing = seen.complement().iterator();
    if (missing.next()) |tag| {
        std.debug.print("not tried: {t}\n", .{tag});
        return error.TestUnexpectedResult;
    }
}
