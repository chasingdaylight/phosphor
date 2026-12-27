//! The buttons beside the button box, for the projector and for the show
//! as a whole. A lamp follows the state itself, whoever changed it.
const apply = @import("apply.zig").apply;
const Player = @import("Player.zig");
const Script = @import("Script.zig");
const Action = @import("Action.zig").Action;
const Verb = @import("words.zig").Verb;

/// What a label may take.
pub const label_columns = 7;
pub const label_rows = 3;

/// From the top down.
pub const System = enum {
    beam,
    lens,
    stop,
    pause,

    /// The lens cover's lamp warns: it is lit while the cover is closed or
    /// closing.
    pub fn lit(button: System, player: *const Player) bool {
        return switch (button) {
            .lens => player.stage.cover.wanted == .closed,
            .beam => player.stage.beam_on,
            .pause => player.paused,
            // Only while it is pressed, which the window knows.
            .stop => false,
        };
    }

    /// Lines of text, at most `label_columns` by `label_rows`.
    pub fn label(button: System, player: *const Player) []const u8 {
        const on = button.lit(player);
        return switch (button) {
            .lens => if (on) "LENS\nCOVER\nCLOSED" else "LENS\nCOVER\nOPEN",
            .beam => if (on) "BEAM\nON" else "BEAM\nOFF",
            .pause => if (on) "PAUSED" else "RUNNING",
            .stop => "STOP &\nRESET",
        };
    }

    /// The same as the commands `projector lenscover`, `projector beam`,
    /// `pause` and `continue`, and `stop` with `reset`.
    pub fn press(button: System, player: *Player) error{OutOfMemory}!void {
        const lit_now = button.lit(player);
        switch (button) {
            .lens => try give(player, .projector, .{ .lens_cover = lit_now }),
            .beam => try give(player, .projector, .{ .beam = !lit_now }),
            .pause => if (lit_now) player.goOn() else player.pauseFor(null),
            .stop => {
                try give(player, .stop, .stop);
                try give(player, .reset, .{ .reset = null });
            },
        }
    }
};

fn give(player: *Player, verb: Verb, action: Action) error{OutOfMemory}!void {
    player.scope = Player.live;
    const cue: Script.Cue = .{ .time = player.stage.now, .until = null, .verb = verb, .action = action, .line = 0 };
    try apply(player, Player.live, cue);
}
