//! The dials: how many there are, and how far a turn goes while no show
//! has set a scale. Original values are not known; these are ours.

/// Two columns, one beside the other, numbered from the top down.
pub const columns = 2;
pub const rows = 4;
pub const count = columns * rows;

/// Degrees.
pub const angle = 90.0;
/// Degrees per second.
pub const angle_rate = 10.0;
/// Of the distance that is there; and light years, or for the observer
/// astronomical units, where there is none.
pub const distance_share = 1.0;
pub const distance = 1.0;
/// Of the distance, per second.
pub const speed_share = 0.1;
pub const days = 1.0;
pub const days_per_second = 1.0;
/// Times as fast as the Earth turns.
pub const diurnal = 1000.0;
pub const percent = 100.0;
pub const parameter = 1.0;
/// Animation frames, or those per second.
pub const frames = 25.0;

/// Seconds without movement after which a dial outside the program rests.
pub const rest = 0.5;

/// Of a turn: a line of the mouse wheel, of which a notch is three.
pub const line = 1.0 / 192.0;
/// What Shift and Ctrl make of a turn.
pub const fine = 0.1;
pub const coarse = 10.0;
