//! What may come next in a command, for completion. Lists what is useful;
//! the parser decides what is accepted.
const std = @import("std");
const shell = @import("shell.zig");
const Action = @import("../show/Action.zig");
const keywords = @import("../show/keywords.zig");
const DiscProjector = @import("../show/DiscProjector.zig");

pub const Files = enum {
    shows,
    pictures,
    folders,
    /// Editable files, listed with the extension.
    texts,
};

pub const Next = struct {
    keywords: []const []const u8 = &.{},
    /// The declared objects and those of the standard library.
    objects: bool = false,
    files: ?Files = null,
    /// Says what to type where nothing can be listed.
    hint: []const u8 = "",
};

const frame_keys = [_][]const u8{ "stellar", "obstinate", "galactic", "precess" };

const adjust_keys = [_][]const u8{
    "animate", "blink", "brightness", "definition", "depth",
    "draw",    "focus", "frame",      "membership", "parameter",
    "scale",   "sharp",
};
const show_keys = [_][]const u8{
    "all",         "backaway",    "bayer",     "blink",     "bodies",
    "brightness",  "bs",          "cartesian", "celestial", "date",
    "declination", "definition",  "directory", "distance",  "dm",
    "draw",        "english",     "flamsteed", "galactic",  "gc",
    "globals",     "hd",          "inertial",  "info",      "jed",
    "locals",      "memberships", "message",   "obstinate", "parallax",
    "parent",      "precess",     "ra",        "resultant", "sao",
    "scale",       "showtime",    "spectral",  "spherical", "starnumber",
    "stellar",     "synchronize", "trails",    "update",    "vmag",
    "zenith",
};
const set_keys = [_][]const u8{ "advance", "blink", "brightness", "directory", "showtime", "target", "update", "zenith" };
const date_keys = [_][]const u8{
    "now",       "today",   "step",     "rate",     "january", "february",
    "march",     "april",   "may",      "june",     "july",    "august",
    "september", "october", "november", "december",
};

const light_keys = [_][]const u8{ "cove", "house", "status", "strobe" };
const audio_keys = [_][]const u8{ "goto", "pause", "play", "source", "status", "stop", "volume" };

/// `text` as one of `keys`, by the abbreviation rule of the language.
fn matchKey(comptime keys: []const []const u8, text: []const u8) ?[]const u8 {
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

pub fn verbs() []const []const u8 {
    return comptime blk: {
        const result = keywords.namesOf(keywords.Verb) ++ shell.names;
        break :blk result;
    };
}

/// What can follow the complete words `before`.
pub fn after(before: []const []const u8) Next {
    if (before.len == 0) return .{ .keywords = verbs() };
    const rest = before[1..];
    if (shell.is(before[0], "cd") or shell.is(before[0], "ls")) return if (rest.len == 0) .{ .files = .folders } else .{};
    if (shell.is(before[0], "edit")) return if (rest.len == 0) .{ .files = .texts } else .{};
    if (shell.is(before[0], "man") or shell.is(before[0], "help")) return if (rest.len == 0) .{ .keywords = verbs(), .hint = "<command or topic>" } else .{};
    const verb = keywords.match(keywords.Verb, before[0]) catch return .{};
    return switch (verb) {
        .adjust => adjust(rest),
        .attitude => attitude(rest),
        .goto => goto(rest),
        .face => face(rest),
        .play => if (rest.len == 0) .{ .files = .shows } else .{},
        .include => if (rest.len == 0) .{ .files = .shows } else .{},
        .draw => switch (rest.len) {
            0 => .{ .keywords = &frame_keys },
            1 => .{ .objects = true },
            else => .{},
        },
        .erase => switch (rest.len) {
            0 => .{ .keywords = &(frame_keys ++ .{"all"}) },
            1 => .{ .objects = true },
            else => .{},
        },
        .declare => switch (rest.len) {
            0 => .{ .keywords = &.{ "global", "local" } },
            1 => .{ .hint = "<name>" },
            else => .{},
        },
        .reset, .save, .make => if (rest.len == 0) .{ .objects = true } else .{},
        .set => set(rest),
        .show => show(rest),
        .date => date(rest),
        .body => switch (rest.len) {
            0 => .{ .objects = true },
            1 => .{ .keywords = &.{ "rendering", "trail" } },
            2 => .{ .keywords = if (is(matchKey(&.{ "rendering", "trail" }, rest[1]), "trail")) &.{ "off", "on" } else keywords.namesOf(Action.Rendering) },
            else => .{},
        },
        .diurnal => if (rest.len == 0) .{ .hint = "<times as fast as the Earth turns>" } else .{},
        .advance => if (rest.len == 0) .{ .hint = "<seconds or m:s>" } else .{},
        .pause => if (rest.len == 0) .{ .hint = "<seconds>, or nothing" } else .{},
        .synchronize => if (rest.len == 0) .{ .keywords = &.{ "follow", "ignore", "lock" }, .hint = "<time code>" } else .{},
        .dials => if (rest.len == 0) .{ .keywords = &.{ "off", "on" }, .hint = "<1 or 2> <command>" } else if (rest.len == 1 and (is(rest[0], "1") or is(rest[0], "2"))) .{ .keywords = &.{ "adjust", "attitude", "backaway", "date", "goto", "scale" } } else .{},
        .output => if (rest.len == 0) .{ .keywords = &.{"stop"}, .hint = "<time>" } else .{},
        .psun, .pmoon => disc(rest),
        .lights => switch (rest.len) {
            0 => .{ .keywords = &light_keys },
            1 => .{ .keywords = if (is(matchKey(&light_keys, rest[0]), "house") or is(matchKey(&light_keys, rest[0]), "cove")) &.{ "off", "on" } else &.{} },
            else => .{},
        },
        .audio => audio(rest),
        .tour => if (rest.len == 0) .{ .keywords = &.{ "begin", "end" } } else .{},
        .backaway => if (rest.len == 0) .{ .hint = "<distance>[km|au|ly]" } else .{},
        .initialize => if (rest.len == 0) .{ .keywords = &.{ "bodies", "definitions", "memberships" } } else .{},
        .buttons => buttons(rest),
        .projector => switch (rest.len) {
            0 => .{ .keywords = &.{ "beam", "lenscover" } },
            1 => .{ .keywords = if (is(matchKey(&.{ "beam", "lenscover" }, rest[0]), "beam")) &.{ "off", "on" } else &.{ "close", "open" } },
            else => .{},
        },
        else => .{},
    };
}

fn audio(rest: []const []const u8) Next {
    if (rest.len == 0) return .{ .keywords = &audio_keys };
    const what = matchKey(&audio_keys, rest[0]);
    if (rest.len == 2 and is(what, "goto") and is(matchKey(&.{"code"}, rest[1]), "code")) return .{ .hint = "<time code>" };
    if (rest.len > 1) return .{};
    if (is(what, "play")) return .{ .hint = "<audio file>, or nothing to go on" };
    if (is(what, "goto")) return .{ .keywords = &.{"code"}, .hint = "<time in the file>" };
    if (is(what, "source")) return .{ .keywords = &.{ "auto", "file", "input" } };
    if (is(what, "volume")) return .{ .hint = "<percent>" };
    return .{};
}

fn date(rest: []const []const u8) Next {
    if (rest.len == 0) return .{ .keywords = &date_keys, .hint = "<month> <day>, <year> [<time>], or a Julian date" };
    const what = matchKey(&date_keys, rest[0]);
    if (is(what, "now")) return .{};
    if (is(what, "today")) return if (rest.len == 1) .{ .hint = "<local time as hh:mm>, or nothing for midnight" } else .{};
    if (is(what, "rate")) return .{ .hint = "<days per second>, or <years>y" };
    if (is(what, "step")) return .{ .hint = "<days>, or <years>y; /clock <seconds> repeats it" };
    return .{ .hint = "<day>, <year> [<hh:mm:ss>]" };
}

/// The projectors for the Sun and the Moon.
fn disc(rest: []const []const u8) Next {
    if (rest.len == 0) return .{ .keywords = comptime keywords.namesOf(DiscProjector.Setting) ++ .{ "autoiris", "beam", "elevator", "reset", "status" } };
    if (is(rest[0], "elevator")) return .{ .keywords = &.{ "down", "up" } };
    if (is(rest[0], "autoiris") or is(rest[0], "beam")) return .{ .keywords = &.{ "off", "on" } };
    return if (is(rest[0], "reset") or is(rest[0], "status")) .{} else .{ .hint = "<number>" };
}

fn adjust(rest: []const []const u8) Next {
    if (rest.len == 0) return .{ .objects = true };
    if (rest.len == 1) return .{ .keywords = &adjust_keys };
    const what = matchKey(&adjust_keys, rest[1]);
    if (is(what, "definition")) {
        const kinds = [_][]const u8{ "characters", "ibid", "null", "picture" };
        if (rest.len == 2) return .{ .keywords = &kinds };
        if (rest.len > 3) return .{};
        const kind = matchKey(&kinds, rest[2]);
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
        return .{ .hint = if (is(matchKey(&kinds, rest[2]), "scalar")) "<factor>" else "<x> <y> <z>" };
    }
    if (rest.len > 2) return .{};
    if (is(what, "sharp") or is(what, "blink")) return .{ .keywords = &.{ "on", "off" } };
    if (is(what, "brightness")) return .{ .hint = "<percent>" };
    if (is(what, "parameter")) return .{ .hint = "<0 to 1>" };
    if (is(what, "depth")) return .{ .hint = "<number>, without effect" };
    if (is(what, "focus")) return .{ .hint = "<0 (softest) to 3 (sharp)>" };
    return .{ .hint = "<number>" };
}

fn attitude(rest: []const []const u8) Next {
    const kinds = [_][]const u8{ "celestial", "inertial", "relative", "stop", "terrestrial" };
    if (rest.len == 0) return .{ .keywords = &kinds };
    const kind = matchKey(&kinds, rest[0]);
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
    const kind = matchKey(&kinds, rest[0]);
    if (is(kind, "stop")) return .{};
    if (is(kind, "object")) return if (rest.len == 1) .{ .objects = true } else .{};
    const hint = if (is(kind, "relative")) "<forward> <left> <up>" else if (is(kind, "spherical")) "<ra hours> <dec> <distance>" else "<x> <y> <z>";
    return if (rest.len == 1) .{ .keywords = &.{"rate"}, .hint = hint } else .{ .hint = hint };
}

fn face(rest: []const []const u8) Next {
    const kinds = [_][]const u8{ "cartesian", "inertial", "object", "observer", "spherical", "stop" };
    if (rest.len == 0) return .{ .keywords = &kinds };
    const kind = matchKey(&kinds, rest[0]);
    if (is(kind, "object")) return if (rest.len == 1) .{ .objects = true } else .{};
    if (is(kind, "cartesian")) return .{ .hint = "<x> <y> <z>" };
    if (is(kind, "inertial")) return .{ .hint = "<ra hours> <dec> <heading>" };
    if (is(kind, "spherical")) return .{ .hint = "<ra hours> <dec> <distance>" };
    return .{};
}

fn set(rest: []const []const u8) Next {
    if (rest.len == 0) return .{ .keywords = &set_keys };
    const what = matchKey(&set_keys, rest[0]);
    if (is(what, "directory")) return if (rest.len == 1) .{ .files = .folders } else .{};
    if (is(what, "brightness")) return if (rest.len == 1) .{ .keywords = &.{"trails"}, .hint = "<percent>" } else .{ .hint = "<percent>" };
    if (is(what, "advance")) return .{ .hint = "<seconds>" };
    if (is(what, "showtime")) return .{ .hint = "<seconds or m:s>" };
    if (is(what, "update")) return .{ .hint = "<milliseconds>" };
    if (is(what, "target")) return if (rest.len == 1) .{ .objects = true } else .{};
    if (is(what, "blink")) return .{ .hint = "<group> <period> <on time> <offset>" };
    return .{ .keywords = if (rest.len == 1) &.{"rate"} else &.{}, .hint = "<yaw> <pitch> <roll>" };
}

fn show(rest: []const []const u8) Next {
    if (rest.len == 0) return .{ .keywords = &show_keys };
    const what = matchKey(&show_keys, rest[0]) orelse return .{};
    if (std.meta.stringToEnum(Action.StarReport, what) != null) return if (rest.len == 1) .{ .keywords = &.{"star"} } else .{ .hint = "<star, as vega or tau cet>" };
    if (rest.len > 1) return .{};
    if (is(what, "message")) return .{ .hint = "'<text>'" };
    if (is(what, "date")) return .{ .keywords = &.{"rate"} };
    for ([_][]const u8{ "all", "brightness", "cartesian", "celestial", "definition", "inertial", "memberships", "parent", "resultant", "scale", "spherical" }) |name| {
        if (is(what, name)) return .{ .objects = true };
    }
    return .{};
}

fn buttons(rest: []const []const u8) Next {
    const jobs = [_][]const u8{ "body", "clear", "label", "level", "object", "pause", "play" };
    if (rest.len == 0) return .{ .keywords = &.{ "all", "level", "off", "on" }, .hint = "<level>, <button>" };
    var numbers: usize = 0;
    while (numbers < rest.len and std.ascii.isDigit(rest[numbers][0])) numbers += 1;
    if (numbers == 0) return if (std.ascii.eqlIgnoreCase(rest[0], "all") and rest.len == 1) .{ .keywords = &.{"clear"} } else .{};
    if (rest.len == numbers) return .{ .keywords = &jobs, .hint = if (numbers == 1) "<button>" else "" };
    const job = matchKey(&jobs, rest[numbers]);
    const more = rest.len - numbers - 1;
    if (is(job, "play") and more == 0) return .{ .files = .shows };
    if (is(job, "label") and more == 0) return .{ .hint = "'<three rows of six characters>'" };
    if (is(job, "body")) return if (more == 0) .{ .objects = true } else if (more == 1) .{ .keywords = &.{ "dot", "orrery", "trail" } } else .{};
    if (is(job, "object")) return if (more == 0) .{ .objects = true } else if (more == 1) .{ .keywords = &frame_keys } else .{};
    return .{};
}

/// The qualifiers of a command.
pub fn qualifiers(first: []const u8) []const []const u8 {
    const verb = keywords.match(keywords.Verb, first) catch return &.{};
    return switch (verb) {
        .adjust => &.{ "until", "relative" },
        .attitude => &.{ "until", "object", "relative" },
        .goto => &.{ "until", "object" },
        .face => &.{ "until", "object", "roll" },
        .date => &.{ "until", "relative", "clock" },
        .diurnal => &.{ "until", "relative" },
        .advance => &.{ "pause", "wait" },
        .synchronize => &.{"wait"},
        .output => &.{"continuous"},
        .dials => &.{"object"},
        .set => &.{ "until", "pause", "wait" },
        .play => &.{"clock"},
        .show => &.{ "object", "terminal", "dome" },
        .clear => &.{ "terminal", "dome" },
        else => &.{},
    };
}

/// What follows a qualifier.
pub fn afterQualifier(name: []const u8) Next {
    const all = [_][]const u8{ "until", "object", "dome", "terminal", "clock", "roll", "relative", "pause", "wait", "continuous" };
    const what = matchKey(&all, name);
    if (is(what, "object")) return .{ .objects = true };
    if (is(what, "until")) return .{ .hint = "+<seconds>" };
    if (is(what, "clock")) return .{ .hint = "<speed, 1 is normal>, or for date step <seconds>" };
    if (is(what, "roll")) return .{ .hint = "<heading>" };
    if (is(what, "dome") or is(what, "terminal")) return .{ .hint = "<slot>" };
    return .{};
}
