//! A window to edit one show, include, model or animation file, with
//! colors for its parts and a list of what is wrong. It goes on beside
//! the show.
const std = @import("std");
const w = @import("win32/constants.zig");
const dark = @import("win32/dark.zig");
const theme = @import("theme.zig");
const Document = @import("Document.zig");
const Form = @import("Form.zig");
const RichEdit = @import("richedit.zig");
const check = @import("../show/check.zig");
const highlight = @import("../show/highlight.zig");
const Player = @import("../show/Player.zig");

const Editor = @This();

/// Rest after a change before the file is checked.
const check_after = 0.4;
/// Flaws listed at once.
const most_listed = 500;
const id_list = 10;
const id_save = 20;
const id_close = 21;
const id_drop = 30;
const list_rows = 6;

gpa: std.mem.Allocator,
io: std.Io,
/// For what is the same as long as it is open.
arena: std.heap.ArenaAllocator,
/// The text as it is now, and its flaws.
now: std.heap.ArenaAllocator,
document: Document,
language: highlight.Language,
/// Shown only: it holds something that would be lost.
fixed: bool = false,
handle: w.Handle = null,
edit: RichEdit = .{},
list: w.Handle = null,
status: w.Handle = null,
fonts: [2]w.Handle = .{ null, null },
scale: f64 = 1,
/// One byte to a character, a line feed after each line.
text: []const u8 = "",
flaws: []const check.Flaw = &.{},
/// Where each line of `text` starts.
starts: []const usize = &.{0},
/// Differs from the file.
changed: bool = false,
/// `text` is not what is in the window.
stale: bool = false,
/// Seconds until the check; null if it is done.
until_check: ?f64 = null,
/// The lines colored last.
colored: ?[2]usize = null,
/// Save again to write over a file that changed.
warned: bool = false,
/// What was asked for since the last step.
requests: struct { save: bool = false, close: bool = false } = .{},
question: Form = .{ .on_button = onButton },
/// The window can go.
done: bool = false,

/// Must be closed with `deinit`. `owner` gives the scale and place.
pub fn open(gpa: std.mem.Allocator, io: std.Io, file: []const u8, owner: w.Handle, scale: f64) (Document.Error || error{WindowSystem})!*Editor {
    const editor = try gpa.create(Editor);
    errdefer gpa.destroy(editor);
    editor.* = .{ .gpa = gpa, .io = io, .arena = .init(gpa), .now = .init(gpa), .document = undefined, .language = .of(file), .scale = scale };
    errdefer editor.arena.deinit();
    errdefer editor.now.deinit();
    const arena = editor.arena.allocator();
    editor.document = try .open(arena, io, file);
    const shown = try editor.document.shown();
    try editor.makeWindow(owner);
    errdefer editor.destroyWindow();
    editor.edit = try .open(editor.handle, editor.fonts[0], .{});
    editor.edit.setText(shown);
    const back = try editor.edit.getText(gpa);
    defer gpa.free(back);
    if (!std.mem.eql(u16, back, shown)) {
        editor.edit.close();
        editor.edit = try .open(editor.handle, editor.fonts[0], .{ .fixed = true });
        editor.edit.setText(shown);
        editor.fixed = true;
    }
    editor.stale = true;
    editor.until_check = 0;
    editor.arrange();
    try editor.showTitle();
    _ = w.ShowWindow(editor.handle, w.show_normal);
    editor.edit.select(0, 0);
    editor.edit.enableEvents(true);
    editor.setStatus(if (editor.fixed)
        "Shown only: it has characters that would be lost."
    else if (editor.document.bytes == null)
        "A new file; Ctrl+S makes it."
    else if (editor.document.mixed)
        "Its lines end in different ways; when it is saved they will all end alike."
    else
        "Ctrl+S saves.");
    return editor;
}

pub fn deinit(editor: *Editor) void {
    editor.question.close();
    editor.edit.close();
    editor.destroyWindow();
    editor.now.deinit();
    editor.arena.deinit();
    editor.gpa.destroy(editor);
}

fn at(editor: *const Editor, length: i32) i32 {
    return @intFromFloat(@round(@as(f64, @floatFromInt(length)) * editor.scale));
}

fn makeWindow(editor: *Editor, owner: w.Handle) error{WindowSystem}!void {
    const instance = w.GetModuleHandleA(null);
    _ = w.RegisterClassExW(&.{ .procedure = procedure, .instance = instance, .cursor = w.LoadCursorA(null, w.arrow), .name = class_name });
    var over: w.Rect = .{};
    _ = w.GetWindowRect(owner, &over);
    const bar = w.CreateMenu();
    const menu = w.CreatePopupMenu();
    _ = w.AppendMenuA(menu, 0, id_save, "&Save\tCtrl+S");
    _ = w.AppendMenuA(menu, 0, id_close, "&Close\tCtrl+W");
    _ = w.AppendMenuA(bar, w.menu_popup, @intFromPtr(menu), "&File");
    editor.handle = w.CreateWindowExW(0, class_name, w.wide(""), w.overlapped_window | w.clip_children, over.left + editor.at(120), over.top + editor.at(90), editor.at(900), editor.at(640), null, bar, instance, null) orelse return error.WindowSystem;
    dark.window(editor.handle);
    _ = w.SetWindowLongPtrA(editor.handle, w.user_data, @bitCast(@intFromPtr(editor)));
    editor.fonts = .{
        w.CreateFontA(-editor.at(14), 0, 0, 0, w.font.normal, 0, 0, 0, w.font.any_charset, 0, 0, w.font.smooth, 0, "Consolas"),
        w.CreateFontA(-editor.at(12), 0, 0, 0, w.font.normal, 0, 0, 0, w.font.any_charset, 0, 0, w.font.smooth, 0, "Segoe UI"),
    };
    editor.status = w.CreateWindowExW(0, w.wide("STATIC"), w.wide(""), w.control.visible_child, 0, 0, 0, 0, editor.handle, null, instance, null);
    const drawn: u32 = if (dark.drawsRows()) w.control.drawn_list else 0;
    editor.list = w.CreateWindowExW(0, w.wide("LISTBOX"), w.wide(""), w.control.visible_child | w.control.list | drawn, 0, 0, 0, 0, editor.handle, @ptrFromInt(id_list), instance, null);
    for ([_]w.Handle{ editor.status, editor.list }) |it| {
        dark.control(it, .other);
        _ = w.SendMessageW(it, w.wm.set_font, @intFromPtr(editor.fonts[1]), 0);
    }
    _ = w.SendMessageW(editor.list, w.list_box.set_row_height, 0, editor.at(18));
}

fn destroyWindow(editor: *Editor) void {
    if (editor.handle) |handle| {
        _ = w.SetWindowLongPtrA(handle, w.user_data, 0);
        _ = w.DestroyWindow(handle);
    }
    editor.handle = null;
    for (editor.fonts) |font| if (font != null) {
        _ = w.DeleteObject(font);
    };
}

fn arrange(editor: *Editor) void {
    var all: w.Rect = .{};
    if (w.GetClientRect(editor.handle, &all) == 0) return;
    const line = editor.at(22);
    const listed = if (editor.flaws.len > 0) @min(list_rows * line, @divTrunc(all.bottom, 3)) else 0;
    const gap = editor.at(8);
    const text_height = @max(0, all.bottom - line - listed);
    _ = w.MoveWindow(editor.edit.handle, gap, 0, @max(0, all.right - gap), text_height, 1);
    _ = w.MoveWindow(editor.status, gap, text_height + editor.at(3), @max(0, all.right - gap), line - editor.at(3), 1);
    _ = w.MoveWindow(editor.list, gap, text_height + line, @max(0, all.right - gap), listed, 1);
    editor.colored = null;
}

fn showTitle(editor: *Editor) error{OutOfMemory}!void {
    const arena = editor.now.allocator();
    const name = std.Io.Dir.path.basename(editor.document.file);
    const words = try arena.print("{s}{s} - {s}", .{ if (editor.changed) "*" else "", name, std.Io.Dir.path.dirname(editor.document.file) orelse "." });
    _ = w.SetWindowTextW(editor.handle, try Form.wideOf(arena, words));
}

fn setStatus(editor: *const Editor, words: [*:0]const u8) void {
    _ = w.SetWindowTextA(editor.status, words);
}

pub fn raise(editor: *const Editor) void {
    _ = w.ShowWindow(editor.handle, w.show_restored);
    _ = w.SetForegroundWindow(editor.handle);
}

/// Goes, or first asks about what is not saved.
pub fn leave(editor: *Editor) error{OutOfMemory}!void {
    if (!editor.changed) {
        editor.done = true;
        return;
    }
    if (editor.question.handle != null) return;
    editor.raise();
    editor.ask() catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.WindowSystem => editor.setStatus("Save it first with Ctrl+S."),
    };
}

fn ask(editor: *Editor) error{ OutOfMemory, WindowSystem }!void {
    const arena = editor.now.allocator();
    const form = &editor.question;
    try form.open(editor.handle, editor.scale, w.wide("Not saved"), .{ .width = 380, .height = 96 });
    errdefer form.close();
    const words = try arena.print("Save the changes to {s}?", .{std.Io.Dir.path.basename(editor.document.file)});
    _ = try form.child(arena, "STATIC", words, 0, .{ 14, 14, 352, 24 }, 0);
    const wide = Form.button_width + 14;
    _ = try form.child(arena, "BUTTON", "Do not save", w.control.tab_stop, .{ 14, 54, wide, Form.box_height + 4 }, id_drop);
    const first = try form.addAnswers(arena, 366, 54, "Save");
    form.show(first);
}

fn onButton(form: *Form, button: usize) void {
    const editor: *Editor = @fieldParentPtr("question", form);
    if (button == id_drop) editor.done = true;
}

/// Does what was asked for and keeps colors and flaws up to date.
/// True if the file was saved.
pub fn step(editor: *Editor, player: *Player, seconds: f64) error{OutOfMemory}!bool {
    const requests = editor.requests;
    editor.requests = .{};
    var saved = false;
    if (requests.save) saved = try editor.save();
    if (requests.close) try editor.leave();
    const answer = editor.question.answer;
    editor.question.answer = .none;
    if (answer != .none) {
        editor.question.close();
        if (answer == .ok) {
            saved = try editor.save();
            editor.done = saved;
        }
    }
    if (editor.done) return saved;
    if (editor.stale) try editor.refresh();
    if (editor.until_check) |left| {
        editor.until_check = left - seconds;
        if (left <= seconds) {
            editor.until_check = null;
            try editor.examine(player);
        }
    }
    const seen = editor.edit.visible();
    if (editor.colored == null or !std.mem.eql(usize, &editor.colored.?, &seen)) try editor.paint(seen);
    return saved;
}

/// Reads the text back from the window.
fn refresh(editor: *Editor) error{OutOfMemory}!void {
    const wide = try editor.edit.getText(editor.gpa);
    defer editor.gpa.free(wide);
    _ = editor.now.reset(.retain_capacity);
    const arena = editor.now.allocator();
    // They were in what was just freed.
    editor.flaws = &.{};
    const text = try arena.alloc(u8, wide.len);
    var starts: std.ArrayList(usize) = .empty;
    try starts.append(arena, 0);
    for (text, wide, 1..) |*byte, char, next| {
        byte.* = if (char == '\r') '\n' else if (char > 0xff) '?' else @intCast(char);
        if (char == '\r') try starts.append(arena, next);
    }
    editor.text = text;
    editor.starts = starts.items;
    editor.stale = false;
    editor.colored = null;
    try editor.showTitle();
}

fn lineOf(editor: *const Editor, index: usize) []const u8 {
    const start = editor.starts[index];
    const end = if (index + 1 < editor.starts.len) editor.starts[index + 1] - 1 else editor.text.len;
    return editor.text[start..end];
}

fn examine(editor: *Editor, player: *Player) error{OutOfMemory}!void {
    if (editor.language != .show) return;
    const arena = editor.now.allocator();
    const part = std.ascii.endsWithIgnoreCase(editor.document.file, ".inc");
    editor.flaws = try check.check(arena, editor.text, if (part) null else player.known());
    _ = w.SendMessageW(editor.list, w.list_box.clear, 0, 0);
    for (editor.flaws[0..@min(editor.flaws.len, most_listed)]) |flaw| {
        const words = try arena.print("line {d}: {s}{s}", .{ flaw.line, flaw.words, if (flaw.refused) "" else "  (only the Digistar refuses it)" });
        const wide = try Form.wideOf(arena, words);
        _ = w.SendMessageW(editor.list, w.list_box.add, 0, @bitCast(@intFromPtr(wide.ptr)));
    }
    editor.arrange();
}

fn colorOf(kind: highlight.Kind) u32 {
    return switch (kind) {
        .plain, .name => theme.text,
        .time => theme.lamp,
        .command => theme.phosphor,
        .keyword => theme.syntax_keyword,
        .qualifier => theme.syntax_qualifier,
        .number => theme.syntax_number,
        .string => theme.syntax_string,
        .comment => theme.faint,
        .wrong => theme.problem,
    };
}

fn paint(editor: *Editor, seen: [2]usize) error{OutOfMemory}!void {
    var scratch: std.heap.ArenaAllocator = .init(editor.gpa);
    defer scratch.deinit();
    const last = @min(seen[1] + 1, editor.starts.len);
    if (seen[0] >= last) return;
    editor.edit.beginColors();
    defer editor.edit.endColors();
    const end = if (last < editor.starts.len) editor.starts[last] else editor.text.len;
    editor.edit.color(editor.starts[seen[0]], end, theme.text, false);
    for (seen[0]..last) |index| {
        const start = editor.starts[index];
        for (try highlight.line(scratch.allocator(), editor.language, editor.lineOf(index))) |span| {
            if (span.kind == .plain or span.kind == .name) continue;
            editor.edit.color(start + span.start, start + span.end, colorOf(span.kind), span.kind == .wrong);
        }
    }
    for (editor.flaws) |flaw| {
        if (flaw.line <= seen[0] or flaw.line > last) continue;
        const start = editor.starts[flaw.line - 1];
        editor.edit.color(start + flaw.start, start + flaw.end, theme.problem, true);
    }
    editor.colored = seen;
}

fn save(editor: *Editor) error{OutOfMemory}!bool {
    if (editor.fixed) return false;
    const text = try editor.edit.getText(editor.gpa);
    defer editor.gpa.free(text);
    const arena = editor.now.allocator();
    switch (try editor.document.save(editor.io, text, editor.warned)) {
        .done => {
            editor.changed = false;
            editor.warned = false;
            editor.setStatus("Saved.");
            try editor.showTitle();
            return true;
        },
        .differs => {
            editor.warned = true;
            editor.setStatus("Another program has changed the file. Save again to write over it.");
        },
        .foreign => |line| editor.setStatus(try arena.printSentinel("Not saved: line {d} has a character that these files cannot hold.", .{line}, 0)),
        .failed => |err| editor.setStatus(try arena.printSentinel("Not saved: {t}", .{err}, 0)),
    }
    return false;
}

const class_name = w.wide("phosphor-editor");

fn procedure(handle: w.Handle, id: u32, wparam: usize, lparam: isize) callconv(.winapi) isize {
    const address: usize = @bitCast(w.GetWindowLongPtrA(handle, w.user_data));
    if (address == 0) return w.DefWindowProcW(handle, id, wparam, lparam);
    const editor: *Editor = @ptrFromInt(address);
    if (dark.answer(handle, id, wparam, lparam)) |result| return result;
    switch (id) {
        w.wm.close => editor.requests.close = true,
        w.wm.size => editor.arrange(),
        w.wm.set_focus => _ = w.SetFocus(editor.edit.handle),
        w.wm.erase_background => return Form.erase(handle, wparam),
        w.wm.command => editor.onCommand(wparam, lparam),
        w.wm.notify => {
            const notification: *const w.Notification = @ptrFromInt(@as(usize, @bitCast(lparam)));
            if (notification.code == RichEdit.key_pressed) return editor.key(@ptrCast(@alignCast(notification)));
        },
        else => return w.DefWindowProcW(handle, id, wparam, lparam),
    }
    return 0;
}

fn onCommand(editor: *Editor, wparam: usize, lparam: isize) void {
    const from: w.Handle = @ptrFromInt(@as(usize, @bitCast(lparam)));
    const notification = wparam >> 16 & 0xffff;
    if (from != null and from == editor.edit.handle) {
        if (notification != RichEdit.changed) return;
        editor.changed = !editor.fixed;
        editor.stale = true;
        editor.until_check = check_after;
        return;
    }
    switch (wparam & 0xffff) {
        id_save => editor.requests.save = true,
        id_close => editor.requests.close = true,
        id_list => if (notification == w.list_box.chosen) editor.goToFlaw(),
        else => {},
    }
}

fn goToFlaw(editor: *Editor) void {
    const index = w.SendMessageW(editor.list, w.list_box.selected, 0, 0);
    // The lines may have moved since the check.
    if (index < 0 or index >= editor.flaws.len or editor.stale) return;
    const flaw = editor.flaws[@intCast(index)];
    const start = editor.starts[flaw.line - 1];
    editor.edit.select(start + flaw.start, start + flaw.end);
}

/// 1 keeps the key from the text. Of the keys with Ctrl the text gets
/// only those that do not change fonts and the like.
fn key(editor: *Editor, it: *const RichEdit.KeyNotification) isize {
    if (it.message != w.wm.key_down or w.GetKeyState(w.key.control) >= 0) return 0;
    // Alt with Ctrl types letters on some keyboards.
    if (w.GetKeyState(w.key.alt) < 0) return 0;
    switch (it.wparam) {
        'S' => editor.requests.save = true,
        'W' => editor.requests.close = true,
        'V' => editor.edit.paste(),
        'A', 'C', 'X', 'Y', 'Z' => return 0,
        'B', 'D'...'R', 'T', 'U', '0'...'9', w.key.first_sign...w.key.last_sign => {},
        else => return 0,
    }
    return 1;
}
