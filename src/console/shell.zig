//! The commands of the window itself, not of the show language.
const std = @import("std");

pub const Command = union(enum) {
    /// `exit`, `quit`, and `end` (which in a show ends the file).
    leave,
    /// `cd`; empty for the folder of the user files.
    directory: []const u8,
    /// `pwd`: prints the present folder.
    present,
    /// `ls`; empty for the present folder.
    list: []const u8,
    /// `edit`; may be empty.
    edit: []const u8,
    /// `fade`: dark, stopped, and reset.
    fade,
    /// `man` and `help`; empty for the list of commands.
    manual: []const u8,
};

/// For the list of commands. `end` is in the show language too.
pub const names = [_][]const u8{ "cd", "edit", "exit", "fade", "help", "ls", "man", "pwd", "quit" };

pub fn parse(line: []const u8) ?Command {
    const text = std.mem.trim(u8, line, " \t");
    const end = std.mem.findAny(u8, text, " \t") orelse text.len;
    const rest = std.mem.trim(u8, text[end..], " \t'\"");
    if (is(text[0..end], "cd")) return .{ .directory = rest };
    if (is(text[0..end], "ls")) return .{ .list = rest };
    if (is(text[0..end], "edit")) return .{ .edit = rest };
    if (is(text[0..end], "man") or is(text[0..end], "help")) return .{ .manual = rest };
    if (is(text, "pwd")) return .present;
    if (is(text, "fade")) return .fade;
    for ([_][]const u8{ "end", "exit", "quit" }) |word| if (is(text, word)) return .leave;
    return null;
}

pub fn is(word: []const u8, name: []const u8) bool {
    return std.ascii.eqlIgnoreCase(word, name);
}
