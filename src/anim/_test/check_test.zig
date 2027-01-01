const std = @import("std");
const check = @import("../check.zig");

const testing = std.testing;

test "settings that an animation list skips" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const flaws = try check.check(arena.allocator(),
        \\set author someone
        \\set site somewhere
        \\set speed 3
        \\set
        \\frame1
        \\  set depth 1
        \\settle
        \\
    );
    try testing.expectEqual(@as(usize, 2), flaws.len);
    try testing.expectEqual(@as(u32, 3), flaws[0].line);
    try testing.expectEqualStrings("`speed` is not a setting of an animation list; it is skipped", flaws[0].message);
    try testing.expectEqual(@as(u32, 6), flaws[1].line);
    try testing.expectEqualStrings("`depth` is not a setting of an animation list; it is skipped", flaws[1].message);
    try testing.expectEqual(@as(usize, 2), flaws[1].start);
}
