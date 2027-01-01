//! Turns a record of a compiled show into the action that its line in the
//! text would give. For a dial command, the record keeps only which it is,
//! not the words.
const std = @import("std");
const act = @import("../Action.zig");
const compiled_show = @import("../../constants/compiled_show.zig");
const physical = @import("../../constants/physical.zig");
const keywords = @import("../keywords.zig");
const Names = @import("Names.zig");
const Records = @import("Records.zig");

const Action = act.Action;

pub const Error = Names.Error || error{
    /// No known show has this command or this form of it.
    UnknownCommand,
};

pub const Read = struct { verb: keywords.Verb, action: Action, until: f32 = 0 };

const word = Records.word;
const float = Records.float;

/// The form of a command.
fn formAt(comptime Form: type, record: []const u8, at: usize) error{UnknownCommand}!Form {
    return std.enums.fromInt(Form, word(record, at)) orelse error.UnknownCommand;
}

fn integer(record: []const u8, at: usize) i32 {
    return @bitCast(word(record, at));
}

fn double(record: []const u8, at: usize) f64 {
    if (at + 8 > record.len) return 0;
    return @bitCast(std.mem.readInt(u64, record[at..][0..8], .big));
}

fn small(record: []const u8, at: usize) u8 {
    return @intCast(std.math.clamp(integer(record, at), 0, 255));
}

/// Up to the terminating zero byte.
fn text(record: []const u8, at: usize) []const u8 {
    if (at >= record.len) return "";
    const rest = record[at..];
    return rest[0 .. std.mem.findScalar(u8, rest, 0) orelse rest.len];
}

fn lightYears(meters: f64) f64 {
    return meters / physical.light_year;
}

fn angles(record: []const u8, at: usize) [3]f64 {
    var degrees: [3]f64 = undefined;
    for (&degrees, 0..) |*angle, i| angle.* = std.math.radiansToDegrees(@as(f64, float(record, at + 4 * i)));
    return degrees;
}

fn doubleVector(record: []const u8, at: usize) [3]f64 {
    return .{ lightYears(double(record, at)), lightYears(double(record, at + 8)), lightYears(double(record, at + 16)) };
}

fn floatVector(record: []const u8, at: usize) [3]f64 {
    return .{ lightYears(float(record, at)), lightYears(float(record, at + 4)), lightYears(float(record, at + 8)) };
}

fn one(value: f64) [3]f64 {
    return .{ value, 0, 0 };
}

fn frame(number: u32) Error!act.Frame {
    return switch (std.enums.fromInt(compiled_show.Frame, number) orelse return error.UnknownCommand) {
        .stellar => .stellar,
        .galactic => .galactic,
        .precess => .precess,
        .obstinate => .obstinate,
    };
}

/// A star by its Digistar number, for which there is no name here.
fn star(arena: std.mem.Allocator, number: u32) error{OutOfMemory}!act.Star {
    return .{ "number", try arena.print("{d}", .{number}) };
}

/// `names` has the declarations so far, and receives that of this record.
pub fn read(arena: std.mem.Allocator, names: *Names, record: []const u8) Error!Read {
    return switch (try formAt(compiled_show.Command, record, compiled_show.at.command)) {
        .adjust => adjust(names, record),
        .attitude => attitude(names, record),
        .backaway => .{ .verb = .backaway, .until = float(record, 24), .action = .{ .set = .{ .prop = .backaway, .value = one(lightYears(double(record, 16))) } } },
        .body => body(names, record),
        .buttons => buttons(names, record),
        .clear => .{ .verb = .clear, .action = .{ .clear = slot(record) } },
        .@"continue" => .{ .verb = .@"continue", .action = .@"continue" },
        .date => date(record),
        .declare => {
            const name = text(record, 24);
            try names.declare(arena, record, name);
            return .{ .verb = .declare, .action = .{ .declare = .{ .name = name, .global = Names.isGlobal(record) } } };
        },
        .dials => dials(arena, names, record),
        .draw => .{ .verb = .draw, .action = .{ .draw = .{ .frame = try frame(word(record, 16)), .name = try names.object(record, 20) } } },
        .end => .{ .verb = .end, .action = .end },
        .erase => .{ .verb = .erase, .action = if (word(record, 16) == compiled_show.erase_all) .erase_all else .{ .erase = .{ .frame = try frame(word(record, 16)), .name = try names.object(record, 20) } } },
        .face => face(arena, names, record),
        .goto => goto(arena, names, record),
        .initialize => .{ .verb = .initialize, .action = .{ .initialize = .{ .definitions = true, .memberships = true } } },
        .main => .{ .verb = .main, .action = .main },
        .pause => .{ .verb = .pause, .action = .{ .pause = null } },
        .play => .{ .verb = .play, .action = .{ .play = .{ .path = text(record, 20), .clock = float(record, 16) } } },
        .projector => .{ .verb = .projector, .action = switch (try formAt(compiled_show.Projector, record, 16)) {
            .beam_on, .beam_off => |beam| .{ .beam = beam == .beam_on },
            .cover_closed, .cover_open => |cover| .{ .lens_cover = cover == .cover_closed },
        } },
        .reset => .{ .verb = .reset, .action = .{ .reset = try names.target(record, 16) } },
        .set => set(record),
        .show => show(arena, names, record),
        .stop => .{ .verb = .stop, .action = .stop },
        .synchronize => .{ .verb = .synchronize, .action = .{ .synchronize = switch (try formAt(compiled_show.Synchronize, record, 16)) {
            .follow => .{ .mode = .follow },
            .ignore => .{ .mode = .ignore },
            .lock => .{ .mode = .lock },
            .at => .{ .at = .{ .code = float(record, 20), .wait = word(record, 24) != 0 } },
        } } },
        .tour => .{ .verb = .tour, .action = if (word(record, 16) == compiled_show.tour_begin) .tour_begin else .tour_end },
        .save => .{ .verb = .save, .action = .{ .save = try names.target(record, 16) } },
        .initialize_bodies => .{ .verb = .initialize, .action = .init_bodies },
        .initialize_memberships => .{ .verb = .initialize, .action = .{ .initialize = .{ .definitions = false, .memberships = true } } },
    };
}

fn adjust(names: *Names, record: []const u8) Error!Read {
    const name = try names.object(record, 16);
    const value: f64 = @floatFromInt(integer(record, 28));
    const form = try formAt(compiled_show.Adjust, record, 24);
    const change: struct { act.Prop, [3]f64, f32 } = switch (form) {
        .brightness => .{ .brightness, one(value), float(record, 32) },
        .animate => .{ .animate, one(value), float(record, 32) },
        .scale => .{ .scale, .{ float(record, 32), float(record, 36), float(record, 40) }, float(record, 44) },
        .parameter => .{ .parameter, one(float(record, 28)), float(record, 32) },
        .frame => .{ .frame, one(value), float(record, 32) },
        else => return .{ .verb = .adjust, .action = switch (form) {
            .blink => .{ .blink = .{ .name = name, .group = if (value == 0) null else small(record, 28) } },
            .picture => .{ .picture = .{ .name = name, .path = text(record, 28) } },
            .ibid => .{ .ibid = .{ .name = name, .other = try names.object(record, 28) } },
            .undefine => .{ .undefine = name },
            .characters => .{ .characters = .{ .name = name, .text = text(record, 28) } },
            .focus => .{ .focus = .{ .name = name, .level = small(record, 28) } },
            .member_add => .{ .member_add = .{ .name = name, .other = try names.object(record, 28) } },
            .member_none => .{ .member_none = name },
            .member_remove => .{ .member_remove = .{ .name = name, .other = try names.object(record, 28) } },
            .sharp => .{ .sharp = .{ .name = name, .on = value != 0 } },
            .passes => .{ .passes = .{ .name = name, .count = small(record, 28) } },
            .brightness, .animate, .scale, .parameter, .frame => unreachable,
        } },
    };
    return .{ .verb = .adjust, .until = change[2], .action = .{ .set = .{ .target = name, .prop = change[0], .value = change[1] } } };
}

fn attitude(names: *Names, record: []const u8) Error!Read {
    const target = try names.target(record, 20);
    const turn = angles(record, 36);
    const action: Action = switch (try formAt(compiled_show.Attitude, record, 28)) {
        .celestial => .{ .celestial = .{ .target = target, .prop = .attitude, .value = turn } },
        .inertial => .{ .set = .{ .target = target, .prop = .attitude, .value = turn } },
        .celestial_rate, .inertial_rate => .{ .set = .{ .target = target, .prop = .attitude_rate, .value = turn } },
        .relative => .{ .turn = .{ .target = target, .by = turn } },
        .relative_rate => .{ .set = .{ .target = target, .prop = .turn_rate, .value = turn } },
        .stop => .{ .attitude_stop = target },
        .terrestrial => .{ .terrestrial = .{ .latitude = turn[0], .longitude = turn[1], .heading = turn[2] } },
        .terrestrial_here => .{ .terrestrial = .{ .here = true } },
        .rate_change => .{ .set = .{ .target = target, .prop = .attitude_rate, .value = turn, .relative = true } },
    };
    return .{ .verb = .attitude, .until = float(record, 16), .action = action };
}

fn goto(arena: std.mem.Allocator, names: *Names, record: []const u8) Error!Read {
    const target = try names.target(record, 20);
    const action: Action = switch (try formAt(compiled_show.Goto, record, 28)) {
        .position => .{ .set = .{ .target = target, .prop = .position, .value = doubleVector(record, 40) } },
        .rate => .{ .set = .{ .target = target, .prop = .position_rate, .value = floatVector(record, 36) } },
        .relative => .{ .slide = .{ .target = target, .by = floatVector(record, 36) } },
        .relative_rate => .{ .set = .{ .target = target, .prop = .slide_rate, .value = floatVector(record, 36) } },
        .object => switch (try names.at(record, 32)) {
            .name => |name| .{ .goto_object = .{ .target = target, .name = name } },
            .star => |number| .{ .goto_star = .{ .target = target, .star = try star(arena, number) } },
            .observer, .none => return error.UnknownObject,
        },
        .stop => .{ .goto_stop = target },
    };
    return .{ .verb = .goto, .until = float(record, 16), .action = action };
}

fn face(arena: std.mem.Allocator, names: *Names, record: []const u8) Error!Read {
    const target = try names.target(record, 20);
    const goal: act.Goal = switch (try formAt(compiled_show.Face, record, 40)) {
        .point => .{ .point = doubleVector(record, 56) },
        .object => switch (try names.at(record, 48)) {
            .observer, .none => .observer,
            .name => |name| .{ .object = name },
            .star => |number| .{ .star = try star(arena, number) },
        },
        .stop => return .{ .verb = .face, .until = float(record, 16), .action = .{ .face_stop = target } },
        .attitude => .{ .attitude = angles(record, 52) },
    };
    const roll: ?act.Roll = if (std.enums.fromInt(compiled_show.Roll, word(record, 28))) |kind|
        .{ .angle = angles(record, 36)[0], .rate = kind == .rate }
    else
        null;
    return .{ .verb = .face, .until = float(record, 16), .action = .{ .face = .{ .target = target, .goal = goal, .roll = roll } } };
}

fn body(names: *Names, record: []const u8) Error!Read {
    const name = try names.object(record, 16);
    return .{ .verb = .body, .action = switch (try formAt(compiled_show.Body, record, 24)) {
        .disk => .{ .body = .{ .name = name, .rendering = .disk } },
        .phased => .{ .body = .{ .name = name, .rendering = .phased } },
        .dot => .{ .body = .{ .name = name, .rendering = .dot } },
        .off => .{ .body = .{ .name = name, .rendering = .off } },
        .trail_on, .trail_off => |form| .{ .trail = .{ .name = name, .on = form == .trail_on } },
    } };
}

fn buttons(names: *Names, record: []const u8) Error!Read {
    const level = small(record, 20);
    const number = small(record, 24);
    const job: act.Job = switch (try formAt(compiled_show.Buttons, record, 16)) {
        .clear => return .{ .verb = .buttons, .action = .{ .buttons = if (number == 0) .clear_all else .{ .clear = .{ .level = level, .number = number } } } },
        .pause => .pause,
        .level_button => .{ .level = small(record, 28) },
        .on => return .{ .verb = .buttons, .action = .{ .buttons = .on } },
        .off => return .{ .verb = .buttons, .action = .{ .buttons = .off } },
        .object => .{ .object = .{ .name = try names.object(record, 28), .frame = try frame(word(record, 36)) } },
        .body => .{ .body = .{ .name = try names.object(record, 28), .show = switch (try formAt(compiled_show.ButtonBody, record, 36)) {
            .dot => .dot,
            .orrery => .orrery,
            .trail => .trail,
        } } },
        .play => .{ .play = text(record, 28) },
        .label => return .{ .verb = .buttons, .action = .{ .buttons = .{ .label = .{ .level = level, .number = number, .text = text(record, 28) } } } },
        .level => return .{ .verb = .buttons, .action = .{ .buttons = .{ .level = level } } },
    };
    return .{ .verb = .buttons, .action = .{ .buttons = .{ .job = .{ .level = level, .number = number, .job = job } } } };
}

fn dials(arena: std.mem.Allocator, names: *Names, record: []const u8) Error!Read {
    const change: act.Dials = switch (try formAt(compiled_show.DialsForm, record, 16)) {
        .on => .on,
        .off => .off,
        .column => column: {
            const command: []const []const u8 = switch (try formAt(compiled_show.Dial, record, 24)) {
                .scale => &.{ "scale", try arena.print("{d}", .{float(record, 36)}) },
                .nothing => &.{},
                .goto_cartesian => &.{ "goto", "cartesian" },
                .attitude_inertial => &.{ "attitude", "inertial" },
                .attitude_inertial_rate => &.{ "attitude", "inertial", "rate" },
                .backaway => &.{"backaway"},
                .brightness => &.{ "adjust", "brightness" },
                .date => &.{"date"},
                .vectors => &.{ "adjust", "vectors" },
            };
            break :column .{ .column = .{ .number = small(record, 20), .command = try arena.dupe([]const u8, command), .object = try names.target(record, 28) } };
        },
    };
    return .{ .verb = .dials, .action = .{ .dials = change } };
}

fn date(record: []const u8) Error!Read {
    const day = physical.seconds_per_day;
    const form = try formAt(compiled_show.Date, record, 20);
    const action: Action = switch (form) {
        .date => .{ .set = .{ .prop = .date, .value = one(double(record, 24) / day) } },
        .rate, .rate_change => .{ .set = .{ .prop = .date_rate, .value = one(float(record, 24) / day), .relative = form == .rate_change } },
        .now => .date_now,
        .today => .{ .date_today = double(record, 24) },
        .diurnal, .diurnal_change => .{ .set = .{ .prop = .diurnal, .value = one(double(record, 24)), .relative = form == .diurnal_change } },
        .step => .{ .date_step = .{ .days = float(record, 24) / day, .every = null } },
    };
    return .{ .verb = if (form == .diurnal or form == .diurnal_change) .diurnal else .date, .until = float(record, 16), .action = action };
}

fn set(record: []const u8) Error!Read {
    const form = try formAt(compiled_show.Set, record, 16);
    const percent: f64 = @floatFromInt(integer(record, 20));
    return switch (form) {
        .showtime => {
            const to: act.Forward = .{ .seconds = float(record, 24), .hold = false };
            return if (word(record, 20) == compiled_show.advance) .{ .verb = .advance, .action = .{ .advance = to } } else .{ .verb = .set, .action = .{ .showtime = to } };
        },
        .zenith, .zenith_rate => .{ .verb = .set, .until = float(record, 36), .action = .{ .set = .{ .prop = if (form == .zenith_rate) .zenith_rate else .zenith, .value = angles(record, 24) } } },
        .most_advance => .{ .verb = .set, .action = .{ .most_advance = float(record, 20) } },
        .directory => .{ .verb = .set, .action = .{ .directory = text(record, 20) } },
        .update => .{ .verb = .set, .action = .{ .update = float(record, 20) } },
        .brightness, .trails => .{ .verb = .set, .until = float(record, 24), .action = .{ .set = .{ .prop = if (form == .trails) .trails else .brightness, .value = one(percent) } } },
        .blink => .{ .verb = .set, .action = .{ .blink_group = .{ .group = small(record, 20), .period = float(record, 24), .on = float(record, 28), .offset = float(record, 32) } } },
    };
}

fn slot(record: []const u8) ?u8 {
    const number = small(record, 16);
    return if (number == 0) null else number;
}

fn show(arena: std.mem.Allocator, names: *Names, record: []const u8) Error!Read {
    const dome = slot(record);
    // The others do not affect the picture.
    const form = std.enums.fromInt(compiled_show.Show, word(record, 24)) orelse return .{ .verb = .show, .action = .ignored };
    if (form == .message) {
        // The oldest compiler puts the text 12 bytes later, after zeros.
        const old = record.len > 40 and std.mem.allEqual(u8, record[28..40], 0);
        return .{ .verb = .show, .action = .{ .message = .{ .text = text(record, if (old) 40 else 28), .dome = dome } } };
    }
    const about: ?act.StarReport = switch (form) {
        .star_name => .english,
        .star_ra => .ra,
        .star_declination => .declination,
        .star_distance => .distance,
        else => null,
    };
    if (about) |what| return .{ .verb = .show, .action = .{ .star_report = .{ .what = what, .star = try star(arena, word(record, 36)), .dome = dome } } };
    const what: act.Report = switch (form) {
        .update => .update,
        .cartesian => .cartesian,
        .inertial => .inertial,
        .date => .date,
        .showtime => .showtime,
        .synchronize => .synchronize,
        .all => .all,
        .date_rate => .date_rate,
        .message, .star_name, .star_ra, .star_declination, .star_distance => unreachable,
    };
    return .{ .verb = .show, .action = .{ .report = .{ .what = what, .target = try names.target(record, 32), .unit = null, .dome = dome } } };
}
