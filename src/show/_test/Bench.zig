//! A player on an empty library, for tests that give it commands.
const std = @import("std");
const Library = @import("../Library.zig");
const Moment = @import("../../site/Moment.zig");
const Player = @import("../Player.zig");
const Stage = @import("../Stage.zig");

const testing = std.testing;
const Bench = @This();

/// 2026-11-18, 03:00 UT; at the site it is 20:00 on the day before.
pub const evening: Moment = .{ .seconds = 1794970800, .zone = .{ .fixed = -7 * 3600 } };

arena: std.heap.ArenaAllocator,
library: Library,
player: Player,

/// `bench` must not move after this.
pub fn init(bench: *Bench) !void {
    bench.arena = .init(testing.allocator);
    bench.library = .init(testing.allocator, testing.io, "no such folder", "no such folder");
    bench.player = try .init(bench.arena.allocator(), &bench.library, .{ .latitude = 40, .longitude = -105 });
    bench.player.holds = true;
    bench.player.wall = .{ .show = evening };
}

pub fn deinit(bench: *Bench) void {
    bench.library.deinit();
    bench.arena.deinit();
}

pub fn typeLine(bench: *Bench, line: []const u8) !void {
    errdefer std.debug.print("{s}\n", .{line});
    try bench.player.command(line);
}

/// Types the line and returns the last message.
pub fn typeLineReply(bench: *Bench, line: []const u8) ![]const u8 {
    const before = bench.player.messages.items.len;
    try bench.typeLine(line);
    const messages = bench.player.messages.items;
    try testing.expect(messages.len > before);
    return messages[messages.len - 1].text;
}

pub fn expectReply(bench: *Bench, line: []const u8, wanted: []const u8) !void {
    try testing.expectEqualStrings(wanted, try bench.typeLineReply(line));
}

/// Starts a show with a tab before each command that has no time.
pub fn show(bench: *Bench, name: []const u8, text: []const u8) !void {
    try bench.player.playText(name, text);
}

pub fn get(bench: *const Bench, name: []const u8, prop: Stage.Prop) [3]f64 {
    const index = if (name.len == 0) Stage.observer else bench.player.stage.find(name).?;
    return bench.player.stage.bodies.items[index].values.get(prop);
}

pub fn date(bench: *const Bench) f64 {
    return bench.get("", .date)[0];
}

pub fn expectNoNotes(bench: *const Bench) !void {
    for (bench.player.notes.keys()) |note| std.debug.print("{s}\n", .{note});
    try testing.expectEqual(0, bench.player.notes.count());
}
