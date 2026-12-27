//! How the panes share the window, for `../gui/layout.zig`.

/// The dome: its share of the window height, and at most of the width, so
/// that a narrow window keeps its right side.
pub const dome_share = 0.75;
pub const dome_most = 0.6;
/// Width of the button box and the dials before scaling, and the most of the
/// right side they may take.
pub const buttons_width = 420;
pub const buttons_most = 0.4;
/// Height of the dials before scaling, and the most of the space shared with
/// the button box.
pub const dials_height = 240;
pub const dials_most = 0.5;
