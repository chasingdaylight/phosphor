const std = @import("std");
const testing = std.testing;
const picture_compare = @import("../picture_compare.zig");
const png = @import("../png.zig");
const png_read = @import("../png_read.zig");

const tolerance: picture_compare.Tolerance = .{ .channel = 12, .pixels_per_million = 10 };
const width = 500;
const height = 400;

/// A picture with something in every row and column. The caller frees it.
fn sample(gpa: std.mem.Allocator) ![]u8 {
    const rgb = try gpa.alloc(u8, 3 * width * height);
    for (rgb, 0..) |*part, i| part.* = @truncate((i / 3) % width + 7 * (i / (3 * width)) + i % 3);
    return rgb;
}

test "picture compare: small differences everywhere and large ones in a few pixels pass" {
    const old = try sample(testing.allocator);
    defer testing.allocator.free(old);
    const new = try testing.allocator.dupe(u8, old);
    defer testing.allocator.free(new);
    for (new) |*part| part.* = if (part.* < 128) part.* + 12 else part.* - 12;
    try testing.expect(picture_compare.alike(old, new, tolerance));

    // 200,000 pixels: two may be off, three may not.
    new[0] ^= 0x80;
    new[3000] ^= 0x80;
    try testing.expect(picture_compare.alike(old, new, tolerance));
    new[6001] ^= 0x80;
    try testing.expect(!picture_compare.alike(old, new, tolerance));
}

test "picture compare: one part of each pixel over the limit fails, and so does another size" {
    const old = try sample(testing.allocator);
    defer testing.allocator.free(old);
    const new = try testing.allocator.dupe(u8, old);
    defer testing.allocator.free(new);
    for (0..width * height) |i| new[3 * i + 1] = if (new[3 * i + 1] < 128) new[3 * i + 1] + 13 else new[3 * i + 1] - 13;
    try testing.expect(!picture_compare.alike(old, new, tolerance));
    try testing.expect(!picture_compare.alike(old, old[0 .. old.len - 3], tolerance));
}

test "png read: a written picture comes back as it was" {
    const rgb = try sample(testing.allocator);
    defer testing.allocator.free(rgb);
    const picture: picture_compare.Picture = .{ .width = width, .height = height, .rgb = rgb };
    var file: std.Io.Writer.Allocating = .init(testing.allocator);
    defer file.deinit();
    try png.encode(testing.allocator, &file.writer, width, height, &picture);
    const back = try png_read.decode(testing.allocator, file.written());
    defer back.deinit(testing.allocator);
    try testing.expectEqual(width, back.width);
    try testing.expectEqual(height, back.height);
    try testing.expectEqualSlices(u8, rgb, back.rgb);

    try testing.expectError(error.NotPng, png_read.decode(testing.allocator, "not a picture"));
    try testing.expectError(error.TruncatedChunk, png_read.decode(testing.allocator, file.written()[0 .. file.written().len / 2]));
}

test "picture compare: a file is written only when its picture changed" {
    const gpa = testing.allocator;
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const rgb = try sample(gpa);
    defer gpa.free(rgb);
    const name = "picture.png";

    const first = try picture_compare.writeIfChanged(gpa, testing.io, tmp.dir, name, .{ .width = width, .height = height, .rgb = rgb }, tolerance);
    defer gpa.free(first.bytes);
    try testing.expectEqual(.new, first.state);

    // Within the tolerance: the file stays, byte for byte.
    for (rgb) |*part| part.* = if (part.* < 128) part.* + 5 else part.* - 5;
    const second = try picture_compare.writeIfChanged(gpa, testing.io, tmp.dir, name, .{ .width = width, .height = height, .rgb = rgb }, tolerance);
    defer gpa.free(second.bytes);
    try testing.expectEqual(.kept, second.state);
    try testing.expectEqualSlices(u8, first.bytes, second.bytes);
    const on_disk = try tmp.dir.readFileAlloc(testing.io, name, gpa, .unlimited);
    defer gpa.free(on_disk);
    try testing.expectEqualSlices(u8, first.bytes, on_disk);

    // A part of the picture is another: written again.
    @memset(rgb[0 .. 3 * width * 40], 255);
    const third = try picture_compare.writeIfChanged(gpa, testing.io, tmp.dir, name, .{ .width = width, .height = height, .rgb = rgb }, tolerance);
    defer gpa.free(third.bytes);
    try testing.expectEqual(.changed, third.state);
    const after = try tmp.dir.readFileAlloc(testing.io, name, gpa, .unlimited);
    defer gpa.free(after);
    try testing.expectEqualSlices(u8, third.bytes, after);
    try testing.expect(!std.mem.eql(u8, first.bytes, after));

    // Another size is another picture, and so is a file that is no picture.
    const smaller = try picture_compare.writeIfChanged(gpa, testing.io, tmp.dir, name, .{ .width = width, .height = height - 1, .rgb = rgb[0 .. 3 * width * (height - 1)] }, tolerance);
    defer gpa.free(smaller.bytes);
    try testing.expectEqual(.changed, smaller.state);
    try tmp.dir.writeFile(testing.io, .{ .sub_path = name, .data = "not a picture" });
    const mended = try picture_compare.writeIfChanged(gpa, testing.io, tmp.dir, name, .{ .width = width, .height = height, .rgb = rgb }, tolerance);
    defer gpa.free(mended.bytes);
    try testing.expectEqual(.changed, mended.state);
}
