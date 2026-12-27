//! An off-screen picture for drawing panes, text, and pixels.
const std = @import("std");
const w = @import("win32/constants.zig");
const Box = @import("Box.zig");

const Canvas = @This();

/// 0xRRGGBB.
pub const Color = u32;

pub const Error = error{WindowSystem};

/// A fixed-width font and its cell size.
pub const Font = struct {
    handle: w.Handle,
    width: i32,
    height: i32,

    pub fn deinit(font: Font) void {
        _ = w.DeleteObject(font.handle);
    }
};

context: w.Handle,
bitmap: w.Handle,
previous: w.Handle,
pixels: []u32,
width: u32,
height: u32,
/// The parts drawn last; null if all was drawn.
parts: ?[]const Box = null,

pub fn init(width: u32, height: u32) Error!Canvas {
    const context = w.CreateCompatibleDC(null) orelse return error.WindowSystem;
    errdefer _ = w.DeleteDC(context);
    const info: w.BitmapInfo = .{ .width = @intCast(width), .height = -@as(i32, @intCast(height)) };
    var bits: ?*anyopaque = null;
    const bitmap = w.CreateDIBSection(context, &info, 0, &bits, null, 0) orelse return error.WindowSystem;
    const start: [*]u32 = @ptrCast(@alignCast(bits orelse return error.WindowSystem));
    _ = w.SetBkMode(context, w.transparent);
    return .{
        .context = context,
        .bitmap = bitmap,
        .previous = w.SelectObject(context, bitmap),
        .pixels = start[0 .. @as(usize, width) * height],
        .width = width,
        .height = height,
    };
}

pub fn deinit(canvas: *Canvas) void {
    _ = w.SelectObject(canvas.context, canvas.previous);
    _ = w.DeleteObject(canvas.bitmap);
    _ = w.DeleteDC(canvas.context);
}

/// A font whose lines are `height` pixels tall.
pub fn newFont(canvas: *Canvas, height: i32, bold: bool) Error!Font {
    const handle = w.CreateFontA(@max(height, 6), 0, 0, 0, if (bold) w.font.bold else w.font.normal, 0, 0, 0, 0, 0, 0, w.font.smooth, w.font.fixed_pitch, "Consolas") orelse return error.WindowSystem;
    const before = w.SelectObject(canvas.context, handle);
    defer _ = w.SelectObject(canvas.context, before);
    var size: w.Point = .{};
    if (w.GetTextExtentPoint32A(canvas.context, "M", 1, &size) == 0) return error.WindowSystem;
    return .{ .handle = handle, .width = @max(size.x, 1), .height = @max(size.y, 1) };
}

/// Call before touching `pixels`: the system draws text with a delay.
pub fn sync(_: *Canvas) void {
    _ = w.GdiFlush();
}

pub fn row(canvas: *Canvas, y: u32) []u32 {
    return canvas.pixels[@as(usize, y) * canvas.width ..][0..canvas.width];
}

pub fn fill(canvas: *Canvas, box: Box, color: Color) void {
    canvas.sync();
    const seen = canvas.within(box);
    for (seen.top..seen.bottom) |y| @memset(canvas.row(@intCast(y))[seen.left..seen.right], color);
}

pub fn whole(canvas: *const Canvas) Box {
    return .{ .width = @intCast(canvas.width), .height = @intCast(canvas.height) };
}

/// Copies in a finished picture, four bytes per pixel like the canvas.
/// `box` must be on the canvas.
pub fn put(canvas: *Canvas, box: Box, pixels: []const u8) void {
    canvas.sync();
    const from = std.mem.bytesAsSlice(u32, pixels);
    const wide: usize = @intCast(box.width);
    for (0..@intCast(box.height)) |y| @memcpy(canvas.row(@intCast(@as(usize, @intCast(box.y)) + y))[@intCast(box.x)..][0..wide], from[y * wide ..][0..wide]);
}

/// In pixels; `right` and `bottom` are exclusive.
pub const Part = struct { left: u32, top: u32, right: u32, bottom: u32 };

/// The part of a box on the canvas; zero width or height if none is.
pub fn within(canvas: *const Canvas, box: Box) Part {
    const width: i32 = @intCast(canvas.width);
    const height: i32 = @intCast(canvas.height);
    const left = std.math.clamp(box.x, 0, width);
    const top = std.math.clamp(box.y, 0, height);
    return .{
        .left = @intCast(left),
        .top = @intCast(top),
        .right = @intCast(std.math.clamp(box.right(), left, width)),
        .bottom = @intCast(std.math.clamp(box.bottom(), top, height)),
    };
}

pub fn outline(canvas: *Canvas, box: Box, color: Color) void {
    canvas.fill(.{ .x = box.x, .y = box.y, .width = box.width, .height = 1 }, color);
    canvas.fill(.{ .x = box.x, .y = box.bottom() - 1, .width = box.width, .height = 1 }, color);
    canvas.fill(.{ .x = box.x, .y = box.y, .width = 1, .height = box.height }, color);
    canvas.fill(.{ .x = box.right() - 1, .y = box.y, .width = 1, .height = box.height }, color);
}

/// Draws one line of text, cut off at `clip`.
pub fn text(canvas: *Canvas, face: Font, x: i32, y: i32, clip: Box, color: Color, words: []const u8) void {
    if (words.len == 0) return;
    const before = w.SelectObject(canvas.context, face.handle);
    defer _ = w.SelectObject(canvas.context, before);
    _ = w.SetTextColor(canvas.context, @byteSwap(color) >> 8);
    const rect: w.Rect = .{ .left = clip.x, .top = clip.y, .right = clip.right(), .bottom = clip.bottom() };
    _ = w.ExtTextOutA(canvas.context, x, y, w.text_clipped, &rect, words.ptr, @intCast(@min(words.len, 4096)), null);
}
