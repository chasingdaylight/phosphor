const std = @import("std");
const gui = @import("../gui.zig");

const testing = std.testing;

test "window options" {
    var state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer state.deinit();
    const arena = state.allocator();
    const options = try gui.parse(arena, &.{ "main.sfa", "--site", "30", "-95", "--shot", "a.png", "--at", "2", "--exposure", "0.5", "--theater", "20", "10", "3.5", "--beam", "9000" });
    try testing.expectEqualStrings("main.sfa", options.show.?);
    try testing.expectEqualStrings("-95", options.given.get(.longitude).?);
    try testing.expectEqual(@as(f64, 2), options.shot.?.at);
    try testing.expectEqualStrings("50", options.given.get(.beam_brightness).?);
    try testing.expectEqualStrings("3.5", options.given.get(.theater_rim).?);
    try testing.expectEqualStrings("500", options.given.get(.beam_width).?);
    try testing.expect(options.given.get(.theater_light) == null);
    try testing.expectError(error.UnknownOption, gui.parse(arena, &.{"--rot"}));
    try testing.expect(!gui.isWindowCommand(&.{ "play", "x" }));
}
