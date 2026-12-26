const std = @import("std");
const Console = @import("../Console.zig");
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
    // Enter first finishes the name, then runs the line.
    try setup.console.press(.enter);
    try testing.expectEqualStrings("play park/main ", setup.console.line.items);
    try setup.console.press(.enter);
    try testing.expectEqual(@as(usize, 1), setup.player.playing());
    try setup.player.advance(2);
    try testing.expectEqualStrings("hello", setup.player.messages.items[0].text);
    try setup.enter("adjust cu");
    try setup.expectItems(&.{"cup"});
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
    try setup.expectItems(&.{"stars"});
}

test "console: a bad command is explained, history comes back" {
    var setup: Setup = undefined;
    try setup.init();
    defer setup.deinit();
    try setup.enter("adj stars bri loud");
    try setup.console.press(.enter);
    const output = setup.console.output.items;
    try testing.expectEqualStrings("a value cannot be read", output[output.len - 1].text);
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
    try testing.expectEqual(@as(usize, 0), player.playing());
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
        try testing.expect(!setup.console.ended);
        try setup.console.press(.enter);
        try testing.expect(setup.console.ended);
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
