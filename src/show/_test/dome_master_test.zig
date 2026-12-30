const std = @import("std");
const sizes = @import("../../constants/dome_master.zig");
const Model = @import("../../model/Model.zig");
const DisplayList = @import("../DisplayList.zig");
const dome_master = @import("../dome_master.zig");

const testing = std.testing;
const Piece = dome_master.Piece;

fn record(kind: Model.Kind, pos: [3]f64) Model.Record {
    return .{ .kind = kind, .point = .{ .pos = pos, .brightness = 1 } };
}

/// The pieces of one line, in the space of the dome. The caller frees them.
fn line(from: [3]f64, to: [3]f64) ![]Piece {
    var records = [_]Model.Record{ record(.move, from), record(.draw, to) };
    const model: Model = .{ .arena = undefined, .records = &records };
    var list: std.ArrayList(Piece) = .empty;
    errdefer list.deinit(testing.allocator);
    try dome_master.ofModel(testing.allocator, &list, &model, .{});
    return list.toOwnedSlice(testing.allocator);
}

fn radius(spot: dome_master.Spot) f64 {
    return @sqrt(spot[0] * spot[0] + spot[1] * spot[1]);
}

/// Each piece begins where the one before ends.
fn expectJoined(pieces: []const Piece) !void {
    for (pieces[1..], pieces[0 .. pieces.len - 1]) |piece, before| try testing.expectEqual(before[1], piece[0]);
}

test "dome master: a line across the zenith" {
    const pieces = try line(.{ -1, 0, 1 }, .{ 1, 0, 1 });
    defer testing.allocator.free(pieces);
    // 90 degrees between the ends.
    try testing.expectEqual(45, pieces.len);
    try expectJoined(pieces);
    const first = pieces[0][0];
    const last = pieces[pieces.len - 1][1];
    try testing.expectApproxEqAbs(0.5, @abs(first[0]), 1e-6);
    try testing.expectApproxEqAbs(-first[0], last[0], 1e-6);
    for (pieces) |piece| for (piece) |spot| try testing.expectApproxEqAbs(0, spot[1], 1e-6);
    // The piece in the middle crosses the zenith.
    const middle = pieces[22];
    try testing.expect(middle[0][0] * middle[1][0] < 0);
    try testing.expect(radius(middle[0]) < 0.03);
}

test "dome master: a line partly below the springline" {
    // From halfway up at the front to as far below.
    const pieces = try line(.{ 0, -1, 1 }, .{ 0, -1, -1 });
    defer testing.allocator.free(pieces);
    try testing.expectEqual(22, pieces.len);
    try expectJoined(pieces);
    try testing.expectApproxEqAbs(0.5, pieces[0][0][1], 1e-6);
    for (pieces) |piece| for (piece) |spot| try testing.expect(radius(spot) <= 1);
    try testing.expect(radius(pieces[pieces.len - 1][1]) > 0.95);
    // All of it below: nothing.
    const none = try line(.{ 1, 0, -1 }, .{ 0, 1, -1 });
    defer testing.allocator.free(none);
    try testing.expectEqual(0, none.len);
}

test "dome master: a long line is cut into pieces" {
    const short = try line(.{ 1, 0, 1 }, .{ 1, 0.01, 1 });
    defer testing.allocator.free(short);
    try testing.expectEqual(1, short.len);
    // 30 degrees.
    const long = try line(.{ 0, 1, 1 }, .{ 0, @tan(std.math.degreesToRadians(15.0)), 1 });
    defer testing.allocator.free(long);
    try testing.expectEqual(15, long.len);
    try expectJoined(long);
    // Nearly from one side of the springline to the other.
    const longest = try line(.{ 1, 0.01, 0.1 }, .{ -1, 0.01, 0.1 });
    defer testing.allocator.free(longest);
    try testing.expectEqual(sizes.most_pieces, longest.len);
}

test "dome master: dots are left out, and a move begins a new line" {
    var records = [_]Model.Record{
        record(.dot, .{ 0, 0, 1 }),
        record(.move, .{ 1, 0, 1 }),
        record(.draw, .{ 1, 0.01, 1 }),
        record(.move, .{ 0, 1, 1 }),
        record(.draw, .{ 0.01, 1, 1 }),
        record(.draw, .{ 0.02, 1, 1 }),
    };
    const model: Model = .{ .arena = undefined, .records = &records };
    var list: std.ArrayList(Piece) = .empty;
    defer list.deinit(testing.allocator);
    try dome_master.ofModel(testing.allocator, &list, &model, .{});
    try testing.expectEqual(3, list.items.len);
    try testing.expect(list.items[0][1][0] != list.items[1][0][0]);
    try testing.expectEqual(list.items[1][1], list.items[2][0]);
}

test "dome master: the dots of a model, without its lines" {
    var records = [_]Model.Record{
        record(.dot, .{ 0, 0, 1 }),
        record(.move, .{ 1, 0, 1 }),
        record(.draw, .{ 1, 0.01, 1 }),
        // Halfway up at the front, and below the springline.
        record(.dot, .{ 0, -1, 1 }),
        record(.dot, .{ 0, -1, -0.5 }),
    };
    const model: Model = .{ .arena = undefined, .records = &records };
    var dots: std.ArrayList(dome_master.Dot) = .empty;
    defer dots.deinit(testing.allocator);
    try dome_master.dotsOfModel(testing.allocator, &dots, &model, .{}, 0);
    try testing.expectEqual(2, dots.items.len);
    try testing.expectApproxEqAbs(0, radius(dots.items[0].at), 1e-9);
    try testing.expectApproxEqAbs(0, dots.items[1].at[0], 1e-9);
    try testing.expectApproxEqAbs(0.5, dots.items[1].at[1], 1e-6);
    // Moved down, two are on the springline; one is where a line begins.
    dots.clearRetainingCapacity();
    try dome_master.dotsOfModel(testing.allocator, &dots, &model, .{ .t = .{ 1, 1, -1 } }, 0);
    try testing.expectEqual(2, dots.items.len);
    try testing.expectApproxEqAbs(1, radius(dots.items[1].at), 1e-6);
    const pieces = try line(.{ 1, 1, 0 }, .{ 1, 1, 1 });
    defer testing.allocator.free(pieces);
    try testing.expectEqual(pieces[0][0], dots.items[0].at);
    try testing.expectApproxEqAbs(1, radius(dots.items[0].at), 1e-6);
}

test "dome master: a dot has the brightness of its model, and dim ones are left out" {
    var records = [_]Model.Record{
        .{ .kind = .dot, .point = .{ .pos = .{ 0, 0, 1 }, .brightness = 0.25 } },
        .{ .kind = .dot, .point = .{ .pos = .{ 0, -1, 1 }, .brightness = 0.5 } },
        .{ .kind = .dot, .point = .{ .pos = .{ 1, 0, 1 }, .brightness = 1 } },
    };
    const model: Model = .{ .arena = undefined, .records = &records };
    var dots: std.ArrayList(dome_master.Dot) = .empty;
    defer dots.deinit(testing.allocator);
    try dome_master.dotsOfModel(testing.allocator, &dots, &model, .{}, 0);
    try testing.expectEqual(3, dots.items.len);
    for (dots.items, records) |dot, from| try testing.expectEqual(from.point.brightness, dot.brightness);
    dots.clearRetainingCapacity();
    try dome_master.dotsOfModel(testing.allocator, &dots, &model, .{}, 0.5);
    try testing.expectEqual(2, dots.items.len);
    try testing.expectEqual(0.5, dots.items[0].brightness);
    try testing.expectApproxEqAbs(0.5, dots.items[0].at[1], 1e-6);
}

test "dome master: each entry of a display list, by its map" {
    var records = [_]Model.Record{ record(.move, .{ -1, 0, 0 }), record(.draw, .{ 1, 0, 0 }) };
    const model: Model = .{ .arena = undefined, .records = &records };
    var shown: DisplayList = .empty;
    defer shown.deinit(testing.allocator);
    // Lifted over the zenith, by its length and by twice as much.
    for ([_]f64{ 1, 2 }) |lift| try shown.entries.append(testing.allocator, .{
        .body = 1,
        .node = 0,
        .model = &model,
        .map = .{ .t = .{ 0, 0, lift } },
        .brightness = 1,
        .focus = 3,
        .passes = 1,
        .u = 0,
        .depth_cue = 0,
    });
    var list: std.ArrayList(Piece) = .empty;
    defer list.deinit(testing.allocator);
    try dome_master.ofList(testing.allocator, &list, &shown);
    try testing.expectEqual(45 + 27, list.items.len);
    try testing.expectApproxEqAbs(0.5, radius(list.items[0][0]), 1e-6);
    try testing.expectApproxEqAbs(std.math.atan(@as(f64, 0.5)) / (std.math.pi / 2.0), radius(list.items[45][0]), 1e-6);
    // The model has no dots.
    var dots: std.ArrayList(dome_master.Dot) = .empty;
    defer dots.deinit(testing.allocator);
    try dome_master.dotsOfList(testing.allocator, &dots, &shown, 0);
    try testing.expectEqual(0, dots.items.len);
}

test "dome master: the dots of each entry of a display list" {
    var records = [_]Model.Record{record(.dot, .{ 0, 0, 0 })};
    const model: Model = .{ .arena = undefined, .records = &records };
    var shown: DisplayList = .empty;
    defer shown.deinit(testing.allocator);
    for ([_][3]f64{ .{ 0, 0, 1 }, .{ 0, -1, 1 }, .{ 0, 0, -1 } }) |place| try shown.entries.append(testing.allocator, .{
        .body = 1,
        .node = 0,
        .model = &model,
        .map = .{ .t = place },
        .brightness = 1,
        .focus = 3,
        .passes = 1,
        .u = 0,
        .depth_cue = 0,
    });
    var dots: std.ArrayList(dome_master.Dot) = .empty;
    defer dots.deinit(testing.allocator);
    try dome_master.dotsOfList(testing.allocator, &dots, &shown, 0);
    try testing.expectEqual(2, dots.items.len);
    try testing.expectApproxEqAbs(0.5, dots.items[1].at[1], 1e-6);
    try testing.expectEqual(1, dots.items[1].brightness);
}
