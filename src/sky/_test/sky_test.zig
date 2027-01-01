const std = @import("std");
const physical = @import("../../constants/physical.zig");
const vec = @import("../../render/vec.zig");
const Name = @import("../Name.zig").Name;
const Sky = @import("../Sky.zig");
const Orbit = @import("../Orbit.zig");
const SmallBodies = @import("../SmallBodies.zig");
const clock = @import("../clock.zig");
const reference = @import("reference.zig");

const testing = std.testing;

/// Degrees between two directions.
fn apart(a: vec.Vec, b: vec.Vec) f64 {
    const cosine = vec.dot(vec.normalize(a).?, vec.normalize(b).?);
    return std.math.radiansToDegrees(std.math.acos(std.math.clamp(cosine, -1, 1)));
}

test "sky: the clock" {
    try testing.expectEqual(@as(f64, 0), clock.fromJed(2451545));
    try testing.expectEqual(@as(f64, 0), clock.centuries(clock.fromJed(2451545)));
    try testing.expectEqual(@as(f64, 1), clock.centuriesAt(2451545 + 36525));
    try testing.expectEqual(@as(f64, 2451600.25), clock.toJed(clock.fromJed(2451600.25)));
}

/// How far a body may be from its true direction, in degrees.
fn tolerance(name: Name) f64 {
    return switch (name) {
        .moon => 0.006,
        .mercury, .venus, .earth => 0.02,
        .mars => 0.05,
        .jupiter, .saturn => 0.1,
        .uranus, .neptune, .pluto => 0.05,
        // The orbit is that of its return in 1986.
        .halley => 0.5,
        else => 0.6,
    };
}

test "sky: near the true places" {
    const sky: Sky = .{};
    for (reference.places) |place| {
        const name, const jed, const wanted = place;
        const got = vec.sub(sky.position(name, jed), sky.position(sky.parentOf(name), jed));
        errdefer std.debug.print("{t} at {d}: {d:.4} degrees, {d:.4} of the distance\n", .{ name, jed, apart(got, wanted), vec.length(got) * physical.light_year / 1000 / vec.length(wanted) });
        try testing.expect(apart(got, wanted) < tolerance(name));
        try testing.expectApproxEqRel(vec.length(wanted), vec.length(got) * physical.light_year / 1000, 0.03);
    }
}

test "sky: near the true places in other ages" {
    const sky: Sky = .{};
    for (reference.far_places) |place| {
        const name, const jed, const wanted = place;
        const got = vec.sub(sky.position(name, jed), sky.position(sky.parentOf(name), jed));
        const most: f64 = switch (name) {
            .moon => 0.1,
            .jupiter, .saturn, .uranus => 0.4,
            else => 0.25,
        };
        errdefer std.debug.print("{t} at {d}: {d:.4} degrees\n", .{ name, jed, apart(got, wanted) });
        try testing.expect(apart(got, wanted) < most);
    }
}

test "sky: no body jumps where the planets change tables" {
    const sky: Sky = .{};
    for ([_]Name{ .mercury, .earth, .jupiter, .saturn, .uranus, .neptune, .pluto }) |name| {
        for ([_]f64{ -2.5, -2, 0.5, 1 }) |time| {
            const jed = 2451545 + 36525 * time;
            try testing.expect(apart(sky.position(name, jed - 0.0001), sky.position(name, jed + 0.0001)) < 0.002);
        }
    }
}

test "sky: the equator of a date, by figures of another program" {
    const mat = @import("../../render/mat.zig");
    const precession = @import("../precession.zig");
    // 2010-01-04 02:00, from J2000, as computed by a Digistar II.
    const turn = mat.transpose(precession.toJ2000(clock.centuriesAt(2455200.5 + 2.0 / 24.0)));
    const wanted = mat.Mat{
        .{ 9.99997022e-01, -2.23812548e-03, -9.72515956e-04 },
        .{ 2.23812548e-03, 9.99997495e-01, -1.08832671e-06 },
        .{ 9.72515956e-04, -1.08828927e-06, 9.99999527e-01 },
    };
    for (turn, wanted) |row, wanted_row| for (row, wanted_row) |value, right| try testing.expectApproxEqAbs(right, value, 3e-7);
}

// By its orbit in the JPL Small-Body Database.
test "sky: Hyakutake is nearest to the Sun on 1996-05-01, 9:31 PM" {
    const sky: Sky = .{};
    const at = 2450204.8964713;
    const near = vec.length(sky.position(.comet2, at)) * physical.light_year / 149597870700.0;
    try testing.expectApproxEqAbs(@as(f64, 0.2301), near, 0.0002);
    for ([_]f64{ -0.1, 0.1 }) |days| try testing.expect(vec.length(sky.position(.comet2, at + days)) > vec.length(sky.position(.comet2, at)));
}

test "sky: the usual asteroids are near their true places" {
    const sky: Sky = .{};
    // Astronomical units, on the ecliptic of J2000.
    for (reference.minor_places) |place| {
        const name, const jed, const wanted = place;
        const got = sky.position(name, jed);
        const right = @import("../ecliptic.zig").toEquator(wanted);
        errdefer std.debug.print("{t} at {d}: {d:.4} degrees\n", .{ name, jed, apart(got, right) });
        try testing.expect(apart(got, right) < 0.06);
    }
}

test "sky: every body has a place, at far dates too" {
    const sky: Sky = .{};
    for (std.enums.values(Name)) |name| for ([_]f64{ 0, 2451545, 4e6 }) |jed| {
        for (sky.position(name, jed)) |part| try testing.expect(std.math.isFinite(part));
    };
}

test "slots: written and read again" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var slots: SmallBodies = .{};
    slots.list[2] = .{ .orbit = .{ .epoch_mjd_jpl = Orbit.mjdJplOf(2451545.25), .inclination = -3, .lan = 1e-7, .lop = 0, .sma = 0.01, .period = 0.1, .ecc = 0, .mean_lon = 12.5, .parent = .jupiter }, .radius = 3, .notes = "a \"new\" moon, mine" };
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const file = try arena.allocator().print(".zig-cache/tmp/{s}/planets.csv", .{tmp.sub_path});
    try slots.save(testing.io, file);
    const again: SmallBodies = try .load(arena.allocator(), testing.io, file);
    try testing.expectEqual(null, again.problem);
    for (slots.list, again.list, 0..) |a, b, i| {
        try testing.expectEqual(a.orbit, b.orbit);
        try testing.expectEqual(a.radius, b.radius);
        if (i != 2) try testing.expectEqualStrings(a.notes, b.notes);
    }
    try testing.expectEqualStrings("a 'new' moon, mine", again.list[2].notes);
    // It goes around its planet.
    const sky: Sky = .{ .slots = again };
    const off = vec.length(vec.sub(sky.position(.asteroid3, 2455000), sky.position(.jupiter, 2455000))) * physical.light_year;
    try testing.expectApproxEqRel(@as(f64, 1495978700), off, 1e-4);
    const none: SmallBodies = try .load(arena.allocator(), testing.io, "no/such.csv");
    try testing.expectEqual(null, none.problem);
}

test "slots: a file of version 1.0 is read" {
    const slots: SmallBodies = .parse("name,parent,epoch_jd,inclination_deg,node_deg,perihelion_longitude_deg,axis_au,period_years,eccentricity,mean_longitude_deg,radius_m\n" ++
        "comet1,sun,2451546,1,2,3,4,5,0.5,6,7\n", "some.csv");
    try testing.expectEqual(null, slots.problem);
    const slot = slots.list[SmallBodies.indexOf(.comet1).?];
    try testing.expectEqual(Orbit{ .epoch_mjd_jpl = 1, .inclination = 1, .lan = 2, .lop = 3, .sma = 4, .period = 5, .ecc = 0.5, .mean_lon = 6 }, slot.orbit);
    try testing.expectEqual(@as(f64, 7), slot.radius);
}

test "slots: lines that cannot be used" {
    const head = "name,parent,epoch_jd,inc_deg,lan_deg,lop_deg,sma_au,period_tropyears,ecc,mean_lon_deg,radius_m\n";
    const slots: SmallBodies = .parse(head ++
        "comet1,sun,2451545,1,2,3,4,5,0.5,6,7\n" ++ // This one can.
        "comet2,comet1,2451545,1,2,3,4,5,0.5,6,7\n" ++
        "comet3,sun,2451545,1,2,3,4,5,1.5,6,7\n" ++
        "comet4,sun,2451545,1,2,3,,5,0.5,6,7\n" ++
        "earth,sun,2451545,1,2,3,4,5,0.5,6,7\n", "some.csv");
    try testing.expectEqual(@as(f64, 4), slots.list[SmallBodies.indexOf(.comet1).?].orbit.sma);
    try testing.expectEqual(SmallBodies.defaults[SmallBodies.indexOf(.comet2).?].orbit, slots.list[SmallBodies.indexOf(.comet2).?].orbit);
    try testing.expectEqual(@as(u32, 4), slots.problem.?.lines.count);
    try testing.expectEqual(@as(u32, 3), slots.problem.?.lines.first);
}
