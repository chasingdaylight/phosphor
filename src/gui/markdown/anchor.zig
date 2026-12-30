//! The name by which a link finds a heading, as GitHub makes it: small
//! letters, hyphens for blanks, and no other marks.
const std = @import("std");

/// `heading` is the text without its Markdown marks.
pub fn of(arena: std.mem.Allocator, heading: []const u8) error{OutOfMemory}![]const u8 {
    var name: std.ArrayList(u8) = .empty;
    for (heading) |byte| switch (byte) {
        ' ' => try name.append(arena, '-'),
        'A'...'Z', 'a'...'z', '0'...'9', '-', '_' => try name.append(arena, std.ascii.toLower(byte)),
        else => {},
    };
    return name.items;
}
