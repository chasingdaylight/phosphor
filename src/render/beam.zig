//! The electron beam of a calligraphic display: a Gaussian spot that
//! rests on a dot or sweeps along a line at constant speed.
const std = @import("std");
const Image = @import("Image.zig");

/// Spot radius (sigma) at which `peak` is reached, as a fraction of
/// the image size.
pub const sharp_sigma = 0.00042;

pub const Beam = struct {
    /// Spot sigma in pixels.
    sigma: f32,
    /// Peak energy of a dot of brightness 1 at the sharp sigma.
    dot_peak: f32 = 14,
    /// Peak energy of a line of brightness 1 at the sharp sigma.
    line_peak: f32 = 0.9,
    /// The sharp sigma in pixels.
    reference: f32,

    /// `focus` 1 is sharp; larger spreads the same energy wider.
    pub fn init(size: u32, focus: f32) Beam {
        const reference = @max(0.6, sharp_sigma * @as(f32, @floatFromInt(size)));
        return .{ .sigma = reference * focus, .reference = reference };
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
    const ratio = beam.reference / beam.sigma;
    const peak = brightness * beam.dot_peak * ratio * ratio;
    const reach = 4 * beam.sigma;
    const columns = image.span(x, x, reach);
    const rows = image.span(y, y, reach);
    const k = -0.5 / (beam.sigma * beam.sigma);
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
    const dx = x1 - x0;
    const dy = y1 - y0;
    const len = @sqrt(dx * dx + dy * dy);
    if (len < 1e-6) return;
    const ux = dx / len;
    const uy = dy / len;
    const peak = brightness * beam.line_peak * beam.reference / beam.sigma;
    const reach = 4 * beam.sigma;
    const columns = image.span(@min(x0, x1), @max(x0, x1), reach);
    const rows = image.span(@min(y0, y1), @max(y0, y1), reach);
    const k = -0.5 / (beam.sigma * beam.sigma);
    const along = 1 / (beam.sigma * std.math.sqrt2);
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
