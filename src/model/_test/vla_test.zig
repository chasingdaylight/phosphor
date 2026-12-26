const std = @import("std");
const Model = @import("../Model.zig");
const vla = @import("../vla.zig");

const testing = std.testing;

test "lines model, right-handed" {
    var model = try vla.parse(testing.allocator,
        \\set filecontent LINES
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
        \\set parametric TRAILS
        \\P 1 0 0 0.8
        \\P 0 2 0 0.8
    );
    defer model.deinit();
    try testing.expectEqual(@as(usize, 2), model.records.len);
    try testing.expectEqual(Model.Kind.move, model.records[0].kind);
    try testing.expectEqual(Model.Kind.draw, model.records[1].kind);
    try testing.expectEqual([3]f64{ 1, 0, 0 }, model.records[1].point.pos);
    try testing.expectEqual([3]f64{ 0, 2, 0 }, model.records[1].delta.?.pos);
    try testing.expectEqual(@as(f32, 0), model.records[1].delta.?.brightness);
}
