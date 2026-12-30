const std = @import("std");
const load = @import("../load.zig");
const file_pairs = @import("../../../file_pairs.zig");
const Maker = @import("Maker.zig");
const Script = @import("../../Script.zig");

// cspell:ignore trea

const testing = std.testing;

const Bench = struct {
    arena: std.heap.ArenaAllocator = .init(testing.allocator),

    fn noFile(_: *anyopaque, _: std.mem.Allocator, _: []const u8) error{OutOfMemory}!?[]const u8 {
        return null;
    }

    fn compiled(bench: *Bench) ![]u8 {
        var maker: Maker = try .init(bench.arena.allocator());
        try maker.declare(0, "tree");
        try maker.draw(0, 1);
        try maker.brightness(1, 1, 60, 4);
        try maker.brightness(5, 1, 20, 0);
        try maker.end(9);
        return maker.finish();
    }

    fn join(bench: *Bench, text: ?[]const u8, bytes: ?[]const u8, edited: bool) !@import("../join.zig").Joined {
        return (try load.load(bench.arena.allocator(), .{
            .name = "park",
            .text = text,
            .compiled = bytes,
            .edited = edited,
            .source = .{ .context = bench, .read = noFile },
        })).?;
    }

    /// Checks the text and what was said of it; null means nothing.
    fn expect(bench: *Bench, text: []const u8, bytes: []const u8, said: ?[]const u8, cues: usize) !Script {
        const joined = try bench.join(text, bytes, false);
        if (said) |words| try testing.expectEqualStrings(words, joined.message orelse "nothing") else try testing.expectEqual(null, joined.message);
        try testing.expectEqual(cues, joined.script.cues.len);
        return joined.script;
    }
};

const park =
    \\0.0 declare global tree
    \\    draw stellar tree
    \\1.0 adjust tree brightness 60 /until +3
    \\5.0 adjust tree brightness 20
    \\9.0 end
    \\
;

test "quiet when both agree" {
    var bench: Bench = .{};
    defer bench.arena.deinit();
    _ = try bench.expect(park, try bench.compiled(), null, 5);
}

test "both whole and different: the text" {
    var bench: Bench = .{};
    defer bench.arena.deinit();
    const text = try std.mem.replaceOwned(u8, bench.arena.allocator(), park, "20", "30");
    const script = try bench.expect(text, try bench.compiled(), "park: the compiled file differs in 1 line; the text is used", 5);
    try testing.expectEqual(30, script.cues[3].action.set.value[0]);
}

test "a damaged byte in the text" {
    var bench: Bench = .{};
    defer bench.arena.deinit();
    const said = "park: 1 command missing or damaged in the text is taken from park.sf";
    // One is readable but names another object; the other is unreadable.
    for ([_][2][]const u8{ .{ "draw stellar tree", "draw stellar trea" }, .{ "5.0 adjust", "5.0 a`just" } }) |case| {
        const text = try std.mem.replaceOwned(u8, bench.arena.allocator(), park, case[0], case[1]);
        _ = try bench.expect(text, try bench.compiled(), said, 5);
    }
}

test "a text that was cut off" {
    var bench: Bench = .{};
    defer bench.arena.deinit();
    const text = park[0..std.mem.find(u8, park, "5.0").?];
    const script = try bench.expect(text, try bench.compiled(), "park: 2 commands missing or damaged in the text are taken from park.sf", 5);
    try testing.expectEqual(20, script.cues[3].action.set.value[0]);
}

test "an include that is gone" {
    var bench: Bench = .{};
    defer bench.arena.deinit();
    const text =
        \\0.0 declare global tree
        \\include 'leaves'
        \\9.0 end
        \\
    ;
    const script = try bench.expect(text, try bench.compiled(), "park: 3 commands missing or damaged in the text are taken from park.sf", 5);
    try testing.expectEqual(0, script.problems.len);
    try testing.expect(script.cues[4].action == .end);
}

test "a refused line stays refused" {
    var bench: Bench = .{};
    defer bench.arena.deinit();
    const text = try std.mem.replaceOwned(u8, bench.arena.allocator(), park, "5.0 ", "4.5 wobble tree\n5.0 ");
    const script = try bench.expect(text, try bench.compiled(), null, 5);
    try testing.expectEqual(1, script.problems.len);
}

test "a damaged compiled file" {
    var bench: Bench = .{};
    defer bench.arena.deinit();
    const bytes = try bench.compiled();
    const said = "park.sf is damaged; the text is used";
    _ = try bench.expect(park, bytes[0 .. bytes.len - 40], said, 5);
    _ = try bench.expect(park, "", said, 5);
    // The name of the object has lost a bit.
    const name = std.mem.find(u8, bytes, "tree").?;
    bytes[name + 3] &= ~@as(u8, file_pairs.lost_bit);
    _ = try bench.expect(park, bytes, said, 5);
}

test "nothing is put into an edited text" {
    var bench: Bench = .{};
    defer bench.arena.deinit();
    const text = park[0..std.mem.find(u8, park, "5.0").?];
    const joined = try bench.join(text, try bench.compiled(), true);
    try testing.expectEqual(null, joined.message);
    try testing.expectEqual(3, joined.script.cues.len);
}

test "a show that is there only compiled" {
    var bench: Bench = .{};
    defer bench.arena.deinit();
    const bytes = try bench.compiled();
    const joined = try bench.join(null, bytes, false);
    try testing.expectEqual(null, joined.message);
    try testing.expectEqual(5, joined.script.cues.len);
    const cut = try bench.join(null, bytes[0 .. bytes.len - 40], false);
    try testing.expect(std.mem.startsWith(u8, cut.message.?, "park.sf is damaged, and there is no text"));
}
