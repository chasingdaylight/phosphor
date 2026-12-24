//! Numbers, angles and distances as show files write them.
const std = @import("std");
const Model = @import("../model/Model.zig");

pub const astronomical_unit = 1.495978707e11;

pub fn number(text: []const u8) ?f64 {
    const value = std.fmt.parseFloat(f64, text) catch return null;
    return if (std.math.isFinite(value)) value else null;
}

/// `[-]a[:b[:c]]` with decimals in any field, as a + b/60 + c/3600:
/// degrees, or hours for a right ascension.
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

/// Light years per unit; null for an unknown unit.
fn unitSize(unit: []const u8) ?f64 {
    const Unit = enum { ly, km, m, au, a };
    inline for (comptime std.enums.values(Unit)) |tag| {
        if (std.ascii.eqlIgnoreCase(unit, @tagName(tag))) return switch (tag) {
            .ly => 1,
            .km => 1000.0 / Model.light_year,
            .m => 1.0 / Model.light_year,
            .au, .a => astronomical_unit / Model.light_year,
        };
    }
    return null;
}

/// A distance in light years at `words[at.*]`, with its unit glued
/// on or in the next word; advances `at` past what it used.
pub fn distance(words: []const []const u8, at: *usize) ?f64 {
    if (at.* >= words.len) return null;
    const word = words[at.*];
    var split = word.len;
    while (split > 0 and std.ascii.isAlphabetic(word[split - 1])) split -= 1;
    // An exponent's `e` is a letter too.
    if (number(word)) |plain| {
        at.* += 1;
        if (at.* < words.len) {
            if (unitSize(words[at.*])) |size| {
                at.* += 1;
                return plain * size;
            }
        }
        return plain;
    }
    const value = number(word[0..split]) orelse return null;
    const size = unitSize(word[split..]) orelse return null;
    at.* += 1;
    return value * size;
}
