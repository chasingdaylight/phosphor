//! The limits of Phosphor: sizes of what it reads and draws, and how deep
//! things may be nested. The sizes of its own buffers and tables, and of what
//! is on the screen, are where they are used.

/// Pixels per side of the largest picture.
pub const picture = 16384;
/// Most seconds a show runs if nothing says when it ends.
pub const show_seconds = 7200;
/// Bytes of a file read whole: a model, an animation, a show, or a star
/// catalog.
pub const file_bytes = 1 << 30;
/// Bytes of a show text for `phosphor check`.
pub const checked_bytes = 1 << 28;
/// Bytes of a text that the editor opens.
pub const edited_bytes = 1 << 26;
/// Bytes of the settings, and of the asteroid and comet table.
pub const settings_bytes = 1 << 20;
/// Bytes of the time zone file; that of 2026 has a tenth.
pub const time_zone_bytes = 1 << 20;
/// Bytes of the command history file, and the lines kept when it is tidied.
pub const history_bytes = 1 << 22;
pub const history_lines = 1000;
/// Bytes of a message to `phosphor renderer` through a pipe: 50 million dots
/// or lines per frame.
pub const request_bytes = 1 << 30;
/// Pixels of all frames waiting to be written, because of the memory they
/// take.
pub const waiting_pixels = 1 << 28;
/// Models and animations read in the background in one go.
pub const read_ahead = 8;
/// How deep objects may be members of one another.
pub const nesting = 12;
/// How deep include files may include others.
pub const include_nesting = 8;
/// How deep animations may be made of others.
pub const animation_nesting = 2;
