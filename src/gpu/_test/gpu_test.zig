//! Compares the GPU with the processor. Skipped without Vulkan, unless built
//! with `-Drequire-gpu`.
const std = @import("std");
const require_gpu = @import("test_options").require_gpu;
const Gpu = @import("../Gpu.zig");
const Buffer = @import("../Buffer.zig");
const Dome = @import("../Dome.zig");
const Pipelines = @import("../Pipelines.zig");
const Raster = @import("../../render/Raster.zig");
const Image = @import("../../render/Image.zig");
const beam_mod = @import("../../render/beam.zig");
const tone = @import("../../render/tone.zig");
const cover = @import("../cover.zig");
const lens_cover = @import("lens_cover");
const Lids = cover.Lids;

const testing = std.testing;

fn addMarks(raster: *Raster) !void {
    for ([_]f32{ 1, 1.6, 4 }, 0..) |focus, i| {
        const beam: beam_mod.Beam = .ofWidth(raster.size, focus, 2, .{});
        const y: f32 = 60 + 60 * @as(f32, @floatFromInt(i));
        try raster.dot(beam, 90.3, y, 0.8);
        try raster.line(beam, 60, y, 140.5, y + 31, .{ 0.7, 0.7 });
        try raster.line(beam, 140.5, y + 31, 190, y - 20, .{ 0.7, 0 });
    }
}

test "gpu: draws the dome as the processor does" {
    for ([_]f64{ 1, 0.4 }) |opening| try compare(.at(opening));
}

test "cover: the lids open from the line between east and west" {
    const closed: Lids = .at(0);
    const half: Lids = .at(0.5 * lens_cover.clear);
    for ([_][2]f32{ .{ 0, 0 }, .{ 0.9, 0 }, .{ 0, 0.9 }, .{ 0.5, -0.5 } }) |place| {
        try testing.expectEqual(0, cover.transmittance(closed, place[0], place[1]));
        try testing.expectEqual(1, cover.transmittance(.at(1), place[0], place[1]));
    }
    // The shadow is gone before the lids are down.
    const low: Lids = .at(lens_cover.clear);
    try testing.expectEqual(1, cover.transmittance(low, 0, 0.99));
    try testing.expect(low.turned < Lids.open.turned);
    // Halfway: open at the zenith and toward the east, dark at the front.
    try testing.expectEqual(1, cover.transmittance(half, 0, 0));
    try testing.expectEqual(1, cover.transmittance(half, 0.9, 0));
    try testing.expectEqual(1, cover.transmittance(half, 0, 0.4));
    try testing.expectEqual(0, cover.transmittance(half, 0, 0.6));
    try testing.expectEqual(0, cover.transmittance(half, 0, -0.6));
}

fn compare(lids: Lids) !void {
    const size = 255;
    var gpu = Gpu.init(false) catch |err| switch (err) {
        error.NoVulkan => return if (require_gpu) err else error.SkipZigTest,
        else => return err,
    };
    defer gpu.deinit();
    var pipelines: Pipelines = try .init(&gpu, testing.io);
    defer pipelines.deinit(&gpu);
    var raster: Raster = try .init(testing.allocator, testing.io, size);
    defer raster.deinit();
    var dome: Dome = try .init(&gpu, &raster, false);
    defer dome.deinit(&gpu);
    var back: Buffer = .{ .use = .download };
    defer back.deinit(&gpu);
    try back.reserve(&gpu, dome.picture.byteCount());

    try addMarks(&raster);
    _ = try gpu.begin();
    try dome.draw(&gpu, &pipelines, &raster, .{}, .round, lids);
    dome.picture.copyTo(&gpu, &back);
    try gpu.submit(&.{}, &.{});
    try gpu.wait();

    var image: Image = try .init(testing.allocator, size);
    defer image.deinit(testing.allocator);
    try addMarks(&raster);
    raster.finish(&image, .round);
    image.shade(lids);
    const table: tone.Table = .init(.{});
    var worst: u32 = 0;
    var lit: usize = 0;
    var off: usize = 0;
    for (image.energy, 0..) |energy, i| {
        const want = table.of(energy)[1];
        const got = back.bytes[4 * i + 1];
        const by = @max(want, got) - @min(want, got);
        // The two cut off a spot, 4 sigmas out, a pixel apart; that is nearly
        // black.
        off += @intFromBool(by > 2);
        if (@max(want, got) < 40) continue;
        lit += 1;
        worst = @max(worst, by);
    }
    errdefer std.debug.print("{d} lit pixels differ by up to {d}; {d} of all by more than 2\n", .{ lit, worst, off });
    try testing.expect(lit > 1000);
    try testing.expect(worst <= 2);
    try testing.expect(off < image.energy.len / 100);
}
