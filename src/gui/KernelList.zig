//! The part of the settings window with the SPICE kernels, in the order
//! they are furnished in, from top to bottom.
const std = @import("std");
const w = @import("win32.zig");
const file_dialog = @import("file_dialog.zig");
const SettingsDialog = @import("SettingsDialog.zig");
const separator = @import("../sky/Kernels.zig").separator;

const KernelList = @This();

/// The buttons beside the list, from top to bottom.
pub const Button = enum { add, change, remove, up, down };
pub const names: std.EnumArray(Button, []const u8) = .init(.{ .add = "Add...", .change = "Change...", .remove = "Remove", .up = "Up", .down = "Down" });
const button_step = 27;
pub const height: i32 = names.values.len * button_step;

const title = w.wide("Choose a SPICE kernel");
const filter = w.wide("SPICE kernels (*.bsp, *.tm)\x00*.bsp;*.tm\x00All files\x00*.*\x00");

box: w.Handle = null,

/// Fills `place` of the dialog: left, top and width.
pub fn open(dialog: *SettingsDialog, arena: std.mem.Allocator, kernels: []const u8, locked: u32, place: [3]i32, id: usize, first_button: usize) error{ OutOfMemory, WindowSystem }!KernelList {
    const left, const top, const width = place;
    const button_width = SettingsDialog.button_width;
    const list: KernelList = .{ .box = try dialog.child(arena, "LISTBOX", "", w.control.list | locked, .{ left, top, width - button_width - 8, height - 4 }, id) };
    var each = std.mem.tokenizeScalar(u8, kernels, separator);
    while (each.next()) |raw| {
        const file = std.mem.trim(u8, raw, " \t");
        if (file.len > 0) list.insert(list.count(), std.unicode.utf8ToUtf16LeAllocZ(arena, file) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            error.InvalidUtf8 => continue,
        });
    }
    _ = w.SendMessageW(list.box, w.list_box.select, 0, 0);
    for (names.values, 0..) |name, i| {
        const down: i32 = @intCast(i * button_step);
        _ = try dialog.child(arena, "BUTTON", name, w.control.tab_stop | locked, .{ left + width - button_width, top + down, button_width, 24 }, first_button + i);
    }
    // Long paths can be scrolled sideways.
    _ = w.SendMessageW(list.box, w.list_box.set_extent, @intCast(dialog.at(1600)), 0);
    return list;
}

/// Does what a button says.
pub fn press(list: KernelList, owner: w.Handle, button: Button) void {
    var room: [w.long_path:0]u16 = undefined;
    const current = list.chosen();
    switch (button) {
        .add => {
            const file = file_dialog.choose(owner, title, filter, &room) orelse return;
            list.insert(if (current) |at| at + 1 else list.count(), file);
        },
        .change => {
            const at = current orelse return;
            const file = file_dialog.choose(owner, title, filter, &room) orelse return;
            list.delete(at);
            list.insert(at, file);
        },
        .remove => {
            const at = current orelse return;
            list.delete(at);
            const left = list.count();
            if (left > 0) _ = w.SendMessageW(list.box, w.list_box.select, @min(at, left - 1), 0);
        },
        .up, .down => {
            const at = current orelse return;
            const to = if (button == .up) std.math.sub(usize, at, 1) catch return else at + 1;
            if (to == list.count()) return;
            const file = list.line(at, &room) orelse return;
            list.delete(at);
            list.insert(to, file);
        },
    }
}

/// The files as the settings keep them.
pub fn text(list: KernelList, arena: std.mem.Allocator) error{OutOfMemory}![]const u8 {
    var made: std.ArrayList(u8) = .empty;
    var room: [w.long_path:0]u16 = undefined;
    for (0..list.count()) |at| {
        const file = std.unicode.utf16LeToUtf8Alloc(arena, list.line(at, &room) orelse continue) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            else => continue,
        };
        if (made.items.len > 0) try made.append(arena, separator);
        try made.appendSlice(arena, file);
    }
    return made.items;
}

fn count(list: KernelList) usize {
    return @intCast(@max(w.SendMessageW(list.box, w.list_box.count, 0, 0), 0));
}

fn chosen(list: KernelList) ?usize {
    return std.math.cast(usize, w.SendMessageW(list.box, w.list_box.selected, 0, 0));
}

/// It is the chosen one then.
fn insert(list: KernelList, at: usize, file: [:0]const u16) void {
    _ = w.SendMessageW(list.box, w.list_box.insert, at, @bitCast(@intFromPtr(file.ptr)));
    _ = w.SendMessageW(list.box, w.list_box.select, at, 0);
}

fn delete(list: KernelList, at: usize) void {
    _ = w.SendMessageW(list.box, w.list_box.delete, at, 0);
}

/// Null if it is too long for `room`.
fn line(list: KernelList, at: usize, room: *[w.long_path:0]u16) ?[:0]const u16 {
    const length = std.math.cast(usize, w.SendMessageW(list.box, w.list_box.length, at, 0)) orelse return null;
    if (length >= room.len) return null;
    _ = w.SendMessageW(list.box, w.list_box.text, at, @bitCast(@intFromPtr(room)));
    room[length] = 0;
    return room[0..length :0];
}
