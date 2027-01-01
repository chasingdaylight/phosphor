//! Checks that a player returns to a snapshot: what the operator does is a
//! list of steps, and playing them again from the snapshot must give the
//! state that playing them once gave.
const std = @import("std");
const Bench = @import("Bench.zig");
const expect_same = @import("expect_same.zig");
const Player = @import("../Player.zig");
const Room = @import("../room_buttons.zig").Room;
const Snapshot = @import("../Snapshot.zig");

const testing = std.testing;

pub const Step = union(enum) {
    /// Seconds of operator time, a picture at a time.
    pass: f64,
    /// A typed command.
    enter: []const u8,
    /// Starts a show from its text, which must have no refused line.
    show: struct { name: []const u8, text: []const u8 },
    /// Starts a show file.
    play: []const u8,
    /// A button of the button box.
    press: u8,
    room: Room,
    dial: struct { index: usize, turns: f64 },
    /// One picture forward while paused.
    step,
    expect: *const fn (*const Player) anyerror!void,
};

pub const Case = struct {
    steps: []const Step,
    /// The folder of the show files, if any are played.
    root: ?[]const u8 = null,
};

/// Seconds between two calls of `advance`.
const picture = 1.0 / 30.0;

/// What the operator does after the snapshot and before returning to it:
/// all of it must be undone.
const detour = [_]Step{
    .{ .enter = "declare global detour" },
    .{ .enter = "draw stellar detour" },
    .{ .enter = "goto cartesian 5 5 5 /until +3" },
    .{ .enter = "adjust nobody brightness 5" },
    .{ .enter = "body venus trail on" },
    .{ .enter = "buttons 2 3 pause" },
    .{ .enter = "show message 'detour'" },
    .{ .enter = "set blink 7 2 1 0" },
    .{ .room = .strobe },
    .{ .enter = "continue" },
    .{ .pass = 2.5 },
    .{ .enter = "reset" },
    .{ .enter = "stop" },
    .{ .enter = "date step 3 days /clock 0.5" },
    .{ .pass = 1.25 },
};

fn begin(bench: *Bench, case: Case) !void {
    try bench.init();
    const root = case.root orelse return;
    bench.library.setFolders(root, root, &.{});
    bench.player.updateLocation(bench.player.site);
}

pub fn run(bench: *Bench, steps: []const Step) !void {
    const player = &bench.player;
    for (steps) |step| switch (step) {
        .pass => |seconds| {
            const to = player.time + seconds;
            while (player.time < to) try player.advance(@min(to, player.time + picture));
        },
        .enter => |line| try bench.typeLine(line),
        .show => |it| {
            try bench.show(it.name, it.text);
            const problems = player.runners.items[player.runners.items.len - 1].script.problems;
            for (problems) |problem| std.debug.print("{s}, line {d}: {s}\n", .{ it.name, problem.line, problem.message });
            try testing.expectEqual(0, problems.len);
        },
        .play => |name| try testing.expect(try player.play(name, player.whereLive(), 1)),
        .press => |number| try player.press(number),
        .room => |button| try button.press(player, player.taper),
        .dial => |it| try testing.expect(try player.devices.dials.turn(&player.stage, it.index, it.turns, 100)),
        .step => try player.stepPaused(player.pictureSeconds()),
        .expect => |check| try check(player),
    };
}

/// With the snapshot taken before each step in turn.
pub fn expectReturns(case: Case) !void {
    var straight: Bench = undefined;
    try begin(&straight, case);
    defer straight.deinit();
    try run(&straight, case.steps);
    for (0..case.steps.len) |mark| {
        errdefer std.debug.print("snapshot before step {d}\n", .{mark});
        var before: Bench = undefined;
        try begin(&before, case);
        defer before.deinit();
        try run(&before, case.steps[0..mark]);
        var back: Bench = undefined;
        try begin(&back, case);
        defer back.deinit();
        try run(&back, case.steps[0..mark]);
        var snapshot: Snapshot = try .take(testing.allocator, &back.player);
        defer snapshot.deinit(testing.allocator);
        try testing.expect(snapshot.bytes() > @sizeOf(Snapshot));
        var spare = Snapshot.blank();
        // Twice from the same snapshot.
        for (0..2) |_| {
            try run(&back, case.steps[mark..]);
            try run(&back, &detour);
            try snapshot.restore(&back.player, &spare);
            try expect_same.players(&before.player, &back.player);
        }
        try run(&back, case.steps[mark..]);
        try expect_same.players(&straight.player, &back.player);
    }
}
