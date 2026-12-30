const std = @import("std");
const Download = @import("../Download.zig");

const testing = std.testing;

test "download: a page that is no catalog is not kept" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const file = try arena.allocator().print(".zig-cache/tmp/{s}/hyg.csv", .{&tmp.sub_path});
    const download: Download = .{ .gpa = testing.allocator, .io = testing.io, .source = .hyg, .file = file };
    try testing.expectError(error.NotThisCatalog, download.saveIfValid("<html>404</html>"));
    try testing.expectError(error.FileNotFound, tmp.dir.access(testing.io, "hyg.csv", .{}));
}

test "download: without a mirror it fails, and can be stopped" {
    var download: Download = .{ .gpa = testing.allocator, .io = testing.io };
    try download.start(.sao, &.{ "", "http://" }, "nothing");
    while (download.state.load(.acquire) == .running) try testing.io.sleep(.fromMilliseconds(1), .awake);
    try testing.expectEqual(.failed, download.state.load(.acquire));
    download.stop();
    try testing.expectEqual(.idle, download.state.load(.acquire));
}
