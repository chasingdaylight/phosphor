const std = @import("std");
const testing = std.testing;
const SmallBodies = @import("../../sky/SmallBodies.zig");
const Stars = @import("../../sky/Stars.zig");
const Zones = @import("../../site/tz/Zones.zig");
const StarErrors = @import("../stats/StarErrors.zig");
const summary = @import("../stats/summary.zig");

test "stats: the links are on the words that name their notes" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const stars: Stars = try .init(arena);
    const zones: Zones = try .load(arena, testing.io, null);
    const slots: SmallBodies = .{};
    const made = try summary.of(arena, &.{ .stars = &stars, .source = .sao, .slots = &slots, .aliases = 2, .ad = "", .zones = &zones });
    // Every row leads somewhere, except heads and blank rows.
    var rows: usize = 0;
    var lines = std.mem.tokenizeScalar(u8, made.index, '\r');
    while (lines.next()) |_| rows += 1;
    try testing.expectEqual(rows - 1, made.links.len);
    for (made.links) |link| try testing.expect(made.index[link.span.start - 1] == '\r' and link.target.note < made.notes.headings.len);
    try testing.expect(std.mem.find(u8, made.index, "\rStars\t9,096\t") != null);
    try testing.expect(std.mem.find(u8, made.index, "\rConstellations\t88\t") != null);
    try testing.expect(std.mem.find(u8, made.index, "\rPlanets, with Pluto\t9\t") != null);
    try testing.expect(std.mem.find(u8, made.index, "\rNames for folders\t2\t") != null);
    for ([_][]const u8{ "Hipparcos", "Horizons", "Digistar II", "Pasiphae", "radsph" }) |word| try testing.expect(std.mem.find(u8, made.notes.text, word) != null);
}

test "stats: every error is one of the steps, and the worst come first" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const errors: StarErrors = try .init(arena);
    for (std.enums.values(StarErrors.Kind)) |kind| {
        var all = errors.count(kind, null);
        for (kind.steps()) |step| all += errors.count(kind, step);
        try testing.expectEqual(errors.rows.len, all);
        const worst = try errors.worst(arena, kind, 10);
        try testing.expectEqual(10, worst.len);
        for (worst[0..9], worst[1..]) |a, b| {
            const one, const two = .{ a.errors.get(kind).?, b.errors.get(kind).? };
            try testing.expect(one > two or (one == two and a.magnitude <= b.magnitude));
        }
    }
    const worst = try errors.worst(arena, null, 10);
    for (worst[0..9], worst[1..]) |a, b| try testing.expect(a.score.? >= b.score.?);
}
