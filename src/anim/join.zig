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
    said: ?[]const u8 = null,
};

/// `name` is shared by both files, without an extension. `edited`: the text
/// is newer than the compiled file, so nothing is put into it.
pub fn join(gpa: std.mem.Allocator, arena: std.mem.Allocator, name: []const u8, text: ?[]const u8, compiled: ?[]const u8, edited: bool) error{OutOfMemory}!Joined {
    var mine: ?Animation = if (text) |words| try afa.parse(gpa, words) else null;
    errdefer if (mine) |*it| it.deinit();
    const bytes = compiled orelse return .{ .animation = mine };
    if (edited and mine != null) return .{ .animation = mine };
    var theirs: ?Animation = af.parse(gpa, bytes) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => null,
    };
    errdefer if (theirs) |*it| it.deinit();
    const whole = text != null and mine.?.frameCount() > 0 and isText(text.?);
    if (theirs == null) return .{ .animation = mine, .said = if (whole)
        try arena.print("{s}.af is damaged; the text is used", .{name})
    else
        try arena.print("{s}.af is damaged, and there is no text", .{name}) };
    if (file_pairs.preferred(whole, true) == .compiled) {
        if (mine) |*it| it.deinit();
        return .{ .animation = theirs, .said = if (text != null)
            try arena.print("{s}: the text cannot be read; {s}.af is used", .{ name, name })
        else
            null };
    }
    defer theirs.?.deinit();
    return .{ .animation = mine, .said = if (same(mine.?, theirs.?))
        null
    else
        try arena.print("{s}: the compiled file differs; the text is used", .{name}) };
}

fn isText(bytes: []const u8) bool {
    return std.mem.findScalar(u8, bytes, 0) == null;
}

/// Packed frames have no names to compare.
fn same(mine: Animation, theirs: Animation) bool {
    if (theirs.frames == .models) return true;
    const ours = mine.frames.names;
    const others = theirs.frames.names;
    if (ours.len != others.len) return false;
    for (ours, others) |a, b| if (!std.ascii.eqlIgnoreCase(stem(a), stem(b))) return false;
    return true;
}

fn stem(name: []const u8) []const u8 {
    for ([_][]const u8{ ".vla", ".vl" }) |extension| {
        if (std.ascii.endsWithIgnoreCase(name, extension)) return name[0 .. name.len - extension.len];
    }
    return name;
}
