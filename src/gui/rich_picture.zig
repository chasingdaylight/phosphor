//! Puts the pictures of a page into its text control.
const std = @import("std");
const help_pictures_constants = @import("../constants/help_pictures.zig");
const theme = @import("theme.zig");
const picture_file = @import("picture_file.zig");
const picture_rtf = @import("picture_rtf.zig");
const svg_picture = @import("svg_picture.zig");
const RichEdit = @import("richedit.zig");

/// Shows a PNG, JPEG, or SVG file in place of the character at `at`, no
/// wider than the text. Without a file that can be shown, a blank takes the
/// place, so that every other place stays where it is.
pub fn put(arena: std.mem.Allocator, edit: *const RichEdit, at: usize, file: ?[]const u8) error{OutOfMemory}!void {
    const old_length = edit.length();
    const per_inch = edit.pixelsPerInch();
    const max_width = edit.textWidth() -| help_pictures_constants.side_room;
    if (file) |bytes| shown: {
        // Not a PNG or JPEG file: drawn as one, if it is an SVG file.
        const kind = picture_file.read(bytes);
        const picture_bytes = if (kind) |_| bytes else |_| try svg_picture.draw(arena, bytes, max_width, per_inch, .{ .background = theme.background, .text = theme.text }) orelse break :shown;
        const info = picture_file.read(picture_bytes) catch break :shown;
        const size = picture_rtf.fit(.{ info.width, info.height }, max_width, per_inch);
        var buffer: picture_rtf.HeaderBuffer = undefined;
        const rtf = [_][]const u8{ picture_rtf.header(&buffer, info, picture_bytes.len, size, per_inch), picture_bytes, picture_rtf.footer };
        if (edit.replaceWithRtf(at, at + 1, &rtf) and edit.length() == old_length) return;
    }
    // A picture that the control refused may have taken the character along.
    const end = at + 1 - @min(1, old_length -| edit.length());
    _ = edit.replaceWithRtf(at, end, &.{picture_rtf.blank});
}
