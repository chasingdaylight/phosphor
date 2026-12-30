//! How many lines of the messages and the command window one can scroll back,
//! for `../site/Settings.zig`.

pub const default = 10_000;
pub const range = .{ 100, 1_000_000 };
/// Rows of one wrapped line that a text pane finds at once; a line of more
/// rows is read again for each such part.
pub const rows_at_once = 64;
