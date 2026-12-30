//! Steps the paused show backward and forward, from the buttons and the jog
//! wheel under the dome and from Alt+Left and Alt+Right. A button that is
//! held repeats.
const App = @import("App.zig");
const history_constants = @import("../constants/history.zig");

const Stepping = @This();

pub const Step = struct {
    forward: bool,
    /// A second, not a picture.
    long: bool = false,
};

/// The step of the button held down, and the seconds until it repeats.
repeat_step: ?Step = null,
repeat_timer: f64 = 0,
/// Shift is down: the buttons step by a second.
shift: bool = false,
/// Alt is down: the mouse wheel steps by a picture.
alt: bool = false,
/// The operator was told that a step leaves a wait for a time code, and
/// where the steps back end.
wait_notice_shown: bool = false,
start_notice_shown: bool = false,

/// Does nothing unless the show stands paused.
pub fn step(stepping: *Stepping, app: *App, requested: Step) error{OutOfMemory}!void {
    const seconds: f64 = if (requested.long) history_constants.long_step else app.player.pictureSeconds();
    switch (try app.show_history.step(seconds, requested.forward)) {
        .not_paused => return,
        .at_start => if (!stepping.start_notice_shown) {
            stepping.start_notice_shown = true;
            try app.console.appendOutput(.answer, "This is as far back as the steps go: to the last reset, or to the start of the program.");
        },
        .moved => if (requested.forward and !stepping.wait_notice_shown and app.show_history.waitsForCode()) {
            stepping.wait_notice_shown = true;
            try app.console.appendOutput(.answer, "A step forward does not end the wait for a time code.");
        },
    }
    app.dome_needs_redraw = true;
    app.panes_need_redraw = true;
}

/// The jog wheel turned clockwise by `turns`.
pub fn jog(stepping: *Stepping, app: *App, turns: f64) error{OutOfMemory}!void {
    _ = stepping;
    if (!try app.show_history.turnWheel(turns)) return;
    app.dome_needs_redraw = true;
    app.panes_need_redraw = true;
}

/// A step button went down.
pub fn press(stepping: *Stepping, app: *App, forward: bool) error{OutOfMemory}!void {
    stepping.repeat_step = .{ .forward = forward, .long = stepping.shift };
    stepping.repeat_timer = history_constants.repeat_delay;
    try stepping.step(app, stepping.repeat_step.?);
}

pub fn release(stepping: *Stepping) void {
    stepping.repeat_step = null;
}

/// `seconds` have passed: repeats the step of a button that is still down.
pub fn advance(stepping: *Stepping, app: *App, seconds: f64) error{OutOfMemory}!void {
    const held = stepping.repeat_step orelse return;
    stepping.repeat_timer -= seconds;
    if (stepping.repeat_timer > 0) return;
    stepping.repeat_timer = history_constants.repeat_period;
    try stepping.step(app, held);
}
