//! Models and animations in the shared memory: the window puts each there
//! once, and the renderer draws from it. They are known by number and stay
//! until the renderer is restarted.
const std = @import("std");
const Model = @import("../model/Model.zig");
const Shape = @import("../show/Body.zig").Shape;
const Space = @import("Space.zig");

const Shapes = @This();

/// Backs a part of the store with memory; false if there is none.
pub const Back = *const fn (part: []u8) bool;

/// Comes before the frames in the store.
const Head = extern struct { frames: u64 };

const Frame = extern struct {
    /// Where the records begin; `none` for a missing frame.
    records: u64,
    count: u64,
    frame: u8,
    depth_cue: u8,
    parametric: bool,
    reserved: [5]u8 = @splat(0),

    const none = std.math.maxInt(u64);
};

gpa: std.mem.Allocator,
arena: std.heap.ArenaAllocator,
space: Space,
/// Null for the side that only reads.
back: ?Back,
numbers: std.AutoHashMapUnmanaged(*const Shape, u32) = .empty,
/// Shapes read from the store, by number.
read: std.ArrayList(?*const Shape) = .empty,

pub fn init(gpa: std.mem.Allocator, space: Space, back: ?Back) Shapes {
    return .{ .gpa = gpa, .arena = .init(gpa), .space = space, .back = back };
}

pub fn deinit(shapes: *Shapes) void {
    shapes.numbers.deinit(shapes.gpa);
    shapes.read.deinit(shapes.gpa);
    shapes.arena.deinit();
}

/// Call when the store was emptied.
pub fn forget(shapes: *Shapes) void {
    shapes.numbers.clearRetainingCapacity();
    shapes.read.clearRetainingCapacity();
    _ = shapes.arena.reset(.free_all);
}

/// Puts the shape into the store if it is not there yet.
pub fn numberOf(shapes: *Shapes, shape: *const Shape) error{ StoreFull, OutOfMemory }!u32 {
    if (shapes.numbers.get(shape)) |number| return number;
    const header = shapes.space.header;
    const number = header.shapes.raw;
    if (number == shapes.space.table.len) return error.StoreFull;
    const place = try shapes.room(Head, 1);
    const frames = try shapes.room(Frame, shape.frames.len);
    place.items[0] = .{ .frames = shape.frames.len };
    for (frames.items, shape.frames) |*to, from| {
        const model = from orelse {
            to.* = .{ .records = Frame.none, .count = 0, .frame = 0, .depth_cue = 0, .parametric = false };
            continue;
        };
        const records = try shapes.room(Model.Record, model.records.len);
        @memcpy(records.items, model.records);
        to.* = .{ .records = records.at, .count = model.records.len, .frame = @backingInt(model.frame), .depth_cue = model.depth_cue, .parametric = model.parametric };
    }
    try shapes.numbers.put(shapes.gpa, shape, number);
    shapes.space.table[number] = place.at;
    header.shapes.store(number + 1, .release);
    return number;
}

fn room(shapes: *Shapes, comptime T: type, count: usize) error{StoreFull}!struct { at: u64, items: []T } {
    const header = shapes.space.header;
    const store = shapes.space.store;
    const place = std.mem.alignForward(u64, header.stored, @alignOf(T));
    const size = std.math.mul(u64, count, @sizeOf(T)) catch return error.StoreFull;
    if (place > store.len or size > store.len - place) return error.StoreFull;
    const end = place + size;
    if (end > header.backed) {
        const wanted = @min(store.len, std.mem.alignForward(u64, end, Space.page));
        const back = shapes.back orelse return error.StoreFull;
        if (!back(store[@intCast(header.backed)..@intCast(wanted)])) return error.StoreFull;
        header.backed = wanted;
    }
    header.stored = end;
    return .{ .at = place, .items = shapes.part(T, place, count) catch unreachable };
}

fn part(shapes: *const Shapes, comptime T: type, place: u64, count: u64) error{BadMessage}![]T {
    const store = shapes.space.store;
    const size = std.math.mul(u64, count, @sizeOf(T)) catch return error.BadMessage;
    if (place % @alignOf(T) != 0 or place > store.len or size > store.len - place) return error.BadMessage;
    const bytes: []align(@alignOf(T)) u8 = @alignCast(store[@intCast(place)..][0..@intCast(size)]);
    return @ptrCast(bytes);
}

/// The shape with that number; its records stay in the store.
pub fn at(shapes: *Shapes, number: u32) error{ BadMessage, OutOfMemory }!*const Shape {
    if (number >= @min(shapes.space.header.shapes.load(.acquire), shapes.space.table.len)) return error.BadMessage;
    if (number < shapes.read.items.len) {
        if (shapes.read.items[number]) |known| return known;
    } else try shapes.read.appendNTimes(shapes.gpa, null, number + 1 - shapes.read.items.len);
    const arena = shapes.arena.allocator();
    const place = shapes.space.table[number];
    const head = (try shapes.part(Head, place, 1))[0];
    const from = try shapes.part(Frame, std.mem.alignForward(u64, place + @sizeOf(Head), @alignOf(Frame)), head.frames);
    const frames = try arena.alloc(?*const Model, from.len);
    for (frames, from) |*to, it| {
        if (it.records == Frame.none) {
            to.* = null;
            continue;
        }
        const model = try arena.create(Model);
        model.* = .{
            .arena = undefined,
            .records = try shapes.part(Model.Record, it.records, it.count),
            .parametric = it.parametric,
            .depth_cue = std.math.cast(u2, it.depth_cue) orelse return error.BadMessage,
            .frame = std.enums.fromInt(Model.Frame, it.frame) orelse return error.BadMessage,
        };
        to.* = model;
    }
    const shape = try arena.create(Shape);
    shape.* = .{ .frames = frames };
    shapes.read.items[number] = shape;
    try shapes.numbers.put(shapes.gpa, shape, number);
    return shape;
}
