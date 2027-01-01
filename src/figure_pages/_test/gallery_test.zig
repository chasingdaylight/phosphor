const std = @import("std");
const testing = std.testing;
const source_root = @import("test_options").source_root;
const gallery = @import("../gallery.zig");

const checked_in = "docs/constellations.html";
const max_size = 16 << 20;

test "gallery page: the checked-in page is what the data gives now" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var root = try std.Io.Dir.cwd().openDir(testing.io, source_root, .{});
    defer root.close(testing.io);
    const kept = try root.readFileAlloc(testing.io, checked_in, arena.allocator(), .limited(max_size));
    // Whatever its line ends are.
    const plain = try std.mem.replaceOwned(u8, arena.allocator(), kept, "\r", "");
    const page = try gallery.page(arena.allocator());
    if (std.mem.eql(u8, plain, page)) return;
    const at = std.mem.findDiff(u8, plain, page).?;
    var line: usize = 1;
    for (page[0..@min(at, page.len)]) |byte| line += @intFromBool(byte == '\n');
    std.debug.print("{s} is stale from line {d}; run: zig build constellations\n", .{ checked_in, line });
    return error.TestExpectedEqual;
}
