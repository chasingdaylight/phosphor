//! Turns a lexed line into an action.
const std = @import("std");
const lex = @import("lex.zig");
const words = @import("words.zig");
const value = @import("value.zig");
const act = @import("Action.zig");
const calendar = @import("calendar.zig");

const Action = act.Action;

pub const Error = words.MatchError || error{ MissingWord, BadValue };

pub const Parsed = struct { verb: words.Verb, action: Action };

const Cursor = struct {
    words: []const []const u8,
    at: usize = 0,
    /// The path glued to a keyword (`pi/digistar/x`), to be read next.
    glued: ?[]const u8 = null,

    fn next(cursor: *Cursor) Error![]const u8 {
        if (cursor.glued) |path| {
            cursor.glued = null;
            return path;
        }
        if (cursor.at >= cursor.words.len) return error.MissingWord;
        defer cursor.at += 1;
        return cursor.words[cursor.at];
    }

    fn keyword(cursor: *Cursor, comptime E: type) Error!E {
        const word = try cursor.next();
        const slash = std.mem.findScalar(u8, word, '/') orelse return words.match(E, word);
        cursor.glued = word[slash..];
        return words.match(E, word[0..slash]);
    }

    /// Consumes `word` (or a prefix of it) if it comes next.
    fn accept(cursor: *Cursor, comptime word: []const u8) bool {
        if (cursor.at >= cursor.words.len) return false;
        const found = cursor.words[cursor.at];
        if (!std.ascii.isAlphabetic(found[0]) or !std.ascii.startsWithIgnoreCase(word, found)) return false;
        cursor.at += 1;
        return true;
    }

    fn number(cursor: *Cursor) Error!f64 {
        return value.number(try cursor.next()) orelse error.BadValue;
    }

    fn angle(cursor: *Cursor) Error!f64 {
        return value.angle(try cursor.next()) orelse error.BadValue;
    }

    fn distance(cursor: *Cursor) Error!f64 {
        if (cursor.at >= cursor.words.len) return error.MissingWord;
        return value.distance(cursor.words, &cursor.at) orelse error.BadValue;
    }

    fn small(cursor: *Cursor) Error!u8 {
        const n = try cursor.number();
        if (n < 0 or n > 255) return error.BadValue;
        return @intFromFloat(n);
    }
};

fn target(line: lex.Line) ?[]const u8 {
    const option = line.option(.object) orelse return null;
    return if (option.args.len > 0) option.args[0] else null;
}

pub fn parse(line: lex.Line) Error!Parsed {
    var cursor: Cursor = .{ .words = line.words };
    const verb = try cursor.keyword(words.Verb);
    const action: Action = switch (verb) {
        .adjust => try adjust(&cursor, line),
        .attitude => try attitude(&cursor, line),
        .goto => try goto(&cursor, line),
        .set => try set(&cursor, line),
        .date => try date(&cursor, line),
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
            .value = .{ if (cursor.at < line.words.len) try cursor.distance() else 0, 0, 0 },
        } },
        .reset => .{ .reset = if (cursor.at < line.words.len) try cursor.next() else null },
        .play => .{ .play = .{
            .path = try cursor.next(),
            .clock = if (line.option(.clock)) |clock|
                (if (clock.args.len > 0) value.number(clock.args[0]) orelse return error.BadValue else return error.MissingWord)
            else
                1,
        } },
        .include => .{ .include = try cursor.next() },
        .tour => switch (try cursor.keyword(enum { begin, end })) {
            .begin => .tour_begin,
            .end => .tour_end,
        },
        .end => .end,
        .face => try face(&cursor, line),
        .initialize => if (cursor.at >= line.words.len)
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
        .diurnal, .make => .unsupported,
        .buttons => .{ .buttons = try buttons(&cursor) orelse return .{ .verb = verb, .action = .ignored } },
        .show => try show(&cursor, line),
        .pause => .pause,
        .@"continue" => .@"continue",
        .stop => .stop,
        .advance, .clear, .dials, .main, .output, .pmoon, .projector, .psun, .save, .synchronize => .ignored,
    };
    return .{ .verb = verb, .action = action };
}

fn adjust(cursor: *Cursor, line: lex.Line) Error!Action {
    const name = try cursor.next();
    const Key = enum { animate, blink, brightness, definition, depth, draw, focus, frame, membership, parameter, scale, sharp };
    const key = try cursor.keyword(Key);
    const prop: act.Prop = switch (key) {
        .animate => .animate,
        .brightness => .brightness,
        .frame => .frame,
        .parameter => .parameter,
        .depth => return .unsupported,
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
            .picture => .{ .picture = .{ .name = name, .path = try cursor.next() } },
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
        .value = .{ try cursor.number(), 0, 0 },
        .relative = line.option(.relative) != null,
    } };
}

fn attitude(cursor: *Cursor, line: lex.Line) Error!Action {
    switch (try cursor.keyword(enum { celestial, inertial, relative, stop, terrestrial })) {
        // Celestial is read as inertial until its frame is known.
        .celestial, .inertial => {
            const rate = cursor.accept("rate");
            return .{ .set = .{
                .target = target(line),
                .prop = if (rate) .attitude_rate else .attitude,
                .value = .{ 15 * try cursor.angle(), try cursor.angle(), try cursor.angle() },
                .relative = line.option(.relative) != null,
            } };
        },
        .relative => {
            const rate = cursor.accept("rate");
            const by: [3]f64 = .{ try cursor.angle(), try cursor.angle(), try cursor.angle() };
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
            return .{ .terrestrial = .{
                .latitude = try cursor.angle(),
                .longitude = try cursor.angle(),
                .heading = try cursor.angle(),
            } };
        },
    }
}

fn rollOf(line: lex.Line) Error!?f64 {
    const option = line.option(.roll) orelse return null;
    // `/roll rate` is not followed.
    if (option.args.len != 1) return null;
    return value.angle(option.args[0]) orelse error.BadValue;
}

fn face(cursor: *Cursor, line: lex.Line) Error!Action {
    const goal: act.Goal = switch (try cursor.keyword(enum { cartesian, inertial, object, observer, spherical, stop })) {
        .stop => return .{ .face_stop = target(line) },
        .observer => .observer,
        .object => .{ .object = try cursor.next() },
        .inertial => .{ .attitude = .{ 15 * try cursor.angle(), try cursor.angle(), try cursor.angle() } },
        .cartesian => .{ .point = .{ try cursor.distance(), try cursor.distance(), try cursor.distance() } },
        .spherical => .{ .point = try spherical(cursor) },
    };
    return .{ .face = .{ .target = target(line), .goal = goal, .roll = try rollOf(line) } };
}

/// Right ascension, declination and distance as a position.
fn spherical(cursor: *Cursor) Error![3]f64 {
    const ra = std.math.degreesToRadians(15 * try cursor.angle());
    const dec = std.math.degreesToRadians(try cursor.angle());
    const radius = try cursor.distance();
    return .{ radius * @cos(dec) * @cos(ra), radius * @cos(dec) * @sin(ra), radius * @sin(dec) };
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
            if (cursor.accept("rate")) return .unsupported;
            return .{ .set = .{ .target = target(line), .prop = .position, .value = try spherical(cursor) } };
        },
        .object => {
            const name = try cursor.next();
            // Two words name a star (`bs 4295`).
            if (cursor.at < cursor.words.len) return .unsupported;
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
    _ = line;
    switch (try cursor.keyword(enum { advance, blink, brightness, directory, showtime, target, update, zenith })) {
        .advance, .showtime, .update, .target => return .ignored,
        .blink => return .{ .blink_group = .{
            .group = try cursor.small(),
            .period = try cursor.number(),
            .on = try cursor.number(),
            .offset = if (cursor.at < cursor.words.len) try cursor.number() else 0,
        } },
        .brightness => {
            if (cursor.accept("trails")) return .unsupported;
            return .{ .set = .{ .prop = .brightness, .value = .{ try cursor.number(), 0, 0 } } };
        },
        .directory => return .{ .directory = try cursor.next() },
        .zenith => {
            const rate = cursor.accept("rate");
            return .{ .set = .{
                .prop = if (rate) .zenith_rate else .zenith,
                .value = .{ try cursor.angle(), try cursor.angle(), try cursor.angle() },
            } };
        },
    }
}

const Shown = enum {
    all,
    backaway,
    bayer,
    blink,
    bodies,
    brightness,
    bs,
    cartesian,
    celestial,
    date,
    declination,
    definition,
    directory,
    distance,
    dm,
    draw,
    english,
    flamsteed,
    galactic,
    gc,
    globals,
    hd,
    inertial,
    info,
    jed,
    locals,
    memberships,
    message,
    obstinate,
    parallax,
    parent,
    precess,
    ra,
    resultant,
    sao,
    scale,
    showtime,
    spectral,
    spherical,
    starnumber,
    stellar,
    synchronize,
    trails,
    update,
    vmag,
    zenith,
};

fn show(cursor: *Cursor, line: lex.Line) Error!Action {
    // A quote may be glued to nothing; an unknown form is no error,
    // since none of them changes the picture.
    const kind = cursor.keyword(Shown) catch return .ignored;
    if (kind == .message) {
        const quoted = try cursor.next();
        return .{ .message = if (quoted[0] == '\'') quoted[1..] else quoted };
    }
    const what = std.meta.stringToEnum(act.Report, @tagName(kind)) orelse .other;
    const name = if (cursor.at < cursor.words.len) try cursor.next() else target(line);
    return .{ .report = .{ .what = what, .target = name } };
}

/// Null for a form without use here (`body NAME orrery`).
fn buttons(cursor: *Cursor) Error!?act.Buttons {
    if (cursor.at < cursor.words.len and value.number(cursor.words[cursor.at]) == null) {
        return switch (try cursor.keyword(enum { all, level, off, on })) {
            .all => .clear_all,
            .level => .{ .level = try cursor.small() },
            .off => .off,
            .on => .on,
        };
    }
    var level: u8 = 1;
    var number = try cursor.small();
    if (cursor.at < cursor.words.len and value.number(cursor.words[cursor.at]) != null) {
        level = number;
        number = try cursor.small();
    }
    const job: act.Job = switch (try cursor.keyword(enum { body, clear, label, level, object, pause, play })) {
        .body => blk: {
            const name = try cursor.next();
            const how = if (cursor.at < cursor.words.len) try cursor.keyword(enum { dot, orrery, trail }) else .dot;
            if (how == .orrery) return null;
            break :blk .{ .body = .{ .name = name, .trail = how == .trail } };
        },
        .clear => return .{ .clear = .{ .level = level, .number = number } },
        .label => {
            const quoted = try cursor.next();
            return .{ .label = .{ .level = level, .number = number, .text = if (quoted[0] == '\'') quoted[1..] else quoted } };
        },
        .level => .{ .level = try cursor.small() },
        .object => blk: {
            const name = try cursor.next();
            const framed = cursor.at < cursor.words.len;
            break :blk .{ .object = .{ .name = name, .frame = if (framed) try cursor.keyword(act.Frame) else .stellar } };
        },
        .pause => .pause,
        .play => .{ .play = try cursor.next() },
    };
    return .{ .job = .{ .level = level, .number = number, .job = job } };
}

fn date(cursor: *Cursor, line: lex.Line) Error!Action {
    if (cursor.accept("rate")) {
        const word = try cursor.next();
        const years = std.ascii.endsWithIgnoreCase(word, "y");
        var rate = value.number(word[0 .. word.len - @intFromBool(years)]) orelse return error.BadValue;
        if (years or cursor.accept("years")) rate *= 365.25;
        return .{ .set = .{ .prop = .date_rate, .value = .{ rate, 0, 0 }, .relative = line.option(.relative) != null } };
    }
    if (cursor.words.len == 2) {
        if (value.number(cursor.words[1])) |jed| return .{ .set = .{ .prop = .date, .value = .{ jed, 0, 0 } } };
    }
    if (calendar.julianDate(cursor.words[1..])) |jd| return .{ .set = .{ .prop = .date, .value = .{ jd, 0, 0 } } };
    // `now`, `today` and `step`.
    return .unsupported;
}
