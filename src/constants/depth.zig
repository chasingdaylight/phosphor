//! How much light the brightness of a model stands for, for
//! `../render/depth.zig`.

/// Brightness, and the binary logarithm of its strength. Measured in models
/// that a Digistar II compiled.
pub const table = [_][2]f64{
    .{ 0.1, 103.766 },  .{ 0.2, 106.895 }, .{ 0.25, 107.911 }, .{ 0.3, 109.063 },
    .{ 0.35, 110.353 }, .{ 0.4, 111.651 }, .{ 0.45, 112.962 }, .{ 0.5, 114.273 },
    .{ 0.55, 115.574 }, .{ 0.6, 116.861 }, .{ 0.65, 118.131 }, .{ 0.7, 119.381 },
    .{ 0.75, 120.594 }, .{ 0.8, 121.822 }, .{ 0.9, 124.18 },   .{ 1, 126.459 },
};
