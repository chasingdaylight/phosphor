//! Turns a lexed line into an action.
const std = @import("std");
const physical = @import("../constants/physical.zig");
const lex = @import("lex.zig");
const keywords = @import("keywords.zig");
const value = @import("value.zig");
const act = @import("Action.zig");
const attitude_mod = @import("attitude.zig");
const Cursor = @import("parse/Cursor.zig");
const devices = @import("parse/devices.zig");
const theater = @import("parse/theater.zig");
const report = @import("parse/report.zig");
const time = @import("parse/time.zig");

const Action = act.Action;

pub const Error = Cursor.Error;
pub const Role = Cursor.Role;
pub const Fault = Cursor.Fault;

pub const Parsed = struct { verb: keywords.Verb, action: Action };

fn target(line: lex.Line) ?[]const u8 {
    const option = line.option(.object) orelse return null;
    return if (option.args.len > 0) option.args[0] else null;
}

pub fn parse(line: lex.Line) Error!Parsed {
    var cursor: Cursor = .{ .words = line.words };
    return read(&cursor, line);
}

/// Reports what each word is read as; `roles` has a place for each. Null if
/// the line is accepted.
pub fn examine(line: lex.Line, roles: []Role) ?Fault {
    @memset(roles, .unread);
    var cursor: Cursor = .{ .words = line.words, .roles = roles };
    _ = read(&cursor, line) catch |err| return .{ .err = err, .word = cursor.last, .expected = cursor.expected };
    return null;
}

/// Why the line is refused; null if it is not.
pub fn faultOf(line: lex.Line) ?Fault {
    return examine(line, &.{});
}

fn read(cursor: *Cursor, line: lex.Line) Error!Parsed {
    const verb = try cursor.keyword(keywords.Verb);
    const action: Action = switch (verb) {
        .adjust => try adjust(cursor, line),
        .attitude => try attitude(cursor, line),
        .goto => try goto(cursor, line),
        .set => try set(cursor, line),
        .date => try time.date(cursor, line),
        .declare => .{ .declare = .{
            .global = try cursor.keyword(enum { global, local }) == .global,
            .name = try cursor.next(),
        } },
        .draw => .{ .draw = .{ .frame = try cursor.keyword(act.Frame), .name = try cursor.next() } },
        .erase => if (cursor.accept("all")) .erase_all else .{ .erase = .{
            .frame = try cursor.keyword(act.Frame),
            .name = try cursor.next(),
        } },
        .backaway => .{ .set = .{
            .prop = .backaway,
            .value = .{ if (!cursor.atEnd()) try cursor.distance() else 0, 0, 0 },
        } },
        .reset => .{ .reset = if (!cursor.atEnd()) try cursor.next() else null },
        .play => .{ .play = .{
            .path = try cursor.next(),
            .clock = if (line.option(.clock)) |clock| blk: {
                cursor.last = if (clock.args.len > 0) clock.args[0] else null;
                break :blk value.number(cursor.last orelse return error.MissingWord) orelse return error.BadValue;
            } else 1,
        } },
        .include => .{ .include = try cursor.next() },
        .tour => switch (try cursor.keyword(enum { begin, end })) {
            .begin => .tour_begin,
            .end => .tour_end,
        },
        .end => .end,
        .face => try face(cursor, line),
        .initialize => if (cursor.atEnd())
            .{ .initialize = .{ .definitions = true, .memberships = true } }
        else switch (try cursor.keyword(enum { bodies, definitions, memberships })) {
            .bodies => .init_bodies,
            .definitions => .{ .initialize = .{ .definitions = true, .memberships = false } },
            .memberships => .{ .initialize = .{ .definitions = false, .memberships = true } },
        },
        .body => blk: {
            const name = try cursor.next();
            break :blk switch (try cursor.keyword(enum { rendering, trail })) {
                .rendering => .{ .body = .{ .name = name, .rendering = try cursor.keyword(act.Rendering) } },
                .trail => .{ .trail = .{ .name = name, .on = try cursor.keyword(enum { off, on }) == .on } },
            };
        },
        // None of it is read, not even the name.
        .make => blk: {
            _ = cursor.remaining(.name);
            break :blk .ignored;
        },
        .save => .{ .save = if (cursor.atEnd()) null else try cursor.next() },
        .diurnal => try time.diurnal(cursor, line),
        .advance => .{ .advance = try time.forward(cursor, line) },
        .synchronize => .{ .synchronize = try time.synchronize(cursor, line) },
        .pause => .{ .pause = if (cursor.atEnd()) null else try cursor.seconds() },
        .@"continue" => .@"continue",
        .stop => .stop,
        .main => .main,
        .show => try report.show(cursor, line),
        .clear => try report.clear(cursor, line),
        .buttons => .{ .buttons = try devices.buttons(cursor) },
        .dials => .{ .dials = try devices.dials(cursor, target(line)) },
        .projector => try devices.projector(cursor),
        .psun => try devices.disc(cursor, .sun),
        .pmoon => try devices.disc(cursor, .moon),
        .output => try devices.output(cursor, line),
        .audio => .{ .audio = try theater.audio(cursor) },
        .lights => .{ .lights = try theater.lights(cursor) },
    };
    return .{ .verb = verb, .action = action };
}

/// Some shows name the source of a model; the name is cut off there.
const source_extension = ".vdl";

fn withoutExtension(path: []const u8) []const u8 {
    return path[0 .. std.ascii.findIgnoreCase(path, source_extension) orelse path.len];
}

/// The oldest shows use `s` for `scale`, from before `sharp` existed.
fn isOldScale(cursor: *Cursor) bool {
    if (cursor.at + 1 >= cursor.words.len or cursor.words[cursor.at].len != 1) return false;
    const kind = cursor.words[cursor.at + 1];
    if (!std.ascii.startsWithIgnoreCase("scalar", kind) and !std.ascii.startsWithIgnoreCase("vector", kind)) return false;
    return cursor.accept("scale");
}

fn adjust(cursor: *Cursor, line: lex.Line) Error!Action {
    const name = try cursor.next();
    const Key = enum { animate, blink, brightness, definition, depth, draw, focus, frame, membership, parameter, scale, sharp };
    const key = if (isOldScale(cursor)) Key.scale else try cursor.keyword(Key);
    const prop: act.Prop = switch (key) {
        .animate => .animate,
        .brightness => .brightness,
        .frame => .frame,
        .parameter => .parameter,
        .depth => {
            // The depth cue of a model is in its file; this does not change it.
            _ = try cursor.integer();
            return .{ .depth = name };
        },
        .blink => {
            if (cursor.accept("off")) return .{ .blink = .{ .name = name, .group = null } };
            const group = if (cursor.accept("on")) 1 else try cursor.small();
            return .{ .blink = .{ .name = name, .group = group } };
        },
        .definition => return switch (try cursor.keyword(enum { characters, ibid, null, picture })) {
            .characters => {
                const quoted = try cursor.next();
                if (quoted[0] != '\'') return error.BadValue;
                return .{ .characters = .{ .name = name, .text = quoted[1..] } };
            },
            .ibid => .{ .ibid = .{ .name = name, .other = try cursor.next() } },
            .null => .{ .undefine = name },
            .picture => .{ .picture = .{ .name = name, .path = withoutExtension(try cursor.next()) } },
        },
        .draw => return .{ .passes = .{ .name = name, .count = try cursor.small() } },
        .focus => return .{ .focus = .{ .name = name, .level = try cursor.small() } },
        .membership => return switch (try cursor.keyword(enum { add, none, remove })) {
            .add => .{ .member_add = .{ .name = name, .other = try cursor.next() } },
            .none => .{ .member_none = name },
            .remove => .{ .member_remove = .{ .name = name, .other = try cursor.next() } },
        },
        .scale => return switch (try cursor.keyword(enum { scalar, vector })) {
            .scalar => {
                const s = try cursor.number();
                return .{ .set = .{ .target = name, .prop = .scale, .value = .{ s, s, s } } };
            },
            .vector => .{ .set = .{
                .target = name,
                .prop = .scale,
                .value = .{ try cursor.number(), try cursor.number(), try cursor.number() },
            } },
        },
        .sharp => return .{ .sharp = .{ .name = name, .on = try cursor.keyword(enum { on, off }) == .on } },
    };
    return .{ .set = .{
        .target = name,
        .prop = prop,
        .value = .{ if (prop == .parameter) try cursor.number() else try cursor.integer(), 0, 0 },
        .relative = line.option(.relative) != null,
    } };
}

fn attitude(cursor: *Cursor, line: lex.Line) Error!Action {
    switch (try cursor.keyword(enum { celestial, inertial, relative, stop, terrestrial })) {
        .celestial, .inertial => |frame| {
            const rate = cursor.accept("rate");
            const change: act.Set = .{
                .target = target(line),
                .prop = if (rate) .attitude_rate else .attitude,
                .value = try cursor.angles(true, rate),
                .relative = line.option(.relative) != null,
            };
            // The rates of the two frames differ too little to see.
            return if (frame == .celestial and !rate) .{ .celestial = change } else .{ .set = change };
        },
        .relative => {
            const rate = cursor.accept("rate");
            const by = try cursor.angles(false, rate);
            if (!rate) return .{ .turn = .{ .target = target(line), .by = by } };
            return .{ .set = .{
                .target = target(line),
                .prop = .turn_rate,
                .value = by,
                .relative = line.option(.relative) != null,
            } };
        },
        .stop => return .{ .attitude_stop = target(line) },
        .terrestrial => {
            if (cursor.accept("here")) return .{ .terrestrial = .{ .here = true } };
            const place = try cursor.angles(false, false);
            return .{ .terrestrial = .{ .latitude = place[0], .longitude = place[1], .heading = place[2] } };
        },
    }
}

fn rollOf(cursor: *Cursor, line: lex.Line) Error!?act.Roll {
    const option = line.option(.roll) orelse return null;
    const rate = option.args.len > 1 and std.ascii.startsWithIgnoreCase("rate", option.args[0]);
    cursor.last = if (option.args.len > 0) option.args[@intFromBool(rate)] else null;
    return .{ .angle = value.angle(cursor.last orelse return error.MissingWord) orelse return error.BadValue, .rate = rate };
}

fn face(cursor: *Cursor, line: lex.Line) Error!Action {
    const goal: act.Goal = switch (try cursor.keyword(enum { cartesian, inertial, object, observer, spherical, stop })) {
        .stop => return .{ .face_stop = target(line) },
        .observer => .observer,
        .object => blk: {
            const name = try cursor.next();
            break :blk if (!cursor.atEnd()) .{ .star = .{ name, try cursor.next() } } else .{ .object = name };
        },
        .inertial => .{ .attitude = try cursor.angles(true, false) },
        .cartesian => .{ .point = .{ try cursor.distance(), try cursor.distance(), try cursor.distance() } },
        .spherical => .{ .point = try spherical(cursor) },
    };
    return .{ .face = .{ .target = target(line), .goal = goal, .roll = try rollOf(cursor, line) } };
}

/// Right ascension, declination, and distance as a position.
fn spherical(cursor: *Cursor) Error![3]f64 {
    return attitude_mod.fromRaDec(physical.degrees_per_hour * try cursor.angle(), try cursor.angle(), try cursor.distance());
}

fn goto(cursor: *Cursor, line: lex.Line) Error!Action {
    switch (try cursor.keyword(enum { cartesian, object, relative, spherical, stop })) {
        .cartesian => {
            const rate = cursor.accept("rate");
            return .{ .set = .{
                .target = target(line),
                .prop = if (rate) .position_rate else .position,
                .value = .{ try cursor.distance(), try cursor.distance(), try cursor.distance() },
            } };
        },
        .spherical => {
            // The rate is the path of one second, in a straight line.
            const rate = cursor.accept("rate");
            return .{ .set = .{ .target = target(line), .prop = if (rate) .position_rate else .position, .value = try spherical(cursor) } };
        },
        .object => {
            const name = try cursor.next();
            // Two words name a star (`bs 4295`).
            if (!cursor.atEnd()) return .{ .goto_star = .{ .target = target(line), .star = .{ name, try cursor.next() } } };
            return .{ .goto_object = .{ .target = target(line), .name = name } };
        },
        .relative => {
            const rate = cursor.accept("rate");
            const by: [3]f64 = .{ try cursor.distance(), try cursor.distance(), try cursor.distance() };
            if (!rate) return .{ .slide = .{ .target = target(line), .by = by } };
            return .{ .set = .{ .target = target(line), .prop = .slide_rate, .value = by } };
        },
        .stop => return .{ .goto_stop = target(line) },
    }
}

fn set(cursor: *Cursor, line: lex.Line) Error!Action {
    switch (try cursor.keyword(enum { advance, blink, brightness, directory, showtime, target, update, zenith })) {
        .advance => return .{ .most_advance = try cursor.seconds() },
        .showtime => return .{ .showtime = try time.forward(cursor, line) },
        .update => return .{ .update = try cursor.number() },
        .target => return .{ .target = try cursor.next() },
        .blink => return .{ .blink_group = .{
            .group = try cursor.small(),
            .period = try cursor.number(),
            .on = try cursor.number(),
            .offset = if (!cursor.atEnd()) try cursor.number() else 0,
        } },
        .brightness => {
            const trails = cursor.accept("trails");
            return .{ .set = .{ .prop = if (trails) .trails else .brightness, .value = .{ try cursor.integer(), 0, 0 } } };
        },
        .directory => return .{ .directory = try cursor.next() },
        .zenith => {
            const rate = cursor.accept("rate");
            return .{ .set = .{
                .prop = if (rate) .zenith_rate else .zenith,
                .value = try cursor.angles(false, rate),
            } };
        },
    }
}
