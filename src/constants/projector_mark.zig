//! The nameplate on the projector: a red square with initials, the name
//! beside it, and the product below. Meters, on the door; the shaders import
//! it by the name that `build.zig` gives it. It is a parody of the mark on a
//! Digistar II, not the mark of our actual company. No rights are claimed to
//! the original mark or intended use of it for purposes other than parody here.

pub const letters = @import("projector_mark_letters.zig");

/// Which side door has it, as the sign of x: -1 is the right of the audience,
/// as on a Digistar II.
pub const toward = -1;

/// The upper left corner of the square: from the left edge of the cabinet, and
/// up from the floor.
pub const left = 0.185;
pub const top = 1.079;
pub const square = 0.0615;

/// Linear light that it sends back.
pub const red = [3]f32{ 0.58, 0.026, 0.032 };
pub const white = 0.8;

/// The picture that the letters are drawn into: pixels per side of the square,
/// and across and down, from its upper left corner. It has room for all letters
/// and a blank edge.
pub const picture = struct {
    pub const per_side = 256;
    pub const columns = 1408;
    pub const rows = 352;
};
/// Between the name and the product, down from the top of the square in sides of
/// it.
pub const between = 0.96;
