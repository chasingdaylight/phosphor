//! How Windows counts the time of files, for `../os.zig`.
//!
//! Source: Microsoft's pages on the types `FILETIME` and `SYSTEMTIME`,
//! <https://learn.microsoft.com/en-us/windows/win32/api/minwinbase/>.
const physical = @import("physical.zig");

/// It counts from the beginning of this year, in units of 100 nanoseconds.
pub const first_year = 1601;
/// The last year that its calendar functions know.
pub const last_year = 30827;
pub const ticks_per_second = 1e7;

/// The Julian date of the beginning of `first_year`.
pub const epoch = 2305813.5;
/// From there to the beginning of 1970.
pub const seconds_to_1970 = (physical.unix_epoch - epoch) * physical.seconds_per_day;

/// The times to ask for: a day after the beginning of the first year, so that
/// local time is not before it, to about the beginning of the last.
pub const first_ticks = physical.seconds_per_day * ticks_per_second;
pub const last_ticks = (last_year - first_year) * physical.days_per_gregorian_year * physical.seconds_per_day * ticks_per_second;
