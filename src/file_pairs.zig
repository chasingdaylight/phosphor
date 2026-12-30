//! Shows, models, and animations often exist twice: as text written by a
//! person, and compiled. Both are read; this is what the three have in
//! common. They are combined in `show/compiled/join.zig`, `model/join.zig`,
//! and `anim/join.zig`.
const std = @import("std");

pub const Side = enum { text, compiled };

/// The text wins, even if both are whole but differ: it is damaged far less
/// often and is the last word of the author. The compiled file is used only
/// if the text cannot be read.
pub fn preferred(text_valid: bool, compiled_valid: bool) Side {
    return if (!text_valid and compiled_valid) .compiled else .text;
}

/// The bit that failing storage cleared in scattered bytes of some files:
/// `e` became `a`, and `-` became `)`.
pub const lost_bit = 0x04;

/// A text newer than its compiled file by this much was edited since, so
/// nothing old is put into it. In a fresh copy of an archive, both are
/// within seconds.
pub const newer_threshold_ns = 10 * std.time.ns_per_min;

/// Relative error of the 4-byte numbers in compiled files, for a number
/// written with more digits.
const relative_tolerance = 2e-6;

pub fn near(a: f64, b: f64) bool {
    return nearFor(a, b, @max(@abs(a), @abs(b)));
}

/// The same for a part of something of that `size`.
pub fn nearFor(a: f64, b: f64, size: f64) bool {
    return a == b or @abs(a - b) <= relative_tolerance * size;
}

test preferred {
    try std.testing.expectEqual(Side.text, preferred(true, true));
    try std.testing.expectEqual(Side.compiled, preferred(false, true));
    try std.testing.expectEqual(Side.text, preferred(false, false));
}
