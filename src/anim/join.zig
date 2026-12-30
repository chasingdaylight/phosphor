//! Combines the text of an animation with its compiled file. The text wins
//! (`file_pairs.preferred`), as with models.
const std = @import("std");
const af = @import("af.zig");
const afa = @import("afa.zig");
const file_pairs = @import("../file_pairs.zig");
const Animation = @import("Animation.zig");

pub const Joined = struct {
    /// Null if neither can be read.
    animation: ?Animation,
    /// For the operator, in the arena; null if there is nothing to report.
    message: ?[]const u8 = null,
};

/// `name` is shared by both files, without an extension. `edited`: the text
/// is newer than the compiled file, so nothing is put into it.
pub fn join(gpa: std.mem.Allocator, arena: std.mem.Allocator, name: []const u8, text: ?[]const u8, compiled: ?[]const u8, edited: bool) error{OutOfMemory}!Joined {
    var text_animation: ?Animation = if (text) |text_bytes| try afa.parse(gpa, text_bytes) else null;
    errdefer if (text_animation) |*it| it.deinit();
    const bytes = compiled orelse return .{ .animation = text_animation };
    if (edited and text_animation != null) return .{ .animation = text_animation };
    var compiled_animation: ?Animation = af.parse(gpa, bytes) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => null,
    };
    errdefer if (compiled_animation) |*it| it.deinit();
    const text_readable = text != null and text_animation.?.frameCount() > 0 and isText(text.?);
    if (compiled_animation == null) return .{ .animation = text_animation, .message = if (text_readable)
        try arena.print("{s}.af is damaged; the text is used", .{name})
    else
        try arena.print("{s}.af is damaged, and there is no text", .{name}) };
    if (file_pairs.preferred(text_readable, true) == .compiled) {
        if (text_animation) |*it| it.deinit();
        return .{ .animation = compiled_animation, .message = if (text != null)
            try arena.print("{s}: the text cannot be read; {s}.af is used", .{ name, name })
        else
            null };
    }
    defer compiled_animation.?.deinit();
    return .{ .animation = text_animation, .message = if (sameFrameNames(text_animation.?, compiled_animation.?))
        null
    else
        try arena.print("{s}: the compiled file differs; the text is used", .{name}) };
}

fn isText(bytes: []const u8) bool {
    return std.mem.findScalar(u8, bytes, 0) == null;
}

/// Packed frames have no names to compare.
fn sameFrameNames(text_animation: Animation, compiled_animation: Animation) bool {
    if (compiled_animation.frames == .models) return true;
    const text_names = text_animation.frames.names;
    const compiled_names = compiled_animation.frames.names;
    if (text_names.len != compiled_names.len) return false;
    for (text_names, compiled_names) |a, b| if (!std.ascii.eqlIgnoreCase(stem(a), stem(b))) return false;
    return true;
}

fn stem(name: []const u8) []const u8 {
    for ([_][]const u8{ ".vla", ".vl" }) |extension| {
        if (std.ascii.endsWithIgnoreCase(name, extension)) return name[0 .. name.len - extension.len];
    }
    return name;
}
