//! The menu bar of the window.
const w = @import("win32").everything;

pub const Command = enum(u16) { settings = 100, planets, theater, exit, full_dome, full_theater, separate_dome, separate_theater, documentation, constellations, statistics, about, cut, copy, paste, select_all, reference, step_back, step_forward, _ };

/// Index of the Edit menu in the bar.
pub const edit_menu_index = 1;

const Entry = struct { command: Command, text: [*:0]const u8 };

/// Null if the system cannot make one.
pub fn make() ?w.HMENU {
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
        .{ .command = .full_theater, .text = "Full screen, theater &view\tShift+F11" },
        .{ .command = .separate_dome, .text = "Separate window, dome &master" },
        .{ .command = .separate_theater, .text = "Separate window, t&heater" },
        .{ .command = .step_back, .text = "Step &back while paused\tAlt+Left" },
        .{ .command = .step_forward, .text = "Step &forward while paused\tAlt+Right" },
    });
    add(bar, "&Help", &.{
        .{ .command = .documentation, .text = "&Documentation..." },
        .{ .command = .reference, .text = "&Language reference..." },
        .{ .command = .constellations, .text = "&Constellations" },
        .{ .command = .statistics, .text = "&Statistics..." },
        .{ .command = .about, .text = "&About Phosphor..." },
    });
    return bar;
}

fn add(bar: ?w.HMENU, title: [*:0]const u8, entries: []const Entry) void {
    const menu = w.CreatePopupMenu() orelse return;
    for (entries) |entry| _ = w.AppendMenuA(menu, .{}, @backingInt(entry.command), entry.text);
    _ = w.AppendMenuA(bar, w.MF_POPUP, @intFromPtr(menu), title);
}

/// Puts a check mark beside a command, or takes it away.
pub fn check(bar: ?w.HMENU, command: Command, on: bool) void {
    _ = w.CheckMenuItem(bar, @backingInt(command), @as(u32, @bitCast(if (on) w.MF_CHECKED else w.MF_UNCHECKED)));
}
