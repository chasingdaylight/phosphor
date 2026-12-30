//! Star fields: the real one in the forms that shows ask for, and random ones
//! for places far from here. The real stars are from `sky/Stars.zig`, which
//! names their sources.
const std = @import("std");
const star_fields_constants = @import("../constants/star_fields.zig");
const stars_constants = @import("../constants/stars.zig");
const star_counts = @import("../constants/star_counts.zig");
const Model = @import("../model/Model.zig");
const depth = @import("../render/depth.zig");
const vec = @import("../render/vec.zig");
const Stars = @import("../sky/Stars.zig");
const galaxies = @import("galaxies.zig");
const Pen = @import("Pen.zig");

const Error = error{OutOfMemory};

/// Which stars, and how magnitude becomes brightness: none at `dark`, full at
/// `full`, and linear between.
pub const Field = struct {
    faintest: f64 = std.math.inf(f64),
    dark: f64 = stars_constants.darkest,
    full: f64 = stars_constants.brightest,
    /// The stars get brighter as one comes near. From the Sun they look the
    /// same as the others.
    in_space: bool = false,

    fn level(it: Field, magnitude: f64) f32 {
        return @floatCast(std.math.clamp((it.dark - magnitude) / (it.dark - it.full), 0, 1));
    }
};

pub fn field(gpa: std.mem.Allocator, stars: *const Stars, it: Field) Error!Model {
    var pen: Pen = .init(gpa);
    errdefer pen.deinit();
    for (stars.list) |star| {
        if (star.magnitude > it.faintest) continue;
        const level = it.level(star.magnitude);
        pen.brightness = if (it.in_space) depth.brightnessAt(level, cue, vec.length(star.place)) else level;
        try pen.dot(star.place);
    }
    if (it.in_space) pen.model.depth_cue = cue;
    return pen.finish();
}

/// Light falls with the square of the distance.
const cue = 2;

/// How far a star goes while the parameter goes to 1.
pub fn driftOffset(star: *const Stars.Star) vec.Vec {
    return vec.scale(star.velocity, star_fields_constants.moving.millennia);
}

/// The parameter moves the stars a million years on.
pub fn drifting(gpa: std.mem.Allocator, stars: *const Stars, it: Field) Error!Model {
    return drift(gpa, stars, it, false);
}

/// The same as lines that grow as the stars move.
pub fn trails(gpa: std.mem.Allocator, stars: *const Stars, it: Field) Error!Model {
    return drift(gpa, stars, it, true);
}

fn drift(gpa: std.mem.Allocator, stars: *const Stars, it: Field, lines: bool) Error!Model {
    var pen: Pen = .init(gpa);
    errdefer pen.deinit();
    const sorted = try gpa.dupe(Stars.Star, stars.list);
    defer gpa.free(sorted);
    std.mem.sort(Stars.Star, sorted, {}, brighter);
    for (sorted[0..@min(sorted.len, star_fields_constants.moving.count)]) |star| {
        const offset = driftOffset(&star);
        pen.brightness = it.level(star.magnitude);
        if (lines) {
            try pen.growing(star.place, vec.add(star.place, offset));
            // Dark where it began.
            pen.records.items[pen.records.items.len - 2].point.brightness = 0;
            continue;
        }
        pen.model.parametric = true;
        try pen.dot(star.place);
        pen.records.items[pen.records.items.len - 1].delta = .{ .pos = offset, .brightness = 0 };
    }
    return pen.finish();
}

fn brighter(_: void, a: Stars.Star, b: Stars.Star) bool {
    return a.magnitude < b.magnitude;
}

pub const RandomField = struct { seed: u64, dots: u32, full: f64 = stars_constants.brightest };

/// Random stars around the origin, with the ratio of faint to bright ones of
/// the real sky.
pub fn random(gpa: std.mem.Allocator, it: RandomField) Error!Model {
    const levels: Field = .{ .full = it.full };
    var prng: std.Random.DefaultPrng = .init(it.seed);
    const rng = prng.random();
    var pen: Pen = .init(gpa);
    errdefer pen.deinit();
    for (0..it.dots) |_| {
        const distance = star_fields_constants.random_radius * std.math.cbrt(@max(rng.float(f64), 1e-3));
        const magnitude = star_fields_constants.random_faintest + std.math.log10(1 - rng.float(f64)) / star_counts.growth;
        pen.brightness = levels.level(magnitude);
        try pen.dot(vec.scale(galaxies.randomDirection(rng), distance));
    }
    return pen.finish();
}
