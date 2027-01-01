//! The ending of the file of a documentation picture.
const std = @import("std");
const labeled = @import("../../constants/doc_pictures.zig").labeled;

/// `name` is the file name without its ending.
pub fn of(name: []const u8) []const u8 {
    for (labeled) |it| {
        if (std.mem.eql(u8, it, name)) return ".svg";
    }
    return ".png";
}
