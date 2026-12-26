//! The settings of the theater: a line each, with a button to lower
//! and one to raise it.
const std = @import("std");
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const theme = @import("theme.zig");
const Settings = @import("../theater/Theater.zig").Settings;
const seating = @import("../theater/seating.zig");

const RoomPane = @This();

const Item = enum { diameter, tilt, rim, field, light, beam, brightness, seats };
const items = std.enums.values(Item);

box: Box,
font: Canvas.Font,
gap: i32,

fn row(pane: *const RoomPane, index: usize) Box {
    const inner = pane.box.inset(pane.gap);
    return .{
        .x = inner.x,
        .y = inner.y + @as(i32, @intCast(index + 1)) * (pane.font.height + 2),
        .width = inner.width,
        .height = pane.font.height,
    };
}

fn sign(pane: *const RoomPane, line: Box, raise: bool) Box {
    const wide = 3 * pane.font.width;
    return .{ .x = line.right() - (if (raise) wide else 2 * wide + 4), .y = line.y, .width = wide, .height = line.height };
}

fn visible(pane: *const RoomPane, line: Box) bool {
    return line.bottom() <= pane.box.bottom();
}

pub const Change = struct { item: usize, by: f64 };

/// What a click there asks for.
pub fn at(pane: *const RoomPane, x: i32, y: i32) ?Change {
    for (0..items.len) |index| {
        const line = pane.row(index);
        if (!pane.visible(line)) continue;
        if (pane.sign(line, false).holds(x, y)) return .{ .item = index, .by = -1 };
        if (pane.sign(line, true).holds(x, y)) return .{ .item = index, .by = 1 };
    }
    return null;
}

/// The wheel changes the line it is over.
pub fn wheel(pane: *const RoomPane, x: i32, y: i32, by: i32) ?Change {
    for (0..items.len) |index| {
        const line = pane.row(index);
        if (pane.visible(line) and line.holds(x, y)) return .{ .item = index, .by = if (by > 0) 1 else -1 };
    }
    return null;
}

pub fn apply(settings: Settings, change: Change) Settings {
    var made = settings;
    switch (items[change.item]) {
        .diameter => made.diameter += change.by,
        .tilt => made.tilt += change.by * 5,
        .rim => made.rim += change.by * 0.2,
        .field => made.field += change.by * 5,
        .light => made.light += change.by * 10,
        .beam => made.beam += change.by * 10,
        .brightness => made.brightness += change.by * 10,
        .seats => {
            const plans = std.enums.values(seating.Plan);
            const from: i32 = @backingInt(settings.seats);
            made.seats = plans[@intCast(@mod(from + @as(i32, if (change.by > 0) 1 else -1), @as(i32, @intCast(plans.len))))];
        },
    }
    return made;
}

pub fn draw(pane: *const RoomPane, canvas: *Canvas, settings: Settings) void {
    canvas.fill(pane.box, theme.panel);
    const inner = pane.box.inset(pane.gap);
    canvas.text(pane.font, inner.x, inner.y, pane.box, theme.faint, "THEATER");
    for (items, 0..) |item, index| {
        const line = pane.row(index);
        if (!pane.visible(line)) break;
        var buffer: [48]u8 = undefined;
        const words = switch (item) {
            .diameter => std.mem.print(&buffer, "dome       {d:.0} m", .{settings.diameter}),
            .tilt => std.mem.print(&buffer, "tilt       {d:.0} deg", .{settings.tilt}),
            .rim => std.mem.print(&buffer, "rim at     {d:.1} m", .{settings.rim}),
            .field => std.mem.print(&buffer, "field      {d:.0} deg", .{settings.field}),
            .light => std.mem.print(&buffer, "light      {d:.0} %", .{settings.light}),
            .beam => std.mem.print(&buffer, "beam width {d:.0} %", .{settings.beam}),
            .brightness => std.mem.print(&buffer, "brightness {d:.0} %", .{settings.brightness}),
            .seats => std.mem.print(&buffer, "seats      {t}", .{settings.seats}),
        } catch "";
        canvas.text(pane.font, line.x, line.y, line, theme.text, words);
        for ([_]bool{ false, true }) |raise| {
            const button = pane.sign(line, raise);
            canvas.fill(button, theme.edge);
            canvas.text(pane.font, button.x + pane.font.width, button.y, button, theme.phosphor, if (raise) "+" else "-");
        }
    }
}
