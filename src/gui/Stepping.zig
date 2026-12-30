//! Steps the paused show backward and forward, from the buttons and the jog
//! wheel under the dome and from Alt+Left and Alt+Right. A button that is
//! held repeats.
const App = @import("App.zig");
const usual = @import("../constants/history.zig");

const Stepping = @This();

pub const Step = struct {
    forward: bool,
    /// A second, not a picture.
    long: bool = false,
};

/// The step of the button held down, and the seconds until it repeats.
held: ?Step = null,
wait: f64 = 0,
/// Shift is down: the buttons step by a second.
shift: bool = false,
/// Alt is down: the mouse wheel steps by a picture.
alt: bool = false,
/// The operator was told that a step leaves a wait for a time code, and
/// where the steps back end.
told_wait: bool = false,
told_start: bool = false,

/// Does nothing unless the show stands paused.
pub fn step(stepping: *Stepping, app: *App, wish: Step) error{OutOfMemory}!void {
    const seconds: f64 = if (wish.long) usual.long_step else app.player.pictureSeconds();
    switch (try app.past.step(seconds, wish.forward)) {
        .not_paused => return,
        .at_start => if (!stepping.told_start) {
            stepping.told_start = true;
            try app.console.appendOutput(.answer, "This is as far back as the steps go: to the last reset, or to the start of the program.");
        },
        .moved => if (wish.forward and !stepping.told_wait and app.past.waitsForCode()) {
            stepping.told_wait = true;
            try app.console.appendOutput(.answer, "A step forward does not end the wait for a time code.");
        },
    }
    app.stale = true;
    app.touched = true;
}

/// The jog wheel turned clockwise by `turns`.
pub fn jog(stepping: *Stepping, app: *App, turns: f64) error{OutOfMemory}!void {
    _ = stepping;
    if (!try app.past.turnWheel(turns)) return;
    app.stale = true;
    app.touched = true;
}

/// A step button went down.
pub fn press(stepping: *Stepping, app: *App, forward: bool) error{OutOfMemory}!void {
    stepping.held = .{ .forward = forward, .long = stepping.shift };
    stepping.wait = usual.repeat_delay;
    try stepping.step(app, stepping.held.?);
}

pub fn release(stepping: *Stepping) void {
    stepping.held = null;
}

/// `seconds` have passed: repeats the step of a button that is still down.
pub fn pass(stepping: *Stepping, app: *App, seconds: f64) error{OutOfMemory}!void {
    const held = stepping.held orelse return;
    stepping.wait -= seconds;
    if (stepping.wait > 0) return;
    stepping.wait = usual.repeat_period;
    try stepping.step(app, held);
}
