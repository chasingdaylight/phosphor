const std = @import("std");
const time_code = @import("../../constants/time_code.zig");
const Rate = @import("../frame_rate.zig").Rate;

const testing = std.testing;

fn expectCode(wanted: []const u8, rate: Rate, seconds: f64) !void {
    return expectShowCode(wanted, rate, seconds, 50);
}

fn expectShowCode(wanted: []const u8, rate: Rate, seconds: f64, updates: f64) !void {
    var buffer: [16]u8 = undefined;
    var out: std.Io.Writer = .fixed(&buffer);
    try rate.write(&out, seconds, true, updates);
    try testing.expectEqualStrings(wanted, out.buffered());
}

test "frame rate: hours, minutes, seconds, and frames" {
    try expectCode("00:00:00:00", .@"30", 0);
    try expectCode("01:02:05:15", .@"30", 3725.5);
    try expectCode("01:02:05:12", .@"24", 3725.5);
    try expectCode("00:00:00:29", .@"30", 29.0 / 30.0);
    try expectCode("00:00:00:24", .@"25", 24.0 / 25.0);
    try expectCode("00:00:01:00", .@"24", std.time.s_per_day + 1);
    try expectCode("01:02:05:25", .@"50", 3725.5);
    try expectCode("01:02:05:30", .@"60", 3725.5);
    try expectCode("01:02:05:060", .@"120", 3725.5);
    try expectCode("00:00:00:003", .@"120", 0.025);
}

test "frame rate: that of the show, whole or not" {
    try expectShowCode("00:00:01:49", .render, 1.98, 50);
    try expectShowCode("00:00:02:00", .render, 2, 50);
    const updates: f64 = 1000.0 / 16.6;
    try expectShowCode("00:00:00:60", .render, 60 / updates, updates);
    try expectShowCode("00:00:01:00", .render, 1, updates);
    for ([_]struct { f64, []const u8 }{ .{ 50, "50" }, .{ updates, "60.241" } }) |case| {
        var buffer: [16]u8 = undefined;
        var out: std.Io.Writer = .fixed(&buffer);
        try Rate.render.writeTitle(&out, true, case[0]);
        try testing.expectEqualStrings(case[1], out.buffered());
    }
}

test "frame rate: drop-frame leaves out two numbers a minute, but not every tenth" {
    const frame = 1.0 / time_code.ntsc;
    try expectCode("00:00:59;29", .@"29.97", 1799 * frame);
    try expectCode("00:01:00;02", .@"29.97", 1800 * frame);
    try expectCode("00:01:59;29", .@"29.97", 3597 * frame);
    try expectCode("00:02:00;02", .@"29.97", 3598 * frame);
    try expectCode("00:09:59;29", .@"29.97", 17981 * frame);
    try expectCode("00:10:00;00", .@"29.97", 17982 * frame);
    // Four at 59.94.
    try expectCode("00:00:59;59", .@"59.94", 1799.5 * frame);
    try expectCode("00:01:00;04", .@"59.94", 1800 * frame);
    try expectCode("00:10:00;00", .@"59.94", 17982 * frame);
    try expectCode("23:59:59;59", .@"59.94", (6 * 24 * 17982 - 0.5) * frame);
    // It keeps up with the clock.
    try expectCode("01:00:00;00", .@"29.97", 3600);
    try expectCode("23:59:59;29", .@"29.97", (6 * 24 * 17982 - 1) * frame);
    try expectCode("00:00:00;00", .@"29.97", 6 * 24 * 17982 * frame);
}

test "frame rate: without drop-frame, the code has all numbers and falls behind" {
    var buffer: [16]u8 = undefined;
    var out: std.Io.Writer = .fixed(&buffer);
    const rate: Rate = .@"29.97";
    // One hour: 107892 frames.
    try rate.write(&out, 3600 * rate.speed(false), false, 50);
    try testing.expectEqualStrings("00:59:56:12", out.buffered());
    try testing.expectEqual(1, rate.speed(true));
    try testing.expectEqual(1, Rate.@"30".speed(false));
    // 23.976 has no drop-frame form. One hour: 86313 frames.
    out = .fixed(&buffer);
    const film: Rate = .@"23.976";
    try film.write(&out, 3600 * film.speed(true), true, 50);
    try testing.expectEqualStrings("00:59:56:09", out.buffered());
    out = .fixed(&buffer);
    try film.writeTitle(&out, true, 50);
    try testing.expectEqualStrings("23.976", out.buffered());
}

test "frame rate: a code is read back as it was written" {
    const frame = 1.0 / time_code.ntsc;
    const near = 1e-9;
    try testing.expectApproxEqAbs(3725.5, Rate.@"30".read("01:02:05:15", true, 50).?, near);
    try testing.expectApproxEqAbs(1.98, Rate.render.read("00:00:01:49", true, 50).?, near);
    try testing.expectApproxEqAbs(1800 * frame, Rate.@"29.97".read("00:01:00;02", true, 50).?, near);
    try testing.expectApproxEqAbs(17982 * frame, Rate.@"29.97".read("00:10:00;00", true, 50).?, near);
    try testing.expectApproxEqAbs(1800 * frame, Rate.@"59.94".read("00:01:00;04", true, 50).?, near);
    // Without drop-frame, the numbers are all there.
    try testing.expectApproxEqAbs(60, Rate.@"29.97".read("00:01:00:00", false, 50).?, near);
    // The first parts may be left out.
    try testing.expectApproxEqAbs(65.5, Rate.@"30".read("1:05:15", true, 50).?, near);
    try testing.expectApproxEqAbs(0.5, Rate.@"30".read("15", true, 50).?, near);
    for ([_][]const u8{ "", "a", "1:2:3:4:5", "00:00:00:30", "00:60:00:00", "00:00:60:00", "1::2", "-1" }) |code| {
        try testing.expectEqual(null, Rate.@"30".read(code, true, 50));
    }
    // Numbers that drop-frame leaves out.
    try testing.expectEqual(null, Rate.@"29.97".read("00:01:00;01", true, 50));
    try testing.expectEqual(null, Rate.@"59.94".read("00:01:00;03", true, 50));
}
