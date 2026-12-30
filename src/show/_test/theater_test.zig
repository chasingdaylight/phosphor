//! The commands that only Phosphor has.
const std = @import("std");
const Bench = @import("Bench.zig");
const act = @import("../Action.zig");
const check = @import("../check.zig");
const lex = @import("../lex.zig");
const parser = @import("../parse.zig");
const keywords = @import("../keywords.zig");
const cove_fade_seconds = @import("room_lights").cove.fade_seconds;

const testing = std.testing;

fn audioOf(arena: std.mem.Allocator, text: []const u8) !act.Audio {
    return (try parser.parse(try lex.split(arena, text))).action.audio;
}

test "audio: every form is read" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try testing.expectEqualStrings("music/clock/space.wav", (try audioOf(a, "\taudio play music/clock/space.wav")).play.?);
    try testing.expectEqualStrings("my music/space.wav", (try audioOf(a, "\taudio play 'my music/space.wav'")).play.?);
    try testing.expectEqual(null, (try audioOf(a, "\taudio play")).play);
    try testing.expectEqualStrings("music/clock/space.wav", (try audioOf(a, "\tau pl music/clock/space.wav")).play.?);
    for ([_]struct { []const u8, act.Audio }{
        .{ "\taudio", .status },
        .{ "\taudio status", .status },
        .{ "\tau pau", .pause },
        .{ "\taudio stop", .stop },
        .{ "\taudio goto 1:30", .{ .goto = 90 } },
        .{ "\taudio goto code 1:00:00", .{ .goto_code = 3600 } },
        .{ "\taudio volume 80", .{ .volume = 80 } },
        .{ "\taudio source auto", .{ .source = .auto } },
        .{ "\taudio source file", .{ .source = .file } },
        .{ "\taudio source input", .{ .source = .input } },
    }) |case| try testing.expectEqualDeep(case[1], try audioOf(a, case[0]));
    for ([_][]const u8{ "\taudio volume 101", "\taudio volume", "\taudio goto x", "\taudio loud", "\taudio source tape" }) |line| {
        try testing.expect(parser.faultOf(try lex.split(a, line)) != null);
    }
}

test "audio: it says that there is no sound yet" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    try bench.expectReply("audio play space.wav", "Phosphor has no sound yet; audio commands do nothing");
}

test "lights: on, off, and a flash, and again changes nothing" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    const player = &bench.player;
    const stage = &player.stage;
    player.taper = 2;
    for (0..2) |_| {
        try bench.typeLine("lights house on");
        try bench.typeLine("lights cove on");
        try testing.expect(stage.house and stage.cove.up);
    }
    try bench.typeLine("lights strobe");
    try testing.expectEqual(2, stage.strobe.taper);
    try player.advance(0.5 * cove_fade_seconds);
    try bench.expectReply("lights", "house lights on, cove lights 50 %");
    try bench.typeLine("lights cove off");
    try player.advance(1.1 * cove_fade_seconds);
    try bench.typeLine("lights house off");
    try bench.expectReply("lights status", "house lights off, cove lights 0 %");
    try bench.expectNoNotes();
}

test "words: the new commands leave the short forms of the others alone" {
    for ([_]struct { []const u8, keywords.Verb }{ .{ "st", .stop }, .{ "at", .attitude }, .{ "adv", .advance }, .{ "au", .audio }, .{ "l", .lights } }) |case| {
        try testing.expectEqual(case[1], try keywords.match(keywords.Verb, case[0]));
    }
    // Two commands of the Digistar.
    try testing.expectError(error.AmbiguousWord, keywords.match(keywords.Verb, "ad"));
}

test "check: the Digistar did not have them" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const flaws = try check.check(arena.allocator(), "\tlights house on\n\taudio stop\n\tstop\n", null);
    try testing.expectEqual(2, flaws.len);
    for (flaws) |flaw| try testing.expect(!flaw.refused);
}
