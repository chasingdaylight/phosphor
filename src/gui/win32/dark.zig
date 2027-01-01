//! Dark title bars, menus, and standard controls. Windows has no documented
//! way for this kind of program to ask for them; the functions are in
//! uxtheme.dll, by number and without names. Based on
//! <https://github.com/chasingdaylight/windarkmode>, which leaves the menu
//! bar light; it is drawn here.
const std = @import("std");
const w = @import("win32").everything;
const extra = @import("extra.zig");
const theme = @import("../theme.zig");

/// By their numbers in `extra.dark_theme`.
const UxthemeFunctions = struct {
    refreshColorPolicy: *const fn () callconv(.winapi) void,
    allowForWindow: *const fn (?w.HWND, bool) callconv(.winapi) bool,
    /// Before Windows 10 1903 it took only true or false.
    setAppMode: *const fn (AppMode) callconv(.winapi) i32,
    flushMenuThemes: *const fn () callconv(.winapi) void,
};

const AppMode = enum(i32) { default, allow_dark, force_dark, force_light };

/// Null if this Windows lacks them or uses high contrast.
var uxtheme: ?UxthemeFunctions = null;
var panel_brush: ?w.HBRUSH = null;
var box_brush: ?w.HBRUSH = null;
var highlight_brush: ?w.HBRUSH = null;

/// Call before opening the first window.
pub fn init() void {
    if (highContrast()) return;
    const library = w.LoadLibraryA("uxtheme.dll") orelse return;
    var functions: UxthemeFunctions = undefined;
    inline for (@typeInfo(UxthemeFunctions).@"struct".field_names) |name| {
        // A number instead of the name.
        const number: usize = @field(extra.dark_theme, name);
        @field(functions, name) = @ptrCast(@alignCast(w.GetProcAddress(library, @ptrFromInt(number)) orelse return));
    }
    // The picture is always dark, so the rest is too, whatever the system
    // prefers.
    _ = functions.setAppMode(.force_dark);
    functions.refreshColorPolicy();
    functions.flushMenuThemes();
    panel_brush = w.CreateSolidBrush(extra.colorOf(theme.panel));
    box_brush = w.CreateSolidBrush(extra.colorOf(theme.background));
    highlight_brush = w.CreateSolidBrush(extra.colorOf(theme.selection));
    uxtheme = functions;
}

/// The dialog color; null if dialogs are not dark.
pub fn panelBrush() ?w.HBRUSH {
    return if (uxtheme != null) panel_brush else null;
}

fn highContrast() bool {
    var it = std.mem.zeroes(w.HIGHCONTRASTW);
    it.cbSize = @sizeOf(w.HIGHCONTRASTW);
    return w.SystemParametersInfoW(w.SPI_GETHIGHCONTRAST, it.cbSize, &it, .{}) != 0 and it.dwFlags.HIGHCONTRASTON != 0;
}

/// Makes the frame of a window dark.
pub fn window(handle: ?w.HWND) void {
    const it = uxtheme orelse return;
    _ = it.allowForWindow(handle, true);
    const yes: i32 = 1;
    _ = w.DwmSetWindowAttribute(handle, w.DWMWA_USE_IMMERSIVE_DARK_MODE, &yes, @sizeOf(i32));
}

/// The kind of control, to choose its theme.
pub const Control = enum { button, box, other };

pub fn control(handle: ?w.HWND, kind: Control) void {
    const it = uxtheme orelse return;
    _ = it.allowForWindow(handle, true);
    _ = w.SetWindowTheme(handle, switch (kind) {
        .box => w.L("DarkMode_CFD"),
        .button, .other => w.L("DarkMode_Explorer"),
    }, null);
}

/// Whether `drawListRow` should draw the rows of a list: the system shows the chosen
/// one white.
pub fn drawsRows() bool {
    return uxtheme != null;
}

/// zigwin32 has the states as an enum, but there can be several.
fn has(it: *const w.DRAWITEMSTRUCT, state: w.ODS_FLAGS) bool {
    const state_bits: *const u32 = @ptrCast(&it.itemState);
    return state_bits.* & @backingInt(state) != 0;
}

/// Left of the text of a row, and the most that a list lets a row be high.
const row_inset = 3;
const max_row_height = 255;
const max_row_text = 1024;
const wrapped: w.DRAW_TEXT_FORMAT = .{ .WORDBREAK = 1, .NOPREFIX = 1 };
/// Before each row, so that a wrapped row is not taken for two.
const bullet = w.L("\u{2022}  ");

/// How wide the bullet is. The text of a row begins after it.
fn bulletWidth(context: ?w.HDC) i32 {
    var size: w.SIZE = std.mem.zeroes(w.SIZE);
    _ = w.GetTextExtentPoint32W(context, bullet, bullet.len, &size);
    return size.cx;
}

/// The text of a row of a list; null if it is too long.
fn rowText(list: ?w.HWND, row: usize, buffer: *[max_row_text]u16) ?[]u16 {
    const length = w.SendMessageW(list, w.LB_GETTEXTLEN, row, 0);
    if (length < 0 or length >= buffer.len) return null;
    _ = w.SendMessageW(list, w.LB_GETTEXT, row, @bitCast(@intFromPtr(buffer)));
    return buffer[0..@intCast(length)];
}

/// How high `text` is, wrapped to the width of `box`.
fn wrappedHeight(context: ?w.HDC, text: []u16, box: w.RECT) i32 {
    var measured: w.RECT = .{ .left = box.left, .top = 0, .right = box.right, .bottom = 0 };
    var format = wrapped;
    format.CALCRECT = 1;
    return w.DrawTextW(context, @ptrCast(text.ptr), @intCast(text.len), &measured, format);
}

fn drawListRow(it: *const w.DRAWITEMSTRUCT) void {
    var box = it.rcItem;
    _ = w.FillRect(it.hDC, &box, if (has(it, .SELECTED)) highlight_brush else box_brush);
    if (it.itemID == std.math.maxInt(u32)) return;
    var buffer: [max_row_text]u16 = undefined;
    const text = rowText(it.hwndItem, it.itemID, &buffer) orelse return;
    _ = w.SetBkMode(it.hDC, w.TRANSPARENT);
    _ = w.SetTextColor(it.hDC, extra.colorOf(theme.text));
    box.left += row_inset;
    const indent = bulletWidth(it.hDC);
    var text_box = box;
    text_box.left += indent;
    box.top += @divTrunc(@max(0, box.bottom - box.top - wrappedHeight(it.hDC, text, text_box)), 2);
    text_box.top = box.top;
    _ = w.DrawTextW(it.hDC, bullet, bullet.len, &box, .{ .NOPREFIX = 1, .SINGLELINE = 1 });
    _ = w.DrawTextW(it.hDC, @ptrCast(text.ptr), @intCast(text.len), &text_box, wrapped);
}

/// Makes each row of a list that `drawListRow` draws as high as its text
/// needs at the width of the list, and no lower than `least`. Call it after
/// the rows or the width changed.
pub fn fitListRows(list: ?w.HWND, least: i32) void {
    var box: w.RECT = std.mem.zeroes(w.RECT);
    if (w.GetClientRect(list, &box) == 0) return;
    box.left += row_inset;
    const context = w.GetDC(list);
    defer _ = w.ReleaseDC(list, context);
    const font: ?w.HGDIOBJ = @ptrFromInt(@as(usize, @bitCast(w.SendMessageW(list, w.WM_GETFONT, 0, 0))));
    const previous = w.SelectObject(context, font);
    defer _ = w.SelectObject(context, previous);
    box.left += bulletWidth(context);
    const count: usize = @intCast(@max(0, w.SendMessageW(list, w.LB_GETCOUNT, 0, 0)));
    var buffer: [max_row_text]u16 = undefined;
    for (0..count) |row| {
        const text = rowText(list, row, &buffer) orelse continue;
        const height = std.math.clamp(wrappedHeight(context, text, box) + @divTrunc(least, 4), least, max_row_height);
        _ = w.SendMessageW(list, w.LB_SETITEMHEIGHT, row, height);
    }
    _ = w.InvalidateRect(list, null, 1);
}

/// Answers messages about colors, for any window procedure; null for other
/// messages.
pub fn handleMessage(handle: ?w.HWND, id: u32, wparam: usize, lparam: isize) ?isize {
    if (uxtheme == null) return null;
    switch (id) {
        w.WM_CTLCOLOREDIT, w.WM_CTLCOLORLISTBOX => return colors(wparam, theme.text, theme.background, box_brush),
        w.WM_CTLCOLORBTN, w.WM_CTLCOLORDLG => return colors(wparam, theme.text, theme.panel, panel_brush),
        w.WM_CTLCOLORSTATIC => {
            const box: ?w.HWND = @ptrFromInt(@as(usize, @bitCast(lparam)));
            return colors(wparam, if (w.IsWindowEnabled(box) != 0) theme.text else theme.faint, theme.panel, panel_brush);
        },
        w.WM_DRAWITEM => {
            drawListRow(@ptrFromInt(@as(usize, @bitCast(lparam))));
            return 1;
        },
        extra.draw_menu_bar => {
            const it: *const MenuBar = @ptrFromInt(@as(usize, @bitCast(lparam)));
            if (menuBarRect(handle)) |bar| _ = w.FillRect(it.context, &bar, panel_brush);
            return 1;
        },
        extra.draw_menu_bar_item => {
            drawItem(@ptrFromInt(@as(usize, @bitCast(lparam))));
            return 1;
        },
        // The system leaves a light line under the menu bar.
        w.WM_NCPAINT, w.WM_NCACTIVATE => {
            const result = w.DefWindowProcW(handle, id, wparam, lparam);
            var line = menuBarRect(handle) orelse return result;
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

fn colors(wparam: usize, text: u32, background: u32, brush: ?w.HBRUSH) isize {
    const context: ?w.HDC = @ptrFromInt(wparam);
    _ = w.SetTextColor(context, extra.colorOf(text));
    _ = w.SetBkColor(context, extra.colorOf(background));
    return @bitCast(@intFromPtr(brush));
}

/// The menu bar in whole-window coordinates; null if there is none.
fn menuBarRect(handle: ?w.HWND) ?w.RECT {
    var info = std.mem.zeroes(w.MENUBARINFO);
    info.cbSize = @sizeOf(w.MENUBARINFO);
    var window_rect: w.RECT = std.mem.zeroes(w.RECT);
    if (w.GetMenu(handle) == null) return null;
    if (w.GetMenuBarInfo(handle, w.OBJID_MENU, 0, &info) == 0 or w.GetWindowRect(handle, &window_rect) == 0) return null;
    const bar = info.rcBar;
    return .{ .left = bar.left - window_rect.left, .top = bar.top - window_rect.top, .right = bar.right - window_rect.left, .bottom = bar.bottom - window_rect.top };
}

/// Sent by the system to have a menu bar drawn; undocumented.
const MenuBar = extern struct { menu: ?w.HMENU, context: ?w.HDC, flags: u32 };

const MenuBarItem = extern struct { draw: w.DRAWITEMSTRUCT, bar: MenuBar, position: i32 };

fn drawItem(it: *const MenuBarItem) void {
    var buffer: [64]u16 = undefined;
    const count = w.GetMenuStringW(it.bar.menu, @intCast(it.position), @ptrCast(&buffer), buffer.len, w.MF_BYPOSITION);
    const draw = &it.draw;
    const highlighted = has(draw, .HOTLIGHT) or has(draw, .SELECTED);
    var box = draw.rcItem;
    _ = w.FillRect(it.bar.context, &box, if (highlighted) highlight_brush else panel_brush);
    _ = w.SetBkMode(it.bar.context, w.TRANSPARENT);
    _ = w.SetTextColor(it.bar.context, extra.colorOf(if (has(draw, .GRAYED) or has(draw, .INACTIVE)) theme.faint else theme.text));
    _ = w.DrawTextW(it.bar.context, @ptrCast(&buffer), count, &box, .{ .CENTER = 1, .VCENTER = 1, .SINGLELINE = 1, .HIDEPREFIX = @intFromBool(has(draw, .NOACCEL)) });
}
