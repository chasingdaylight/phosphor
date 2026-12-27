//! Dark title bars, menus and standard controls. Windows has them, but
//! no documented way for a program of this kind to ask for them: the
//! functions are in uxtheme.dll without names, by number. After
//! <https://github.com/chasingdaylight/windarkmode>, with the menu bar,
//! which that leaves light, drawn here.
const std = @import("std");
const w = @import("constants.zig");
const theme = @import("../theme.zig");

/// By their numbers in `w.dark_theme`.
const Hidden = struct {
    refreshColorPolicy: *const fn () callconv(.winapi) void,
    allowForWindow: *const fn (w.Handle, bool) callconv(.winapi) bool,
    /// Before Windows 10 1903 it took only yes or no.
    setAppMode: *const fn (AppMode) callconv(.winapi) i32,
    flushMenuThemes: *const fn () callconv(.winapi) void,
};

const AppMode = enum(i32) { default, allow_dark, force_dark, force_light };

/// Null if this Windows has none, or shows high contrast.
var hidden: ?Hidden = null;
var panel_brush: w.Handle = null;
var box_brush: w.Handle = null;
var hot_brush: w.Handle = null;

/// Before the first window.
pub fn begin() void {
    if (highContrast()) return;
    const library = w.LoadLibraryA("uxtheme.dll") orelse return;
    var found: Hidden = undefined;
    inline for (@typeInfo(Hidden).@"struct".field_names) |name| {
        // A number in place of the name.
        const number: usize = @field(w.dark_theme, name);
        @field(found, name) = @ptrCast(@alignCast(w.GetProcAddress(library, number) orelse return));
    }
    // The picture is dark whatever the system prefers, so all of it is.
    _ = found.setAppMode(.force_dark);
    found.refreshColorPolicy();
    found.flushMenuThemes();
    panel_brush = w.CreateSolidBrush(w.colorOf(theme.panel));
    box_brush = w.CreateSolidBrush(w.colorOf(theme.background));
    hot_brush = w.CreateSolidBrush(w.colorOf(theme.selection));
    hidden = found;
}

/// The color of dialogs; null if they are not dark.
pub fn panelBrush() w.Handle {
    return if (hidden != null) panel_brush else null;
}

fn highContrast() bool {
    var it: w.HighContrast = .{};
    return w.SystemParametersInfoW(w.get_high_contrast, it.size, &it, 0) != 0 and it.flags & w.high_contrast_on != 0;
}

/// Makes the frame of a window dark.
pub fn window(handle: w.Handle) void {
    const it = hidden orelse return;
    _ = it.allowForWindow(handle, true);
    const yes: i32 = 1;
    _ = w.DwmSetWindowAttribute(handle, w.immersive_dark_mode, &yes, @sizeOf(i32));
}

/// What a control is, for the theme that suits it.
pub const Control = enum { button, box, other };

pub fn control(handle: w.Handle, kind: Control) void {
    const it = hidden orelse return;
    _ = it.allowForWindow(handle, true);
    _ = w.SetWindowTheme(handle, switch (kind) {
        .box => w.wide("DarkMode_CFD"),
        .button, .other => w.wide("DarkMode_Explorer"),
    }, null);
}

/// Whether a list is to have its rows drawn by `row`: the system shows
/// the chosen one white.
pub fn drawsRows() bool {
    return hidden != null;
}

fn row(it: *const w.DrawItem) void {
    var box = it.box;
    _ = w.FillRect(it.context, &box, if (it.state & w.item_selected != 0) hot_brush else box_brush);
    if (it.item == std.math.maxInt(u32)) return;
    var buffer: [512]u16 = undefined;
    const length = w.SendMessageW(it.window, w.list_box.get_text_length, it.item, 0);
    if (length < 0 or length >= buffer.len) return;
    _ = w.SendMessageW(it.window, w.list_box.get_text, it.item, @bitCast(@intFromPtr(&buffer)));
    _ = w.SetBkMode(it.context, w.transparent);
    _ = w.SetTextColor(it.context, w.colorOf(theme.text));
    box.left += 3;
    _ = w.DrawTextW(it.context, &buffer, @intCast(length), &box, w.middle_line);
}

/// Answers what is about colors, for the procedure of any window; null
/// if the message is something else.
pub fn answer(handle: w.Handle, id: u32, wparam: usize, lparam: isize) ?isize {
    if (hidden == null) return null;
    switch (id) {
        w.wm.color_edit, w.wm.color_list => return colors(wparam, theme.text, theme.background, box_brush),
        w.wm.color_button, w.wm.color_dialog => return colors(wparam, theme.text, theme.panel, panel_brush),
        w.wm.color_static => {
            const box: w.Handle = @ptrFromInt(@as(usize, @bitCast(lparam)));
            return colors(wparam, if (w.IsWindowEnabled(box) != 0) theme.text else theme.faint, theme.panel, panel_brush);
        },
        w.wm.draw_item => {
            row(@ptrFromInt(@as(usize, @bitCast(lparam))));
            return 1;
        },
        w.wm.menu_bar => {
            const it: *const MenuBar = @ptrFromInt(@as(usize, @bitCast(lparam)));
            if (barOf(handle)) |bar| _ = w.FillRect(it.context, &bar, panel_brush);
            return 1;
        },
        w.wm.menu_bar_item => {
            drawItem(@ptrFromInt(@as(usize, @bitCast(lparam))));
            return 1;
        },
        // The system leaves a light line under the menu bar.
        w.wm.frame_paint, w.wm.frame_activate => {
            const result = w.DefWindowProcW(handle, id, wparam, lparam);
            var line = barOf(handle) orelse return result;
            line.top = line.bottom;
            line.bottom += 1;
            const context = w.GetWindowDC(handle);
            _ = w.FillRect(context, &line, panel_brush);
            _ = w.ReleaseDC(handle, context);
            return result;
        },
        else => return null,
    }
}

fn colors(wparam: usize, text: u32, back: u32, brush: w.Handle) isize {
    const context: w.Handle = @ptrFromInt(wparam);
    _ = w.SetTextColor(context, w.colorOf(text));
    _ = w.SetBkColor(context, w.colorOf(back));
    return @bitCast(@intFromPtr(brush));
}

/// The menu bar in the coordinates of the whole window; null if it has
/// none.
fn barOf(handle: w.Handle) ?w.Rect {
    var info: w.MenuBarInfo = .{};
    var all: w.Rect = .{};
    if (w.GetMenu(handle) == null) return null;
    if (w.GetMenuBarInfo(handle, w.menu_object, 0, &info) == 0 or w.GetWindowRect(handle, &all) == 0) return null;
    const bar = info.bar;
    return .{ .left = bar.left - all.left, .top = bar.top - all.top, .right = bar.right - all.left, .bottom = bar.bottom - all.top };
}

/// What the system sends to have a menu bar drawn; not documented.
const MenuBar = extern struct { menu: w.Handle, context: w.Handle, flags: u32 };

const MenuBarItem = extern struct { draw: w.DrawItem, bar: MenuBar, position: i32 };

fn drawItem(it: *const MenuBarItem) void {
    var buffer: [64]u16 = undefined;
    const count = w.GetMenuStringW(it.bar.menu, @intCast(it.position), &buffer, buffer.len, w.by_position);
    const state = it.draw.state;
    const hot = state & (w.item_hot | w.item_selected) != 0;
    var box = it.draw.box;
    _ = w.FillRect(it.bar.context, &box, if (hot) hot_brush else panel_brush);
    _ = w.SetBkMode(it.bar.context, w.transparent);
    _ = w.SetTextColor(it.bar.context, w.colorOf(if (state & (w.item_gray | w.item_inactive) != 0) theme.faint else theme.text));
    const hide: u32 = if (state & w.item_no_keys != 0) w.hide_prefix else 0;
    _ = w.DrawTextW(it.bar.context, &buffer, count, &box, w.centered_line | hide);
}
