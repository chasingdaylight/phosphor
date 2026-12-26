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
/// Narrowest core the pixels can carry; a thinner beam dims instead.
const least_sigma = 0.6;

/// Range of the width a user may set, 1 being `sharp_sigma`.
pub const least_width = 0.2;
pub const most_width = 3.0;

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
    /// The sharp sigma in pixels, however thin.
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
        return .ofWidth(size, focus, 1);
    }

    /// `width` makes the spot thicker or thinner, just as bright.
    pub fn ofWidth(size: u32, focus: f32, width: f32) Beam {
        const reference = width * @max(least_sigma, sharp_sigma * @as(f32, @floatFromInt(size)));
        const defocus = @max(0, focus - 1);
        const share = defocus / (defocus + half_defocus);
        const core = @max(least_sigma, reference * (1 + core_spread * defocus));
        return .{
            .core = .{ .sigma = core, .share = 1 - share },
            .penumbra = .{ .sigma = core * penumbra_ratio, .share = share },
            .reference = reference,
        };
    }

    pub fn parts(beam: Beam) [2]Part {
        return .{ beam.core, beam.penumbra };
    }

    /// Peak energy of one part of the spot at rest.
    pub fn dotPeak(beam: Beam, part: Part, brightness: f32) f32 {
        const ratio = beam.reference / part.sigma;
        return brightness * part.share * beam.dot_peak * ratio * ratio;
    }

    /// The same for a sweep.
    pub fn linePeak(beam: Beam, part: Part, brightness: f32) f32 {
        return brightness * part.share * beam.line_peak * beam.reference / part.sigma;
    }
};

/// Sigmas from its center at which a spot ends.
pub const reach = 4.0;

const table_steps = 512;

/// exp(-x^2 / 2) and its running integral (0 to 1), by x in sigmas
/// from -`reach` to `reach`.
const Tables = struct {
    bell: [table_steps + 2]f32,
    sweep: [table_steps + 2]f32,
};

const tables: Tables = blk: {
    @setEvalBranchQuota(100_000);
    var made: Tables = undefined;
    for (0..table_steps + 2) |i| {
        const x: f64 = (@as(f64, @floatFromInt(i)) / table_steps * 2 - 1) * reach;
        made.bell[i] = @floatCast(@exp(-0.5 * x * x));
        made.sweep[i] = @floatCast(0.5 * (1 + erf(x / std.math.sqrt2)));
    }
    break :blk made;
};

/// Abramowitz and Stegun 7.1.26; absolute error under 1.5e-7.
fn erf(x: f64) f64 {
    const t = 1 / (1 + 0.3275911 * @abs(x));
    const poly = t * (0.254829592 + t * (-0.284496736 + t * (1.421413741 + t * (-1.453152027 + t * 1.061405429))));
    const value = 1 - poly * @exp(-x * x);
    return if (x < 0) -value else value;
}

fn lookUp(table: *const [table_steps + 2]f32, x: f32) f32 {
    const at = std.math.clamp((x + reach) * (table_steps / (2 * reach)), 0, table_steps);
    const i: usize = @intFromFloat(at);
    const part = at - @as(f32, @floatFromInt(i));
    return table[i] + (table[i + 1] - table[i]) * part;
}

/// Adds a spot at rest to the rows from `rows[0]` up to `rows[1]`.
pub fn dotPart(image: *Image, rows: [2]u32, sigma: f32, x: f32, y: f32, peak: f32) void {
    const columns = image.span(x, x, reach * sigma);
    const near = image.span(y, y, reach * sigma);
    const inverse = 1 / sigma;
    for (@max(rows[0], near[0])..@max(@min(rows[1], near[1]), rows[0], near[0])) |j| {
        const pixels = image.row(@intCast(j));
        const across = peak * lookUp(&tables.bell, (@as(f32, @floatFromInt(j)) + 0.5 - y) * inverse);
        for (columns[0]..columns[1]) |i| {
            pixels[i] += across * lookUp(&tables.bell, (@as(f32, @floatFromInt(i)) + 0.5 - x) * inverse);
        }
    }
}

/// Adds a spot swept from one pixel position to another: its energy
/// integrated along the way, so that joined pieces add up without
/// seams.
pub fn linePart(image: *Image, rows: [2]u32, sigma: f32, x0: f32, y0: f32, x1: f32, y1: f32, peak: f32) void {
    const dx = x1 - x0;
    const dy = y1 - y0;
    const len = @sqrt(dx * dx + dy * dy);
    if (len < 1e-6) return;
    const ux = dx / len;
    const uy = dy / len;
    const wide = reach * sigma;
    const near = image.span(@min(y0, y1), @max(y0, y1), wide);
    const inverse = 1 / sigma;
    for (@max(rows[0], near[0])..@max(@min(rows[1], near[1]), rows[0], near[0])) |j| {
        const py = @as(f32, @floatFromInt(j)) + 0.5 - y0;
        // The part of the row within reach of the line and its ends.
        var low = @min(0, dx) - wide;
        var high = @max(0, dx) + wide;
        if (@abs(uy) > 1e-3) {
            const middle = py * ux / uy;
            const half = wide / @abs(uy);
            low = @max(low, middle - half);
            high = @min(high, middle + half);
        }
        if (low >= high) continue;
        const columns = image.span(x0 + low, x0 + high, 0);
        const out = image.row(@intCast(j));
        for (columns[0]..@max(columns[0], columns[1])) |i| {
            const px = @as(f32, @floatFromInt(i)) + 0.5 - x0;
            const t = (px * ux + py * uy) * inverse;
            const d = (px * uy - py * ux) * inverse;
            const sweep = lookUp(&tables.sweep, t) - lookUp(&tables.sweep, t - len * inverse);
            out[i] += peak * lookUp(&tables.bell, d) * sweep;
        }
    }
}
