//! Splits a line of a show file into its time code, words, and qualifiers.
const std = @import("std");
const keywords = @import("keywords.zig");

pub const Time = struct {
    seconds: f64,
    /// Written with a leading `+`: counted from the previous line.
    relative: bool,
};

/// In the order prefixes are resolved (`/c` is `/clock`).
pub const Qualifier = enum { until, object, dome, terminal, clock, prompt, parameter, wait, roll, relative, pause, continuous };

pub const Option = struct {
    kind: Qualifier,
    /// The qualifier itself, with its slash.
    text: []const u8,
    args: []const []const u8,
};

pub const Line = struct {
    time: ?Time = null,
    /// A quoted string keeps its opening quote as its first byte.
    words: []const []const u8 = &.{},
    options: []const Option = &.{},

    /// Of two of a kind, the last one counts.
    pub fn option(line: Line, kind: Qualifier) ?Option {
        var last: ?Option = null;
        for (line.options) |found| {
            if (found.kind == kind) last = found;
        }
        return last;
    }
};

/// `[+][[h:]m:]s[.f]`; null if the word is not a time code.
pub fn parseTime(field: []const u8) ?Time {
    const relative = field.len > 0 and field[0] == '+';
    const body = field[@intFromBool(relative)..];
    if (body.len == 0) return null;
    var seconds: f64 = 0;
    var fields: usize = 0;
    var digits: usize = 0;
    var parts = std.mem.splitScalar(u8, body, ':');
    while (parts.next()) |part| {
        fields += 1;
        if (fields > 3) return null;
        const last = parts.peek() == null;
        for (part) |c| {
            if (std.ascii.isDigit(c)) digits += 1 else if (c != '.' or !last) return null;
        }
        if (std.mem.count(u8, part, ".") > 1) return null;
        const value = if (part.len == 0 or std.mem.eql(u8, part, ".")) 0 else std.fmt.parseFloat(f64, part) catch return null;
        seconds = seconds * 60 + value;
    }
    if (digits == 0) return null;
    return .{ .seconds = seconds, .relative = relative };
}

/// The position of the first `;` outside quotes.
pub fn commentAt(raw: []const u8) ?usize {
    var quoted = false;
    for (raw, 0..) |c, i| {
        if (c == '\'') quoted = !quoted;
        if (c == ';' and !quoted) return i;
    }
    return null;
}

/// The text before the comment, without a CR.
pub fn stripComment(raw: []const u8) []const u8 {
    return std.mem.trim(u8, raw[0 .. commentAt(raw) orelse raw.len], " \t\r");
}

pub fn qualifierNamed(word: []const u8) ?Qualifier {
    for (std.enums.values(Qualifier)) |kind| {
        if (std.ascii.startsWithIgnoreCase(@tagName(kind), word)) return kind;
    }
    return null;
}

const blank = " \t,";

fn abbreviates(word: []const u8, keyword: []const u8) bool {
    return word.len > 0 and std.ascii.startsWithIgnoreCase(keyword, word);
}

const Span = struct { start: usize, end: usize };

/// The file name of a command. It extends to the next blank, and no `/` in it
/// begins a qualifier.
fn fileName(code: []const u8) ?Span {
    var tokens = std.mem.tokenizeAny(u8, code, blank);
    const verb = keywords.match(keywords.Verb, tokens.next() orelse return null) catch return null;
    switch (verb) {
        .play, .include => {},
        .audio => {
            // `p` alone could be `pause`.
            const word = tokens.next() orelse return null;
            if (word.len < 2 or !abbreviates(word, "play")) return null;
        },
        .set => if (!abbreviates(tokens.next() orelse return null, "directory")) return null,
        .adjust => {
            _ = tokens.next();
            if (!abbreviates(tokens.next() orelse return null, "definition")) return null;
            if (!abbreviates(tokens.next() orelse return null, "picture")) return null;
        },
        .buttons => while (tokens.next()) |word| {
            if (word.len > 1 and abbreviates(word, "play")) break;
        } else return null,
        else => return null,
    }
    const name = tokens.next() orelse return null;
    // `play /clock 2 ship` has the qualifier first.
    if (std.mem.findScalarLast(u8, name, '/') orelse 0 == 0) return null;
    const start = @intFromPtr(name.ptr) - @intFromPtr(code.ptr);
    return .{ .start = start, .end = start + name.len };
}

const QualifierSpan = struct { start: usize, end: usize, kind: Qualifier };

/// A `/` starts a qualifier if the letters after it abbreviate one and no
/// path character follows them.
fn nextQualifier(code: []const u8, from: usize, name: ?Span) ?QualifierSpan {
    var quoted = false;
    var i = from;
    while (i < code.len) : (i += 1) {
        if (code[i] == '\'') quoted = !quoted;
        if (quoted or code[i] != '/') continue;
        if (name) |span| if (i >= span.start and i < span.end) continue;
        var start = i + 1;
        while (start < code.len and (code[start] == ' ' or code[start] == '\t')) start += 1;
        var end = start;
        while (end < code.len and std.ascii.isAlphabetic(code[end])) end += 1;
        if (end == start) continue;
        if (end < code.len) switch (code[end]) {
            '0'...'9', '_', '.', '/' => continue,
            else => {},
        };
        const kind = qualifierNamed(code[start..end]) orelse continue;
        return .{ .start = i, .end = end, .kind = kind };
    }
    return null;
}

fn tokenize(arena: std.mem.Allocator, text: []const u8) error{OutOfMemory}![]const []const u8 {
    var words: std.ArrayList([]const u8) = .empty;
    var i: usize = 0;
    while (i < text.len) {
        const c = text[i];
        if (c == ' ' or c == '\t' or c == ',') {
            i += 1;
        } else if (c == '\'') {
            const close = std.mem.findScalarPos(u8, text, i + 1, '\'') orelse text.len;
            try words.append(arena, text[i..close]);
            i = @min(close + 1, text.len);
        } else {
            const end = std.mem.findAnyPos(u8, text, i, " \t,'") orelse text.len;
            try words.append(arena, text[i..end]);
            i = end;
        }
    }
    return words.toOwnedSlice(arena);
}

/// How many of the words after a qualifier belong to it; the command goes on
/// after them.
fn argsOf(kind: Qualifier, after: []const []const u8) usize {
    return switch (kind) {
        .wait, .relative, .pause, .continuous => 0,
        .until, .object, .dome, .terminal, .clock, .prompt, .parameter => 1,
        .roll => if (after.len > 0 and std.ascii.startsWithIgnoreCase("rate", after[0])) 2 else 1,
    };
}

/// Slices of the result point into `raw`.
pub fn split(arena: std.mem.Allocator, raw: []const u8) error{OutOfMemory}!Line {
    var code = stripComment(raw);
    var result: Line = .{};
    const first_end = std.mem.findAny(u8, code, " \t") orelse code.len;
    if (parseTime(code[0..first_end])) |time| {
        result.time = time;
        code = std.mem.trim(u8, code[first_end..], " \t");
    }
    var words: std.ArrayList([]const u8) = .empty;
    var options: std.ArrayList(Option) = .empty;
    const name = fileName(code);
    const first = nextQualifier(code, 0, name);
    try words.appendSlice(arena, try tokenize(arena, code[0..if (first) |cut| cut.start else code.len]));
    var next = first;
    while (next) |cut| {
        next = nextQualifier(code, cut.end, name);
        const end = if (next) |following| following.start else code.len;
        const args = try tokenize(arena, code[cut.end..end]);
        const arg_count = @min(argsOf(cut.kind, args), args.len);
        try options.append(arena, .{ .kind = cut.kind, .text = code[cut.start..cut.end], .args = args[0..arg_count] });
        try words.appendSlice(arena, args[arg_count..]);
    }
    result.words = try words.toOwnedSlice(arena);
    result.options = try options.toOwnedSlice(arena);
    return result;
}
