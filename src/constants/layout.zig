//! How the panes share the window, for `../gui/layout.zig`. Lengths are in
//! pixels at 100 percent.

/// The dome: its share of the window height, and at most of the width, so
/// that a narrow window keeps its right side.
pub const dome_share = 0.75;
pub const dome_max_share = 0.6;
/// Width of the button box and the dials.
pub const controls_width = 420;
/// Room for the button box, so that its height does not limit the buttons.
pub const buttons_height = 316;
pub const dials_height = 240;
/// The inspector pane, left of the command window: its share of their
/// width, and its least width while the command window keeps as much.
pub const inspector_share = 0.3;
pub const inspector_min_width = 260;
/// Room for each clock beside the dome, in characters.
pub const clock_columns = 24;
/// The clocks are written smaller where their words would reach into the dome
/// circle: the least and the most height of their font, in pixels.
pub const clock_font_min_height = 6;
pub const clock_font_max_height = 96;
/// The status bar, at the bottom of the window.
pub const status_height = 24;
/// The theater view, the buttons, and the dials end at this share of the
/// window height, or lower if the buttons and the dials need it.
pub const middle_share = 0.5;
/// The most of the height they take in a window that is too small for them.
pub const middle_max_share = 0.8;
/// The smallest window, inside its frame. The buttons and the dials fit.
pub const min_width = 1100;
pub const min_height = 700;
/// The two buttons that step a paused show, in the title row of the
/// messages: the width of each, and the gap between them. The jog wheel is
/// two gaps to their right.
pub const step_width = 44;
pub const step_gap = 6;
