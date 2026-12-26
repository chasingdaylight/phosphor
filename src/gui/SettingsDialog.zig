//! The window for the site's settings. It does not stop the show: the
//! main window goes on drawing, but takes no input until it is closed.
const std = @import("std");
const w = @import("win32.zig");
const folder_dialog = @import("folder_dialog.zig");
const Alias = @import("../show/Library.zig").Alias;
const Settings = @import("../site/Settings.zig");
const Site = @import("../site/Site.zig");

const SettingsDialog = @This();

const Field = Settings.Field;

/// What the operator did since the last look.
pub const Answer = enum { none, ok, cancel };

const id_ok = 1;
const id_cancel = 2;
const id_field = 100;
const id_browse = 200;
const max_text = 4096;

const rows = [_]struct { field: Field, label: []const u8, browse: bool = false }{
    .{ .field = .site, .label = "Site name" },
    .{ .field = .latitude, .label = "Latitude (dd:mm:ss, south is negative)" },
    .{ .field = .longitude, .label = "Longitude (dd:mm:ss, west is negative)" },
    .{ .field = .dsuser, .label = "User files (dsuser); if empty, " ++ Site.usual_dsuser, .browse = true },
    .{ .field = .ad, .label = "Object library (ad:); if empty, " ++ Site.usual_ad ++ " there", .browse = true },
};

// Sizes at 100 percent.
const width = 640;
const margin = 14;
const label_width = 270;
const line_height = 32;
const box_height = 24;
const button_width = 86;
const alias_height = 84;

handle: w.Handle = null,
owner: w.Handle = null,
font: w.Handle = null,
scale: f64 = 1,
boxes: std.EnumArray(Field, w.Handle) = .initFill(null),
aliases: w.Handle = null,
words: w.Handle = null,
answer: Answer = .none,

/// `dialog` must not move while it is open.
pub fn open(dialog: *SettingsDialog, arena: std.mem.Allocator, owner: w.Handle, scale: f64, settings: *const Settings, site: *const Site) error{ OutOfMemory, WindowSystem }!void {
    if (dialog.handle != null) return;
    dialog.* = .{ .owner = owner, .scale = scale };
    w.InitCommonControls();
    const instance = w.GetModuleHandleA(null);
    // Registering it again fails and does no harm.
    _ = w.RegisterClassExW(&.{
        .procedure = procedure,
        .instance = instance,
        .cursor = w.LoadCursorA(null, w.arrow),
        .background = w.dialog_background,
        .name = class_name,
    });
    const height = 2 * margin + rows.len * line_height + alias_height + 3 * line_height;
    var frame: w.Rect = .{ .right = dialog.at(width), .bottom = dialog.at(height) };
    _ = w.AdjustWindowRectEx(&frame, style, 0, 0);
    var over: w.Rect = .{};
    _ = w.GetWindowRect(owner, &over);
    const wide = frame.right - frame.left;
    const high = frame.bottom - frame.top;
    const x = @divTrunc(over.left + over.right - wide, 2);
    const y = @divTrunc(over.top + over.bottom - high, 2);
    dialog.handle = w.CreateWindowExW(0, class_name, w.wide("Settings"), style, x, y, wide, high, owner, null, instance, null) orelse return error.WindowSystem;
    errdefer dialog.close();
    _ = w.SetWindowLongPtrA(dialog.handle, w.user_data, @bitCast(@intFromPtr(dialog)));
    dialog.font = w.CreateFontA(-dialog.at(12), 0, 0, 0, 400, 0, 0, 0, 1, 0, 0, 5, 0, "Segoe UI");

    var top: i32 = margin;
    for (rows) |row| {
        const field_id: usize = @backingInt(row.field);
        const taken: i32 = if (row.browse) button_width + 8 else 0;
        const room = width - 2 * margin - label_width - taken;
        _ = try dialog.child(arena, "STATIC", row.label, 0, .{ margin, top + 3, label_width, box_height }, 0);
        // What the command line or the environment decides is only shown.
        const fixed = site.fixed.contains(row.field);
        const locked: u32 = if (fixed) w.control.disabled else 0;
        const text = if (fixed) site.values.get(row.field) else settings.get(row.field.variable()) orelse "";
        dialog.boxes.set(row.field, try dialog.child(arena, "EDIT", text, w.control.edit | locked, .{ margin + label_width, top, room, box_height }, id_field + field_id));
        if (row.browse) _ = try dialog.child(arena, "BUTTON", "Browse...", w.control.tab_stop | locked, .{ width - margin - button_width, top, button_width, box_height }, id_browse + field_id);
        top += line_height;
    }
    _ = try dialog.child(arena, "STATIC", "Folder aliases, one to a line:\nobj /dsuser/shows/objects\nmakes obj: a name for that folder.", 0, .{ margin, top + 3, label_width, alias_height }, 0);
    var list: std.Io.Writer.Allocating = .init(arena);
    for (try settings.aliases(arena)) |alias| list.writer.print("{s} {s}\r\n", .{ alias.name, alias.folder }) catch return error.OutOfMemory;
    dialog.aliases = try dialog.child(arena, "EDIT", list.written(), w.control.edit | w.control.many_lines, .{ margin + label_width, top, width - 2 * margin - label_width, alias_height }, id_field + 50);
    top += alias_height + 10;
    const note = if (site.fixed.count() > 0) "What is gray is set by the command line or the environment for this run." else "";
    dialog.words = try dialog.child(arena, "STATIC", note, 0, .{ margin, top, width - 2 * margin, box_height }, 0);
    top += line_height;
    const last = width - margin - button_width;
    _ = try dialog.child(arena, "BUTTON", "OK", w.control.tab_stop | w.control.default_button, .{ last - button_width - 8, top, button_width, box_height + 4 }, id_ok);
    _ = try dialog.child(arena, "BUTTON", "Cancel", w.control.tab_stop, .{ last, top, button_width, box_height + 4 }, id_cancel);
    _ = w.EnableWindow(owner, 0);
    _ = w.ShowWindow(dialog.handle, w.show_normal);
    _ = w.SetFocus(dialog.boxes.get(.site));
}

/// Gives the input back to the main window.
pub fn close(dialog: *SettingsDialog) void {
    const handle = dialog.handle orelse return;
    // First, or the system activates another program's window.
    _ = w.EnableWindow(dialog.owner, 1);
    _ = w.SetWindowLongPtrA(handle, w.user_data, 0);
    _ = w.DestroyWindow(handle);
    if (dialog.font != null) _ = w.DeleteObject(dialog.font);
    dialog.* = .{};
}

/// Puts what was entered into `settings`. False, with a word to the
/// operator, if something cannot be right; nothing is changed then.
pub fn take(dialog: *SettingsDialog, arena: std.mem.Allocator, io: std.Io, settings: *Settings) error{OutOfMemory}!bool {
    var values: std.EnumArray(Field, ?[]const u8) = .initFill(null);
    for (rows) |row| {
        const box = dialog.boxes.get(row.field);
        if (w.IsWindowEnabled(box) == 0) continue;
        const text = try textOf(arena, box);
        values.set(row.field, text);
        if (text.len == 0) continue;
        switch (row.field) {
            .site => {},
            .latitude, .longitude => if (Site.readPlace(row.field, text) == null) return dialog.refuse(box, "That is not a latitude or longitude; write 40:46:00 or -111.88."),
            .dsuser, .ad => {
                var folder = std.Io.Dir.cwd().openDir(io, text, .{}) catch return dialog.refuse(box, "There is no such folder.");
                folder.close(io);
            },
        }
    }
    var list: std.ArrayList(Alias) = .empty;
    var lines = std.mem.tokenizeAny(u8, try textOf(arena, dialog.aliases), "\r\n");
    while (lines.next()) |line| {
        const words = std.mem.trim(u8, line, " \t");
        if (words.len == 0) continue;
        const gap = std.mem.findAny(u8, words, " \t") orelse words.len;
        const alias: Alias = .{ .name = words[0..gap], .folder = std.mem.trim(u8, words[gap..], " \t") };
        if (!Settings.isAlias(alias.name, alias.folder)) return dialog.refuse(dialog.aliases, "An alias is a name and a whole path, such as obj /dsuser/shows/objects.");
        try list.append(arena, alias);
    }
    for (rows) |row| if (values.get(row.field)) |text| try settings.set(row.field.variable(), text);
    try settings.setAliases(list.items);
    return true;
}

pub fn tell(dialog: *SettingsDialog, words: [*:0]const u8) void {
    _ = w.SetWindowTextA(dialog.words, words);
}

fn refuse(dialog: *SettingsDialog, box: w.Handle, words: [*:0]const u8) bool {
    dialog.tell(words);
    _ = w.SetFocus(box);
    return false;
}

fn at(dialog: *const SettingsDialog, length: i32) i32 {
    return @intFromFloat(@round(@as(f64, @floatFromInt(length)) * dialog.scale));
}

fn child(dialog: *SettingsDialog, arena: std.mem.Allocator, comptime class: []const u8, text: []const u8, more: u32, box: [4]i32, id: usize) error{ OutOfMemory, WindowSystem }!w.Handle {
    const words = std.unicode.utf8ToUtf16LeAllocZ(arena, text) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.InvalidUtf8 => w.wide(""),
    };
    const extended: u32 = if (comptime std.mem.eql(u8, class, "EDIT")) w.control.sunken else 0;
    const made = w.CreateWindowExW(extended, w.wide(class), words, w.control.visible_child | more, dialog.at(box[0]), dialog.at(box[1]), dialog.at(box[2]), dialog.at(box[3]), dialog.handle, @ptrFromInt(id), w.GetModuleHandleA(null), null) orelse return error.WindowSystem;
    _ = w.SendMessageW(made, w.wm.set_font, @intFromPtr(dialog.font), 0);
    return made;
}

fn textOf(arena: std.mem.Allocator, box: w.Handle) error{OutOfMemory}![]const u8 {
    var buffer: [max_text]u16 = undefined;
    const count: usize = @intCast(@max(w.GetWindowTextW(box, &buffer, buffer.len), 0));
    const text = std.unicode.utf16LeToUtf8Alloc(arena, buffer[0..count]) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return "",
    };
    return std.mem.trim(u8, text, " \t");
}

const class_name = w.wide("phosphor-settings");
const style = w.caption | w.system_menu | w.popup | w.clip_children;

fn procedure(handle: w.Handle, id: u32, wparam: usize, lparam: isize) callconv(.winapi) isize {
    const address: usize = @bitCast(w.GetWindowLongPtrA(handle, w.user_data));
    if (address == 0) return w.DefWindowProcW(handle, id, wparam, lparam);
    const dialog: *SettingsDialog = @ptrFromInt(address);
    switch (id) {
        w.wm.close => dialog.answer = .cancel,
        w.wm.command => switch (wparam & 0xffff) {
            id_ok => dialog.answer = .ok,
            id_cancel => dialog.answer = .cancel,
            id_browse...id_browse + rows.len - 1 => |button| {
                const field: Field = @fromBackingInt(@intCast(button - id_browse));
                folder_dialog.choose(handle, dialog.boxes.get(field));
            },
            else => {},
        },
        else => return w.DefWindowProcW(handle, id, wparam, lparam),
    }
    return 0;
}
