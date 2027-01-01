//! Draws an SVG file with Direct2D, which reads such files since Windows 10
//! version 1703, and hands the picture on as a PNG file.
const std = @import("std");
const w = @import("win32").everything;
const help_pictures_constants = @import("../constants/help_pictures.zig");
const png = @import("../render/png.zig");
const picture_rtf = @import("picture_rtf.zig");

const L = std.unicode.utf8ToUtf16LeStringLiteral;

fn release(object: anytype) void {
    _ = object.IUnknown.Release();
}

/// Colors as 0xRRGGBB: what is behind the picture, and what `currentColor`
/// means in a file that does not say.
pub const Colors = struct { background: u32, text: u32 };

/// The file as a PNG file, at the size that `picture_rtf.recreate` gives it in
/// `max_width` pixels across. Null if the system cannot read it.
pub fn draw(arena: std.mem.Allocator, file: []const u8, max_width: u32, per_inch: u32, colors: Colors) error{OutOfMemory}!?[]const u8 {
    var object: *anyopaque = undefined;
    if (w.D2D1CreateFactory(w.D2D1_FACTORY_TYPE_SINGLE_THREADED, w.IID_ID2D1Factory, null, &object).failed) return null;
    const factory: *w.ID2D1Factory = @ptrCast(@alignCast(object));
    defer release(factory);
    // In memory, with one unit of the file on one pixel.
    const properties: w.D2D1_RENDER_TARGET_PROPERTIES = .{
        .type = .SOFTWARE,
        .pixelFormat = .{ .format = .B8G8R8A8_UNORM, .alphaMode = .IGNORE },
        .dpiX = help_pictures_constants.plain_pixels_per_inch,
        .dpiY = help_pictures_constants.plain_pixels_per_inch,
        .usage = .{},
        .minLevel = .DEFAULT,
    };
    var target: *w.ID2D1DCRenderTarget = undefined;
    if (factory.CreateDCRenderTarget(&properties, &target).failed) return null;
    defer release(target);
    if (target.IUnknown.QueryInterface(w.IID_ID2D1DeviceContext5, &object).failed) return null;
    const context: *w.ID2D1DeviceContext5 = @ptrCast(@alignCast(object));
    defer release(context);

    const stream = w.SHCreateMemStream(@ptrCast(file.ptr), @intCast(file.len)) orelse return null;
    defer release(stream);
    var document: *w.ID2D1SvgDocument = undefined;
    if (context.CreateSvgDocument(stream, .{ .width = 1, .height = 1 }, &document).failed) return null;
    defer release(document);
    var root_element: ?*w.ID2D1SvgElement = null;
    document.GetRoot(&root_element);
    const root = root_element orelse return null;
    defer release(root);
    if (root.IsAttributeSpecified(L("color"), null) == 0) {
        const text = colorOf(colors.text);
        _ = root.SetAttributeValuePod(L("color"), .COLOR, &text, @sizeOf(w.D2D_COLOR_F));
    }

    // The view box fills whatever size is asked for; a file without one is
    // scaled from the size that it names.
    var box: w.D2D1_SVG_VIEWBOX = undefined;
    const has_view_box = !root.GetAttributeValuePod(L("viewBox"), .VIEWBOX, &box, @sizeOf(w.D2D1_SVG_VIEWBOX)).failed and box.width >= 1 and box.height >= 1;
    const natural: [2]f32 = if (has_view_box) .{ box.width, box.height } else .{ lengthOf(root, L("width")) orelse return null, lengthOf(root, L("height")) orelse return null };
    const scale = @as(f32, @floatFromInt(per_inch)) / help_pictures_constants.plain_pixels_per_inch;
    const size = picture_rtf.fit(.{ pixelsOf(natural[0] * scale), pixelsOf(natural[1] * scale) }, max_width, per_inch);
    const width: f32 = @floatFromInt(size[0]);
    const height: f32 = @floatFromInt(size[1]);
    if (has_view_box) {
        _ = root.RemoveAttribute(L("width"));
        _ = root.RemoveAttribute(L("height"));
        if (document.SetViewportSize(.{ .width = width, .height = height }).failed) return null;
    } else {
        if (document.SetViewportSize(.{ .width = natural[0], .height = natural[1] }).failed) return null;
        const fitted: w.D2D_MATRIX_3X2_F = .{ .Anonymous = .{ .Anonymous1 = .{ .m11 = width / natural[0], .m12 = 0, .m21 = 0, .m22 = height / natural[1], .dx = 0, .dy = 0 } } };
        context.ID2D1RenderTarget.SetTransform(&fitted);
    }

    const memory = w.CreateCompatibleDC(null);
    defer _ = w.DeleteDC(memory);
    var layout = std.mem.zeroes(w.BITMAPINFO);
    // A negative height: the first row is the top one.
    layout.bmiHeader = .{ .biSize = @sizeOf(w.BITMAPINFOHEADER), .biWidth = @intCast(size[0]), .biHeight = -@as(i32, @intCast(size[1])), .biPlanes = 1, .biBitCount = 32, .biCompression = w.BI_RGB, .biSizeImage = 0, .biXPelsPerMeter = 0, .biYPelsPerMeter = 0, .biClrUsed = 0, .biClrImportant = 0 };
    var bits: ?*anyopaque = null;
    const bitmap = w.CreateDIBSection(memory, &layout, w.DIB_RGB_COLORS, &bits, null, 0) orelse return null;
    defer _ = w.DeleteObject(bitmap);
    const previous_bitmap = w.SelectObject(memory, bitmap);
    defer _ = w.SelectObject(memory, previous_bitmap);
    const rect: w.RECT = .{ .left = 0, .top = 0, .right = @intCast(size[0]), .bottom = @intCast(size[1]) };
    if (target.BindDC(memory, &rect).failed) return null;
    const background = colorOf(colors.background);
    context.ID2D1RenderTarget.BeginDraw();
    context.ID2D1RenderTarget.Clear(&background);
    context.DrawSvgDocument(document);
    if (context.ID2D1RenderTarget.EndDraw(null, null).failed) return null;
    _ = w.GdiFlush();

    const rows: Rows = .{ .pixels = @as([*]const u8, @ptrCast(bits orelse return null))[0 .. @as(usize, size[0]) * size[1] * 4], .width = size[0] };
    var out: std.Io.Writer.Allocating = .init(arena);
    png.encode(arena, &out.writer, size[0], size[1], rows) catch return error.OutOfMemory;
    return out.written();
}

/// A length of the root in plain units, not one that depends on what is
/// around it.
fn lengthOf(root: *w.ID2D1SvgElement, name: [*:0]const u16) ?f32 {
    var length: w.D2D1_SVG_LENGTH = undefined;
    if (root.GetAttributeValuePod(name, .LENGTH, &length, @sizeOf(w.D2D1_SVG_LENGTH)).failed) return null;
    return if (length.units == .NUMBER and length.value >= 1) length.value else null;
}

fn pixelsOf(length: f32) u32 {
    return @intFromFloat(@round(std.math.clamp(length, 1, help_pictures_constants.max_svg_pixels)));
}

fn colorOf(rgb: u32) w.D2D_COLOR_F {
    return .{ .r = partOf(rgb, 16), .g = partOf(rgb, 8), .b = partOf(rgb, 0), .a = 1 };
}

fn partOf(rgb: u32, shift: u5) f32 {
    return @as(f32, @floatFromInt((rgb >> shift) & 0xff)) / 255;
}

/// The rows of a picture whose pixels are blue, green, red, and one unused
/// byte, for `png.encode`.
const Rows = struct {
    pixels: []const u8,
    width: usize,

    pub fn row(rows: Rows, y: u32, rgb: []u8) void {
        const from = rows.pixels[y * rows.width * 4 ..][0 .. rows.width * 4];
        for (0..rows.width) |x| rgb[x * 3 ..][0..3].* = .{ from[x * 4 + 2], from[x * 4 + 1], from[x * 4] };
    }
};
