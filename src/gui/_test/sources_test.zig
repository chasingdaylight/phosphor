const std = @import("std");
const testing = std.testing;
const sources = @import("../sources.zig");
const licenses = @import("../licenses.zig");
const notes_of = @import("../notes.zig");
const Csv = @import("../../sky/Csv.zig");

test "sources: every row is whole, and its notes are there" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const notes = try sources.shownNotes(arena.allocator());
    const cited = try arena.allocator().alloc(bool, notes.heads.len);
    @memset(cited, false);
    var rows: usize = 0;
    var csv: Csv = .init(sources.table);
    while (csv.next()) : (rows += 1) {
        errdefer std.debug.print("sources.csv, line {d}\n", .{csv.line});
        for (sources.columns) |name| try testing.expect(csv.text(name).len > 0);
        const ours = for ([_][]const u8{ "Phosphor", "Randy Eckman", "As a Digistar" }) |it| {
            if (std.mem.startsWith(u8, csv.text("source"), it)) break true;
        } else false;
        try testing.expectEqual(!ours, std.mem.startsWith(u8, csv.text("url"), "https://"));
        try testing.expect(licenses.find(csv.text("license")) != null);
        var keys = std.mem.tokenizeScalar(u8, csv.text("notes"), ' ');
        while (keys.next()) |key| {
            errdefer std.debug.print("{s}\n", .{key});
            cited[notes_of.find(sources.markdown, key) orelse return error.TestUnexpectedResult] = true;
        }
    }
    try testing.expect(rows > 20);
    // No note is left over.
    for (cited, 0..) |it, note| {
        errdefer std.debug.print("note {d}\n", .{note + 1});
        try testing.expect(it);
    }
}

test "sources: the marks and the notes they lead to" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const table = try sources.shownTable(arena.allocator());
    const notes = try sources.shownNotes(arena.allocator());
    try testing.expect(std.mem.startsWith(u8, table.text, "Category\tData\tSource\tTerms\tNotes\r\rStars\tHR/HD mapping\tBright Star Catalogue"));
    // Both texts are plain ASCII, so a place in one is a byte.
    try testing.expectEqual(table.text.len, try std.unicode.calcUtf16LeLen(table.text));
    try testing.expectEqual(notes.text.len, try std.unicode.calcUtf16LeLen(notes.text));
    const source = table.links[0];
    try testing.expectEqualStrings("Bright Star Catalogue, 5th edition (Hoffleit and Warren 1991)", table.text[source.span.start..source.span.end]);
    try testing.expectEqualStrings("https://cdsarc.cds.unistra.fr/viz-bin/cat/V/50", source.target.address);
    const terms = table.links[1];
    try testing.expectEqualStrings("None stated; facts", table.text[terms.span.start..terms.span.end]);
    try testing.expectEqual(licenses.find("other-data-no-terms-stated"), terms.target.license);
    const first = table.links[2];
    try testing.expectEqualStrings("[1]", table.text[first.span.start..first.span.end]);
    try testing.expectEqual(0, first.target.note);
    for (table.links) |link| {
        const note = switch (link.target) {
            .note => |note| note,
            .address, .license => continue,
        };
        const mark = try arena.allocator().print("[{d}]", .{note + 1});
        try testing.expectEqualStrings(mark, table.text[link.span.start..link.span.end]);
        const head = notes.heads[note];
        try testing.expect(std.mem.startsWith(u8, notes.text[head.start..head.end], mark));
    }
    const head = notes.heads[notes_of.find(sources.markdown, "bright-star-catalogue").?];
    try testing.expectEqualStrings("[2] Bright Star Catalogue", notes.text[head.start..head.end]);
    try testing.expectEqual(null, notes_of.find(sources.markdown, "bright-star"));
    try testing.expectEqual(null, notes_of.find(sources.markdown, "bright-star-catalogues"));
    // Markdown marks are gone.
    try testing.expect(std.mem.startsWith(u8, notes.text, "These are the notes that sources.csv names"));
    try testing.expect(std.mem.find(u8, notes.text, "`") == null);
    try testing.expect(std.mem.find(u8, notes.text, "<http") == null);
    for (notes.links) |link| try testing.expectEqualStrings(link.target.address, notes.text[link.span.start..link.span.end]);
    try testing.expect(notes.links.len > 0);
}

test "sources: every mark in the star table is in the table of sources" {
    var marks: [32][]const u8 = undefined;
    var count: usize = 0;
    var csv: Csv = .init(sources.table);
    while (csv.next()) {
        var it = std.mem.tokenizeScalar(u8, csv.text("mark"), ' ');
        while (it.next()) |mark| : (count += 1) marks[count] = mark;
    }
    csv = .init(@embedFile("../../data/stars.csv"));
    while (csv.next()) {
        errdefer std.debug.print("stars.csv, line {d}\n", .{csv.line});
        for ([_][]const u8{ "angles_from", "magnitude_from", "spectral_from", "distance_from" }) |column| {
            try testing.expect(csv.text(column).len > 0);
        }
        try testing.expectEqual(csv.text("name").len > 0, csv.text("name_from").len > 0);
        for ([_][]const u8{ "angles_from", "magnitude_from", "spectral_from", "distance_from", "velocity_from", "name_from" }) |column| {
            var it = std.mem.tokenizeScalar(u8, csv.text(column), ' ');
            while (it.next()) |mark| {
                for (marks[0..count]) |other| {
                    if (std.mem.eql(u8, mark, other)) break;
                } else return error.TestUnexpectedResult;
            }
        }
    }
}

test "sources: the errors of the stars are rough steps, never the measured ones" {
    const angles = [_][]const u8{ "", "1", "2", "5", "10", "25", "50" };
    const percent = [_][]const u8{ "", "5", "10", "25", "50", "100", "250", "1000" };
    var csv: Csv = .init(@embedFile("../../data/stars.csv"));
    while (csv.next()) {
        errdefer std.debug.print("stars.csv, line {d}\n", .{csv.line});
        try expectOneOf(&angles, csv.text("angles_error"));
        for ([_][]const u8{ "distance_error", "magnitude_error", "motion_error" }) |column| try expectOneOf(&percent, csv.text(column));
        if (csv.number("error_score")) |score| try testing.expect(score >= 0 and score <= 100 and score == @trunc(score));
        try testing.expectEqual(csv.text("angles_error").len > 0, csv.text("error_score").len > 0);
    }
    for ([_][]const u8{ "angles_error", "distance_error", "magnitude_error", "motion_error", "error_score" }) |column| try testing.expect(csv.has(column));
}

fn expectOneOf(steps: []const []const u8, cell: []const u8) !void {
    for (steps) |step| {
        if (std.mem.eql(u8, step, cell)) return;
    }
    return error.TestUnexpectedResult;
}
