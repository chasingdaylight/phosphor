//! What the dialogs share: a window with controls, a status line, OK, and
//! Cancel. The show goes on. The main window takes no input until the dialog
//! closes, unless it is shown beside it.
const std = @import("std");
const dark = @import("win32/dark.zig");
const screens = @import("win32/screens.zig");
const show_window = @import("win32/show.zig");
const user_data = @import("win32/user_data.zig");
const w = @import("win32").everything;
const extra = @import("win32/extra.zig");
const font_files = @import("win32/fonts.zig");

const Form = @This();

/// What the operator did since the last look.
pub const Answer = enum { none, ok, cancel };

const max_text = 4096;
pub const box_height = 24;
pub const button_width = 86;
/// Between a dialog in the corner and the edges of the main window.
const corner_gap = 24;

/// Size of a dialog at 100 percent.
pub const Size = struct {
    width: i32,
    height: i32,
    /// Middle or bottom right of the main window.
    place: enum { middle, corner } = .middle,
};

handle: ?w.HWND = null,
owner: ?w.HWND = null,
font: ?w.HFONT = null,
scale: f64 = 1,
status: ?w.HWND = null,
answer: Answer = .none,
/// The main window takes no input.
modal: bool = false,
/// Called with the number of any other button.
on_button: *const fn (*Form, usize) void,
/// Gets the other notifications of the controls (WM_NOTIFY).
on_notify: ?*const fn (*Form, *const w.NMHDR) void = null,

/// `form` must not move while it is open. It shrinks if the screen is too
/// small.
pub fn open(form: *Form, owner: ?w.HWND, scale: f64, title: [*:0]const u16, size: Size) error{WindowSystem}!void {
    form.* = .{ .owner = owner, .scale = scale, .on_button = form.on_button, .on_notify = form.on_notify };
    if (screens.of(owner)) |info| {
        const room: f64 = @floatFromInt(info.rcWork.right - info.rcWork.left);
        form.scale = @min(scale, room / @as(f64, @floatFromInt(size.width + 20)));
    }
    w.InitCommonControls();
    // Registering again fails harmlessly.
    _ = extra.register(u16, class_name, procedure, extra.dialog_background);
    var frame: w.RECT = .{ .left = 0, .top = 0, .right = form.at(size.width), .bottom = form.at(size.height) };
    _ = w.AdjustWindowRectEx(&frame, style, 0, .{});
    var over: w.RECT = std.mem.zeroes(w.RECT);
    _ = w.GetWindowRect(owner, &over);
    const wide = frame.right - frame.left;
    const high = frame.bottom - frame.top;
    const edge = form.at(corner_gap);
    const x, const y = switch (size.place) {
        .middle => .{ @divTrunc(over.left + over.right - wide, 2), @divTrunc(over.top + over.bottom - high, 2) },
        .corner => .{ over.right - wide - edge, over.bottom - high - edge },
    };
    form.handle = w.CreateWindowExW(.{}, class_name, title, style, x, y, wide, high, owner, null, w.GetModuleHandleA(null), null) orelse return error.WindowSystem;
    dark.window(form.handle);
    user_data.set(form.handle, form);
    form.font = extra.newFont(form.at(12), font_files.sans, w.FW_NORMAL);
}

/// Adds the `.ok` button, labeled `word`, and Cancel at the bottom right.
/// Returns the first.
pub fn addAnswers(form: *Form, arena: std.mem.Allocator, right: i32, top: i32, word: []const u8) error{ OutOfMemory, WindowSystem }!?w.HWND {
    const ok = try form.child(arena, "BUTTON", word, extra.style.tab_stop | extra.style.default_button, .{ right - 2 * button_width - 8, top, button_width, box_height + 4 }, @backingInt(w.IDOK));
    _ = try form.child(arena, "BUTTON", "Cancel", extra.style.tab_stop, .{ right - button_width, top, button_width, box_height + 4 }, @backingInt(w.IDCANCEL));
    return ok;
}

/// Whether a window is a dialog of this kind, where keys move between
/// controls.
pub fn isOne(handle: ?w.HWND) bool {
    var name: [32]u16 = undefined;
    const count: usize = @intCast(@max(0, w.GetClassNameW(handle, @ptrCast(&name), name.len)));
    return std.mem.eql(u16, name[0..count], class_name);
}

/// Shows it and blocks input to the main window.
pub fn show(form: *Form, first: ?w.HWND) void {
    _ = w.EnableWindow(form.owner, 0);
    form.modal = true;
    form.showBeside(first);
}

/// Shows it; the main window still takes input.
pub fn showBeside(form: *Form, first: ?w.HWND) void {
    show_window.normal(form.handle);
    show_window.focus(first);
}

/// Lets the main window take input again if it was blocked.
pub fn close(form: *Form) void {
    const handle = form.handle orelse return;
    // First, or the system activates a window of another program.
    if (form.modal) _ = w.EnableWindow(form.owner, 1);
    user_data.clear(handle);
    _ = w.DestroyWindow(handle);
    if (form.font != null) _ = w.DeleteObject(form.font);
    form.* = .{ .on_button = form.on_button, .on_notify = form.on_notify };
}

pub fn setStatus(form: *Form, words: [*:0]const u8) void {
    _ = w.SetWindowTextA(form.status, words);
}

/// Shows what is wrong and focuses the box. Always false.
pub fn rejectInput(form: *Form, box: ?w.HWND, words: [*:0]const u8) bool {
    form.setStatus(words);
    _ = w.SetFocus(box);
    return false;
}

pub fn at(form: *const Form, length: i32) i32 {
    return @intFromFloat(@round(@as(f64, @floatFromInt(length)) * form.scale));
}

/// Places a control made elsewhere; `box` is as for `child`.
pub fn put(form: *const Form, control: ?w.HWND, box: [4]i32) void {
    _ = w.MoveWindow(control, form.at(box[0]), form.at(box[1]), form.at(box[2]), form.at(box[3]), 1);
}

/// `box` is left, top, width, and height.
pub fn child(form: *Form, arena: std.mem.Allocator, comptime class: []const u8, text: []const u8, more: u32, box: [4]i32, id: usize) error{ OutOfMemory, WindowSystem }!?w.HWND {
    const words = try wideOf(arena, text);
    const extended: w.WINDOW_EX_STYLE = if (comptime std.mem.eql(u8, class, "EDIT")) w.WS_EX_CLIENTEDGE else .{};
    const made = w.CreateWindowExW(extended, w.L(class), words, @bitCast(extra.style.visible_child | more), form.at(box[0]), form.at(box[1]), form.at(box[2]), form.at(box[3]), form.handle, @ptrFromInt(id), w.GetModuleHandleA(null), null) orelse return error.WindowSystem;
    dark.control(made, if (comptime std.mem.eql(u8, class, "BUTTON")) .button else if (comptime std.mem.eql(u8, class, "STATIC") or std.mem.eql(u8, class, w.TRACKBAR_CLASS)) .other else if (more & extra.style.multiline == extra.style.multiline) .other else .box);
    _ = w.SendMessageW(made, w.WM_SETFONT, @intFromPtr(form.font), 0);
    return made;
}

/// Empty if `text` is not valid UTF-8.
pub fn wideOf(arena: std.mem.Allocator, text: []const u8) error{OutOfMemory}![:0]const u16 {
    return std.unicode.utf8ToUtf16LeAllocZ(arena, text) catch |err| switch (err) {
        error.OutOfMemory => error.OutOfMemory,
        error.InvalidUtf8 => w.L(""),
    };
}

/// Opens a page in the browser. `owner` is the window that asks.
pub fn browse(arena: std.mem.Allocator, over: ?w.HWND, address: []const u8) error{OutOfMemory}!void {
    _ = w.ShellExecuteW(over, w.L("open"), try wideOf(arena, address), null, null, w.SW_SHOWNORMAL);
}

pub fn textOf(arena: std.mem.Allocator, box: ?w.HWND) error{OutOfMemory}![]const u8 {
    var buffer: [max_text]u16 = undefined;
    const count: usize = @intCast(@max(w.GetWindowTextW(box, @ptrCast(&buffer), buffer.len), 0));
    const text = std.unicode.utf16LeToUtf8Alloc(arena, buffer[0..count]) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return "",
    };
    return std.mem.trim(u8, text, " \t");
}

/// Fills a window with the dialog color.
pub fn erase(handle: ?w.HWND, wparam: usize) isize {
    var all: w.RECT = std.mem.zeroes(w.RECT);
    _ = w.GetClientRect(handle, &all);
    _ = w.FillRect(@ptrFromInt(wparam), &all, dark.panelBrush() orelse extra.dialog_background);
    return 1;
}

const class_name = w.L("phosphor-dialog");
const style: w.WINDOW_STYLE = .{ .POPUP = 1, .BORDER = 1, .DLGFRAME = 1, .SYSMENU = 1, .CLIPCHILDREN = 1 };

fn procedure(handle: w.HWND, id: u32, wparam: usize, lparam: isize) callconv(.winapi) isize {
    const form = user_data.of(Form, handle) orelse return w.DefWindowProcW(handle, id, wparam, lparam);
    if (dark.handleMessage(handle, id, wparam, lparam)) |result| return result;
    switch (id) {
        w.WM_ERASEBKGND => return erase(handle, wparam),
        w.WM_CLOSE => form.answer = .cancel,
        // Other notifications of a control, such as changed text, are no press.
        w.WM_COMMAND => if (wparam >> 16 == 0) switch (wparam & 0xffff) {
            @backingInt(w.IDOK) => form.answer = .ok,
            @backingInt(w.IDCANCEL) => form.answer = .cancel,
            else => |button| form.on_button(form, button),
        },
        w.WM_NOTIFY => if (form.on_notify) |on_notify| on_notify(form, @ptrFromInt(@as(usize, @bitCast(lparam)))),
        else => return w.DefWindowProcW(handle, id, wparam, lparam),
    }
    return 0;
}
