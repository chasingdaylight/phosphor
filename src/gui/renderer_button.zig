//! The renderer button beside the button box: it shows the state, and a press
//! starts another renderer.
const CatchUp = @import("CatchUp.zig");

pub const State = enum {
    /// Nobody draws, or it is not yet known who does.
    none,
    begins,
    draws,
    /// The same, while the show runs fast to the present.
    forwards,
    /// It has shown no picture for a while.
    stuck,
    /// It ended or could not start.
    down,
    /// It has no GPU: the window draws the dome itself.
    no_gpu,

    /// What to say in place of the picture; null if there is one.
    pub fn absent(state: State) ?[]const u8 {
        return switch (state) {
            .draws, .forwards, .stuck, .no_gpu => null,
            .none, .begins => "The renderer begins ...",
            .down => "There is no renderer: press RENDER.",
        };
    }

    /// What to show while the show may be running fast.
    pub fn during(state: State, catch_up: *const CatchUp) State {
        return if (state == .draws and catch_up.runs()) .forwards else state;
    }

    pub fn lit(state: State) bool {
        return state != .none;
    }

    /// Whether the lamp has the warning color.
    pub fn warns(state: State) bool {
        return state == .stuck or state == .down or state == .no_gpu;
    }

    /// Lines of text, the same size as on the system buttons.
    pub fn label(state: State) []const u8 {
        return switch (state) {
            .none, .begins => "RENDER\nBEGINS",
            .draws => "RENDER\nOK",
            .forwards => "FAST\nFORWARD",
            .stuck => "RENDER\nSTUCK",
            .down => "RENDER\nDOWN",
            .no_gpu => "RENDER\nBY CPU",
        };
    }

    /// Whether a press starts another renderer.
    pub fn restarts(state: State) bool {
        return state != .no_gpu and state != .none;
    }
};
