const std = @import("std");
const testing = std.testing;
const figure_pages_constants = @import("../../constants/figure_pages.zig");
const figures = @import("../../objects/figures.zig");
const html = @import("../html.zig");
const json = @import("../json.zig");
const external_sets = @import("../external_sets.zig");
const regions = @import("../regions.zig");
const sets = @import("../sets.zig");
const StarTable = @import("../StarTable.zig");

fn written(arena: std.mem.Allocator, value: json.Value) ![]const u8 {
    var text: std.Io.Writer.Allocating = .init(arena);
    try json.write(arena, &text.writer, value);
    return text.written();
}

test "figure pages: numbers are written as a browser writes them" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    for ([_]struct { f64, []const u8 }{
        .{ 6, "6" },
        .{ -0.0, "0" },
        .{ -26, "-26" },
        .{ 101.28715, "101.28715" },
        .{ -0.50318, "-0.50318" },
        .{ 0.00001, "0.00001" },
        .{ 1.5e-7, "0.00000015" },
        .{ 0.30000000000000004, "0.30000000000000004" },
    }) |case| try testing.expectEqualStrings(case[1], try written(arena.allocator(), .{ .number = case[0] }));
}

test "figure pages: texts are safe in a script, and names that are numbers come first" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    try testing.expectEqualStrings("\"a\\u003cb \\\"c\\\" \\\\ \\n\\u001f é\"", try written(arena.allocator(), json.text("a<b \"c\" \\ \n\x1f é")));
    const object: json.Value = .{ .object = &.{
        .{ .name = "wcr", .value = .{ .truth = true } },
        .{ .name = "10", .value = json.whole(1) },
        .{ .name = "9", .value = .{ .list = &.{} } },
        .{ .name = "and", .value = .{ .truth = false } },
    } };
    try testing.expectEqualStrings("{\"9\":[],\"10\":1,\"wcr\":true,\"and\":false}", try written(arena.allocator(), object));
}

test "figure pages: code and addresses of a Markdown line" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var text: std.Io.Writer.Allocating = .init(arena.allocator());
    try html.writeMarkdownLine(&text.writer, "`a.csv` is from <https://example.org/?a=1&b=2>, if x < y & \"so\".");
    try testing.expectEqualStrings("<code>a.csv</code> is from <a href=\"https://example.org/?a=1&amp;b=2\">https://example.org/?a=1&amp;b=2</a>, if x &lt; y &amp; \"so\".", text.written());
}

test "figure pages: the asterisms are those of the standard objects" {
    try testing.expectEqual(figures.non_constellations.len, figure_pages_constants.asterisms.len);
    for (figures.non_constellations, figure_pages_constants.asterisms) |key, asterism| try testing.expectEqualStrings(key, asterism.key);
}

test "figure pages: 88 regions, and the brightest stars of each are labeled" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const stars: StarTable = try .init(arena.allocator());
    const borders = try regions.builtIn(arena.allocator());
    try testing.expectEqual(88, borders.len);
    for (borders) |region| {
        const parts: usize = if (std.mem.eql(u8, region.name, "ser")) 2 else 1;
        try testing.expectEqual(parts, region.rings.len);
    }
    const labeled = try regions.labels(arena.allocator(), &stars, borders, &.{.{ .name = "pair", .stars = &.{ 2061, 1713 } }});
    try testing.expectEqual(89, labeled.len);
    for (labeled) |it| {
        try testing.expect(it.stars.len >= figure_pages_constants.min_labels or std.mem.eql(u8, it.name, "pair"));
        const first = if (std.mem.eql(u8, it.name, "cma")) "sirius" else if (std.mem.eql(u8, it.name, "pair")) "rigel" else continue;
        try testing.expectEqual(stars.find(first).?, it.stars[0]);
    }
}

test "figure pages: a set of places becomes lines between the stars there" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const stars: StarTable = try .init(arena.allocator());
    const rigel = stars.find("rigel").?;
    const betelgeuse = stars.find("betelgeuse").?;
    const text = try arena.allocator().print(
        \\{{"features":[{{"id":"Ori","geometry":{{"coordinates":[[[{d},{d}],[{d},{d}],[{d},{d}]]]}}}}]}}
    , .{ rigel.ra - 360.01, rigel.dec, betelgeuse.ra, betelgeuse.dec + 0.01, rigel.ra, rigel.dec });
    const lines = try sets.linesOfChains(arena.allocator(), &stars, try external_sets.iauOf(arena.allocator(), &stars, text), false);
    try testing.expectEqualSlices(sets.Line, &.{.{ rigel.hr, betelgeuse.hr }}, lines.get("ori").?);
}
