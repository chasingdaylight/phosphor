//! Tests of the built-in objects.
const std = @import("std");
const Model = @import("../../model/Model.zig");
const Library = @import("../../show/Library.zig");
const Stars = @import("../../sky/Stars.zig");
const Pen = @import("../Pen.zig");
const catalog = @import("../catalog.zig");

const testing = std.testing;

test "objects: every name makes a model that can be drawn" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const stars: Stars = try .init(arena.allocator());
    try testing.expect(catalog.names().len > 0);
    for (catalog.names()) |name| {
        errdefer std.debug.print("{s}\n", .{name});
        var model = (try catalog.make(testing.allocator, &stars, name)).?;
        defer model.deinit();
        try testing.expect(model.records.len > 0);
        // A line begins with a move.
        try testing.expect(model.records[0].kind != .draw);
        for (model.records) |record| {
            for (record.point.pos) |part| try testing.expect(std.math.isFinite(part));
            try testing.expect(record.point.brightness >= 0 and record.point.brightness <= 1);
        }
    }
    try testing.expectEqual(null, try catalog.make(testing.allocator, &stars, "nosuch"));
}

test "objects: the other dot is opposite the dot" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const stars: Stars = try .init(arena.allocator());
    const dot = (try catalog.make(arena.allocator(), &stars, "dot")).?;
    const other = (try catalog.make(arena.allocator(), &stars, "otherdot")).?;
    try testing.expect(dot.records[0].point.pos[0] > 0);
    for (dot.records[0].point.pos, other.records[0].point.pos) |a, b| try testing.expectEqual(-a, b);
}

test "objects: the stars to fly among are cued by their distance, the others are not" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const stars: Stars = try .init(arena.allocator());
    const plain = (try catalog.make(arena.allocator(), &stars, "stars")).?;
    const deep = (try catalog.make(arena.allocator(), &stars, "dstars")).?;
    try testing.expect(plain.depth_cue == 0 and deep.depth_cue > 0);
    try testing.expectEqual(plain.records.len, deep.records.len);
}

test "objects: the finest disk has a line in the middle and none at the edge" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const stars: Stars = try .init(arena.allocator());
    const model = (try catalog.make(arena.allocator(), &stars, "ras100")).?;
    const radius = 1000 * Pen.meter;
    // Each line is a move and a draw.
    try testing.expectApproxEqAbs(0.99 * radius, model.records[0].point.pos[2], 1e-9 * radius);
    try testing.expectApproxEqAbs(0, model.records[model.records.len / 2].point.pos[2], 1e-9 * radius);
}

test "objects: N and S are below the horizon too, half a turn around" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const stars: Stars = try .init(arena.allocator());
    const records = (try catalog.make(arena.allocator(), &stars, "cardinal")).?.records;
    var below: usize = 0;
    for (records) |record| {
        const place = record.point.pos;
        if (place[1] > 0) continue;
        below += 1;
        // Only in the north and the south.
        try testing.expect(@abs(place[2]) > 10 * @abs(place[0]));
        for (records) |other| {
            const twin = other.point.pos;
            if (@abs(twin[0] + place[0]) + @abs(twin[1] + place[1]) + @abs(twin[2] - place[2]) < 1) break;
        } else return error.TestUnexpectedResult;
    }
    try testing.expect(below > 0 and below < records.len / 2);
}

test "objects: a phased disk is new at 0 and full at 1" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const stars: Stars = try .init(arena.allocator());
    var model = (try catalog.make(testing.allocator, &stars, "pha50")).?;
    defer model.deinit();
    try testing.expect(model.parametric);
    for (model.records) |record| {
        if (record.kind != .draw) continue;
        try testing.expect(record.point.pos[0] < 0);
        const full = record.point.pos[0] + record.delta.?.pos[0];
        try testing.expectApproxEqAbs(-record.point.pos[0], full, 1e-6 * Pen.meter);
    }
}

test "objects: they stand in for what the library lacks" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const io = testing.io;
    try tmp.dir.createDirPath(io, "ad");
    try tmp.dir.writeFile(io, .{ .sub_path = "ad/cube.vla", .data = "P 1 0 0 1\n" });
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const root = try arena.allocator().print(".zig-cache/tmp/{s}", .{tmp.sub_path});
    var library: Library = .init(testing.allocator, io, root, try arena.allocator().print("{s}/ad", .{root}));
    defer library.deinit();
    const where: Library.Where = .{ .real_folder = "." };
    try testing.expect(try library.shape("ad:sphere", where) != null);
    try testing.expect(try library.shape("ad:nosuch", where) == null);
    // Only the library folder has them.
    try testing.expect(try library.shape("/dsuser/sphere", where) == null);
    var bare: Library = .init(testing.allocator, io, root, "");
    defer bare.deinit();
    try testing.expect(try bare.shape("ad:sphere", where) != null);
    try testing.expect(try bare.shape("ad:nosuch", where) == null);
    // The object of the user comes first.
    try testing.expectEqual(1, (try library.shape("ad:cube", where)).?.frames[0].?.records.len);
}
