//! The GPU against the processor. Skipped where there is no Vulkan.
const std = @import("std");
const Gpu = @import("../Gpu.zig");
const Buffer = @import("../Buffer.zig");
const Dome = @import("../Dome.zig");
const Pipelines = @import("../Pipelines.zig");
const Raster = @import("../../render/Raster.zig");
const Image = @import("../../render/Image.zig");
const beam_mod = @import("../../render/beam.zig");
const tone = @import("../../render/tone.zig");

const testing = std.testing;

fn addMarks(raster: *Raster) !void {
    for ([_]f32{ 1, 1.6, 4 }, 0..) |focus, i| {
        const beam: beam_mod.Beam = .init(raster.size, focus);
        const y: f32 = 60 + 60 * @as(f32, @floatFromInt(i));
        try raster.dot(beam, 90.3, y, 0.8);
        try raster.line(beam, 60, y, 140.5, y + 31, 0.7);
        try raster.line(beam, 140.5, y + 31, 190, y - 20, 0.7);
    }
}

test "gpu: draws the dome as the processor does" {
    const size = 255;
    var gpu = Gpu.init(false) catch |err| switch (err) {
        error.NoVulkan => return error.SkipZigTest,
        else => return err,
    };
    defer gpu.deinit();
    var pipelines: Pipelines = try .init(&gpu);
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
    try dome.draw(&gpu, &pipelines, &raster, .{}, .round);
    dome.picture.copyTo(&gpu, &back);
    try gpu.submit(.none, .none);
    try gpu.wait();

    var image: Image = try .init(testing.allocator, size);
    defer image.deinit(testing.allocator);
    try addMarks(&raster);
    raster.finish(&image, .round);
    const table: tone.Table = .init(.{});
    var worst: u32 = 0;
    var lit: usize = 0;
    var off: usize = 0;
    for (image.energy, 0..) |energy, i| {
        const want = table.of(energy)[1];
        const got = back.bytes[4 * i + 1];
        const by = @max(want, got) - @min(want, got);
        // Where a spot ends, 4 sigmas out, the two cut it off a pixel
        // apart; that is nearly black.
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
