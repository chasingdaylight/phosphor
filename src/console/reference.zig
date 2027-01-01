//! The language reference, `../data/reference.md`: one section per command
//! or topic, for `man` and for the window of the Help menu.
const std = @import("std");
const notes = @import("../gui/notes.zig");
const keywords = @import("../show/keywords.zig");

pub const markdown = @embedFile("../data/reference.md");

/// Names that have no section of their own, and the section that covers each.
const aliases = [_][2][]const u8{ .{ "help", "man" }, .{ "quit", "exit" } };

pub const Kind = enum {
    /// A command of the show language.
    command,
    /// A command of the command window alone.
    typed,
    topic,
};

pub const Section = struct {
    title: []const u8,
    /// The lines below the title, with `\r` between them.
    body: []const u8,

    /// The first line: what the command is for.
    pub fn summary(section: Section) []const u8 {
        return section.body[0 .. std.mem.findScalar(u8, section.body, '\r') orelse section.body.len];
    }

    /// The title of a topic begins with a capital letter.
    pub fn kind(section: Section) Kind {
        if (std.ascii.isUpper(section.title[0])) return .topic;
        return if (std.meta.stringToEnum(keywords.Verb, section.title) == null) .typed else .command;
    }
};

/// The whole reference as plain text.
pub fn plainText(arena: std.mem.Allocator) error{OutOfMemory}!notes.Notes {
    return notes.toPlainText(arena, markdown, false);
}

/// The sections in the order of the file. The text is plain ASCII, so a
/// place on the screen is a byte.
pub fn sections(arena: std.mem.Allocator) error{OutOfMemory}![]const Section {
    const all = try plainText(arena);
    const list = try arena.alloc(Section, all.headings.len);
    for (list, all.headings, 0..) |*section, head, index| {
        const end = if (index + 1 < all.headings.len) all.headings[index + 1].start else all.text.len;
        section.* = .{ .title = all.text[head.start..head.end], .body = std.mem.trim(u8, all.text[head.end..end], "\r") };
    }
    return list;
}

/// The section that `name` means: a command, shortened as in a show, or a
/// topic by its first letters.
pub fn find(all: []const Section, name: []const u8) keywords.MatchError!Section {
    const wanted = for (aliases) |alias| {
        if (std.ascii.eqlIgnoreCase(alias[0], name)) break alias[1];
    } else name;
    for (all) |section| if (std.ascii.eqlIgnoreCase(section.title, wanted)) return section;
    if (keywords.match(keywords.Verb, wanted)) |verb| {
        for (all) |section| if (std.mem.eql(u8, section.title, @tagName(verb))) return section;
        return error.UnknownWord;
    } else |err| if (err == error.AmbiguousWord) return err;
    var found: ?Section = null;
    for (all) |section| {
        if (section.kind() != .topic or !std.ascii.startsWithIgnoreCase(section.title, wanted)) continue;
        if (found != null) return error.AmbiguousWord;
        found = section;
    }
    return found orelse error.UnknownWord;
}
