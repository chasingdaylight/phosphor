//! Finds which commands of two lists belong together.
const std = @import("std");

// cspell:ignore abcyde abxcde

/// The table for lists that differ in the middle is kept below this size;
/// longer ones are gone through once.
const most_cells = 1 << 22;
const look_ahead = 200;

/// For each item of the first list its partner in the second, in rising
/// order. `context.same(i, k)` compares two of them.
pub fn pairs(arena: std.mem.Allocator, first: usize, second: usize, context: anytype) error{OutOfMemory}![]?u32 {
    const partner = try arena.alloc(?u32, first);
    @memset(partner, null);
    const least = @min(first, second);
    var head: usize = 0;
    while (head < least and context.same(head, head)) : (head += 1) partner[head] = @intCast(head);
    var tail: usize = 0;
    while (tail < least - head and context.same(first - 1 - tail, second - 1 - tail)) : (tail += 1) {
        partner[first - 1 - tail] = @intCast(second - 1 - tail);
    }
    const rows = first - head - tail;
    const columns = second - head - tail;
    if (rows == 0 or columns == 0) return partner;
    if ((rows + 1) * (columns + 1) <= most_cells) {
        try longest(arena, partner, head, rows, columns, context);
    } else forward(partner, head, rows, columns, context);
    return partner;
}

/// The longest common part.
fn longest(arena: std.mem.Allocator, partner: []?u32, head: usize, rows: usize, columns: usize, context: anytype) error{OutOfMemory}!void {
    const wide = columns + 1;
    const table = try arena.alloc(u32, (rows + 1) * wide);
    defer arena.free(table);
    const equal = try arena.alloc(bool, rows * columns);
    defer arena.free(equal);
    @memset(table[rows * wide ..], 0);
    var i = rows;
    while (i > 0) {
        i -= 1;
        table[i * wide + columns] = 0;
        var k = columns;
        while (k > 0) {
            k -= 1;
            const met = context.same(head + i, head + k);
            equal[i * columns + k] = met;
            table[i * wide + k] = if (met) 1 + table[(i + 1) * wide + k + 1] else @max(table[(i + 1) * wide + k], table[i * wide + k + 1]);
        }
    }
    i = 0;
    var k: usize = 0;
    while (i < rows and k < columns) {
        if (equal[i * columns + k]) {
            partner[head + i] = @intCast(head + k);
            i += 1;
            k += 1;
        } else if (table[(i + 1) * wide + k] >= table[i * wide + k + 1]) i += 1 else k += 1;
    }
}

fn forward(partner: []?u32, head: usize, rows: usize, columns: usize, context: anytype) void {
    var next: usize = 0;
    for (0..rows) |i| {
        for (next..@min(columns, next + look_ahead)) |k| {
            if (!context.same(head + i, head + k)) continue;
            partner[head + i] = @intCast(head + k);
            next = k + 1;
            break;
        }
    }
}

test pairs {
    const Letters = struct {
        a: []const u8,
        b: []const u8,

        pub fn same(letters: @This(), i: usize, k: usize) bool {
            return letters.a[i] == letters.b[k];
        }
    };
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    const letters: Letters = .{ .a = "abxcde", .b = "abcyde" };
    try std.testing.expectEqualSlices(?u32, &.{ 0, 1, null, 2, 4, 5 }, try pairs(arena.allocator(), 6, 6, letters));
}
