//! What may come next in a command, for completion. The parser is
//! the authority on what is accepted; this lists what is useful.
const std = @import("std");
const words = @import("../show/words.zig");

pub const Files = enum { shows, pictures, folders };

pub const Next = struct {
    keywords: []const []const u8 = &.{},
    /// The declared objects and the standard library's.
    objects: bool = false,
    files: ?Files = null,
    /// What to type where nothing can be listed.
    hint: []const u8 = "",
};

const frames = [_][]const u8{ "stellar", "obstinate", "galactic", "precess" };

const adjust_keys = [_][]const u8{
    "animate", "blink", "brightness", "definition", "depth",
    "draw",    "focus", "frame",      "membership", "parameter",
    "scale",   "sharp",
};
const show_keys = [_][]const u8{
    "backaway", "brightness", "cartesian", "date",    "galactic",
    "globals",  "inertial",   "jed",       "message", "obstinate",
    "precess",  "scale",      "showtime",  "stellar", "zenith",
};
const set_keys = [_][]const u8{ "blink", "brightness", "directory", "zenith" };
const date_keys = [_][]const u8{
    "rate", "january", "february",  "march",   "april",    "may",      "june",
    "july", "august",  "september", "october", "november", "december",
};

/// `text` as one of `keys`, by the language's rule for abbreviations.
fn key(comptime keys: []const []const u8, text: []const u8) ?[]const u8 {
    var found: ?[]const u8 = null;
    for (keys) |name| {
        if (std.ascii.eqlIgnoreCase(name, text)) return name;
        if (!std.ascii.startsWithIgnoreCase(name, text)) continue;
        if (found != null) return null;
        found = name;
    }
    return found;
}

fn is(found: ?[]const u8, name: []const u8) bool {
    return std.mem.eql(u8, found orelse return false, name);
}

/// Typed alone in the window, these close it. Only `end` is of the
/// show language.
const leaving = [_][]const u8{ "end", "exit", "quit" };

pub fn leaves(line: []const u8) bool {
    for (leaving) |word| {
        if (std.ascii.eqlIgnoreCase(line, word)) return true;
    }
    return false;
}

pub fn verbs() []const []const u8 {
    return comptime blk: {
        const all = std.enums.values(words.Verb);
        const own = leaving[1..];
        var names: [all.len + own.len][]const u8 = undefined;
        @memcpy(names[all.len..], own);
        for (all, 0..) |verb, i| names[i] = @tagName(verb);
        const result = names;
        break :blk &result;
    };
}

/// What can follow the complete words `before`.
pub fn after(before: []const []const u8) Next {
    if (before.len == 0) return .{ .keywords = verbs() };
    const verb = words.match(words.Verb, before[0]) catch return .{};
    const rest = before[1..];
    return switch (verb) {
        .adjust => adjust(rest),
        .attitude => attitude(rest),
        .goto => goto(rest),
        .face => face(rest),
        .play => if (rest.len == 0) .{ .files = .shows } else .{},
        .include => if (rest.len == 0) .{ .files = .shows } else .{},
        .draw => switch (rest.len) {
            0 => .{ .keywords = &frames },
            1 => .{ .objects = true },
            else => .{},
        },
        .erase => switch (rest.len) {
            0 => .{ .keywords = &(frames ++ .{"all"}) },
            1 => .{ .objects = true },
            else => .{},
        },
        .declare => switch (rest.len) {
            0 => .{ .keywords = &.{ "global", "local" } },
            1 => .{ .hint = "<name>" },
            else => .{},
        },
        .reset, .save => if (rest.len == 0) .{ .objects = true } else .{},
        .set => set(rest),
        .show => show(rest),
        .date => if (rest.len == 0)
            .{ .keywords = &date_keys, .hint = "<month> <day>, <year> [<time>], or a Julian date" }
        else if (is(key(&date_keys, rest[0]), "rate"))
            .{ .hint = "<days per second>, or <years>y" }
        else
            .{ .hint = "<day>, <year> [<hh:mm:ss>]" },
        .tour => if (rest.len == 0) .{ .keywords = &.{ "begin", "end" } } else .{},
        .backaway => if (rest.len == 0) .{ .hint = "<distance>[km|au|ly]" } else .{},
        .initialize => if (rest.len == 0) .{ .keywords = &.{ "bodies", "definitions", "memberships" } } else .{},
        .buttons => buttons(rest),
        .projector => if (rest.len == 0) .{ .keywords = &.{ "beam", "lenscover" } } else .{},
        else => .{},
    };
}

fn adjust(rest: []const []const u8) Next {
    if (rest.len == 0) return .{ .objects = true };
    if (rest.len == 1) return .{ .keywords = &adjust_keys };
    const what = key(&adjust_keys, rest[1]);
    if (is(what, "definition")) {
        const kinds = [_][]const u8{ "characters", "ibid", "null", "picture" };
        if (rest.len == 2) return .{ .keywords = &kinds };
        if (rest.len > 3) return .{};
        const kind = key(&kinds, rest[2]);
        if (is(kind, "picture")) return .{ .files = .pictures };
        if (is(kind, "ibid")) return .{ .objects = true };
        return if (is(kind, "characters")) .{ .hint = "'<text>'" } else .{};
    }
    if (is(what, "membership")) return switch (rest.len) {
        2 => .{ .keywords = &.{ "add", "none", "remove" } },
        3 => .{ .objects = true },
        else => .{},
    };
    if (is(what, "scale")) {
        const kinds = [_][]const u8{ "scalar", "vector" };
        if (rest.len == 2) return .{ .keywords = &kinds };
        return .{ .hint = if (is(key(&kinds, rest[2]), "scalar")) "<factor>" else "<x> <y> <z>" };
    }
    if (rest.len > 2) return .{};
    if (is(what, "sharp") or is(what, "blink")) return .{ .keywords = &.{ "on", "off" } };
    if (is(what, "brightness")) return .{ .hint = "<percent>" };
    if (is(what, "parameter")) return .{ .hint = "<0 to 1>" };
    if (is(what, "focus")) return .{ .hint = "<0 (softest) to 3 (sharp)>" };
    return .{ .hint = "<number>" };
}

fn attitude(rest: []const []const u8) Next {
    const kinds = [_][]const u8{ "celestial", "inertial", "relative", "stop", "terrestrial" };
    if (rest.len == 0) return .{ .keywords = &kinds };
    const kind = key(&kinds, rest[0]);
    if (is(kind, "stop")) return .{};
    if (is(kind, "terrestrial")) {
        return if (rest.len == 1) .{ .keywords = &.{"here"}, .hint = "<latitude> <longitude> <heading>" } else .{ .hint = "<latitude> <longitude> <heading>" };
    }
    const hint = if (is(kind, "relative")) "<yaw> <pitch> <roll>" else "<ra hours> <dec> <heading>";
    return if (rest.len == 1) .{ .keywords = &.{"rate"}, .hint = hint } else .{ .hint = hint };
}

fn goto(rest: []const []const u8) Next {
    const kinds = [_][]const u8{ "cartesian", "object", "relative", "spherical", "stop" };
    if (rest.len == 0) return .{ .keywords = &kinds };
    const kind = key(&kinds, rest[0]);
    if (is(kind, "stop")) return .{};
    if (is(kind, "object")) return if (rest.len == 1) .{ .objects = true } else .{};
    if (is(kind, "spherical")) return .{ .hint = "<ra hours> <dec> <distance>" };
    const hint = if (is(kind, "relative")) "<forward> <left> <up>" else "<x> <y> <z>";
    return if (rest.len == 1) .{ .keywords = &.{"rate"}, .hint = hint } else .{ .hint = hint };
}

fn face(rest: []const []const u8) Next {
    const kinds = [_][]const u8{ "cartesian", "inertial", "object", "observer", "spherical", "stop" };
    if (rest.len == 0) return .{ .keywords = &kinds };
    const kind = key(&kinds, rest[0]);
    if (is(kind, "object")) return if (rest.len == 1) .{ .objects = true } else .{};
    if (is(kind, "cartesian")) return .{ .hint = "<x> <y> <z>" };
    if (is(kind, "inertial")) return .{ .hint = "<ra hours> <dec> <heading>" };
    if (is(kind, "spherical")) return .{ .hint = "<ra hours> <dec> <distance>" };
    return .{};
}

fn set(rest: []const []const u8) Next {
    if (rest.len == 0) return .{ .keywords = &set_keys };
    const what = key(&set_keys, rest[0]);
    if (is(what, "directory")) return if (rest.len == 1) .{ .files = .folders } else .{};
    if (is(what, "brightness")) return .{ .hint = "<percent>" };
    if (is(what, "blink")) return .{ .hint = "<group> <period> <on time> <offset>" };
    return .{ .keywords = if (rest.len == 1) &.{"rate"} else &.{}, .hint = "<yaw> <pitch> <roll>" };
}

fn show(rest: []const []const u8) Next {
    if (rest.len == 0) return .{ .keywords = &show_keys };
    if (rest.len > 1) return .{};
    const what = key(&show_keys, rest[0]);
    if (is(what, "message")) return .{ .hint = "'<text>'" };
    for ([_][]const u8{ "brightness", "cartesian", "inertial", "scale" }) |name| {
        if (is(what, name)) return .{ .objects = true };
    }
    return .{};
}

fn buttons(rest: []const []const u8) Next {
    const jobs = [_][]const u8{ "clear", "label", "level", "object", "pause", "play" };
    if (rest.len == 0) return .{ .keywords = &.{ "all", "level", "off", "on" }, .hint = "<level>, <button>" };
    var numbers: usize = 0;
    while (numbers < rest.len and std.ascii.isDigit(rest[numbers][0])) numbers += 1;
    if (numbers == 0) return if (std.ascii.eqlIgnoreCase(rest[0], "all") and rest.len == 1) .{ .keywords = &.{"clear"} } else .{};
    if (rest.len == numbers) return .{ .keywords = &jobs, .hint = if (numbers == 1) "<button>" else "" };
    const job = key(&jobs, rest[numbers]);
    const more = rest.len - numbers - 1;
    if (is(job, "play") and more == 0) return .{ .files = .shows };
    if (is(job, "label") and more == 0) return .{ .hint = "'<three rows of six characters>'" };
    if (is(job, "object")) return if (more == 0) .{ .objects = true } else if (more == 1) .{ .keywords = &frames } else .{};
    return .{};
}

/// The qualifiers of a command.
pub fn qualifiers(first: []const u8) []const []const u8 {
    const verb = words.match(words.Verb, first) catch return &.{};
    return switch (verb) {
        .adjust => &.{ "until", "relative" },
        .attitude => &.{ "until", "object", "relative" },
        .goto => &.{ "until", "object" },
        .face => &.{ "until", "object", "roll" },
        .date => &.{ "until", "relative" },
        .set => &.{"until"},
        .play => &.{"clock"},
        .show => &.{ "object", "terminal", "dome" },
        .clear => &.{ "terminal", "dome" },
        else => &.{},
    };
}

/// What follows a qualifier.
pub fn afterQualifier(name: []const u8) Next {
    const all = [_][]const u8{ "until", "object", "dome", "terminal", "clock", "roll", "relative" };
    const what = key(&all, name);
    if (is(what, "object")) return .{ .objects = true };
    if (is(what, "until")) return .{ .hint = "+<seconds>" };
    if (is(what, "clock")) return .{ .hint = "<speed, 1 is normal>" };
    if (is(what, "roll")) return .{ .hint = "<heading>" };
    if (is(what, "dome") or is(what, "terminal")) return .{ .hint = "<slot>" };
    return .{};
}
