//! The dials: how many there are, and how far a turn goes until a show sets a
//! scale. The original values are not known; these are ours.

/// Two columns side by side, numbered from the top down.
pub const columns = 2;
pub const rows = 4;
pub const count = columns * rows;

/// Degrees.
pub const angle = 90.0;
/// Degrees per second.
pub const angle_rate = 10.0;
/// A share of the present distance. Where there is none: light years, or
/// astronomical units for the observer.
pub const distance_share = 1.0;
pub const distance = 1.0;
/// Share of the distance, per second.
pub const speed_share = 0.1;
pub const days = 1.0;
pub const days_per_second = 1.0;
/// Times the speed at which the Earth turns.
pub const diurnal = 1000.0;
pub const percent = 100.0;
pub const parameter = 1.0;
/// Animation frames, or frames per second.
pub const frames = 25.0;

/// Seconds without movement until a dial outside the program rests.
pub const idle_timeout = 0.5;

/// A dial or the jog wheel is dragged sideways: columns of text that the
/// mouse moves for one turn, clockwise to the right.
pub const drag_columns = 28.0;

/// Part of a turn for one line of the mouse wheel; a notch is three lines.
pub const turn_per_wheel_line = 1.0 / 192.0;
/// Factors on a turn with Shift and Ctrl.
pub const fine = 0.1;
pub const coarse = 10.0;
