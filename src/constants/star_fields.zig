//! The star fields among the standard objects, for
//! `../objects/star_fields.zig`.
const naked_eye = @import("star_counts.zig").naked_eye;
const star_fields = @import("../objects/star_fields.zig");

const Chance = star_fields.Chance;
const Field = star_fields.Field;

pub const all: Field = .{};
/// As bright as they are, seen from anywhere among them.
pub const in_space: Field = .{ .in_space = full_in_space };
pub const visible: Field = .{ .faintest = naked_eye };
pub const contrast_0: Field = .{ .faintest = naked_eye, .dark = naked_eye, .full = 0 };
pub const contrast_05: Field = .{ .faintest = naked_eye, .dark = naked_eye, .full = 0.5 };
pub const contrast_1: Field = .{ .faintest = naked_eye, .dark = naked_eye, .full = 1 };
pub const bright: Field = .{ .full = 1 };

/// The magnitude that a depth-cued star is seen with when it is at full
/// brightness. Such light is in true proportion, a magnitude being a factor
/// of 2.5, so that brighter ones are cut to it.
const full_in_space = 0.35;

/// How many stars move, the brightest ones, and for how long.
pub const moving = struct {
    pub const count = 2496;
    pub const millennia = 1000;
};

pub const anywhere: Chance = .{ .seed = 1, .dots = 2496 };
pub const anywhere_bright: Chance = .{ .seed = 1, .dots = 2496, .full = 1 };
pub const elsewhere: Chance = .{ .seed = 2, .dots = 2496 };
pub const elsewhere_bright: Chance = .{ .seed = 2, .dots = 2496, .full = 1 };

/// Light years within which the random stars are, and the magnitude of the
/// faintest.
pub const random_radius = 700.0;
pub const random_faintest = 5.4;
