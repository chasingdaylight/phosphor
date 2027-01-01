//! Copies of shapes from the shared memory, for a window that takes over a
//! renderer: it may empty that memory later.
const std = @import("std");
const Model = @import("../model/Model.zig");
const Shape = @import("../show/Body.zig").Shape;
const Shapes = @import("Shapes.zig");

const ShapeCopies = @This();

shapes: *Shapes,
arena: std.mem.Allocator,
copied: std.AutoHashMapUnmanaged(u32, *const Shape) = .empty,

pub fn at(copies: *ShapeCopies, number: u32) error{ BadMessage, OutOfMemory }!*const Shape {
    if (copies.copied.get(number)) |known| return known;
    const arena = copies.arena;
    const from = try copies.shapes.at(number);
    const frames = try arena.alloc(?*const Model, from.frames.len);
    for (frames, from.frames) |*to, frame| {
        to.* = null;
        const model = try arena.create(Model);
        model.* = (frame orelse continue).*;
        model.records = try arena.dupe(Model.Record, model.records);
        to.* = model;
    }
    const shape = try arena.create(Shape);
    shape.* = .{ .frames = frames };
    try copies.copied.put(arena, number, shape);
    // Already in the store.
    try copies.shapes.numbers.put(copies.shapes.gpa, shape, number);
    return shape;
}
