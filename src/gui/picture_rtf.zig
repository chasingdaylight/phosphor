//! The size at which a picture is shown in a text, and the RTF that puts it
//! there.
const std = @import("std");
const sizes = @import("../constants/help_pictures.zig");
const picture_file = @import("picture_file.zig");

/// The pixels of the screen that a picture of `size` pixels takes, where
/// `room` pixels are free across: its own size at most, and its proportions.
/// `per_inch` is the density of the screen.
pub fn fit(size: [2]u32, room: u32, per_inch: u32) [2]u32 {
    const most_high = @as(u64, sizes.most_twips) * per_inch / sizes.twips_per_inch;
    var wide: u64 = @max(1, @min(size[0], room));
    var high: u64 = @max(1, (@as(u64, size[1]) * wide + size[0] / 2) / @max(1, size[0]));
    if (high > most_high) {
        wide = @max(1, wide * most_high / high);
        high = most_high;
    }
    return .{ @intCast(wide), @intCast(high) };
}

fn twipsOf(pixels: u32, per_inch: u32) u64 {
    return @as(u64, pixels) * sizes.twips_per_inch / @max(1, per_inch);
}

/// Room for `before`.
pub const Before = [160]u8;

/// What stands before the bytes of the file, as they are, in the RTF of a
/// picture shown at `shown` pixels; `after` ends it.
pub fn before(buffer: *Before, info: picture_file.Info, length: usize, shown: [2]u32, per_inch: u32) []const u8 {
    const kind = switch (info.kind) {
        .png => "png",
        .jpeg => "jpeg",
    };
    return std.mem.print(buffer, "{{\\rtf1{{\\pict\\{s}blip\\picw{d}\\pich{d}\\picwgoal{d}\\pichgoal{d}\\bin{d} ", .{
        kind, info.width, info.height, twipsOf(shown[0], per_inch), twipsOf(shown[1], per_inch), length,
    }) catch unreachable;
}

pub const after = "}}";
/// RTF that is one blank.
pub const blank = "{\\rtf1  }";
