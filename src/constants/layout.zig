//! How the window is shared out among the panes, for `../gui/layout.zig`.

/// The dome's: of the window's height, and at most of its width, so that a
/// narrow window keeps its right side.
pub const dome_share = 0.75;
pub const dome_most = 0.6;
/// The width of the button box and the dials, before scaling, and the most
/// of the right side that they may take.
pub const buttons_width = 420;
pub const buttons_most = 0.4;
/// The height of the dials, before scaling, and the most of what they share
/// with the button box.
pub const dials_height = 240;
pub const dials_most = 0.5;
