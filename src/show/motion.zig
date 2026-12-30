//! Applies the rates of a body over a time step.
const std = @import("std");
const physical = @import("../constants/physical.zig");
const Body = @import("Body.zig");
const mat = @import("../render/mat.zig");
const vec = @import("../render/vec.zig");
const attitude_mod = @import("attitude.zig");
const clock = @import("../sky/clock.zig");
const precession = @import("../sky/precession.zig");

const linear_rates = [_][2]Body.Prop{
    .{ .position, .position_rate },
    .{ .attitude, .attitude_rate },
    .{ .zenith, .zenith_rate },
    .{ .date, .date_rate },
    .{ .frame, .animate },
};

pub fn move(body: *Body, seconds: f64) void {
    const values = &body.values;
    const spin = values.get(.turn_rate);
    if (vec.length(spin) > 0) values.set(.attitude, attitude_mod.turned(values.get(.attitude), vec.scale(spin, seconds)));
    const drift = values.get(.slide_rate);
    if (vec.length(drift) > 0) {
        const offset = mat.apply(attitude_mod.toMatrix(values.get(.attitude)), vec.scale(drift, seconds));
        values.set(.position, vec.add(values.get(.position), offset));
    }
    for (linear_rates) |pair| {
        const rate = values.get(pair[1]);
        for (values.getPtr(pair[0]), rate) |*value, speed| value.* += speed * seconds;
    }
    const diurnal = values.get(.diurnal)[0];
    if (diurnal != 0) advanceDiurnal(values, diurnal * seconds / physical.seconds_per_day);
}

/// The Earth turns under the observer: the zenith circles the pole of date.
fn advanceDiurnal(values: *Body.Values, days: f64) void {
    values.getPtr(.date)[0] += days;
    const frame = precession.toJ2000(clock.centuriesAt(values.get(.date)[0]));
    const turn = mat.rotZ(std.math.degreesToRadians(physical.sidereal_per_day * days));
    const now = mat.mul(mat.transpose(frame), attitude_mod.toMatrix(values.get(.attitude)));
    values.set(.attitude, attitude_mod.fromMatrix(mat.mul(frame, mat.mul(turn, now))));
}
