const std = @import("std");
const physical = @import("../../constants/physical.zig");
const show_text = @import("../../constants/show_text.zig");
const glyphs = @import("../glyphs.zig");

const testing = std.testing;

test "glyphs: a digit is in the middle of its place" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var min = [2]f64{ 9, 9 };
    var max = [2]f64{ -9, -9 };
    const made = try glyphs.model(arena.allocator(), " 8");
    try testing.expect(made.records[0].kind == .move);
    for (made.records) |record| for ([_]usize{ 0, 2 }, &min, &max) |axis, *low, *high| {
        const at = record.point.pos[axis] * physical.light_year;
        low.* = @min(low.*, at);
        high.* = @max(high.*, at);
    };
    try testing.expectApproxEqAbs(1.5 * show_text.cell_width, (min[0] + max[0]) / 2, 1e-6);
    try testing.expectApproxEqAbs(0, min[1], 1e-6);
    try testing.expectApproxEqAbs(0.92 * show_text.cell_width, max[1], 1e-6);
    try testing.expect((try glyphs.model(arena.allocator(), "A")).records.len != (try glyphs.model(arena.allocator(), "a")).records.len);
    try testing.expectEqual(0, (try glyphs.model(arena.allocator(), "\x01 ")).records.len);
}
