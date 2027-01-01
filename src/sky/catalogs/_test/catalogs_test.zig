const std = @import("std");
const physical = @import("../../../constants/physical.zig");
const vec = @import("../../../render/vec.zig");
const Stars = @import("../../Stars.zig");
const Entry = @import("../Entry.zig");
const load = @import("../load.zig");
const merge = @import("../merge.zig").merge;
const Source = @import("../source.zig").Source;

// cspell:ignore bnothing spect

const testing = std.testing;

// Made up, in the forms of the catalogs.
const hyg =
    \\"id","hip","hd","hr","proper","ra","dec","dist","pmra","pmdec","rv","mag","spect"
    \\0,,,,Sol,0.0,0.0,0.0,0.0,0.0,0.0,-26.7,G2V
    \\1,5,48915,2491,Sirius,6,30,2,1000,-2000,-8,-1.4,"A1, V"
    \\2,6,7,,"",1.5,-10,100000,,,0,5,
;
const no_values: [54]u8 = @splat('|');
const blanks: [100]u8 = @splat(' ');
const bars = "H|1| |06 00 00|+30 00 00|-1.40| |H|090.0|+30.0| |500.00|1000.00|-2000.00|1|1|2.00|" ++ no_values ++ "48915|||||A1V|\n" ++
    "H|2| |00 00 00|+30 00 00| 7.00| |H|000.0|+30.0| |   1.00|   1.00|    1.00|1|1|0.90|" ++ no_values ++ "|||||F5|\n";
const tabs = "#\n#INFO\n\nHIP\tHD\tVmag\tRAICRS\tDEICRS\tPlx\te_Plx\tpmRA\tpmDE\tSpType\n \t \tmag\tdeg\tdeg\tmas\tmas\tmas/yr\tmas/yr\t \n" ++
    "---\t---\t---\t---\t---\t---\t---\t---\t---\t---\n  1\t 48915\t-1.40\t090.0\t+30.0\t 500.0\t2.0\t1000.0\t-2000.0\tA1V  \n";
const gaia =
    \\source_id,ra,dec,parallax,parallax_error,pmra,pmdec,radial_velocity,phot_g_mean_mag,bp_rp
    \\1,90,30,500,1,1000,-2000,-8,5.0,0.7
    \\2,91,30,,,,,,5.0,
;

test "catalogs: each is read in its own form" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    for ([_]struct { Source, []const u8, usize, f64 }{
        .{ .hyg, hyg, 2, 2000 },
        .{ .hipparcos, bars, 2, physical.hipparcos_epoch },
        .{ .hipparcos, tabs, 1, physical.hipparcos_epoch },
        .{ .gaia, gaia, 2, physical.gaia_epoch },
    }) |case| {
        errdefer std.debug.print("{t}\n", .{case[0]});
        const list = try case[0].read(arena.allocator(), case[1]);
        try testing.expectEqual(case[2], list.len);
        const star = list[0];
        if (case[0] != .gaia) try testing.expectEqual(48915, star.hd);
        // Two parsecs.
        try testing.expectApproxEqAbs(6.523, star.distance.?, 0.001);
        // Its place in the year 2000.
        const years = 2000 - case[3];
        try testing.expectApproxEqAbs(30 - 2 * years / 3600, std.math.radiansToDegrees(star.dec), 1e-9);
        try testing.expectApproxEqAbs(90 + years / 3600 / @cos(std.math.degreesToRadians(30.0)), std.math.radiansToDegrees(star.ra), 1e-9);
        try testing.expectApproxEqAbs(-2 * physical.arc_second, star.motion.?[1], 1e-15);
        for (list[1..]) |other| try testing.expectEqual(null, other.distance);
        if (case[0] == .gaia) try testing.expectEqual(null, list[1].motion);
    }
    for ([_]Source{ .hyg, .gaia, .hipparcos, .yale, .sao }) |source| {
        try testing.expectError(error.NotThisCatalog, source.read(arena.allocator(), "<!doctype html>\n<html>not found</html>\n"));
        try testing.expectError(error.NotThisCatalog, source.read(arena.allocator(), ""));
    }
}

test "catalogs: the columns of the Yale catalog" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var line: [197]u8 = @splat(' ');
    for ([_]struct { usize, []const u8 }{
        .{ 1, "2491" },   .{ 5, " 9Alp CMa" },      .{ 26, " 48915" },     .{ 76, "064508.9-164258" }, .{ 103, "-1.46" },
        .{ 128, "A1Vm" }, .{ 149, "-0.553-1.205" }, .{ 162, "+.375-008" },
    }) |it| @memcpy(line[it[0] - 1 ..][0..it[1].len], it[1]);
    const gone = "  92" ++ blanks;
    const list = try Source.yale.read(arena.allocator(), line ++ "\r\n" ++ gone ++ "\n");
    try testing.expectEqual(1, list.len);
    const star = list[0];
    try testing.expectEqual(2491, star.hr);
    try testing.expectEqual(48915, star.hd);
    try testing.expectApproxEqAbs(101.287, std.math.radiansToDegrees(star.ra), 0.001);
    try testing.expectApproxEqAbs(-16.716, std.math.radiansToDegrees(star.dec), 0.001);
    try testing.expectApproxEqAbs(8.70, star.distance.?, 0.01);
    try testing.expectEqual(-1.46, star.magnitude.?);
    try testing.expectEqual(-8, star.radial_velocity.?);
    try testing.expectEqualStrings("A1Vm", star.spectral);
}

test "catalogs: packed files, and too short ones" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    try testing.expectError(error.TooFewStars, load.entries(arena.allocator(), .hyg, hyg));
    try testing.expectError(error.BadGzip, load.entries(arena.allocator(), .hyg, "\x1f\x8bnothing"));
}

test "catalogs: the stars take their values and keep their names" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const stars: Stars = try .init(arena.allocator());
    const vega = stars.find("vega").?;
    const sirius = stars.find("sirius").?;
    const deneb = stars.find("deneb").?;
    const at = struct {
        fn of(star: *const Stars.Star) Entry {
            const way = vec.normalize(star.place).?;
            return .{ .ra = std.math.atan2(way[1], way[0]), .dec = std.math.asin(way[2]) };
        }
    }.of;
    var by_number = at(vega);
    by_number.hd = vega.hd;
    by_number.distance = 30;
    by_number.magnitude = 1;
    by_number.motion = .{ 0, 0 };
    by_number.radial_velocity = 299.792458;
    var by_place = at(sirius);
    by_place.magnitude = sirius.magnitude + 0.5;
    by_place.dec += 5 * physical.arc_second;
    // The number of Deneb, but somewhere else.
    var wrong = at(sirius);
    wrong.dec += 0.5;
    wrong.hd = deneb.hd;
    const merged = try merge(arena.allocator(), &stars, &.{ wrong, by_place, by_number });
    try testing.expectEqual(2, merged.matched);
    try testing.expectEqual(stars.list.len, merged.stars.list.len);
    const now = merged.stars.find("vega").?;
    try testing.expectApproxEqAbs(30, vec.length(now.place), 1e-9);
    // As fast as light: 1000 light years in 1000 years.
    try testing.expectApproxEqRel(1, vec.length(now.velocity), 1e-4);
    try testing.expectEqual(1, now.magnitude);
    try testing.expectEqualStrings(vega.spectral, now.spectral);
    const same = merged.stars.find("sirius").?;
    try testing.expectApproxEqAbs(vec.length(sirius.place), vec.length(same.place), 1e-9);
    try testing.expectApproxEqAbs(sirius.magnitude + 0.5, same.magnitude, 1e-9);
    try testing.expectEqual(deneb.place, merged.stars.find("deneb").?.place);
}
