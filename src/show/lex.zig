//! Splits one line of a show file into its time code, words and
//! qualifiers.
const std = @import("std");

pub const Time = struct {
    seconds: f64,
    /// Written with a leading `+`: counted from the previous line.
    relative: bool,
};

/// In the order a prefix is resolved (`/c` is `/clock`).
pub const Qualifier = enum { until, object, dome, terminal, clock, prompt, parameter, wait, roll, relative, pause, continuous };

pub const Option = struct {
    kind: Qualifier,
    args: []const []const u8,
};

pub const Line = struct {
    time: ?Time = null,
    /// A quoted string keeps its opening quote as its first byte.
    words: []const []const u8 = &.{},
    options: []const Option = &.{},

    pub fn option(line: Line, kind: Qualifier) ?Option {
        for (line.options) |found| {
            if (found.kind == kind) return found;
        }
        return null;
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

/// The text before the first `;` outside quotes, without a CR.
pub fn stripComment(raw: []const u8) []const u8 {
    var quoted = false;
    const end = for (raw, 0..) |c, i| {
        if (c == '\'') quoted = !quoted;
        if (c == ';' and !quoted) break i;
    } else raw.len;
    return std.mem.trim(u8, raw[0..end], " \t\r");
}

fn qualifierNamed(word: []const u8) ?Qualifier {
    for (std.enums.values(Qualifier)) |kind| {
        if (std.ascii.startsWithIgnoreCase(@tagName(kind), word)) return kind;
    }
    return null;
}

const Cut = struct { start: usize, end: usize, kind: Qualifier };

/// A `/` starts a qualifier if the letters after it abbreviate one
/// and no path character follows them.
fn nextQualifier(code: []const u8, from: usize) ?Cut {
    var quoted = false;
    var i = from;
    while (i < code.len) : (i += 1) {
        if (code[i] == '\'') quoted = !quoted;
        if (quoted or code[i] != '/') continue;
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

/// Slices of the result point into `raw`.
pub fn split(arena: std.mem.Allocator, raw: []const u8) error{OutOfMemory}!Line {
    var code = stripComment(raw);
    var result: Line = .{};
    const first_end = std.mem.findAny(u8, code, " \t") orelse code.len;
    if (parseTime(code[0..first_end])) |time| {
        result.time = time;
        code = std.mem.trim(u8, code[first_end..], " \t");
    }
    const first = nextQualifier(code, 0);
    result.words = try tokenize(arena, code[0..if (first) |cut| cut.start else code.len]);
    var options: std.ArrayList(Option) = .empty;
    var next = first;
    while (next) |cut| {
        next = nextQualifier(code, cut.end);
        const end = if (next) |following| following.start else code.len;
        try options.append(arena, .{ .kind = cut.kind, .args = try tokenize(arena, code[cut.end..end]) });
    }
    result.options = try options.toOwnedSlice(arena);
    return result;
}
