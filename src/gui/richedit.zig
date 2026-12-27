//! The system's text control for long texts, with its colors set from
//! outside. Positions count a line's end as one character.
const std = @import("std");
const com = @import("com.zig");
const dark = @import("win32/dark.zig");
const theme = @import("theme.zig");
const w = @import("win32/constants.zig");

const Object = com.Object;
const method = com.method;
const free = com.free;

const RichEdit = @This();

const code = w.rich_edit;
const message = code.message;
const call = code.call;
pub const changed = code.changed;
pub const key_pressed = code.key_pressed;
pub const link_event = code.link_event;

/// `fixed`: it can be read and copied only. `wrapped`: a long line goes
/// on in the next; else the text scrolls sideways.
pub const How = struct { fixed: bool = false, wrapped: bool = false };

const GetText = extern struct {
    bytes: u32,
    flags: u32 = 0,
    code_page: u32 = code.utf16,
    otherwise: ?*anyopaque align(4) = null,
    used: ?*anyopaque align(4) = null,
};
const SetText = extern struct { flags: u32 = 0, code_page: u32 = code.utf16 };

/// What it sends with `key_pressed`.
pub const KeyNotification = extern struct {
    notification: w.Notification,
    message: u32,
    wparam: usize align(4),
    lparam: isize align(4),
};

/// What it sends with `link_event`; `message` says how.
pub const LinkNotification = extern struct {
    notification: w.Notification,
    message: u32,
    wparam: usize align(4),
    lparam: isize align(4),
    start: i32,
    end: i32,
};

const Range = extern struct { start: i32, end: i32 };

/// The system's CHARFORMAT2W: `mask` says which of the others count.
const Format = extern struct {
    size: u32 = @sizeOf(Format),
    mask: u32,
    effects: u32,
    height: i32 = 0,
    offset: i32 = 0,
    color: u32 = 0,
    charset: u8 = 0,
    pitch: u8 = 0,
    face: [32]u16 = @splat(0),
    weight: u16 = 0,
    spacing: i16 = 0,
    back: u32 = 0,
    locale: u32 = 0,
    cookie: u32 = 0,
    style: i16 = 0,
    kerning: u16 = 0,
    underline: u8 = 0,
    animation: u8 = 0,
    author: u8 = 0,
    underline_color: u8 = 0,
};

handle: w.Handle = null,
document: ?Object = null,
/// A range of the document and its font, for coloring.
range: ?Object = null,
font: ?Object = null,

pub fn open(parent: w.Handle, font: w.Handle, how: How) error{WindowSystem}!RichEdit {
    if (w.LoadLibraryA("msftedit.dll") == null) return error.WindowSystem;
    const instance = w.GetModuleHandleA(null);
    const fixed: u32 = if (how.fixed) code.read_only else 0;
    const more: u32 = if (how.wrapped) fixed else fixed | code.across;
    const handle = w.CreateWindowExW(0, w.wide("RICHEDIT50W"), w.wide(""), code.style | more, 0, 0, 0, 0, parent, null, instance, null) orelse return error.WindowSystem;
    var edit: RichEdit = .{ .handle = handle };
    errdefer edit.close();
    dark.control(handle, .other);
    _ = edit.send(w.wm.set_font, @intFromPtr(font), 0);
    _ = edit.send(message.limit, 0, std.math.maxInt(i32));
    _ = edit.send(message.back_color, 0, w.colorOf(theme.background));
    var whole: ?Object = null;
    if (edit.send(message.interface, 0, @bitCast(@intFromPtr(&whole))) == 0) return error.WindowSystem;
    defer free(whole);
    const query = method(whole.?, com.query, fn (Object, *const com.Id, *?Object) callconv(.winapi) i32);
    if (query(whole.?, &code.document_id, &edit.document) < 0) return error.WindowSystem;
    const makeRange = method(edit.document.?, call.range, fn (Object, i32, i32, *?Object) callconv(.winapi) i32);
    if (makeRange(edit.document.?, 0, 0, &edit.range) < 0) return error.WindowSystem;
    const getFont = method(edit.range.?, call.font, fn (Object, *?Object) callconv(.winapi) i32);
    if (getFont(edit.range.?, &edit.font) < 0) return error.WindowSystem;
    return edit;
}

/// The window itself goes with its parent.
pub fn close(edit: *RichEdit) void {
    free(edit.font);
    free(edit.range);
    free(edit.document);
    edit.* = .{};
}

fn send(edit: *const RichEdit, id: u32, wparam: usize, lparam: isize) isize {
    return w.SendMessageW(edit.handle, id, wparam, lparam);
}

/// Tells its window of a click on a link from here on.
pub fn enableLinkEvents(edit: *const RichEdit) void {
    _ = edit.send(message.event_mask, 0, code.links);
}

/// Where the columns after the first begin, in quarters of a letter's
/// mean width.
pub fn setTabs(edit: *const RichEdit, stops: []const u32) void {
    _ = edit.send(w.wm.set_tab_stops, stops.len, @bitCast(@intFromPtr(stops.ptr)));
}

/// Makes a part of the text a link, which the system colors. Like
/// `bold` and `setTextColor` it works on a text that cannot be edited, which
/// `color` does not.
pub fn link(edit: *const RichEdit, start: usize, end: usize) void {
    edit.selectRange(start, end);
    edit.format(code.of_selection, .{ .mask = code.link, .effects = code.link });
}

pub fn bold(edit: *const RichEdit, start: usize, end: usize) void {
    edit.selectRange(start, end);
    edit.format(code.of_selection, .{ .mask = code.bold, .effects = code.bold });
}

/// Colors all of the text; `rgb` is 0xRRGGBB.
pub fn setTextColor(edit: *const RichEdit, rgb: u32) void {
    edit.format(code.of_all, .{ .mask = code.text_color, .effects = 0, .color = @intCast(w.colorOf(rgb)) });
}

fn format(edit: *const RichEdit, where: usize, how: Format) void {
    _ = edit.send(message.format, where, @bitCast(@intFromPtr(&how)));
}

/// Scrolls until the line of a place is the first, if the text is that
/// long.
pub fn scrollTo(edit: *const RichEdit, place: usize) void {
    const line = edit.send(message.line_of, 0, @intCast(place));
    _ = edit.send(message.scroll_lines, 0, line - edit.send(message.first_line, 0, 0));
}

/// Marks a part without scrolling to it or taking the keys.
pub fn selectRange(edit: *const RichEdit, start: usize, end: usize) void {
    const range: Range = .{ .start = @intCast(start), .end = @intCast(end) };
    _ = edit.send(message.select_range, 0, @bitCast(@intFromPtr(&range)));
}

/// Listens from here on, or not.
pub fn enableEvents(edit: *const RichEdit, on: bool) void {
    _ = edit.send(message.event_mask, 0, if (on) code.changes_and_keys else 0);
}

/// Replaces everything; it cannot be undone.
pub fn setText(edit: *const RichEdit, text: [*:0]const u16) void {
    const how: SetText = .{};
    _ = edit.send(message.set_text, @intFromPtr(&how), @bitCast(@intFromPtr(text)));
}

/// Its lines end in a CR.
pub fn getText(edit: *const RichEdit, gpa: std.mem.Allocator) error{OutOfMemory}![]u16 {
    const room = @as(usize, @intCast(@max(0, edit.send(w.wm.get_text_length, 0, 0)))) + 1;
    const buffer = try gpa.alloc(u16, room);
    defer gpa.free(buffer);
    const how: GetText = .{ .bytes = @intCast(room * 2) };
    const count = edit.send(message.get_text, @intFromPtr(&how), @bitCast(@intFromPtr(buffer.ptr)));
    return gpa.dupe(u16, buffer[0..@intCast(@max(0, count))]);
}

pub fn lineCount(edit: *const RichEdit) usize {
    return @intCast(@max(1, edit.send(message.line_count, 0, 0)));
}

pub fn lineStart(edit: *const RichEdit, line: usize) usize {
    return @intCast(@max(0, edit.send(message.line_index, line, 0)));
}

/// The first and the last line that can be seen.
pub fn visible(edit: *const RichEdit) [2]usize {
    var all: w.Rect = .{};
    _ = w.GetClientRect(edit.handle, &all);
    const corner: w.Point = .{ .x = 0, .y = @max(0, all.bottom - 1) };
    const at = edit.send(message.char_from_point, 0, @bitCast(@intFromPtr(&corner)));
    const first: usize = @intCast(@max(0, edit.send(message.first_line, 0, 0)));
    return .{ first, @max(first, @as(usize, @intCast(@max(0, edit.send(message.line_of, 0, at))))) };
}

pub fn select(edit: *const RichEdit, start: usize, end: usize) void {
    _ = edit.send(message.select, start, @intCast(end));
    _ = edit.send(message.scroll_to_caret, 0, 0);
    _ = w.SetFocus(edit.handle);
}

/// Without the colors and fonts it had elsewhere.
pub fn paste(edit: *const RichEdit) void {
    _ = edit.send(message.paste_special, code.unicode_text, 0);
}

/// Between `beginColors` and `endColors` nothing is shown, heard or
/// kept for undoing.
pub fn beginColors(edit: *const RichEdit) void {
    edit.enableEvents(false);
    edit.undo(code.suspend_undo);
    edit.freeze(call.freeze);
}

pub fn endColors(edit: *const RichEdit) void {
    edit.freeze(call.unfreeze);
    edit.undo(code.resume_undo);
    edit.enableEvents(true);
}

fn undo(edit: *const RichEdit, what: i32) void {
    var done: i32 = 0;
    _ = method(edit.document.?, call.undo, fn (Object, i32, *i32) callconv(.winapi) i32)(edit.document.?, what, &done);
}

fn freeze(edit: *const RichEdit, which: usize) void {
    var count: i32 = 0;
    _ = method(edit.document.?, which, fn (Object, *i32) callconv(.winapi) i32)(edit.document.?, &count);
}

/// `rgb` is 0xRRGGBB.
pub fn color(edit: *const RichEdit, start: usize, end: usize, rgb: u32, underlined: bool) void {
    const Set = fn (Object, i32) callconv(.winapi) i32;
    const range = edit.range.?;
    const font = edit.font.?;
    _ = method(range, call.set_range, fn (Object, i32, i32) callconv(.winapi) i32)(range, @intCast(start), @intCast(end));
    _ = method(font, call.text_color, Set)(font, @intCast(w.colorOf(rgb)));
    _ = method(font, call.underline, Set)(font, if (underlined) code.wave else 0);
}
