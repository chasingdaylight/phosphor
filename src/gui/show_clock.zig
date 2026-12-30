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
    return formatWithOffset(buffer, jd, offset);
}

/// The same, and the Julian date on a line of its own below.
pub fn withJulian(buffer: *Buffer, jd: f64, zone: Zone) []const u8 {
    const date_text = text(buffer, jd, zone);
    if (std.mem.startsWith(u8, date_text, "JD ")) return date_text;
    const julian_text = std.mem.print(buffer[date_text.len..], "\nJD {d:.5}", .{jd}) catch return date_text;
    return buffer[0 .. date_text.len + julian_text.len];
}

/// The time above the date, so that both fit beside the dome, and then the
/// Julian date if `withJulian` wrote one.
pub fn lines(clock_text: []const u8) [3][]const u8 {
    const date_text, const julian = std.mem.cutScalar(u8, clock_text, '\n') orelse .{ clock_text, "" };
    const time_date = timeAndDate(date_text);
    return .{ time_date[0], time_date[1], julian };
}

fn timeAndDate(date_text: []const u8) [2][]const u8 {
    const zone = std.mem.findLast(u8, date_text, " UTC") orelse return .{ "", date_text };
    const day = std.mem.findScalarLast(u8, date_text[0..zone], ' ') orelse return .{ "", date_text };
    return .{ date_text[day + 1 ..], date_text[0..day] };
}

pub fn formatWithOffset(buffer: *Buffer, jd: f64, offset: f64) []const u8 {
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
