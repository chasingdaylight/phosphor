//! Models and animations in the shared memory: the window puts each there
//! once, and the renderer draws from it. They are known by number and stay
//! until the renderer is restarted.
const std = @import("std");
const Model = @import("../model/Model.zig");
const Shape = @import("../show/Body.zig").Shape;
const SharedMemory = @import("SharedMemory.zig");

const Shapes = @This();

/// Backs a part of the store with memory; false if there is none.
pub const CommitFn = *const fn (part: []u8) bool;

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
space: SharedMemory,
/// Null for the side that only reads.
commit: ?CommitFn,
numbers: std.AutoHashMapUnmanaged(*const Shape, u32) = .empty,
/// Shapes read from the store, by number.
loaded: std.ArrayList(?*const Shape) = .empty,

pub fn init(gpa: std.mem.Allocator, space: SharedMemory, commit: ?CommitFn) Shapes {
    return .{ .gpa = gpa, .arena = .init(gpa), .space = space, .commit = commit };
}

pub fn deinit(shapes: *Shapes) void {
    shapes.numbers.deinit(shapes.gpa);
    shapes.loaded.deinit(shapes.gpa);
    shapes.arena.deinit();
}

/// Call when the store was emptied.
pub fn clear(shapes: *Shapes) void {
    shapes.numbers.clearRetainingCapacity();
    shapes.loaded.clearRetainingCapacity();
    _ = shapes.arena.reset(.free_all);
}

/// Puts the shape into the store if it is not there yet.
pub fn numberOf(shapes: *Shapes, shape: *const Shape) error{ StoreFull, OutOfMemory }!u32 {
    if (shapes.numbers.get(shape)) |number| return number;
    const header = shapes.space.header;
    const number = header.shapes.raw;
    if (number == shapes.space.table.len) return error.StoreFull;
    const place = try shapes.allocate(Head, 1);
    const frames = try shapes.allocate(Frame, shape.frames.len);
    place.items[0] = .{ .frames = shape.frames.len };
    for (frames.items, shape.frames) |*to, from| {
        const model = from orelse {
            to.* = .{ .records = Frame.none, .count = 0, .frame = 0, .depth_cue = 0, .parametric = false };
            continue;
        };
        const records = try shapes.allocate(Model.Record, model.records.len);
        @memcpy(records.items, model.records);
        to.* = .{ .records = records.at, .count = model.records.len, .frame = @backingInt(model.frame), .depth_cue = model.depth_cue, .parametric = model.parametric };
    }
    try shapes.numbers.put(shapes.gpa, shape, number);
    shapes.space.table[number] = place.at;
    header.shapes.store(number + 1, .release);
    return number;
}

fn allocate(shapes: *Shapes, comptime T: type, count: usize) error{StoreFull}!struct { at: u64, items: []T } {
    const header = shapes.space.header;
    const store = shapes.space.store;
    const place = std.mem.alignForward(u64, header.stored, @alignOf(T));
    const size = std.math.mul(u64, count, @sizeOf(T)) catch return error.StoreFull;
    if (place > store.len or size > store.len - place) return error.StoreFull;
    const end = place + size;
    if (end > header.backed) {
        const wanted = @min(store.len, std.mem.alignForward(u64, end, SharedMemory.page));
        const commit = shapes.commit orelse return error.StoreFull;
        if (!commit(store[@intCast(header.backed)..@intCast(wanted)])) return error.StoreFull;
        header.backed = wanted;
    }
    header.stored = end;
    return .{ .at = place, .items = shapes.sliceAt(T, place, count) catch unreachable };
}

fn sliceAt(shapes: *const Shapes, comptime T: type, place: u64, count: u64) error{BadMessage}![]T {
    const store = shapes.space.store;
    const size = std.math.mul(u64, count, @sizeOf(T)) catch return error.BadMessage;
    if (place % @alignOf(T) != 0 or place > store.len or size > store.len - place) return error.BadMessage;
    const bytes: []align(@alignOf(T)) u8 = @alignCast(store[@intCast(place)..][0..@intCast(size)]);
    return @ptrCast(bytes);
}

/// The shape with that number; its records stay in the store.
pub fn at(shapes: *Shapes, number: u32) error{ BadMessage, OutOfMemory }!*const Shape {
    if (number >= @min(shapes.space.header.shapes.load(.acquire), shapes.space.table.len)) return error.BadMessage;
    if (number < shapes.loaded.items.len) {
        if (shapes.loaded.items[number]) |known| return known;
    } else try shapes.loaded.appendNTimes(shapes.gpa, null, number + 1 - shapes.loaded.items.len);
    const arena = shapes.arena.allocator();
    const place = shapes.space.table[number];
    const head = (try shapes.sliceAt(Head, place, 1))[0];
    const from = try shapes.sliceAt(Frame, std.mem.alignForward(u64, place + @sizeOf(Head), @alignOf(Frame)), head.frames);
    const frames = try arena.alloc(?*const Model, from.len);
    for (frames, from) |*to, it| {
        if (it.records == Frame.none) {
            to.* = null;
            continue;
        }
        const model = try arena.create(Model);
        model.* = .{
            .arena = undefined,
            .records = try shapes.sliceAt(Model.Record, it.records, it.count),
            .parametric = it.parametric,
            .depth_cue = std.math.cast(u2, it.depth_cue) orelse return error.BadMessage,
            .frame = std.enums.fromInt(Model.Frame, it.frame) orelse return error.BadMessage,
        };
        to.* = model;
    }
    const shape = try arena.create(Shape);
    shape.* = .{ .frames = frames };
    shapes.loaded.items[number] = shape;
    try shapes.numbers.put(shapes.gpa, shape, number);
    return shape;
}
