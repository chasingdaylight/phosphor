//! How the help window shows the pictures of its pages.

/// The unit of sizes in a text control: twentieths of a point.
pub const twips_per_inch = 1440;
/// The pixels per inch at which a pixel of a picture is one of the screen.
pub const plain_pixels_per_inch = 96;
/// The largest size that the control takes for a picture, in twips.
pub const most_twips = 32767;
/// Pixels left free beside a picture that fills the width.
pub const side_room = 4;
/// The most pixels across or down that an SVG file is taken to ask for.
pub const most_svg_pixels = 8192;
