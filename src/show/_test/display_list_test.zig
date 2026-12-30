const std = @import("std");
const limits = @import("../../constants/limits.zig");
const Model = @import("../../model/Model.zig");
const vec = @import("../../render/vec.zig");
const DisplayList = @import("../DisplayList.zig");
const Stage = @import("../Stage.zig");
const dome_space = @import("../dome_space.zig");

const testing = std.testing;

const model: Model = .{ .arena = undefined };
const shape: Stage.Shape = .{ .frames = &.{&model} };

const Fixture = struct {
    arena: std.heap.ArenaAllocator,
    stage: Stage,
    list: DisplayList = .empty,

    /// `fixture` must not move after this.
    fn init(fixture: *Fixture) !void {
        fixture.arena = .init(testing.allocator);
        errdefer fixture.arena.deinit();
        fixture.stage = try .init(fixture.arena.allocator());
        fixture.list = .empty;
    }

    fn deinit(fixture: *Fixture) void {
        fixture.list.deinit(testing.allocator);
        fixture.arena.deinit();
    }

    /// A body with a model, as a member of `parent` or drawn itself.
    fn add(fixture: *Fixture, name: []const u8, parent: ?u32) !u32 {
        const stage = &fixture.stage;
        const index = try stage.declare(name);
        stage.bodies.items[index].shape = &shape;
        if (parent) |it| {
            try stage.bodies.items[it].members.append(stage.arena, index);
        } else stage.bodies.items[index].draw_frame = .stellar;
        return index;
    }

    fn body(fixture: *Fixture, index: u32) *Stage.Body {
        return &fixture.stage.bodies.items[index];
    }

    fn fill(fixture: *Fixture, light: f32) ![]const DisplayList.Entry {
        try fixture.list.fill(testing.allocator, &fixture.stage, light);
        return fixture.list.entries.items;
    }
};

fn expectAt(want: vec.Vec, got: vec.Vec) !void {
    try testing.expect(vec.length(vec.sub(want, got)) <= 1e-12 * @max(1, vec.length(want)));
}

test "display list: a member takes brightness, focus, and passes from its group" {
    var it: Fixture = undefined;
    try it.init();
    defer it.deinit();
    const group = try it.add("group", null);
    const plain = try it.add("plain", group);
    const own = try it.add("own", group);
    it.body(group).shape = null;
    it.body(group).own_brightness = true;
    it.body(group).values.set(.brightness, .{ 40, 0, 0 });
    it.body(group).focus = 1;
    it.body(group).passes = 3;
    it.body(own).own_brightness = true;
    it.body(own).values.set(.brightness, .{ 80, 0, 0 });
    it.body(own).sharp = true;
    it.body(own).passes = 0;
    var entries = try it.fill(0.5);
    try testing.expectEqual(2, entries.len);
    try testing.expectEqual(3, it.list.nodes.items.len);
    try testing.expectEqual(plain, entries[0].body);
    try testing.expectApproxEqAbs(0.2, entries[0].brightness, 1e-6);
    try testing.expectEqual(1, entries[0].focus);
    try testing.expectEqual(3, entries[0].passes);
    try testing.expectEqual(own, entries[1].body);
    try testing.expectApproxEqAbs(0.4, entries[1].brightness, 1e-6);
    try testing.expectEqual(3, entries[1].focus);
    try testing.expectEqual(1, entries[1].passes);
    // A dark group hides only the members without their own brightness.
    it.body(group).values.set(.brightness, .{ 0, 0, 0 });
    entries = try it.fill(1);
    try testing.expectEqual(1, entries.len);
    try testing.expectEqual(own, entries[0].body);
    try testing.expectEqual(3, it.list.nodes.items.len);
    try testing.expectEqual(0, (try it.fill(0)).len);
}

test "display list: a body that is blinked off hides its members" {
    var it: Fixture = undefined;
    try it.init();
    defer it.deinit();
    const group = try it.add("group", null);
    _ = try it.add("member", group);
    _ = try it.add("other", null);
    try it.stage.blinks.put(it.stage.arena, 1, .{ .period = 2, .on = 1, .offset = 0 });
    it.body(group).blink = 1;
    it.stage.now = 0.5;
    try testing.expectEqual(3, (try it.fill(1)).len);
    it.stage.now = 1.5;
    const entries = try it.fill(1);
    try testing.expectEqual(1, entries.len);
    try testing.expectEqual(1, it.list.nodes.items.len);
    try testing.expectEqualStrings("other", it.body(entries[0].body).name);
}

test "display list: members are followed to the nesting limit" {
    var it: Fixture = undefined;
    try it.init();
    defer it.deinit();
    var last: ?u32 = null;
    var name: [8]u8 = undefined;
    for (0..limits.nesting + 3) |i| last = try it.add(try std.mem.print(&name, "b{d}", .{i}), last);
    const entries = try it.fill(1);
    try testing.expectEqual(limits.nesting + 1, entries.len);
    try testing.expectEqual(limits.nesting + 1, it.list.nodes.items.len);
    // A body that has itself as a member ends there too.
    try it.body(last.?).members.append(it.stage.arena, last.?);
    it.body(last.?).draw_frame = .stellar;
    try testing.expectEqual(2 * (limits.nesting + 1), (try it.fill(1)).len);
}

test "display list: the map of a nested member" {
    var it: Fixture = undefined;
    try it.init();
    defer it.deinit();
    const outer = try it.add("outer", null);
    const inner = try it.add("inner", outer);
    const apart = try it.stage.declare("apart");
    it.body(outer).values.set(.position, .{ 1, 2, 3 });
    it.body(outer).values.set(.scale, .{ 2, 2, 2 });
    it.body(inner).values.set(.position, .{ 10, 0, 0 });
    it.body(apart).values.set(.position, .{ 0, 5, 0 });
    it.body(Stage.observer).values.set(.attitude, .{ 30, 20, 10 });
    const entries = try it.fill(1);
    try testing.expectEqual(2, entries.len);
    const entry = entries[1];
    const nodes = it.list.nodes.items;
    try testing.expectEqual(inner, entry.body);
    try testing.expectEqual(inner, nodes[entry.node].body);
    try testing.expectEqual(entries[0].node, nodes[entry.node].parent.?);
    try testing.expectEqual(null, nodes[entries[0].node].parent);
    const sky = dome_space.skyToDome(it.body(Stage.observer));
    try expectAt(sky.apply(.{ 21, 2, 5 }), entry.map.apply(.{ 0, 0, 1 }));
    try expectAt(.{ 10, 0, 1 }, nodes[entry.node].local.apply(.{ 0, 0, 1 }));
    // Relative to the bodies that carry it.
    try expectAt(.{ 10, 0, 1 }, it.list.within(entry.node, outer).?.apply(.{ 0, 0, 1 }));
    try expectAt(.{ 0, 0, 1 }, it.list.within(entry.node, inner).?.apply(.{ 0, 0, 1 }));
    try testing.expectEqual(null, it.list.within(entry.node, apart));
    try testing.expectEqual(null, it.list.within(entries[0].node, inner));
    // A body that is not shown is in the space of the stars.
    try testing.expectEqual(entries[0].map, it.list.toDome(&it.stage, outer));
    try expectAt(sky.apply(.{ 0, 5, 1 }), it.list.toDome(&it.stage, apart).apply(.{ 0, 0, 1 }));
    try testing.expectEqual(sky, it.list.toDome(&it.stage, Stage.observer));
}
