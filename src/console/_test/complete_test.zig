const std = @import("std");
const check = @import("../../show/check.zig");
const complete = @import("../complete.zig");
const Bench = @import("../../show/_test/Bench.zig");

const testing = std.testing;

/// `wanted` is the first offer for the line; empty for a hint alone.
fn expectOffer(bench: *Bench, line: []const u8, wanted: []const u8, hinted: bool) !void {
    errdefer std.debug.print("{s}\n", .{line});
    const result = try complete.complete(bench.arena.allocator(), &bench.player, line);
    try testing.expectEqualStrings(wanted, if (result.items.len > 0) result.items[0].text else "");
    try testing.expectEqual(hinted, result.hint.len > 0);
}

test "complete: dates, time and devices" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    try bench.typeLine("declare global ship");
    for ([_]struct { []const u8, []const u8, bool }{
        .{ "date no", "now", true },
        .{ "date to", "today", true },
        .{ "date today ", "", true },
        .{ "date now ", "", false },
        .{ "date st", "step", true },
        .{ "date step 1 /c", "/clock", false },
        .{ "synchronize f", "follow", true },
        .{ "synchronize 1:00 /", "/wait", false },
        .{ "advance ", "", true },
        .{ "projector beam ", "off", false },
        .{ "projector lens ", "close", false },
        .{ "adjust ship depth ", "", true },
        .{ "set brightness t", "trails", true },
        .{ "set show", "showtime", false },
        .{ "goto spherical ", "rate", true },
        .{ "show vmag ", "star", false },
        .{ "show resultant ", "ship", false },
        .{ "psun elevator ", "down", false },
        .{ "psun flats", "flatstart", false },
        .{ "buttons 1 2 body mars ", "dot", false },
        .{ "save ", "ship", false },
        .{ "body mars rendering ph", "phased", false },
        .{ "dials ", "off", true },
    }) |case| try expectOffer(&bench, case[0], case[1], case[2]);
}

test "check: the new forms have no flaw, and wrong ones are told" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    const good =
        \\0:00 declare global ship
        \\ adjust ship depth 2
        \\ make ship
        \\ date now
        \\ date today 20:30
        \\ date step 1 /clock 2
        \\ tour begin
        \\ goto spherical rate 1 0 0 /object ship
        \\ tour end
        \\ synchronize 1:00 /wait
        \\ psun attitude rate 1 2 3
        \\ show distance star vega /dome 1
        \\ goto object vega /until +5
        \\ face object tau cet
        \\ play orbits /cl 2
        \\ adjust ship definition picture /dsuser/ship
        \\ make nothing /par 5
        \\ date january 1, 2000 12:00
    ;
    const arena = bench.arena.allocator();
    try testing.expectEqual(0, (try check.check(arena, good, bench.player.known())).len);
    const bad = [_][2][]const u8{
        .{ " date today evening", "`evening` cannot be read as a value" },
        .{ " synchronize later", "`later` does not fit here; it can be `follow`, `ignore`, or `lock`" },
        .{ " projector lens shut", "`shut` does not fit here; it can be `close` or `open`" },
        .{ " adjust stars brightness 0", "`stars` is not declared in this file" },
        .{ " buttons 1 2 object stars stellar", "`stars` is not declared in this file" },
        .{ " play orbits/cl 2", "a space is missing before the `/`: a file name goes on to the next blank" },
        .{ " adjust sun scale scalar 2 3", "the command ends before this" },
        .{ " reset sun /object moon 5", "the command ends before this" },
        .{ " advance", "the end is missing" },
    };
    for (bad) |case| {
        const flaws = try check.check(arena, case[0], bench.player.known());
        try testing.expectEqual(1, flaws.len);
        try testing.expectEqualStrings(case[1], flaws[0].message);
    }
}
