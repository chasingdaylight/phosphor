//! What Phosphor does not go beyond: sizes of what it reads and draws, and
//! how deep things may be nested. The sizes of its own buffers and tables,
//! and of what is on the screen, are where they are used.

/// Pixels on a side of the largest picture.
pub const picture = 16384;
/// Seconds that a show runs at most if nothing says when it ends.
pub const show_seconds = 7200;
/// Bytes of a file that is read whole: a model, an animation, a show, a
/// star catalog.
pub const file_bytes = 1 << 30;
/// Bytes of a show's text for `phosphor check`.
pub const checked_bytes = 1 << 28;
/// Bytes of a text that the editor opens.
pub const edited_bytes = 1 << 26;
/// Bytes of the settings, and of the table of asteroids and comets.
pub const settings_bytes = 1 << 20;
/// Bytes of the time zones' file; that of 2026 has a tenth.
pub const time_zone_bytes = 1 << 20;
/// Bytes of the file of the commands typed before, and the lines that are
/// kept when it is tidied.
pub const history_bytes = 1 << 22;
pub const history_lines = 1000;
/// Dots and lines that a program may send to `phosphor serve` for a frame.
pub const served_records = 1 << 26;
/// Pixels of all the frames that wait to be written, for the memory they take.
pub const waiting_pixels = 1 << 28;
/// Models and animations that are read in the background in one go.
pub const read_ahead = 8;
/// How deep objects may be members of one another.
pub const nesting = 12;
/// How deep include files may include others.
pub const include_nesting = 8;
/// How deep animations may be made of others.
pub const animation_nesting = 2;
