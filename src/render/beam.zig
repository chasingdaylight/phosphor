//! The electron beam of a calligraphic display: a spot that rests on
//! a dot or sweeps along a line at constant speed. The spot is a
//! Gaussian core plus a wide, faint penumbra; defocus widens both and
//! moves energy from the core to the penumbra, as around the center
//! of a flashlight beam. The total energy does not change.
const std = @import("std");
const Image = @import("Image.zig");

/// Core radius (sigma) of the sharp spot, as a fraction of the image
/// size.
pub const sharp_sigma = 0.00042;

/// One Gaussian of the spot.
pub const Part = struct {
    /// Sigma in pixels.
    sigma: f32,
    /// Fraction of the spot's energy.
    share: f32,
};

pub const Beam = struct {
    core: Part,
    penumbra: Part,
    /// Peak energy of a dot of brightness 1 with all energy in a
    /// sharp core.
    dot_peak: f32 = 14,
    /// The same for a line.
    line_peak: f32 = 0.9,
    /// The sharp sigma in pixels.
    reference: f32,

    /// Core sigma added per unit of defocus, in sharp sigmas.
    pub const core_spread = 2.5;
    /// Penumbra sigma as a multiple of the core's.
    pub const penumbra_ratio = 2.5;
    /// Defocus at which half the energy is in the penumbra.
    pub const half_defocus = 1.0;

    /// `focus` 1 is sharp; larger is softer. All guesses, to be set
    /// against a recollection of the dome.
    pub fn init(size: u32, focus: f32) Beam {
        const reference = @max(0.6, sharp_sigma * @as(f32, @floatFromInt(size)));
        const defocus = @max(0, focus - 1);
        const share = defocus / (defocus + half_defocus);
        const core = reference * (1 + core_spread * defocus);
        return .{
            .core = .{ .sigma = core, .share = 1 - share },
            .penumbra = .{ .sigma = core * penumbra_ratio, .share = share },
            .reference = reference,
        };
    }

    fn parts(beam: Beam) [2]Part {
        return .{ beam.core, beam.penumbra };
    }
};

/// Abramowitz and Stegun 7.1.26; absolute error under 1.5e-7.
fn erf(x: f32) f32 {
    const t = 1 / (1 + 0.3275911 * @abs(x));
    const poly = t * (0.254829592 + t * (-0.284496736 + t * (1.421413741 + t * (-1.453152027 + t * 1.061405429))));
    const value = 1 - poly * @exp(-x * x);
    return if (x < 0) -value else value;
}

/// A dot at pixel position (x, y).
pub fn dot(image: *Image, beam: Beam, x: f32, y: f32, brightness: f32) void {
    for (beam.parts()) |part| {
        if (part.share <= 0) continue;
        const ratio = beam.reference / part.sigma;
        dotPart(image, part.sigma, x, y, brightness * part.share * beam.dot_peak * ratio * ratio);
    }
}

fn dotPart(image: *Image, sigma: f32, x: f32, y: f32, peak: f32) void {
    const reach = 4 * sigma;
    const columns = image.span(x, x, reach);
    const rows = image.span(y, y, reach);
    const k = -0.5 / (sigma * sigma);
    var j = rows[0];
    while (j < rows[1]) : (j += 1) {
        const dy = @as(f32, @floatFromInt(j)) + 0.5 - y;
        const pixels = image.row(j);
        var i = columns[0];
        while (i < columns[1]) : (i += 1) {
            const dx = @as(f32, @floatFromInt(i)) + 0.5 - x;
            pixels[i] += peak * @exp(k * (dx * dx + dy * dy));
        }
    }
}

/// A line between two pixel positions: the spot's energy integrated
/// along the sweep, so that joined segments add up without seams.
pub fn line(image: *Image, beam: Beam, x0: f32, y0: f32, x1: f32, y1: f32, brightness: f32) void {
    for (beam.parts()) |part| {
        if (part.share <= 0) continue;
        const peak = brightness * part.share * beam.line_peak * beam.reference / part.sigma;
        linePart(image, part.sigma, x0, y0, x1, y1, peak);
    }
}

fn linePart(image: *Image, sigma: f32, x0: f32, y0: f32, x1: f32, y1: f32, peak: f32) void {
    const dx = x1 - x0;
    const dy = y1 - y0;
    const len = @sqrt(dx * dx + dy * dy);
    if (len < 1e-6) return;
    const ux = dx / len;
    const uy = dy / len;
    const reach = 4 * sigma;
    const columns = image.span(@min(x0, x1), @max(x0, x1), reach);
    const rows = image.span(@min(y0, y1), @max(y0, y1), reach);
    const k = -0.5 / (sigma * sigma);
    const along = 1 / (sigma * std.math.sqrt2);
    var j = rows[0];
    while (j < rows[1]) : (j += 1) {
        const py = @as(f32, @floatFromInt(j)) + 0.5 - y0;
        const out = image.row(j);
        var i = columns[0];
        while (i < columns[1]) : (i += 1) {
            const px = @as(f32, @floatFromInt(i)) + 0.5 - x0;
            const t = px * ux + py * uy;
            const d = px * uy - py * ux;
            if (@abs(d) > reach) continue;
            const sweep = 0.5 * (erf(t * along) - erf((t - len) * along));
            out[i] += peak * @exp(k * d * d) * sweep;
        }
    }
}
