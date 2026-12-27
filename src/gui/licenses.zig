//! The licenses as the window shows them: that of Phosphor, then the
//! third-party ones from `../data/licenses.md`.
const std = @import("std");
const notes = @import("notes.zig");

/// The build provides the file `LICENSE`, which is outside the sources.
const own = @embedFile("license");
const markdown = "## Phosphor (MIT)\n\n```text\n" ++ std.mem.trimEnd(u8, own, "\r\n") ++ "\n```\n\n" ++ @embedFile("../data/licenses.md");

pub fn shown(arena: std.mem.Allocator) error{OutOfMemory}!notes.Notes {
    return notes.plain(arena, markdown, false);
}

/// Index of the license with this key, from 0; see `notes.find`.
pub fn find(key: []const u8) ?usize {
    return notes.find(markdown, key);
}

pub const Contents = struct { text: []const u8, links: []const notes.Link };

/// The headings, one per line, each linked to its license.
pub fn contents(arena: std.mem.Allocator, licenses: notes.Notes) error{OutOfMemory}!Contents {
    var list: notes.Shown = .{};
    const links = try arena.alloc(notes.Link, licenses.heads.len);
    for (links, licenses.heads, 0..) |*link, head, note| {
        // The texts are plain ASCII, so a screen position is a byte.
        if (note > 0) try list.add(arena, "\r");
        link.* = .{ .span = try list.addSpan(arena, licenses.text[head.start..head.end]), .target = .{ .note = note } };
    }
    return .{ .text = list.text.items, .links = links };
}
