//! Collects the lines and dots of one picture for `Lines.zig`.
const std = @import("std");
const vec = @import("../render/vec.zig");
const Line = @import("shared.zig").Line;

const LineList = @This();

gpa: std.mem.Allocator,
list: std.ArrayList(Line) = .empty,
/// Pixels of the window for one pixel at 100 percent.
scale: f32 = 1,
/// How much the lines added next cover what is under them, 0 to 1.
opacity: f32 = 1,

pub fn deinit(lines: *LineList) void {
    lines.list.deinit(lines.gpa);
}

pub fn clear(lines: *LineList) void {
    lines.list.clearRetainingCapacity();
}

fn three(v: vec.Vec) [3]f32 {
    return .{ @floatCast(v[0]), @floatCast(v[1]), @floatCast(v[2]) };
}

/// `color` is 0xRRGGBB; `half_width` is half the width in pixels at 100 percent.
pub fn line(lines: *LineList, from: vec.Vec, to: vec.Vec, color: u32, half_width: f32) error{OutOfMemory}!void {
    const parts = [3]u8{ @truncate(color >> 16), @truncate(color >> 8), @truncate(color) };
    try lines.list.append(lines.gpa, .{
        .from = three(from),
        .half_width = half_width * lines.scale,
        .to = three(to),
        .color = .{ @as(f32, @floatFromInt(parts[0])) / 255, @as(f32, @floatFromInt(parts[1])) / 255, @as(f32, @floatFromInt(parts[2])) / 255, lines.opacity },
    });
}

pub fn dot(lines: *LineList, at: vec.Vec, color: u32, half_width: f32) error{OutOfMemory}!void {
    try lines.line(at, at, color, half_width);
}
