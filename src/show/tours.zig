//! How `tour` moves the bodies of a stage: each has one tour at most, which a
//! `goto` outside of it ends.
const std = @import("std");
const Stage = @import("Stage.zig");
const Tour = @import("Tour.zig");
const vec = @import("../render/vec.zig");

pub fn newTour(stage: *Stage) u32 {
    stage.tour_count += 1;
    return stage.tour_count;
}

pub fn tourOf(stage: *const Stage, body: u32) ?usize {
    return for (stage.tours.items, 0..) |tour, i| {
        if (tour.body == body) break i;
    } else null;
}

/// Goes on to a place by `until`, as a part of the tour of that number.
pub fn tourTo(stage: *Stage, body: u32, number: u32, value: [3]f64, relative: bool, until: ?f64) error{OutOfMemory}!void {
    const item = &stage.bodies.items[body];
    const known = if (tourOf(stage, body)) |at| stage.tours.items[at].number == number else false;
    if (!known) {
        if ((until orelse stage.now) <= stage.now) return stage.set(body, .position, value, relative, null);
        const tour: Tour = try .init(stage.arena, body, number, stage.now, item.values.get(.position), velocityOf(stage, body));
        stage.dropTweens(body, .position);
        try stage.tours.append(stage.arena, tour);
    }
    if (!relative) item.rides = null;
    const tour = &stage.tours.items[tourOf(stage, body).?];
    try tour.add(stage.arena, until orelse stage.now, if (relative) vec.add(tour.last().place, value) else value);
}

/// What a `goto` in progress gives a body, in light years a second.
fn velocityOf(stage: *const Stage, body: u32) vec.Vec {
    if (tourOf(stage, body)) |at| return stage.tours.items[at].velocity(stage.now);
    for (stage.tweens.items) |tween| {
        if (tween.body == body and tween.prop == .position) return vec.scale(vec.sub(tween.to, tween.from), 1 / (tween.end - tween.start));
    }
    return @splat(0);
}
