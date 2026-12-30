//! The lines of models on the dome master, as short straight pieces: the
//! fisheye bends a line, so each is cut. Dots, such as stars, are apart.
const std = @import("std");
const sizes = @import("../constants/dome_master.zig");
const Model = @import("../model/Model.zig");
const mat = @import("../render/mat.zig");
const vec = @import("../render/vec.zig");
const View = @import("../render/View.zig");
const DisplayList = @import("DisplayList.zig");

/// The zenith is 0, 0, the springline is 1 from it, and the front is at
/// 0, 1, which is the bottom of a picture.
pub const Spot = [2]f64;
/// A short straight line.
pub const Piece = [2]Spot;
/// A dot, such as a star, with the brightness that its model gives it.
pub const Dot = struct { at: Spot, brightness: f32 };

/// The dome master, two units wide.
const view = View.init(.{ 0, 0, 1 }, .{ 0, -1, 0 }, 180, 2) catch unreachable;

/// Adds the lines of a model, which `map` takes to the space of the dome.
pub fn ofModel(gpa: std.mem.Allocator, list: *std.ArrayList(Piece), model: *const Model, map: mat.Affine) error{OutOfMemory}!void {
    var pen: ?vec.Vec = null;
    for (model.records) |record| {
        const point = map.apply(record.point.pos);
        switch (record.kind) {
            .dot => {},
            .move => pen = point,
            .draw => {
                if (pen) |from| try stroke(gpa, list, from, point);
                pen = point;
            },
        }
    }
}

/// Adds the lines of all that a display list shows.
pub fn ofList(gpa: std.mem.Allocator, list: *std.ArrayList(Piece), display_list: *const DisplayList) error{OutOfMemory}!void {
    for (display_list.entries.items) |entry| try ofModel(gpa, list, entry.model, entry.map);
}

/// Adds the dots of a model, which `map` takes to the space of the dome.
/// What is below the springline is left out, and so are dots that the model
/// has dimmer than `min_brightness`.
pub fn dotsOfModel(gpa: std.mem.Allocator, list: *std.ArrayList(Dot), model: *const Model, map: mat.Affine, min_brightness: f32) error{OutOfMemory}!void {
    for (model.records) |record| {
        if (record.kind != .dot or record.point.brightness < min_brightness) continue;
        if (spot(map.apply(record.point.pos))) |at| try list.append(gpa, .{ .at = at, .brightness = record.point.brightness });
    }
}

/// Adds the dots of all that a display list shows, as `dotsOfModel` does.
pub fn dotsOfList(gpa: std.mem.Allocator, list: *std.ArrayList(Dot), display_list: *const DisplayList, min_brightness: f32) error{OutOfMemory}!void {
    for (display_list.entries.items) |entry| try dotsOfModel(gpa, list, entry.model, entry.map, min_brightness);
}

/// Adds the pieces of one line. What is below the springline is left out.
fn stroke(gpa: std.mem.Allocator, list: *std.ArrayList(Piece), from: vec.Vec, to: vec.Vec) error{OutOfMemory}!void {
    const near = vec.length(from);
    const far = vec.length(to);
    if (near == 0 or far == 0) return;
    const angle = std.math.acos(std.math.clamp(vec.dot(from, to) / (near * far), -1, 1));
    const count: usize = @intFromFloat(std.math.clamp(@ceil(angle / std.math.degreesToRadians(sizes.piece_degrees)), 1, sizes.max_pieces));
    var last = spot(from);
    for (1..count + 1) |i| {
        const now = spot(vec.lerp(from, to, @as(f64, @floatFromInt(i)) / @as(f64, @floatFromInt(count))));
        if (last != null and now != null) try list.append(gpa, .{ last.?, now.? });
        last = now;
    }
}

/// Null below the springline.
fn spot(point: vec.Vec) ?Spot {
    const projected = view.project(point) orelse return null;
    return if (view.inField(projected)) .{ projected.x - 1, projected.y - 1 } else null;
}
