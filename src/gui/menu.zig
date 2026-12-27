//! The window's menu bar.
const w = @import("win32/constants.zig");

pub const Command = enum(u16) { settings = 100, planets, theater, exit, full_dome, full_audience, documentation, about, cut, copy, paste, select_all, _ };

/// Where the Edit menu is in the bar.
pub const edit_place = 1;

const Entry = struct { command: Command, text: [*:0]const u8 };

/// Null if the system has no room for one.
pub fn make() w.Handle {
    const bar = w.CreateMenu() orelse return null;
    add(bar, "&File", &.{
        .{ .command = .settings, .text = "&Settings..." },
        .{ .command = .planets, .text = "&Planet editor..." },
        .{ .command = .exit, .text = "E&xit" },
    });
    add(bar, "&Edit", &.{
        .{ .command = .cut, .text = "Cu&t\tCtrl+X" },
        .{ .command = .copy, .text = "&Copy\tCtrl+C" },
        .{ .command = .paste, .text = "&Paste\tCtrl+V" },
        .{ .command = .select_all, .text = "Select &all\tCtrl+A" },
    });
    add(bar, "&View", &.{
        .{ .command = .theater, .text = "&Theater..." },
        .{ .command = .full_dome, .text = "Full screen, &dome master\tF11" },
        .{ .command = .full_audience, .text = "Full screen, &audience's view\tShift+F11" },
    });
    add(bar, "&Help", &.{
        .{ .command = .documentation, .text = "&Documentation" },
        .{ .command = .about, .text = "&About Phosphor..." },
    });
    return bar;
}

fn add(bar: w.Handle, title: [*:0]const u8, entries: []const Entry) void {
    const menu = w.CreatePopupMenu() orelse return;
    for (entries) |entry| _ = w.AppendMenuA(menu, 0, @backingInt(entry.command), entry.text);
    _ = w.AppendMenuA(bar, w.menu_popup, @intFromPtr(menu), title);
}
