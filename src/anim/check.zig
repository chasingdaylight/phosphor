//! Checks an animation list (`.afa`) for its author: the settings that the
//! reader skips.
const std = @import("std");
const Flaw = @import("../Flaw.zig");
const afa = @import("afa.zig");

/// The flaws are in `arena`, in the order of the lines.
pub fn check(arena: std.mem.Allocator, text: []const u8) error{OutOfMemory}![]const Flaw {
    var flaws: std.ArrayList(Flaw) = .empty;
    var lines = std.mem.splitScalar(u8, text, '\n');
    var number: u32 = 0;
    while (lines.next()) |raw| {
        number += 1;
        const line = std.mem.trim(u8, raw, " \t\r");
        const setting = afa.settingOf(line) orelse continue;
        if (setting.is_author or setting.is_site) continue;
        const start = @intFromPtr(line.ptr) - @intFromPtr(raw.ptr);
        try flaws.append(arena, .{
            .line = number,
            .start = start,
            .end = start + line.len,
            .refused = true,
            .message = if (setting.key) |key|
                try arena.print("`{s}` is not a setting of an animation list; it is skipped", .{key})
            else
                "the setting has no name; it is skipped",
        });
    }
    return flaws.items;
}
