//! The strokes of a text for `definition characters`. The Digistar font is
//! unknown, but its size and anchor are known: a line starts at the origin
//! and runs along +x with +z up, `show_text.cell_width` meters per character.
const std = @import("std");
const show_text = @import("../constants/show_text.zig");
const physical = @import("../constants/physical.zig");
const letters = @import("../objects/letters.zig");
const Model = @import("../model/Model.zig");

/// The text as a line model, allocated in `arena`. Characters missing from
/// the font are blank.
pub fn model(arena: std.mem.Allocator, text: []const u8) error{OutOfMemory}!Model {
    var records: std.ArrayList(Model.Record) = .empty;
    const unit = show_text.capital / @as(f64, letters.height);
    for (text, 0..) |char, column| {
        const middle = @as(f64, @floatFromInt(column)) + 0.5;
        var points = letters.pointsOf(char);
        while (points.next()) |it| try records.append(arena, .{
            .kind = if (it.begins) .move else .draw,
            .point = .{ .pos = .{ show_text.cell_width * (middle + unit * it.x) / physical.light_year, 0, show_text.cell_width * unit * it.y / physical.light_year }, .brightness = 1 },
        });
    }
    var result: Model = .init(arena);
    result.records = records.items;
    return result;
}
