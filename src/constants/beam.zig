//! The beam: the spot of the electron beam and the phosphor it lights, for
//! `../render/beam.zig`, `../render/tone.zig`, and the shaders. All values
//! are our own guesses, to be set against a recollection of the dome: no
//! measured ones are known.

/// Core radius (sigma) of the sharp spot, as a fraction of the image size.
pub const sharp_sigma = 0.00018;
/// Pixels that the sharp spot counts as in a picture too coarse for it.
pub const coarse_sigma = 0.36;
/// Narrowest core the pixels can carry; a thinner beam dims instead.
pub const least_sigma = 0.6;
/// Sigmas from its center to the end of a spot.
pub const reach = 4.0;

/// Range of the width that a user may set; 1 is `sharp_sigma`.
pub const least_width = 0.2;
pub const most_width = 5.0;

/// Peak energy of a dot of brightness 1, all of it in a sharp core.
pub const dot_peak = 14;
/// The same for a line.
pub const line_peak = 1.2;
/// Light is the requested brightness to this power, as on the face of a tube:
/// it keeps faint stars faint.
pub const response = 2.2;

/// The softest focus; 1 is sharp.
pub const most_focus = 4.0;
/// Focus for `adjust ... focus` 0 to 3. Our guess: the defocus goes evenly
/// with the step.
pub const focus_levels = [4]f32{ most_focus, 3, 2, 1 };

/// The spot at `most_focus`, and the ranges a user may set.
pub const defocus = struct {
    /// Core sigma, in `sharp_sigma`: the width on the dome, however thin the
    /// sharp beam is set.
    pub const core = 30;
    pub const core_range = .{ 1, 100 };
    /// Width of the sharp spot that a dot takes its light from, in
    /// `sharp_sigma`.
    pub const dot_source = 1.0 / 0.6;
    /// How much light a line loses with its width, beyond being spread out:
    /// its light goes as the width to minus this power.
    pub const line_loss = 0.4;
    /// Penumbra sigma as a multiple of the core sigma, at any focus.
    pub const penumbra = 2.5;
    pub const penumbra_range = .{ 1, 6 };
    /// Part of the energy in the penumbra.
    pub const share = 0.75;
    pub const share_range = .{ 0, 0.95 };
};

/// Linear colors of a phosphor that is fully lit, at a beam saturation of 0 and
/// of 100 percent.
pub const white = [3]f32{ 1, 1, 1 };
pub const green = [3]f32{ 0.55, 1, 0.35 };

/// Of the curve from light to picture values.
pub const gamma = 2.2;
/// Factor on the energy before it lights the phosphor.
pub const exposure = 1.0;

/// Steps of the table of colors by energy.
pub const tone_steps = 4096;
/// Exposed energy at the end of that table, where light is within half a step
/// of 1.
pub const full_energy = 8.0;
/// Steps of the table of the spot shape.
pub const spot_steps = 512;
