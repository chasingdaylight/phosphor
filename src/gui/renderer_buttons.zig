//! The renderer buttons beside the button box: its status, and what can be
//! done about it.
const std = @import("std");

pub const State = enum {
    /// Nobody draws, or it is not yet known who does.
    none,
    begins,
    draws,
    /// It has shown no picture for a while.
    stuck,
    /// It ended or could not start.
    down,
    /// It has no GPU: the window draws the dome itself.
    no_gpu,
};

pub const Status = struct {
    state: State = .none,
    /// Pictures per second.
    rate: u32 = 0,
    /// Something came too late just now.
    late: bool = false,

    /// What to say in place of the picture; null if there is one.
    pub fn absent(status: Status) ?[]const u8 {
        return switch (status.state) {
            .draws, .stuck, .no_gpu => null,
            .none, .begins => "The renderer begins ...",
            .down => "There is no renderer: press RESTART.",
        };
    }
};

/// What the operator asks of the link.
pub const Wish = enum { sync, restart };

pub const Room = [24]u8;

/// In order from the top down.
pub const Renderer = enum {
    state,
    rate,
    sync,
    restart,

    pub fn lit(button: Renderer, status: Status) bool {
        return switch (button) {
            .state => status.state != .none,
            .rate => status.state == .draws,
            .sync => status.late or status.state == .draws,
            .restart => status.state == .begins,
        };
    }

    /// Whether the lamp has the warning color.
    pub fn warns(button: Renderer, status: Status) bool {
        return switch (button) {
            .state => status.state == .stuck or status.state == .down or status.state == .no_gpu,
            .sync => status.late,
            .rate, .restart => false,
        };
    }

    /// Lines of text, the same size as on the system buttons.
    pub fn label(button: Renderer, status: Status, room: *Room) []const u8 {
        return switch (button) {
            .state => switch (status.state) {
                .none, .begins => "RENDER\nBEGINS",
                .draws => "RENDER\nOK",
                .stuck => "RENDER\nSTUCK",
                .down => "RENDER\nDOWN",
                .no_gpu => "RENDER\nBY CPU",
            },
            .rate => if (status.state == .draws) std.mem.print(room, "{d}\nFPS", .{@min(status.rate, 9999)}) catch "FPS" else "-\nFPS",
            .sync => if (status.late) "LATE" else "IN\nSYNC",
            .restart => "RESTART\nRENDER",
        };
    }

    /// What a press asks for; null for buttons that only show something.
    pub fn wish(button: Renderer, status: Status) ?Wish {
        return switch (button) {
            .state, .rate => null,
            .sync => if (status.state == .draws) .sync else null,
            .restart => if (status.state == .no_gpu or status.state == .none) null else .restart,
        };
    }
};
