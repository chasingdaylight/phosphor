//! The window's program without a window, on an empty library.
const std = @import("std");
const App = @import("../App.zig");
const Box = @import("../Box.zig");
const Library = @import("../../show/Library.zig");
const Player = @import("../../show/Player.zig");

const testing = std.testing;
const Bench = @This();

arena: std.heap.ArenaAllocator,
library: Library,
player: Player,
app: App,

/// `bench` must stay where it is. Nothing is drawn yet.
pub fn init(bench: *Bench, width: u32, height: u32) !void {
    bench.arena = .init(testing.allocator);
    bench.library = .init(testing.allocator, testing.io, "no", "");
    bench.player = try .init(bench.arena.allocator(), &bench.library, .{ .latitude = 0, .longitude = 0 });
    bench.app = try .init(testing.allocator, testing.io, &bench.player, .{}, .{}, .{ .io = testing.io });
    try bench.app.resize(width, height, 1);
}

pub fn deinit(bench: *Bench) void {
    bench.app.deinit();
    bench.library.deinit();
    bench.arena.deinit();
}

pub fn click(bench: *Bench, box: Box) !void {
    try bench.app.handle(.{ .down = .{ .x = box.x + 6, .y = box.y + @divTrunc(box.height, 2) } });
    try bench.app.handle(.up);
}
