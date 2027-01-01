//! Tests of the constellation figures.
const std = @import("std");
const Model = @import("../../model/Model.zig");
const vec = @import("../../render/vec.zig");
const Stars = @import("../../sky/Stars.zig");
const catalog = @import("../catalog.zig");
const figures = @import("../figures.zig");

// cspell:ignore constcrv conststrp

const testing = std.testing;
const Star = Stars.Star;

fn made(stars: *const Stars, name: []const u8) !Model {
    return (try catalog.make(testing.allocator, stars, name)) orelse error.NoSuchObject;
}

fn lines(model: Model) usize {
    var count: usize = 0;
    for (model.records) |record| count += @intFromBool(record.kind == .draw);
    return count;
}

test "figures: all 188 names give a model" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const stars: Stars = try .init(arena.allocator());
    try testing.expectEqual(188, figures.names.len);
    for (figures.names, 0..) |name, i| {
        errdefer std.debug.print("{s}\n", .{name});
        for (figures.names[0..i]) |other| try testing.expect(!std.mem.eql(u8, name, other));
        var model = try made(&stars, name);
        defer model.deinit();
        try testing.expect(lines(model) > 0);
    }
    var model = try made(&stars, "CONSTORI");
    model.deinit();
    try testing.expectEqual(null, try catalog.make(testing.allocator, &stars, "constcrv"));
}

test "figures: they are the 88 constellations and five more" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const stars: Stars = try .init(arena.allocator());
    try testing.expectEqual(88 + figures.non_constellations.len, figures.list.len);
    for (stars.list) |star| {
        if (star.constellation.len == 0) continue;
        const wanted = if (std.ascii.eqlIgnoreCase(star.constellation, "crv")) "cor" else star.constellation;
        for (figures.list) |figure| {
            if (std.ascii.eqlIgnoreCase(figure, wanted)) break;
        } else {
            std.debug.print("{s}\n", .{star.constellation});
            return error.NoFigure;
        }
    }
}

test "figures: every star is found, no line is drawn twice or is too long" {
    // Degrees. The summer triangle and the winter circle have longer lines than
    // the constellations.
    const longest = 40.0;
    const longest_in_constellation = 28.0;
    const Line = struct { figure: []const u8, a: *const Star, b: *const Star };
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const stars: Stars = try .init(arena.allocator());
    var drawn: std.ArrayList(Line) = .empty;
    var chains: figures.ChainReader = .init;
    while (chains.next()) |chain| {
        const limit: f64 = for (figures.non_constellations) |other| {
            if (std.mem.eql(u8, other, chain.figure)) break longest;
        } else longest_in_constellation;
        var before: ?*const Star = null;
        var words = chain.stars;
        while (words.next()) |word| {
            errdefer std.debug.print("{s}: {s}\n", .{ chain.figure, word });
            const star = stars.find(word) orelse return error.NoSuchStar;
            defer before = star;
            const a = before orelse continue;
            try testing.expect(a != star);
            const cosine = vec.dot(vec.normalize(a.place).?, vec.normalize(star.place).?);
            try testing.expect(cosine > @cos(std.math.degreesToRadians(limit)));
            for (drawn.items) |it| {
                if (!std.mem.eql(u8, it.figure, chain.figure)) continue;
                try testing.expect(!(it.a == a and it.b == star) and !(it.a == star and it.b == a));
            }
            try drawn.append(arena.allocator(), .{ .figure = chain.figure, .a = a, .b = star });
        }
        try testing.expect(before != null);
    }
}

test "figures: const88 has the lines of the 88 constellations" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const stars: Stars = try .init(arena.allocator());
    var all = try made(&stars, "const88");
    defer all.deinit();
    var at: usize = 0;
    for (figures.list[0 .. figures.list.len - figures.non_constellations.len]) |figure| {
        errdefer std.debug.print("{s}\n", .{figure});
        var model = try made(&stars, try arena.allocator().print("const{s}", .{figure}));
        defer model.deinit();
        try testing.expect(at + model.records.len <= all.records.len);
        for (model.records, all.records[at..][0..model.records.len]) |one, same| try testing.expectEqual(one, same);
        at += model.records.len;
    }
    try testing.expectEqual(all.records.len, at);
}

test "figures: the moving ones begin as the still ones and follow the stars" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const stars: Stars = try .init(arena.allocator());
    var i: usize = 0;
    while (i < figures.names.len) : (i += 2) {
        errdefer std.debug.print("{s}\n", .{figures.names[i]});
        var still = try made(&stars, figures.names[i]);
        defer still.deinit();
        var moving = try made(&stars, figures.names[i + 1]);
        defer moving.deinit();
        try testing.expect(!still.parametric and moving.parametric);
        try testing.expectEqual(still.records.len, moving.records.len);
        for (still.records, moving.records) |a, b| {
            try testing.expectEqual(a.kind, b.kind);
            try testing.expectEqual(a.point, b.point);
            try testing.expect(a.delta == null and b.delta != null);
        }
    }
    var moving = try made(&stars, "conststrp");
    defer moving.deinit();
    const vega = stars.find("vega").?;
    try testing.expectEqual(vega.place, moving.records[0].point.pos);
    try testing.expectEqual(vec.scale(vega.velocity, 1000), moving.records[0].delta.?.pos);
}
