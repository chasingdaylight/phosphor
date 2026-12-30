const std = @import("std");
const compiled_show = @import("../../../constants/compiled_show.zig");
const Compiled = @import("../Compiled.zig");
const Maker = @import("Maker.zig");

const testing = std.testing;

fn sample(arena: std.mem.Allocator) ![]u8 {
    var maker: Maker = try .init(arena);
    try maker.declare(0, "tree");
    try maker.draw(0, 1);
    try maker.brightness(1.5, 1, 60, 4);
    try maker.brightness(5, 1, 0, 0);
    try maker.end(9);
    return maker.finish();
}

test "a compiled show gives timed actions" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const compiled: Compiled = try .parse(arena.allocator(), try sample(arena.allocator()));
    try testing.expect(compiled.complete);
    try testing.expectEqual(5, compiled.cues.len);
    try testing.expectEqualStrings("tree", compiled.cues[0].action.declare.name);
    try testing.expectEqualStrings("tree", compiled.cues[1].action.draw.name);
    try testing.expectEqual(1.5, compiled.cues[2].time);
    try testing.expectEqual(4, compiled.cues[2].until.?);
    try testing.expectEqual(60, compiled.cues[2].action.set.value[0]);
    try testing.expectEqual(null, compiled.cues[3].until);
    try testing.expect(compiled.cues[4].action == .end);
}

test "after a lost byte the records are found again" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const bytes = try sample(arena.allocator());
    // In the draw, the second record.
    const at = compiled_show.file.header_size + 32 + 20;
    const damaged = try std.mem.concat(arena.allocator(), u8, &.{ bytes[0..at], bytes[at + 1 ..] });
    const compiled: Compiled = try .parse(arena.allocator(), damaged);
    try testing.expect(!compiled.complete);
    try testing.expectEqual(4, compiled.cues.len);
    try testing.expectEqual(1, compiled.lost);
}

test "what is no compiled show" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    try testing.expectError(error.TooShort, Compiled.parse(arena.allocator(), ""));
    try testing.expectError(error.WrongMagic, Compiled.parse(arena.allocator(), "0.0 projector beam on\n1.0 end\n and more text"));
}
