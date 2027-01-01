//! Calendar dates as show files write them: `November 20, 1981 06:20:49`,
//! optionally with `ad` or `bc` after the year.
const std = @import("std");
const limits = @import("../constants/limits.zig");
const physical = @import("../constants/physical.zig");
const value = @import("value.zig");
const calendar_count = physical.calendar_count;

/// Subtracted from a sum of years, months, and days to get the day number.
const days_before = calendar_count.days_before_julian_date + calendar_count.days_at_march;

pub const Month = enum { january, february, march, april, may, june, july, august, september, october, november, december };

fn monthNamed(word: []const u8) ?u8 {
    if (word.len < 3) return null;
    for (std.enums.values(Month), 1..) |month, number| {
        if (std.ascii.startsWithIgnoreCase(@tagName(month), word)) return @intCast(number);
    }
    return null;
}

/// The astronomical year (1 BC is 0).
fn yearOf(word: []const u8, era: ?[]const u8) ?f64 {
    var digits = word.len;
    while (digits > 0 and std.ascii.isAlphabetic(word[digits - 1])) digits -= 1;
    const suffix = if (digits < word.len) word[digits..] else era orelse "";
    const year = std.fmt.parseInt(u32, word[0..digits], 10) catch return null;
    if (std.ascii.eqlIgnoreCase(suffix, "bc")) return 1 - @as(f64, @floatFromInt(year));
    if (suffix.len > 0 and !std.ascii.eqlIgnoreCase(suffix, "ad")) return null;
    return @floatFromInt(year);
}

/// The Julian date of month, day, year, and an optional time of day; null if
/// the words are not a date. Gregorian from 1582-10-15.
pub fn julianDate(words: []const []const u8) ?f64 {
    if (words.len < 3) return null;
    const month = monthNamed(words[0]) orelse return null;
    const day = @trunc(value.number(words[1]) orelse return null);
    if (day < 1 or day >= 32) return null;
    const has_era = words.len > 3 and std.ascii.isAlphabetic(words[3][0]);
    const year = yearOf(words[2], if (has_era) words[3] else null) orelse return null;
    const rest = words[if (has_era) 4 else 3..];
    if (rest.len > 1) return null;
    const hours = if (rest.len == 1) value.angle(rest[0]) orelse return null else 0;

    return midnight(year, month, day) + hours / 24;
}

/// The Julian date at the start of a day. The year is astronomical.
pub fn midnight(year: f64, month: u8, day: f64) f64 {
    const before_march = month <= 2;
    const y = if (before_march) year - 1 else year;
    const m: f64 = @floatFromInt(if (before_march) month + 12 else month);
    const julian = @floor(physical.days_per_julian_year * (y + calendar_count.years_before_zero)) + @floor(calendar_count.days_per_month * (m + 1)) + day - days_before - 0.5;
    const century = @floor(y / 100);
    const gregorian = julian + 2 - century + @floor(century / 4);
    return if (gregorian >= physical.gregorian_calendar) gregorian else julian;
}

/// A Julian date as `November 20, 1981 06:20:49`.
pub fn text(arena: std.mem.Allocator, jd: f64) error{OutOfMemory}![]const u8 {
    if (!(@abs(jd) < limits.date_days)) return arena.print("{e} JED", .{jd});
    const seconds = @round((jd + 0.5) * physical.seconds_per_day);
    const day_number = @floor(seconds / physical.seconds_per_day);
    const time: u32 = @intFromFloat(@mod(seconds, physical.seconds_per_day));
    const century = @floor((day_number - calendar_count.gregorian_centuries_from) / physical.days_per_gregorian_century);
    const shifted = if (day_number - 0.5 < physical.gregorian_calendar) day_number else day_number + 1 + century - @floor(century / 4);
    const b = shifted + days_before;
    // Without the 0.1, February 29 would fall in the next year: it ends a whole
    // number of years of 365.25 days.
    const c = @floor((b - calendar_count.days_at_march - 0.1) / physical.days_per_julian_year);
    const d = @floor(physical.days_per_julian_year * c);
    const e = @floor((b - d) / calendar_count.days_per_month);
    const month = if (e < 14) e - 1 else e - 13;
    const year = if (month > 2) c - calendar_count.years_before_zero else c - calendar_count.years_before_zero + 1;
    const month_name = @tagName(std.enums.values(Month)[@intFromFloat(month - 1)]);
    return arena.print("{c}{s} {d}, {d}{s} {d:0>2}:{d:0>2}:{d:0>2}", .{
        std.ascii.toUpper(month_name[0]),                  month_name[1..],
        b - d - @floor(calendar_count.days_per_month * e), if (year > 0) year else 1 - year,
        if (year > 0) "" else " BC",                       time / std.time.s_per_hour,
        time / std.time.s_per_min % 60,                    time % 60,
    });
}
