//! Where the time zones come from, and what is taken for wrong in their
//! file, for `../site/tz/`.
const std = @import("std");

/// The folder of the IANA Time Zone Database with the files of its latest
/// release, and what is fetched from there.
pub const folder = "https://data.iana.org/time-zones/tzdb/";
pub const version_file = "version";
pub const data_file = "tzdata.zi";
/// A server that sends nothing for so long is given up.
pub const patience: std.Io.Duration = .fromSeconds(10);
/// The first and the last year that the file may name, all of them of the
/// Gregorian calendar.
pub const years = [2]i64{ 1600, 2500 };
/// Seconds from 1970: times beyond it are taken for it.
pub const most_seconds = 1e15;
