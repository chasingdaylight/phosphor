//! SMPTE time code for a time in seconds. A code does not say how many frames
//! a second has, so the rate must be known.
const std = @import("std");
const time_code = @import("../constants/time_code.zig");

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

    /// Frames per second of the rates that are not whole.
    pub fn exact(rate: Rate) ?f64 {
        return switch (rate) {
            .@"23.976" => time_code.ntsc * 0.8,
            .@"29.97" => time_code.ntsc,
            .@"59.94" => time_code.ntsc * 2,
            else => null,
        };
    }

    /// The rate for so many pictures per second: one that is not whole if
    /// they come that often, so that its frames are counted, or else `render`.
    pub fn ofPictures(per_second: f64) Rate {
        for (std.enums.values(Rate)) |rate| {
            const frames = rate.exact() orelse continue;
            if (@abs(per_second - frames) < time_code.rate_tolerance) return rate;
        }
        return .render;
    }

    fn canDrop(rate: Rate) bool {
        return rate == .@"29.97" or rate == .@"59.94";
    }

    /// 1 for 29.97 and 2 for 59.94.
    fn times(rate: Rate) u64 {
        return if (rate == .@"29.97") 1 else 2;
    }

    /// Frames that the numbers of the code count in a second.
    fn codeFrameRate(rate: Rate, updates: f64) f64 {
        return switch (rate) {
            .render => updates,
            .@"23.976", .@"24" => 24,
            .@"25" => 25,
            .@"29.97", .@"30" => 30,
            .@"50" => 50,
            .@"59.94", .@"60" => 60,
            .@"120" => 120,
        };
    }

    /// Seconds of the code in each second. Without drop-frame, a code that is
    /// slower than its numbers falls behind.
    pub fn speed(rate: Rate, drops: bool) f64 {
        const falls_behind = rate == .@"23.976" or (rate.canDrop() and !drops);
        return if (falls_behind) time_code.ntsc / 30.0 else 1;
    }

    pub fn writeTitle(rate: Rate, out: *std.Io.Writer, drops: bool, updates: f64) std.Io.Writer.Error!void {
        if (rate == .render) return out.print("{d}", .{@round(updates * 1000) / 1000});
        try out.writeAll(rate.title());
        if (rate.canDrop()) try out.writeAll(if (drops) " DF" else " NDF");
    }

    /// Hours, minutes, seconds, and frames for a time by the code; from zero
    /// again after a day. A semicolon marks drop-frame.
    pub fn write(rate: Rate, out: *std.Io.Writer, seconds: f64, drops: bool, updates: f64) std.Io.Writer.Error!void {
        if (drops and rate.canDrop()) return writeDropped(out, seconds, rate.times());
        const per_second = rate.codeFrameRate(updates);
        const time = @mod(@max(seconds, 0) + time_code.slack / per_second, std.time.s_per_day);
        // The numbers begin anew with each second, whole rate or not.
        const frame: u64 = @intFromFloat((time - @floor(time)) * per_second);
        try writeCode(out, @intFromFloat(time), ':');
        // The same width all the time.
        return if (per_second > 100) out.print("{d:0>3}", .{frame}) else out.print("{d:0>2}", .{frame});
    }

    /// The time of a code as `write` makes it, with a colon or a semicolon
    /// before the frames; null if it is no code. Hours, or hours and minutes,
    /// or all but the frames may be left out.
    pub fn read(rate: Rate, code: []const u8, drops: bool, updates: f64) ?f64 {
        var parts: [4]u64 = @splat(0);
        var given: usize = 0;
        var fields = std.mem.splitAny(u8, code, ":;");
        while (fields.next()) |field| : (given += 1) {
            if (given == parts.len) return null;
            std.mem.copyForwards(u64, parts[0 .. parts.len - 1], parts[1..]);
            parts[parts.len - 1] = std.fmt.parseInt(u32, field, 10) catch return null;
        }
        const hours, const minutes, const seconds, const frame = parts;
        if (minutes >= 60 or seconds >= 60) return null;
        const whole = (hours * 60 + minutes) * 60 + seconds;
        if (drops and rate.canDrop()) return readDropped(whole, frame, rate.times());
        const per_second = rate.codeFrameRate(updates);
        const last: f64 = @floatFromInt(frame);
        if (last >= per_second) return null;
        return @as(f64, @floatFromInt(whole)) + last / per_second;
    }
};

/// Null for a number that drop-frame leaves out.
fn readDropped(seconds: u64, frame: u64, times: u64) ?f64 {
    const dropped = time_code.dropped * times;
    if (frame >= 30 * times) return null;
    const minutes = seconds / 60;
    if (seconds % 60 == 0 and minutes % 10 != 0 and frame < dropped) return null;
    const counted = seconds * 30 * times + frame - dropped * (minutes - minutes / 10);
    return @as(f64, @floatFromInt(counted)) / (time_code.ntsc * @as(f64, @floatFromInt(times)));
}

/// `times` is 1 for 29.97 and 2 for 59.94.
fn writeDropped(out: *std.Io.Writer, seconds: f64, times: u64) std.Io.Writer.Error!void {
    const real = time_code.ntsc * @as(f64, @floatFromInt(times));
    const in_day: f64 = @floatFromInt(6 * 24 * time_code.frames_in_ten_minutes * times);
    const counted: u64 = @intFromFloat(@mod(@max(seconds, 0) * real + time_code.slack, in_day));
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
    const dropped = time_code.dropped * times;
    const tens = frames / (time_code.frames_in_ten_minutes * times);
    const rest = frames % (time_code.frames_in_ten_minutes * times);
    // The first minute of the ten has them all.
    const minutes = if (rest < dropped) 0 else (rest - dropped) / (time_code.frames_in_minute * times);
    return dropped * (9 * tens + minutes);
}
