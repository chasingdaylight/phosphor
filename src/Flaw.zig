//! A problem in a text file of a show, a model, or an animation list, for
//! its author. The message is Markdown: words of the file and keywords are
//! in backticks.

/// Counted from 1.
line: u32,
/// The part of the line at fault, in bytes.
start: usize,
end: usize,
/// Phosphor also refuses or skips it.
refused: bool,
message: []const u8,
