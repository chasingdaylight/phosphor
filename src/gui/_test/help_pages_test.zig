const std = @import("std");
const testing = std.testing;
const help_pages = @import("../help_pages.zig");
const render = @import("../markdown/render.zig");
const picture_file = @import("../picture_file.zig");
const web_pages = @import("../../constants/web_pages.zig");

test "help: every page has a title and headings, and the reference is one of them" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    try testing.expectEqualStrings("docs/readme.md", help_pages.all[help_pages.start].path);
    try testing.expectEqualStrings("src/data/reference.md", help_pages.all[help_pages.reference].path);
    try testing.expectEqualStrings("Phosphor language reference", help_pages.all[help_pages.reference].title());
    for (help_pages.all) |page| {
        errdefer std.debug.print("{s}\n", .{page.path});
        const made = try render.render(arena.allocator(), page.markdown, 100);
        try testing.expectEqualStrings(page.title(), made.headings[0].text);
        try testing.expectEqual(1, made.headings[0].level);
        // No mark is left in the text.
        for ([_][]const u8{ "**", "](", "```" }) |mark| try testing.expectEqual(null, std.mem.find(u8, made.text, mark));
    }
}

test "help: the pages are those that the index links to, in its order" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const index = try render.render(arena.allocator(), help_pages.all[help_pages.start].markdown, 100);
    var next: usize = help_pages.start + 1;
    for (index.links) |link| {
        errdefer std.debug.print("{s}\n", .{link.target});
        const found = try help_pages.resolve(arena.allocator(), help_pages.start, link.target);
        if (!std.mem.endsWith(u8, link.target, ".md")) {
            try testing.expect(found != .page);
            continue;
        }
        // A page that is linked again keeps its first place.
        if (found.page.index < next) continue;
        try testing.expectEqual(next, found.page.index);
        next += 1;
    }
    try testing.expectEqual(help_pages.all.len, next);
    try testing.expect(help_pages.all.len >= 9);
}

test "help: every picture of a page is embedded, and no other" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var used: [help_pages.pictures.len]bool = @splat(false);
    var shown: usize = 0;
    for (help_pages.all, 0..) |page, from| {
        const made = try render.render(arena.allocator(), page.markdown, 100);
        for (made.pictures) |picture| {
            errdefer std.debug.print("{s}: {s} is not embedded, or is no picture\n", .{ page.path, picture.target });
            const bytes = try help_pages.pictureOf(arena.allocator(), from, picture.target) orelse return error.PictureNotEmbedded;
            if (!std.ascii.endsWithIgnoreCase(picture.target, ".svg")) _ = try picture_file.read(bytes);
            for (help_pages.pictures, &used) |known, *mark| {
                if (known.bytes.ptr == bytes.ptr) mark.* = true;
            }
            shown += 1;
        }
        // Every image stands alone, so none is left as a line of words.
        try testing.expectEqual(null, std.mem.find(u8, made.text, "[Picture: "));
    }
    try testing.expect(shown >= 3);
    for (help_pages.pictures, used) |known, mark| {
        errdefer std.debug.print("{s} is embedded, but not shown\n", .{known.path});
        try testing.expect(mark);
    }
    try testing.expectEqual(null, try help_pages.pictureOf(arena.allocator(), help_pages.start, "images/none.png"));
}

test "help: every link between the pages leads to a page and a heading" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const made = try arena.allocator().alloc(render.Page, help_pages.all.len);
    for (made, help_pages.all) |*page, source| page.* = try render.render(arena.allocator(), source.markdown, 100);
    var inside: usize = 0;
    for (made, 0..) |page, from| for (page.links) |link| {
        errdefer std.debug.print("{s}: {s}\n", .{ help_pages.all[from].path, link.target });
        switch (try help_pages.resolve(arena.allocator(), from, link.target)) {
            .address => |address| try testing.expect(std.mem.startsWith(u8, address, "https://")),
            // Data files, and the page that the program opens in the browser.
            .file => |path| try testing.expect(std.mem.startsWith(u8, path, "src/data/") or std.mem.eql(u8, path, web_pages.constellations)),
            .page => |found| {
                inside += 1;
                if (found.anchor) |name| try testing.expect(made[found.index].find(name) != null);
            },
        }
    };
    try testing.expect(inside > 20);
    const found = try help_pages.resolve(arena.allocator(), help_pages.start, "../src/data/reference.md#goto");
    try testing.expectEqual(help_pages.reference, found.page.index);
    try testing.expectEqualStrings("goto", found.page.anchor.?);
    try testing.expectEqualStrings("https://github.com/chasingdaylight/phosphor/blob/main/src/data/stars.csv", try help_pages.addressOf(arena.allocator(), "src/data/stars.csv"));
}
