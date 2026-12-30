const std = @import("std");
const compiled_model = @import("../../constants/compiled_model.zig");
const physical = @import("../../constants/physical.zig");
const Model = @import("../Model.zig");
const vl = @import("../vl.zig");

const testing = std.testing;

fn put(bytes: []u8, word: usize, value: u32) void {
    std.mem.writeInt(u32, bytes[word * 4 ..][0..4], value, .big);
}

fn putFloat(bytes: []u8, at: usize, value: f32) void {
    std.mem.writeInt(u32, bytes[at..][0..4], @bitCast(value), .big);
}

/// A lines file with one move and one draw, strings at 160 to 168.
fn sample() [208]u8 {
    var bytes: [208]u8 = @splat(0);
    put(&bytes, 0, 1);
    put(&bytes, 3, 3);
    put(&bytes, 4, compiled_model.magic.model);
    put(&bytes, 5, 52);
    put(&bytes, 9, 2);
    put(&bytes, 32, 160);
    put(&bytes, 33, 164);
    put(&bytes, 34, 165);
    put(&bytes, 35, 165);
    put(&bytes, 36, 168);
    @memcpy(bytes[160..165], "me \x00s");
    put(&bytes, 42, 3);
    putFloat(&bytes, 172, @floatCast(physical.light_year));
    putFloat(&bytes, 184, 0.5);
    put(&bytes, 47, 2);
    putFloat(&bytes, 196, @floatCast(2 * physical.light_year));
    putFloat(&bytes, 204, 1);
    return bytes;
}

test "lines file" {
    const bytes = sample();
    var model = try vl.parse(testing.allocator, &bytes);
    defer model.deinit();
    try testing.expectEqual(Model.Frame.obstinate, model.frame);
    try testing.expectEqualStrings("me", model.author);
    try testing.expectEqualStrings("s", model.site);
    try testing.expectEqual(@as(usize, 2), model.records.len);
    try testing.expectEqual(Model.Kind.move, model.records[0].kind);
    try testing.expectApproxEqRel(@as(f64, 1), model.records[0].point.pos[0], 1e-6);
    try testing.expectApproxEqRel(@as(f64, 2), model.records[1].point.pos[2], 1e-6);
    try testing.expectEqual(@as(f32, 1), model.records[1].point.brightness);
}

test "damage is reported" {
    var bytes = sample();
    try testing.expectError(error.SizeMismatch, vl.parse(testing.allocator, bytes[0..200]));
    try testing.expectError(error.TooShort, vl.parse(testing.allocator, bytes[0..100]));
    try testing.expectError(error.IsText, vl.parse(testing.allocator, "set author x"));
    put(&bytes, 47, 9);
    try testing.expectError(error.UnknownTypeCode, vl.parse(testing.allocator, &bytes));
    put(&bytes, 4, 1);
    try testing.expectError(error.WrongMagic, vl.parse(testing.allocator, &bytes));
}
