const std = @import("std");
const Console = @import("../Console.zig");
const grammar = @import("../grammar.zig");
const Player = @import("../../show/Player.zig");
const Library = @import("../../show/Library.zig");

const testing = std.testing;

const Setup = struct {
    tmp: testing.TmpDir,
    arena: std.heap.ArenaAllocator,
    library: Library,
    player: Player,
    console: Console,

    fn init(setup: *Setup) !void {
        setup.tmp = testing.tmpDir(.{});
        setup.arena = .init(testing.allocator);
        const io = testing.io;
        for ([_][]const u8{ "park", "park/rides", "ad" }) |name| try setup.tmp.dir.createDirPath(io, name);
        const files = [_][2][]const u8{
            .{ "park/main.sfa", "0:01\tdec g cup\n\tsh mess 'hello'\n\tend\n" },
            .{ "park/map.sfa", "\tend\n" },
            .{ "park/rides/wheel.sfa", "\tpause\n0:02\tend\n" },
            .{ "ad/stars.vla", "P 1 0 0 1\n" },
        };
        for (files) |file| try setup.tmp.dir.writeFile(io, .{ .sub_path = file[0], .data = file[1] });
        const root = try setup.arena.allocator().print(".zig-cache/tmp/{s}", .{setup.tmp.sub_path});
        const ad = try setup.arena.allocator().print("{s}/ad", .{root});
        setup.library = .init(testing.allocator, io, root, ad);
        setup.player = try .init(setup.arena.allocator(), &setup.library, .{ .latitude = 0, .longitude = 0 });
        setup.console = try .init(testing.allocator, &setup.player, .{ .io = io });
    }

    fn deinit(setup: *Setup) void {
        setup.console.deinit();
        setup.library.deinit();
        setup.arena.deinit();
        setup.tmp.cleanup();
    }

    fn enter(setup: *Setup, text: []const u8) !void {
        for (text) |char| try setup.console.insert(char);
    }

    fn expectItems(setup: *Setup, want: []const []const u8) !void {
        const items = setup.console.items();
        try testing.expectEqual(want.len, items.len);
        for (want, items) |label, item| try testing.expectEqualStrings(label, item.label);
    }
};

test "console: play lists shows and folders, filters, and goes into folders" {
    var setup: Setup = undefined;
    try setup.init();
    defer setup.deinit();
    try setup.enter("play ");
    try setup.expectItems(&.{ "ad/", "park/", Library.system_root });
    try setup.enter("pa");
    try setup.expectItems(&.{"park/"});
    try setup.console.press(.tab);
    try testing.expectEqualStrings("play park/", setup.console.line.items);
    try setup.expectItems(&.{ "main", "map", "rides/" });
    try setup.enter("mai");
    try setup.expectItems(&.{"main"});
    // Enter takes a picked item, then runs the line.
    try setup.console.press(.down);
    try setup.console.press(.enter);
    try testing.expectEqualStrings("play park/main ", setup.console.line.items);
    try setup.console.press(.enter);
    try testing.expectEqual(@as(usize, 1), setup.player.playingCount());
    try setup.player.advance(2);
    try testing.expectEqualStrings("hello", setup.player.messages.items[0].text);
    try setup.enter("adjust cu");
    try setup.expectItems(&.{ "cup", "cube" });
}

test "console: nothing is picked until an arrow key is used" {
    var setup: Setup = undefined;
    try setup.init();
    defer setup.deinit();
    const console = &setup.console;
    for ([_][]const u8{ "cd park", "cd park/" }) |line| {
        try setup.enter(line);
        try testing.expect(console.items().len > 0);
        try testing.expectEqual(null, console.highlighted_item);
        try console.press(.enter);
        try testing.expectEqualStrings("", console.line.items);
        try testing.expectEqualStrings("/dsuser/park", setup.player.whereLive().directory);
        try setup.enter("cd");
        try console.press(.enter);
    }
    // Tab takes the first item, but picks nothing in the folder.
    try setup.enter("cd pa");
    try console.press(.tab);
    try testing.expectEqualStrings("cd park/", console.line.items);
    try testing.expectEqual(null, console.highlighted_item);
    try console.press(.down);
    try testing.expectEqual(0, console.highlighted_item);
    try console.press(.up);
    try testing.expectEqual(null, console.highlighted_item);
    try console.press(.down);
    try console.press(.enter);
    try testing.expectEqualStrings("cd park/rides/", console.line.items);
}

test "console: keywords, qualifiers and hints" {
    var setup: Setup = undefined;
    try setup.init();
    defer setup.deinit();
    try setup.enter("att r");
    try setup.expectItems(&.{ "relative", "inertial", "terrestrial" });
    try setup.console.press(.escape);
    try setup.console.press(.escape);
    try setup.enter("goto cart ");
    try testing.expectEqualStrings("<x> <y> <z>", setup.console.hint());
    try setup.enter("1 2 3 /o");
    try setup.expectItems(&.{"object"});
    try setup.console.press(.tab);
    try testing.expectEqualStrings("goto cart 1 2 3 /object ", setup.console.line.items);
    try setup.enter("stars6");
    try setup.expectItems(&.{"stars625"});
}

test "console: a bad command is explained, history comes back" {
    var setup: Setup = undefined;
    try setup.init();
    defer setup.deinit();
    try setup.enter("adj stars bri loud");
    try setup.console.press(.enter);
    const output = setup.console.output.items;
    try testing.expectEqualStrings("'loud' cannot be read as a value", output[output.len - 1].text);
    try setup.console.press(.up);
    try testing.expectEqualStrings("adj stars bri loud", setup.console.line.items);
}

test "player: pause holds the show only with an operator; buttons play" {
    var setup: Setup = undefined;
    try setup.init();
    defer setup.deinit();
    const player = &setup.player;
    player.holds = true;
    try player.command("buttons 1,3 label 'BIG   WHEEL '");
    try player.command("buttons 1,3 play park/rides/wheel");
    try testing.expectEqualStrings("BIG   ", player.box.get(3).row(0));
    try testing.expectEqualStrings("WHEEL ", player.box.get(3).row(1));
    try player.press(3);
    try player.advance(1);
    try testing.expect(player.paused);
    try testing.expectEqual(@as(f64, 0), player.stage.now);
    try player.command("continue");
    try player.advance(3);
    try testing.expectEqual(@as(usize, 0), player.playingCount());
    try player.press(16);
    try testing.expectEqual(@as(u8, 2), player.box.level);
}

test "console: exit, quit and end leave" {
    for ([_][]const u8{ "exit", "QUIT", "end" }) |line| {
        var setup: Setup = undefined;
        try setup.init();
        defer setup.deinit();
        for (line[0..2]) |char| try setup.console.insert(char);
        try testing.expect(setup.console.items().len > 0);
        for (line[2..]) |char| try setup.console.insert(char);
        try testing.expect(!setup.console.exit_requested);
        try setup.console.press(.enter);
        try testing.expect(setup.console.exit_requested);
    }
}

test "console: the history outlives the program" {
    var setup: Setup = undefined;
    try setup.init();
    defer setup.deinit();
    const path = try setup.arena.allocator().print("{s}/new/history.txt", .{setup.library.root});
    for ([_][]const u8{ "show zenith", "date 2451545" }) |line| {
        var console: Console = try .init(testing.allocator, &setup.player, .{ .io = testing.io, .path = path });
        defer console.deinit();
        for (0..2) |_| {
            for (line) |char| try console.insert(char);
            try console.press(.enter);
        }
    }
    var console: Console = try .init(testing.allocator, &setup.player, .{ .io = testing.io, .path = path });
    defer console.deinit();
    try testing.expectEqual(@as(usize, 2), console.history.items.len);
    try console.press(.up);
    try testing.expectEqualStrings("date 2451545", console.line.items);
    try console.press(.up);
    try testing.expectEqualStrings("show zenith", console.line.items);
    try console.press(.down);
    try testing.expectEqualStrings("date 2451545", console.line.items);
}

test "player: declaring a standard object keeps it" {
    var setup: Setup = undefined;
    try setup.init();
    defer setup.deinit();
    const stage = &setup.player.stage;
    for ([_][]const u8{ "declare global stars", "declare global cup" }) |line| try setup.player.command(line);
    try testing.expect(stage.bodies.items[stage.find("stars").?].shape != null);
    try testing.expect(stage.bodies.items[stage.find("cup").?].shape == null);
}

test "console: cd changes where names start, edit names a file" {
    var setup: Setup = undefined;
    try setup.init();
    defer setup.deinit();
    const console = &setup.console;
    const say = struct {
        fn say(it: *Setup, line: []const u8) !void {
            try it.enter(line);
            if (it.console.items().len > 0) try it.console.press(.escape);
            try it.console.press(.enter);
        }
    }.say;
    try say(&setup, "cd park/rides");
    try testing.expectEqualStrings("/dsuser/park/rides", setup.player.whereLive().directory);
    try say(&setup, "edit wheel");
    try testing.expect(std.mem.endsWith(u8, console.edit_file.?, "wheel.sfa"));
    try say(&setup, "cd ..");
    try testing.expectEqualStrings("/dsuser/park", setup.player.whereLive().directory);
    try say(&setup, "cd nowhere");
    try testing.expectEqualStrings("/dsuser/park", setup.player.whereLive().directory);
    // A new file needs an extension.
    try say(&setup, "edit fresh");
    try testing.expectEqual(null, console.edit_file);
    try say(&setup, "edit fresh.sfa");
    try testing.expect(std.mem.endsWith(u8, console.edit_file.?, "fresh.sfa"));
    try setup.enter("edit ma");
    try setup.expectItems(&.{ "main.sfa", "map.sfa" });
    try console.press(.escape);
    try console.press(.escape);
    try say(&setup, "play main");
    try testing.expectEqual(@as(usize, 1), setup.player.playingCount());
    try say(&setup, "cd");
    try testing.expectEqualStrings("/dsuser", setup.player.whereLive().directory);
    // Nothing is above the user files or the library.
    try say(&setup, "cd ..");
    try testing.expectEqualStrings("/dsuser", setup.player.whereLive().directory);
    try say(&setup, "cd ad:");
    const library = setup.player.whereLive().directory;
    try testing.expect(!std.mem.eql(u8, library, "/dsuser"));
    try say(&setup, "cd ..");
    try testing.expectEqualStrings(library, setup.player.whereLive().directory);
}

test "console: ls lists a folder, and the built-in objects" {
    var setup: Setup = undefined;
    try setup.init();
    defer setup.deinit();
    const console = &setup.console;
    const answer = struct {
        fn answer(it: *Setup, line: []const u8) ![]const u8 {
            try it.enter(line);
            if (it.console.items().len > 0) try it.console.press(.escape);
            try it.console.press(.enter);
            return it.console.output.items[it.console.output.items.len - 1].text;
        }
    }.answer;
    try testing.expectEqualStrings("ad/  park/", try answer(&setup, "ls"));
    try testing.expectEqualStrings("main.sfa  map.sfa  rides/", try answer(&setup, "ls park"));
    try testing.expectEqualStrings("", setup.player.whereLive().directory);
    _ = try answer(&setup, "cd park/rides");
    try testing.expectEqualStrings("wheel.sfa", try answer(&setup, "ls"));
    try testing.expectEqualStrings("there is no folder nowhere", try answer(&setup, "ls nowhere"));
    setup.library.setFolders(setup.library.root, "", &.{});
    const before = console.output.items.len;
    _ = try answer(&setup, "ls ad:");
    try testing.expect(console.output.items.len > before + 5);
}

test "console: fade darkens in a second, then stops and resets" {
    var setup: Setup = undefined;
    try setup.init();
    defer setup.deinit();
    const player = &setup.player;
    const stage = &player.stage;
    try setup.tmp.dir.writeFile(testing.io, .{ .sub_path = "park/long.sfa", .data = "\tdec g ship\n\tdr st ship\n0:05\tadj ship bri 7\n\tend\n" });
    try player.command("play park/long");
    try player.advance(0.5);
    const ship = stage.find("ship").?;
    try setup.enter("fade");
    try setup.console.press(.enter);
    try player.advance(1);
    const observer = &stage.bodies.items[0];
    try testing.expectApproxEqAbs(@as(f64, 50), observer.values.get(.brightness)[0], 1e-9);
    try player.advance(1.499);
    try testing.expect(observer.values.get(.brightness)[0] < 1);
    try testing.expect(stage.bodies.items[ship].draw_frame != null);
    try testing.expectEqual(@as(usize, 2), player.playingCount());
    try player.advance(1.6);
    try testing.expectEqual(@as(f64, 100), observer.values.get(.brightness)[0]);
    try testing.expectEqual(null, stage.bodies.items[ship].draw_frame);
    try testing.expectEqual(@as(usize, 0), player.playingCount());
    try player.advance(6);
    try testing.expectEqual(@as(f64, 100), stage.bodies.items[ship].values.get(.brightness)[0]);
    const messages = player.messages.items;
    try testing.expectEqualStrings("fade, stop, & reset completed", messages[messages.len - 1].text);
    try testing.expectEqual(@as(usize, 0), player.notes.count());
}

test "console: selecting in the line, and pasting" {
    var setup: Setup = undefined;
    try setup.init();
    defer setup.deinit();
    const console = &setup.console;
    try setup.enter("play map");
    try console.extendSelection(.left);
    try console.extendSelection(.left);
    try testing.expectEqual([2]usize{ 6, 8 }, console.selected().?);
    try setup.enter("ain");
    try testing.expectEqualStrings("play main", console.line.items);
    try testing.expectEqual(null, console.selected());

    // One line after the other, each run only by Enter.
    console.selectAll();
    try console.paste("declare\tglobal one\r\n\r\ndeclare global two\n");
    try testing.expectEqualStrings("declare global one", console.line.items);
    try testing.expect(setup.player.stage.find("one") == null);
    try console.press(.enter);
    try testing.expect(setup.player.stage.find("one") != null);
    try testing.expectEqualStrings("declare global two", console.line.items);
    try testing.expect(setup.player.stage.find("two") == null);
    try console.press(.enter);
    try testing.expect(setup.player.stage.find("two") != null);
    try testing.expectEqual(0, console.line.items.len);
}

test "console: the folder before the line is a whole path" {
    var setup: Setup = undefined;
    try setup.init();
    defer setup.deinit();
    var buffer: [64]u8 = undefined;
    try testing.expectEqualStrings("/dsuser", setup.console.folder(&buffer));
    try setup.enter("cd park/rides");
    try setup.console.press(.enter);
    try testing.expectEqualStrings("/dsuser/park/rides", setup.console.folder(&buffer));
    try setup.enter("set directory park");
    try setup.console.press(.enter);
    try testing.expectEqualStrings("/dsuser/park", setup.console.folder(&buffer));
    try setup.enter("pwd");
    try setup.console.press(.enter);
    try testing.expectEqualStrings("/dsuser/park", setup.console.output.items[setup.console.output.items.len - 1].text);
}

test "console: man and help print a section of the reference, or say that there is none" {
    var setup: Setup = undefined;
    try setup.init();
    defer setup.deinit();
    const output = &setup.console.output;
    try setup.enter("man got");
    try setup.console.press(.enter);
    try testing.expectEqualStrings("goto", output.items[1].text);
    try testing.expectEqualStrings("Moves the observer or an object.", output.items[2].text);
    try testing.expectEqualStrings("Shortest form: g.", output.items[output.items.len - 1].text);
    for (output.items[1..]) |line| try testing.expect(line.kind == .answer);
    try setup.enter("help set brightness");
    try setup.console.press(.enter);
    try testing.expectEqualStrings("Shortest form: se.", output.items[output.items.len - 1].text);
    try setup.enter("help nothing");
    try setup.console.press(.enter);
    try testing.expect(output.items[output.items.len - 1].kind == .problem);
    try setup.enter("man ");
    try setup.expectItems(grammar.verbs());
}
