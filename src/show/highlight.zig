//! Classifies the parts of a line of a show, model, or animation file, for an
//! editor to color.
const std = @import("std");
const lex = @import("lex.zig");
const parser = @import("parse.zig");
const value = @import("value.zig");

pub const Kind = enum { plain, time, command, keyword, qualifier, name, number, string, comment, wrong };

/// From `start` up to `end`, in bytes of the line.
pub const Span = struct { start: usize, end: usize, kind: Kind };

pub const Language = enum {
    show,
    model,
    animation,

    pub fn of(file: []const u8) Language {
        if (std.ascii.endsWithIgnoreCase(file, ".vla")) return .model;
        return if (std.ascii.endsWithIgnoreCase(file, ".afa")) .animation else .show;
    }
};

const blank = " \t\r";

const SpanList = struct {
    arena: std.mem.Allocator,
    raw: []const u8,
    list: std.ArrayList(Span) = .empty,

    fn add(spans: *SpanList, part: []const u8, kind: Kind) error{OutOfMemory}!void {
        if (part.len == 0) return;
        const start = @intFromPtr(part.ptr) - @intFromPtr(spans.raw.ptr);
        // A string part lacks its closing quote.
        const closed = kind == .string and start + part.len < spans.raw.len and spans.raw[start + part.len] == '\'';
        try spans.list.append(spans.arena, .{ .start = start, .end = start + part.len + @intFromBool(closed), .kind = kind });
    }
};

/// The parts in no particular order, in `arena`; what is between them is
/// plain.
pub fn line(arena: std.mem.Allocator, language: Language, raw: []const u8) error{OutOfMemory}![]const Span {
    var spans: SpanList = .{ .arena = arena, .raw = raw };
    switch (language) {
        .show => try show(&spans),
        .model, .animation => try listing(&spans, language == .model),
    }
    return spans.list.items;
}

fn show(spans: *SpanList) error{OutOfMemory}!void {
    const raw = spans.raw;
    if (lex.commentAt(raw)) |at| try spans.add(raw[at..], .comment);
    const split = try lex.split(spans.arena, raw);
    if (split.time != null) {
        const code = lex.stripComment(raw);
        try spans.add(code[0 .. std.mem.findAny(u8, code, " \t") orelse code.len], .time);
    }
    const roles = try spans.arena.alloc(parser.Role, split.words.len);
    _ = parser.examine(split, roles);
    for (split.words, roles, 0..) |word, role, i| {
        if (role != .keyword or word[0] == '\'') {
            try spans.add(word, kindOf(word, role == .number));
            continue;
        }
        // A path may be glued to a keyword.
        const slash = std.mem.findScalar(u8, word, '/') orelse word.len;
        try spans.add(word[0..slash], if (i == 0) .command else .keyword);
        try spans.add(word[slash..], .name);
    }
    for (split.options) |option| {
        try spans.add(option.text, .qualifier);
        for (option.args) |word| try spans.add(word, kindOf(word, lex.parseTime(word) != null));
    }
}

fn kindOf(word: []const u8, is_number: bool) Kind {
    if (word[0] == '\'') return .string;
    return if (is_number or value.number(word) != null) .number else .name;
}

/// For a model: a letter and three or four numbers. For an animation: the
/// name of a frame. Both can begin with `set` lines.
fn listing(spans: *SpanList, numbers: bool) error{OutOfMemory}!void {
    const text = std.mem.trim(u8, spans.raw, blank);
    if (text.len == 0) return;
    if (text[0] == ';') return spans.add(text, .comment);
    var tokens = std.mem.tokenizeAny(u8, text, blank);
    const first = tokens.peek().?;
    if (std.ascii.startsWithIgnoreCase(text, "set")) {
        _ = tokens.next();
        try spans.add(first[0..3], .command);
        // `setint` is also accepted.
        try spans.add(if (first.len > 3) first[3..] else tokens.next() orelse "", .keyword);
        return spans.add(std.mem.trim(u8, tokens.rest(), blank), .string);
    }
    if (!numbers) return spans.add(text, .name);
    if (first.len == 1 and std.ascii.isAlphabetic(first[0])) {
        const known = std.mem.findScalar(u8, "PLDV", std.ascii.toUpper(first[0])) != null;
        try spans.add(tokens.next().?, if (known) .command else .wrong);
    }
    var count: usize = 0;
    while (count < 4) : (count += 1) {
        const token = tokens.next() orelse break;
        try spans.add(token, if (std.fmt.parseFloat(f64, token)) |_| .number else |_| .wrong);
    }
    // The rest is not read.
    try spans.add(tokens.rest(), .comment);
}
