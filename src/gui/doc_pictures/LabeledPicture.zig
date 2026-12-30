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
const label_constants = @import("../../constants/doc_pictures.zig").label;

const LabeledPicture = @This();

pub const Point = struct { x: i32, y: i32 };

/// Pixels added around the part.
pub const Margins = struct { left: i32 = 0, top: i32 = 0, right: i32 = 0, bottom: i32 = 0 };

pub const Side = enum { left, top, right, bottom };

/// A label, and the points that a line leads to from it; all on the sheet.
/// The words must outlive the sheet.
pub const Label = struct {
    box: Box,
    text: []const u8,
    ends: [max_ends]Point = undefined,
    end_count: usize = 0,
};

const max_labels = 16;
const max_ends = 4;

canvas: Canvas,
/// The part of the source that is shown.
part: Box,
margins: Margins,
font: LabelFont,
labels: [max_labels]Label = undefined,
label_count: usize = 0,

/// Copies `part` of `source`, which must be on it.
pub fn cut(source: *Canvas, part: Box, margins: Margins) Canvas.Error!LabeledPicture {
    var canvas: Canvas = try .init(@intCast(part.width + margins.left + margins.right), @intCast(part.height + margins.top + margins.bottom));
    errdefer canvas.deinit();
    canvas.fill(canvas.bounds(), theme.background);
    const font: LabelFont = try .init();
    var sheet: LabeledPicture = .{ .canvas = canvas, .part = part, .margins = margins, .font = font };
    sheet.paste(source, part, .{ .x = margins.left, .y = margins.top });
    return sheet;
}

/// Copies `part` of `source` to a place on the sheet with room for it.
pub fn paste(sheet: *LabeledPicture, source: *Canvas, part: Box, at: Point) void {
    source.sync();
    sheet.canvas.sync();
    const wide: usize = @intCast(part.width);
    for (0..@intCast(part.height)) |y| {
        const from = source.row(@intCast(@as(usize, @intCast(part.y)) + y))[@intCast(part.x)..][0..wide];
        @memcpy(sheet.canvas.row(@intCast(@as(usize, @intCast(at.y)) + y))[@intCast(at.x)..][0..wide], from);
    }
}

pub fn deinit(sheet: *LabeledPicture) void {
    sheet.font.deinit();
    sheet.canvas.deinit();
}

/// Where a point of the source is on the sheet.
fn toSheet(sheet: *const LabeledPicture, at: Point) Point {
    return .{ .x = at.x - sheet.part.x + sheet.margins.left, .y = at.y - sheet.part.y + sheet.margins.top };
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
pub fn outsideEdge(box: Box, side: Side) Point {
    const on = edge(box, side);
    const out = label_constants.dot_radius;
    return switch (side) {
        .left => .{ .x = on.x - out, .y = on.y },
        .top => .{ .x = on.x, .y = on.y - out },
        .right => .{ .x = on.x + out, .y = on.y },
        .bottom => .{ .x = on.x, .y = on.y + out },
    };
}

fn labelSize(sheet: *const LabeledPicture, text: []const u8) Point {
    return .{ .x = sheet.font.widthOf(text) + 2 * label_constants.pad, .y = sheet.font.height + 2 * label_constants.pad };
}

/// A label with its middle at a point of the source, moved onto the sheet
/// if it would reach over an edge.
pub fn labelAt(sheet: *LabeledPicture, text: []const u8, at: Point) void {
    sheet.addLabel(text, sheet.toSheet(at), &.{});
}

/// A label in the room on one side, level with `to` or `offset` pixels
/// further along that side, and a line from it to `to`.
pub fn labelOnSide(sheet: *LabeledPicture, text: []const u8, side: Side, to: Point, offset: i32) void {
    sheet.labelOnSideAll(text, side, &.{to}, offset);
}

/// The same with a line to each of several points; the label is level
/// with the first.
pub fn labelOnSideAll(sheet: *LabeledPicture, text: []const u8, side: Side, to: []const Point, offset: i32) void {
    const first = sheet.toSheet(to[0]);
    const width: i32 = @intCast(sheet.canvas.width);
    const height: i32 = @intCast(sheet.canvas.height);
    const center: Point = switch (side) {
        .left => .{ .x = @divTrunc(sheet.margins.left, 2), .y = first.y + offset },
        .right => .{ .x = width - @divTrunc(sheet.margins.right, 2), .y = first.y + offset },
        .top => .{ .x = first.x + offset, .y = @divTrunc(sheet.margins.top, 2) },
        .bottom => .{ .x = first.x + offset, .y = height - @divTrunc(sheet.margins.bottom, 2) },
    };
    sheet.addLabel(text, center, to);
}

/// A label with its middle at a point of the source, and a line from it
/// to each point of `to`.
pub fn labelWithLines(sheet: *LabeledPicture, text: []const u8, at: Point, to: []const Point) void {
    sheet.addLabel(text, sheet.toSheet(at), to);
}

/// How wide the label of these words is.
pub fn widthOf(sheet: *const LabeledPicture, text: []const u8) i32 {
    return sheet.labelSize(text).x;
}

/// `center` is on the sheet, the points are in the source.
fn addLabel(sheet: *LabeledPicture, text: []const u8, center: Point, to: []const Point) void {
    // More than there is room for is a mistake of a maker; it is left out.
    if (sheet.label_count == max_labels) return;
    var mark: Label = .{ .box = sheet.labelBox(text, center), .text = text };
    for (to[0..@min(to.len, max_ends)]) |target| {
        mark.ends[mark.end_count] = sheet.toSheet(target);
        mark.end_count += 1;
    }
    sheet.labels[sheet.label_count] = mark;
    sheet.label_count += 1;
}

fn labelBox(sheet: *const LabeledPicture, text: []const u8, center: Point) Box {
    const size = sheet.labelSize(text);
    const width: i32 = @intCast(sheet.canvas.width);
    const height: i32 = @intCast(sheet.canvas.height);
    return .{
        .x = std.math.clamp(center.x - @divTrunc(size.x, 2), 0, @max(0, width - size.x)),
        .y = std.math.clamp(center.y - @divTrunc(size.y, 2), 0, @max(0, height - size.y)),
        .width = size.x,
        .height = size.y,
    };
}

/// Red, green, and blue of each pixel, without the labels. The caller
/// frees it.
pub fn rgb(sheet: *LabeledPicture, gpa: std.mem.Allocator) error{OutOfMemory}![]u8 {
    sheet.canvas.sync();
    const out = try gpa.alloc(u8, 3 * sheet.canvas.pixels.len);
    for (sheet.canvas.pixels, 0..) |pixel, i| out[3 * i ..][0..3].* = .{ @truncate(pixel >> 16), @truncate(pixel >> 8), @truncate(pixel) };
    return out;
}
