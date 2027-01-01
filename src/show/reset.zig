//! Returns objects and the observer to how a show finds them: `reset` and
//! `initialize`.
const std = @import("std");
const Body = @import("Body.zig");
const Stage = @import("Stage.zig");

/// Restores the startup values; shape and members stay.
pub fn resetBody(stage: *Stage, index: u32) void {
    stage.dropTweens(index, null);
    const body = &stage.bodies.items[index];
    body.values = Body.defaults;
    body.focus = null;
    body.sharp = null;
    body.passes = null;
    body.own_brightness = false;
    body.facing = null;
    body.blink = null;
    body.attached_to = null;
    body.spun_at = -std.math.inf(f64);
    body.moved_at = -std.math.inf(f64);
    if (body.sky_body) |star| body.values.set(.position, stage.sky.position(star, stage.date()));
    if (body.fixed) |place| body.values.set(.position, place);
    if (index == Stage.observer) body.values.set(.date, .{ Stage.default_date, 0, 0 });
}

/// Resets and erases everything not saved. A save lasts for one reset only.
pub fn resetAll(stage: *Stage) void {
    stage.date_step = null;
    for (stage.bodies.items, 0..) |*body, index| {
        const saved = body.saved;
        body.saved = false;
        if (index == Stage.observer) {
            if (saved) resetSettings(stage) else resetBody(stage, Stage.observer);
            continue;
        }
        if (saved) continue;
        resetBody(stage, @intCast(index));
        body.draw_frame = null;
        body.rendering = .off;
        body.trail = null;
    }
    stage.updateSolarSystem();
}

/// Resets what is stored with the observer other than place and view. That
/// saving the observer does not cover these is a guess.
fn resetSettings(stage: *Stage) void {
    for ([_]Body.Prop{ .brightness, .trails, .zenith, .zenith_rate, .date_rate, .diurnal }) |prop| {
        stage.dropTweens(Stage.observer, prop);
        stage.bodies.items[Stage.observer].values.set(prop, Body.defaults.get(prop));
    }
}

/// Removes the shapes and members of the solar system bodies.
pub fn initBodies(stage: *Stage) void {
    for (stage.bodies.items) |*body| if (body.sky_body != null) {
        body.members.clearRetainingCapacity();
        body.setShape(null);
    };
}

/// Ends all memberships, or removes all shapes except those of built-in
/// objects, which no show file loads.
pub fn initialize(stage: *Stage, definitions: bool, memberships: bool) void {
    for (stage.bodies.items) |*body| {
        if (memberships) body.members.clearRetainingCapacity();
        if (definitions and !body.builtin) body.setShape(null);
    }
}
