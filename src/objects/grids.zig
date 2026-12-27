//! Reference lines in the sky, with their marks and labels. All are so far
//! away that nobody gets nearer to them.
const std = @import("std");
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

/// In light years.
pub const distance = 1e9;

/// In degrees; a tick is that long to either side of its line.
const tick = struct {
    const small = 0.5;
    const large = 1;
};
const letter = struct {
    const width = 1.9;
    const height = 2.7;
    /// Of a label from its line.
    const off = 2.9;
};

/// A grid of longitude and latitude, seen from inside: `to_sky` turns it to
/// where it is in the sky. Angles in degrees.
const Grid = struct {
    pen: *Pen,
    to_sky: mat.Mat = mat.identity,

    fn at(grid: Grid, longitude: f64, latitude: f64) vec.Vec {
        return vec.scale(mat.apply(grid.to_sky, vec.direction(radians(longitude), radians(latitude))), distance);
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

    /// Upright for one who looks at it with the grid's north up, where
    /// longitudes grow to the left.
    fn label(grid: Grid, text: []const u8, longitude: f64, latitude: f64) Error!void {
        const center = grid.at(longitude, latitude);
        const angle = radians(longitude);
        const right = mat.apply(grid.to_sky, .{ @sin(angle), -@cos(angle), 0 });
        const up = mat.apply(grid.to_sky, .{ -@sin(radians(latitude)) * @cos(angle), -@sin(radians(latitude)) * @sin(angle), @cos(radians(latitude)) });
        try grid.pen.write(text, center, vec.scale(right, distance * radians(letter.width)), vec.scale(up, distance * radians(letter.height)));
    }

    fn number(grid: Grid, comptime form: []const u8, value: i64, longitude: f64, latitude: f64) Error!void {
        var buffer: [24]u8 = undefined;
        try grid.label(std.mem.print(&buffer, form, .{value}) catch unreachable, longitude, latitude);
    }
};

/// Declination every 15 degrees with a mark each 3, right ascension every
/// hour with a mark each 10 minutes.
pub fn celestial(gpa: std.mem.Allocator) Error!Model {
    var pen: Pen = .init(gpa);
    errdefer pen.drop();
    const grid: Grid = .{ .pen = &pen };
    for (1..12) |i| try grid.parallel(15 * (@as(f64, @floatFromInt(i)) - 6));
    for (0..24) |hour| {
        const longitude = physical.degrees_per_hour * @as(f64, @floatFromInt(hour));
        // Only four lines meet at the poles.
        const top: f64 = if (hour % 6 == 0) 90 else 75;
        try grid.meridian(longitude, -top, top);
        for (0..51) |i| if (i % 5 != 0) try grid.tickAcrossMeridian(longitude, 3 * @as(f64, @floatFromInt(i)) - 75, tick.small);
        for (1..6) |i| try grid.tickAcrossParallel(longitude + 2.5 * @as(f64, @floatFromInt(i)), 0, tick.small);
        try grid.number("{d}H", @intCast(hour), longitude - 2.6, letter.off);
        if (hour % 6 != 0) continue;
        for (1..12) |i| if (i != 6) {
            const latitude = 15 * (@as(f64, @floatFromInt(i)) - 6);
            try grid.number("{d}", @intFromFloat(latitude), longitude - 2.6 / @cos(radians(latitude)), latitude + letter.off);
        };
    }
    return pen.finish();
}

/// From the horizon in the north over the zenith to the south and around:
/// a mark each 3 degrees, a longer one each 15. For the theater's own space,
/// where +y is up and -z to the south.
pub fn meridian(gpa: std.mem.Allocator) Error!Model {
    var pen: Pen = .init(gpa);
    errdefer pen.drop();
    try pen.circle(.{ 0, 0, 0 }, .{ 0, 0, distance }, .{ 0, distance, 0 }, 120);
    for (0..120) |i| {
        const angle = radians(3 * @as(f64, @floatFromInt(i)));
        const place: vec.Vec = .{ 0, distance * @sin(angle), distance * @cos(angle) };
        const half = distance * radians(@as(f64, if (i % 5 == 0) tick.large else tick.small));
        try pen.line(vec.add(place, .{ -half, 0, 0 }), vec.add(place, .{ half, 0, 0 }));
    }
    return pen.finish();
}

/// The letters N, S, E and W above the horizon, in the same space.
pub fn cardinal(gpa: std.mem.Allocator) Error!Model {
    var pen: Pen = .init(gpa);
    errdefer pen.drop();
    const altitude = radians(8.0);
    const size = struct {
        const width = 3;
        const height = 3.8;
    };
    for ([_]struct { []const u8, [2]f64 }{
        .{ "N", .{ 0, 1 } }, .{ "S", .{ 0, -1 } }, .{ "E", .{ -1, 0 } }, .{ "W", .{ 1, 0 } },
    }) |it| {
        const x, const z = it[1];
        const center: vec.Vec = .{ x * @cos(altitude), @sin(altitude), z * @cos(altitude) };
        // To the right of one who looks at it.
        const right: vec.Vec = .{ -z, 0, x };
        const up = vec.cross(right, center);
        try pen.write(it[0], vec.scale(center, distance), vec.scale(right, distance * radians(size.width)), vec.scale(up, distance * radians(size.height)));
    }
    return pen.finish();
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
fn sunAt(days: f64) f64 {
    const anomaly = radians(sun.anomaly + sun.anomaly_per_day * days);
    return sun.mean_longitude + sun.mean_longitude_per_day * days + sun.center[0] * @sin(anomaly) + sun.center[1] * @sin(2 * anomaly);
}

/// The Sun's yearly way, with a mark for each day and the months' names.
pub fn sunsWay(gpa: std.mem.Allocator) Error!Model {
    var pen: Pen = .init(gpa);
    errdefer pen.drop();
    const grid: Grid = .{ .pen = &pen, .to_sky = fromEcliptic() };
    try grid.parallel(0);
    var day: f64 = 0;
    for (&months, physical.days_in_month) |*month, days| {
        const count: f64 = @floatFromInt(days);
        for (0..days) |i| {
            const size: f64 = if (i == 0) 2 * tick.large else if ((i + 1) % 10 == 0) tick.large else tick.small;
            try grid.tickAcrossParallel(sunAt(day + @as(f64, @floatFromInt(i))), 0, size);
        }
        try grid.label(month, sunAt(day + count / 2), letter.off);
        day += count;
    }
    return pen.finish();
}

/// The galaxy's middle plane: a mark each degree, a number each 30.
pub fn galacticEquator(gpa: std.mem.Allocator) Error!Model {
    var pen: Pen = .init(gpa);
    errdefer pen.drop();
    const pole = vec.direction(radians(physical.galaxy.pole_ra), radians(physical.galaxy.pole_dec));
    const center = vec.direction(radians(physical.galaxy.center_ra), radians(physical.galaxy.center_dec));
    const grid: Grid = .{ .pen = &pen, .to_sky = mat.transpose(.{ center, vec.cross(pole, center), pole }) };
    try grid.parallel(0);
    for (0..360) |i| {
        const longitude: f64 = @floatFromInt(i);
        try grid.tickAcrossParallel(longitude, 0, if (i % 30 == 0) 2 * tick.large else if (i % 10 == 0) tick.large else tick.small);
        if (i % 30 == 0) try grid.number("{d}", @intCast(i), longitude, 2 * letter.off);
    }
    return pen.finish();
}

/// The years that the circles of the poles are marked with.
const marked = struct {
    const first = -10000;
    const last = 14000;
};

/// The two circles on which the celestial poles move, with the years.
pub fn precessionCircles(gpa: std.mem.Allocator) Error!Model {
    var pen: Pen = .init(gpa);
    errdefer pen.drop();
    const grid: Grid = .{ .pen = &pen, .to_sky = fromEcliptic() };
    const latitude = 90 - std.math.radiansToDegrees(physical.obliquity);
    for ([_]f64{ 1, -1 }) |side| {
        try grid.parallel(side * latitude);
        var year: i64 = marked.first;
        while (year <= marked.last) : (year += 200) {
            // The north pole is at the longitude 90 in 2000, the south pole
            // at 270.
            const longitude = side * 90 - 360 * @as(f64, @floatFromInt(year - 2000)) / physical.precession.period;
            const labeled = @mod(year, 5000) == 0;
            const size: f64 = if (labeled) 2 * tick.large else if (@mod(year, 1000) == 0) tick.large else tick.small;
            try grid.tickAcrossParallel(longitude, side * latitude, size);
            if (labeled) try grid.number("{d}", year, longitude, side * (latitude - 2 * letter.off));
        }
    }
    return pen.finish();
}
