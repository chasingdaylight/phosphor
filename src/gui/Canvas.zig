//! An off-screen picture for drawing panes, text, and pixels.
const std = @import("std");
const w = @import("win32").everything;
const extra = @import("win32/extra.zig");
const font_files = @import("win32/fonts.zig");
const Box = @import("Box.zig");
const tree_lines = @import("tree_lines.zig");

const Canvas = @This();

/// 0xRRGGBB.
pub const Color = u32;

pub const Error = error{WindowSystem};

/// A fixed-width font and its cell size.
pub const Font = struct {
    handle: ?w.HFONT,
    width: i32,
    height: i32,

    pub fn deinit(font: Font) void {
        _ = w.DeleteObject(font.handle);
    }
};

context: w.CreatedHDC,
bitmap: ?w.HBITMAP,
previous: ?w.HGDIOBJ,
pixels: []u32,
width: u32,
height: u32,
/// The parts drawn last; null if all was drawn.
updated_boxes: ?[]const Box = null,

pub fn init(width: u32, height: u32) Error!Canvas {
    const context = w.CreateCompatibleDC(null);
    errdefer _ = w.DeleteDC(context);
    var info = std.mem.zeroes(w.BITMAPINFO);
    info.bmiHeader.biSize = @sizeOf(w.BITMAPINFOHEADER);
    info.bmiHeader.biWidth = @intCast(width);
    // Negative: the first row is the top one.
    info.bmiHeader.biHeight = -@as(i32, @intCast(height));
    info.bmiHeader.biPlanes = 1;
    info.bmiHeader.biBitCount = 32;
    var bits: ?*anyopaque = null;
    const bitmap = w.CreateDIBSection(context, &info, w.DIB_RGB_COLORS, &bits, null, 0) orelse return error.WindowSystem;
    const start: [*]u32 = @ptrCast(@alignCast(bits orelse return error.WindowSystem));
    // Fails without a context too.
    const previous = w.SelectObject(context, bitmap) orelse return error.WindowSystem;
    _ = w.SetBkMode(context, w.TRANSPARENT);
    return .{
        .context = context,
        .bitmap = bitmap,
        .previous = previous,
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
    return canvas.createFont(height, if (bold) w.FW_BOLD else w.FW_NORMAL, false);
}

/// The same in italic.
pub fn newItalicFont(canvas: *Canvas, height: i32) Error!Font {
    return canvas.createFont(height, w.FW_NORMAL, true);
}

fn createFont(canvas: *Canvas, height: i32, weight: w.FONT_WEIGHT, italic: bool) Error!Font {
    font_files.load();
    const handle = w.CreateFontA(@max(height, 6), 0, 0, 0, @intCast(@backingInt(weight)), @intFromBool(italic), 0, 0, 0, 0, 0, @backingInt(w.CLEARTYPE_QUALITY), @backingInt(w.FIXED_PITCH), font_files.mono) orelse return error.WindowSystem;
    const previous_font = w.SelectObject(canvas.context, handle);
    defer _ = w.SelectObject(canvas.context, previous_font);
    var size: w.SIZE = std.mem.zeroes(w.SIZE);
    if (w.GetTextExtentPoint32A(canvas.context, "M", 1, &size) == 0) return error.WindowSystem;
    return .{ .handle = handle, .width = @max(size.cx, 1), .height = @max(size.cy, 1) };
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
    const visible = canvas.clipToCanvas(box);
    for (visible.top..visible.bottom) |y| @memset(canvas.row(@intCast(y))[visible.left..visible.right], color);
}

pub fn bounds(canvas: *const Canvas) Box {
    return .{ .width = @intCast(canvas.width), .height = @intCast(canvas.height) };
}

/// Copies in a finished picture, four bytes per pixel like the canvas.
/// `box` must be on the canvas.
pub fn put(canvas: *Canvas, box: Box, pixels: []const u8) void {
    canvas.sync();
    const from = std.mem.bytesAsSlice(u32, pixels);
    const row_width: usize = @intCast(box.width);
    for (0..@intCast(box.height)) |y| @memcpy(canvas.row(@intCast(@as(usize, @intCast(box.y)) + y))[@intCast(box.x)..][0..row_width], from[y * row_width ..][0..row_width]);
}

/// In pixels; `right` and `bottom` are exclusive.
pub const PixelRect = struct { left: u32, top: u32, right: u32, bottom: u32 };

/// The part of a box on the canvas; zero width or height if none is.
pub fn clipToCanvas(canvas: *const Canvas, box: Box) PixelRect {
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
pub fn text(canvas: *Canvas, font: Font, x: i32, y: i32, clip: Box, color: Color, string: []const u8) void {
    if (string.len == 0) return;
    const previous_font = w.SelectObject(canvas.context, font.handle);
    defer _ = w.SelectObject(canvas.context, previous_font);
    _ = w.SetTextColor(canvas.context, extra.colorOf(color));
    const rect: w.RECT = .{ .left = clip.x, .top = clip.y, .right = clip.right(), .bottom = clip.bottom() };
    const limited = string[0..@min(string.len, 4096)];
    var from: usize = 0;
    // The lines of a tree are drawn, not written.
    for (limited, 0..) |char, i| {
        if (!tree_lines.has(char)) continue;
        canvas.write(x, y, &rect, font, limited[from..i], from);
        from = i + 1;
        const cell: Box = .{ .x = x + @as(i32, @intCast(i)) * font.width, .y = y, .width = font.width, .height = font.height };
        for (tree_lines.bars(char, cell)) |bar| canvas.fill(bar.intersect(clip), color);
    }
    canvas.write(x, y, &rect, font, limited[from..], from);
}

fn write(canvas: *Canvas, x: i32, y: i32, rect: *const w.RECT, font: Font, string: []const u8, column: usize) void {
    if (string.len == 0) return;
    _ = w.ExtTextOutA(canvas.context, x + @as(i32, @intCast(column)) * font.width, y, w.ETO_CLIPPED, rect, @ptrCast(string.ptr), @intCast(string.len), null);
}
