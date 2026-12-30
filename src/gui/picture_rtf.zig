//! The size at which a picture is shown in a text, and the RTF that puts it
//! there.
const std = @import("std");
const help_pictures_constants = @import("../constants/help_pictures.zig");
const picture_file = @import("picture_file.zig");

/// The pixels of the screen that a picture of `size` pixels takes, where
/// `max_width` pixels are free across: its own size at most, and its proportions.
/// `per_inch` is the density of the screen.
pub fn fit(size: [2]u32, max_width: u32, per_inch: u32) [2]u32 {
    const max_height = @as(u64, help_pictures_constants.max_twips) * per_inch / help_pictures_constants.twips_per_inch;
    var width: u64 = @max(1, @min(size[0], max_width));
    var height: u64 = @max(1, (@as(u64, size[1]) * width + size[0] / 2) / @max(1, size[0]));
    if (height > max_height) {
        width = @max(1, width * max_height / height);
        height = max_height;
    }
    return .{ @intCast(width), @intCast(height) };
}

fn twipsOf(pixels: u32, per_inch: u32) u64 {
    return @as(u64, pixels) * help_pictures_constants.twips_per_inch / @max(1, per_inch);
}

/// Room for `header`.
pub const HeaderBuffer = [160]u8;

/// What stands before the bytes of the file, as they are, in the RTF of a
/// picture shown at `display_size` pixels; `footer` ends it.
pub fn header(buffer: *HeaderBuffer, info: picture_file.Info, length: usize, display_size: [2]u32, per_inch: u32) []const u8 {
    const kind = switch (info.kind) {
        .png => "png",
        .jpeg => "jpeg",
    };
    return std.mem.print(buffer, "{{\\rtf1{{\\pict\\{s}blip\\picw{d}\\pich{d}\\picwgoal{d}\\pichgoal{d}\\bin{d} ", .{
        kind, info.width, info.height, twipsOf(display_size[0], per_inch), twipsOf(display_size[1], per_inch), length,
    }) catch unreachable;
}

pub const footer = "}}";
/// RTF that is one blank.
pub const blank = "{\\rtf1  }";
