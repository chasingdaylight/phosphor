//! The numbers of a PNG file, for `../render/png.zig`.

pub const signature = "\x89PNG\r\n\x1a\n";
/// Bits per color part, and the color type: red, green, and blue.
pub const bits = 8;
pub const rgb = 2;
/// The same with alpha, which only `../render/png_read.zig` reads.
pub const rgb_alpha = 6;
