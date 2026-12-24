const std = @import("std");
const lex = @import("../lex.zig");
const parser = @import("../parse.zig");
const words = @import("../words.zig");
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
    try testing.expectEqual(words.Verb.goto, try words.match(words.Verb, "g"));
    try testing.expectEqual(words.Verb.attitude, try words.match(words.Verb, "AT"));
    try testing.expectEqual(words.Verb.declare, try words.match(words.Verb, "de"));
    try testing.expectError(error.AmbiguousWord, words.match(words.Verb, "s"));
    try testing.expectError(error.UnknownWord, words.match(words.Verb, "xyzzy"));
    try testing.expectEqual(words.Verb.buttons, try words.match(words.Verb, "button"));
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
}

const Stage = @import("../Stage.zig");
const paint = @import("../paint.zig");
const mat = @import("../../render/mat.zig");

test "stage: a gradual change, a rate and a chained tour" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var stage: Stage = try .init(arena.allocator());
    const drop = try stage.declare("Drop");
    try testing.expectEqual(drop, stage.find("DROP").?);
    try testing.expectEqual(@as(f64, 100), stage.bodies.items[drop].values.get(.brightness)[0]);
    try stage.set(drop, .brightness, .{ 0, 0, 0 }, false, 4, false);
    try stage.set(drop, .attitude_rate, .{ 10, 0, 0 }, false, null, false);
    stage.advance(1);
    try testing.expectApproxEqAbs(@as(f64, 75), stage.bodies.items[drop].values.get(.brightness)[0], 1e-9);
    try testing.expectApproxEqAbs(@as(f64, 10), stage.bodies.items[drop].values.get(.attitude)[0], 1e-9);
    stage.advance(5);
    try testing.expectEqual(@as(f64, 0), stage.bodies.items[drop].values.get(.brightness)[0]);
    try testing.expect(!stage.busy());
    try stage.set(drop, .position, .{ 2, 0, 0 }, false, 6, true);
    try stage.set(drop, .position, .{ 2, 4, 0 }, false, 8, true);
    stage.advance(5.5);
    try testing.expectApproxEqAbs(@as(f64, 1), stage.bodies.items[drop].values.get(.position)[0], 1e-9);
    stage.advance(7);
    try testing.expectApproxEqAbs(@as(f64, 2), stage.bodies.items[drop].values.get(.position)[1], 1e-9);
    stage.resetAll();
    try testing.expectEqual(@as(f64, 0), stage.bodies.items[drop].values.get(.position)[1]);
}

test "paint: an attitude turns +x to its right ascension and declination" {
    const m = paint.attitude(.{ 90, 30, 0 });
    const x = mat.apply(m, .{ 1, 0, 0 });
    try testing.expectApproxEqAbs(@as(f64, 0), x[0], 1e-12);
    try testing.expectApproxEqAbs(@cos(std.math.degreesToRadians(30.0)), x[1], 1e-12);
    try testing.expectApproxEqAbs(@as(f64, 0.5), x[2], 1e-12);
    const back = mat.mul(mat.transpose(m), m);
    for (back, mat.identity) |row, want| {
        for (row, want) |a, b| try testing.expectApproxEqAbs(b, a, 1e-12);
    }
}
