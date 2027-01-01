//! Draws lines on the GPU and looks at the pixels. Skipped without Vulkan,
//! unless built with `-Drequire-gpu`.
const std = @import("std");
const require_gpu = @import("test_options").require_gpu;
const Buffer = @import("../Buffer.zig");
const Gpu = @import("../Gpu.zig");
const LineCamera = @import("../LineCamera.zig");
const LineList = @import("../LineList.zig");
const Lines = @import("../Lines.zig");
const Texture = @import("../Texture.zig");
const pass = @import("../pass.zig");

const testing = std.testing;

const size = 64;

/// Blue, green, and red of a pixel.
fn pixel(bytes: []const u8, x: usize, y: usize) [3]u8 {
    return bytes[(y * size + x) * 4 ..][0..3].*;
}

test "lines: as wide as each says, with round ends, over what is there" {
    var gpu = Gpu.init(false) catch |err| switch (err) {
        error.NoVulkan => return if (require_gpu) err else error.SkipZigTest,
        else => return err,
    };
    defer gpu.deinit();
    var lines: Lines = try .init(&gpu);
    defer lines.deinit(&gpu);
    var picture: Texture = try .init(&gpu, .{ .width = size, .height = size });
    defer picture.deinit(&gpu);
    var back: Buffer = .{ .use = .download };
    defer back.deinit(&gpu);
    try back.reserve(&gpu, picture.byteCount());

    var list: LineList = .{ .gpa = testing.allocator };
    defer list.deinit();
    // Red, 6 pixels wide, from 16 to 48 across the middle; a green dot of
    // 4 pixels above it; and a line behind the camera.
    try list.line(.{ -0.5, 0, 1 }, .{ 0.5, 0, 1 }, 0xff0000, 3);
    try list.dot(.{ 0, 0.5, 1 }, 0x00ff00, 2);
    try list.line(.{ -1, -0.5, -1 }, .{ 1, -0.5, -1 }, 0x0000ff, 3);
    try lines.set(&gpu, list.list.items);

    _ = try gpu.begin();
    picture.drawable(&gpu);
    pass.begin(&gpu, .{ .view = picture.target, .width = size, .height = size, .clear = true });
    lines.draw(&gpu, &.{.{ .area = .{ .width = size, .height = size }, .push = LineCamera.flat.push(size, size), .first = 0, .count = 3 }});
    pass.end(&gpu);
    picture.copyTo(&gpu, &back);
    try gpu.submit(&.{}, &.{});
    try gpu.wait();

    const bytes = back.bytes[0..picture.byteCount()];
    const red = [3]u8{ 0, 0, 255 };
    const green = [3]u8{ 0, 255, 0 };
    const black = [3]u8{ 0, 0, 0 };
    try testing.expectEqual(red, pixel(bytes, 32, 32));
    try testing.expectEqual(red, pixel(bytes, 32, 29));
    try testing.expectEqual(red, pixel(bytes, 32, 34));
    try testing.expectEqual(black, pixel(bytes, 32, 27));
    try testing.expectEqual(black, pixel(bytes, 32, 36));
    // The ends are round: half the width past them, but not at the corners.
    try testing.expectEqual(red, pixel(bytes, 14, 32));
    try testing.expectEqual(black, pixel(bytes, 11, 32));
    try testing.expectEqual(black, pixel(bytes, 13, 29));
    try testing.expectEqual(green, pixel(bytes, 32, 16));
    try testing.expectEqual(black, pixel(bytes, 32, 20));
    for (0..size) |x| try testing.expectEqual(black, pixel(bytes, x, 48));
}

test "lines: those added after a change of cover have it as their alpha" {
    var list: LineList = .{ .gpa = testing.allocator };
    defer list.deinit();
    try list.dot(.{ 0, 0, 1 }, 0xff0000, 2);
    list.opacity = 0.25;
    try list.dot(.{ 0, 0, 1 }, 0xff0000, 2);
    try testing.expectEqual([4]f32{ 1, 0, 0, 1 }, list.list.items[0].color);
    try testing.expectEqual([4]f32{ 1, 0, 0, 0.25 }, list.list.items[1].color);
}
