const std = @import("std");
const testing = std.testing;
const anchor = @import("../anchor.zig");
const parser = @import("../parse.zig");
const render = @import("../render.zig");
const spans = @import("../spans.zig");
const table = @import("../table.zig");

test "markdown: headings, paragraphs, and list items" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const blocks = try parser.parse(arena.allocator(), "# Top\r\n\r\nOne\ntwo.\n\n## Next one\n\n- a\n- b\n  - deep\n\n1. first\n12. later\n\n### Small\nEnd");
    try testing.expectEqual(10, blocks.len);
    try testing.expectEqual(1, blocks[0].heading.level);
    try testing.expectEqualStrings("Top", blocks[0].heading.text);
    try testing.expectEqualStrings("One two.", blocks[1].paragraph);
    try testing.expectEqual(2, blocks[2].heading.level);
    try testing.expectEqualStrings("Next one", blocks[2].heading.text);
    try testing.expectEqualStrings("a", blocks[3].item.text);
    try testing.expectEqual(null, blocks[3].item.number);
    try testing.expectEqual(0, blocks[4].item.depth);
    try testing.expectEqual(1, blocks[5].item.depth);
    try testing.expectEqualStrings("deep", blocks[5].item.text);
    try testing.expectEqualStrings("1.", blocks[6].item.number.?);
    try testing.expectEqualStrings("12.", blocks[7].item.number.?);
    try testing.expectEqualStrings("later", blocks[7].item.text);
    try testing.expectEqual(3, blocks[8].heading.level);
    try testing.expectEqualStrings("End", blocks[9].paragraph);
}

test "markdown: a fenced block keeps its lines, and a table its cells" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const blocks = try parser.parse(arena.allocator(), "```sh\n# not a heading\n  - kept\n```\n| A | B |\n| --- | :-: |\n| `x|y` | |\n| 1 | 2\ntext");
    try testing.expectEqual(3, blocks.len);
    try testing.expectEqual(2, blocks[0].code.len);
    try testing.expectEqualStrings("# not a heading", blocks[0].code[0]);
    try testing.expectEqualStrings("  - kept", blocks[0].code[1]);
    const rows = blocks[1].table;
    try testing.expectEqual(3, rows.len);
    try testing.expectEqualStrings("A", rows[0][0]);
    try testing.expectEqualStrings("B", rows[0][1]);
    try testing.expectEqualStrings("`x|y`", rows[1][0]);
    try testing.expectEqualStrings("", rows[1][1]);
    try testing.expectEqualStrings("2", rows[2][1]);
    try testing.expectEqualStrings("text", blocks[2].paragraph);
}

test "markdown: bold, code, links, and images in a line" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const found = try spans.parse(arena.allocator(), "a **b `c`** [d **e**](f.md#g) <https://h> ![i](j.png) [k] 2 * 3 \\*l `m");
    const Want = struct { []const u8, bool, bool, ?[]const u8, bool };
    const wanted = [_]Want{
        .{ "a ", false, false, null, false },
        .{ "b ", true, false, null, false },
        .{ "c", true, true, null, false },
        .{ " ", false, false, null, false },
        .{ "d ", false, false, "f.md#g", false },
        .{ "e", true, false, "f.md#g", false },
        .{ " ", false, false, null, false },
        .{ "https://h", false, false, "https://h", false },
        .{ " ", false, false, null, false },
        .{ "i", false, false, "j.png", true },
        .{ " [k] 2 * 3 ", false, false, null, false },
        .{ "*l `m", false, false, null, false },
    };
    try testing.expectEqual(wanted.len, found.len);
    for (wanted, found) |want, span| {
        errdefer std.debug.print("'{s}'\n", .{span.text});
        try testing.expectEqualStrings(want[0], span.text);
        try testing.expectEqual(want[1], span.bold);
        try testing.expectEqual(want[2], span.code);
        try testing.expectEqual(want[4], span.image);
        if (want[3]) |target| try testing.expectEqualStrings(target, span.target.?) else try testing.expectEqual(null, span.target);
    }
    try testing.expectEqualStrings("The x of y", try spans.plain(arena.allocator(), "The `x` of [**y**](z)"));
    try testing.expectEqualStrings("the-x_y-of-2", try anchor.of(arena.allocator(), "The x_y (of) 2!"));
}

test "markdown: a table in aligned columns, wrapped if it is too wide" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const rows = [_][]const []const u8{ &.{ "Name", "Meaning" }, &.{ "a", "one two three four five" }, &.{ "long name", "six" }, &.{"b"} };
    const wide = try joined(arena.allocator(), &rows, 80);
    try testing.expectEqualStrings(
        \\Name       Meaning
        \\----------------------------------
        \\a          one two three four five
        \\long name  six
        \\b
    , wide);
    const narrow = try joined(arena.allocator(), &rows, 21);
    try testing.expectEqualStrings(
        \\Name      Meaning
        \\---------------------
        \\a         one two
        \\          three four
        \\          five
        \\
        \\long      six
        \\name
        \\
        \\b
    , narrow);
    var lines = std.mem.splitScalar(u8, narrow, '\n');
    while (lines.next()) |line| try testing.expect(line.len <= 21);
}

fn joined(arena: std.mem.Allocator, rows: []const []const []const u8, limit: usize) ![]const u8 {
    var text: std.ArrayList(u8) = .empty;
    for (try table.lines(arena, rows, limit), 0..) |pieces, number| {
        if (number > 0) try text.append(arena, '\n');
        for (pieces) |piece| {
            try text.appendNTimes(arena, ' ', piece.blanks);
            try text.appendSlice(arena, piece.text);
        }
    }
    return text.items;
}

test "markdown: the text of a page, and the places in it" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const page = try render.render(arena.allocator(), "# B\u{e9}zier\n\nSee **the** [`x` page](x.md).\n\n## Two words\n\n- one\n- two\n\n```text\ncode\n```\n\n| A | B |\n| --- | --- |\n| 1 | 2 |\n\nSee ![Small](t.png)\n\n![Film](u.gif)\n\n![Shot](s.png)\n", 80);
    try testing.expectEqualStrings("B\u{e9}zier\r\rSee the x page.\r\rTwo words\r\r\u{2022}\tone\r\u{2022}\ttwo\r\rcode\r\rA  B\r----\r1  2\r\rSee [Picture: Small]\r\r[Picture: Film]\r\r\u{fffc}\rShot", page.text);
    // Places count UTF-16 units: the accented letter is one, the bullet too.
    try testing.expectEqual(2, page.headings.len);
    try testing.expectEqual(render.Run{ .span = .{ .start = 0, .end = 6 }, .style = .title }, page.runs[0]);
    try testing.expectEqualStrings("bzier", page.headings[0].anchor);
    try testing.expectEqualStrings("Two words", page.find("two-words").?.text);
    try testing.expectEqual(null, page.find("two"));
    try testing.expectEqual(render.Run{ .span = .{ .start = 12, .end = 15 }, .style = .bold }, page.runs[1]);
    try testing.expectEqual(render.Run{ .span = .{ .start = 16, .end = 17 }, .style = .code }, page.runs[2]);
    try testing.expectEqual(2, page.links.len);
    const cells = try render.render(arena.allocator(), "| A | B |\n| --- | --- |\n| 1 | a [link to it](y.md#z) |\n", 9);
    try testing.expectEqualStrings("A  B\r-----------\r1  a link\r   to it", cells.text);
    try testing.expectEqual(2, cells.links.len);
    for (cells.links, [_][2]usize{ .{ 22, 26 }, .{ 30, 35 } }) |link, place| {
        try testing.expectEqual(place, [2]usize{ link.span.start, link.span.end });
        try testing.expectEqualStrings("y.md#z", link.target);
    }
    try testing.expectEqualStrings("x.md", page.links[1].target);
    try testing.expectEqual(@as(usize, 17), page.links[1].span.start);
    try testing.expectEqual(@as(usize, 22), page.links[1].span.end);
    try testing.expectEqual(2, page.indents.len);
    try testing.expectEqual(@as(usize, 36), page.indents[0].span.start);
    try testing.expectEqual(render.Style.picture, page.runs[page.runs.len - 1].style);
    try testing.expectEqual(try std.unicode.calcUtf16LeLen(page.text), page.runs[page.runs.len - 1].span.end);
    // Only an image alone in a paragraph, in a file that a window shows, gets
    // a place; its words are on the line below.
    try testing.expectEqual(1, page.pictures.len);
    const shot = page.pictures[0];
    try testing.expectEqualStrings("s.png", shot.target);
    try testing.expectEqual(page.runs[page.runs.len - 1].span, shot.caption);
    try testing.expectEqual(shot.at + 2, shot.caption.start);
    try testing.expect(render.showsPicture("a/B.JPG") and render.showsPicture("c.svg") and !render.showsPicture("d.png.txt"));
}
