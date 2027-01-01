//! The numbering of time code frames, for `../show/frame_rate.zig`, by the
//! SMPTE 12M standard.

/// The exact rate of 29.97 frames per second.
pub const ntsc = 30_000.0 / 1_001.0;
/// Drop-frame numbering leaves out so many numbers at the start of each minute,
/// except every tenth, to keep up with the clock. At 29.97; twice as many at
/// 59.94.
pub const dropped = 2;
pub const frames_in_minute = 60 * 30 - dropped;
pub const frames_in_ten_minutes = 10 * 60 * 30 - 9 * dropped;
/// Frames per second by which a rate may miss 23.976, 29.97, or 59.94 and
/// still be that rate.
pub const rate_tolerance = 0.005;
/// Time by which a moment may fall short of its frame, in frames.
pub const slack = 0.001;
