//! The cord of the mouse, for `../theater/mouse.zig`. Meters on the desk of
//! the operator, as in `mouse.zig`.
const CordPiece = @import("../theater/CordPiece.zig");

/// Half its thickness.
pub const half = 0.002;
/// From the mouse to the wall of the desk.
pub const pieces = [_]CordPiece{
    .{ .side = -0.336, .back = 0.498, .up = 0.006, .half_length = 0.026, .turn = -0.12 },
    .{ .side = -0.325, .back = 0.441, .up = 0, .half_length = 0.036, .turn = -0.25 },
    .{ .side = -0.302, .back = 0.379, .up = 0, .half_length = 0.032, .turn = -0.45 },
    .{ .side = -0.276, .back = 0.317, .up = 0, .half_length = 0.037, .turn = -0.35 },
    .{ .side = -0.255, .back = 0.143, .up = 0, .half_length = 0.14, .turn = -0.06 },
};
