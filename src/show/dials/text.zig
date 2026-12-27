//! The numbers of the dials as text, in the units of the show language, so
//! that they can be copied to a show and back.
const std = @import("std");
const calendar = @import("../calendar.zig");
const physical = @import("../../constants/physical.zig");
const value = @import("../value.zig");
const Unit = @import("variable.zig").Unit;

/// For what `write` makes.
pub const Buffer = [64]u8;

/// To look at, of a steady width; or all digits, to change.
pub const Form = enum { short, exact };

/// Of an angle below this, in degrees, the sign is not told.
const no_angle = 5e-6;
/// Between these a plain number is told without a power of ten.
const least_plain = 1e-4;
const most_plain = 1e9;

const Length = struct { name: []const u8, size: f64 };

/// The unit in which a distance in light years reads best.
fn lengthOf(light_years: f64) Length {
    const au = physical.astronomical_unit / physical.light_year;
    const away = @abs(light_years);
    if (away == 0 or away >= 0.1) return .{ .name = "ly", .size = 1 };
    if (away >= 0.01 * au) return .{ .name = "au", .size = au };
    return .{ .name = "km", .size = 1000.0 / physical.light_year };
}

/// `number` is in degrees, light years, days or percent.
pub fn write(buffer: *Buffer, unit: Unit, number: f64, form: Form) []const u8 {
    var out: std.Io.Writer = .fixed(buffer);
    put(&out, unit, number, form) catch {};
    return out.buffered();
}

fn put(out: *std.Io.Writer, unit: Unit, number: f64, form: Form) std.Io.Writer.Error!void {
    const shown = switch (unit) {
        .hours => value.hours(plain(number)),
        .degrees => value.wrapped(plain(number)),
        .hours_rate => plain(number) / physical.degrees_per_hour,
        .degrees_rate => plain(number),
        .distance => number / lengthOf(number).size,
        .percent, .date, .days_rate, .number => number,
    };
    const away = @abs(shown);
    if (away != 0 and (away < least_plain or away >= most_plain)) {
        if (form == .exact) try out.print("{e}", .{shown}) else try out.print("{e:.6}", .{shown});
    } else if (form == .exact) try out.print("{d}", .{shown}) else switch (unit) {
        .hours, .hours_rate => try out.print("{d:.6}", .{shown}),
        .degrees, .degrees_rate, .date => try out.print("{d:.5}", .{shown}),
        .percent => try out.print("{d:.2}", .{shown}),
        .distance, .days_rate, .number => try out.print("{d:.6}", .{shown}),
    }
    if (unit == .distance) try out.print(" {s}", .{lengthOf(number).name});
}

fn plain(degrees: f64) f64 {
    return value.plain(degrees, no_angle);
}

/// What stands behind the number, which does not tell its unit itself.
pub fn suffix(unit: Unit) []const u8 {
    return switch (unit) {
        .hours => "h",
        .degrees => "deg",
        .hours_rate => "h/s",
        .degrees_rate => "deg/s",
        .percent => "%",
        .date => "JD",
        .days_rate => "d/s",
        .distance, .number => "",
    };
}

/// The opposite, as a show may write it: hours and degrees also as
/// `h:m:s`, a distance with or without its unit, a date also as
/// `November 20, 1981 06:20:49`, which is Universal Time. Null if it is
/// none.
pub fn parse(unit: Unit, text: []const u8) ?f64 {
    var list: [6][]const u8 = undefined;
    var count: usize = 0;
    var parts = std.mem.tokenizeAny(u8, text, " \t,\r\n");
    while (parts.next()) |part| : (count += 1) {
        if (count == list.len) return null;
        list[count] = part;
    }
    const words = list[0..count];
    if (words.len == 0) return null;
    if (unit == .distance) {
        var at: usize = 0;
        const found = value.distance(words, &at) orelse return null;
        return if (at == words.len and std.math.isFinite(found)) found else null;
    }
    if (words.len > 1) return if (unit == .date) calendar.julianDate(words) else null;
    return switch (unit) {
        .hours, .hours_rate => (angleOf(words[0]) orelse return null) * physical.degrees_per_hour,
        .degrees, .degrees_rate => angleOf(words[0]),
        else => value.number(words[0]),
    };
}

/// With a power of ten too, which shows cannot write.
fn angleOf(word: []const u8) ?f64 {
    return value.number(word) orelse value.angle(word);
}
