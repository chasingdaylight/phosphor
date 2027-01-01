const std = @import("std");
const compiled_model = @import("../../constants/compiled_model.zig");
const af = @import("../af.zig");
const afa = @import("../afa.zig");

const testing = std.testing;

fn put(bytes: []u8, word: usize, value: u32) void {
    std.mem.writeInt(u32, bytes[word * 4 ..][0..4], value, .big);
}

test "afa lists frames" {
    var animation = try afa.parse(testing.allocator,
        \\set author me
        \\; There should be 2 frame(s)
        \\tor/tor001
        \\tor/tor002.vl
    );
    defer animation.deinit();
    try testing.expectEqualStrings("me", animation.author);
    try testing.expectEqual(@as(usize, 2), animation.frameCount());
    try testing.expectEqualStrings("tor/tor002.vl", animation.frames.names[1]);
}

test "af frame list" {
    var bytes: [176]u8 = @splat(0);
    put(&bytes, 0, 1);
    put(&bytes, 4, compiled_model.magic.frame_names);
    for (32..37) |word| put(&bytes, word, 160);
    put(&bytes, 37, 2);
    @memcpy(bytes[160..176], "a.vl\x00bcd.vl\x00    ");
    var animation = try af.parse(testing.allocator, &bytes);
    defer animation.deinit();
    try testing.expectEqualStrings("a.vl", animation.frames.names[0]);
    try testing.expectEqualStrings("bcd.vl", animation.frames.names[1]);
}

test "af packed frames" {
    var bytes: [160 + 44 + 16 + 44]u8 = @splat(0);
    put(&bytes, 4, compiled_model.magic.packed_frames);
    put(&bytes, 37, 2);
    put(&bytes, 40 + 5, 15);
    put(&bytes, 40 + 7, 1);
    put(&bytes, 55 + 5, 0xFFFFFFFF);
    var animation = try af.parse(testing.allocator, &bytes);
    defer animation.deinit();
    try testing.expectEqual(@as(usize, 1), animation.frames.models[0].records.len);
    try testing.expectEqual(@as(usize, 0), animation.frames.models[1].records.len);
    try testing.expectError(error.SizeMismatch, af.parse(testing.allocator, bytes[0 .. bytes.len - 4]));
}
