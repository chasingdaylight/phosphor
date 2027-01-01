//! Shifts a value on top of what a show does with it; a change in progress
//! goes on from there and ends shifted as well.
const std = @import("std");
const Stage = @import("../Stage.zig");
const mat = @import("../../render/mat.zig");
const attitude_mod = @import("../attitude.zig");
const vec = @import("../../render/vec.zig");

fn clampValue(prop: Stage.Prop, value: [3]f64) [3]f64 {
    const max_value: f64 = switch (prop) {
        .brightness, .trails => 100,
        .parameter => 1,
        else => return value,
    };
    return .{ std.math.clamp(value[0], 0, max_value), value[1], value[2] };
}

pub fn nudge(stage: *Stage, index: u32, prop: Stage.Prop, by: [3]f64) void {
    const body = &stage.bodies.items[index];
    switch (prop) {
        .brightness => stage.ownBrightness(index),
        .attitude => adjustFacing(body, by),
        .attitude_rate => stage.halt(index, .turn_rate),
        .turn_rate => stage.halt(index, .attitude_rate),
        .position_rate => stage.halt(index, .slide_rate),
        .slide_rate => stage.halt(index, .position_rate),
        .date_rate => stage.date_step = null,
        else => {},
    }
    const value = clampValue(prop, vec.add(body.values.get(prop), by));
    body.values.set(prop, value);
    for (stage.tweens.items) |*tween| {
        if (tween.body != index) continue;
        if (tween.prop == prop) {
            tween.from = clampValue(prop, vec.add(tween.from, by));
            tween.to = clampValue(prop, vec.add(tween.to, by));
        } else if (prop == .attitude and tween.prop == .turn) {
            // Shift the start of the turn, so that the current attitude is `value`.
            const turned = attitude_mod.toMatrix(body.values.get(.turn));
            body.turn_base = attitude_mod.fromMatrix(mat.mul(attitude_mod.toMatrix(value), mat.transpose(turned)));
        }
    }
    if (prop == .position) for (stage.tours.items) |*tour| {
        if (tour.body == index) tour.shift(by);
    };
    if (prop == .date) stage.updateSolarSystem();
}

/// A body that faces something can only be rolled; otherwise it lets go.
fn adjustFacing(body: *Stage.Body, by: [3]f64) void {
    const facing = if (body.facing) |*it| it else return;
    if (by[0] != 0 or by[1] != 0) {
        body.facing = null;
        return;
    }
    facing.from[2] += by[2];
    if (facing.roll) |*roll| if (!roll.rate) {
        roll.angle += by[2];
    };
    switch (facing.goal) {
        .attitude => |*angles| angles[2] += by[2],
        .body, .point => {},
    }
}
