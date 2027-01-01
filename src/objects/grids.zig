//! Reference lines in the sky, with their marks and labels, so far away that
//! nobody gets nearer to them. The places and distances of the marks and
//! labels are as on the Digistar; the letters are of the same font.
const std = @import("std");
const grids_constants = @import("../constants/grids.zig");
const physical = @import("../constants/physical.zig");
const sun = @import("../constants/sun.zig");
const Model = @import("../model/Model.zig");
const mat = @import("../render/mat.zig");
const vec = @import("../render/vec.zig");
const calendar = @import("../show/calendar.zig");
const ecliptic = @import("../sky/ecliptic.zig");
const Pen = @import("Pen.zig");

const Error = error{OutOfMemory};
const radians = std.math.degreesToRadians;
const distance = grids_constants.distance;
const tick = grids_constants.tick;
const letter = grids_constants.letter;

/// A grid of longitude and latitude, seen from inside, in degrees. `to_sky`
/// turns it to its place in the sky.
const Grid = struct {
    pen: *Pen,
    to_sky: mat.Mat = mat.identity,
    distance: f64 = distance.lines,
    letter_distance: f64 = distance.letters,
    letter_width: f64 = letter.width,

    fn at(grid: Grid, longitude: f64, latitude: f64) vec.Vec {
        return vec.scale(mat.apply(grid.to_sky, vec.direction(radians(longitude), radians(latitude))), grid.distance);
    }

    fn parallel(grid: Grid, latitude: f64) Error!void {
        const degrees_per_piece = 3;
        for (0..360 / degrees_per_piece + 1) |i| {
            const place = grid.at(degrees_per_piece * @as(f64, @floatFromInt(i)), latitude);
            try if (i == 0) grid.pen.move(place) else grid.pen.draw(place);
        }
    }

    fn meridian(grid: Grid, longitude: f64, from: f64, to: f64) Error!void {
        const degrees_per_piece = 3;
        const pieces: usize = @intFromFloat(@round((to - from) / degrees_per_piece));
        for (0..pieces + 1) |i| {
            const place = grid.at(longitude, from + degrees_per_piece * @as(f64, @floatFromInt(i)));
            try if (i == 0) grid.pen.move(place) else grid.pen.draw(place);
        }
    }

    fn tickAcrossParallel(grid: Grid, longitude: f64, latitude: f64, size: f64) Error!void {
        try grid.pen.line(grid.at(longitude, latitude - size), grid.at(longitude, latitude + size));
    }

    fn tickAcrossMeridian(grid: Grid, longitude: f64, latitude: f64, size: f64) Error!void {
        const wide = size / @cos(radians(latitude));
        try grid.pen.line(grid.at(longitude - wide, latitude), grid.at(longitude + wide, latitude));
    }

    /// Upright for a viewer with the grid north up, where longitudes grow to the
    /// left.
    fn label(grid: Grid, text: []const u8, longitude: f64, latitude: f64) Error!void {
        const center = vec.scale(grid.at(longitude, latitude), grid.letter_distance / grid.distance);
        const angle = radians(longitude);
        const right = mat.apply(grid.to_sky, .{ @sin(angle), -@cos(angle), 0 });
        const up = mat.apply(grid.to_sky, .{ -@sin(radians(latitude)) * @cos(angle), -@sin(radians(latitude)) * @sin(angle), @cos(radians(latitude)) });
        try grid.pen.write(text, center, vec.scale(right, grid.letter_distance * radians(grid.letter_width)), vec.scale(up, grid.letter_distance * radians(letter.height)));
    }

    fn number(grid: Grid, comptime form: []const u8, value: i64, longitude: f64, latitude: f64) Error!void {
        var buffer: [24]u8 = undefined;
        try grid.label(std.mem.print(&buffer, form, .{value}) catch unreachable, longitude, latitude);
    }
};

/// Declination every 15 degrees, and right ascension every hour with a mark
/// every 10 minutes. Every sixth hour has a mark every 3 degrees and the
/// declinations, without a sign.
pub fn celestial(gpa: std.mem.Allocator) Error!Model {
    var pen: Pen = .init(gpa);
    errdefer pen.deinit();
    const grid: Grid = .{ .pen = &pen };
    // From a line to the first letter of its label.
    const gap = 0.9;
    for (1..12) |i| try grid.parallel(15 * (@as(f64, @floatFromInt(i)) - 6));
    for (0..24) |hour| {
        const longitude = physical.degrees_per_hour * @as(f64, @floatFromInt(hour));
        try grid.meridian(longitude, -75, 75);
        for (1..6) |i| try grid.tickAcrossParallel(longitude + 2.5 * @as(f64, @floatFromInt(i)), 0, if (i % 2 == 0) tick.large else tick.small);
        const digits: f64 = if (hour < 10) 1 else 2;
        try grid.number("{d}", @intCast(hour), longitude + gap + digits * letter.width / 2, letter.off);
        if (hour % 6 != 0) continue;
        for (0..51) |i| if (i % 5 != 0) try grid.tickAcrossMeridian(longitude, 3 * @as(f64, @floatFromInt(i)) - 75, tick.large);
        for (1..12) |i| if (i != 6) {
            const latitude = 15 * (@as(f64, @floatFromInt(i)) - 6);
            const middle = latitude + letter.off;
            try grid.number("{d}", @intFromFloat(@abs(latitude)), longitude - (gap + 0.22 + letter.width) / @cos(radians(middle)), middle);
        };
    }
    // Three short rays around each pole.
    for ([_]f64{ 88, -88 }) |latitude| for (0..3) |i| {
        try grid.tickAcrossParallel(120 * @as(f64, @floatFromInt(i)), latitude, tick.large);
    };
    return pen.finish();
}

/// From the horizon in the north over the zenith to the south and around,
/// with a mark every 3 degrees and a longer one every 15. For the space of
/// the theater, where +y is up and -z is south.
pub fn meridian(gpa: std.mem.Allocator) Error!Model {
    var pen: Pen = .init(gpa);
    errdefer pen.deinit();
    try pen.circle(.{ 0, 0, 0 }, .{ 0, 0, distance.lines }, .{ 0, distance.lines, 0 }, 120);
    for (0..120) |i| {
        const angle = radians(3 * @as(f64, @floatFromInt(i)));
        const place: vec.Vec = .{ 0, distance.lines * @sin(angle), distance.lines * @cos(angle) };
        const half = distance.lines * radians(@as(f64, if (i % 5 == 0) tick.large else tick.small));
        try pen.line(vec.add(place, .{ -half, 0, 0 }), vec.add(place, .{ half, 0, 0 }));
    }
    return pen.finish();
}

/// The letters N, S, E, and W above the horizon, in the same space, beside
/// the lines that `meridian` and a prime vertical would have there. N and S
/// are also below it, upside down: they are upright when the sky has been
/// turned until that half is the upper one.
pub fn cardinal(gpa: std.mem.Allocator) Error!Model {
    var pen: Pen = .init(gpa);
    errdefer pen.deinit();
    const aside = radians(2.7);
    for ([_]struct { []const u8, [2]f64, f64 }{
        .{ "N", .{ 0, 1 }, 9 }, .{ "S", .{ 0, -1 }, 9 }, .{ "E", .{ -1, 0 }, 9.9 }, .{ "W", .{ 1, 0 }, 9.9 },
    }) |it| {
        const x, const z = it[1];
        const altitude = radians(it[2]);
        // N and S are west of their lines, E and W north of them.
        const middle: vec.Vec = .{ x * @cos(altitude) + @abs(z) * aside, @sin(altitude), z * @cos(altitude) + @abs(x) * aside };
        const center = vec.scale(middle, distance.letters / vec.length(middle));
        // To the right of the viewer.
        const right: vec.Vec = .{ -z, 0, x };
        const up = vec.cross(right, .{ x * @cos(altitude), @sin(altitude), z * @cos(altitude) });
        const wide = vec.scale(right, distance.letters * radians(letter.wide));
        const high = vec.scale(up, distance.letters * radians(letter.height));
        try pen.write(it[0], center, wide, high);
        if (z != 0) try pen.write(it[0], halfTurn(center), halfTurn(wide), halfTurn(high));
    }
    return pen.finish();
}

/// About the line from north to south.
fn halfTurn(v: vec.Vec) vec.Vec {
    return .{ -v[0], -v[1], v[2] };
}

/// Turns ecliptic longitude and latitude to the equator.
fn fromEcliptic() mat.Mat {
    return mat.transpose(.{ ecliptic.toEquator(.{ 1, 0, 0 }), ecliptic.toEquator(.{ 0, 1, 0 }), ecliptic.toEquator(.{ 0, 0, 1 }) });
}

/// `JAN` to `DEC`.
const months = names: {
    var made: [physical.days_in_month.len][3]u8 = undefined;
    for (&made, std.enums.values(calendar.Month)) |*short, month| {
        for (short, @tagName(month)[0..3]) |*capital, small| capital.* = std.ascii.toUpper(small);
    }
    break :names made;
};

/// Where the Sun is on the ecliptic, in degrees, as many days after J2000.
fn sunLongitude(days: f64) f64 {
    const anomaly = radians(sun.anomaly + sun.anomaly_per_day * days);
    return sun.mean_longitude + sun.mean_longitude_per_day * days + sun.center[0] * @sin(anomaly) + sun.center[1] * @sin(2 * anomaly);
}

/// The yearly path of the Sun: a mark for each day, a longer one at the start
/// of a month, and the names of the months. The marks alone show the line.
pub fn eclipticPath(gpa: std.mem.Allocator) Error!Model {
    var pen: Pen = .init(gpa);
    errdefer pen.deinit();
    const grid: Grid = .{ .pen = &pen, .to_sky = fromEcliptic(), .letter_width = letter.wide };
    var day: f64 = 0;
    for (&months, physical.days_in_month) |*month, days| {
        const count: f64 = @floatFromInt(days);
        for (0..days) |i| {
            try grid.tickAcrossParallel(sunLongitude(day + @as(f64, @floatFromInt(i))), 0, if (i == 0) tick.large else tick.day);
        }
        try grid.label(month, sunLongitude(day + count / 2), letter.month_off);
        day += count;
    }
    return pen.finish();
}

/// The middle plane of the galaxy: a mark every degree, and a longer one with
/// a number every 30. The marks alone show the line.
pub fn galacticEquator(gpa: std.mem.Allocator) Error!Model {
    var pen: Pen = .init(gpa);
    errdefer pen.deinit();
    const pole = vec.direction(radians(physical.galaxy.pole_ra), radians(physical.galaxy.pole_dec));
    const center = vec.direction(radians(physical.galaxy.center_ra), radians(physical.galaxy.center_dec));
    const grid: Grid = .{ .pen = &pen, .to_sky = mat.transpose(.{ center, vec.cross(pole, center), pole }), .distance = distance.galaxy, .letter_distance = distance.galaxy };
    for (0..360) |i| {
        const longitude: f64 = @floatFromInt(i);
        try grid.tickAcrossParallel(longitude, 0, if (i % 30 == 0) tick.large else tick.small);
        if (i % 30 == 0) try grid.number("{d}", @intCast(i), longitude, 2.93);
    }
    return pen.finish();
}

/// The two circles on which the celestial poles move. The numbers are years
/// before and after 2000: 0, 5000, and 10000.
pub fn precessionCircles(gpa: std.mem.Allocator) Error!Model {
    var pen: Pen = .init(gpa);
    errdefer pen.deinit();
    const grid: Grid = .{ .pen = &pen, .to_sky = fromEcliptic(), .letter_width = letter.wide };
    const latitude = 90 - std.math.radiansToDegrees(physical.obliquity);
    for ([_]f64{ 1, -1 }) |side| {
        try grid.parallel(side * latitude);
        for ([_]i64{ -10000, -5000, 0, 5000, 10000 }) |years| {
            // In 2000, the north pole is at longitude 90, the south pole at 270.
            const longitude = side * 90 - 360 * @as(f64, @floatFromInt(years)) / physical.precession.period;
            try grid.tickAcrossParallel(longitude, side * latitude, tick.small);
            try grid.number("{d}", @intCast(@abs(years)), longitude, side * (latitude + letter.off));
        }
    }
    return pen.finish();
}
