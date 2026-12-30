const std = @import("std");
const ls = @import("../ls.zig");

const testing = std.testing;

test "ls: down the columns, each as wide as its longest name" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const names = [_][]const u8{ "a", "bb", "a_long_name", "d", "e", "f", "g" };
    for ([_]struct { usize, []const []const u8 }{
        .{ 80, &.{"a  bb  a_long_name  d  e  f  g"} },
        .{ 30, &.{"a  bb  a_long_name  d  e  f  g"} },
        .{ 29, &.{ "a   a_long_name  e  g", "bb  d            f" } },
        .{ 20, &.{ "a            d  g", "bb           e", "a_long_name  f" } },
        .{ 5, &names },
    }) |case| {
        const lines = try ls.columns(arena.allocator(), &names, case[0]);
        try testing.expectEqual(case[1].len, lines.len);
        for (case[1], lines) |wanted, line| try testing.expectEqualStrings(wanted, line);
    }
}
