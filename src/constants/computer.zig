//! The Sun Ultra 5 on the desk of the operator, with a tape drive, a box with a
//! display, and a modem on it, as in a photo of the theater in Dayton. Meters.
//! Size from the hardware specifications in the Sun System Handbook (43.6 by
//! 11.2 by 43.0 cm); the places on the front are measured in its front view,
//! <https://dogemicrosystems.ca/pub/Sun/System_Handbook/Sun_syshbk_V3.4/Systems/U5/component.front.html>.
//! The maker's sign is only hinted at.

const console = @import("console.zig");
const shade = console.shade;
const beige = console.beige;
const plain = [3]f32{ 1, 1, 1 };

pub const side = -0.67;
pub const back = 0.27;
pub const half_width = 0.218;
pub const half_depth = 0.215;
pub const height = 0.112;

/// The front, in the units of that view: right from the left edge and down
/// from the top.
pub const units_wide = 470.0;
pub const units_high = 118.0;
/// How far something stands out from the front, per step.
pub const step = 0.0006;

pub const Color = enum { case, pale, line, recess, dark, violet, blue, red, lit };
/// The shade and tint of a color.
pub fn look(color: Color) struct { f32, [3]f32 } {
    return switch (color) {
        .case => .{ shade.case, beige },
        .pale => .{ 1.2 * shade.case, beige },
        .line => .{ 0.45 * shade.case, beige },
        .recess => .{ 0.65 * shade.case, beige },
        .dark => .{ 0.4 * shade.dark, plain },
        .violet => .{ 0.6 * shade.pad, console.violet },
        .blue => .{ 0.5 * shade.pad, console.blue },
        .red => .{ shade.pad, console.red },
        .lit => .{ shade.button_lit, console.green },
    };
}

/// `out` is in steps.
pub const Patch = struct { x: [2]f32, y: [2]f32, out: f32 = 1, color: Color };

pub const patches = [_]Patch{
    // The sign and the model.
    .{ .x = .{ 13, 21 }, .y = .{ 27, 35 }, .color = .violet },
    .{ .x = .{ 22, 30 }, .y = .{ 27, 35 }, .color = .violet },
    .{ .x = .{ 13, 21 }, .y = .{ 36, 44 }, .color = .violet },
    .{ .x = .{ 22, 30 }, .y = .{ 36, 44 }, .color = .violet },
    .{ .x = .{ 35, 69 }, .y = .{ 29, 42 }, .color = .violet },
    .{ .x = .{ 93, 140 }, .y = .{ 29, 43 }, .color = .pale },
    .{ .x = .{ 97, 125 }, .y = .{ 32, 40 }, .out = 2, .color = .blue },
    .{ .x = .{ 129, 136 }, .y = .{ 32, 40 }, .out = 2, .color = .red },
    // The floppy drive: its slot, lever, and button.
    .{ .x = .{ 155, 258 }, .y = .{ 9, 61 }, .color = .line },
    .{ .x = .{ 157, 256 }, .y = .{ 11, 59 }, .out = 2, .color = .case },
    .{ .x = .{ 157, 256 }, .y = .{ 25, 32 }, .out = 3, .color = .dark },
    .{ .x = .{ 157, 256 }, .y = .{ 43, 47 }, .out = 3, .color = .recess },
    .{ .x = .{ 190, 221 }, .y = .{ 47, 58 }, .out = 3, .color = .recess },
    .{ .x = .{ 231, 246 }, .y = .{ 52, 59 }, .out = 4, .color = .line },
    .{ .x = .{ 232, 245 }, .y = .{ 53, 58 }, .out = 6, .color = .pale },
    // The CD drive: its tray, the socket and wheel for headphones, a light, and
    // two buttons.
    .{ .x = .{ 270, 437 }, .y = .{ 9, 59 }, .color = .line },
    .{ .x = .{ 272, 435 }, .y = .{ 11, 57 }, .out = 2, .color = .case },
    .{ .x = .{ 278, 429 }, .y = .{ 13, 40 }, .out = 3, .color = .line },
    .{ .x = .{ 280, 427 }, .y = .{ 15, 38 }, .out = 4, .color = .pale },
    .{ .x = .{ 290, 297 }, .y = .{ 45, 52 }, .out = 3, .color = .dark },
    .{ .x = .{ 306, 321 }, .y = .{ 46, 51 }, .out = 3, .color = .recess },
    .{ .x = .{ 377, 382 }, .y = .{ 47, 50 }, .out = 3, .color = .lit },
    .{ .x = .{ 389, 404 }, .y = .{ 45, 52 }, .out = 3, .color = .line },
    .{ .x = .{ 390, 403 }, .y = .{ 46, 51 }, .out = 5, .color = .pale },
    .{ .x = .{ 408, 425 }, .y = .{ 45, 52 }, .out = 3, .color = .line },
    .{ .x = .{ 409, 424 }, .y = .{ 46, 51 }, .out = 5, .color = .pale },
    // The power button and its light.
    .{ .x = .{ 444, 460 }, .y = .{ 31, 39 }, .color = .recess },
    .{ .x = .{ 448, 456 }, .y = .{ 27, 43 }, .color = .recess },
    .{ .x = .{ 446, 458 }, .y = .{ 29, 41 }, .color = .recess },
    .{ .x = .{ 448, 456 }, .y = .{ 31, 39 }, .out = 5, .color = .pale },
    .{ .x = .{ 447, 457 }, .y = .{ 20, 23 }, .color = .lit },
    // The gap above the lower part.
    .{ .x = .{ 0, 470 }, .y = .{ 70, 73 }, .out = 0.5, .color = .dark },
};

/// Below, the case is a grille between two violet feet.
pub const lower = 72.0;
pub const inset = 0.006;
pub const lower_shade = 0.85 * shade.case;
pub const foot = struct {
    pub const wide = 78.0;
    pub const depth = 0.07;
    pub const out = 0.004;
    /// Half of how much wider they are than in the view.
    pub const wider = 0.002;
};
pub const holes = struct {
    pub const first = 87.0;
    pub const pitch = 17.3;
    pub const columns = 17;
    pub const top = 81.0;
    pub const row = 7.2;
    pub const rows = 5;
    pub const half = 2.6;
};

/// Something on the front of a box, to the left and up from its middle.
pub const Fitting = struct { at: [2]f64, half: [2]f32, shade: f32, tint: [3]f32 };
/// A box on the computer: its middle from that of the computer.
pub const Box = struct { at: [2]f64, half: [3]f32, shade: f32, tint: [3]f32, fittings: []const Fitting };
pub const fitting_half_depth = 0.001;

/// From the bottom to the top.
pub const stack = [_]Box{
    // The tape drive, with a label, a button, and the slot.
    .{ .at = .{ 0.098, 0.07 }, .half = .{ 0.12, 0.13, 0.026 }, .shade = 0.85 * shade.case, .tint = beige, .fittings = &.{
        .{ .at = .{ 0.055, 0.004 }, .half = .{ 0.03, 0.016 }, .shade = 1.2 * shade.case, .tint = .{ 0.75, 0.85, 1.1 } },
        .{ .at = .{ -0.015, 0.008 }, .half = .{ 0.007, 0.007 }, .shade = shade.pad, .tint = console.red },
        .{ .at = .{ -0.07, 0 }, .half = .{ 0.004, 0.018 }, .shade = shade.dark, .tint = plain },
    } },
    // The box with a green display and a red panel.
    .{ .at = .{ 0.15, 0.085 }, .half = .{ 0.075, 0.11, 0.027 }, .shade = 0.75 * shade.case, .tint = plain, .fittings = &.{
        .{ .at = .{ 0.03, 0.006 }, .half = .{ 0.025, 0.008 }, .shade = 2, .tint = .{ 0.35, 0.6, 0.2 } },
        .{ .at = .{ -0.035, 0 }, .half = .{ 0.03, 0.017 }, .shade = shade.case, .tint = .{ 1, 0.18, 0.08 } },
    } },
    // The modem, with a dark window and a light.
    .{ .at = .{ 0.185, 0.1 }, .half = .{ 0.052, 0.08, 0.016 }, .shade = 0.95 * shade.case, .tint = plain, .fittings = &.{
        .{ .at = .{ 0, 0 }, .half = .{ 0.036, 0.008 }, .shade = 0.5 * shade.dark, .tint = plain },
        .{ .at = .{ 0.02, 0 }, .half = .{ 0.002, 0.0015 }, .shade = shade.button_lit, .tint = console.red },
    } },
};
