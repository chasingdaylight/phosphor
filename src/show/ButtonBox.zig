//! The operator button box: 15 programmable buttons on each level, and a 16th
//! that changes the level. A label is three rows of six characters.
const std = @import("std");
const act = @import("Action.zig");

const ButtonBox = @This();

pub const count = 16;
pub const programmable = count - 1;
pub const label_columns = 6;
pub const label_rows = 3;
/// The 16th button steps through at least this many levels.
const least_levels = 4;

pub const Button = struct {
    label: []const u8 = "",
    job: act.Job = .none,

    /// One row of the label; the excess is dropped.
    pub fn row(button: Button, index: usize) []const u8 {
        const start = @min(index * label_columns, button.label.len);
        return button.label[start..@min(start + label_columns, button.label.len)];
    }
};

const Key = struct { level: u8, number: u8 };

/// Counted from 1.
level: u8 = 1,
/// The backlight. Shows expect it to be lit.
on: bool = true,
buttons: std.AutoHashMapUnmanaged(Key, Button) = .empty,

pub fn get(box: *const ButtonBox, number: u8) Button {
    return box.buttons.get(.{ .level = box.level, .number = number }) orelse .{};
}

/// Null if there is no such button to program.
pub fn at(box: *ButtonBox, arena: std.mem.Allocator, level: u8, number: u8) error{OutOfMemory}!?*Button {
    if (level == 0 or number == 0 or number > programmable) return null;
    const slot = try box.buttons.getOrPutValue(arena, .{ .level = level, .number = number }, .{});
    return slot.value_ptr;
}

pub fn clear(box: *ButtonBox, level: u8, number: u8) void {
    _ = box.buttons.remove(.{ .level = level, .number = number });
}

/// The highest level in use, but at least the four of the box.
pub fn levels(box: *const ButtonBox) u8 {
    var highest: u8 = least_levels;
    var keys = box.buttons.keyIterator();
    while (keys.next()) |key| highest = @max(highest, key.level);
    return highest;
}

pub fn nextLevel(box: *ButtonBox) void {
    box.level = if (box.level >= box.levels()) 1 else box.level + 1;
}

pub fn previousLevel(box: *ButtonBox) void {
    box.level = if (box.level <= 1) box.levels() else box.level - 1;
}
