const std = @import("std");
const App = @import("../App.zig");
const StatusBar = @import("../StatusBar.zig");
const Library = @import("../../show/Library.zig");
const Player = @import("../../show/Player.zig");

const testing = std.testing;

test "app: the full screen is the dome master or the audience's view" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var library: Library = .init(testing.allocator, testing.io, "no", "");
    defer library.deinit();
    var player: Player = try .init(arena.allocator(), &library, .{ .latitude = 0, .longitude = 0 });
    var app: App = try .init(testing.allocator, testing.io, &player, .{}, .{}, .{ .io = testing.io });
    defer app.deinit();
    try app.resize(800, 600, 1);
    try app.handle(.{ .full = .audience });
    try testing.expectEqual(.audience, app.full);
    // The keys walk, and the window is the view but for the line below.
    try testing.expect(app.walking);
    const box = app.audienceBox().?;
    try testing.expectEqual(800, box.width);
    try testing.expect(box.height > 500 and box.height < 600);
    try app.handle(.{ .key = .tab });
    try testing.expectEqual(.dome, app.full);
    try testing.expect(!app.walking);
    try app.handle(.{ .key = .tab });
    try app.handle(.{ .key = .escape });
    try testing.expectEqual(.none, app.full);
    try testing.expect(!app.walking);
    try app.handle(.{ .full = .dome });
    try app.handle(.{ .full = .audience });
    try testing.expectEqual(.none, app.full);
    // Without a GPU there is only the dome master.
    app.fallback = .{ .table = .init(.{}) };
    try app.handle(.{ .full = .audience });
    try testing.expectEqual(.dome, app.full);
}

test "status bar: the last line of a message" {
    try testing.expectEqualStrings("two", StatusBar.lastLine("one\r\ntwo\n"));
    try testing.expectEqualStrings("one", StatusBar.lastLine("one"));
    try testing.expectEqualStrings("", StatusBar.lastLine("\n"));
}

test "app: the arrows below the button box turn through its levels" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var library: Library = .init(testing.allocator, testing.io, "no", "");
    defer library.deinit();
    var player: Player = try .init(arena.allocator(), &library, .{ .latitude = 0, .longitude = 0 });
    var app: App = try .init(testing.allocator, testing.io, &player, .{}, .{}, .{ .io = testing.io });
    defer app.deinit();
    try app.resize(1600, 900, 1);
    const pane = &app.screen.?.buttons;
    const row = pane.box.bottom() - 12;
    const left = pane.box.x + 20;
    const width = @divTrunc(pane.box.width, 5);
    const Case = struct { i32, u8 };
    // Back from the first, on again, the level itself, and on.
    for ([_]Case{ .{ 0, 4 }, .{ 0, 3 }, .{ 3, 4 }, .{ 1, 4 }, .{ 2, 4 }, .{ 3, 1 } }) |case| {
        try app.handle(.{ .down = .{ .x = left + case[0] * width, .y = row } });
        try app.handle(.up);
        try testing.expectEqual(case[1], player.box.level);
    }
}

test "app: text is selected with the mouse, copied and scrolled" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var library: Library = .init(testing.allocator, testing.io, "no", "");
    defer library.deinit();
    var player: Player = try .init(arena.allocator(), &library, .{ .latitude = 0, .longitude = 0 });
    var app: App = try .init(testing.allocator, testing.io, &player, .{}, .{}, .{ .io = testing.io });
    defer app.deinit();
    try app.resize(1600, 900, 1);
    for (0..200) |i| try app.console.say(.answer, try arena.allocator().print("line {d}", .{i}));
    _ = try app.draw();
    const view = &app.screen.?.console.view;
    const row = view.font.height;
    const left = view.box.x;
    const bottom = view.box.bottom();
    // From the middle of the last line but one to the end of the last.
    try app.handle(.{ .down = .{ .x = left + 5 * view.font.width, .y = bottom - 2 * row + 1 } });
    try app.handle(.{ .move = .{ .x = left + 50 * view.font.width, .y = bottom - 2 } });
    try app.advance(0);
    try app.handle(.up);
    try expectCopied(&app, "198\r\nline 199");

    // What one reads stays in place when there are new lines.
    try app.handle(.{ .key = .page_up });
    const before = view.scroll;
    try testing.expect(before > 5);
    try app.console.say(.answer, "new");
    _ = try app.draw();
    try testing.expectEqual(before + 1, view.scroll);
    try expectCopied(&app, "198\r\nline 199");
    // The bar goes to the oldest line that is kept.
    app.scrollback = 100;
    app.touched = true;
    _ = try app.draw();
    try app.handle(.{ .down = .{ .x = view.bar.x + 1, .y = view.bar.y } });
    try app.handle(.up);
    try testing.expectEqual(100, view.scroll + @as(usize, @intCast(@divTrunc(view.box.height, row))));

    // Typing goes back to the end, and is what is copied then.
    try app.paste("draw stars\r\nerase stars\r\n");
    try testing.expectEqual(0, view.scroll);
    try testing.expectEqual(null, try app.copy(testing.allocator));
    try app.handle(.select_all);
    try expectCopied(&app, "draw stars");
    try app.cut();
    try testing.expectEqual(0, app.console.line.items.len);
}

fn expectCopied(app: *const App, wanted: []const u8) !void {
    const words = (try app.copy(testing.allocator)).?;
    defer testing.allocator.free(words);
    try testing.expectEqualStrings(wanted, words);
}

test "app: many files playing take more lines, and give them back" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var library: Library = .init(testing.allocator, testing.io, "no", "");
    defer library.deinit();
    var player: Player = try .init(arena.allocator(), &library, .{ .latitude = 0, .longitude = 0 });
    var app: App = try .init(testing.allocator, testing.io, &player, .{}, .{}, .{ .io = testing.io });
    defer app.deinit();
    try app.resize(1600, 900, 1);
    try player.command("show message 'hello'");
    _ = try app.draw();
    const pane = &app.screen.?.messages;
    const top = pane.view.box.y;
    const row = pane.font.height;
    try testing.expectEqual(row, pane.playing.box.height);
    for (0..20) |i| try player.playText(try arena.allocator().print("shows/number{d}/main", .{i}), "9:00\tend\n");
    app.touched = true;
    _ = try app.draw();
    try testing.expect(pane.playing.box.height >= 3 * row);
    try testing.expectEqual(top + pane.playing.box.height - row, pane.view.box.y);
    try player.command("stop");
    app.touched = true;
    _ = try app.draw();
    try testing.expectEqual(row, pane.playing.box.height);
    try testing.expectEqual(top, pane.view.box.y);
}

test "app: the line on what is playing is copied" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var library: Library = .init(testing.allocator, testing.io, "no", "");
    defer library.deinit();
    var player: Player = try .init(arena.allocator(), &library, .{ .latitude = 0, .longitude = 0 });
    var app: App = try .init(testing.allocator, testing.io, &player, .{}, .{}, .{ .io = testing.io });
    defer app.deinit();
    try app.resize(1600, 900, 1);
    try player.playText("shows/long/main", "9:00\tend\n");
    _ = try app.draw();
    const view = &app.screen.?.messages.playing;
    try app.handle(.{ .down = .{ .x = view.box.x + 8 * view.font.width, .y = view.box.y + 1 } });
    try app.handle(.{ .move = .{ .x = view.box.right() - 1, .y = view.box.y + 1 } });
    try app.advance(0);
    // The clock goes on, the selection stays.
    _ = try app.draw();
    try expectCopied(&app, "shows/long/main");
    try app.handle(.select_all);
    try expectCopied(&app, "playing shows/long/main");
    // Another text begins anew, also while the button is held.
    try player.command("stop");
    app.touched = true;
    _ = try app.draw();
    try app.advance(0);
    try testing.expectEqual(null, try app.copy(testing.allocator));
    try app.handle(.up);
}
