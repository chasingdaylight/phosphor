//! What the dialogs share: a window with its controls, a line for words
//! to the operator, and OK and Cancel. It does not stop the show: the
//! main window goes on drawing, but takes no input until it is closed,
//! unless the dialog is shown beside it.
const std = @import("std");
const dark = @import("win32/dark.zig");
const user_data = @import("win32/user_data.zig");
const w = @import("win32/constants.zig");

const Form = @This();

/// What the operator did since the last look.
pub const Answer = enum { none, ok, cancel };

const max_text = 4096;
pub const box_height = 24;
pub const button_width = 86;
/// From a dialog in the corner to the main window's edges.
const corner_gap = 24;

/// A dialog's own size, at 100 percent.
pub const Size = struct {
    width: i32,
    height: i32,
    /// Of the main window: its middle, or the bottom right.
    place: enum { middle, corner } = .middle,
};

handle: w.Handle = null,
owner: w.Handle = null,
font: w.Handle = null,
scale: f64 = 1,
status: w.Handle = null,
answer: Answer = .none,
/// It took the input from the main window.
modal: bool = false,
/// Told of every other button by its number.
on_button: *const fn (*Form, usize) void,
/// Gets the other notifications of the controls, WM_NOTIFY.
on_notify: ?*const fn (*Form, *const w.Notification) void = null,

/// `form` must not move while it is open. It is shrunk if the screen is
/// too small for it.
pub fn open(form: *Form, owner: w.Handle, scale: f64, title: [*:0]const u16, size: Size) error{WindowSystem}!void {
    form.* = .{ .owner = owner, .scale = scale, .on_button = form.on_button, .on_notify = form.on_notify };
    var info: w.MonitorInfo = .{};
    if (w.GetMonitorInfoA(w.MonitorFromWindow(owner, w.nearest_monitor), &info) != 0) {
        const room: f64 = @floatFromInt(info.work.right - info.work.left);
        form.scale = @min(scale, room / @as(f64, @floatFromInt(size.width + 20)));
    }
    w.InitCommonControls();
    const instance = w.GetModuleHandleA(null);
    // Registering it again fails and does no harm.
    _ = w.RegisterClassExW(&.{
        .procedure = procedure,
        .instance = instance,
        .icon = w.LoadIconA(instance, w.program_icon),
        .cursor = w.LoadCursorA(null, w.arrow),
        .background = w.dialog_background,
        .name = class_name,
    });
    var frame: w.Rect = .{ .right = form.at(size.width), .bottom = form.at(size.height) };
    _ = w.AdjustWindowRectEx(&frame, style, 0, 0);
    var over: w.Rect = .{};
    _ = w.GetWindowRect(owner, &over);
    const wide = frame.right - frame.left;
    const high = frame.bottom - frame.top;
    const edge = form.at(corner_gap);
    const x, const y = switch (size.place) {
        .middle => .{ @divTrunc(over.left + over.right - wide, 2), @divTrunc(over.top + over.bottom - high, 2) },
        .corner => .{ over.right - wide - edge, over.bottom - high - edge },
    };
    form.handle = w.CreateWindowExW(0, class_name, title, style, x, y, wide, high, owner, null, instance, null) orelse return error.WindowSystem;
    dark.window(form.handle);
    user_data.set(form.handle, form);
    form.font = w.CreateFontA(-form.at(12), 0, 0, 0, w.font.normal, 0, 0, 0, w.font.any_charset, 0, 0, w.font.smooth, 0, "Segoe UI");
}

/// Adds the button for `.ok`, with its word, and Cancel at the bottom
/// right. Returns the first.
pub fn addAnswers(form: *Form, arena: std.mem.Allocator, right: i32, top: i32, word: []const u8) error{ OutOfMemory, WindowSystem }!w.Handle {
    const ok = try form.child(arena, "BUTTON", word, w.control.tab_stop | w.control.default_button, .{ right - 2 * button_width - 8, top, button_width, box_height + 4 }, w.id_ok);
    _ = try form.child(arena, "BUTTON", "Cancel", w.control.tab_stop, .{ right - button_width, top, button_width, box_height + 4 }, w.id_cancel);
    return ok;
}

/// Whether a window is a dialog of this kind, whose keys go from
/// control to control.
pub fn isOne(handle: w.Handle) bool {
    var name: [32]u16 = undefined;
    const count: usize = @intCast(@max(0, w.GetClassNameW(handle, &name, name.len)));
    return std.mem.eql(u16, name[0..count], class_name);
}

/// Shows it, and takes the input from the main window.
pub fn show(form: *Form, first: w.Handle) void {
    _ = w.EnableWindow(form.owner, 0);
    form.modal = true;
    form.showBeside(first);
}

/// Shows it, and leaves the main window its input.
pub fn showBeside(form: *Form, first: w.Handle) void {
    _ = w.ShowWindow(form.handle, w.show_normal);
    _ = w.SetFocus(first);
}

/// Gives the input back to the main window if it was taken.
pub fn close(form: *Form) void {
    const handle = form.handle orelse return;
    // First, or the system activates another program's window.
    if (form.modal) _ = w.EnableWindow(form.owner, 1);
    user_data.clear(handle);
    _ = w.DestroyWindow(handle);
    if (form.font != null) _ = w.DeleteObject(form.font);
    form.* = .{ .on_button = form.on_button, .on_notify = form.on_notify };
}

pub fn setStatus(form: *Form, words: [*:0]const u8) void {
    _ = w.SetWindowTextA(form.status, words);
}

/// Says what cannot be, and goes there. Always false.
pub fn rejectInput(form: *Form, box: w.Handle, words: [*:0]const u8) bool {
    form.setStatus(words);
    _ = w.SetFocus(box);
    return false;
}

pub fn at(form: *const Form, length: i32) i32 {
    return @intFromFloat(@round(@as(f64, @floatFromInt(length)) * form.scale));
}

/// Puts a control that was made elsewhere; `box` is as for `child`.
pub fn put(form: *const Form, control: w.Handle, box: [4]i32) void {
    _ = w.MoveWindow(control, form.at(box[0]), form.at(box[1]), form.at(box[2]), form.at(box[3]), 1);
}

/// `box` is left, top, width and height.
pub fn child(form: *Form, arena: std.mem.Allocator, comptime class: []const u8, text: []const u8, more: u32, box: [4]i32, id: usize) error{ OutOfMemory, WindowSystem }!w.Handle {
    const words = try wideOf(arena, text);
    const extended: u32 = if (comptime std.mem.eql(u8, class, "EDIT")) w.control.sunken else 0;
    const made = w.CreateWindowExW(extended, w.wide(class), words, w.control.visible_child | more, form.at(box[0]), form.at(box[1]), form.at(box[2]), form.at(box[3]), form.handle, @ptrFromInt(id), w.GetModuleHandleA(null), null) orelse return error.WindowSystem;
    dark.control(made, if (comptime std.mem.eql(u8, class, "BUTTON")) .button else if (comptime std.mem.eql(u8, class, "STATIC") or std.mem.eql(u8, class, w.track_bar.class)) .other else if (more & w.control.many_lines == w.control.many_lines) .other else .box);
    _ = w.SendMessageW(made, w.wm.set_font, @intFromPtr(form.font), 0);
    return made;
}

/// Empty if `text` is not proper.
pub fn wideOf(arena: std.mem.Allocator, text: []const u8) error{OutOfMemory}![:0]const u16 {
    return std.unicode.utf8ToUtf16LeAllocZ(arena, text) catch |err| switch (err) {
        error.OutOfMemory => error.OutOfMemory,
        error.InvalidUtf8 => w.wide(""),
    };
}

/// Shows a page in the browser. `over` is the window that asks.
pub fn browse(arena: std.mem.Allocator, over: w.Handle, address: []const u8) error{OutOfMemory}!void {
    _ = w.ShellExecuteW(over, w.wide("open"), try wideOf(arena, address), null, null, w.show_normal);
}

pub fn textOf(arena: std.mem.Allocator, box: w.Handle) error{OutOfMemory}![]const u8 {
    var buffer: [max_text]u16 = undefined;
    const count: usize = @intCast(@max(w.GetWindowTextW(box, &buffer, buffer.len), 0));
    const text = std.unicode.utf16LeToUtf8Alloc(arena, buffer[0..count]) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return "",
    };
    return std.mem.trim(u8, text, " \t");
}

/// Fills a window with the color of dialogs.
pub fn erase(handle: w.Handle, wparam: usize) isize {
    var all: w.Rect = .{};
    _ = w.GetClientRect(handle, &all);
    _ = w.FillRect(@ptrFromInt(wparam), &all, dark.panelBrush() orelse w.dialog_background);
    return 1;
}

const class_name = w.wide("phosphor-dialog");
const style = w.caption | w.system_menu | w.popup | w.clip_children;

fn procedure(handle: w.Handle, id: u32, wparam: usize, lparam: isize) callconv(.winapi) isize {
    const form = user_data.of(Form, handle) orelse return w.DefWindowProcW(handle, id, wparam, lparam);
    if (dark.answer(handle, id, wparam, lparam)) |result| return result;
    switch (id) {
        w.wm.erase_background => return erase(handle, wparam),
        w.wm.close => form.answer = .cancel,
        // A control's other notifications, such as a changed text, are no press.
        w.wm.command => if (wparam >> 16 == 0) switch (wparam & 0xffff) {
            w.id_ok => form.answer = .ok,
            w.id_cancel => form.answer = .cancel,
            else => |button| form.on_button(form, button),
        },
        w.wm.notify => if (form.on_notify) |on_notify| on_notify(form, @ptrFromInt(@as(usize, @bitCast(lparam)))),
        else => return w.DefWindowProcW(handle, id, wparam, lparam),
    }
    return 0;
}
