//! What a single dial can turn: one number of the observer, an object, or the
//! date.
const std = @import("std");
const keywords = @import("../keywords.zig");
const Prop = @import("../Action.zig").Prop;

pub const Unit = enum { hours, degrees, hours_rate, degrees_rate, distance, percent, date, days_rate, number };

/// Who has the number.
pub const Of = enum { any, observer, object };

pub const Info = struct {
    label: []const u8,
    prop: Prop,
    axis: usize = 0,
    unit: Unit,
    of: Of = .any,
    /// The position as right ascension, declination, and distance.
    polar: bool = false,
    /// All three axes at once.
    all_axes: bool = false,
};

pub const Variable = enum {
    none,
    attitude_ra,
    attitude_dec,
    attitude_heading,
    attitude_rate_ra,
    attitude_rate_dec,
    attitude_rate_heading,
    turn_rate_yaw,
    turn_rate_pitch,
    turn_rate_roll,
    position_x,
    position_y,
    position_z,
    position_rate_x,
    position_rate_y,
    position_rate_z,
    spherical_ra,
    spherical_dec,
    spherical_radius,
    slide_rate_forward,
    slide_rate_left,
    slide_rate_up,
    backaway,
    zenith_yaw,
    zenith_pitch,
    zenith_roll,
    zenith_rate_yaw,
    zenith_rate_pitch,
    zenith_rate_roll,
    date,
    date_rate,
    diurnal,
    brightness,
    trails,
    scale,
    scale_x,
    scale_y,
    scale_z,
    parameter,
    frame,
    animate,

    /// Null for `none`.
    pub fn info(variable: Variable) ?Info {
        return switch (variable) {
            .none => null,
            .attitude_ra => .{ .label = "attitude RA", .prop = .attitude, .unit = .hours },
            .attitude_dec => .{ .label = "attitude dec", .prop = .attitude, .axis = 1, .unit = .degrees },
            .attitude_heading => .{ .label = "attitude hdg", .prop = .attitude, .axis = 2, .unit = .degrees },
            .attitude_rate_ra => .{ .label = "att rate RA", .prop = .attitude_rate, .unit = .hours_rate },
            .attitude_rate_dec => .{ .label = "att rate dec", .prop = .attitude_rate, .axis = 1, .unit = .degrees_rate },
            .attitude_rate_heading => .{ .label = "att rate hdg", .prop = .attitude_rate, .axis = 2, .unit = .degrees_rate },
            .turn_rate_yaw => .{ .label = "turn rate yaw", .prop = .turn_rate, .unit = .degrees_rate },
            .turn_rate_pitch => .{ .label = "turn rate pit", .prop = .turn_rate, .axis = 1, .unit = .degrees_rate },
            .turn_rate_roll => .{ .label = "turn rate rol", .prop = .turn_rate, .axis = 2, .unit = .degrees_rate },
            .position_x => .{ .label = "position x", .prop = .position, .unit = .distance },
            .position_y => .{ .label = "position y", .prop = .position, .axis = 1, .unit = .distance },
            .position_z => .{ .label = "position z", .prop = .position, .axis = 2, .unit = .distance },
            .position_rate_x => .{ .label = "pos rate x", .prop = .position_rate, .unit = .distance },
            .position_rate_y => .{ .label = "pos rate y", .prop = .position_rate, .axis = 1, .unit = .distance },
            .position_rate_z => .{ .label = "pos rate z", .prop = .position_rate, .axis = 2, .unit = .distance },
            .spherical_ra => .{ .label = "spherical RA", .prop = .position, .unit = .hours, .polar = true },
            .spherical_dec => .{ .label = "spherical dec", .prop = .position, .axis = 1, .unit = .degrees, .polar = true },
            .spherical_radius => .{ .label = "spherical r", .prop = .position, .axis = 2, .unit = .distance, .polar = true },
            .slide_rate_forward => .{ .label = "slide rate f", .prop = .slide_rate, .unit = .distance },
            .slide_rate_left => .{ .label = "slide rate l", .prop = .slide_rate, .axis = 1, .unit = .distance },
            .slide_rate_up => .{ .label = "slide rate u", .prop = .slide_rate, .axis = 2, .unit = .distance },
            .backaway => .{ .label = "backaway", .prop = .backaway, .unit = .distance, .of = .observer },
            .zenith_yaw => .{ .label = "zenith yaw", .prop = .zenith, .unit = .degrees, .of = .observer },
            .zenith_pitch => .{ .label = "zenith pitch", .prop = .zenith, .axis = 1, .unit = .degrees, .of = .observer },
            .zenith_roll => .{ .label = "zenith roll", .prop = .zenith, .axis = 2, .unit = .degrees, .of = .observer },
            .zenith_rate_yaw => .{ .label = "zen rate yaw", .prop = .zenith_rate, .unit = .degrees_rate, .of = .observer },
            .zenith_rate_pitch => .{ .label = "zen rate pit", .prop = .zenith_rate, .axis = 1, .unit = .degrees_rate, .of = .observer },
            .zenith_rate_roll => .{ .label = "zen rate rol", .prop = .zenith_rate, .axis = 2, .unit = .degrees_rate, .of = .observer },
            .date => .{ .label = "date", .prop = .date, .unit = .date, .of = .observer },
            .date_rate => .{ .label = "date rate", .prop = .date_rate, .unit = .days_rate, .of = .observer },
            .diurnal => .{ .label = "diurnal", .prop = .diurnal, .unit = .number, .of = .observer },
            .brightness => .{ .label = "brightness", .prop = .brightness, .unit = .percent },
            .trails => .{ .label = "trails", .prop = .trails, .unit = .percent, .of = .observer },
            .scale => .{ .label = "scale", .prop = .scale, .unit = .number, .of = .object, .all_axes = true },
            .scale_x => .{ .label = "scale x", .prop = .scale, .unit = .number, .of = .object },
            .scale_y => .{ .label = "scale y", .prop = .scale, .axis = 1, .unit = .number, .of = .object },
            .scale_z => .{ .label = "scale z", .prop = .scale, .axis = 2, .unit = .number, .of = .object },
            .parameter => .{ .label = "parameter", .prop = .parameter, .unit = .number, .of = .object },
            .frame => .{ .label = "frame", .prop = .frame, .unit = .number, .of = .object },
            .animate => .{ .label = "animate", .prop = .animate, .unit = .number, .of = .object },
        };
    }

    pub fn label(variable: Variable) []const u8 {
        return if (variable.info()) |it| it.label else "none";
    }
};

pub const Column = [4]Variable;

/// What the dials of a column turn for a command, from the top down; null for
/// a command no dial can have. Shows use `goto cartesian` and
/// `attitude inertial`, both with `rate`, `backaway`, `date`, and `adjust`
/// with `brightness` and `vectors`; the others are ours. That `vectors` are
/// those of `scale` is a guess.
pub fn ofCommand(command: []const []const u8) ?Column {
    if (command.len == 0) return null;
    const verb = keywords.match(keywords.Verb, command[0]) catch return null;
    const last = command[command.len - 1];
    const rate = command.len > 1 and last.len > 0 and std.ascii.startsWithIgnoreCase("rate", last);
    const second = if (command.len > 1) command[1] else "";
    return switch (verb) {
        .backaway => .{ .backaway, .none, .none, .none },
        .date => .{ if (rate) .date_rate else .date, .none, .none, .none },
        .diurnal => .{ .diurnal, .none, .none, .none },
        .attitude => switch (keywords.match(enum { inertial, relative }, second) catch return null) {
            .inertial => if (rate)
                .{ .attitude_rate_ra, .attitude_rate_dec, .attitude_rate_heading, .none }
            else
                .{ .attitude_ra, .attitude_dec, .attitude_heading, .none },
            .relative => if (rate) .{ .turn_rate_yaw, .turn_rate_pitch, .turn_rate_roll, .none } else null,
        },
        .goto => switch (keywords.match(enum { cartesian, relative, spherical }, second) catch return null) {
            .cartesian => if (rate)
                .{ .position_rate_x, .position_rate_y, .position_rate_z, .none }
            else
                .{ .position_x, .position_y, .position_z, .none },
            .relative => if (rate) .{ .slide_rate_forward, .slide_rate_left, .slide_rate_up, .none } else null,
            .spherical => if (rate) null else .{ .spherical_ra, .spherical_dec, .spherical_radius, .none },
        },
        .set => switch (keywords.match(enum { brightness, zenith }, second) catch return null) {
            .brightness => .{ if (command.len > 2) .trails else .brightness, .none, .none, .none },
            .zenith => if (rate)
                .{ .zenith_rate_yaw, .zenith_rate_pitch, .zenith_rate_roll, .none }
            else
                .{ .zenith_yaw, .zenith_pitch, .zenith_roll, .none },
        },
        .adjust => switch (keywords.match(enum { animate, brightness, frame, parameter, scale, vectors }, second) catch return null) {
            .animate => .{ .animate, .none, .none, .none },
            .brightness => .{ .brightness, .none, .none, .none },
            .frame => .{ .frame, .none, .none, .none },
            .parameter => .{ .parameter, .none, .none, .none },
            .scale => .{ .scale, .none, .none, .none },
            .vectors => .{ .scale_x, .scale_y, .scale_z, .none },
        },
        else => null,
    };
}
