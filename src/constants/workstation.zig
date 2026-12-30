//! The monitor and keyboard of the workstation, on the desk of the operator; the
//! mouse is in `mouse.zig`. Meters, from the same photo as `computer.zig`; the keys are those
//! of a Sun Type 6 keyboard, whose other sizes are estimates.

const console = @import("console.zig");
const shade = console.shade;
const cream = console.cream;
const plain = [3]f32{ 1, 1, 1 };
const gray = [3]f32{ 0.9, 0.9, 1 };

const Piece = @import("../theater/MonitorPiece.zig");
const MonitorRearPart = @import("../theater/MonitorRearPart.zig");
const Pane = @import("../theater/MonitorPane.zig");

pub const monitor = struct {
    /// Of its front.
    pub const back = 0.39;
    /// The front, and what is behind it: how deep, and how much narrower.
    pub const half = [3]f32{ 0.205, 0.04, 0.18 };
    pub const behind = [_]MonitorRearPart{
        .{ .depth = 0.12, .inset = 0.014 },
        .{ .depth = 0.12, .inset = 0.055 },
        .{ .depth = 0.06, .inset = 0.085 },
    };
    pub const behind_shade = 0.9 * shade.case;
    /// From the desk to the case.
    pub const foot = 0.06;
    /// The picture is four to three, a little above the middle.
    pub const screen = [2]f32{ 0.163, 0.122 };
    pub const screen_up = 0.012;
    /// The slope from the front to the glass.
    pub const slope = 0.008;
    pub const glass = 0.001;

    pub const pieces = [_]Piece{
        // The foot and the neck.
        .{ .out = -0.13, .up = 0, .half = .{ 0.125, 0.12, 0.009 }, .shade = 0.9 * shade.case, .tint = cream },
        .{ .out = -0.13, .up = 0.018, .half = .{ 0.085, 0.085, 0.01 }, .shade = 0.8 * shade.case, .tint = cream },
        .{ .out = -0.12, .up = 0.038, .half = .{ 0.13, 0.115, 0.011 }, .shade = 0.95 * shade.case, .tint = cream },
        // The lip below the front, with a button and a light.
        .{ .out = 0.002, .up = foot - 0.012, .half = .{ 0.13, 0.004, 0.014 }, .shade = 0.95 * shade.case, .tint = cream },
        .{ .side = -0.095, .out = 0.006, .up = foot - 0.004, .half = .{ 0.008, 0.001, 0.004 }, .shade = 0.7 * shade.case, .tint = cream },
        .{ .side = -0.08, .out = 0.006, .up = foot - 0.001, .half = .{ 0.0015, 0.001, 0.0015 }, .shade = shade.button_lit, .tint = console.green },
        // The name.
        .{ .out = 0, .up = foot + 0.024, .half = .{ 0.013, 0.0006, 0.003 }, .shade = 0.35 * shade.case, .tint = plain },
    };

    pub const panes = [_]Pane{
        // The slope to the glass: lit from above, so lighter at the bottom.
        .{ .level = 0, .at = .{ 0, 0 }, .half = .{ screen[0] + slope, screen[1] + slope }, .shade = 0.45 * shade.case, .tint = cream },
        .{ .level = 0.2, .at = .{ 0, -screen[1] - slope / 2.0 }, .half = .{ screen[0] + slope, slope / 2.0 }, .shade = 1.3 * shade.case, .tint = cream },
        .{ .level = 1, .at = .{ 0, 0 }, .half = screen, .shade = shade.screen, .tint = plain },
        // The command window: its frame, title, text, and cursor. A frame is
        // behind its window.
        .{ .level = 1.5, .at = .{ 0.055, 0.028 }, .half = .{ 0.097 + frame_width, 0.076 + frame_width }, .shade = shade.title, .tint = gray },
        .{ .level = 2, .at = .{ 0.055, 0.028 }, .half = .{ 0.097, 0.076 }, .shade = shade.window, .tint = gray },
        .{ .level = 3, .at = .{ 0.055, 0.098 }, .half = .{ 0.097, 0.0065 }, .shade = shade.title, .tint = gray },
        .{ .level = 3, .at = .{ 0.092, 0.074 }, .half = .{ 0.046, 0.0025 }, .shade = shade.text, .tint = console.green },
        .{ .level = 3, .at = .{ 0.078, 0.06 }, .half = .{ 0.06, 0.0025 }, .shade = shade.text, .tint = console.green },
        .{ .level = 3, .at = .{ 0.087, 0.045 }, .half = .{ 0.051, 0.0025 }, .shade = shade.text, .tint = console.green },
        .{ .level = 3, .at = .{ 0.083, 0.031 }, .half = .{ 0.055, 0.0025 }, .shade = shade.text, .tint = console.green },
        .{ .level = 3, .at = .{ 0.133, 0.016 }, .half = .{ 0.0045, 0.0045 }, .shade = shade.text, .tint = console.green },
        // The panel of the projector: beam, lens cover, power, and phosphor.
        .{ .level = 1.5, .at = .{ -0.101, 0.016 }, .half = .{ 0.051 + frame_width, 0.088 + frame_width }, .shade = shade.title, .tint = gray },
        .{ .level = 2, .at = .{ -0.101, 0.016 }, .half = .{ 0.051, 0.088 }, .shade = shade.window, .tint = gray },
        .{ .level = 3, .at = .{ -0.101, 0.098 }, .half = .{ 0.051, 0.0065 }, .shade = shade.title, .tint = gray },
        .{ .level = 3, .at = .{ -0.078, -0.016 }, .half = .{ 0.0165, 0.0105 }, .shade = shade.button_lit, .tint = console.green },
        .{ .level = 3, .at = .{ -0.124, -0.016 }, .half = .{ 0.0165, 0.0105 }, .shade = shade.button_lit, .tint = gray },
        .{ .level = 3, .at = .{ -0.078, -0.052 }, .half = .{ 0.0165, 0.0105 }, .shade = shade.button_lit, .tint = console.blue },
        .{ .level = 3, .at = .{ -0.124, -0.052 }, .half = .{ 0.0165, 0.0105 }, .shade = shade.button_lit, .tint = console.green },
        // The window below.
        .{ .level = 1.5, .at = .{ 0.055, -0.08 }, .half = .{ 0.097 + frame_width, 0.024 + frame_width }, .shade = shade.title, .tint = gray },
        .{ .level = 2, .at = .{ 0.055, -0.08 }, .half = .{ 0.097, 0.024 }, .shade = shade.window, .tint = gray },
    };

    /// How much wider the frame behind a window is, on each side.
    const frame_width = 0.0025;
};

pub const keyboard = struct {
    pub const back = 0.55;
    pub const half = [3]f32{ 0.238, 0.066, 0.012 };
    pub const body_shade = 0.75 * shade.case;
    pub const rest = 0.026;
    pub const rest_half_height = 0.008;
    /// From one key to the next, and the gap between groups of keys.
    pub const pitch = 0.0183;
    pub const gap = 0.006;
    /// Half the space between two keys.
    pub const space = 0.0012;
    pub const key_height = 0.004;
    /// The far row stands apart, and all are a little toward the operator.
    pub const far_row = 0.004;
    pub const nearer = 0.003;
    /// The widths of the keys in the main group, from the far row on; 0 is a
    /// gap of half a key.
    pub const rows = [_][]const f32{
        &.{ 1, 0, 0, 1, 1, 1, 1, 0, 1, 1, 1, 1, 0, 1, 1, 1, 1 },
        &.{ 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2 },
        &.{ 1.5, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1.5 },
        &.{ 1.75, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2.25 },
        &.{ 2.25, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2.75 },
        &.{ 1.25, 1.25, 1.25, 6.25, 1.25, 1.25, 1.25, 1.25 },
    };
    pub const main_wide = 15;
    /// Which keys the groups on the sides have, by row.
    pub const left = [_][]const u8{ "##", "##", "##", "##", "##", "##" };
    pub const middle = [_][]const u8{ "###", "###", "###", "   ", " # ", "###" };
    pub const right = [_][]const u8{ "####", "####", "####", "####", "####", "####" };
};
