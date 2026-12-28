//! SMPTE time code for a time in seconds. A code does not say how many frames
//! a second has, so the rate must be known.
const std = @import("std");
const count = @import("../constants/time_code.zig");

/// By frames per second, as in the settings. `render` is that of the pictures,
/// `updates`. 29.97 and 59.94 are drop-frame if `drops`; 23.976 never is.
pub const Rate = enum {
    render,
    @"23.976",
    @"24",
    @"25",
    @"29.97",
    @"30",
    @"50",
    @"59.94",
    @"60",
    @"120",

    pub fn title(rate: Rate) [:0]const u8 {
        return switch (rate) {
            .render => "As render",
            inline else => |tag| @tagName(tag),
        };
    }

    fn canDrop(rate: Rate) bool {
        return rate == .@"29.97" or rate == .@"59.94";
    }

    /// Seconds of the code in each second. Without drop-frame, a code that is
    /// slower than its numbers falls behind.
    pub fn speed(rate: Rate, drops: bool) f64 {
        const falls_behind = rate == .@"23.976" or (rate.canDrop() and !drops);
        return if (falls_behind) count.ntsc / 30.0 else 1;
    }

    pub fn writeTitle(rate: Rate, out: *std.Io.Writer, drops: bool, updates: f64) std.Io.Writer.Error!void {
        if (rate == .render) return out.print("{d}", .{@round(updates * 10) / 10});
        try out.writeAll(rate.title());
        if (rate.canDrop()) try out.writeAll(if (drops) " DF" else " NDF");
    }

    /// Hours, minutes, seconds, and frames for a time by the code; from zero
    /// again after a day. A semicolon marks drop-frame.
    pub fn write(rate: Rate, out: *std.Io.Writer, seconds: f64, drops: bool, updates: f64) std.Io.Writer.Error!void {
        if (drops and rate.canDrop()) return writeDropped(out, seconds, if (rate == .@"29.97") 1 else 2);
        const per_second: f64 = switch (rate) {
            .render => updates,
            .@"23.976", .@"24" => 24,
            .@"25" => 25,
            .@"29.97", .@"30" => 30,
            .@"50" => 50,
            .@"59.94", .@"60" => 60,
            .@"120" => 120,
        };
        const time = @mod(@max(seconds, 0) + count.slack / per_second, std.time.s_per_day);
        // The numbers begin anew with each second, whole rate or not.
        const frame: u64 = @intFromFloat((time - @floor(time)) * per_second);
        try writeCode(out, @intFromFloat(time), ':');
        // The same width all the time.
        return if (per_second > 100) out.print("{d:0>3}", .{frame}) else out.print("{d:0>2}", .{frame});
    }
};

/// `times` is 1 for 29.97 and 2 for 59.94.
fn writeDropped(out: *std.Io.Writer, seconds: f64, times: u64) std.Io.Writer.Error!void {
    const real = count.ntsc * @as(f64, @floatFromInt(times));
    const in_day: f64 = @floatFromInt(6 * 24 * count.frames_in_ten_minutes * times);
    const counted: u64 = @intFromFloat(@mod(@max(seconds, 0) * real + count.slack, in_day));
    const number = counted + skipped(counted, times);
    try writeCode(out, number / (30 * times), ';');
    return out.print("{d:0>2}", .{number % (30 * times)});
}

/// All but the frame.
fn writeCode(out: *std.Io.Writer, seconds: u64, mark: u8) std.Io.Writer.Error!void {
    return out.print("{d:0>2}:{d:0>2}:{d:0>2}{c}", .{ seconds / 3600, seconds / 60 % 60, seconds % 60, mark });
}

/// The numbers left out before this frame.
fn skipped(frames: u64, times: u64) u64 {
    const dropped = count.dropped * times;
    const tens = frames / (count.frames_in_ten_minutes * times);
    const rest = frames % (count.frames_in_ten_minutes * times);
    // The first minute of the ten has them all.
    const minutes = if (rest < dropped) 0 else (rest - dropped) / (count.frames_in_minute * times);
    return dropped * (9 * tens + minutes);
}

fn expectCode(wanted: []const u8, rate: Rate, seconds: f64) !void {
    return expectShowCode(wanted, rate, seconds, 50);
}

fn expectShowCode(wanted: []const u8, rate: Rate, seconds: f64, updates: f64) !void {
    var buffer: [16]u8 = undefined;
    var out: std.Io.Writer = .fixed(&buffer);
    try rate.write(&out, seconds, true, updates);
    try std.testing.expectEqualStrings(wanted, out.buffered());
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
    for ([_]struct { f64, []const u8 }{ .{ 50, "50" }, .{ updates, "60.2" } }) |case| {
        var buffer: [16]u8 = undefined;
        var out: std.Io.Writer = .fixed(&buffer);
        try Rate.render.writeTitle(&out, true, case[0]);
        try std.testing.expectEqualStrings(case[1], out.buffered());
    }
}

test "frame rate: drop-frame leaves out two numbers a minute, but not every tenth" {
    const frame = 1.0 / count.ntsc;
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
    try std.testing.expectEqualStrings("00:59:56:12", out.buffered());
    try std.testing.expectEqual(1, rate.speed(true));
    try std.testing.expectEqual(1, Rate.@"30".speed(false));
    // 23.976 has no drop-frame form. One hour: 86313 frames.
    out = .fixed(&buffer);
    const film: Rate = .@"23.976";
    try film.write(&out, 3600 * film.speed(true), true, 50);
    try std.testing.expectEqualStrings("00:59:56:09", out.buffered());
    out = .fixed(&buffer);
    try film.writeTitle(&out, true, 50);
    try std.testing.expectEqualStrings("23.976", out.buffered());
}
