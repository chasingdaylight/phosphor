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

/// The same, and the Julian date on a line of its own below.
pub fn withJulian(buffer: *Buffer, jd: f64, zone: Zone) []const u8 {
    const words = text(buffer, jd, zone);
    if (std.mem.startsWith(u8, words, "JD ")) return words;
    const more = std.mem.print(buffer[words.len..], "\nJD {d:.5}", .{jd}) catch return words;
    return buffer[0 .. words.len + more.len];
}

/// The time above the date, so that both fit beside the dome, and then the
/// Julian date if `withJulian` wrote one.
pub fn lines(all: []const u8) [3][]const u8 {
    const words, const julian = std.mem.cutScalar(u8, all, '\n') orelse .{ all, "" };
    const two = timeAndDate(words);
    return .{ two[0], two[1], julian };
}

fn timeAndDate(words: []const u8) [2][]const u8 {
    const zone = std.mem.findLast(u8, words, " UTC") orelse return .{ "", words };
    const day = std.mem.findScalarLast(u8, words[0..zone], ' ') orelse return .{ "", words };
    return .{ words[day + 1 ..], words[0..day] };
}

pub fn at(buffer: *Buffer, jd: f64, offset: f64) []const u8 {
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
