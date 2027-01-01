//! The picture that the projector tube draws, which is not the dome master:
//! the lens covers less than half a sphere and stands below the middle of
//! the dome, so a spot between the zenith and the springline is drawn
//! nearer the middle of the tube. Phosphor does not draw with it yet.
const std = @import("std");
const sizes = @import("../constants/lens.zig");
const dome_master = @import("dome_master.zig");

const Spot = dome_master.Spot;

/// How far from the middle of the tube a spot is drawn, when the dome
/// master has it at `from_zenith`. Both are 0 at the zenith and 1 at the
/// springline. The lens covers `field` degrees, at most 180, in even steps
/// of the angle; with 180 nothing changes.
pub fn radius(from_zenith: f64, field: f64) f64 {
    const half = std.math.degreesToRadians(field / 2);
    const angle = from_zenith * std.math.pi / 2;
    // The lens is this far below the middle, in radii of the dome.
    const below = @cos(half) / @sin(half);
    return std.math.atan2(@sin(angle), @cos(angle) + below) / half;
}

/// Where the tube draws a spot of the dome master, with the lens of a
/// Digistar II.
pub fn spot(at: Spot) Spot {
    const from_zenith = @sqrt(at[0] * at[0] + at[1] * at[1]);
    if (from_zenith == 0) return at;
    const scale = radius(from_zenith, sizes.field) / from_zenith;
    return .{ at[0] * scale, at[1] * scale };
}

/// Moves pieces of the dome master to where the tube draws them.
pub fn bend(pieces: []dome_master.Piece) void {
    for (pieces) |*piece| piece.* = .{ spot(piece[0]), spot(piece[1]) };
}

/// Moves spots of the dome master to where the tube draws them.
pub fn bendSpots(spots: []Spot) void {
    for (spots) |*at| at.* = spot(at.*);
}

/// Moves dots of the dome master to where the tube draws them.
pub fn bendDots(dots: []dome_master.Dot) void {
    for (dots) |*dot| dot.at = spot(dot.at);
}
