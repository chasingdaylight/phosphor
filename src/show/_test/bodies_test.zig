const std = @import("std");
const Library = @import("../Library.zig");
const Player = @import("../Player.zig");
const Stage = @import("../Stage.zig");
const lex = @import("../lex.zig");
const parser = @import("../parse.zig");
const attitude = @import("../attitude.zig");
const paint = @import("../paint.zig");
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

test "bodies: a changed solar system takes the observer along" {
    var it: Fixture = undefined;
    try it.init();
    defer it.deinit();
    try it.run(&.{ "date 2451545", "goto object earth" });
    try it.player.advance(1);
    const eye = &it.player.stage.bodies.items[Stage.observer];
    const earth = try it.body("earth");
    // As if it had been somewhere else before.
    const off: vec.Vec = .{ 1e-6, 0, 0 };
    earth.values.set(.position, vec.add(earth.values.get(.position), off));
    eye.values.set(.position, vec.add(eye.values.get(.position), off));
    it.player.stage.setSky(.{});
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

test "bodies: the Sun's disk faces one who has backed away from it" {
    var it: Fixture = undefined;
    try it.init();
    defer it.deinit();
    try it.run(&.{ "goto object sun", "attitude inertial 6 0 0", "backaway 9 au", "body sun render disk" });
    try it.player.advance(1);
    // The zenith is at +y, so one is at -y.
    const turn = it.player.stage.shown(try it.body("sun")).?.turn;
    const wanted: vec.Vec = .{ 0, -1, 0 };
    for (turn, wanted) |row, part| try testing.expectApproxEqAbs(part, row[1], 1e-6);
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
    // At this date its equator is that of the stars.
    try testing.expect(vec.length(vec.sub(paint.frameToDome(eye, .precess).apply(place), galactic)) < 1e-6);
}

test "bodies: the operator's own, changed while they are gone to" {
    var it: Fixture = undefined;
    try it.init();
    defer it.deinit();
    try it.run(&.{ "date 2451545", "goto object comet1", "body asteroid1 rendering dot" });
    try it.player.advance(1);
    var sky: Sky = .{};
    const eye = &it.player.stage.bodies.items[Stage.observer];
    try expectAt(sky.position(.comet1, start), eye.values.get(.position));
    sky.slots.list[Sky.Slots.indexOf(.comet1).?].orbit.axis = 3;
    it.player.stage.setSky(sky);
    try it.player.advance(2);
    try testing.expect(vec.length(vec.sub(sky.position(.comet1, start), eye.values.get(.position))) < 1e-9 * vec.length(eye.values.get(.position)));
}

test "attitude terrestrial: the zenith and the north of a site, by another program's figures" {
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
