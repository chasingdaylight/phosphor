const std = @import("std");
const beam_constants = @import("../../constants/beam.zig");
const Image = @import("../Image.zig");
const View = @import("../View.zig");
const Raster = @import("../Raster.zig");
const beam_mod = @import("../beam.zig");
const draw = @import("../draw.zig");
const tone = @import("../tone.zig");
const Model = @import("../../model/Model.zig");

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
    try whole.raster.line(beam, 12, 20, 50, 41, .{ 1, 1 });
    try pieces.raster.line(beam, 12, 20, 31, 30.5, .{ 1, 1 });
    try pieces.raster.line(beam, 31, 30.5, 50, 41, .{ 1, 1 });
    for (whole.finish().energy, pieces.finish().energy) |a, b| try testing.expectApproxEqAbs(a, b, 1e-3);
}

test "beam: defocus spreads a dot, with the light of its source" {
    // Fine enough for the sharp beam.
    const size = 2048;
    var sharp: Marks = try .init(size);
    defer sharp.deinit();
    var soft: Marks = try .init(size);
    defer soft.deinit();
    // The width at which the sharp dot has the light of the defocused source.
    const defocus = 2.0 / (beam_constants.max_focus - 1);
    const width = std.math.lerp(1, beam_constants.defocus.dot_source, defocus);
    try sharp.raster.dot(.ofWidth(size, 1, width, .{}), 128, 128, 1);
    try soft.raster.dot(.init(size, 3), 128, 128, 1);
    try testing.expectApproxEqRel(total(sharp.finish()), total(soft.finish()), 0.01);
    try testing.expect(sharp.image.row(128)[128] > 5 * soft.image.row(128)[128]);
}

test "beam: a line loses light with its blur" {
    var before: f32 = std.math.inf(f32);
    for ([_]f32{ 1, 2, 3, beam_constants.max_focus }) |focus| {
        const beam: beam_mod.Beam = .init(4096, focus);
        // Of a cross section, all of it.
        var light: f32 = 0;
        for (beam.parts()) |part| light += beam.linePeak(part, 1) * part.sigma;
        try testing.expect(light < 0.9 * before);
        before = light;
    }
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

test "beam: defocus is as wide and as bright at any size and thickness" {
    const one: beam_mod.Beam = .ofWidth(4096, beam_constants.max_focus, 1, .{});
    for ([_]beam_mod.Beam{ .ofWidth(4096, beam_constants.max_focus, 0.6, .{}), .ofWidth(1024, beam_constants.max_focus, 0.6, .{}) }, [_]f32{ 1, 4 }) |other, smaller| {
        for (one.parts(), other.parts()) |a, b| {
            try testing.expectApproxEqRel(a.sigma, b.sigma * smaller, 1e-5);
            try testing.expectApproxEqRel(one.linePeak(a, 0.7), other.linePeak(b, 0.7), 1e-5);
        }
    }
}

test "beam: drawn twice, a line has twice the light" {
    const beam: beam_mod.Beam = .init(4096, 1);
    try testing.expectApproxEqRel(2 * beam.linePeak(beam.core, 0.75), beam.linePeak(beam.core, 0.75 * beam.repeated(2)), 1e-5);
}

test "beam: the most defocus is what was asked for" {
    const full_defocus: beam_mod.Defocus = .{ .core = 5, .penumbra = 3, .share = 0.5 };
    const sharp: beam_mod.Beam = .ofWidth(4096, 1, 1, full_defocus);
    const soft: beam_mod.Beam = .ofWidth(4096, beam_constants.max_focus, 1, full_defocus);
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
    try marks.raster.line(beam, 40, 60, 250, 190, .{ 1, 1 });
    var direct: Image = try .init(testing.allocator, 300);
    defer direct.deinit(testing.allocator);
    for (beam.parts()) |part| {
        beam_mod.linePart(&direct, .{ 0, 300 }, part.sigma, 40, 60, 250, 190, @splat(beam.linePeak(part, 1)));
    }
    var peak: f32 = 0;
    for (direct.energy) |value| peak = @max(peak, value);
    for (direct.energy, marks.finish().energy) |a, b| try testing.expectApproxEqAbs(a, b, 0.03 * peak);
}

test "beam: a line fades evenly, in one piece as in many" {
    for ([_]f32{ 1, 4 }) |focus| {
        const beam: beam_mod.Beam = .init(300, focus);
        var whole: Marks = try .init(300);
        defer whole.deinit();
        var pieces: Marks = try .init(300);
        defer pieces.deinit();
        var half: Marks = try .init(300);
        defer half.deinit();
        // Within a piece, light changes linearly, not brightness.
        const steps = 40;
        try whole.raster.line(beam, 30, 150.5, 270, 150.5, .{ 1, 0 });
        for (0..steps) |i| {
            const a = @as(f32, @floatFromInt(i)) / steps;
            const b = @as(f32, @floatFromInt(i + 1)) / steps;
            const power = 1.0 / beam_constants.response;
            try pieces.raster.line(beam, 30 + 240 * a, 150.5, 30 + 240 * b, 150.5, .{ std.math.pow(f32, 1 - a, power), std.math.pow(f32, 1 - b, power) });
        }
        try half.raster.line(beam, 30, 150.5, 270, 150.5, @splat(1));
        const one = whole.finish();
        const full = half.finish();
        const peak = full.row(150)[150];
        for (one.energy, pieces.finish().energy) |a, b| try testing.expectApproxEqAbs(a, b, 0.01 * peak);
        try testing.expectApproxEqRel(0.5 * total(full), total(one), 0.01);
        try testing.expectApproxEqAbs(0.75 * peak, one.row(150)[90], 0.01 * peak);
        try testing.expectApproxEqAbs(0.25 * peak, one.row(150)[210], 0.01 * peak);
    }
}

test "draw: a line fades from point to point" {
    const view: View = try .init(.{ 0, 0, 1 }, .{ 0, 1, 0 }, 180, 400);
    const beam: beam_mod.Beam = .init(400, 1);
    var pictures: [3]Marks = undefined;
    for (&pictures, [_][2]f32{ .{ 1, 0 }, .{ 0, 1 }, .{ 0.5, 0.5 } }) |*it, levels| {
        it.* = try .init(400);
        var records = [_]Model.Record{
            .{ .kind = .move, .point = .{ .pos = .{ -1, 0, 1 }, .brightness = levels[0] } },
            .{ .kind = .draw, .point = .{ .pos = .{ 1, 0, 1 }, .brightness = levels[1] } },
        };
        const model: Model = .{ .arena = .init(testing.allocator), .records = &records };
        try draw.model(&it.raster, &view, beam, &model, 0, .{});
        _ = it.finish();
    }
    defer for (&pictures) |*it| it.deinit();
    const falling = pictures[0].image.row(200);
    const rising = pictures[1].image.row(200);
    const even = pictures[2].image.row(200);
    try testing.expect(falling[110] > 10 * falling[280]);
    // Halfway, all are equally bright; rising mirrors falling.
    try testing.expectApproxEqRel(even[200], falling[200], 0.03);
    for (0..400) |x| try testing.expectApproxEqAbs(falling[x], rising[399 - x], 0.01);
}

test "tone: the phosphor goes evenly from white to green" {
    for ([_]f64{ 0, 50, 100 }, [_][3]f32{ beam_constants.white, .{ 0.775, 1, 0.675 }, beam_constants.green }) |percent, wanted| {
        for (wanted, tone.phosphor(percent)) |part, found| try testing.expectApproxEqAbs(part, found, 1e-6);
    }
}
