//! The electron beam of a calligraphic display: a spot that rests on
//! a dot or sweeps along a line at constant speed. The spot is a
//! Gaussian core plus a wide, faint penumbra; defocus widens both and
//! moves energy from the core to the penumbra, as around the center
//! of a flashlight beam.
const std = @import("std");
const display = @import("../constants/display.zig");
const Image = @import("Image.zig");
const gaussian = @import("gaussian.zig");

/// The spot of an object as far out of focus as it goes, at focus
/// `display.most_focus`. In between, it changes evenly.
pub const Defocus = struct {
    /// Core sigma, in sharp sigmas of the usual width.
    core: f32 = display.defocus.core,
    /// Penumbra sigma as a multiple of the core's, at any focus.
    penumbra: f32 = display.defocus.penumbra,
    /// Part of the energy that is in the penumbra.
    share: f32 = display.defocus.share,
};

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
    dot_peak: f32 = display.dot_peak,
    /// The same for a line.
    line_peak: f32 = display.line_peak,
    /// Light goes as the brightness asked for to this power, as on the
    /// face of a tube: what keeps faint stars faint.
    response: f32 = display.response,
    /// The sigma in pixels at which the light would have the sharp peak.
    reference: f32,

    /// `focus` 1 is sharp; larger is softer.
    pub fn init(size: u32, focus: f32) Beam {
        return .ofWidth(size, focus, 1, .{});
    }

    /// `width` makes the spot thicker or thinner, just as bright.
    pub fn ofWidth(size: u32, focus: f32, width: f32, most: Defocus) Beam {
        const usual = display.sharp_sigma * @as(f32, @floatFromInt(size));
        const sharp = width * @max(display.coarse_sigma, usual);
        // 0 is sharp, 1 as far out as it goes.
        const defocus = @max(0, focus - 1) / (display.most_focus - 1);
        // Half the energy has moved where the two terms are equal.
        const share = if (most.share > 0) defocus / (defocus + (1 - most.share) / most.share) else 0;
        // Out of focus, the spot is as wide on the dome and as bright
        // however fine the picture and however thin the sharp beam.
        const core = @max(display.least_sigma, std.math.lerp(sharp, most.core * usual, defocus));
        return .{
            .core = .{ .sigma = core, .share = 1 - share },
            .penumbra = .{ .sigma = core * most.penumbra, .share = share },
            .reference = std.math.lerp(sharp, display.defocus.source * usual, defocus),
        };
    }

    pub fn parts(beam: Beam) [2]Part {
        return .{ beam.core, beam.penumbra };
    }

    fn light(beam: Beam, brightness: f32) f32 {
        return std.math.pow(f32, @max(brightness, 0), beam.response);
    }

    /// What to multiply a brightness by to have the light of `times`
    /// sweeps over the same place.
    pub fn repeated(beam: Beam, times: u8) f32 {
        return std.math.pow(f32, @floatFromInt(times), 1 / beam.response);
    }

    /// Peak energy of one part of the spot at rest.
    pub fn dotPeak(beam: Beam, part: Part, brightness: f32) f32 {
        const ratio = beam.reference / part.sigma;
        return beam.light(brightness) * part.share * beam.dot_peak * ratio * ratio;
    }

    /// The same for a sweep.
    pub fn linePeak(beam: Beam, part: Part, brightness: f32) f32 {
        return beam.light(brightness) * part.share * beam.line_peak * beam.reference / part.sigma;
    }
};

const reach = display.reach;
/// In pixels: a line that short has no direction.
const no_length = 1e-6;
/// The slope below which a line runs along the row.
const level = 1e-3;

const table_steps = display.spot_steps;

/// exp(-x^2 / 2) and its running integral (0 to 1), by x in sigmas
/// from -`reach` to `reach`.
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

/// `gaussian.zig` by the tables.
const quick = struct {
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
        const across = peak * quick.at((@as(f32, @floatFromInt(j)) + 0.5 - y) * inverse);
        for (columns[0]..columns[1]) |i| {
            pixels[i] += across * quick.at((@as(f32, @floatFromInt(i)) + 0.5 - x) * inverse);
        }
    }
}

/// Adds a spot swept from one pixel position to another: its energy
/// integrated along the way, so that joined pieces add up without
/// seams. The peak goes evenly from the first of `peaks` to the last.
pub fn linePart(image: *Image, rows: [2]u32, sigma: f32, x0: f32, y0: f32, x1: f32, y1: f32, peaks: [2]f32) void {
    const dx = x1 - x0;
    const dy = y1 - y0;
    const len = @sqrt(dx * dx + dy * dy);
    if (len < no_length) return;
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
        if (@abs(uy) > level) {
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
            const beside = quick.at(d);
            out[i] += gaussian.swept(quick, t, len * inverse, peaks[0] * beside, peaks[1] * beside);
        }
    }
}
