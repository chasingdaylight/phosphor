//! The electron beam of a calligraphic display: a spot that rests on a dot or
//! sweeps along a line at constant speed. The spot is a Gaussian core plus a
//! wide, faint penumbra. Defocus widens both and moves energy from the core
//! to the penumbra, as around the center of a flashlight beam.
const std = @import("std");
const beam_constants = @import("../constants/beam.zig");
const Image = @import("Image.zig");
const gaussian = @import("gaussian.zig");

/// The spot of an object fully out of focus, at focus `beam_constants.max_focus`.
/// In between, the core widens evenly.
pub const Defocus = struct {
    /// Core sigma, in sharp sigmas of the usual width.
    core: f32 = beam_constants.defocus.core,
    /// Penumbra sigma as a multiple of the core sigma, at any focus.
    penumbra: f32 = beam_constants.defocus.penumbra,
    /// Share of the energy in the penumbra.
    share: f32 = beam_constants.defocus.share,
};

/// One Gaussian of the spot.
pub const Part = struct {
    /// Sigma in pixels.
    sigma: f32,
    /// Share of the energy of the spot.
    share: f32,
};

pub const Beam = struct {
    core: Part,
    penumbra: Part,
    /// Peak energy of a dot of brightness 1 with all energy in a sharp core.
    dot_peak: f32 = beam_constants.dot_peak,
    /// The same for a line.
    line_peak: f32 = beam_constants.line_peak,
    /// Light is the requested brightness to this power, as on the face of a tube:
    /// it keeps faint stars faint.
    response: f32 = beam_constants.response,
    /// The sigma in pixels at which a dot would have the sharp peak.
    dot_reference: f32,
    /// The same for a line.
    line_reference: f32,

    /// `focus` 1 is sharp; larger is softer.
    pub fn init(size: u32, focus: f32) Beam {
        return .ofWidth(size, focus, 1, .{});
    }

    /// `width` makes the spot thicker or thinner at the same brightness.
    pub fn ofWidth(size: u32, focus: f32, width: f32, full_defocus: Defocus) Beam {
        const nominal_sigma = beam_constants.sharp_sigma * @as(f32, @floatFromInt(size));
        const sharp = width * @max(beam_constants.coarse_sigma, nominal_sigma);
        // 0 is sharp, 1 fully out of focus.
        const defocus = @max(0, focus - 1) / (beam_constants.max_focus - 1);
        // Half the energy has moved when the two terms are equal.
        const share = if (full_defocus.share > 0) defocus / (defocus + (1 - full_defocus.share) / full_defocus.share) else 0;
        // Out of focus, the size and brightness of the spot on the dome do
        // not depend on the resolution or the width of the sharp beam.
        const core = @max(beam_constants.min_sigma, std.math.lerp(sharp, full_defocus.core * nominal_sigma, defocus));
        // The core that the same width would have in focus.
        const narrow = std.math.lerp(@max(beam_constants.min_sigma, sharp), nominal_sigma, defocus);
        return .{
            .core = .{ .sigma = core, .share = 1 - share },
            .penumbra = .{ .sigma = core * full_defocus.penumbra, .share = share },
            .dot_reference = std.math.lerp(sharp, beam_constants.defocus.dot_source * nominal_sigma, defocus),
            .line_reference = std.math.lerp(sharp, nominal_sigma, defocus) * std.math.pow(f32, narrow / core, beam_constants.defocus.line_loss),
        };
    }

    pub fn parts(beam: Beam) [2]Part {
        return .{ beam.core, beam.penumbra };
    }

    fn light(beam: Beam, brightness: f32) f32 {
        return std.math.pow(f32, @max(brightness, 0), beam.response);
    }

    /// Brightness factor that gives the light of `times` sweeps over the same
    /// place.
    pub fn repeated(beam: Beam, times: u8) f32 {
        return std.math.pow(f32, @floatFromInt(times), 1 / beam.response);
    }

    /// Peak energy of one part of the spot at rest.
    pub fn dotPeak(beam: Beam, part: Part, brightness: f32) f32 {
        const ratio = beam.dot_reference / part.sigma;
        return beam.light(brightness) * part.share * beam.dot_peak * ratio * ratio;
    }

    /// The same for a sweep.
    pub fn linePeak(beam: Beam, part: Part, brightness: f32) f32 {
        return beam.light(brightness) * part.share * beam.line_peak * beam.line_reference / part.sigma;
    }
};

const reach = beam_constants.reach;
/// In pixels; a shorter line has no direction.
const min_length = 1e-6;
/// Below this slope, a line runs along the row.
const min_slope = 1e-3;

const table_steps = beam_constants.spot_steps;

/// exp(-x^2 / 2) and its running integral (0 to 1), for x in sigmas from
/// -`reach` to `reach`.
const Tables = struct {
    spot: [table_steps + 2]f32,
    sweep: [table_steps + 2]f32,
};

const tables: Tables = blk: {
    @setEvalBranchQuota(100_000);
    var made: Tables = undefined;
    for (0..table_steps + 2) |i| {
        const x: f64 = (@as(f64, @floatFromInt(i)) / table_steps * 2 - 1) * reach;
        made.spot[i] = @floatCast(gaussian.at(x));
        made.sweep[i] = @floatCast(gaussian.integral(x));
    }
    break :blk made;
};

/// `gaussian.zig` from the tables.
const tabulated = struct {
    pub fn at(x: f32) f32 {
        return lookUp(&tables.spot, x);
    }

    pub fn integral(x: f32) f32 {
        return lookUp(&tables.sweep, x);
    }
};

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
        const across = peak * tabulated.at((@as(f32, @floatFromInt(j)) + 0.5 - y) * inverse);
        for (columns[0]..columns[1]) |i| {
            pixels[i] += across * tabulated.at((@as(f32, @floatFromInt(i)) + 0.5 - x) * inverse);
        }
    }
}

/// Adds a spot swept from one pixel position to another. Its energy is
/// integrated along the way, so that joined pieces add up without seams. The
/// peak changes linearly from the first of `peaks` to the last.
pub fn linePart(image: *Image, rows: [2]u32, sigma: f32, x0: f32, y0: f32, x1: f32, y1: f32, peaks: [2]f32) void {
    const dx = x1 - x0;
    const dy = y1 - y0;
    const len = @sqrt(dx * dx + dy * dy);
    if (len < min_length) return;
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
        if (@abs(uy) > min_slope) {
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
            const beside = tabulated.at(d);
            out[i] += gaussian.swept(tabulated, t, len * inverse, peaks[0] * beside, peaks[1] * beside);
        }
    }
}
