const std = @import("std");
const Bench = @import("Bench.zig");
const calendar = @import("../calendar.zig");
const Moment = @import("../../site/Moment.zig");
const Stage = @import("../Stage.zig");

const testing = std.testing;
const second = 1.0 / 86400.0;

fn jd(words: []const []const u8) f64 {
    return calendar.julianDate(words).?;
}

test "moment: the Julian date, and local hours of the present day" {
    const noon: Moment = .{ .seconds = 946728000, .zone = .{ .fixed = 3600 } };
    try testing.expectEqual(2451545, noon.julianDate());
    // 13:00 local time.
    try testing.expectApproxEqAbs(2451545, noon.julianDateAtHour(13), second / 10.0);
    // It is after midnight there already.
    const late: Moment = .{ .seconds = 946728000 + 11.5 * 3600, .zone = .{ .fixed = 3600 } };
    try testing.expectApproxEqAbs(jd(&.{ "jan", "1", "2000", "23:00" }), late.julianDateAtHour(0), second / 10.0);
    try testing.expect(@abs(Moment.now(testing.io, .computer).zone.offsetAt(0)) <= 14 * 3600);
}

test "calendar: a date as text" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    for ([_]struct { []const []const u8, []const u8 }{
        .{ &.{ "November", "20", "1981", "06:20:49" }, "November 20, 1981 06:20:49" },
        .{ &.{ "feb", "29", "2000" }, "February 29, 2000 00:00:00" },
        .{ &.{ "oct", "4", "1582" }, "October 4, 1582 00:00:00" },
        .{ &.{ "oct", "15", "1582" }, "October 15, 1582 00:00:00" },
        .{ &.{ "jan", "1", "1", "bc" }, "January 1, 1 BC 00:00:00" },
    }) |case| try testing.expectEqualStrings(case[1], try calendar.text(arena.allocator(), jd(case[0])));
}

test "date: now, today, and by a time" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    try bench.typeLine("date now");
    try testing.expectApproxEqAbs(jd(&.{ "nov", "18", "2026", "3:00" }), bench.date(), second / 10.0);
    try bench.typeLine("date today 21:30");
    try testing.expectApproxEqAbs(jd(&.{ "nov", "18", "2026", "4:30" }), bench.date(), second / 10.0);
    // Without a time, it is midnight.
    try bench.typeLine("date today");
    try testing.expectApproxEqAbs(jd(&.{ "nov", "17", "2026", "7:00" }), bench.date(), second / 10.0);
    try testing.expectError(error.BadValue, bench.player.command("date today noon"));
    try bench.typeLine("date today 1 /until +10");
    try bench.player.advance(5);
    try testing.expectApproxEqAbs(jd(&.{ "nov", "17", "2026", "7:30" }), bench.date(), second);
    try bench.player.advance(10);
    try testing.expectApproxEqAbs(jd(&.{ "nov", "17", "2026", "8:00" }), bench.date(), second);
    // The wall clock has gone on.
    try bench.typeLine("da no");
    try testing.expectApproxEqAbs(jd(&.{ "nov", "18", "2026", "3:00:10" }), bench.date(), second / 10.0);
}

test "date: steps, once or again and again" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    try bench.typeLine("date 2451545");
    try bench.typeLine("date step -1");
    try testing.expectEqual(2451544, bench.date());
    try bench.typeLine("date step 1y");
    try testing.expectEqual(2451544 + 365.2425, bench.date());
    try bench.typeLine("date 2451545");
    try bench.typeLine("date step 0.5 days /clock 2");
    try bench.player.advance(1.9);
    try testing.expectEqual(2451545, bench.date());
    try bench.player.advance(6.1);
    try testing.expectEqual(2451546.5, bench.date());
    try bench.expectReply("show date rate", "date step 0.5 days every 2 s");
    try bench.typeLine("date rate 1");
    try bench.player.advance(8.1);
    try testing.expectApproxEqAbs(2451548.5, bench.date(), 1e-6);
    try testing.expectError(error.BadValue, bench.player.command("date step 1 /clock 0"));
    // So many steps are taken at once.
    try bench.typeLine("date 2451545");
    try bench.typeLine("date step 0.0000000000000001 /clock 0.0000000000000001");
    try bench.player.advance(9.1);
    try testing.expectApproxEqAbs(2451546, bench.date(), 0.01);
}

test "date: one far from any calendar is a number" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    try bench.typeLine("date 1e300");
    try bench.expectReply("show date", "date 1e300 JED");
}

test "date rate: days and years, shortened or not" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    for ([_]struct { []const u8, f64 }{
        .{ "2", 2 },          .{ "3 days", 3 }, .{ "0.5d", 0.5 }, .{ "1y", 365.2425 }, .{ "2 years", 2 * 365.2425 },
        .{ "1ye", 365.2425 },
    }) |case| {
        try bench.typeLine(try bench.arena.allocator().print("date rate {s}", .{case[0]}));
        try testing.expectEqual(case[1], bench.get("", .date_rate)[0]);
    }
    try testing.expectError(error.BadValue, bench.player.command("date rate 1week"));
}

test "attitude: the short way, for each angle" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    // More than half a turn goes the short way around instead.
    try bench.typeLine("attitude relative -219 0 0 /until +10");
    try bench.player.advance(5);
    try testing.expectApproxEqAbs(70.5, bench.get("", .attitude)[0], 1e-6);
    try bench.player.advance(10);
    // Past 12 hours.
    try bench.typeLine("attitude inertial 11:30 40 0");
    try bench.typeLine("attitude inertial 12:30 40 0 /until +2");
    try bench.player.advance(11);
    try testing.expectApproxEqAbs(180, @abs(bench.get("", .attitude)[0]), 1e-6);
    try bench.typeLine("set zenith 170 0 0");
    try bench.typeLine("set zenith -170 0 0 /until +2");
    try bench.player.advance(12);
    try testing.expectApproxEqAbs(180, bench.get("", .zenith)[0], 1e-6);
    // A rate is kept as it is.
    try bench.typeLine("attitude relative rate 0 0 720");
    try testing.expectEqual(720, bench.get("", .turn_rate)[2]);
}

test "diurnal: the sky turns once in a day" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    try bench.typeLine("date 2451545");
    try bench.typeLine("attitude inertial 0 40 0");
    // A day in 100 seconds.
    try bench.typeLine("diurnal 864");
    try bench.player.advance(25);
    try testing.expectApproxEqAbs(2451545.25, bench.date(), 1e-6);
    const attitude = bench.get("", .attitude);
    // The same sky returns after a sidereal day.
    try testing.expectApproxEqAbs(90.246, attitude[0], 0.01);
    try testing.expectApproxEqAbs(40, attitude[1], 0.01);
    try testing.expectApproxEqAbs(0, attitude[2], 0.01);
}

test "attitude celestial: angles on the equator of the date" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    try bench.typeLine("date 2451545");
    try bench.typeLine("attitude celestial 6 40 10");
    for ([3]f64{ 90, 40, 10 }, bench.get("", .attitude)) |wanted, got| try testing.expectApproxEqAbs(wanted, got, 1e-3);
    // In 50 years, the equinox moves by about 0.64 degrees.
    try bench.typeLine("date 2469807.5");
    try bench.typeLine("attitude celestial 0 0 0");
    try testing.expectApproxEqAbs(-0.64, bench.get("", .attitude)[0], 0.01);
    try bench.typeLine("attitude celestial 1 10 0 /relative");
    try testing.expectEqualStrings("observer celestial 1.0000h 10.0000 0.0000", try bench.typeLineReply("show celestial"));
}

test "goto spherical rate: straight that way" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    try bench.typeLine("goto spherical 0 0 10 ly");
    try bench.typeLine("goto spherical rate 6 0 1 ly");
    try bench.player.advance(6);
    for ([3]f64{ 10, 6, 0 }, bench.get("", .position)) |wanted, got| try testing.expectApproxEqAbs(wanted, got, 1e-3);
    try bench.typeLine("goto stop");
    try bench.player.advance(7);
    try testing.expectApproxEqAbs(6, bench.get("", .position)[1], 1e-3);
}

test "face: the roll can go on turning" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    try bench.typeLine("face cartesian 0 10 0 /roll rate 6");
    try bench.player.advance(5);
    try testing.expectApproxEqAbs(30, bench.get("", .attitude)[2], 1e-3);
}
