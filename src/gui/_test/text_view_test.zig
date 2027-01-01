const std = @import("std");
const Bench = @import("Bench.zig");
const TextView = @import("../TextView.zig");
const greet = @import("../run.zig").printWelcome;
const text_rows = @import("../text_rows.zig");
const theme = @import("../theme.zig");
const word_wrap = @import("../word_wrap.zig");
const picture = @import("../../constants/doc_pictures.zig");
const rows_at_once = @import("../../constants/scrollback.zig").rows_at_once;

const testing = std.testing;

const Source = struct {
    lines: []const []const u8,

    pub fn len(source: Source) usize {
        return source.lines.len;
    }

    pub fn get(source: Source, index: usize) TextView.Line {
        return .{ .text = source.lines[index], .color = theme.text };
    }
};

/// Seven columns and three rows, with the bar at the right.
fn smallView() TextView {
    return .{
        .font = .{ .handle = null, .width = 10, .height = 18 },
        .box = .{ .x = 0, .y = 0, .width = 70, .height = 54 },
        .bar = .{ .x = 70, .y = 0, .width = 8, .height = 54 },
    };
}

fn expectRows(text: []const u8, columns: usize, wanted: []const []const u8) !void {
    var spans: [16]text_rows.Span = undefined;
    try testing.expectEqual(wanted.len, text_rows.fill(text, columns, 0, &spans));
    try testing.expectEqual(wanted.len, text_rows.count(text, columns));
    for (wanted, spans[0..wanted.len]) |row, span| try testing.expectEqualStrings(row, text[span.start..span.end]);
}

fn expectCopied(view: *const TextView, source: Source, wanted: []const u8) !void {
    const copied = (try view.copy(testing.allocator, source)).?;
    defer testing.allocator.free(copied);
    try testing.expectEqualStrings(wanted, copied);
}

test "text rows: a line breaks at blanks, and a long word is cut" {
    try expectRows("one two three", 7, &.{ "one two", "three" });
    try expectRows("one two three", 6, &.{ "one", "two", "three" });
    try expectRows("abcdefghij", 4, &.{ "abcd", "efgh", "ij" });
    try expectRows("to abcdefghij", 4, &.{ "to", "abcd", "efgh", "ij" });
    try expectRows("fits", 4, &.{"fits"});
    try expectRows("", 4, &.{""});
}

test "text rows: the blanks at a break are in no row" {
    try expectRows("ab   cd", 3, &.{ "ab", "cd" });
    try expectRows("abc   de", 3, &.{ "abc", "de" });
    // Those that begin a line stay, and those that end it add no row.
    try expectRows("  abcdef", 4, &.{ "  ab", "cdef" });
    try expectRows("  abc de", 5, &.{ "  abc", "de" });
    try expectRows("abcd   ", 4, &.{"abcd"});
    var spans: [2]text_rows.Span = undefined;
    _ = text_rows.fill("ab   cd", 3, 0, &spans);
    try testing.expectEqual(text_rows.Span{ .start = 0, .end = 2 }, spans[0]);
    try testing.expectEqual(text_rows.Span{ .start = 5, .end = 7 }, spans[1]);
}

test "text rows: a column is a byte here, and a character elsewhere" {
    try expectRows("\xc3\xa9\xc3\xa9 ab", 4, &.{ "\xc3\xa9\xc3\xa9", "ab" });
    var lines: word_wrap.Lines = .init("\xc3\xa9\xc3\xa9 ab cd", 5);
    try testing.expectEqualStrings("\xc3\xa9\xc3\xa9 ab", lines.next().?);
    try testing.expectEqualStrings("cd", lines.next().?);
    try testing.expectEqual(null, lines.next());
}

test "text rows: some rows from the middle of a line" {
    const text = "aa bb cc dd ee ff gg";
    var spans: [3]text_rows.Span = undefined;
    try testing.expectEqual(3, text_rows.fill(text, 5, 1, &spans));
    try testing.expectEqualStrings("cc dd", text[spans[0].start..spans[0].end]);
    try testing.expectEqualStrings("gg", text[spans[2].start..spans[2].end]);
    try testing.expectEqual(1, text_rows.fill(text, 5, 3, &spans));
    try testing.expectEqual(0, text_rows.fill(text, 5, 9, &spans));
}

test "text view: rows are counted and scrolled by wrapped rows" {
    var view = smallView();
    const source: Source = .{ .lines = &.{ "one two three", "abcdefghij", "x" } };
    try testing.expectEqual(5, view.count(source, 70, 100));
    try testing.expectEqual(3, view.count(source, 70, 3));
    // A wider box needs fewer.
    try testing.expectEqual(3, view.count(source, 130, 100));
    view.scrollBy(source, 100);
    try testing.expectEqual(2, view.scroll);
    view.page(source, -1);
    try testing.expectEqual(0, view.scroll);
    view.page(source, 1);
    try testing.expectEqual(2, view.scroll);
    view.scrollBy(source, -1);
    try testing.expectEqual(1, view.scroll);
    // The bar goes to the oldest row and to the newest.
    try testing.expect(view.press(source, 71, 0));
    try testing.expectEqual(2, view.scroll);
    view.drag(source, 71, 53);
    try testing.expectEqual(0, view.scroll);
}

test "text view: a selection across a break is copied as one line" {
    var view = smallView();
    const source: Source = .{ .lines = &.{ "one two three", "abcdefghij", "x" } };
    view.scrollBy(source, 2);
    // The rows are now `one two`, `three`, and `abcdefg`.
    try testing.expect(view.press(source, 1, 1));
    view.drag(source, 26, 19);
    try testing.expectEqual(0, view.from.byte);
    try testing.expectEqual(11, view.to.byte);
    try expectCopied(&view, source, "one two thr");
    // Into the cut word, and from its second row back.
    view.drag(source, 21, 37);
    try expectCopied(&view, source, "one two three\r\nab");
    view.scroll = 0;
    try testing.expect(view.press(source, 28, 19));
    try testing.expectEqual(10, view.from.byte);
    view.drag(source, 58, 1);
    try testing.expectEqual(6, view.to.byte);
    try expectCopied(&view, source, "ghij");
}

test "text view: the blank at a break is between two rows" {
    var view = smallView();
    const source: Source = .{ .lines = &.{"one two three"} };
    // The end of the first row is before the blank, the next row after it.
    try testing.expect(view.press(source, 69, 19));
    try testing.expectEqual(7, view.from.byte);
    view.drag(source, 0, 37);
    try testing.expectEqual(8, view.to.byte);
    try expectCopied(&view, source, " ");
    view.selectAll(source);
    try expectCopied(&view, source, "one two three");
}

test "text view: a line of more rows than are found at once" {
    var view = smallView();
    // Each word takes a row.
    const words = rows_at_once * 2 + 5;
    var buffer: [words * 6]u8 = undefined;
    for (0..words) |i| _ = try std.mem.print(buffer[i * 6 ..][0..6], "{d:0>5} ", .{i});
    const source: Source = .{ .lines = &.{ buffer[0 .. words * 6 - 1], "end" } };
    try testing.expectEqual(words + 1, view.count(source, 70, 1000));
    // The oldest rows, of which the first two are selected.
    view.scrollBy(source, 1000);
    try testing.expectEqual(words - 2, view.scroll);
    try testing.expect(view.press(source, 0, 1));
    view.drag(source, 60, 19);
    try expectCopied(&view, source, "00000 00001");
    // The row just before the part that was found first.
    view.scroll = rows_at_once - 1;
    try testing.expect(view.press(source, 0, 1));
    view.drag(source, 60, 1);
    var wanted: [5]u8 = undefined;
    try expectCopied(&view, source, try std.mem.print(&wanted, "{d:0>5}", .{rows_at_once + 4}));
}

test "command window: the first lines take one row each, and long ones wrap" {
    var bench: Bench = undefined;
    try bench.init(picture.window_width, picture.window_height);
    defer bench.deinit();
    const app = &bench.app;
    try greet(app);
    _ = try app.draw();
    const pane = &app.screen.?.console;
    const view = &pane.view;
    try testing.expectEqual(2, app.console.output.items.len);
    try testing.expectEqual(2, view.count(app.commands(), view.box.width, 100));
    const row = view.font.height;
    try testing.expectEqual(2 * row, view.box.height);

    // The typed line moves down by the rows of a wrapped answer.
    const columns: usize = @intCast(@divTrunc(view.box.width, view.font.width));
    const long = try bench.arena.allocator().alloc(u8, 2 * columns + 10);
    for (long, 0..) |*char, i| char.* = if (i % 6 == 5) ' ' else 'a';
    try app.console.appendOutput(.answer, long);
    app.panes_need_redraw = true;
    _ = try app.draw();
    try testing.expectEqual(5 * row, view.box.height);
    // Selected from the first of its rows to the last, it is one line.
    try app.handle(.{ .down = .{ .x = view.box.x, .y = view.box.bottom() - 3 * row + 1 } });
    try app.handle(.{ .move = .{ .x = view.box.right() - 1, .y = view.box.bottom() - 1 } });
    try app.advance(0);
    try app.handle(.up);
    const copied = (try app.copy(testing.allocator)).?;
    defer testing.allocator.free(copied);
    try testing.expectEqualStrings(long, copied);

    // Text being read stays in place when a wrapped line arrives.
    for (0..100) |_| try app.console.appendOutput(.answer, "more");
    app.panes_need_redraw = true;
    _ = try app.draw();
    try app.handle(.{ .key = .page_up });
    const before = view.scroll;
    try app.console.appendOutput(.answer, long);
    _ = try app.draw();
    try testing.expectEqual(before + 3, view.scroll);
}
