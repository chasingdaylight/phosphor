const std = @import("std");
const check = @import("../check.zig");
const highlight = @import("../highlight.zig");

const testing = std.testing;

const library = struct {
    fn has(_: *anyopaque, name: []const u8, _: bool) error{OutOfMemory}!bool {
        return std.mem.eql(u8, name, "stars");
    }
};

test "check: what is refused, and what only the Digistar refused" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var context: u8 = 0;
    const text =
        \\ dec g ship
        \\+1 adj ship s 2
        \\ adj ship membership
        \\ adj Stars bri loud ; a comment
        \\ adj boat bri 50 /u +2
        \\ dec l SHIP
        \\ draw st ship/u+3
        \\ tour begin
        \\ goto cart 1 2 3 /u +4
        \\ draw st ship
        \\ tour end
        \\ tour end
        \\ sh mess 'it's'
        \\ end
        \\ nonsense
    ;
    const flaws = try check.check(arena.allocator(), text, .{ .context = &context, .has = library.has });
    const wanted = [_]struct { u32, []const u8, bool, []const u8 }{
        .{ 2, "s", true, "`s` is too short; it could be `scale` or `sharp`" },
        .{ 3, "p", true, "the end is missing; it can go on with `add`, `none`, or `remove`" },
        .{ 4, "loud", true, "`loud` cannot be read as a value" },
        .{ 5, "boat", false, "`boat` is not declared in this file" },
        .{ 6, "SHIP", false, "declared before in this file" },
        .{ 7, "/u", false, "a space is missing before the `+`" },
        .{ 10, "draw", false, "a tour takes only `goto` until `tour end`" },
        .{ 12, "tour", false, "no tour has begun" },
        .{ 13, "'", false, "a closing quote is missing" },
    };
    for (wanted, 0..) |want, i| {
        errdefer std.debug.print("flaw {d}\n", .{i});
        const flaw = flaws[i];
        try testing.expectEqual(want[0], flaw.line);
        var lines = std.mem.splitScalar(u8, text, '\n');
        for (1..flaw.line) |_| _ = lines.next();
        try testing.expectEqualStrings(want[1], lines.next().?[flaw.start..flaw.end]);
        try testing.expectEqual(want[2], flaw.refused);
        try testing.expectEqualStrings(want[3], flaw.message);
    }
    try testing.expectEqual(wanted.len, flaws.len);
}

fn expectParts(language: highlight.Language, raw: []const u8, wanted: []const struct { []const u8, highlight.Kind }) !void {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const spans = try highlight.line(arena.allocator(), language, raw);
    for (wanted) |want| {
        for (spans) |span| {
            if (std.mem.eql(u8, raw[span.start..span.end], want[0]) and span.kind == want[1]) break;
        } else {
            std.debug.print("no {t} {s} in {s}\n", .{ want[1], want[0], raw });
            return error.TestExpectedEqual;
        }
    }
    try testing.expectEqual(wanted.len, spans.len);
}

test "check: s for scale is of the oldest shows" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const flaws = try check.check(arena.allocator(), "\tadj ship s v 1 2 3\n\tadj ship s 5\n\tadj ship s on\n", null);
    try testing.expectEqual(3, flaws.len);
    for (flaws, [_]bool{ false, true, true }) |flaw, refused| {
        try testing.expectEqual(refused, flaw.refused);
    }
}

test "highlight: the parts of shows, models and animations" {
    try expectParts(.show, "+1:02\tadj ship bri 50/u +2 ; dim", &.{
        .{ "+1:02", .time }, .{ "adj", .command },  .{ "ship", .name }, .{ "bri", .keyword },
        .{ "50", .number },  .{ "/u", .qualifier }, .{ "+2", .number }, .{ "; dim", .comment },
    });
    try expectParts(.show, " adj sun def pi/ad/ball", &.{
        .{ "adj", .command }, .{ "sun", .name }, .{ "def", .keyword }, .{ "pi", .keyword }, .{ "/ad/ball", .name },
    });
    try expectParts(.show, "sh mess 'a; b' /d 2\r", &.{
        .{ "sh", .command }, .{ "mess", .keyword }, .{ "'a; b'", .string }, .{ "/d", .qualifier }, .{ "2", .number },
    });
    try expectParts(.model, "L 1 2.5 x3 0.5", &.{ .{ "L", .command }, .{ "1", .number }, .{ "2.5", .number }, .{ "x3", .wrong }, .{ "0.5", .number } });
    try expectParts(.model, "set coordsys left\r", &.{ .{ "set", .command }, .{ "coordsys", .keyword }, .{ "left", .string } });
    try expectParts(.animation, "frames/ship1 ", &.{.{ "frames/ship1", .name }});
}
