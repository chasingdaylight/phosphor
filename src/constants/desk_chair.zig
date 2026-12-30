//! The chair at the desk of the operator, for `../theater/console.zig`.
const shade = @import("console.zig").shade;
const Piece = @import("../theater/DeskChairPiece.zig");

pub const pieces = [_]Piece{
    // The foot, a cross, and the post.
    .{ .height = 0.03, .half = .{ 0.25, 0.03, 0.03 }, .shade = shade.dark },
    .{ .height = 0.03, .half = .{ 0.03, 0.25, 0.03 }, .shade = shade.dark },
    .{ .height = 0.22, .half = .{ 0.03, 0.03, 0.18 }, .shade = shade.dark },
    // The seat and the back.
    .{ .height = 0.44, .half = .{ 0.25, 0.23, 0.05 }, .shade = shade.fabric },
    .{ .back = 0.27, .height = 0.78, .half = .{ 0.24, 0.05, 0.32 }, .lean = 0.15, .shade = shade.fabric },
};
