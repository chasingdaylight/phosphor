const std = @import("std");
const Model = @import("../Model.zig");
const vla = @import("../vla.zig");

// cspell:ignore sset

const testing = std.testing;

test "lines model, right-handed" {
    var model = try vla.parse(testing.allocator,
        \\set filecontent LINES
        \\set coordsys RIGHT
        \\set defaultdraw OBSTINATE
        \\set comment one
        \\; a comment
        \\P 1 2 3 0.5
        \\L 4 5 6 0.25
        \\L bad line
        \\
    );
    defer model.deinit();
    try testing.expectEqual(Model.Frame.obstinate, model.frame);
    try testing.expectEqual(@as(usize, 2), model.records.len);
    try testing.expectEqual(Model.Kind.move, model.records[0].kind);
    try testing.expectEqual([3]f64{ 4, 5, 6 }, model.records[1].point.pos);
    try testing.expectEqual(@as(f32, 0.25), model.records[1].point.brightness);
    try testing.expectEqual(@as(u32, 1), model.skipped_lines);
    try testing.expectEqualStrings("one", model.comments[0]);
}

test "left-handed meters swap y and z" {
    var model = try vla.parse(testing.allocator, "Set coordsys LEFT\r\nset intensity FULL\r\n" ++
        "9.460528404879359e15 0 1.8921056809758718e16 0.3\r\n");
    defer model.deinit();
    try testing.expectEqual(Model.Kind.dot, model.records[0].kind);
    try testing.expectEqual([3]f64{ 1, 2, 0 }, model.records[0].point.pos);
    try testing.expectEqual(@as(f32, 1), model.records[0].point.brightness);
}

test "parametric pairs every second line as a delta" {
    var model = try vla.parse(testing.allocator,
        \\set coordsys RIGHT
        \\set parametric PARAMETRIC
        \\P 0 0 0 1
        \\P 1 1 1 0
        \\L 1 0 0 1
        \\V 0 2 0 0.5
    );
    defer model.deinit();
    try testing.expect(model.parametric);
    try testing.expectEqual(@as(usize, 2), model.records.len);
    try testing.expectEqual([3]f64{ 0, 2, 0 }, model.records[1].delta.?.pos);
    try testing.expectEqual(Model.Kind.draw, model.records[1].kind);
}

test "trails: a line that grows from its point" {
    var model = try vla.parse(testing.allocator,
        \\set coordsys RIGHT
        \\set parametric TRAILS
        \\P 1 0 0 0
        \\L 0 2 0 0.8
    );
    defer model.deinit();
    try testing.expectEqual(@as(usize, 2), model.records.len);
    try testing.expectEqual(Model.Kind.move, model.records[0].kind);
    try testing.expectEqual(Model.Kind.draw, model.records[1].kind);
    try testing.expectEqual([3]f64{ 1, 0, 0 }, model.records[1].point.pos);
    try testing.expectEqual([3]f64{ 0, 2, 0 }, model.records[1].delta.?.pos);
    try testing.expectEqual(@as(f32, 0.8), model.records[1].point.brightness);
    try testing.expectEqual(@as(f32, 0), model.records[1].delta.?.brightness);
}

test "an old parametric file has kind and brightness in the second line" {
    const lines = "set parametric PARAMETRIC\nP 1 0 0 0.5\nD 0 1 0 0.25\n";
    const Case = struct { []const u8, Model.Kind, f32, f32 };
    for ([_]Case{ .{ "set filetype Old (Converted Digistar 1 File)\n", .dot, 0.25, 0 }, .{ "set filetype NEW\n", .move, 0.5, 0.25 } }) |case| {
        const text = try std.mem.concat(testing.allocator, u8, &.{ case[0], lines });
        defer testing.allocator.free(text);
        var model = try vla.parse(testing.allocator, text);
        defer model.deinit();
        try testing.expectEqual(case[1], model.records[0].kind);
        try testing.expectEqual(case[2], model.records[0].point.brightness);
        try testing.expectEqual(case[3], model.records[0].delta.?.brightness);
    }
}

test "without coordsys it is left-handed meters" {
    var model = try vla.parse(testing.allocator, "9.460528404879359e15 0 0 1\n");
    defer model.deinit();
    try testing.expectEqual([3]f64{ 1, 0, 0 }, model.records[0].point.pos);
}

test "unknown header lines are passed over, and what follows a number" {
    var report: vla.Report = .{};
    defer report.unreadable.deinit(testing.allocator);
    var model = try vla.parseWith(testing.allocator, "sset comment x\nset coordsys RIGHT\nP-1 2 3 1.0P\nL 1 2\nL 4 5 6 1\n", .{}, &report);
    defer model.deinit();
    try testing.expectEqual(@as(usize, 2), model.records.len);
    try testing.expectEqual(@as(usize, 3), report.lines);
    try testing.expectEqualSlices(usize, &.{1}, report.unreadable.items);
}

test "a V makes a file parametric" {
    var model = try vla.parse(testing.allocator, "set coordsys RIGHT\nP 0 0 0 1\nV 1 0 0 0\nL 1 0 0 1\nV 0 2 0 0\n");
    defer model.deinit();
    try testing.expect(model.parametric);
    try testing.expectEqual(@as(usize, 2), model.records.len);
}

test "the first point of all is a move" {
    var model = try vla.parse(testing.allocator, "set filecontent LINES\nL 0 0 0 1\nL 1 0 0 1\n");
    defer model.deinit();
    for ([_]Model.Kind{ .move, .draw }, model.records) |kind, record| try testing.expectEqual(kind, record.kind);
}

test "lines without letters come in twos" {
    var model = try vla.parse(testing.allocator, "set filecontent LINES\n0 0 0 1\n1 0 0 1\n2 0 0 1\n");
    defer model.deinit();
    for ([_]Model.Kind{ .move, .draw, .move }, model.records) |kind, record| try testing.expectEqual(kind, record.kind);
}
