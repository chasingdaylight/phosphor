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
    const where: Library.Where = .{ .beside = "." };
    try testing.expect(try library.shape("ad:sphere", where) != null);
    try testing.expect(try library.shape("ad:nosuch", where) == null);
    // Only the library's folder has them.
    try testing.expect(try library.shape("/dsuser/sphere", where) == null);
    var bare: Library = .init(testing.allocator, io, root, "");
    defer bare.deinit();
    try testing.expect(try bare.shape("ad:sphere", where) != null);
    try testing.expect(try bare.shape("ad:nosuch", where) == null);
    // The user's own comes first.
    try testing.expectEqual(1, (try library.shape("ad:cube", where)).?.frames[0].?.records.len);
}
