//! The star fields among the standard objects, for
//! `../objects/star_fields.zig`.
const naked_eye = @import("star_counts.zig").naked_eye;
const star_fields = @import("../objects/star_fields.zig");

const RandomField = star_fields.RandomField;
const Field = star_fields.Field;

pub const all: Field = .{};
/// To fly among.
pub const in_space: Field = .{ .in_space = true };
pub const visible: Field = .{ .faintest = naked_eye };
pub const contrast_0: Field = .{ .faintest = naked_eye, .dark = naked_eye, .full = 0 };
pub const contrast_05: Field = .{ .faintest = naked_eye, .dark = naked_eye, .full = 0.5 };
pub const contrast_1: Field = .{ .faintest = naked_eye, .dark = naked_eye, .full = 1 };
pub const bright: Field = .{ .full = 1 };

/// How many of the brightest stars move, and for how long.
pub const moving = struct {
    pub const count = 2496;
    pub const millennia = 1000;
};

pub const anywhere: RandomField = .{ .seed = 1, .dots = 2496 };
pub const anywhere_bright: RandomField = .{ .seed = 1, .dots = 2496, .full = 1 };
pub const elsewhere: RandomField = .{ .seed = 2, .dots = 2496 };
pub const elsewhere_bright: RandomField = .{ .seed = 2, .dots = 2496, .full = 1 };

/// The random stars: within how many light years, and the faintest magnitude.
pub const random_radius = 700.0;
pub const random_faintest = 5.4;
