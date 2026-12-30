//! The renderer copy of the stage. It repeats what the window did, at the
//! same show times but a moment later, and by its own clock: when nothing
//! comes, moving things keep moving.
const std = @import("std");
const constants = @import("../constants/link.zig");
const Tick = @import("message.zig").Tick;
const Timed = @import("../show/change.zig").Timed;
const Shapes = @import("Shapes.zig");
const Stage = @import("../show/Stage.zig");
const state = @import("state.zig");
const wire = @import("wire.zig");

const Follower = @This();

/// A stage and all its memory.
const Held = struct { arena: std.heap.ArenaAllocator, stage: Stage };

const Due = struct { time: f64, what: union(enum) { change: Stage.Change, state: *Held } };

gpa: std.mem.Allocator,
shapes: *Shapes,
held: *Held,
queue: std.ArrayList(Due) = .empty,
/// How many queue entries are done.
done: usize = 0,
/// What the queued changes refer to.
words: std.heap.ArenaAllocator,
/// A ring of the last ticks, the newest at `tick_count - 1`.
ticks: [constants.tick_capacity]Tick = undefined,
tick_count: usize = 0,
/// When `advance` was last called.
clock: ?i64 = null,
/// Something came too late, and no stage has come since.
late: bool = false,

pub fn init(gpa: std.mem.Allocator, shapes: *Shapes) error{OutOfMemory}!Follower {
    const held = try newHeld(gpa);
    errdefer drop(gpa, held);
    held.stage = try .init(held.arena.allocator());
    return .{ .gpa = gpa, .shapes = shapes, .held = held, .words = .init(gpa) };
}

pub fn deinit(follower: *Follower) void {
    for (follower.queue.items[follower.done..]) |due| if (due.what == .state) drop(follower.gpa, due.what.state);
    follower.queue.deinit(follower.gpa);
    follower.words.deinit();
    drop(follower.gpa, follower.held);
}

fn newHeld(gpa: std.mem.Allocator) error{OutOfMemory}!*Held {
    const held = try gpa.create(Held);
    held.arena = .init(gpa);
    return held;
}

fn drop(gpa: std.mem.Allocator, held: *Held) void {
    held.arena.deinit();
    gpa.destroy(held);
}

pub fn stageNow(follower: *const Follower) *const Stage {
    return &follower.held.stage;
}

pub fn takeChange(follower: *Follower, reader: *wire.Reader) wire.Error!void {
    if (follower.done == follower.queue.items.len) {
        follower.queue.clearRetainingCapacity();
        follower.done = 0;
        _ = follower.words.reset(.retain_capacity);
    }
    reader.arena = follower.words.allocator();
    const it = try reader.get(Timed, follower.shapes);
    try follower.queue.append(follower.gpa, .{ .time = it.time, .what = .{ .change = it.change } });
}

pub fn takeState(follower: *Follower, reader: *wire.Reader) wire.Error!void {
    const held = try newHeld(follower.gpa);
    errdefer drop(follower.gpa, held);
    reader.arena = held.arena.allocator();
    held.stage = try state.read(reader, follower.shapes);
    try follower.queue.append(follower.gpa, .{ .time = held.stage.now, .what = .{ .state = held } });
}

pub fn takeTick(follower: *Follower, tick: Tick) void {
    follower.ticks[follower.tick_count % constants.tick_capacity] = tick;
    follower.tick_count += 1;
}

/// The stage time to show at that clock time.
fn goalAt(follower: *const Follower, clock: i64) ?f64 {
    if (follower.tick_count == 0) return null;
    const then = clock - constants.lag;
    const oldest = follower.tick_count -| constants.tick_capacity;
    var i = follower.tick_count;
    var after: ?Tick = null;
    while (i > oldest) {
        i -= 1;
        const tick = follower.ticks[i % constants.tick_capacity];
        if (tick.clock <= then) {
            const passed: f64 = @floatFromInt(then - tick.clock);
            const next = after orelse return tick.time + passed / std.time.ns_per_s * std.math.clamp(tick.speed, 0, 1);
            const span: f64 = @floatFromInt(@max(next.clock - tick.clock, 1));
            return std.math.lerp(tick.time, next.time, @min(passed / span, 1));
        }
        after = tick;
    }
    return after.?.time;
}

/// Nanoseconds since the last picture, or 0 if both processes stood still: then
/// the stage goes on from where it is, and the window leads it to the present.
fn wakeAt(follower: *Follower, clock: i64) i64 {
    const passed = clock - (follower.clock orelse clock);
    if (passed < constants.stall_threshold or follower.tick_count == 0) return passed;
    const newest = follower.ticks[(follower.tick_count - 1) % constants.tick_capacity];
    if (clock - newest.clock < constants.stall_threshold) return passed;
    follower.tick_count = 0;
    follower.takeTick(.{ .clock = clock - constants.lag, .time = follower.held.stage.now, .speed = newest.speed });
    return 0;
}

/// Advances to that clock time. True if the picture changed.
pub fn advance(follower: *Follower, clock: i64) error{OutOfMemory}!bool {
    const passed = follower.wakeAt(clock);
    follower.clock = clock;
    var changed = false;
    var goal = follower.goalAt(clock) orelse follower.held.stage.now;
    while (follower.done < follower.queue.items.len) {
        const due = follower.queue.items[follower.done];
        const stage = &follower.held.stage;
        if (due.time > @max(goal, stage.now)) break;
        follower.done += 1;
        changed = true;
        switch (due.what) {
            .change => |change| {
                if (due.time < stage.now - constants.late_tolerance) follower.late = true;
                stage.advance(due.time);
                try stage.change(change);
            },
            .state => |held| {
                if (held.stage.now < stage.now and follower.tick_count > 0) {
                    // The show went back: the times told before do not lead there.
                    const newest = follower.ticks[(follower.tick_count - 1) % constants.tick_capacity];
                    follower.tick_count = 0;
                    follower.takeTick(.{ .clock = clock - constants.lag, .time = held.stage.now, .speed = newest.speed });
                    goal = held.stage.now;
                }
                drop(follower.gpa, follower.held);
                follower.held = held;
                follower.late = false;
            },
        }
    }
    const stage = &follower.held.stage;
    if (stage.now - goal > constants.max_lead) follower.late = true;
    if (goal > stage.now) {
        stage.advance(goal);
        changed = true;
    }
    if (stage.roomChanges()) {
        stage.advanceRoom(@as(f64, @floatFromInt(@max(passed, 0))) / std.time.ns_per_s);
        changed = true;
    }
    return changed;
}
