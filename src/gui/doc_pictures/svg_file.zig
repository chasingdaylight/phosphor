//! A picture of the documentation with labels, as an SVG file: the picture
//! itself is a PNG file inside it, and the labels are drawn over it as
//! shapes, so that they stay sharp at any size.
const std = @import("std");
const LabeledPicture = @import("LabeledPicture.zig");
const label_constants = @import("../../constants/doc_pictures.zig").label;
const picture_compare = @import("../../render/picture_compare.zig");
const png = @import("../../render/png.zig");

/// Between these two, the file has the PNG file in base64.
const before_picture = "xlink:href=\"data:image/png;base64,";
const after_picture = "\"/>";

fn writeHeader(out: *std.Io.Writer, width: u32, height: u32) std.Io.Writer.Error!void {
    try out.print(
        \\<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="{0d}" height="{1d}" viewBox="0 0 {0d} {1d}">
        \\<image width="{0d}" height="{1d}" 
    ++ before_picture, .{ width, height });
}

/// The labels and their lines, and the end of the file.
fn writeLabels(out: *std.Io.Writer, sheet: *const LabeledPicture) std.Io.Writer.Error!void {
    try out.writeAll(after_picture ++ "\n<g fill=\"none\" stroke-linecap=\"round\">\n");
    for (sheet.labels[0..sheet.label_count]) |*mark| {
        for (mark.ends[0..mark.end_count]) |end| {
            // From the edge of the label that faces the point; the middle
            // of a pixel is half a unit into it.
            const from = [2]f32{ middle(std.math.clamp(end.x, mark.box.x, mark.box.right() - 1)), middle(std.math.clamp(end.y, mark.box.y, mark.box.bottom() - 1)) };
            const to = [2]f32{ middle(end.x), middle(end.y) };
            for ([_]struct { u32, f32 }{ .{ label_constants.ink, 1 }, .{ label_constants.fill, 0 } }) |layer| {
                const color, const outline = layer;
                try out.print("<path d=\"M{d} {d}L{d} {d}\" stroke=\"#{x:0>6}\" stroke-width=\"{d}\"/>\n", .{ from[0], from[1], to[0], to[1], color, label_constants.line_width + 2 * outline });
                try out.print("<circle cx=\"{d}\" cy=\"{d}\" r=\"{d}\" fill=\"#{x:0>6}\"/>\n", .{ to[0], to[1], label_constants.dot_radius + 0.5 + outline, color });
            }
        }
        const box = mark.box;
        try out.print("<rect x=\"{d}\" y=\"{d}\" width=\"{d}\" height=\"{d}\" rx=\"{d}\" fill=\"#{x:0>6}\" stroke=\"#{x:0>6}\"/>\n", .{ middle(box.x), middle(box.y), box.width - 1, box.height - 1, label_constants.corner, label_constants.fill, label_constants.ink });
        try out.print("<path fill=\"#{x:0>6}\" d=\"", .{label_constants.ink});
        try sheet.font.writePath(out, @floatFromInt(box.x + label_constants.pad), @floatFromInt(box.y + label_constants.pad), mark.text);
        try out.writeAll("\"/>\n");
    }
    try out.writeAll("</g>\n</svg>\n");
}

fn middle(pixel: i32) f32 {
    return @as(f32, @floatFromInt(pixel)) + 0.5;
}

/// Whether the SVG file `existing` shows the picture with the same labels.
fn matchesFile(gpa: std.mem.Allocator, existing: []const u8, header: []const u8, labels: []const u8, picture: picture_compare.Picture, tolerance: picture_compare.Tolerance) error{OutOfMemory}!bool {
    if (!std.mem.startsWith(u8, existing, header)) return false;
    const encoded = existing[header.len .. std.mem.findScalarPos(u8, existing, header.len, '"') orelse return false];
    if (!std.mem.eql(u8, existing[header.len + encoded.len ..], labels)) return false;
    const decoder = std.base64.standard.Decoder;
    const bytes = try gpa.alloc(u8, decoder.calcSizeForSlice(encoded) catch return false);
    defer gpa.free(bytes);
    decoder.decode(bytes, encoded) catch return false;
    return picture_compare.fileMatches(gpa, bytes, picture, tolerance);
}

/// Writes a sheet with its labels to the SVG file `path`, unless the file
/// there already shows it.
pub fn writeIfChanged(gpa: std.mem.Allocator, io: std.Io, folder: std.Io.Dir, path: []const u8, sheet: *LabeledPicture, tolerance: picture_compare.Tolerance) !picture_compare.Written {
    const rgb = try sheet.rgb(gpa);
    defer gpa.free(rgb);
    const picture: picture_compare.Picture = .{ .width = sheet.canvas.width, .height = sheet.canvas.height, .rgb = rgb };
    var header: std.Io.Writer.Allocating = .init(gpa);
    defer header.deinit();
    writeHeader(&header.writer, picture.width, picture.height) catch return error.OutOfMemory;
    var labels: std.Io.Writer.Allocating = .init(gpa);
    defer labels.deinit();
    writeLabels(&labels.writer, sheet) catch return error.OutOfMemory;

    const existing: ?[]u8 = folder.readFileAlloc(io, path, gpa, .unlimited) catch |err| switch (err) {
        error.FileNotFound => null,
        else => return err,
    };
    defer if (existing) |it| gpa.free(it);
    if (existing) |it| if (try matchesFile(gpa, it, header.written(), labels.written(), picture, tolerance)) return .{ .state = .kept, .bytes = try gpa.dupe(u8, it) };

    var png_data: std.Io.Writer.Allocating = .init(gpa);
    defer png_data.deinit();
    png.encode(gpa, &png_data.writer, picture.width, picture.height, &picture) catch return error.OutOfMemory;
    var file: std.Io.Writer.Allocating = .init(gpa);
    defer file.deinit();
    file.writer.writeAll(header.written()) catch return error.OutOfMemory;
    std.base64.standard.Encoder.encodeWriter(&file.writer, png_data.written()) catch return error.OutOfMemory;
    file.writer.writeAll(labels.written()) catch return error.OutOfMemory;
    try folder.writeFile(io, .{ .sub_path = path, .data = file.written() });
    return .{ .state = if (existing == null) .new else .changed, .bytes = try file.toOwnedSlice() };
}
