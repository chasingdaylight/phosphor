const std = @import("std");
const ShapeCopies = @import("../ShapeCopies.zig");
const Follower = @import("../Follower.zig");
const Ring = @import("../Ring.zig");
const Shapes = @import("../Shapes.zig");
const SharedMemory = @import("../SharedMemory.zig");
const message = @import("../message.zig");
const state = @import("../state.zig");
const wire = @import("../wire.zig");
const constants = @import("../../constants/link.zig");
const Bench = @import("../../show/_test/Bench.zig");
const Record = @import("../../show/change.zig").Record;
const Stage = @import("../../show/Stage.zig");

const Room = @import("../../show/room_buttons.zig").Room;

const Sizes = @import("../Sizes.zig");
const testing = std.testing;

const sizes: Sizes = .{ .table = SharedMemory.page, .ring = 1 << 20, .store = 1 << 24 };

fn always(_: []u8) bool {
    return true;
}

test "ring: messages come out as they went in, around its end" {
    var cursors: Ring.Cursors = .{};
    var bytes: [64]u8 = undefined;
    const ring: Ring = .{ .cursors = &cursors, .bytes = &bytes };
    var room: std.ArrayList(u8) = .empty;
    defer room.deinit(testing.allocator);
    try testing.expectEqual(null, try ring.receive(testing.allocator, &room));
    for (0..50) |i| {
        var words: [23]u8 = undefined;
        for (&words, 0..) |*char, k| char.* = @truncate(i * 7 + k);
        const length = i % words.len;
        try testing.expect(ring.send(words[0..length]));
        try testing.expect(ring.send("x"));
        try testing.expectEqualSlices(u8, words[0..length], (try ring.receive(testing.allocator, &room)).?);
        try testing.expectEqualStrings("x", (try ring.receive(testing.allocator, &room)).?);
    }
    // What does not fit is not sent, and the ring still works.
    try testing.expect(ring.send(&@as([40]u8, @splat(1))));
    try testing.expect(!ring.send(&@as([40]u8, @splat(2))));
    try testing.expectEqual(40, (try ring.receive(testing.allocator, &room)).?.len);
    // An impossible length.
    try testing.expect(ring.send("abcd"));
    @memset(&bytes, 0xff);
    try testing.expectError(error.BadMessage, ring.receive(testing.allocator, &room));
}

/// A window and a renderer in one process.
const Pair = struct {
    bench: Bench,
    memory: SharedMemory.Memory,
    space: SharedMemory,
    mine: Shapes,
    theirs: Shapes,
    record: Record,
    follower: Follower,
    out: std.ArrayList(u8),
    room: std.ArrayList(u8),

    fn init(pair: *Pair) !void {
        const gpa = testing.allocator;
        try pair.bench.init();
        pair.memory = try gpa.alignedAlloc(u8, .fromByteUnits(SharedMemory.page), SharedMemory.total(sizes));
        pair.space = .of(pair.memory, sizes);
        pair.space.header.* = .{};
        pair.mine = .init(gpa, pair.space, always);
        pair.theirs = .init(gpa, pair.space, null);
        pair.record = .{ .gpa = gpa };
        pair.bench.player.stage.record = &pair.record;
        pair.follower = try .init(gpa, &pair.theirs);
        pair.out = .empty;
        pair.room = .empty;
    }

    fn deinit(pair: *Pair) void {
        const gpa = testing.allocator;
        pair.follower.deinit();
        pair.record.list.deinit(gpa);
        pair.mine.deinit();
        pair.theirs.deinit();
        pair.out.deinit(gpa);
        pair.room.deinit(gpa);
        gpa.free(pair.memory);
        pair.bench.deinit();
    }

    fn writer(pair: *Pair) wire.Writer {
        pair.out.clearRetainingCapacity();
        return .{ .gpa = testing.allocator, .out = &pair.out };
    }

    fn sendWhole(pair: *Pair) !void {
        const to = pair.writer();
        try to.put(@as(message.ToRenderer, .state), &pair.mine);
        try state.write(to, &pair.bench.player.stage, &pair.mine);
        try testing.expect(pair.space.to_renderer.send(pair.out.items));
    }

    fn sendChanges(pair: *Pair) !void {
        for (pair.record.list.items) |it| {
            try pair.writer().put(@as(message.ToRenderer, .{ .change = it }), &pair.mine);
            try testing.expect(pair.space.to_renderer.send(pair.out.items));
        }
        pair.record.list.clearRetainingCapacity();
    }

    fn sendTick(pair: *Pair, clock: f64, speed: f64) !void {
        try pair.writer().put(@as(message.ToRenderer, .{ .tick = .{ .clock = nanoseconds(clock), .time = pair.bench.player.stage.now, .speed = speed } }), &pair.mine);
        try testing.expect(pair.space.to_renderer.send(pair.out.items));
    }

    fn hear(pair: *Pair) !void {
        while (try pair.space.to_renderer.receive(testing.allocator, &pair.room)) |bytes| {
            var reader: wire.Reader = .{ .arena = undefined, .remaining = bytes };
            switch (try reader.get(std.meta.Tag(message.ToRenderer), &pair.theirs)) {
                .state => try pair.follower.queueState(&reader),
                .change => try pair.follower.queueChange(&reader),
                .tick => pair.follower.addTick(try reader.get(message.Tick, &pair.theirs)),
                else => return error.TestUnexpectedResult,
            }
            try testing.expectEqual(0, reader.remaining.len);
        }
    }

    fn expectSame(pair: *Pair, other: *const Stage, within: f64) !void {
        const stage = &pair.bench.player.stage;
        try testing.expectApproxEqAbs(stage.now, other.now, 1e-6);
        try testing.expectEqual(stage.bodies.items.len, other.bodies.items.len);
        for (stage.bodies.items, other.bodies.items) |*a, *b| {
            errdefer std.debug.print("{s}\n", .{a.name});
            try testing.expectEqualStrings(a.name, b.name);
            for (a.values.values, b.values.values) |one, two| for (one, two) |x, y| {
                try testing.expectApproxEqAbs(x, y, within * @max(1, @abs(x)));
            };
            try testing.expectEqualSlices(u32, a.members.items, b.members.items);
            try testing.expectEqual(a.draw_frame, b.draw_frame);
            try testing.expectEqual(a.shape == null, b.shape == null);
            if (a.shape) |shape| for (shape.frames, b.shape.?.frames) |one, two| {
                try testing.expectEqual(one.?.records.len, two.?.records.len);
                for (one.?.records, two.?.records) |x, y| try testing.expect(std.meta.eql(x, y));
                try testing.expectEqual(one.?.depth_cue, two.?.depth_cue);
            };
            // Trail points are taken at each picture, and the pictures differ.
            if (within < 1e-6) if (a.trail) |*trail| {
                try testing.expectEqual(trail.count, b.trail.?.count);
                for (0..trail.count) |i| try testing.expectApproxEqAbs(trail.at(i)[0], b.trail.?.at(i)[0], within);
            };
        }
        try testing.expectEqual(stage.cover.wanted, other.cover.wanted);
        try testing.expectApproxEqAbs(stage.cove.level, other.cove.level, 0.01);
        try testing.expectEqual(stage.cove.up, other.cove.up);
        try testing.expectEqual(stage.house, other.house);
        try testing.expectEqual(stage.beam_on, other.beam_on);
    }
};

fn nanoseconds(seconds: f64) i64 {
    return @intFromFloat(@round(seconds * std.time.ns_per_s));
}

const lag = @as(f64, constants.lag) / std.time.ns_per_s;

const lines = [_][]const u8{
    "declare global ship",
    "declare global crew",
    "adjust ship definition picture ad:cube",
    "adjust crew definition characters 'crew'",
    "adjust ship membership add crew",
    "set blink 2 1 0.5 0",
    "adjust crew blink 2",
    "draw stellar ship",
    "goto cartesian 1 2 3 /object ship /until +4",
    "face object ship /object crew",
    "body mars trail on",
    "date rate 10",
    "tour begin",
    "goto cartesian 0 0 5 /until +3",
    "goto relative 0 1 0 /until +6",
    "tour end",
    "attitude relative 90 0 0 /object crew /until +5",
    "date step 1 /clock 0.5",
    "projector lenscover close",
};

test "link: a whole stage in the middle of a show goes over, and goes on alike" {
    var pair: Pair = undefined;
    try pair.init();
    defer pair.deinit();
    for (lines) |line| try pair.bench.typeLine(line);
    try pair.bench.player.advance(1);
    try pair.sendWhole();
    try pair.sendTick(1, 1);
    try pair.hear();
    _ = try pair.follower.advance(nanoseconds(1 + lag));
    try pair.expectSame(pair.follower.stageNow(), 0);
    try pair.bench.player.advance(5);
    try pair.sendTick(5, 1);
    try pair.hear();
    _ = try pair.follower.advance(nanoseconds(5 + lag));
    try pair.expectSame(pair.follower.stageNow(), 1e-9);
    // Each model is stored once.
    const count = pair.space.header.shapes.raw;
    try pair.sendWhole();
    try testing.expectEqual(count, pair.space.header.shapes.raw);

    // And back, as for a window that takes over; it needs no shared memory.
    const to = pair.writer();
    try state.write(to, pair.follower.stageNow(), &pair.theirs);
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var third: Shapes = .init(testing.allocator, pair.space, always);
    defer third.deinit();
    var copies: ShapeCopies = .{ .shapes = &third, .arena = arena.allocator() };
    var reader: wire.Reader = .{ .arena = arena.allocator(), .remaining = pair.out.items };
    const back = try state.read(&reader, &copies);
    try pair.expectSame(&back, 1e-9);
    try testing.expectEqual(count, blk: {
        _ = try third.numberOf(back.bodies.items[back.find("ship").?].shape.?);
        break :blk pair.space.header.shapes.raw;
    });
}

test "link: changes happen in their time, however the messages come" {
    var pair: Pair = undefined;
    try pair.init();
    defer pair.deinit();
    try pair.sendWhole();
    try pair.sendTick(0, 1);
    const player = &pair.bench.player;
    // Two unrelated rhythms.
    var theirs: f64 = 0;
    for (0..240) |i| {
        const clock = @as(f64, @floatFromInt(i + 1)) / 60;
        if (i == 30) for (lines) |line| try pair.bench.typeLine(line);
        if (i == 30) for (std.enums.values(Room)) |button| try button.press(player, 1);
        try player.advance(clock);
        try pair.sendChanges();
        try pair.sendTick(clock, 1);
        while (theirs <= clock) : (theirs += 1.0 / 144.0) {
            try pair.hear();
            _ = try pair.follower.advance(nanoseconds(theirs));
            const wanted = @max(0, theirs - lag);
            try testing.expectApproxEqAbs(wanted, pair.follower.stageNow().now, 1e-6);
        }
    }
    try testing.expect(!pair.follower.late);
    _ = try pair.follower.advance(nanoseconds(player.time + lag));
    try pair.expectSame(pair.follower.stageNow(), 1e-3);
}

test "link: a silent window does not stop the show, and what is late is set right" {
    var pair: Pair = undefined;
    try pair.init();
    defer pair.deinit();
    const player = &pair.bench.player;
    try pair.bench.typeLine("declare global ship");
    try pair.bench.typeLine("goto cartesian rate 1 0 0 /object ship");
    try pair.sendWhole();
    try pair.sendTick(0, 1);
    try pair.hear();
    pair.record.list.clearRetainingCapacity();
    // It hears nothing for two seconds.
    for (1..121) |i| _ = try pair.follower.advance(nanoseconds(@as(f64, @floatFromInt(i)) / 60));
    const ship = pair.follower.stageNow().find("ship").?;
    try testing.expectApproxEqAbs(2 - lag, pair.follower.stageNow().bodies.items[ship].values.get(.position)[0], 1e-6);
    try testing.expect(!pair.follower.late);
    // The window had stopped the ship a second ago.
    try player.advance(1);
    try pair.bench.typeLine("goto stop /object ship");
    try player.advance(2);
    try pair.sendChanges();
    try pair.sendTick(2, 1);
    try pair.hear();
    _ = try pair.follower.advance(nanoseconds(2.01));
    try testing.expect(pair.follower.late);
    try pair.sendWhole();
    try pair.hear();
    _ = try pair.follower.advance(nanoseconds(2 + lag));
    try testing.expect(!pair.follower.late);
    try pair.expectSame(pair.follower.stageNow(), 1e-9);
    // A pause stops both at the same place.
    player.pauseFor(null);
    try pair.sendTick(2.02, 0);
    try pair.hear();
    _ = try pair.follower.advance(nanoseconds(9));
    try testing.expectApproxEqAbs(2, pair.follower.stageNow().now, 1e-9);
}

test "link: after a sleep, the stage goes on where it was, and follows the window to the present" {
    var pair: Pair = undefined;
    try pair.init();
    defer pair.deinit();
    const player = &pair.bench.player;
    try pair.sendWhole();
    try pair.sendTick(0, 1);
    try pair.hear();
    for (1..61) |i| _ = try pair.follower.advance(nanoseconds(@as(f64, @floatFromInt(i)) / 60));
    const before = pair.follower.stageNow().now;
    try testing.expectApproxEqAbs(1 - lag, before, 1e-6);
    // Four hours later, before the window says anything.
    const wake = 14400;
    _ = try pair.follower.advance(nanoseconds(wake));
    try testing.expectApproxEqAbs(before, pair.follower.stageNow().now, 1e-6);
    // The window runs fast.
    for (1..11) |i| {
        try player.advance(1 + 5 * @as(f64, @floatFromInt(i)));
        const clock = wake + @as(f64, @floatFromInt(i)) / 60;
        try pair.sendTick(clock, 1);
        try pair.hear();
        const was = pair.follower.stageNow().now;
        _ = try pair.follower.advance(nanoseconds(clock));
        try testing.expect(pair.follower.stageNow().now >= was);
    }
    _ = try pair.follower.advance(nanoseconds(wake + 10.0 / 60.0 + lag));
    try testing.expectApproxEqAbs(51, pair.follower.stageNow().now, 1e-6);
    try testing.expect(!pair.follower.late);
}

test "wire: the wish for separate windows goes over" {
    var pair: Pair = undefined;
    try pair.init();
    defer pair.deinit();
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    try pair.writer().put(message.ToRenderer{ .separate = .{ .theater = true } }, &pair.mine);
    var reader: wire.Reader = .{ .arena = arena.allocator(), .remaining = pair.out.items };
    const got = try reader.get(message.ToRenderer, &pair.theirs);
    try testing.expect(got.separate.theater and !got.separate.dome);
}

test "wire: what is cut off or no message is refused" {
    var pair: Pair = undefined;
    try pair.init();
    defer pair.deinit();
    for (lines) |line| try pair.bench.typeLine(line);
    try state.write(pair.writer(), &pair.bench.player.stage, &pair.mine);
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var length: usize = 0;
    while (length < pair.out.items.len) : (length += 1 + pair.out.items.len / 200) {
        var reader: wire.Reader = .{ .arena = arena.allocator(), .remaining = pair.out.items[0..length] };
        try testing.expectError(error.BadMessage, state.read(&reader, &pair.theirs));
    }
    var reader: wire.Reader = .{ .arena = arena.allocator(), .remaining = &.{ 0xff, 0xff, 0, 0 } };
    try testing.expectError(error.BadMessage, reader.get(message.ToRenderer, &pair.theirs));
}
