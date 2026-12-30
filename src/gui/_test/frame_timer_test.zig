const std = @import("std");
const testing = std.testing;
const FrameTimer = @import("../FrameTimer.zig");

test "stall: only a slow frame is reported, with its slowest part" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var stall: FrameTimer = .begin(testing.io, std.Io.Clock.awake.now(testing.io));
    stall.endPart(.show);
    try testing.expectEqual(null, try stall.report(arena.allocator()));
    stall.spent.set(.drawing, 0.25);
    stall.spent.set(.showing, 12.05);
    try testing.expectEqualStrings("The window stood still for 12.3 s, 12.1 s of it showing the panes.", (try stall.report(arena.allocator())).?);
}
