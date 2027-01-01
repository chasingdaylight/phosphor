//! Numbers, angles, and distances as show files write them.
const std = @import("std");
const physical = @import("../constants/physical.zig");

pub fn number(text: []const u8) ?f64 {
    const value = std.fmt.parseFloat(f64, text) catch return null;
    return if (std.math.isFinite(value)) value else null;
}

/// `[-]a[:b[:c]]` with decimals in any field, as a + b/60 + c/3600: degrees,
/// or hours for a right ascension.
pub fn angle(text: []const u8) ?f64 {
    if (text.len == 0) return null;
    const negative = text[0] == '-';
    const body = if (negative or text[0] == '+') text[1..] else text;
    var total: f64 = 0;
    var unit: f64 = 1;
    var fields: usize = 0;
    var parts = std.mem.splitScalar(u8, body, ':');
    while (parts.next()) |part| {
        fields += 1;
        if (fields > 3) return null;
        const value = if (part.len == 0) 0 else number(part) orelse return null;
        if (value < 0) return null;
        total += value * unit;
        unit /= 60;
    }
    return if (negative) -total else total;
}

const Unit = enum { ly, km, au, miles };

/// Light years per unit; null if unknown. Units may be shortened, so `m` is a
/// mile.
pub fn unitSize(unit: []const u8) ?f64 {
    if (unit.len == 0) return null;
    for (std.enums.values(Unit)) |tag| if (std.ascii.startsWithIgnoreCase(@tagName(tag), unit)) return switch (tag) {
        .ly => 1,
        .km => 1000.0 / physical.light_year,
        .au => physical.astronomical_unit / physical.light_year,
        .miles => physical.mile / physical.light_year,
    };
    return null;
}

/// Degrees within half a turn, as all angles except rates are kept.
pub fn wrapped(degrees: f64) f64 {
    const left = @rem(degrees, 360);
    return if (@abs(left) > 180) left - std.math.copysign(@as(f64, 360), left) else left;
}

/// A right ascension in hours, from 0 to 24.
pub fn hours(degrees: f64) f64 {
    return @mod(degrees, 360) / physical.degrees_per_hour;
}

/// 0 for less than `threshold`, to avoid showing a zero with a sign.
pub fn snapToZero(degrees: f64, threshold: f64) f64 {
    return if (@abs(degrees) < threshold) 0 else degrees;
}

/// A distance in light years at `words[at.*]`, with its unit glued on or in
/// the next word; advances `at` past what it used.
pub fn distance(words: []const []const u8, at: *usize) ?f64 {
    if (at.* >= words.len) return null;
    const word = words[at.*];
    var split = word.len;
    while (split > 0 and std.ascii.isAlphabetic(word[split - 1])) split -= 1;
    // The `e` of an exponent is also a letter.
    if (number(word)) |only| {
        at.* += 1;
        if (at.* < words.len) {
            if (unitSize(words[at.*])) |size| {
                at.* += 1;
                return only * size;
            }
        }
        return only;
    }
    const value = number(word[0..split]) orelse return null;
    const size = unitSize(word[split..]) orelse return null;
    at.* += 1;
    return value * size;
}
