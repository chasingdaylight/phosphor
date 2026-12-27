const std = @import("std");
const physical = @import("../../constants/physical.zig");
const vec = @import("../../render/vec.zig");
const Csv = @import("../Csv.zig");
const Model = @import("../../model/Model.zig");
const Stars = @import("../Stars.zig");

// cspell:ignore ceti orionis

const testing = std.testing;

// Made up, except for the catalog numbers.
const table =
    \\hr,hd,sao,gc,flamsteed,bayer,bayer_index,constellation,ra_deg,dec_deg,distance_ly,vmag,vx,vy,vz,name,name_2,chinese
    \\2491,48915,151881,8833,9,1,,CMa,90,30,2,-1.5,1,2,3,Sirius,Dog Star,天狼星
    \\509,10700,147986,2050,52,19,,Cet,56,34,8,3.5,,,,Two Words,,
    \\1,3,36042,46,,,,,52,35,13,6.5,0,0,0
    \\2,,,,,,,,45,35,not known,1,0,0,0
    \\1543,30652,112106,5875,1,16,3,Ori,0,0,1,3.2,0,0,0
    \\1544,1,1,1,2,16,2,Ori,0,90,1,4.3,0,0,0
;

test "csv: columns by name, quotes, empty lines" {
    var csv: Csv = .init("a,b,c\r\n\r\n1,\"x, y\",3\r\n,,nan\r\n");
    try testing.expect(csv.next());
    try testing.expectEqual(@as(u32, 3), csv.line);
    try testing.expectEqualStrings("x, y", csv.text("b"));
    try testing.expectEqual(3, csv.number("c").?);
    try testing.expectEqualStrings("", csv.text("d"));
    try testing.expect(csv.next());
    try testing.expectEqual(null, csv.number("c"));
    try testing.expect(!csv.next());
}

test "stars: by name, number and letter" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const stars: Stars = try .parse(arena.allocator(), table);
    try testing.expectEqual(@as(usize, 5), stars.list.len);
    for ([_]struct { []const u8, ?u32 }{
        .{ "sirius", 2491 },    .{ "dog star", 2491 }, .{ "TWO words", 509 }, .{ "bs 509", 509 },     .{ "hd 3", 1 },
        .{ "sao 147986", 509 }, .{ "tau cet", 509 },   .{ "tau ceti", 509 },  .{ "alpha cma", 2491 },
        // The brightest of several.
        .{ "pi orionis", 1543 },
        .{ "2 ori", 1544 },     .{ "bs 9999", null },  .{ "bs 0", null },     .{ "gamma cet", null }, .{ "vega", null },
        .{ "x y", null },
        .{ "天狼星", 2491 },
    }) |case| {
        errdefer std.debug.print("{s}\n", .{case[0]});
        const found = stars.find(case[0]);
        try testing.expectEqual(case[1], if (found) |star| star.hr else null);
    }
    const sirius = stars.find("sirius").?;
    for ([3]f64{ 0, @sqrt(3.0), 1 }, sirius.place) |wanted, got| try testing.expectApproxEqAbs(wanted, got, 1e-12);
    try testing.expectEqual([3]f64{ 1, 2, 3 }, sirius.velocity);
}

/// Degrees, light years, a magnitude, and arc seconds per year.
const famous = [_]struct { name: []const u8, ra: f64, dec: f64, distance: f64, magnitude: f64, motion: f64 }{
    .{ .name = "sirius", .ra = 101.287, .dec = -16.716, .distance = 8.6, .magnitude = -1.46, .motion = 1.34 },
    .{ .name = "vega", .ra = 279.235, .dec = 38.784, .distance = 25, .magnitude = 0.03, .motion = 0.35 },
    .{ .name = "arcturus", .ra = 213.915, .dec = 19.182, .distance = 36.7, .magnitude = -0.05, .motion = 2.28 },
    .{ .name = "alpha centauri", .ra = 219.90, .dec = -60.835, .distance = 4.37, .magnitude = 0, .motion = 3.7 },
    .{ .name = "procyon", .ra = 114.825, .dec = 5.225, .distance = 11.46, .magnitude = 0.36, .motion = 1.26 },
    .{ .name = "altair", .ra = 297.696, .dec = 8.868, .distance = 16.7, .magnitude = 0.77, .motion = 0.66 },
    .{ .name = "aldebaran", .ra = 68.980, .dec = 16.509, .distance = 66, .magnitude = 0.87, .motion = 0.2 },
    .{ .name = "capella", .ra = 79.172, .dec = 45.998, .distance = 42.8, .magnitude = 0.08, .motion = 0.43 },
    .{ .name = "61 cyg", .ra = 316.73, .dec = 38.745, .distance = 11.4, .magnitude = 5.2, .motion = 5.2 },
    .{ .name = "tau ceti", .ra = 26.017, .dec = -15.937, .distance = 11.9, .magnitude = 3.5, .motion = 1.92 },
    .{ .name = "bs 4550", .ra = 178.245, .dec = 37.719, .distance = 29.8, .magnitude = 6.45, .motion = 7.05 },
};

/// Largest factor by which an estimated distance may be too near or too far.
const most_off = 2;

test "stars: the famous ones are where they should be" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const stars: Stars = try .init(arena.allocator());
    for (famous) |it| {
        errdefer std.debug.print("{s}\n", .{it.name});
        const star = stars.find(it.name).?;
        const distance = vec.length(star.place);
        const way = vec.scale(star.place, 1 / distance);
        try testing.expectApproxEqAbs(it.ra, @mod(std.math.radiansToDegrees(std.math.atan2(way[1], way[0])), 360), 0.006);
        try testing.expectApproxEqAbs(it.dec, std.math.radiansToDegrees(std.math.asin(way[2])), 0.003);
        // Estimated, not measured.
        errdefer std.debug.print("{d} ly for {d}\n", .{ distance, it.distance });
        try testing.expect(@max(distance / it.distance, it.distance / distance) < most_off);
        try testing.expectApproxEqAbs(it.magnitude, star.magnitude, 0.4);
        const across = vec.sub(star.velocity, vec.scale(way, vec.dot(star.velocity, way)));
        try testing.expectApproxEqRel(it.motion, vec.length(across) / distance / 1000 / physical.arc_second, 0.06);
    }
    // Polaris is near the pole.
    try testing.expect(vec.normalize(stars.find("polaris").?.place).?[2] > @cos(std.math.degreesToRadians(0.75)));
}

test "stars: each has a number, a place and a speed that can be" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const stars: Stars = try .init(arena.allocator());
    var seen: std.AutoHashMapUnmanaged(u32, void) = .empty;
    for (stars.list) |star| {
        try testing.expect(star.hd > 0 and star.hr > 0);
        try testing.expect(!(try seen.getOrPut(arena.allocator(), star.hd)).found_existing);
        const distance = vec.length(star.place);
        try testing.expect(distance > 3 and distance < 5001);
        // Light years in 1000 years; 1 is 300 km/s.
        try testing.expect(vec.length(star.velocity) < 1.2);
        try testing.expect(star.magnitude > -1.7 and star.magnitude < 11);
    }
}

test "stars: the built-in ones" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const stars: Stars = try .init(arena.allocator());
    try testing.expectEqual(@as(usize, 9096), stars.list.len);
    for ([_]struct { []const u8, u32 }{ .{ "vega", 7001 }, .{ "織女星", 7001 }, .{ "ベガ", 7001 }, .{ "alpha cma", 2491 }, .{ "61 cyg", 8085 }, .{ "天大将军一", 603 }, .{ "五車五", 1791 }, .{ "五車二", 1708 }, .{ "河鼓一", 7602 }, .{ "rigel kent", 5459 }, .{ "zuben el genubi", 5603 }, .{ "시리우스", 2491 } }) |case| {
        errdefer std.debug.print("{s}\n", .{case[0]});
        try testing.expectEqual(case[1], stars.find(case[0]).?.hr);
    }
    // Every name belongs to an existing star, and to that one only.
    for (stars.names) |it| try testing.expectEqual(it.hd, stars.find(it.name).?.hd);
    // The first English one is the name approved by the IAU.
    for (stars.names) |it| {
        if (it.hd == 52089 and std.mem.eql(u8, it.language, Stars.english)) break try testing.expectEqualStrings("Adhara", it.name);
    } else return error.TestUnexpectedResult;
}

test "stars: every constellation has its names" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const stars: Stars = try .init(arena.allocator());
    var known: std.StringHashMapUnmanaged(void) = .empty;
    var csv: Csv = .init(@embedFile("../../data/constellations.csv"));
    while (csv.next()) {
        try testing.expect(csv.text("latin").len > 0 and csv.text("english").len > 0);
        try testing.expect(csv.text("chinese").len > 0 and csv.text("japanese").len > 0 and csv.text("korean").len > 0);
        try known.put(arena.allocator(), try std.ascii.allocUpperString(arena.allocator(), csv.text("name")), {});
    }
    try testing.expectEqual(@as(u32, 88), known.count());
    for (stars.list) |star| if (star.constellation.len > 0 and !known.contains(try std.ascii.allocUpperString(arena.allocator(), star.constellation))) {
        std.debug.print("{s}\n", .{star.constellation});
        return error.TestUnexpectedResult;
    };
}

/// The place of a star in the object library: with a tenth of the seconds of
/// its right ascension, and at another distance.
fn inLibrary(star: *const Stars.Star) vec.Vec {
    const way = vec.normalize(star.place).?;
    const time = @mod(std.math.atan2(way[1], way[0]) / std.math.tau * 86400, 86400);
    const minute = 60 * @floor(time / 60);
    const ra = (minute + (time - minute) / 10) / 86400 * std.math.tau;
    const flat = @sqrt(1 - way[2] * way[2]);
    return vec.scale(.{ flat * @cos(ra), flat * @sin(ra), way[2] }, 50);
}

fn modelOf(points: []const vec.Vec) !Model {
    var model: Model = .init(testing.allocator);
    errdefer model.deinit();
    model.records = try model.arena.allocator().alloc(Model.Record, points.len);
    for (model.records, points) |*record, place| record.* = .{ .kind = .dot, .point = .{ .pos = place, .brightness = 1 } };
    return model;
}

test "stars: the points of the library are moved to the stars" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const stars: Stars = try .init(arena.allocator());
    const aldebaran = stars.find("aldebaran").?;
    const there = inLibrary(aldebaran);
    // 4h 35m 5.5s, for 4h 35m 55.2s.
    try testing.expectApproxEqAbs(@as(f64, 68.773), std.math.radiansToDegrees(std.math.atan2(there[1], there[0])), 1e-3);
    const off = vec.add(there, .{ 0, 0, 0.1 });
    const tiny = vec.scale(there, 1e-10);
    var model = try modelOf(&.{ there, off, tiny, .{ 0, 0, 0 } });
    defer model.deinit();
    stars.correct(&model);
    for ([_]vec.Vec{ aldebaran.place, off, tiny, .{ 0, 0, 0 } }, model.records) |wanted, record| try testing.expectEqual(wanted, record.point.pos);
}

test "stars: the whole library is moved, each star to its own place or that of its companion" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const stars: Stars = try .init(arena.allocator());
    const points = try arena.allocator().alloc(vec.Vec, stars.list.len);
    for (points, stars.list) |*point, *star| point.* = inLibrary(star);
    var model = try modelOf(points);
    defer model.deinit();
    stars.correct(&model);
    for (model.records, stars.list) |record, star| {
        const apart = vec.length(vec.sub(vec.normalize(record.point.pos).?, vec.normalize(star.place).?));
        try testing.expect(apart < physical.arc_second);
    }
}

test "stars: a model with few points near stars stays as it is" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const stars: Stars = try .init(arena.allocator());
    var points: [40]vec.Vec = @splat(.{ 100, 0, 3 });
    points[7] = inLibrary(stars.find("vega").?);
    var model = try modelOf(&points);
    defer model.deinit();
    stars.correct(&model);
    for (points, model.records) |wanted, record| try testing.expectEqual(wanted, record.point.pos);
}
