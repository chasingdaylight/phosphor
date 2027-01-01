//! What the stage shows at one moment, as a flat list: each model with its
//! map to dome space and all that it takes from the bodies it is a member
//! of. The stage is walked once; the painter only draws the entries.
const std = @import("std");
const limits = @import("../constants/limits.zig");
const Model = @import("../model/Model.zig");
const mat = @import("../render/mat.zig");
const Stage = @import("Stage.zig");
const dome_space = @import("dome_space.zig");

const DisplayList = @This();

/// A model to draw. It needs nothing else of the stage.
pub const Entry = struct {
    /// The body that shows the model, and the node of that body.
    body: u32,
    node: u32,
    model: *const Model,
    /// From the space of the model to that of the dome.
    map: mat.Affine,
    /// More than 0, and 1 at full brightness, times the `light` given.
    brightness: f32,
    /// 3 is sharp, 0 the most defocused.
    focus: u8,
    /// Times drawn per refresh, at least 1.
    passes: u8,
    /// 0 to 1: the parameter of a parametric model, or the lit part of a
    /// phased disk.
    u: f32,
    /// How brightness falls with distance; see `render/depth.zig`.
    depth_cue: u2,
};

/// A body on the way to the entries, once for each place it is shown at.
pub const Node = struct {
    body: u32,
    /// The node of the body it is a member of here; null if it is drawn
    /// itself.
    parent: ?u32,
    /// From the space of its shape and members to that of the parent, or to
    /// the frame it is drawn in.
    local: mat.Affine,
    /// From the same space to that of the dome.
    map: mat.Affine,
};

/// Parents come before their members, and the entry of a body before those
/// of its members: the order of drawing.
nodes: std.ArrayList(Node) = .empty,
entries: std.ArrayList(Entry) = .empty,

pub const empty: DisplayList = .{};

pub fn deinit(list: *DisplayList, gpa: std.mem.Allocator) void {
    list.nodes.deinit(gpa);
    list.entries.deinit(gpa);
}

/// Replaces the list by what the stage shows now. `light` is the overall
/// brightness, as `Stage.light` gives it; what it leaves dark gets no entry.
pub fn fill(list: *DisplayList, gpa: std.mem.Allocator, stage: *const Stage, light: f32) error{OutOfMemory}!void {
    list.nodes.clearRetainingCapacity();
    list.entries.clearRetainingCapacity();
    const eye = &stage.bodies.items[Stage.observer];
    const walk: Walk = .{ .list = list, .gpa = gpa, .stage = stage, .light = light };
    for (stage.bodies.items[1..], 1..) |body, index| {
        const frame = body.draw_frame orelse continue;
        try walk.visit(@intCast(index), null, dome_space.frameToDome(eye, frame), .{}, 0);
    }
}

/// From the space of a node to that of `body`, if that body carries the
/// node: it is the body of the node, or has it as a member at any depth.
pub fn within(list: *const DisplayList, node: u32, body: u32) ?mat.Affine {
    const nodes = list.nodes.items;
    var below: [limits.nesting + 1]u32 = undefined;
    var count: usize = 0;
    var at: ?u32 = node;
    while (at) |index| : (at = nodes[index].parent) {
        if (nodes[index].body == body) break;
        below[count] = index;
        count += 1;
    } else return null;
    var map: mat.Affine = .{};
    while (count > 0) {
        count -= 1;
        map = map.after(nodes[below[count]].local);
    }
    return map;
}

/// From the space of a body to that of the dome, as the list has it; if it
/// has the body more than once, the last counts. A body that is not shown is
/// in the space of the stars, and the observer is that space.
pub fn toDome(list: *const DisplayList, stage: *const Stage, body: u32) mat.Affine {
    var i = list.nodes.items.len;
    while (i > 0) {
        i -= 1;
        if (list.nodes.items[i].body == body) return list.nodes.items[i].map;
    }
    const sky = dome_space.skyToDome(&stage.bodies.items[Stage.observer]);
    return if (body == Stage.observer) sky else sky.after(stage.placement(&stage.bodies.items[body]));
}

/// What a member takes from its parent unless it has its own.
const Inherited = struct {
    percent: f64 = 100,
    phase: ?f64 = null,
    focus: u8 = 3,
    sharp: bool = false,
    passes: u8 = 1,
};

const Walk = struct {
    list: *DisplayList,
    gpa: std.mem.Allocator,
    stage: *const Stage,
    light: f32,

    fn visit(walk: Walk, index: u32, parent: ?u32, outer: mat.Affine, from: Inherited, depth: usize) error{OutOfMemory}!void {
        const stage = walk.stage;
        const item = &stage.bodies.items[index];
        var own: Inherited = .{
            .percent = if (item.own_brightness) item.values.get(.brightness)[0] else from.percent,
            .phase = from.phase,
            .focus = item.focus orelse from.focus,
            .sharp = item.sharp orelse from.sharp,
            .passes = item.passes orelse from.passes,
        };
        if (depth > limits.nesting or stage.blinkedOff(item)) return;
        var local = stage.placement(item);
        var map = outer.after(local);
        if (stage.shown(item)) |it| {
            const turn: mat.Affine = .{ .m = it.turn };
            local = local.after(turn);
            map = map.after(turn);
            if (item.rendering == .phased) own.phase = it.lit;
        }
        const node: u32 = @intCast(walk.list.nodes.items.len);
        try walk.list.nodes.append(walk.gpa, .{ .body = index, .parent = parent, .local = local, .map = map });
        const brightness = walk.light * @as(f32, @floatCast(own.percent / 100));
        if (brightness > 0) if (currentModel(item)) |model| try walk.list.entries.append(walk.gpa, .{
            .body = index,
            .node = node,
            .model = model,
            .map = map,
            .brightness = brightness,
            .focus = if (own.sharp) 3 else @min(own.focus, 3),
            .passes = @max(own.passes, 1),
            .u = @floatCast(std.math.clamp(own.phase orelse item.values.get(.parameter)[0], 0, 1)),
            .depth_cue = model.depth_cue,
        });
        for (item.members.items) |member| try walk.visit(member, node, map, own, depth + 1);
    }
};

/// The model of the frame that a body shows now.
fn currentModel(body: *const Stage.Body) ?*const Model {
    const shape = body.shape orelse return null;
    if (shape.frames.len == 0) return null;
    const count: f64 = @floatFromInt(shape.frames.len);
    const at = @min(std.math.lossyCast(usize, @mod(@floor(body.values.get(.frame)[0]), count)), shape.frames.len - 1);
    return shape.frames[at];
}
