const std = @import("std");
const Library = @import("../Library.zig");
const Player = @import("../Player.zig");
const Stage = @import("../Stage.zig");
const lex = @import("../lex.zig");
const parser = @import("../parse.zig");
const vec = @import("../../render/vec.zig");
const Sky = @import("../../sky/Sky.zig");

const testing = std.testing;
const start = 2451545.0;

const Fixture = struct {
    arena: std.heap.ArenaAllocator,
    library: Library,
    player: Player,

    /// `fixture` must not move after this.
    fn init(fixture: *Fixture) !void {
        fixture.arena = .init(testing.allocator);
        errdefer fixture.arena.deinit();
        fixture.library = .init(testing.allocator, testing.io, "no", "no/ad");
        fixture.player = try .init(fixture.arena.allocator(), &fixture.library, .{ .latitude = 0, .longitude = 0 });
    }

    fn deinit(fixture: *Fixture) void {
        fixture.library.deinit();
        fixture.arena.deinit();
    }

    fn run(fixture: *Fixture, lines: []const []const u8) !void {
        for (lines) |line| try fixture.player.command(line);
    }

    fn body(fixture: *Fixture, name: []const u8) !*Stage.Body {
        return &fixture.player.stage.bodies.items[try fixture.player.stage.declare(name)];
    }
};

fn expectAt(want: vec.Vec, got: vec.Vec) !void {
    try testing.expect(vec.length(vec.sub(want, got)) <= 1e-12 * vec.length(want));
}

test "parse: bodies" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try testing.expectEqual(.phased, (try parser.parse(try lex.split(a, "body moon ren ph"))).action.body.rendering);
    try testing.expect((try parser.parse(try lex.split(a, "body mars trail on"))).action.trail.on);
    try testing.expect((try parser.parse(try lex.split(a, "init bodies"))).action == .init_bodies);
}

test "bodies: the date moves them, and the observer with the one gone to" {
    var it: Fixture = undefined;
    try it.init();
    defer it.deinit();
    const sky: Sky = .{};
    try it.run(&.{ "date 2451545", "goto object earth", "body mars render dot", "body mars trail on", "date rate 20" });
    try it.player.advance(1);
    try it.player.advance(2);
    const eye = &it.player.stage.bodies.items[Stage.observer];
    const jed = eye.values.get(.date)[0];
    try testing.expectApproxEqAbs(start + 40, jed, 1e-6);
    const earth = sky.position(.earth, jed);
    const mars = sky.position(.mars, jed);
    try expectAt(earth, (try it.body("earth")).values.get(.position));
    try expectAt(mars, (try it.body("mars")).values.get(.position));
    try testing.expect(vec.length(vec.sub(eye.values.get(.position), earth)) < 1e-9 * vec.length(earth));
    // The trail is where it was seen, not where it was.
    const trail = &(try it.body("mars")).trail.?;
    try testing.expect(trail.count >= 2);
    const seen = trail.at(trail.count - 1);
    try testing.expect(vec.length(vec.sub(seen, vec.sub(mars, earth))) < 1e-9 * vec.length(mars));
}

test "bodies: other kernels take the observer along" {
    var it: Fixture = undefined;
    try it.init();
    defer it.deinit();
    try it.run(&.{ "date 2451545", "goto object earth" });
    try it.player.advance(1);
    const eye = &it.player.stage.bodies.items[Stage.observer];
    const earth = try it.body("earth");
    // As if the kernels before had it somewhere else.
    const off: vec.Vec = .{ 1e-6, 0, 0 };
    earth.values.set(.position, vec.add(earth.values.get(.position), off));
    eye.values.set(.position, vec.add(eye.values.get(.position), off));
    it.player.stage.setKernels(null);
    try it.player.advance(2);
    const sky: Sky = .{};
    const place = sky.position(.earth, start);
    try testing.expect(vec.length(vec.sub(eye.values.get(.position), place)) < 1e-9 * vec.length(place));
}

test "bodies: the Moon's phase" {
    var it: Fixture = undefined;
    try it.init();
    defer it.deinit();
    // Full and new Moon in January 2000: the 21st, 4:40, and the 6th, 18:14.
    for ([_]struct { []const u8, f64 }{ .{ "date 2451564.694", 1 }, .{ "date 2451550.260", 0 } }) |case| {
        try it.run(&.{ case[0], "goto object earth", "body moon render phased" });
        try it.player.advance(it.player.stage.now + 1);
        const shown = it.player.stage.shown(try it.body("moon")).?;
        try testing.expectApproxEqAbs(case[1], shown.lit, 0.01);
    }
}
