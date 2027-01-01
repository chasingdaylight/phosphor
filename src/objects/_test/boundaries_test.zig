//! Tests of the constellation borders.
const std = @import("std");
const Model = @import("../../model/Model.zig");
const vec = @import("../../render/vec.zig");
const Stars = @import("../../sky/Stars.zig");
const boundaries = @import("../boundaries.zig");
const catalog = @import("../catalog.zig");
const figures = @import("../figures.zig");
const distance = @import("../../constants/grids.zig").distance;

// cspell:ignore boundcma boundumi boundlyr
const testing = std.testing;

fn made(name: []const u8) !Model {
    return (try boundaries.make(testing.allocator, name)) orelse error.NoSuchObject;
}

/// Degrees between two places seen from the Sun.
fn between(a: vec.Vec, b: vec.Vec) f64 {
    return std.math.radiansToDegrees(std.math.acos(@min(1, vec.dot(vec.normalize(a).?, vec.normalize(b).?))));
}

test "boundaries: 88 and one for all, by names that no other object has" {
    try testing.expectEqual(89, boundaries.names.len);
    for (catalog.names(), 0..) |name, i| {
        errdefer std.debug.print("{s}\n", .{name});
        for (catalog.names()[0..i]) |other| try testing.expect(!std.ascii.eqlIgnoreCase(name, other));
    }
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const stars: Stars = try .init(arena.allocator());
    var model = (try catalog.make(testing.allocator, &stars, "BOUNDORI")).?;
    model.deinit();
    try testing.expectEqual(null, try catalog.make(testing.allocator, &stars, "bounddip"));
}

test "boundaries: every line is known, whole and short" {
    var borders: boundaries.BorderReader = .init;
    while (borders.next()) |border| {
        errdefer std.debug.print("{s} {s}\n", .{ border.between[0], border.between[1] });
        try testing.expect(!std.mem.eql(u8, border.between[0], border.between[1]));
        for (border.between) |name| {
            for (figures.list) |figure| {
                if (std.mem.eql(u8, figure, name)) break;
            } else return error.NoSuchConstellation;
        }
    }
    for (boundaries.names) |name| {
        errdefer std.debug.print("{s}\n", .{name});
        var model = try made(name);
        defer model.deinit();
        try testing.expect(!model.parametric);
        var before: vec.Vec = undefined;
        for (model.records, 0..) |record, i| {
            try testing.expectApproxEqRel(distance.lines, vec.length(record.point.pos), 1e-9);
            if (i == 0) try testing.expect(record.kind == .move);
            if (record.kind == .draw) try testing.expect(between(before, record.point.pos) < 2.01);
            before = record.point.pos;
        }
    }
}

test "boundaries: each constellation is closed" {
    for (boundaries.names[0..88]) |name| {
        errdefer std.debug.print("{s}\n", .{name});
        var model = try made(name);
        defer model.deinit();
        // Two lines end at every place, or four where the border touches itself.
        for (model.records) |record| {
            var ends: usize = 0;
            for (model.records, 0..) |other, i| {
                if (other.kind != .draw) continue;
                for ([_]vec.Vec{ other.point.pos, model.records[i - 1].point.pos }) |place| {
                    ends += @intFromBool(std.meta.eql(place, record.point.pos));
                }
            }
            try testing.expect(ends == 2 or ends == 4);
        }
    }
}

test "boundaries: all at once has each border once" {
    var all = try made("bound88");
    defer all.deinit();
    var once: usize = 0;
    var twice: usize = 0;
    for (all.records) |record| once += @intFromBool(record.kind == .draw);
    for (boundaries.names[0..88]) |name| {
        var model = try made(name);
        defer model.deinit();
        for (model.records) |record| twice += @intFromBool(record.kind == .draw);
    }
    try testing.expectEqual(2 * once, twice);
}

test "boundaries: the bright stars are inside of theirs" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const stars: Stars = try .init(arena.allocator());
    for ([_][2][]const u8{
        .{ "boundori", "betelgeuse" }, .{ "boundcma", "sirius" }, .{ "boundcor", "gamma crv" },
        .{ "boundumi", "polaris" },    .{ "boundlyr", "vega" },   .{ "boundoct", "sigma oct" },
    }) |it| {
        errdefer std.debug.print("{s}: {s}\n", .{ it[0], it[1] });
        var model = try made(it[0]);
        defer model.deinit();
        const axis = vec.normalize((stars.find(it[1]) orelse return error.NoSuchStar).place).?;
        const u = vec.normalize(vec.cross(axis, .{ 0.6, 0.64, 0.48 })).?;
        const v = vec.cross(axis, u);
        // The lines go around the star once, in either direction and drawn in any
        // order: a ray from it crosses an odd number.
        var crossed: usize = 0;
        for (model.records, 0..) |record, i| {
            if (record.kind != .draw) continue;
            const a = model.records[i - 1].point.pos;
            const b = record.point.pos;
            const side_a = vec.dot(a, v);
            const side_b = vec.dot(b, v);
            if ((side_a < 0) == (side_b < 0)) continue;
            const part = side_a / (side_a - side_b);
            crossed += @intFromBool(vec.dot(vec.add(a, vec.scale(vec.sub(b, a), part)), u) > 0);
        }
        try testing.expect(crossed % 2 == 1);
    }
}
