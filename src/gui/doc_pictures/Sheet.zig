//! A picture of the documentation while it is made: a part of the window
//! or of a captured window, with room around it for labels. The labels
//! are kept beside the picture, not drawn into it. Places are
//! given as they are in the source, so they come from the boxes of the
//! layout.
const std = @import("std");
const Box = @import("../Box.zig");
const Canvas = @import("../Canvas.zig");
const LabelFont = @import("LabelFont.zig");
const theme = @import("../theme.zig");
const look = @import("../../constants/doc_pictures.zig").label;

const Sheet = @This();

pub const Point = struct { x: i32, y: i32 };

/// Pixels added around the part.
pub const Room = struct { left: i32 = 0, top: i32 = 0, right: i32 = 0, bottom: i32 = 0 };

pub const Side = enum { left, top, right, bottom };

/// A label, and the points that a line leads to from it; all on the sheet.
/// The words must outlive the sheet.
pub const Mark = struct {
    box: Box,
    words: []const u8,
    ends: [most_ends]Point = undefined,
    end_count: usize = 0,
};

const most_marks = 16;
const most_ends = 4;

canvas: Canvas,
/// The part of the source that is shown.
part: Box,
room: Room,
font: LabelFont,
marks: [most_marks]Mark = undefined,
mark_count: usize = 0,

/// Copies `part` of `source`, which must be on it.
pub fn cut(source: *Canvas, part: Box, room: Room) Canvas.Error!Sheet {
    var canvas: Canvas = try .init(@intCast(part.width + room.left + room.right), @intCast(part.height + room.top + room.bottom));
    errdefer canvas.deinit();
    canvas.fill(canvas.whole(), theme.background);
    const font: LabelFont = try .init();
    var sheet: Sheet = .{ .canvas = canvas, .part = part, .room = room, .font = font };
    sheet.paste(source, part, .{ .x = room.left, .y = room.top });
    return sheet;
}

/// Copies `part` of `source` to a place on the sheet with room for it.
pub fn paste(sheet: *Sheet, source: *Canvas, part: Box, at: Point) void {
    source.sync();
    sheet.canvas.sync();
    const wide: usize = @intCast(part.width);
    for (0..@intCast(part.height)) |y| {
        const from = source.row(@intCast(@as(usize, @intCast(part.y)) + y))[@intCast(part.x)..][0..wide];
        @memcpy(sheet.canvas.row(@intCast(@as(usize, @intCast(at.y)) + y))[@intCast(at.x)..][0..wide], from);
    }
}

pub fn deinit(sheet: *Sheet) void {
    sheet.font.deinit();
    sheet.canvas.deinit();
}

/// Where a point of the source is on the sheet.
fn placed(sheet: *const Sheet, at: Point) Point {
    return .{ .x = at.x - sheet.part.x + sheet.room.left, .y = at.y - sheet.part.y + sheet.room.top };
}

pub fn middle(box: Box) Point {
    return .{ .x = box.x + @divTrunc(box.width, 2), .y = box.y + @divTrunc(box.height, 2) };
}

/// The middle of a side of a box.
pub fn edge(box: Box, side: Side) Point {
    const center = middle(box);
    return switch (side) {
        .left => .{ .x = box.x, .y = center.y },
        .top => .{ .x = center.x, .y = box.y },
        .right => .{ .x = box.right() - 1, .y = center.y },
        .bottom => .{ .x = center.x, .y = box.bottom() - 1 },
    };
}

/// A point just outside the middle of a side, for a box too small to
/// carry the dot of a line.
pub fn beside(box: Box, side: Side) Point {
    const on = edge(box, side);
    const out = look.dot_radius;
    return switch (side) {
        .left => .{ .x = on.x - out, .y = on.y },
        .top => .{ .x = on.x, .y = on.y - out },
        .right => .{ .x = on.x + out, .y = on.y },
        .bottom => .{ .x = on.x, .y = on.y + out },
    };
}

fn labelSize(sheet: *const Sheet, words: []const u8) Point {
    return .{ .x = sheet.font.widthOf(words) + 2 * look.pad, .y = sheet.font.height + 2 * look.pad };
}

/// A label with its middle at a point of the source, moved onto the sheet
/// if it would reach over an edge.
pub fn name(sheet: *Sheet, words: []const u8, at: Point) void {
    sheet.leadFrom(words, sheet.placed(at), &.{});
}

/// A label in the room on one side, level with `to` or `slide` pixels
/// further along that side, and a line from it to `to`.
pub fn point(sheet: *Sheet, words: []const u8, side: Side, to: Point, slide: i32) void {
    sheet.pointAll(words, side, &.{to}, slide);
}

/// The same with a line to each of several points; the label is level
/// with the first.
pub fn pointAll(sheet: *Sheet, words: []const u8, side: Side, to: []const Point, slide: i32) void {
    const first = sheet.placed(to[0]);
    const wide: i32 = @intCast(sheet.canvas.width);
    const high: i32 = @intCast(sheet.canvas.height);
    const center: Point = switch (side) {
        .left => .{ .x = @divTrunc(sheet.room.left, 2), .y = first.y + slide },
        .right => .{ .x = wide - @divTrunc(sheet.room.right, 2), .y = first.y + slide },
        .top => .{ .x = first.x + slide, .y = @divTrunc(sheet.room.top, 2) },
        .bottom => .{ .x = first.x + slide, .y = high - @divTrunc(sheet.room.bottom, 2) },
    };
    sheet.leadFrom(words, center, to);
}

/// A label with its middle at a point of the source, and a line from it
/// to each point of `to`.
pub fn lead(sheet: *Sheet, words: []const u8, at: Point, to: []const Point) void {
    sheet.leadFrom(words, sheet.placed(at), to);
}

/// How wide the label of these words is.
pub fn widthOf(sheet: *const Sheet, words: []const u8) i32 {
    return sheet.labelSize(words).x;
}

/// `center` is on the sheet, the points are in the source.
fn leadFrom(sheet: *Sheet, words: []const u8, center: Point, to: []const Point) void {
    // More than there is room for is a mistake of a maker; it is left out.
    if (sheet.mark_count == most_marks) return;
    var mark: Mark = .{ .box = sheet.labelBox(words, center), .words = words };
    for (to[0..@min(to.len, most_ends)]) |target| {
        mark.ends[mark.end_count] = sheet.placed(target);
        mark.end_count += 1;
    }
    sheet.marks[sheet.mark_count] = mark;
    sheet.mark_count += 1;
}

fn labelBox(sheet: *const Sheet, words: []const u8, center: Point) Box {
    const size = sheet.labelSize(words);
    const wide: i32 = @intCast(sheet.canvas.width);
    const high: i32 = @intCast(sheet.canvas.height);
    return .{
        .x = std.math.clamp(center.x - @divTrunc(size.x, 2), 0, @max(0, wide - size.x)),
        .y = std.math.clamp(center.y - @divTrunc(size.y, 2), 0, @max(0, high - size.y)),
        .width = size.x,
        .height = size.y,
    };
}

/// Red, green, and blue of each pixel, without the labels. The caller
/// frees it.
pub fn rgb(sheet: *Sheet, gpa: std.mem.Allocator) error{OutOfMemory}![]u8 {
    sheet.canvas.sync();
    const out = try gpa.alloc(u8, 3 * sheet.canvas.pixels.len);
    for (sheet.canvas.pixels, 0..) |pixel, i| out[3 * i ..][0..3].* = .{ @truncate(pixel >> 16), @truncate(pixel >> 8), @truncate(pixel) };
    return out;
}
