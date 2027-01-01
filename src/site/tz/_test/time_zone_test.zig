const std = @import("std");
const Bench = @import("../../_test/Bench.zig");
const Moment = @import("../../Moment.zig");
const Site = @import("../../Site.zig");
const Update = @import("../Update.zig");
const source = @import("../../../constants/time_zone_data.zig");
const Zones = @import("../Zones.zig");
const os = @import("../../../os.zig");
const windows_time = @import("../../../constants/windows_time.zig");
const Zone = @import("../../time_zone.zig").Zone;
const calendar = @import("../../../show/calendar.zig");
const physical = @import("../../../constants/physical.zig");

const testing = std.testing;

fn seconds(words: []const []const u8) f64 {
    return @round((calendar.julianDate(words).? - physical.unix_epoch) * physical.seconds_per_day);
}

test "time zone: daylight saving time as it was, and as it will be" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const zones: Zones = try .builtIn(arena.allocator());
    const chicago: Zone = .{ .named = (try zones.find(arena.allocator(), "America/Chicago")).? };
    for ([_]struct { []const []const u8, f64 }{
        .{ &.{ "nov", "20", "1981", "06:20:49" }, -6 },
        // In 1981, daylight saving time began on the last Sunday of April.
        .{ &.{ "apr", "20", "1981" }, -6 },
        .{ &.{ "apr", "20", "2012" }, -5 },
        // The second before it begins, and the one at which it does.
        .{ &.{ "mar", "8", "2026", "07:59:59" }, -6 },
        .{ &.{ "mar", "8", "2026", "08:00:00" }, -5 },
        .{ &.{ "nov", "1", "2026", "06:59:59" }, -5 },
        .{ &.{ "nov", "1", "2026", "07:00:00" }, -6 },
        // By the rule alone.
        .{ &.{ "jul", "4", "9000" }, -5 },
        .{ &.{ "dec", "25", "9000" }, -6 },
        // Solar time, before there were zones.
        .{ &.{ "jul", "4", "1776" }, -21036.0 / 3600.0 },
    }) |case| try testing.expectApproxEqAbs(case[1] * 3600, chicago.offsetAt(seconds(case[0])), 1e-6);
    // In the south, summer spans the new year; also, half hours.
    const adelaide: Zone = .{ .named = (try zones.find(arena.allocator(), "Australia/Adelaide")).? };
    try testing.expectEqual(10.5 * 3600, adelaide.offsetAt(seconds(&.{ "jan", "1", "2090" })));
    try testing.expectEqual(9.5 * 3600, adelaide.offsetAt(seconds(&.{ "jul", "1", "2090" })));
    // Any date a show may come up with.
    for ([_]f64{ 1e300, -1e300, std.math.inf(f64) }) |far| _ = chicago.offsetAt(far);
}

test "time zone: found by all its names" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const zones: Zones = try .builtIn(arena.allocator());
    const at: i64 = @intFromFloat(seconds(&.{ "jul", "1", "2026" }));
    for ([_][]const u8{ "US/Central", "america/chicago", "CST6CDT" }) |name| try testing.expectEqual(-5 * 3600, (try zones.find(arena.allocator(), name)).?.offsetAt(at));
    for ([_][]const u8{ "", "US", "Central", "America/Chicago US/Central", "#" }) |name| try testing.expectEqual(null, try zones.find(arena.allocator(), name));
    try zones.check();
    const names = try zones.list(arena.allocator());
    try testing.expect(names.len > 500);
    // Each can be read.
    for (names) |name| {
        errdefer std.debug.print("{s}\n", .{name});
        const zone = try zones.find(arena.allocator(), name) orelse return error.TestUnexpectedResult;
        try testing.expect(@abs(zone.offsetAt(at)) <= 14 * 3600);
    }
}

test "time zone: an hour of today, on the days when clocks change" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const zones: Zones = try .builtIn(arena.allocator());
    const zone: Zone = .{ .named = (try zones.find(arena.allocator(), "US/Central")).? };
    // Midnight is still standard time; the evening is daylight saving time.
    const spring: Moment = .{ .seconds = seconds(&.{ "mar", "8", "2026", "12:00" }), .zone = zone };
    try testing.expectApproxEqAbs(calendar.julianDate(&.{ "mar", "8", "2026", "06:00" }).?, spring.julianDateAtHour(0), 1e-6);
    try testing.expectApproxEqAbs(calendar.julianDate(&.{ "mar", "9", "2026", "01:00" }).?, spring.julianDateAtHour(20), 1e-6);
    const autumn: Moment = .{ .seconds = seconds(&.{ "nov", "1", "2026", "05:30" }), .zone = zone };
    try testing.expectApproxEqAbs(calendar.julianDate(&.{ "nov", "1", "2026", "05:00" }).?, autumn.julianDateAtHour(0), 1e-6);
    try testing.expectApproxEqAbs(calendar.julianDate(&.{ "nov", "2", "2026", "02:00" }).?, autumn.julianDateAtHour(20), 1e-6);
}

test "time zone: the next midnight, on the days when clocks change too" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const zones: Zones = try .builtIn(arena.allocator());
    const zone: Zone = .{ .named = (try zones.find(arena.allocator(), "America/New_York")).? };
    // Days of 23 and 25 hours, and a normal one.
    for ([_]struct { [2]u8, f64 }{ .{ .{ 3, 8 }, 23 }, .{ .{ 11, 1 }, 25 }, .{ .{ 7, 4 }, 24 } }) |case| {
        const day, const hours = case;
        const begins = zone.toUniversal((calendar.midnight(2026, day[0], @floatFromInt(day[1])) - physical.unix_epoch) * physical.seconds_per_day);
        try testing.expectEqual(begins + hours * 3600, zone.midnightAfter(begins));
        try testing.expectEqual(begins, zone.midnightAfter(begins - 1));
    }
}

test "time zones: a file as people write it" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const text =
        \\# version 2030a
        \\# Rule NAME FROM TO - IN ON AT SAVE LETTER/S
        \\Rule\tTown\t2000\tonly\t-\tMar\tlastSun\t2:00s\t1:00\tS
        \\Rule\tTown\t2000\tmax\t-\tOct\tSun<=25\t1:00u\t0\t- # a remark
        \\Rule\tTown\t2001\tmaximum\t-\tApril\tSun>=1\t2:00\t1:00\tS
        \\Zone\tHere/Town\t0:59:58 -\tLMT\t1900
        \\\t\t\t1:00\tTown\tT%sT
        \\Link\tHere/Town\tTown
    ;
    const tabbed = try std.mem.replaceOwned(u8, arena.allocator(), text, "\\t", "\t");
    const zones: Zones = try .parse(arena.allocator(), tabbed);
    try zones.check();
    try testing.expectEqualStrings("2030a", zones.version);
    const town = (try zones.find(arena.allocator(), "town")).?;
    for ([_]struct { []const []const u8, i64 }{
        .{ &.{ "jan", "1", "1800" }, 3598 },
        .{ &.{ "jan", "1", "1950" }, 3600 },
        .{ &.{ "mar", "26", "2000", "00:59:59" }, 3600 },
        .{ &.{ "mar", "26", "2000", "01:00:00" }, 7200 },
        .{ &.{ "oct", "22", "2000", "00:59:59" }, 7200 },
        .{ &.{ "oct", "22", "2000", "01:00:00" }, 3600 },
        .{ &.{ "apr", "1", "2001", "01:00:00" }, 7200 },
        .{ &.{ "apr", "1", "2401", "01:00:00" }, 7200 },
        .{ &.{ "apr", "1", "4801", "00:59:59" }, 3600 },
        .{ &.{ "apr", "1", "4801", "01:00:00" }, 7200 },
    }) |case| try testing.expectEqual(case[1], town.offsetAt(@intFromFloat(seconds(case[0]))));
}

test "time zones: a file that is none, or not whole" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    for ([_][]const u8{
        "",
        "<html>404</html>",
        "# version 2030a\n",
        "Z A 0 - GMT",
        "# version 2030a\nZ A 0 - LMT 1900",
        "# version 2030a\nZ A 0 - LMT 99999",
        "# version 2030a\nZ A 0:0:0:0 - LMT",
        "# version 2030a\nZ A 999 - LMT",
        "# version 2030a\nR a 1900 o - J 1 0 0 -\nZ A 0 a LMT",
        "# version 2030a\nR a 1900 o - Ja Su>1 0 0 -\nZ A 0 a LMT",
    }) |text| {
        errdefer std.debug.print("{s}\n", .{text});
        try testing.expectError(error.Malformed, Zones.parse(arena.allocator(), text));
    }
    for ([_][]const u8{ "# version 2030a\nZ A 0 a LMT", "# version 2030a\nZ A 0 - LMT\nL B C" }) |text| {
        try testing.expectError(error.Malformed, (try Zones.parse(arena.allocator(), text)).check());
    }
}

test "time zones: the kept file counts if it is newer" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const file = try arena.allocator().print(".zig-cache/tmp/{s}/tzdata.zi", .{&tmp.sub_path});
    try testing.expectEqual(.built_in, (try Zones.load(arena.allocator(), testing.io, file)).origin);
    for ([_]struct { []const u8, @FieldType(Zones, "origin") }{ .{ "# version 9999a\nZ A 0 - GMT", .kept }, .{ "# version 2000a\nZ A 0 - GMT", .built_in }, .{ "# version 9999a\nZ A", .built_in } }) |case| {
        try tmp.dir.writeFile(testing.io, .{ .sub_path = "tzdata.zi", .data = case[0] });
        try testing.expectEqual(case[1], (try Zones.load(arena.allocator(), testing.io, file)).origin);
    }
    try testing.expect(Zones.isNewer("2027a", "2026f") and !Zones.isNewer("2026f", "2026f"));
}

test "time zones: an update that fails says so, once" {
    var update: Update = .{ .gpa = testing.allocator, .io = testing.io, .file = null, .version = "2026f", .folder = "http://" };
    update.start();
    defer update.stop();
    const outcome = while (true) {
        if (update.poll()) |it| break it;
        try testing.io.sleep(.fromMilliseconds(1), .awake);
    };
    try testing.expect(outcome == .failed);
    try testing.expectEqual(null, update.poll());
}

test "time zones: the server is asked once a day, and for each release" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    var buffer: [128]u8 = undefined;
    const file = try std.mem.print(&buffer, ".zig-cache/tmp/{s}/tzdata.zi", .{&tmp.sub_path});
    const now = std.Io.Clock.real.now(testing.io).toSeconds();
    // With an unreachable server, a failure shows that it was asked.
    for ([_]struct { i64, []const u8, bool }{ .{ 0, "2026f", false }, .{ 3600, "2026f", false }, .{ 3600, "2026e", true }, .{ 90000, "2026f", true }, .{ -3600, "2026f", true } }) |case| {
        const ago, const version, const asked = case;
        var stamp: [64]u8 = undefined;
        try tmp.dir.writeFile(testing.io, .{ .sub_path = "tzdata.zi" ++ source.check_file_suffix, .data = try std.mem.print(&stamp, "{d} {s}\n", .{ now - ago, version }) });
        var update: Update = .{ .gpa = testing.allocator, .io = testing.io, .file = file, .version = "2026f", .folder = "http://" };
        update.start();
        defer update.stop();
        const outcome = while (true) {
            if (update.poll()) |it| break it;
            try testing.io.sleep(.fromMilliseconds(1), .awake);
        };
        try testing.expectEqual(asked, outcome == .failed);
    }
}

test "site: the time zone is a setting" {
    var bench: Bench = undefined;
    bench.init();
    defer bench.deinit();
    const arena = bench.arena.allocator();
    const settings = &bench.settings;
    settings.* = try .initDefaults(arena);
    var site: Site = try bench.site(Site.empty_command_line);
    const zones: Zones = try .builtIn(arena);
    try site.resolveTimeZone(arena, &zones);
    try testing.expectEqual(.computer, std.meta.activeTag(site.position.zone));
    try settings.set("PHOSPHOR_TIME_ZONE", "US/Eastern");
    site = try bench.site(Site.empty_command_line);
    try site.resolveTimeZone(arena, &zones);
    try testing.expectEqual(-5 * 3600, site.position.zone.offsetAt(0));
    try testing.expectEqual(null, site.unreadable);
    try settings.set("PHOSPHOR_TIME_ZONE", "Mars/Olympus");
    site = try bench.site(Site.empty_command_line);
    try site.resolveTimeZone(arena, &zones);
    try testing.expectEqual(Site.Field.time_zone, site.unreadable.?);
    try testing.expectEqual(.computer, std.meta.activeTag(site.position.zone));
}

test "time zone: the first and the last times that Windows is asked for" {
    try testing.expectEqual(windows_time.epoch, calendar.midnight(windows_time.first_year, 1, 1));
    try testing.expectEqual(11644473600, windows_time.seconds_to_1970);
    for ([_]f64{ windows_time.first_ticks, windows_time.last_ticks }) |ticks| for ([_]f64{ -7200, 7200 }) |beside| {
        const offset = os.localTimeOffsetAt(ticks / windows_time.ticks_per_second - windows_time.seconds_to_1970 + beside);
        try testing.expect(@abs(offset) <= 14 * std.time.s_per_hour);
    };
}
