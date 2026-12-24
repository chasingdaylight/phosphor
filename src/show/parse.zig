//! Turns a lexed line into an action.
const std = @import("std");
const lex = @import("lex.zig");
const words = @import("words.zig");
const value = @import("value.zig");
const act = @import("Action.zig");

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
        .body, .diurnal, .face, .initialize, .make => .unsupported,
        .advance, .buttons, .clear, .@"continue", .dials, .main, .output, .pause, .pmoon, .projector, .psun, .save, .show, .stop, .synchronize => .ignored,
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
        .blink, .depth => return .unsupported,
        .definition => return switch (try cursor.keyword(enum { characters, ibid, null, picture })) {
            .characters => .unsupported,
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
        .relative => return .unsupported,
        .stop => return .{ .set = .{ .target = target(line), .prop = .attitude_rate, .value = .{ 0, 0, 0 } } },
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
            const ra = std.math.degreesToRadians(15 * try cursor.angle());
            const dec = std.math.degreesToRadians(try cursor.angle());
            const radius = try cursor.distance();
            return .{ .set = .{
                .target = target(line),
                .prop = .position,
                .value = .{ radius * @cos(dec) * @cos(ra), radius * @cos(dec) * @sin(ra), radius * @sin(dec) },
            } };
        },
        .object => {
            const name = try cursor.next();
            // Two words name a star (`bs 4295`).
            if (cursor.at < cursor.words.len) return .unsupported;
            return .{ .goto_object = .{ .target = target(line), .name = name } };
        },
        .relative => return .unsupported,
        .stop => return .{ .set = .{ .target = target(line), .prop = .position_rate, .value = .{ 0, 0, 0 } } },
    }
}

fn set(cursor: *Cursor, line: lex.Line) Error!Action {
    _ = line;
    switch (try cursor.keyword(enum { advance, blink, brightness, directory, showtime, target, update, zenith })) {
        .advance, .showtime, .update, .target => return .ignored,
        .blink => return .unsupported,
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
    // Conventional dates, `now`, `today` and `step`.
    return .unsupported;
}
