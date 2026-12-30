//! A box on the computer: its middle from that of the computer.
const Fitting = @import("ComputerFitting.zig");

at: [2]f64,
half: [3]f32,
shade: f32,
tint: [3]f32,
fittings: []const Fitting,
