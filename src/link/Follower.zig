//! The renderer copy of the stage. It repeats what the window did, at the
//! same show times but a moment later, and by its own clock: when nothing
//! comes, moving things keep moving.
const std = @import("std");
const link_constants = @import("../constants/link.zig");
const Tick = @import("message.zig").Tick;
const Timed = @import("../show/change.zig").Timed;
const Shapes = @import("Shapes.zig");
const Stage = @import("../show/Stage.zig");
const state = @import("state.zig");
const wire = @import("wire.zig");

const Follower = @This();

/// A stage and all its memory.
const OwnedStage = struct { arena: std.heap.ArenaAllocator, stage: Stage };

const QueueEntry = struct { time: f64, payload: union(enum) { change: Stage.Change, state: *OwnedStage } };

gpa: std.mem.Allocator,
shapes: *Shapes,
current: *OwnedStage,
queue: std.ArrayList(QueueEntry) = .empty,
/// How many queue entries are done.
applied: usize = 0,
/// What the queued changes refer to.
change_arena: std.heap.ArenaAllocator,
/// A ring of the last ticks, the newest at `tick_count - 1`.
ticks: [link_constants.tick_capacity]Tick = undefined,
tick_count: usize = 0,
/// When `advance` was last called.
last_clock: ?i64 = null,
/// Something came too late, and no stage has come since.
late: bool = false,

pub fn init(gpa: std.mem.Allocator, shapes: *Shapes) error{OutOfMemory}!Follower {
    const owned = try createOwnedStage(gpa);
    errdefer destroyOwnedStage(gpa, owned);
    owned.stage = try .init(owned.arena.allocator());
    return .{ .gpa = gpa, .shapes = shapes, .current = owned, .change_arena = .init(gpa) };
}

pub fn deinit(follower: *Follower) void {
    for (follower.queue.items[follower.applied..]) |due| if (due.payload == .state) destroyOwnedStage(follower.gpa, due.payload.state);
    follower.queue.deinit(follower.gpa);
    follower.change_arena.deinit();
    destroyOwnedStage(follower.gpa, follower.current);
}

fn createOwnedStage(gpa: std.mem.Allocator) error{OutOfMemory}!*OwnedStage {
    const owned = try gpa.create(OwnedStage);
    owned.arena = .init(gpa);
    return owned;
}

fn destroyOwnedStage(gpa: std.mem.Allocator, owned: *OwnedStage) void {
    owned.arena.deinit();
    gpa.destroy(owned);
}

pub fn stageNow(follower: *const Follower) *const Stage {
    return &follower.current.stage;
}

pub fn queueChange(follower: *Follower, reader: *wire.Reader) wire.Error!void {
    if (follower.applied == follower.queue.items.len) {
        follower.queue.clearRetainingCapacity();
        follower.applied = 0;
        _ = follower.change_arena.reset(.retain_capacity);
    }
    reader.arena = follower.change_arena.allocator();
    const it = try reader.get(Timed, follower.shapes);
    try follower.queue.append(follower.gpa, .{ .time = it.time, .payload = .{ .change = it.change } });
}

pub fn queueState(follower: *Follower, reader: *wire.Reader) wire.Error!void {
    const owned = try createOwnedStage(follower.gpa);
    errdefer destroyOwnedStage(follower.gpa, owned);
    reader.arena = owned.arena.allocator();
    owned.stage = try state.read(reader, follower.shapes);
    try follower.queue.append(follower.gpa, .{ .time = owned.stage.now, .payload = .{ .state = owned } });
}

pub fn addTick(follower: *Follower, tick: Tick) void {
    follower.ticks[follower.tick_count % link_constants.tick_capacity] = tick;
    follower.tick_count += 1;
}

/// The stage time to show at that clock time.
fn targetTimeAt(follower: *const Follower, clock: i64) ?f64 {
    if (follower.tick_count == 0) return null;
    const then = clock - link_constants.lag;
    const oldest = follower.tick_count -| link_constants.tick_capacity;
    var i = follower.tick_count;
    var after: ?Tick = null;
    while (i > oldest) {
        i -= 1;
        const tick = follower.ticks[i % link_constants.tick_capacity];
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
fn elapsedAt(follower: *Follower, clock: i64) i64 {
    const passed = clock - (follower.last_clock orelse clock);
    if (passed < link_constants.stall_threshold or follower.tick_count == 0) return passed;
    const newest = follower.ticks[(follower.tick_count - 1) % link_constants.tick_capacity];
    if (clock - newest.clock < link_constants.stall_threshold) return passed;
    follower.tick_count = 0;
    follower.addTick(.{ .clock = clock - link_constants.lag, .time = follower.current.stage.now, .speed = newest.speed });
    return 0;
}

/// Advances to that clock time. True if the picture changed.
pub fn advance(follower: *Follower, clock: i64) error{OutOfMemory}!bool {
    const passed = follower.elapsedAt(clock);
    follower.last_clock = clock;
    var changed = false;
    var target_time = follower.targetTimeAt(clock) orelse follower.current.stage.now;
    while (follower.applied < follower.queue.items.len) {
        const due = follower.queue.items[follower.applied];
        const stage = &follower.current.stage;
        if (due.time > @max(target_time, stage.now)) break;
        follower.applied += 1;
        changed = true;
        switch (due.payload) {
            .change => |change| {
                if (due.time < stage.now - link_constants.late_tolerance) follower.late = true;
                stage.advance(due.time);
                try stage.change(change);
            },
            .state => |incoming| {
                if (incoming.stage.now < stage.now and follower.tick_count > 0) {
                    // The show went back: the times told before do not lead there.
                    const newest = follower.ticks[(follower.tick_count - 1) % link_constants.tick_capacity];
                    follower.tick_count = 0;
                    follower.addTick(.{ .clock = clock - link_constants.lag, .time = incoming.stage.now, .speed = newest.speed });
                    target_time = incoming.stage.now;
                }
                destroyOwnedStage(follower.gpa, follower.current);
                follower.current = incoming;
                follower.late = false;
            },
        }
    }
    const stage = &follower.current.stage;
    if (stage.now - target_time > link_constants.max_lead) follower.late = true;
    if (target_time > stage.now) {
        stage.advance(target_time);
        changed = true;
    }
    if (stage.roomChanges()) {
        stage.advanceRoom(@as(f64, @floatFromInt(@max(passed, 0))) / std.time.ns_per_s);
        changed = true;
    }
    return changed;
}
