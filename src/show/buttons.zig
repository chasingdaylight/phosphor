//! What the operator's button box does when it is pressed, and how a show
//! programs it.
const act = @import("Action.zig");
const names = @import("names.zig");
const orbit = @import("orbit.zig");
const apply = @import("apply.zig").apply;
const ButtonBox = @import("ButtonBox.zig");
const Library = @import("Library.zig");
const Player = @import("Player.zig");
const Script = @import("Script.zig");

/// Does what a button of the box is programmed for.
pub fn press(player: *Player, number: u8) error{OutOfMemory}!void {
    if (number == ButtonBox.count) return player.box.nextLevel();
    const cue: Script.Cue = .{ .time = player.stage.now, .until = null, .verb = .buttons, .action = .ignored, .line = 0 };
    player.scope = Player.live;
    switch (player.box.get(number).job) {
        .none => {},
        .level => |level| player.box.level = @max(1, level),
        .pause => if (player.paused) player.goOn() else player.pauseFor(null),
        .play => |name| if (!try player.play(name, player.whereLive(), 1)) try player.note("show not found: {s}", .{name}),
        .object => |it| {
            var action = cue;
            const index = try names.object(player, it.name) orelse return;
            action.action = if (player.stage.bodies.items[index].drawn != null) .{ .erase = it } else .{ .draw = it };
            try apply(player, Player.live, action);
        },
        .body => |it| {
            const index = try names.starOf(player, it.name) orelse return;
            const body = &player.stage.bodies.items[index];
            var action = cue;
            action.action = switch (it.show) {
                .trail => .{ .trail = .{ .name = it.name, .on = body.trail == null } },
                .dot => .{ .body = .{ .name = it.name, .rendering = if (body.rendering == .off) .dot else .off } },
                .orrery => return orbit.toggle(player, it.name, index),
            };
            try apply(player, Player.live, action);
        },
    }
}

/// Changes what the buttons do.
pub fn program(player: *Player, change: act.Buttons, where: Library.Where) error{OutOfMemory}!void {
    const box = &player.box;
    switch (change) {
        .on => box.on = true,
        .off => box.on = false,
        .clear_all => box.buttons.clearRetainingCapacity(),
        .level => |level| box.level = @max(1, level),
        .clear => |it| box.clear(it.level, it.number),
        .label => |it| if (try box.at(player.arena, it.level, it.number)) |button| {
            button.label = it.text;
        },
        .job => |it| if (try box.at(player.arena, it.level, it.number)) |button| {
            button.job = it.job;
            // The file may use a folder the operator is not in.
            if (it.job == .play) button.job = .{ .play = try player.library.absolute(it.job.play, where) };
        },
    }
}
