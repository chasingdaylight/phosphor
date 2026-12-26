//! Calendar dates as show files write them: `November 20, 1981
//! 06:20:49`, the year perhaps with `ad` or `bc`.
const std = @import("std");
const value = @import("value.zig");

const Month = enum { january, february, march, april, may, june, july, august, september, october, november, december };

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

/// The Julian date of month, day, year and an optional time of day;
/// null if the words are not a date. Gregorian from 1582-10-15.
pub fn julianDate(words: []const []const u8) ?f64 {
    if (words.len < 3) return null;
    const month = monthNamed(words[0]) orelse return null;
    const day = value.number(words[1]) orelse return null;
    if (day < 1 or day >= 32) return null;
    const has_era = words.len > 3 and std.ascii.isAlphabetic(words[3][0]);
    const year = yearOf(words[2], if (has_era) words[3] else null) orelse return null;
    const rest = words[if (has_era) 4 else 3..];
    if (rest.len > 1) return null;
    const hours = if (rest.len == 1) value.angle(rest[0]) orelse return null else 0;

    // Meeus, Astronomical Algorithms, chapter 7.
    const early = month <= 2;
    const y = if (early) year - 1 else year;
    const m: f64 = @floatFromInt(if (early) month + 12 else month);
    const gregorian = year * 10000 + @as(f64, @floatFromInt(month)) * 100 + day >= 15821015;
    const century = @floor(y / 100);
    const shift = if (gregorian) 2 - century + @floor(century / 4) else 0;
    return @floor(365.25 * (y + 4716)) + @floor(30.6001 * (m + 1)) + day + shift - 1524.5 + hours / 24;
}
