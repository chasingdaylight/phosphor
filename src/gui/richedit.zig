//! The system text control for long texts, with colors set from outside.
//! Positions count a line end as one character.
const std = @import("std");
const dark = @import("win32/dark.zig");
const theme = @import("theme.zig");
const w = @import("win32").everything;
const extra = @import("win32/extra.zig");
const show_window = @import("win32/show.zig");

const RichEdit = @This();

const code_page = 1200; // UTF-16 with the low byte first; without a name

/// `fixed`: read and copy only. `wrapped`: long lines wrap; otherwise the
/// text scrolls sideways. `recolored`: `color` is called often, so the control
/// does not serve UI Automation; see `withoutAutomation`.
pub const How = struct { fixed: bool = false, wrapped: bool = false, recolored: bool = false };

const subclass_id = 1;

handle: ?w.HWND = null,
document: ?*w.ITextDocument = null,
/// A range of the document and its font, for coloring.
range: ?*w.ITextRange = null,
font: ?*w.ITextFont = null,

pub fn open(parent: ?w.HWND, font: ?w.HFONT, how: How) error{WindowSystem}!RichEdit {
    if (w.LoadLibraryA("msftedit.dll") == null) return error.WindowSystem;
    const instance = w.GetModuleHandleA(null);
    const fixed: u32 = if (how.fixed) extra.style.read_only else 0;
    const more: u32 = if (how.wrapped) fixed else fixed | extra.style.scroll_across;
    const style = extra.style.visible_child | extra.style.many_lines | extra.style.keep_selection | more;
    const handle = w.CreateWindowExW(.{}, w.L(w.MSFTEDIT_CLASS), w.L(""), @bitCast(style), 0, 0, 0, 0, parent, null, instance, null) orelse return error.WindowSystem;
    var edit: RichEdit = .{ .handle = handle };
    errdefer edit.close();
    dark.control(handle, .other);
    if (how.recolored) _ = w.SetWindowSubclass(handle, withoutAutomation, subclass_id, 0);
    _ = edit.send(w.WM_SETFONT, @intFromPtr(font), 0);
    _ = edit.send(w.EM_EXLIMITTEXT, 0, std.math.maxInt(i32));
    _ = edit.send(w.EM_SETBKGNDCOLOR, 0, @as(u32, @bitCast(extra.colorOf(theme.background))));
    var whole: ?*w.IUnknown = null;
    if (edit.send(w.EM_GETOLEINTERFACE, 0, @bitCast(@intFromPtr(&whole))) == 0) return error.WindowSystem;
    defer free(whole);
    var found: *anyopaque = undefined;
    if (whole.?.QueryInterface(w.IID_ITextDocument, &found).failed) return error.WindowSystem;
    const document: *w.ITextDocument = @ptrCast(@alignCast(found));
    edit.document = document;
    if (document.Range(0, 0, &edit.range).failed) return error.WindowSystem;
    if (edit.range.?.GetFont(&edit.font).failed) return error.WindowSystem;
    return edit;
}

/// Once a program such as a screen reader has asked the control for its UI
/// Automation object, every change of a color takes about a millisecond, and
/// coloring a screen of text takes longer than a frame. Without that object,
/// such programs still get the older accessible one.
fn withoutAutomation(handle: ?w.HWND, id: u32, wparam: usize, lparam: isize, _: usize, _: usize) callconv(.winapi) isize {
    if (id == w.WM_GETOBJECT and @as(i32, @truncate(lparam)) == w.UiaRootObjectId) return 0;
    if (id == w.WM_NCDESTROY) _ = w.RemoveWindowSubclass(handle, withoutAutomation, subclass_id);
    return w.DefSubclassProc(handle, id, wparam, lparam);
}

fn free(object: anytype) void {
    if (object) |it| _ = (if (@TypeOf(it) == *w.IUnknown) it else &it.IUnknown).Release();
}

/// The control window itself is destroyed with its parent.
pub fn close(edit: *RichEdit) void {
    free(edit.font);
    free(edit.range);
    free(edit.document);
    edit.* = .{};
}

fn send(edit: *const RichEdit, id: u32, wparam: usize, lparam: isize) isize {
    return w.SendMessageW(edit.handle, id, wparam, lparam);
}

/// From here on, tells its window of clicks on links.
pub fn enableLinkEvents(edit: *const RichEdit) void {
    _ = edit.send(w.EM_SETEVENTMASK, 0, w.ENM_LINK);
}

/// Where the columns after the first begin, in quarters of the mean letter
/// width.
pub fn setTabs(edit: *const RichEdit, stops: []const u32) void {
    _ = edit.send(w.EM_SETTABSTOPS, stops.len, @bitCast(@intFromPtr(stops.ptr)));
}

/// Makes a part of the text a link, which the system colors. Like `bold` and
/// `setTextColor`, and unlike `color`, it works on read-only text.
pub fn link(edit: *const RichEdit, start: usize, end: usize) void {
    edit.selectRange(start, end);
    edit.format(w.SCF_SELECTION, .{ .LINK = 1 }, .{ .LINK = 1 }, 0);
}

pub fn bold(edit: *const RichEdit, start: usize, end: usize) void {
    edit.selectRange(start, end);
    edit.format(w.SCF_SELECTION, .{ .BOLD = 1 }, .{ .BOLD = 1 }, 0);
}

/// Colors all of the text; `rgb` is 0xRRGGBB.
pub fn setTextColor(edit: *const RichEdit, rgb: u32) void {
    edit.format(w.SCF_ALL, .{ .COLOR = 1 }, .{}, rgb);
}

/// `mask` says what to change.
fn format(edit: *const RichEdit, where: usize, mask: w.CFM_MASK, effects: w.CFE_EFFECTS, rgb: u32) void {
    var how = std.mem.zeroes(w.CHARFORMAT2W);
    how.Base.cbSize = @sizeOf(w.CHARFORMAT2W);
    how.Base.dwMask = mask;
    how.Base.dwEffects = effects;
    how.Base.crTextColor = extra.colorOf(rgb);
    _ = edit.send(w.EM_SETCHARFORMAT, where, @bitCast(@intFromPtr(&how)));
}

/// Scrolls until the line at `place` is the first, if the text is long
/// enough.
pub fn scrollTo(edit: *const RichEdit, place: usize) void {
    const line = edit.send(w.EM_EXLINEFROMCHAR, 0, @intCast(place));
    _ = edit.send(w.EM_LINESCROLL, 0, line - edit.send(w.EM_GETFIRSTVISIBLELINE, 0, 0));
}

/// Selects a part without scrolling to it or taking the focus.
pub fn selectRange(edit: *const RichEdit, start: usize, end: usize) void {
    const range: w.CHARRANGE = .{ .cpMin = @intCast(start), .cpMax = @intCast(end) };
    _ = edit.send(w.EM_EXSETSEL, 0, @bitCast(@intFromPtr(&range)));
}

/// Turns its events on or off.
pub fn enableEvents(edit: *const RichEdit, on: bool) void {
    _ = edit.send(w.EM_SETEVENTMASK, 0, if (on) w.ENM_CHANGE | w.ENM_KEYEVENTS else 0);
}

/// Replaces everything; cannot be undone.
pub fn setText(edit: *const RichEdit, text: [*:0]const u16) void {
    const how: w.SETTEXTEX = .{ .flags = w.ST_DEFAULT, .codepage = code_page };
    _ = edit.send(w.EM_SETTEXTEX, @intFromPtr(&how), @bitCast(@intFromPtr(text)));
}

/// What `replaceWithRtf` still has to hand to the control.
const Pieces = struct { rest: []const []const u8, done: usize = 0 };

fn handOut(cookie: usize, buffer: ?*u8, room: i32, taken: ?*i32) callconv(.winapi) u32 {
    const pieces: *Pieces = @ptrFromInt(cookie);
    const out = @as([*]u8, @ptrCast(buffer orelse return 1))[0..@intCast(@max(0, room))];
    var filled: usize = 0;
    while (filled < out.len and pieces.rest.len > 0) {
        const piece = pieces.rest[0][pieces.done..];
        const count = @min(piece.len, out.len - filled);
        @memcpy(out[filled..][0..count], piece[0..count]);
        filled += count;
        pieces.done += count;
        if (count < piece.len) break;
        pieces.rest = pieces.rest[1..];
        pieces.done = 0;
    }
    if (taken) |count| count.* = @intCast(filled);
    return 0;
}

/// Puts RTF, given in pieces, in place of a part of the text, also where the
/// text is read-only. Returns whether the control read all of it.
pub fn replaceWithRtf(edit: *const RichEdit, start: usize, end: usize, pieces: []const []const u8) bool {
    const fixed = @as(u32, @bitCast(w.GetWindowLongW(edit.handle, w.GWL_STYLE))) & extra.style.read_only != 0;
    if (fixed) _ = edit.send(w.EM_SETREADONLY, 0, 0);
    defer if (fixed) {
        _ = edit.send(w.EM_SETREADONLY, 1, 0);
    };
    edit.selectRange(start, end);
    var left: Pieces = .{ .rest = pieces };
    var stream: w.EDITSTREAM = .{ .dwCookie = @intFromPtr(&left), .dwError = 0, .pfnCallback = handOut };
    _ = edit.send(w.EM_STREAMIN, w.SF_RTF | w.SFF_SELECTION, @bitCast(@intFromPtr(&stream)));
    return stream.dwError == 0 and left.rest.len == 0;
}

/// The characters of the text.
pub fn length(edit: *const RichEdit) usize {
    const how: w.GETTEXTLENGTHEX = .{ .flags = w.GTL_NUMCHARS, .codepage = code_page };
    return @intCast(@max(0, edit.send(w.EM_GETTEXTLENGTHEX, @intFromPtr(&how), 0)));
}

/// The pixels across that a line of the text has, also once the text is long
/// enough for the scroll bar.
pub fn textWidth(edit: *const RichEdit) u32 {
    var box: w.RECT = std.mem.zeroes(w.RECT);
    _ = edit.send(w.EM_GETRECT, 0, @bitCast(@intFromPtr(&box)));
    const scrolled = @as(u32, @bitCast(w.GetWindowLongW(edit.handle, w.GWL_STYLE))) & @as(u32, @bitCast(w.WS_VSCROLL)) != 0;
    const bar = if (scrolled) 0 else w.GetSystemMetricsForDpi(@bitCast(@backingInt(w.SM_CXVSCROLL)), edit.pixelsPerInch());
    return @intCast(@max(0, box.right - box.left - bar));
}

pub fn pixelsPerInch(edit: *const RichEdit) u32 {
    return w.GetDpiForWindow(edit.handle);
}

/// Lines end in a CR.
pub fn getText(edit: *const RichEdit, gpa: std.mem.Allocator) error{OutOfMemory}![]u16 {
    const room = @as(usize, @intCast(@max(0, edit.send(w.WM_GETTEXTLENGTH, 0, 0)))) + 1;
    const buffer = try gpa.alloc(u16, room);
    defer gpa.free(buffer);
    const how: w.GETTEXTEX = .{ .cb = @intCast(room * 2), .flags = .DEFAULT, .codepage = code_page, .lpDefaultChar = null, .lpUsedDefChar = null };
    const count = edit.send(w.EM_GETTEXTEX, @intFromPtr(&how), @bitCast(@intFromPtr(buffer.ptr)));
    return gpa.dupe(u16, buffer[0..@intCast(@max(0, count))]);
}

pub fn lineCount(edit: *const RichEdit) usize {
    return @intCast(@max(1, edit.send(w.EM_GETLINECOUNT, 0, 0)));
}

pub fn lineStart(edit: *const RichEdit, line: usize) usize {
    return @intCast(@max(0, edit.send(w.EM_LINEINDEX, line, 0)));
}

/// The first and last visible lines.
pub fn visible(edit: *const RichEdit) [2]usize {
    var all: w.RECT = std.mem.zeroes(w.RECT);
    _ = w.GetClientRect(edit.handle, &all);
    const corner: w.POINT = .{ .x = 0, .y = @max(0, all.bottom - 1) };
    const at = edit.send(w.EM_CHARFROMPOS, 0, @bitCast(@intFromPtr(&corner)));
    const first: usize = @intCast(@max(0, edit.send(w.EM_GETFIRSTVISIBLELINE, 0, 0)));
    return .{ first, @max(first, @as(usize, @intCast(@max(0, edit.send(w.EM_EXLINEFROMCHAR, 0, at))))) };
}

pub fn select(edit: *const RichEdit, start: usize, end: usize) void {
    _ = edit.send(w.EM_SETSEL, start, @intCast(end));
    _ = edit.send(w.EM_SCROLLCARET, 0, 0);
    show_window.focus(edit.handle);
}

/// Pastes without the colors and fonts of the source.
pub fn paste(edit: *const RichEdit) void {
    _ = edit.send(w.EM_PASTESPECIAL, @backingInt(w.CF_UNICODETEXT), 0);
}

/// Between `beginColors` and `endColors` nothing is shown, reported, or kept
/// for undo.
pub fn beginColors(edit: *const RichEdit) void {
    var count: i32 = 0;
    edit.enableEvents(false);
    _ = edit.document.?.Undo(@backingInt(w.tomSuspend), &count);
    _ = edit.document.?.Freeze(&count);
}

pub fn endColors(edit: *const RichEdit) void {
    var count: i32 = 0;
    _ = edit.document.?.Unfreeze(&count);
    _ = edit.document.?.Undo(@backingInt(w.tomResume), &count);
    edit.enableEvents(true);
}

/// `rgb` is 0xRRGGBB.
pub fn color(edit: *const RichEdit, start: usize, end: usize, rgb: u32, underlined: bool) void {
    const font = edit.font.?;
    _ = edit.range.?.SetRange(@intCast(start), @intCast(end));
    _ = font.SetForeColor(@bitCast(extra.colorOf(rgb)));
    _ = font.SetUnderline(if (underlined) @backingInt(w.tomWave) else 0);
}
