const std = @import("std");
const testing = std.testing;
const gallery = @import("../gallery.zig");

test "gallery page: the data gives a whole page" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const page = try gallery.page(arena.allocator());
    try testing.expect(std.mem.startsWith(u8, page, "<!DOCTYPE html>"));
    try testing.expect(std.mem.endsWith(u8, std.mem.trimEnd(u8, page, "\n"), "</html>"));
}
