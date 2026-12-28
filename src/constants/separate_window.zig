//! The first size and place of the windows with one picture, for
//! `../renderer/SeparateWindow.zig`.

/// Height as a share of the screen without its taskbar.
pub const height_share = 0.7;
/// Width and height of the theater picture.
pub const aspect = [2]i32{ 16, 9 };
/// Pixels, if the screen is unknown.
pub const unknown_side = 800;
/// Steps of `Theater.zoom` for one step of the wheel.
pub const zoom_steps = 3;
