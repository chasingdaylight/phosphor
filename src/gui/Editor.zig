//! A window to edit one show, include, model, or animation file, with syntax
//! colors and a list of flaws. The show goes on meanwhile.
const std = @import("std");
const w = @import("win32").everything;
const extra = @import("win32/extra.zig");
const font_files = @import("win32/fonts.zig");
const dark = @import("win32/dark.zig");
const show_window = @import("win32/show.zig");
const user_data = @import("win32/user_data.zig");
const theme = @import("theme.zig");
const Document = @import("Document.zig");
const Form = @import("Form.zig");
const RichEdit = @import("richedit.zig");
const check = @import("../show/check.zig");
const highlight = @import("../show/highlight.zig");
const Player = @import("../show/Player.zig");

const Editor = @This();

/// Seconds without a change before the file is checked.
const check_after = 0.4;
/// Most flaws listed at once.
const max_listed = 500;
const id_list = 10;
const id_save = 20;
const id_close = 21;
const id_drop = 30;
const list_rows = 6;
/// Of a message of one line, at 100 percent.
const list_row_height = 18;

gpa: std.mem.Allocator,
io: std.Io,
/// For what stays the same while it is open.
arena: std.heap.ArenaAllocator,
/// For the present text and its flaws.
text_arena: std.heap.ArenaAllocator,
document: Document,
language: highlight.Language,
/// Read-only: the file holds something that saving would lose.
read_only: bool = false,
handle: ?w.HWND = null,
edit: RichEdit = .{},
list: ?w.HWND = null,
status: ?w.HWND = null,
/// Above the list, while it has problems: what the list is.
list_heading: ?w.HWND = null,
fonts: [2]?w.HFONT = .{ null, null },
scale: f64 = 1,
/// One byte per character, a line feed after each line.
text: []const u8 = "",
flaws: []const check.Flaw = &.{},
/// Where each line of `text` starts.
starts: []const usize = &.{0},
/// Differs from the file.
changed: bool = false,
/// `text` differs from the window.
needs_reread: bool = false,
/// Seconds until the check; null once done.
until_check: ?f64 = null,
/// The lines last colored.
colored_lines: ?[2]usize = null,
/// The next save overwrites a file that changed.
overwrite_next: bool = false,
/// Requests since the last step.
requests: struct { save: bool = false, close: bool = false } = .{},
question: Form = .{ .on_button = onButton },
/// The window can be closed.
should_close: bool = false,

/// Close it with `deinit`. `owner` gives the scale and place.
pub fn open(gpa: std.mem.Allocator, io: std.Io, file: []const u8, owner: ?w.HWND, scale: f64) (Document.Error || error{WindowSystem})!*Editor {
    const editor = try gpa.create(Editor);
    errdefer gpa.destroy(editor);
    editor.* = .{ .gpa = gpa, .io = io, .arena = .init(gpa), .text_arena = .init(gpa), .document = undefined, .language = .of(file), .scale = scale };
    errdefer editor.arena.deinit();
    errdefer editor.text_arena.deinit();
    const arena = editor.arena.allocator();
    editor.document = try .open(arena, io, file);
    const display_text = try editor.document.editorText();
    try editor.makeWindow(owner);
    errdefer editor.destroyWindow();
    editor.edit = try .open(editor.handle, editor.fonts[0], .{ .recolored = true });
    editor.edit.setText(display_text);
    const read_back = try editor.edit.getText(gpa);
    defer gpa.free(read_back);
    if (!std.mem.eql(u16, read_back, display_text)) {
        editor.edit.close();
        editor.edit = try .open(editor.handle, editor.fonts[0], .{ .read_only = true, .recolored = true });
        editor.edit.setText(display_text);
        editor.read_only = true;
    }
    editor.needs_reread = true;
    editor.until_check = 0;
    editor.arrange();
    try editor.showTitle();
    show_window.normal(editor.handle);
    editor.edit.select(0, 0);
    editor.edit.enableEvents(true);
    editor.setStatus(if (editor.read_only)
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
    editor.text_arena.deinit();
    editor.arena.deinit();
    editor.gpa.destroy(editor);
}

fn scaled(editor: *const Editor, length: i32) i32 {
    return @intFromFloat(@round(@as(f64, @floatFromInt(length)) * editor.scale));
}

fn makeWindow(editor: *Editor, owner: ?w.HWND) error{WindowSystem}!void {
    const instance = w.GetModuleHandleA(null);
    _ = extra.register(u16, class_name, procedure, null);
    var owner_rect: w.RECT = std.mem.zeroes(w.RECT);
    _ = w.GetWindowRect(owner, &owner_rect);
    const bar = w.CreateMenu();
    const menu = w.CreatePopupMenu();
    _ = w.AppendMenuA(menu, .{}, id_save, "&Save\tCtrl+S");
    _ = w.AppendMenuA(menu, .{}, id_close, "&Close\tCtrl+W");
    _ = w.AppendMenuA(bar, w.MF_POPUP, @intFromPtr(menu), "&File");
    editor.handle = w.CreateWindowExW(.{}, class_name, w.L(""), extra.main_window, owner_rect.left + editor.scaled(120), owner_rect.top + editor.scaled(90), editor.scaled(900), editor.scaled(640), null, bar, instance, null) orelse return error.WindowSystem;
    dark.window(editor.handle);
    user_data.set(editor.handle, editor);
    editor.fonts = .{
        extra.newFont(editor.scaled(14), font_files.mono, w.FW_NORMAL),
        extra.newFont(editor.scaled(12), font_files.sans, w.FW_NORMAL),
    };
    editor.status = w.CreateWindowExW(.{}, w.L("STATIC"), w.L(""), @bitCast(extra.style.visible_child), 0, 0, 0, 0, editor.handle, null, instance, null);
    editor.list_heading = w.CreateWindowExW(.{}, w.L("STATIC"), w.L(""), @bitCast(extra.style.visible_child), 0, 0, 0, 0, editor.handle, null, instance, null);
    const owner_draw: u32 = if (dark.drawsRows()) extra.style.owner_drawn_list else 0;
    editor.list = w.CreateWindowExW(.{}, w.L("LISTBOX"), w.L(""), @bitCast(extra.style.visible_child | extra.style.list | owner_draw), 0, 0, 0, 0, editor.handle, @ptrFromInt(id_list), instance, null);
    for ([_]?w.HWND{ editor.status, editor.list_heading, editor.list }) |it| {
        dark.control(it, .other);
        _ = w.SendMessageW(it, w.WM_SETFONT, @intFromPtr(editor.fonts[1]), 0);
    }
}

fn destroyWindow(editor: *Editor) void {
    if (editor.handle) |handle| {
        user_data.clear(handle);
        _ = w.DestroyWindow(handle);
    }
    editor.handle = null;
    for (editor.fonts) |font| if (font != null) {
        _ = w.DeleteObject(font);
    };
}

fn arrange(editor: *Editor) void {
    var client: w.RECT = std.mem.zeroes(w.RECT);
    if (w.GetClientRect(editor.handle, &client) == 0) return;
    const line = editor.scaled(22);
    const heading_height = if (editor.flaws.len > 0) line else 0;
    const list_height = if (editor.flaws.len > 0) @min(list_rows * line, @divTrunc(client.bottom, 3)) else 0;
    const gap = editor.scaled(8);
    const text_height = @max(0, client.bottom - line - heading_height - list_height);
    _ = w.MoveWindow(editor.edit.handle, gap, 0, @max(0, client.right - gap), text_height, 1);
    _ = w.MoveWindow(editor.status, gap, text_height + editor.scaled(3), @max(0, client.right - gap), line - editor.scaled(3), 1);
    _ = w.MoveWindow(editor.list_heading, gap, text_height + line + editor.scaled(3), @max(0, client.right - gap), @max(0, heading_height - editor.scaled(3)), 1);
    _ = w.MoveWindow(editor.list, gap, text_height + line + heading_height, @max(0, client.right - gap), list_height, 1);
    // A long message wraps.
    if (dark.drawsRows()) dark.fitListRows(editor.list, editor.scaled(list_row_height));
    editor.colored_lines = null;
}

fn showTitle(editor: *Editor) error{OutOfMemory}!void {
    const arena = editor.text_arena.allocator();
    const name = std.Io.Dir.path.basename(editor.document.file);
    const title = try arena.print("{s}{s} - {s}", .{ if (editor.changed) "*" else "", name, std.Io.Dir.path.dirname(editor.document.file) orelse "." });
    _ = w.SetWindowTextW(editor.handle, try Form.wideOf(arena, title));
}

fn setStatus(editor: *const Editor, text: [*:0]const u8) void {
    _ = w.SetWindowTextA(editor.status, text);
}

pub fn raise(editor: *const Editor) void {
    _ = w.ShowWindow(editor.handle, w.SW_RESTORE);
    _ = w.SetForegroundWindow(editor.handle);
}

/// Closes, or first asks about unsaved changes.
pub fn requestClose(editor: *Editor) error{OutOfMemory}!void {
    if (!editor.changed) {
        editor.should_close = true;
        return;
    }
    if (editor.question.handle != null) return;
    editor.raise();
    editor.askToSave() catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.WindowSystem => editor.setStatus("Save it first with Ctrl+S."),
    };
}

fn askToSave(editor: *Editor) error{ OutOfMemory, WindowSystem }!void {
    const arena = editor.text_arena.allocator();
    const form = &editor.question;
    try form.open(editor.handle, editor.scale, w.L("Not saved"), .{ .width = 380, .height = 96 });
    errdefer form.close();
    const question_text = try arena.print("Save the changes to {s}?", .{std.Io.Dir.path.basename(editor.document.file)});
    _ = try form.child(arena, "STATIC", question_text, 0, .{ 14, 14, 352, 24 }, 0);
    const wide = Form.button_width + 14;
    _ = try form.child(arena, "BUTTON", "Do not save", extra.style.tab_stop, .{ 14, 54, wide, Form.box_height + 4 }, id_drop);
    const first = try form.addOkCancel(arena, 366, 54, "Save");
    form.show(first);
}

fn onButton(form: *Form, button: usize) void {
    const editor: *Editor = @fieldParentPtr("question", form);
    if (button == id_drop) editor.should_close = true;
}

/// Handles the requests and updates colors and flaws. True if the file was
/// saved.
pub fn step(editor: *Editor, player: *Player, seconds: f64) error{OutOfMemory}!bool {
    const requests = editor.requests;
    editor.requests = .{};
    var saved = false;
    if (requests.save) saved = try editor.save();
    if (requests.close) try editor.requestClose();
    const answer = editor.question.answer;
    editor.question.answer = .none;
    if (answer != .none) {
        editor.question.close();
        if (answer == .ok) {
            saved = try editor.save();
            editor.should_close = saved;
        }
    }
    if (editor.should_close) return saved;
    if (editor.needs_reread) try editor.refresh();
    if (editor.until_check) |left| {
        editor.until_check = left - seconds;
        if (left <= seconds) {
            editor.until_check = null;
            try editor.checkFlaws(player);
        }
    }
    const visible_lines = editor.edit.visible();
    if (editor.colored_lines == null or !std.mem.eql(usize, &editor.colored_lines.?, &visible_lines)) try editor.colorLines(visible_lines);
    return saved;
}

/// Reads the text back from the window.
fn refresh(editor: *Editor) error{OutOfMemory}!void {
    const wide = try editor.edit.getText(editor.gpa);
    defer editor.gpa.free(wide);
    _ = editor.text_arena.reset(.retain_capacity);
    const arena = editor.text_arena.allocator();
    // They were in the memory just freed.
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
    editor.needs_reread = false;
    editor.colored_lines = null;
    try editor.showTitle();
}

fn lineOf(editor: *const Editor, index: usize) []const u8 {
    const start = editor.starts[index];
    const end = if (index + 1 < editor.starts.len) editor.starts[index + 1] - 1 else editor.text.len;
    return editor.text[start..end];
}

fn checkFlaws(editor: *Editor, player: *Player) error{OutOfMemory}!void {
    if (editor.language != .show) return;
    const arena = editor.text_arena.allocator();
    const is_include = std.ascii.endsWithIgnoreCase(editor.document.file, ".inc");
    editor.flaws = try check.check(arena, editor.text, if (is_include) null else player.known());
    _ = w.SendMessageW(editor.list, w.LB_RESETCONTENT, 0, 0);
    for (editor.flaws[0..@min(editor.flaws.len, max_listed)]) |flaw| {
        const entry = try arena.print("line {d}: {s}{s}", .{ flaw.line, flaw.message, if (flaw.refused) "" else "  (only the Digistar refuses it)" });
        const wide = try Form.wideOf(arena, entry);
        _ = w.SendMessageW(editor.list, w.LB_ADDSTRING, 0, @bitCast(@intFromPtr(wide.ptr)));
    }
    const heading = try arena.print("Problems: {d}. Click one to go to its line.", .{editor.flaws.len});
    _ = w.SetWindowTextW(editor.list_heading, try Form.wideOf(arena, heading));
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

fn colorLines(editor: *Editor, visible_lines: [2]usize) error{OutOfMemory}!void {
    var scratch: std.heap.ArenaAllocator = .init(editor.gpa);
    defer scratch.deinit();
    const last = @min(visible_lines[1] + 1, editor.starts.len);
    if (visible_lines[0] >= last) return;
    editor.edit.beginColors();
    defer editor.edit.endColors();
    const end = if (last < editor.starts.len) editor.starts[last] else editor.text.len;
    editor.edit.color(editor.starts[visible_lines[0]], end, theme.text, false);
    for (visible_lines[0]..last) |index| {
        const start = editor.starts[index];
        for (try highlight.line(scratch.allocator(), editor.language, editor.lineOf(index))) |span| {
            if (span.kind == .plain or span.kind == .name) continue;
            editor.edit.color(start + span.start, start + span.end, colorOf(span.kind), span.kind == .wrong);
        }
    }
    for (editor.flaws) |flaw| {
        if (flaw.line <= visible_lines[0] or flaw.line > last) continue;
        const start = editor.starts[flaw.line - 1];
        editor.edit.color(start + flaw.start, start + flaw.end, theme.problem, true);
    }
    editor.colored_lines = visible_lines;
}

fn save(editor: *Editor) error{OutOfMemory}!bool {
    if (editor.read_only) return false;
    const text = try editor.edit.getText(editor.gpa);
    defer editor.gpa.free(text);
    const arena = editor.text_arena.allocator();
    switch (try editor.document.save(editor.io, text, editor.overwrite_next)) {
        .done => {
            editor.changed = false;
            editor.overwrite_next = false;
            editor.setStatus("Saved.");
            try editor.showTitle();
            return true;
        },
        .differs => {
            editor.overwrite_next = true;
            editor.setStatus("Another program has changed the file. Save again to write over it.");
        },
        .foreign => |line| editor.setStatus(try arena.printSentinel("Not saved: line {d} has a character that these files cannot hold.", .{line}, 0)),
        .failed => |err| editor.setStatus(try arena.printSentinel("Not saved: {t}", .{err}, 0)),
    }
    return false;
}

const class_name = w.L("phosphor-editor");

fn procedure(handle: w.HWND, id: u32, wparam: usize, lparam: isize) callconv(.winapi) isize {
    const editor = user_data.of(Editor, handle) orelse return w.DefWindowProcW(handle, id, wparam, lparam);
    if (dark.handleMessage(handle, id, wparam, lparam)) |result| return result;
    switch (id) {
        w.WM_CLOSE => editor.requests.close = true,
        w.WM_SIZE => editor.arrange(),
        w.WM_SETFOCUS => _ = w.SetFocus(editor.edit.handle),
        w.WM_ERASEBKGND => return Form.erase(handle, wparam),
        w.WM_COMMAND => editor.onCommand(wparam, lparam),
        w.WM_NOTIFY => {
            const notification: *const w.NMHDR = @ptrFromInt(@as(usize, @bitCast(lparam)));
            if (notification.code == w.EN_MSGFILTER) return editor.key(@ptrCast(@alignCast(notification)));
        },
        else => return w.DefWindowProcW(handle, id, wparam, lparam),
    }
    return 0;
}

fn onCommand(editor: *Editor, wparam: usize, lparam: isize) void {
    const from: ?w.HWND = @ptrFromInt(@as(usize, @bitCast(lparam)));
    const notification = wparam >> 16 & 0xffff;
    if (from != null and from == editor.edit.handle) {
        if (notification != w.EN_CHANGE) return;
        editor.changed = !editor.read_only;
        editor.needs_reread = true;
        editor.until_check = check_after;
        return;
    }
    switch (wparam & 0xffff) {
        id_save => editor.requests.save = true,
        id_close => editor.requests.close = true,
        id_list => if (notification == w.LBN_SELCHANGE) editor.goToFlaw(),
        else => {},
    }
}

fn goToFlaw(editor: *Editor) void {
    const index = w.SendMessageW(editor.list, w.LB_GETCURSEL, 0, 0);
    // The lines may have moved since the check.
    if (index < 0 or index >= editor.flaws.len or editor.needs_reread) return;
    const flaw = editor.flaws[@intCast(index)];
    const start = editor.starts[flaw.line - 1];
    editor.edit.select(start + flaw.start, start + flaw.end);
}

/// Returns 1 to keep the key from the text control, as for Ctrl keys that
/// change fonts and the like.
fn key(editor: *Editor, it: *const w.MSGFILTER) isize {
    if (it.msg != w.WM_KEYDOWN or w.GetKeyState(@backingInt(w.VK_CONTROL)) >= 0) return 0;
    // Ctrl+Alt types letters on some keyboards.
    if (w.GetKeyState(@backingInt(w.VK_MENU)) < 0) return 0;
    switch (it.wParam) {
        'S' => editor.requests.save = true,
        'W' => editor.requests.close = true,
        'V' => editor.edit.paste(),
        'A', 'C', 'X', 'Y', 'Z' => return 0,
        'B', 'D'...'R', 'T', 'U', '0'...'9', @backingInt(w.VK_OEM_1)...@backingInt(w.VK_OEM_102) => {},
        else => return 0,
    }
    return 1;
}
