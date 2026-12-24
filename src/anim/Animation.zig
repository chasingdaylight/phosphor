//! A flip-book animation: models shown in turn. The frames are named
//! model files, or models stored in the animation file itself.
const std = @import("std");
const Model = @import("../model/Model.zig");

const Animation = @This();

pub const Frames = union(enum) {
    /// Model file names, as written (a `.af` adds `.vl` to each).
    names: []const []const u8,
    /// A packed `.af`; a frame without records is empty or repeats
    /// the frame before it.
    models: []const Model,
};

arena: std.heap.ArenaAllocator,
frames: Frames = .{ .names = &.{} },
author: []const u8 = "",
site: []const u8 = "",

pub fn init(gpa: std.mem.Allocator) Animation {
    return .{ .arena = .init(gpa) };
}

pub fn deinit(animation: *Animation) void {
    animation.arena.deinit();
}

pub fn frameCount(animation: *const Animation) usize {
    return switch (animation.frames) {
        .names => |names| names.len,
        .models => |models| models.len,
    };
}
