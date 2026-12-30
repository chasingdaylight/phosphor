const std = @import("std");
const Bench = @import("Bench.zig");
const Raster = @import("../../render/Raster.zig");
const Painter = @import("../paint.zig").Painter;

const testing = std.testing;

/// Width in pixels of the widest mark drawn.
fn widest(bench: *Bench) !f32 {
    var raster: Raster = .collector(testing.allocator, testing.io, 1000);
    defer raster.deinit();
    var painter: Painter = .init(testing.allocator, 1000);
    defer painter.deinit();
    try painter.paint(&raster, &bench.player.stage);
    var most: f32 = 0;
    for (raster.levels, 0..) |level, k| for (level.marks.items) |mark| {
        most = @max(most, mark.sigma * @as(f32, @floatFromInt(@as(u32, 1) << @intCast(k))));
    };
    return most;
}

test "paint: a member is as sharp as its group, unless it has its own focus" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    for ([_][]const u8{ "declare global group", "adjust group membership add stars", "adjust stars brightness 100", "draw stellar group" }) |line| try bench.enter(line);
    try bench.player.advance(1);
    const sharp = try widest(&bench);
    try testing.expect(sharp > 0);
    try bench.enter("adjust group focus 0");
    const soft = try widest(&bench);
    try testing.expect(soft > 4 * sharp);
    try bench.enter("adjust stars focus 3");
    try testing.expectEqual(sharp, try widest(&bench));
}
