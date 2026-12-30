const std = @import("std");
const lex = @import("../lex.zig");
const parser = @import("../parse.zig");
const keywords = @import("../keywords.zig");
const value = @import("../value.zig");
const Script = @import("../Script.zig");

const testing = std.testing;

test "lex: time codes" {
    try testing.expectEqual(lex.Time{ .seconds = 0.1, .relative = true }, lex.parseTime("+0.1").?);
    try testing.expectEqual(lex.Time{ .seconds = 84.5, .relative = true }, lex.parseTime("+1:24.5").?);
    try testing.expectEqual(lex.Time{ .seconds = 3808, .relative = false }, lex.parseTime("63:28").?);
    try testing.expectEqual(lex.Time{ .seconds = 7, .relative = false }, lex.parseTime("7.00").?);
    try testing.expect(lex.parseTime("dec") == null);
    try testing.expect(lex.parseTime("+") == null);
    try testing.expect(lex.parseTime("1.5:2") == null);
}

test "lex: qualifiers, paths, strings and comments" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = try lex.split(arena.allocator(), "+2\tatt in r 10 0 0 /o spiro1/u +4 ; turn\r");
    try testing.expectEqual(@as(usize, 6), a.words.len);
    try testing.expectEqualStrings("spiro1", a.option(.object).?.args[0]);
    try testing.expectEqualStrings("+4", a.option(.until).?.args[0]);
    const b = try lex.split(arena.allocator(), "adj sun def pi/digistar/data/vl/sunball");
    try testing.expectEqualStrings("/digistar/data/vl/sunball", (try parser.parse(b)).action.picture.path);
    try testing.expectEqual(@as(usize, 0), b.options.len);
    const c = try lex.split(arena.allocator(), "sh mes ' a; b/dome' /d 2");
    try testing.expectEqualStrings("' a; b/dome", c.words[2]);
    try testing.expectEqualStrings("2", c.option(.dome).?.args[0]);
    const d = try lex.split(arena.allocator(), "button 1, 1 play fade");
    try testing.expectEqual(@as(usize, 5), d.words.len);
}

test "words: prefixes" {
    try testing.expectEqual(keywords.Verb.goto, try keywords.match(keywords.Verb, "g"));
    try testing.expectEqual(keywords.Verb.attitude, try keywords.match(keywords.Verb, "AT"));
    try testing.expectEqual(keywords.Verb.declare, try keywords.match(keywords.Verb, "de"));
    try testing.expectError(error.AmbiguousWord, keywords.match(keywords.Verb, "s"));
    try testing.expectError(error.UnknownWord, keywords.match(keywords.Verb, "xyzzy"));
    try testing.expectEqual(keywords.Verb.buttons, try keywords.match(keywords.Verb, "button"));
}

test "value: angles and distances" {
    try testing.expectApproxEqAbs(@as(f64, -5.6833333), value.angle("-5:41").?, 1e-6);
    try testing.expectApproxEqAbs(@as(f64, 12.2733333), value.angle("12:16.4").?, 1e-6);
    var at: usize = 0;
    const list = [_][]const u8{ "1LY", "-6400km", "500", "ly", "2.5e16", "0.18a" };
    try testing.expectEqual(@as(f64, 1), value.distance(&list, &at).?);
    try testing.expectApproxEqRel(@as(f64, -6.765e-10), value.distance(&list, &at).?, 1e-3);
    try testing.expectEqual(@as(f64, 500), value.distance(&list, &at).?);
    try testing.expectEqual(@as(f64, 2.5e16), value.distance(&list, &at).?);
    try testing.expectApproxEqRel(@as(f64, 2.846e-6), value.distance(&list, &at).?, 1e-3);
    try testing.expectEqual(list.len, at);
}

test "value: m is a mile, and units may be shortened" {
    const light_year = 9.460528404879359e15;
    for ([_]struct { []const []const u8, f64 }{
        .{ &.{"1.5e6m"}, 1.5e6 * 1609.344 }, .{ &.{ "2", "miles" }, 2 * 1609.344 }, .{ &.{"3mi"}, 3 * 1609.344 },
        .{ &.{"4k"}, 4000 },                 .{ &.{"1a"}, 149597870700 },           .{ &.{ "1", "L" }, light_year },
        .{ &.{"1"}, light_year },
    }) |case| {
        var at: usize = 0;
        try testing.expectApproxEqRel(case[1] / light_year, value.distance(case[0], &at).?, 1e-9);
        try testing.expectEqual(case[0].len, at);
    }
    var at: usize = 0;
    try testing.expect(value.distance(&.{"5mm"}, &at) == null);
}

test "value: angles within half a turn" {
    for ([_][2]f64{ .{ -219, 141 }, .{ 180, 180 }, .{ -180, -180 }, .{ 540, 180 }, .{ 725, 5 }, .{ 300, -60 } }) |case| {
        try testing.expectApproxEqAbs(case[1], value.wrapped(case[0]), 1e-9);
    }
}

test "lex: a command goes on after a qualifier" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const line = try lex.split(arena.allocator(), "goto cart /relative 1 /o ship 2 3 /roll rate 5 /u +2");
    try testing.expectEqual(5, line.words.len);
    try testing.expectEqualStrings("3", line.words[4]);
    try testing.expectEqualStrings("ship", line.option(.object).?.args[0]);
    try testing.expectEqualStrings("5", line.option(.roll).?.args[1]);
    try testing.expectEqualStrings("+2", line.option(.until).?.args[0]);
}

const includes = struct {
    fn read(_: *anyopaque, _: std.mem.Allocator, name: []const u8) error{OutOfMemory}!?[]const u8 {
        return if (std.mem.eql(u8, name, "rain")) "+1\tdraw st drop\n+1\terase st drop\nend\n" else null;
    }
};

test "script: clock, until and includes" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const text = "; a comment\n\tdec g drop\n0:02\tadj drop bri 100 /u +3\n+1\tinclude rain\n" ++
        "10\tinc rain\n\tbogus command\n\tend\n\tdraw st never\n";
    var context: u8 = 0;
    const script = try Script.parse(arena.allocator(), text, .{ .context = &context, .read = includes.read });
    try testing.expectEqual(@as(usize, 7), script.cues.len);
    try testing.expectEqual(@as(f64, 2), script.cues[1].time);
    try testing.expectEqual(@as(f64, 5), script.cues[1].until.?);
    try testing.expectEqual(@as(f64, 4), script.cues[2].time);
    try testing.expectEqual(@as(f64, 5), script.cues[3].time);
    try testing.expectEqual(@as(f64, 11), script.cues[4].time);
    try testing.expect(script.cues[6].action == .end);
    try testing.expectEqual(@as(usize, 1), script.problems.len);
    try testing.expectEqual(@as(u32, 6), script.problems[0].line);
    // Each cue knows its text: the show, and the file each time it is read.
    try testing.expectEqual(@as(usize, 3), script.files.len);
    try testing.expectEqualStrings(text, script.files[0].text);
    try testing.expectEqualStrings("rain", script.files[2].name);
    try testing.expectEqual(@as(u32, 4), script.files[1].line);
    try testing.expectEqual(@as(u32, 5), script.files[2].line);
    try testing.expectEqual(@as(u16, 0), script.files[2].parent);
    for (script.cues, [_]u16{ 0, 0, 1, 1, 2, 2, 0 }) |cue, file| try testing.expectEqual(file, cue.file);
    try testing.expectEqual(@as(u32, 1), script.cues[4].line);
}

test "lex: a file name goes on to the next blank" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    for ([_][2][]const u8{
        .{ "adj t def pic objects/t-horns /u +2", "objects/t-horns" },
        .{ "play data/dome /clock 2", "data/dome" },
        .{ "set dir /dsuser/p", "/dsuser/p" },
        .{ "buttons 1 2 play a/o", "a/o" },
        .{ "play /clock 2 ship", "ship" },
    }) |case| {
        const line = try lex.split(arena.allocator(), case[0]);
        try testing.expectEqualStrings(case[1], line.words[line.words.len - 1]);
    }
    // Of two qualifiers of a kind, the last one counts.
    const twice = try lex.split(arena.allocator(), "g c 1 2 3/u +8/o ship/ until +40");
    try testing.expectEqualStrings("+40", twice.option(.until).?.args[0]);
}

const Stage = @import("../Stage.zig");

// cspell:ignore xyzzy

test "stage: a gradual change and a rate" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var stage: Stage = try .init(arena.allocator());
    const drop = try stage.declare("Drop");
    try testing.expectEqual(drop, stage.find("DROP").?);
    try testing.expectEqual(@as(f64, 100), stage.bodies.items[drop].values.get(.brightness)[0]);
    try stage.set(drop, .brightness, .{ 0, 0, 0 }, false, 4);
    try stage.set(drop, .attitude_rate, .{ 10, 0, 0 }, false, null);
    stage.advance(1);
    try testing.expectApproxEqAbs(@as(f64, 75), stage.bodies.items[drop].values.get(.brightness)[0], 1e-9);
    try testing.expectApproxEqAbs(@as(f64, 10), stage.bodies.items[drop].values.get(.attitude)[0], 1e-9);
    stage.advance(5);
    try testing.expectEqual(@as(f64, 0), stage.bodies.items[drop].values.get(.brightness)[0]);
    try testing.expect(!stage.busy());
    try stage.set(drop, .position, .{ 2, 0, 0 }, false, 6);
    stage.resetAll();
    try testing.expectEqual(@as(f64, 0), stage.bodies.items[drop].values.get(.position)[1]);
}
