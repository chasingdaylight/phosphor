//! The buttons beside the button box, for the projector and the whole show. A
//! lamp follows the state itself, whoever changed it.
const apply = @import("apply.zig").apply;
const Player = @import("Player.zig");
const Script = @import("Script.zig");
const Action = @import("Action.zig").Action;
const Verb = @import("keywords.zig").Verb;

/// Size limit of a label.
pub const label_columns = 7;
pub const label_rows = 3;

/// From the top down.
pub const System = enum {
    beam,
    lens,
    stop,
    pause,

    /// The lens cover lamp is a warning: lit while the cover is closed or
    /// closing.
    pub fn lit(button: System, player: *const Player) bool {
        return switch (button) {
            .lens => player.stage.cover.wanted == .closed,
            .beam => player.stage.beam_on,
            .pause => player.paused,
            // Lit only while pressed, which the window knows.
            .stop => false,
        };
    }

    /// Lines of text, at most `label_columns` by `label_rows`.
    pub fn label(button: System, player: *const Player) []const u8 {
        const on = button.lit(player);
        return switch (button) {
            .lens => if (on) "Lens\nCover\nClosed" else "Lens\nCover\nOpen",
            .beam => if (on) "Beam\nOn" else "Beam\nOff",
            .pause => if (on) "Paused" else "Running",
            .stop => "Stop &\nReset",
        };
    }

    /// Same as the commands `projector lenscover`, `projector beam`, `pause` and
    /// `continue`, and `stop` with `reset`.
    pub fn press(button: System, player: *Player) error{OutOfMemory}!void {
        const lit_now = button.lit(player);
        switch (button) {
            .lens => try applyCommand(player, .projector, .{ .lens_cover = lit_now }),
            .beam => try applyCommand(player, .projector, .{ .beam = !lit_now }),
            .pause => if (lit_now) player.resumeShow() else player.pauseFor(null),
            .stop => {
                try applyCommand(player, .stop, .stop);
                try applyCommand(player, .reset, .{ .reset = null });
            },
        }
    }
};

fn applyCommand(player: *Player, verb: Verb, action: Action) error{OutOfMemory}!void {
    player.scope = Player.live;
    const cue: Script.Cue = .{ .time = player.stage.now, .until = null, .verb = verb, .action = action, .line = 0 };
    try apply(player, Player.live, cue);
}
