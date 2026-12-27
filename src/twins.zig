//! Shows, models and animations are often there twice: as the text that a
//! person wrote, and compiled. Both are read; this is what they have in
//! common. How they are put together is in `show/compiled/join.zig`,
//! `model/join.zig` and `anim/join.zig`.
const std = @import("std");

pub const Side = enum { text, compiled };

/// Which of the two counts. The text does, also where both are whole and
/// differ: it is damaged far less often, and it is the author's last word.
/// Only where it cannot be read does the compiled file stand in for it.
pub fn preferred(text_whole: bool, compiled_whole: bool) Side {
    return if (!text_whole and compiled_whole) .compiled else .text;
}

/// The bit that failing storage has cleared in some files, in one byte
/// here and there: `e` became `a`, and `-` became `)`.
pub const lost_bit = 0x04;

/// A text written so much later than its compiled file was edited since:
/// nothing old is put into it. A fresh copy of an archive has both within
/// seconds.
pub const clearly_newer = 10 * std.time.ns_per_min;

/// Compiled files have numbers of 4 bytes; what they leave of a number
/// written with more digits.
const rounding = 2e-6;

pub fn near(a: f64, b: f64) bool {
    return nearFor(a, b, @max(@abs(a), @abs(b)));
}

/// The same for a part of something of that size.
pub fn nearFor(a: f64, b: f64, size: f64) bool {
    return a == b or @abs(a - b) <= rounding * size;
}

test preferred {
    try std.testing.expectEqual(Side.text, preferred(true, true));
    try std.testing.expectEqual(Side.compiled, preferred(false, true));
    try std.testing.expectEqual(Side.text, preferred(false, false));
}
