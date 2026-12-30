//! Puts the pictures of a page into its text control.
const std = @import("std");
const sizes = @import("../constants/help_pictures.zig");
const theme = @import("theme.zig");
const picture_file = @import("picture_file.zig");
const picture_rtf = @import("picture_rtf.zig");
const svg_picture = @import("svg_picture.zig");
const RichEdit = @import("richedit.zig");

/// Shows a PNG, JPEG, or SVG file in place of the character at `at`, no
/// wider than the text. Without a file that can be shown, a blank takes the
/// place, so that every other place stays where it is.
pub fn put(arena: std.mem.Allocator, edit: *const RichEdit, at: usize, file: ?[]const u8) error{OutOfMemory}!void {
    const before = edit.length();
    const per_inch = edit.pixelsPerInch();
    const room = edit.textWidth() -| sizes.side_room;
    if (file) |bytes| shown: {
        // Not a PNG or JPEG file: drawn as one, if it is an SVG file.
        const kind = picture_file.read(bytes);
        const drawn = if (kind) |_| bytes else |_| try svg_picture.draw(arena, bytes, room, per_inch, .{ .background = theme.background, .text = theme.text }) orelse break :shown;
        const info = picture_file.read(drawn) catch break :shown;
        const size = picture_rtf.fit(.{ info.width, info.height }, room, per_inch);
        var buffer: picture_rtf.Before = undefined;
        const rtf = [_][]const u8{ picture_rtf.before(&buffer, info, drawn.len, size, per_inch), drawn, picture_rtf.after };
        if (edit.replaceWithRtf(at, at + 1, &rtf) and edit.length() == before) return;
    }
    // A picture that the control refused may have taken the character along.
    const left = at + 1 - @min(1, before -| edit.length());
    _ = edit.replaceWithRtf(at, left, &.{picture_rtf.blank});
}
