const std = @import("std");
const lettering = @import("../lettering.zig");
const projector_mark = @import("../../constants/projector_mark.zig");
const size = projector_mark.picture;

const testing = std.testing;

test "lettering: strokes are full, and the edges of the picture are blank" {
    const covered = try testing.allocator.create([lettering.pixels]u8);
    defer testing.allocator.destroy(covered);
    lettering.draw(covered);
    // The last letter is an upright line in the middle, between two level ones.
    const letters = projector_mark.letters.product;
    const letter = letters[letters.len - 1];
    const x = (letter.least[0] + letter.most[0]) / 2 * size.per_side;
    const y = (letter.least[1] + letter.most[1]) / 2 * size.per_side;
    const row = @as(usize, @intFromFloat(y)) * size.columns;
    try testing.expectEqual(255, covered[row + @as(usize, @intFromFloat(x))]);
    // Left of it, before the letter.
    try testing.expectEqual(0, covered[row + @as(usize, @intFromFloat(letter.least[0] * size.per_side)) - 2]);
    // The shaders take the edge for all that is outside.
    for (0..size.columns) |column| {
        try testing.expectEqual(0, covered[column]);
        try testing.expectEqual(0, covered[(size.rows - 1) * size.columns + column]);
    }
    for (0..size.rows) |at| {
        try testing.expectEqual(0, covered[at * size.columns]);
        try testing.expectEqual(0, covered[at * size.columns + size.columns - 1]);
    }
}
