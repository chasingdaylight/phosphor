const std = @import("std");
const check = @import("../check.zig");

const testing = std.testing;

fn expectFlaws(text: []const u8, expected: []const struct { u32, []const u8 }) !void {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const flaws = try check.check(arena.allocator(), text);
    try testing.expectEqual(expected.len, flaws.len);
    for (expected, flaws) |want, flaw| {
        try testing.expectEqual(want[0], flaw.line);
        try testing.expectEqualStrings(want[1], flaw.message);
        try testing.expect(flaw.refused);
    }
}

test "a sound model has no flaws" {
    try expectFlaws(
        \\set filecontent LINES
        \\set coordsys RIGHT
        \\; a comment
        \\
        \\P 1 2 3 0.5
        \\L 4 5 6 0.25
        \\
    , &.{});
}

test "lines that the reader skips" {
    try expectFlaws(
        \\set filecontent LINES
        \\set wobble 3
        \\set
        \\filecontent LINES
        \\P 1 2 3 0.5
        \\set coordsys RIGHT
        \\Q 1 2 3 1
        \\L 4 5
        \\L 4 5 6 0.25
        \\
    , &.{
        .{ 2, "`wobble` is not a setting; it is skipped" },
        .{ 3, "the setting has no name; it is skipped" },
        .{ 4, "neither a setting nor a point; it is skipped" },
        .{ 6, "a setting must come before the first point; it is skipped" },
        .{ 7, "`Q` is not a kind of point; it can be `P`, `L`, `D`, or `V`" },
        .{ 8, "a point needs three numbers; the line is skipped" },
    });
}

test "the flaw covers the line without its blanks" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const flaws = try check.check(arena.allocator(), "  set wobble 3  \nP 1 2 3 1\n");
    try testing.expectEqual(@as(usize, 1), flaws.len);
    try testing.expectEqual(@as(usize, 2), flaws[0].start);
    try testing.expectEqual(@as(usize, 14), flaws[0].end);
}

test "a pair without its second line" {
    try expectFlaws(
        \\P 1 2 3 1
        \\V 0 0 1 1
        \\P 4 5 6 1
        \\
    , &.{.{ 3, "the points come in pairs, and this one has no second line; it is skipped" }});
}
