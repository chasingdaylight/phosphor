//! The date of the sky, as on a clock at the site.
const std = @import("std");
const calendar = @import("../show/calendar.zig");
const physical = @import("../constants/physical.zig");
const Zone = @import("../site/time_zone.zig").Zone;

pub const Buffer = [64]u8;

/// Days from J2000 that the calendar covers; some millions of years.
const calendar_days = 1e9;

/// `November 20, 1981 06:20:49 UTC-6`, or the Julian date where a calendar
/// is of no use.
pub fn text(buffer: *Buffer, jd: f64, zone: Zone) []const u8 {
    if (!(@abs(jd - physical.j2000) < calendar_days)) return std.mem.print(buffer, "JD {e:.6}", .{jd}) catch "";
    const offset = zone.offsetAt((jd - physical.unix_epoch) * physical.seconds_per_day);
    return at(buffer, jd, offset);
}

/// The time above the date, so that both fit beside the dome.
pub fn lines(words: []const u8) [2][]const u8 {
    const zone = std.mem.findLast(u8, words, " UTC") orelse return .{ "", words };
    const day = std.mem.findScalarLast(u8, words[0..zone], ' ') orelse return .{ "", words };
    return .{ words[day + 1 ..], words[0..day] };
}

fn at(buffer: *Buffer, jd: f64, offset: f64) []const u8 {
    var scratch: [64]u8 = undefined;
    var fixed: std.heap.FixedBufferAllocator = .init(&scratch);
    const date = calendar.text(fixed.allocator(), jd + offset / physical.seconds_per_day) catch return "";
    const minutes: u32 = @intFromFloat(@abs(@round(offset / std.time.s_per_min)));
    const sign: u8 = if (offset < 0) '-' else '+';
    var out: std.Io.Writer = .fixed(buffer);
    out.print("{s} UTC{c}{d}", .{ date, sign, minutes / 60 }) catch return "";
    if (minutes % 60 != 0) out.print(":{d:0>2}", .{minutes % 60}) catch return "";
    return out.buffered();
}

test "clock: local time of the show date" {
    var buffer: Buffer = undefined;
    try std.testing.expectEqualStrings("December 31, 1999 18:00:00 UTC-6", at(&buffer, physical.year_2000, -6 * 3600));
    try std.testing.expectEqualStrings("January 1, 2000 05:30:00 UTC+5:30", at(&buffer, physical.year_2000, 5.5 * 3600));
    try std.testing.expectEqualStrings("JD 1.000000e300", text(&buffer, 1e300, .computer));
    try std.testing.expect(text(&buffer, 0, .computer).len > 0);
}

test "clock: two lines" {
    try std.testing.expectEqualDeep([2][]const u8{ "06:20:49 UTC-6", "November 20, 1981" }, lines("November 20, 1981 06:20:49 UTC-6"));
    try std.testing.expectEqualDeep([2][]const u8{ "", "JD 1.000000e300" }, lines("JD 1.000000e300"));
}
