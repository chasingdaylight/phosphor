const std = @import("std");
const Image = @import("../Image.zig");
const View = @import("../View.zig");
const beam_mod = @import("../beam.zig");

const testing = std.testing;

fn total(image: *const Image) f64 {
    var sum: f64 = 0;
    for (image.energy) |value| sum += value;
    return sum;
}

test "view: zenith at the center, front at the bottom, right at the right" {
    const view: View = try .init(.{ 0, 0, 1 }, .{ 0, 1, 0.5 }, 180, 100);
    const zenith = view.project(.{ 0, 0, 5 }).?;
    try testing.expectApproxEqAbs(@as(f32, 50), zenith.x, 1e-4);
    try testing.expectApproxEqAbs(@as(f32, 50), zenith.y, 1e-4);
    const front = view.project(.{ 0, 3, 0 }).?;
    try testing.expectApproxEqAbs(@as(f32, 50), front.x, 1e-4);
    try testing.expectApproxEqAbs(@as(f32, 100), front.y, 1e-4);
    const right = view.project(.{ 1, 0, 1 }).?;
    try testing.expectApproxEqAbs(@as(f32, 75), right.x, 1e-4);
    try testing.expect(view.inField(right));
    try testing.expect(!view.inField(view.project(.{ 1, 0, -0.1 }).?));
    try testing.expectEqual(@as(?View.Spot, null), view.project(.{ 0, 0, 0 }));
    try testing.expectError(error.BadDirections, View.init(.{ 0, 0, 1 }, .{ 0, 0, 2 }, 180, 100));
}

test "beam: a line in two pieces deposits what one piece does" {
    const beam: beam_mod.Beam = .init(64, 2);
    var whole: Image = try .init(testing.allocator, 64);
    defer whole.deinit(testing.allocator);
    var pieces: Image = try .init(testing.allocator, 64);
    defer pieces.deinit(testing.allocator);
    beam_mod.line(&whole, beam, 12, 20, 50, 41, 1);
    beam_mod.line(&pieces, beam, 12, 20, 31, 30.5, 1);
    beam_mod.line(&pieces, beam, 31, 30.5, 50, 41, 1);
    for (whole.energy, pieces.energy) |a, b| try testing.expectApproxEqAbs(a, b, 1e-4);
}

test "beam: defocus spreads a dot without changing its energy" {
    var sharp: Image = try .init(testing.allocator, 256);
    defer sharp.deinit(testing.allocator);
    var soft: Image = try .init(testing.allocator, 256);
    defer soft.deinit(testing.allocator);
    beam_mod.dot(&sharp, .init(256, 1), 128, 128, 1);
    beam_mod.dot(&soft, .init(256, 3), 128, 128, 1);
    try testing.expectApproxEqRel(total(&sharp), total(&soft), 0.01);
    try testing.expect(sharp.row(128)[128] > 5 * soft.row(128)[128]);
}

test "beam: a defocused spot has a penumbra beyond its core" {
    const beam: beam_mod.Beam = .init(256, 3);
    try testing.expect(beam.penumbra.sigma > 2 * beam.core.sigma);
    try testing.expectApproxEqAbs(@as(f32, 1), beam.core.share + beam.penumbra.share, 1e-6);
    var soft: Image = try .init(testing.allocator, 256);
    defer soft.deinit(testing.allocator);
    beam_mod.dot(&soft, beam, 128, 128, 1);
    const far: usize = @intFromFloat(128 + 4 * beam.core.sigma);
    try testing.expect(soft.row(128)[far] > 0);
    try testing.expect(soft.row(128)[far] < 0.2 * soft.row(128)[128]);
}
