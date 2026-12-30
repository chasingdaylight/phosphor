const std = @import("std");
const compiled_model = @import("../../constants/compiled_model.zig");
const physical = @import("../../constants/physical.zig");
const join = @import("../join.zig").join;
const file_pairs = @import("../../file_pairs.zig");
const Model = @import("../Model.zig");

const testing = std.testing;

const text =
    \\set coordsys LEFT
    \\P 1.5 2 3 1
    \\L 4 5 -6 0.5
    \\L 7 8 9 0.25
    \\
;

/// The same, compiled.
fn sample(arena: std.mem.Allocator) ![]u8 {
    const header = 160;
    const bytes = try arena.alloc(u8, header + 3 * 20);
    @memset(bytes, 0);
    for ([_][2]u32{ .{ 0, 1 }, .{ 4, compiled_model.magic.model }, .{ 9, 3 }, .{ 32, header }, .{ 33, header }, .{ 34, header }, .{ 35, header }, .{ 36, header } }) |word| {
        std.mem.writeInt(u32, bytes[4 * word[0] ..][0..4], word[1], .big);
    }
    for ([_][5]f32{ .{ 3, 1.5, 2, 3, 1 }, .{ 2, 4, 5, -6, 0.5 }, .{ 2, 7, 8, 9, 0.25 } }, 0..) |record, i| for (record, 0..) |value, k| {
        const word: u32 = if (k == 0) @trunc(value) else @bitCast(value);
        std.mem.writeInt(u32, bytes[header + 20 * i + 4 * k ..][0..4], word, .big);
    };
    return bytes;
}

const Case = struct {
    name: []const u8,
    find: []const u8 = "",
    replace: []const u8 = "",
    message: ?[]const u8 = null,
    /// In meters, of the first two points and the last.
    x: [3]f64 = .{ 1.5, 4, 7 },
    edited: bool = false,
};

fn expect(arena: std.mem.Allocator, case: Case, text_bytes: ?[]const u8, bytes: ?[]const u8) !void {
    errdefer std.debug.print("{s}\n", .{case.name});
    const joined = try join(testing.allocator, arena, "ship", text_bytes, bytes, case.edited);
    var model = joined.model.?;
    defer model.deinit();
    if (case.message) |message| try testing.expectEqualStrings(message, joined.message orelse "nothing") else try testing.expectEqual(null, joined.message);
    const records = model.records;
    for (case.x, [_]Model.Record{ records[0], records[1], records[records.len - 1] }) |x, record| {
        try testing.expectApproxEqRel(x, record.point.pos[0] * physical.light_year, 1e-6);
    }
}

const damaged = "ship.vl is damaged; the text is used";

test "a text beside its compiled file" {
    var state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer state.deinit();
    const arena = state.allocator();
    const repaired_message = "ship: a damaged number in the text is taken from ship.vl";
    const unreadable_message = "ship: the text cannot be read whole; ship.vl is used";
    const cases = [_]Case{
        .{ .name = "the same" },
        .{ .name = "edited later", .find = "7 8 9", .replace = "7.5 8 9", .message = "ship: the compiled file differs; the text is used", .x = .{ 1.5, 4, 7.5 } },
        .{ .name = "a digit lost a bit", .find = "7 8 9", .replace = "3 8 9", .message = repaired_message },
        .{ .name = "a line cannot be read", .find = "4 5", .replace = "* 5", .message = unreadable_message },
        .{ .name = "a line cannot be read, edited", .find = "4 5", .replace = "* 5", .edited = true, .x = .{ 1.5, 7, 7 } },
        .{ .name = "rubbish that was passed over", .find = "L 7", .replace = "1 2\nL 7" },
        .{ .name = "cut off", .find = " 9 0.25\n", .replace = "", .message = unreadable_message },
        .{ .name = "no coordinates", .find = "set coordsys LEFT\n", .replace = "" },
    };
    for (cases) |case| {
        const text_bytes = if (case.find.len == 0) text else try std.mem.replaceOwned(u8, arena, text, case.find, case.replace);
        try expect(arena, case, text_bytes, try sample(arena));
    }
}

test "a damaged compiled model" {
    var state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer state.deinit();
    const arena = state.allocator();
    const bytes = try sample(arena);
    try expect(arena, .{ .name = "cut off", .message = damaged }, text, bytes[0 .. bytes.len - 4]);
    try expect(arena, .{ .name = "alone" }, null, bytes);
    // The brightness of the last point.
    bytes[bytes.len - 4] &= ~@as(u8, file_pairs.lost_bit);
    try expect(arena, .{ .name = "a bit lost", .message = damaged }, text, bytes);
    const joined = try join(testing.allocator, arena, "ship", null, "", false);
    try testing.expectEqual(null, joined.model);
    try testing.expectEqualStrings("ship.vl is damaged, and there is no text", joined.message.?);
}
