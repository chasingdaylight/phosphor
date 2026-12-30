const std = @import("std");
const compiled_model = @import("../../constants/compiled_model.zig");
const join = @import("../join.zig").join;

const testing = std.testing;

fn sample() [176]u8 {
    var bytes: [176]u8 = @splat(0);
    for ([_][2]u32{ .{ 0, 1 }, .{ 4, compiled_model.magic.frame_names }, .{ 32, 160 }, .{ 33, 160 }, .{ 34, 160 }, .{ 35, 160 }, .{ 36, 160 }, .{ 37, 2 } }) |word| {
        std.mem.writeInt(u32, bytes[4 * word[0] ..][0..4], word[1], .big);
    }
    @memcpy(bytes[160..176], "a.vl\x00bcd.vl\x00    ");
    return bytes;
}

test "a list of frames beside its compiled file" {
    var state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer state.deinit();
    const bytes = sample();
    const Case = struct { ?[]const u8, []const u8, ?[]const u8, usize };
    for ([_]Case{
        .{ "a\nbcd\n", &bytes, null, 2 },
        .{ null, &bytes, null, 2 },
        .{ "a\nb\n", &bytes, "fire: the compiled file differs; the text is used", 2 },
        .{ "", &bytes, "fire: the text cannot be read; fire.af is used", 2 },
        .{ "a\n", bytes[0..170], "fire.af is damaged; the text is used", 1 },
    }) |case| {
        const joined = try join(testing.allocator, state.allocator(), "fire", case[0], case[1], false);
        var animation = joined.animation.?;
        defer animation.deinit();
        try testing.expectEqual(case[3], animation.frameCount());
        try testing.expectEqualStrings(case[2] orelse "", joined.message orelse "");
    }
}
