//! Where the time zones come from, and what counts as wrong in their file,
//! for `../site/tz/`.
const std = @import("std");

/// The folder of the latest release of the IANA Time Zone Database, and the
/// files fetched from it.
pub const folder = "https://data.iana.org/time-zones/tzdb/";
pub const version_file = "version";
pub const data_file = "tzdata.zi";
/// The server is asked again this long after it answered.
pub const check_interval: std.Io.Duration = .fromSeconds(24 * std.time.s_per_hour);
/// Added to the name of the time zone file, for the file that says when the
/// server was asked, and the release known then.
pub const check_file_suffix = ".asked";
/// A server that sends nothing for this long is given up.
pub const timeout: std.Io.Duration = .fromSeconds(10);
/// The first and last year the file may name, all in the Gregorian calendar.
pub const years = [2]i64{ 1600, 2500 };
/// Seconds from 1970; times beyond are cut to it.
pub const max_seconds = 1e15;
