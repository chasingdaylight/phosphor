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
    pub fn placeholderMessage(state: State) ?[]const u8 {
        return switch (state) {
            .draws, .forwards, .stuck, .no_gpu => null,
            .none, .begins => "The renderer begins ...",
            .down => "There is no renderer: press Render.",
        };
    }

    /// What to show while the show may be running fast.
    pub fn withCatchUp(state: State, catch_up: *const CatchUp) State {
        return if (state == .draws and catch_up.isRunning()) .forwards else state;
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
            .none, .begins => "Render\nBegins",
            .draws => "Render\nOK",
            .forwards => "Fast\nForward",
            .stuck => "Render\nStuck",
            .down => "Render\nDown",
            .no_gpu => "Render\nby CPU",
        };
    }

    /// Whether a press starts another renderer.
    pub fn restarts(state: State) bool {
        return state != .no_gpu and state != .none;
    }
};
