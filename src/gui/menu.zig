//! The window's menu bar.
const w = @import("win32.zig");

pub const Command = enum(u16) { settings = 100, exit, full, _ };

const Entry = struct { command: Command, text: [*:0]const u8 };

/// Null if the system has no room for one.
pub fn make() w.Handle {
    const bar = w.CreateMenu() orelse return null;
    add(bar, "&File", &.{ .{ .command = .settings, .text = "&Settings..." }, .{ .command = .exit, .text = "E&xit" } });
    add(bar, "&View", &.{.{ .command = .full, .text = "&Full screen\tF11" }});
    return bar;
}

fn add(bar: w.Handle, title: [*:0]const u8, entries: []const Entry) void {
    const menu = w.CreatePopupMenu() orelse return;
    for (entries) |entry| _ = w.AppendMenuA(menu, 0, @backingInt(entry.command), entry.text);
    _ = w.AppendMenuA(bar, w.menu_popup, @intFromPtr(menu), title);
}
