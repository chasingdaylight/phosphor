//! The system's window for choosing a file.
const std = @import("std");
const w = @import("win32.zig");

/// The path chosen, null-terminated in `room`; null if none was. The
/// current folder stays, which the system's window would change.
pub fn choose(owner: w.Handle, title: [*:0]const u16, filter: [*:0]const u16, room: *[w.long_path:0]u16) ?[:0]const u16 {
    var before: [w.long_path:0]u16 = undefined;
    const length = w.GetCurrentDirectoryW(before.len, &before);
    defer if (length > 0 and length < before.len) {
        _ = w.SetCurrentDirectoryW(&before);
    };
    room[0] = 0;
    const choice: w.FileChoice = .{ .owner = owner, .filter = filter, .file = room, .room = room.len, .title = title, .flags = w.existing_file };
    if (w.GetOpenFileNameW(&choice) == 0) return null;
    const end = std.mem.findScalar(u16, room, 0) orelse return null;
    return room[0..end :0];
}
