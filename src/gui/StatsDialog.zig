//! The window that shows how much data there is, where to change it, and how
//! far off it is.
const std = @import("std");
const w = @import("win32").everything;
const NotesDialog = @import("NotesDialog.zig");
const summary = @import("stats/summary.zig");

const StatsDialog = @This();

const layout: NotesDialog.Layout = .{
    .title = w.L("Statistics of the data"),
    .width = 900,
    .index_height = 270,
    .tabs = &.{ 180, 250 },
    .body_tabs = &.{ 150, 210, 270, 330, 400 },
};

/// Holds what it shows, until it is closed.
arena: std.heap.ArenaAllocator,
dialog: NotesDialog = .{},

pub fn init(gpa: std.mem.Allocator) StatsDialog {
    return .{ .arena = .init(gpa) };
}

/// `stats` must not move while it is open.
pub fn open(stats: *StatsDialog, owner: ?w.HWND, scale: f64, current: *const summary.CurrentData) error{OutOfMemory}!void {
    if (stats.dialog.form.handle != null) return;
    _ = stats.arena.reset(.free_all);
    const arena = stats.arena.allocator();
    const content = try summary.of(arena, current);
    stats.dialog.open(arena, owner, scale, layout, .{ .index = content.index, .links = content.links, .notes = content.notes }) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.WindowSystem => {},
    };
}

pub fn update(stats: *StatsDialog) error{OutOfMemory}!void {
    _ = try stats.dialog.update(stats.arena.allocator());
}

pub fn deinit(stats: *StatsDialog) void {
    stats.dialog.close();
    stats.arena.deinit();
}
