const std = @import("std");
const testing = std.testing;
const licenses = @import("../licenses.zig");
const notes = @import("../notes.zig");

test "licenses: the contents lead to every license, and each is whole" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const texts = try licenses.toNotes(arena.allocator());
    const contents = try licenses.contents(arena.allocator(), texts);
    try testing.expectEqualStrings("Phosphor (MIT)\rERFA (BSD 3-Clause)\rZig (MIT)\rvulkan-zig (MIT)\rVulkan registry (MIT)\rzigwin32 (MIT)\rHershey Fonts (free with credit)\rArchivo (SIL OFL 1.1)\rArimo (SIL OFL 1.1)\rRHyperCommitMono (SIL OFL 1.1)\r" ++
        "IAU Catalog of Star Names (CC BY)\rIAU constellations (CC BY 4.0)\rWikidata (CC0)\rNatural Earth (public domain)\r" ++
        "IANA Time Zone Database (public domain)\rNASA and USGS (public use)\rOlder works (US public domain)\r" ++
        "JPL (no terms stated)\rOther data (no terms stated)", contents.text);
    try testing.expect(std.unicode.utf8ValidateSlice(texts.text));
    try testing.expectEqual(19, contents.links.len);
    for (contents.links[0..6], [_][]const u8{ "Randy Eckman/Chasing Daylight Technologies LLC", "NumFOCUS Foundation", "Zig contributors", "Robin Voetter", "The Khronos Group Inc.", "Jonathan Marler" }) |link, holder| {
        const head = texts.headings[link.target.note];
        const next = if (link.target.note + 1 < texts.headings.len) texts.headings[link.target.note + 1].start else std.math.maxInt(usize);
        const text = notes.spanText(texts.text, .{ .start = head.start, .end = next });
        try testing.expect(std.mem.startsWith(u8, text, notes.spanText(contents.text, link.span)));
        for ([_][]const u8{ holder, "Copyright", "IS PROVIDED" }) |words| try testing.expect(std.mem.find(u8, text, words) != null);
    }
}

test "notes: a fence keeps its marks" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const it = try notes.toPlainText(arena.allocator(), "# T\n\nA `b` <http://c>\n\n## D\n\n```text\n## `e` <http://f>\n```\n", true);
    try testing.expectEqualStrings("A b http://c\r\r[1] D\r\r## `e` <http://f>", it.text);
    try testing.expectEqual(1, it.headings.len);
    try testing.expectEqual(1, it.links.len);
    const link = it.links[0];
    try testing.expectEqualStrings("http://c", link.target.address);
    try testing.expectEqualStrings("http://c", notes.spanText(it.text, link.span));
}

test "notes: a span counts UTF-16 units, not bytes" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const it = try notes.toPlainText(arena.allocator(), "# T\n\nb\u{e6}k \u{1f600} <http://c>\n\n## D\u{e6}\n", false);
    try testing.expectEqualStrings("b\u{e6}k \u{1f600} http://c\r\rD\u{e6}", it.text);
    try testing.expectEqual(notes.Span{ .start = 7, .end = 15 }, it.links[0].span);
    try testing.expectEqualStrings("http://c", notes.spanText(it.text, it.links[0].span));
    try testing.expectEqualStrings("D\u{e6}", notes.spanText(it.text, it.headings[0]));
    try testing.expectEqual(it.text.len, notes.byteOf(it.text, 99));
}
