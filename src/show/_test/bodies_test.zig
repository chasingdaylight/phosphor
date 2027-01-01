const std = @import("std");
const Library = @import("../Library.zig");
const Player = @import("../Player.zig");
const Stage = @import("../Stage.zig");
const lex = @import("../lex.zig");
const parser = @import("../parse.zig");
const attitude = @import("../attitude.zig");
const paint = @import("../paint.zig");
const physical = @import("../../constants/physical.zig");
const mat = @import("../../render/mat.zig");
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
    // Its newest point is less than a piece behind.
    const from_earth = vec.sub(mars, earth);
    try testing.expect(vec.length(vec.sub(seen, from_earth)) < 0.02 * vec.length(from_earth));
}

test "bodies: a changed solar system takes the observer along" {
    var it: Fixture = undefined;
    try it.init();
    defer it.deinit();
    try it.run(&.{ "date 2451545", "goto object earth" });
    try it.player.advance(1);
    const eye = &it.player.stage.bodies.items[Stage.observer];
    const earth = try it.body("earth");
    // As if it had been elsewhere before.
    const off: vec.Vec = .{ 1e-6, 0, 0 };
    earth.values.set(.position, vec.add(earth.values.get(.position), off));
    eye.values.set(.position, vec.add(eye.values.get(.position), off));
    it.player.stage.setSky(.{});
    try it.player.advance(2);
    const sky: Sky = .{};
    const place = sky.position(.earth, start);
    try testing.expect(vec.length(vec.sub(eye.values.get(.position), place)) < 1e-9 * vec.length(place));
}

test "bodies: the phase of the Moon" {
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

test "bodies: the disk of the Sun faces one who has backed away from it" {
    var it: Fixture = undefined;
    try it.init();
    defer it.deinit();
    try it.run(&.{ "goto object sun", "attitude inertial 6 0 0", "backaway 9 au", "body sun render disk" });
    try it.player.advance(1);
    // The zenith is at +y, so the observer is at -y.
    const turn = it.player.stage.shown(try it.body("sun")).?.turn;
    const wanted: vec.Vec = .{ 0, -1, 0 };
    for (turn, wanted) |row, part| try testing.expectApproxEqAbs(part, row[1], 1e-6);
}

test "bodies: the disk of the Sun stays whole while one moves with the Earth" {
    var it: Fixture = undefined;
    try it.init();
    defer it.deinit();
    try it.run(&.{ "goto object earth", "attitude inertial 0 -90 0", "backaway 8 au", "date rate 20", "body sun render disk" });
    for (0..100) |_| {
        try it.player.advance(it.player.stage.now + 0.03);
        const turn = it.player.stage.shown(try it.body("sun")).?.turn;
        const same = mat.mul(turn, mat.transpose(turn));
        for (same, 0..) |row, i| for (row, 0..) |part, j| {
            try testing.expectApproxEqAbs(@as(f64, if (i == j) 1 else 0), part, 1e-9);
        };
    }
}

test "bodies: the space of a dot is its orbit" {
    var it: Fixture = undefined;
    try it.init();
    defer it.deinit();
    const stage = &it.player.stage;
    const meter = 1.0 / physical.light_year;
    for ([_][]const u8{ "mercury", "earth", "moon", "io", "halley" }) |name| {
        try it.run(&.{ "date 2451545", try it.arena.allocator().print("body {s} render dot", .{name}) });
        try it.player.advance(stage.now + 1);
        const body = try it.body(name);
        const star = body.sky_body.?;
        const parent = stage.sky.position(stage.sky.parentOf(star), start);
        const map = stage.placement(body);
        const place = body.values.get(.position);
        const size = vec.length(vec.sub(place, parent));
        try testing.expect(vec.length(vec.sub(map.apply(.{ meter, 0, 0 }), place)) < 1e-9 * size);
        // A little later it is still on the circle, but ahead, toward +z.
        const days: f64 = if (star == .io) 0.1 else 2;
        const moved = vec.sub(stage.sky.position(star, start + days), stage.sky.position(stage.sky.parentOf(star), start + days));
        var nearest: f64 = std.math.inf(f64);
        var ahead = false;
        for (0..3600) |i| {
            const angle = std.math.tau * @as(f64, @floatFromInt(i)) / 3600;
            const off = vec.length(vec.sub(vec.sub(map.apply(.{ meter * @cos(angle), 0, meter * @sin(angle) }), parent), moved));
            if (off < nearest) {
                nearest = off;
                ahead = angle < std.math.pi;
            }
        }
        errdefer std.debug.print("{s}: {d} of its distance\n", .{ name, nearest / size });
        try testing.expect(ahead and nearest < 0.003 * size);
    }
}

test "bodies: a star to go to and to face" {
    var it: Fixture = undefined;
    try it.init();
    defer it.deinit();
    try it.run(&.{"goto object bs 9999"});
    try testing.expectEqual(@as(usize, 1), it.player.notes.count());
    try it.run(&.{ "goto object bs 7", "face object vega", "draw stellar stars", "adjust stars brightness 50" });
    try it.player.advance(1);
    try testing.expectEqual(@as(usize, 1), it.player.notes.count());
    const stars = try it.library.starTable();
    const here = stars.find("bs 7").?.place;
    const eye = &it.player.stage.bodies.items[Stage.observer];
    try expectAt(here, eye.values.get(.position));
    const way = vec.normalize(vec.sub(stars.find("vega").?.place, here)).?;
    const ra = @mod(std.math.radiansToDegrees(std.math.atan2(way[1], way[0])), 360);
    try testing.expectApproxEqAbs(ra, @mod(eye.values.get(.attitude)[0], 360), 1e-6);
    try testing.expectEqual(stars.list.len, (try it.body("stars")).shape.?.frames[0].?.records.len);
    try it.run(&.{"reset"});
    try expectAt(here, (try it.body("star bs 7")).values.get(.position));
}

test "frames: only stellar ones come nearer when the observer travels" {
    var it: Fixture = undefined;
    try it.init();
    defer it.deinit();
    try it.run(&.{ "date 2451545", "attitude inertial 6 30 10", "goto cartesian 0 0 5" });
    try it.player.advance(1);
    const eye = &it.player.stage.bodies.items[Stage.observer];
    const place: vec.Vec = .{ 0, 0, 7 };
    const stellar = paint.frameToDome(eye, .stellar).apply(place);
    const galactic = paint.frameToDome(eye, .galactic).apply(place);
    try testing.expectApproxEqAbs(2, vec.length(stellar), 1e-9);
    try testing.expectApproxEqAbs(7, vec.length(galactic), 1e-9);
    try testing.expect(vec.length(vec.sub(vec.scale(stellar, 3.5), galactic)) < 1e-9);
    // At this date, its equator is that of the stars.
    try testing.expect(vec.length(vec.sub(paint.frameToDome(eye, .precess).apply(place), galactic)) < 1e-6);
}

test "bodies: those of the operator, changed while they are gone to" {
    var it: Fixture = undefined;
    try it.init();
    defer it.deinit();
    try it.run(&.{ "date 2451545", "goto object comet1", "body asteroid1 rendering dot" });
    try it.player.advance(1);
    var sky: Sky = .{};
    const eye = &it.player.stage.bodies.items[Stage.observer];
    try expectAt(sky.position(.comet1, start), eye.values.get(.position));
    sky.slots.list[Sky.SmallBodies.indexOf(.comet1).?].orbit.axis = 3;
    it.player.stage.setSky(sky);
    try it.player.advance(2);
    try testing.expect(vec.length(vec.sub(sky.position(.comet1, start), eye.values.get(.position))) < 1e-9 * vec.length(eye.values.get(.position)));
}

test "attitude terrestrial: the zenith and the north of a site, by figures of another program" {
    var it: Fixture = undefined;
    try it.init();
    defer it.deinit();
    it.player.site = .{ .latitude = 39.0 + 46.0 / 60.0, .longitude = -(84.0 + 12.0 / 60.0) };
    try it.run(&.{ "date January 4, 2010 02:00:00", "attitude terrestrial here" });
    const turn = attitude.toMatrix(it.player.stage.bodies.items[Stage.observer].values.get(.attitude));
    const zenith: vec.Vec = .{ 0.5023841857910156, 0.582292377948761, 0.6391757726669312 };
    const north: vec.Vec = .{ -0.41681259870529175, -0.4845755398273468, 0.7690603137016296 };
    for (turn, zenith, north) |row, up, away| {
        try testing.expectApproxEqAbs(up, row[0], 2e-5);
        try testing.expectApproxEqAbs(away, row[2], 2e-5);
    }
}
