//! The display: the electron beam's spot and the phosphor it lights, for
//! `../render/beam.zig`, `../render/tone.zig` and the shaders. All are our own
//! guesses, to be set against a recollection of the dome: no measured ones
//! are known.

/// Core radius (sigma) of the sharp spot, as a fraction of the image
/// size.
pub const sharp_sigma = 0.00018;
/// In pixels, what the sharp spot counts as in a picture too coarse for it.
pub const coarse_sigma = 0.36;
/// Narrowest core the pixels can carry; a thinner beam dims instead.
pub const least_sigma = 0.6;
/// Sigmas from its center at which a spot ends.
pub const reach = 4.0;

/// Range of the width a user may set, 1 being `sharp_sigma`.
pub const least_width = 0.2;
pub const most_width = 5.0;

/// Peak energy of a dot of brightness 1 with all energy in a sharp core.
pub const dot_peak = 14;
/// The same for a line.
pub const line_peak = 1.2;
/// Light goes as the brightness asked for to this power, as on the
/// face of a tube: what keeps faint stars faint.
pub const response = 2.2;

/// The focus that is as soft as it goes; 1 is sharp.
pub const most_focus = 4.0;
/// Focus for `adjust ... focus` 0 to 3. Our guess: the defocus goes as the
/// square root of the step, so that the least is plain to see.
pub const focus_levels = [4]f32{ most_focus, 3.45, 2.73, 1 };

/// The spot at `most_focus`, and the ranges that a user may set.
pub const defocus = struct {
    /// Core sigma, in `sharp_sigma`: so wide on the dome, however thin the
    /// sharp beam is set.
    pub const core = 30;
    pub const core_range = .{ 1, 100 };
    /// The width, in `sharp_sigma`, of the sharp spot it takes its light
    /// from.
    pub const source = 1.0 / 0.6;
    /// Penumbra sigma as a multiple of the core's, at any focus.
    pub const penumbra = 2.5;
    pub const penumbra_range = .{ 1, 6 };
    /// Part of the energy that is in the penumbra.
    pub const share = 0.75;
    pub const share_range = .{ 0, 0.95 };
};

/// Linear color of a saturated phosphor.
pub const phosphor = [3]f32{ 0.55, 1.0, 0.35 };
/// Of the curve from light to the values of a picture.
pub const gamma = 2.2;
/// What the energy is multiplied by before it lights the phosphor.
pub const exposure = 1.0;

/// Steps of the table of colors by energy.
pub const tone_steps = 4096;
/// Exposed energy at that table's end, where light is within half a
/// step of 1.
pub const full_energy = 8.0;
/// Steps of the table of a spot's shape.
pub const spot_steps = 512;
