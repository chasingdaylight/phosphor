//! Star fields: the real one in the forms that shows ask for, and random
//! ones for places far from here. The real stars are those of
//! `sky/Stars.zig`, which names their sources.
const std = @import("std");
const kinds = @import("../constants/star_fields.zig");
const brightness = @import("../constants/stars.zig");
const counts = @import("../constants/star_counts.zig");
const Model = @import("../model/Model.zig");
const depth = @import("../render/depth.zig");
const vec = @import("../render/vec.zig");
const Stars = @import("../sky/Stars.zig");
const galaxies = @import("galaxies.zig");
const Pen = @import("Pen.zig");

const Error = error{OutOfMemory};

/// Which stars, and how the magnitude makes the brightness: none at
/// `dark` and full at `full`, evenly between.
pub const Field = struct {
    faintest: f64 = std.math.inf(f64),
    dark: f64 = brightness.darkest,
    full: f64 = brightness.brightest,
    /// They get brighter as one comes near; the magnitude seen at full
    /// brightness.
    in_space: ?f64 = null,

    fn level(it: Field, magnitude: f64) f32 {
        return @floatCast(std.math.clamp((it.dark - magnitude) / (it.dark - it.full), 0, 1));
    }
};

pub fn field(gpa: std.mem.Allocator, stars: *const Stars, it: Field) Error!Model {
    var pen: Pen = .init(gpa);
    errdefer pen.drop();
    for (stars.list) |star| {
        if (star.magnitude > it.faintest) continue;
        pen.brightness = if (it.in_space) |full| depth.brightnessAt(@exp2(brightness.doublings * (full - star.magnitude)), cue, vec.length(star.place)) else it.level(star.magnitude);
        try pen.dot(star.place);
    }
    if (it.in_space != null) pen.model.depth_cue = cue;
    return pen.finish();
}

/// Light thins with the square of the distance.
const cue = 2;

/// How far a star goes as the parameter goes to 1.
pub fn drifted(star: *const Stars.Star) vec.Vec {
    return vec.scale(star.velocity, kinds.moving.millennia);
}

/// The parameter moves the stars a million years on.
pub fn drifting(gpa: std.mem.Allocator, stars: *const Stars, it: Field) Error!Model {
    return drift(gpa, stars, it, false);
}

/// The same as lines, which grow as the stars move.
pub fn trails(gpa: std.mem.Allocator, stars: *const Stars, it: Field) Error!Model {
    return drift(gpa, stars, it, true);
}

fn drift(gpa: std.mem.Allocator, stars: *const Stars, it: Field, lines: bool) Error!Model {
    var pen: Pen = .init(gpa);
    errdefer pen.drop();
    const sorted = try gpa.dupe(Stars.Star, stars.list);
    defer gpa.free(sorted);
    std.mem.sort(Stars.Star, sorted, {}, brighter);
    for (sorted[0..@min(sorted.len, kinds.moving.count)]) |star| {
        const way = drifted(&star);
        pen.brightness = it.level(star.magnitude);
        if (lines) {
            try pen.growing(star.place, vec.add(star.place, way));
            // Where it began it is dark.
            pen.records.items[pen.records.items.len - 2].point.brightness = 0;
            continue;
        }
        pen.model.parametric = true;
        try pen.dot(star.place);
        pen.records.items[pen.records.items.len - 1].delta = .{ .pos = way, .brightness = 0 };
    }
    return pen.finish();
}

fn brighter(_: void, a: Stars.Star, b: Stars.Star) bool {
    return a.magnitude < b.magnitude;
}

pub const Chance = struct { seed: u64, dots: u32, full: f64 = brightness.brightest };

/// Stars by chance around the origin, as many faint ones to the bright ones
/// as in the real sky.
pub fn random(gpa: std.mem.Allocator, it: Chance) Error!Model {
    const levels: Field = .{ .full = it.full };
    var source: std.Random.DefaultPrng = .init(it.seed);
    const chance = source.random();
    var pen: Pen = .init(gpa);
    errdefer pen.drop();
    for (0..it.dots) |_| {
        const distance = kinds.random_radius * std.math.cbrt(@max(chance.float(f64), 1e-3));
        const magnitude = kinds.random_faintest + std.math.log10(1 - chance.float(f64)) / counts.growth;
        pen.brightness = levels.level(magnitude);
        try pen.dot(vec.scale(galaxies.anyWay(chance), distance));
    }
    return pen.finish();
}
