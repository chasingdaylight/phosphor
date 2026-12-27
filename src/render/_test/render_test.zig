const std = @import("std");
const display = @import("../../constants/display.zig");
const Image = @import("../Image.zig");
const View = @import("../View.zig");
const Raster = @import("../Raster.zig");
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

const Marks = struct {
    raster: Raster,
    image: Image,

    fn init(size: u32) !Marks {
        return .{ .raster = try .init(testing.allocator, testing.io, size), .image = try .init(testing.allocator, size) };
    }

    fn deinit(marks: *Marks) void {
        marks.raster.deinit();
        marks.image.deinit(testing.allocator);
    }

    fn finish(marks: *Marks) *Image {
        marks.raster.finish(&marks.image, .square);
        return &marks.image;
    }
};

test "beam: a line in two pieces deposits what one piece does" {
    const beam: beam_mod.Beam = .init(64, 2);
    var whole: Marks = try .init(64);
    defer whole.deinit();
    var pieces: Marks = try .init(64);
    defer pieces.deinit();
    try whole.raster.line(beam, 12, 20, 50, 41, 1);
    try pieces.raster.line(beam, 12, 20, 31, 30.5, 1);
    try pieces.raster.line(beam, 31, 30.5, 50, 41, 1);
    for (whole.finish().energy, pieces.finish().energy) |a, b| try testing.expectApproxEqAbs(a, b, 1e-3);
}

test "beam: defocus spreads a dot without changing its energy" {
    var sharp: Marks = try .init(256);
    defer sharp.deinit();
    var soft: Marks = try .init(256);
    defer soft.deinit();
    try sharp.raster.dot(.init(256, 1), 128, 128, 1);
    try soft.raster.dot(.init(256, 3), 128, 128, 1);
    try testing.expectApproxEqRel(total(sharp.finish()), total(soft.finish()), 0.01);
    try testing.expect(sharp.image.row(128)[128] > 5 * soft.image.row(128)[128]);
}

test "beam: width thickens a line just as bright; the thinnest dims" {
    const usual: beam_mod.Beam = .init(4096, 1);
    const thick: beam_mod.Beam = .ofWidth(4096, 1, 2, .{});
    try testing.expectApproxEqRel(2 * usual.core.sigma, thick.core.sigma, 1e-6);
    try testing.expectApproxEqRel(usual.linePeak(usual.core, 1), thick.linePeak(thick.core, 1), 1e-6);
    const thin: beam_mod.Beam = .ofWidth(512, 1, 0.5, .{});
    const coarse: beam_mod.Beam = .init(512, 1);
    try testing.expectEqual(coarse.core.sigma, thin.core.sigma);
    try testing.expectApproxEqRel(0.5 * coarse.linePeak(coarse.core, 1), thin.linePeak(thin.core, 1), 1e-6);
}

test "beam: a defocused spot has a penumbra beyond its core" {
    const beam: beam_mod.Beam = .init(256, 3);
    try testing.expect(beam.penumbra.sigma > 2 * beam.core.sigma);
    try testing.expectApproxEqAbs(@as(f32, 1), beam.core.share + beam.penumbra.share, 1e-6);
    var soft: Marks = try .init(256);
    defer soft.deinit();
    try soft.raster.dot(beam, 128, 128, 1);
    const image = soft.finish();
    const far: usize = @intFromFloat(128 + 4 * beam.core.sigma);
    try testing.expect(image.row(128)[far] > 0);
    try testing.expect(image.row(128)[far] < 0.2 * image.row(128)[128]);
}

test "beam: the most defocus is what was asked for" {
    const most: beam_mod.Defocus = .{ .core = 5, .penumbra = 3, .share = 0.5 };
    const sharp: beam_mod.Beam = .ofWidth(4096, 1, 1, most);
    const soft: beam_mod.Beam = .ofWidth(4096, display.most_focus, 1, most);
    try testing.expectEqual(@as(f32, 0), sharp.penumbra.share);
    try testing.expectApproxEqRel(5 * sharp.core.sigma, soft.core.sigma, 1e-6);
    try testing.expectApproxEqRel(3 * soft.core.sigma, soft.penumbra.sigma, 1e-6);
    try testing.expectApproxEqAbs(@as(f32, 0.5), soft.penumbra.share, 1e-6);
    const none: beam_mod.Beam = .ofWidth(4096, 3, 1, .{ .share = 0 });
    try testing.expectEqual(@as(f32, 1), none.core.share);
}

test "raster: a wide line at reduced size matches one at full size" {
    var marks: Marks = try .init(300);
    defer marks.deinit();
    const beam: beam_mod.Beam = .init(300, 4);
    try marks.raster.line(beam, 40, 60, 250, 190, 1);
    var direct: Image = try .init(testing.allocator, 300);
    defer direct.deinit(testing.allocator);
    for (beam.parts()) |part| {
        beam_mod.linePart(&direct, .{ 0, 300 }, part.sigma, 40, 60, 250, 190, beam.linePeak(part, 1));
    }
    var peak: f32 = 0;
    for (direct.energy) |value| peak = @max(peak, value);
    for (direct.energy, marks.finish().energy) |a, b| try testing.expectApproxEqAbs(a, b, 0.03 * peak);
}
