//! A show from its text, its compiled file or both.
const std = @import("std");
const check = @import("../check.zig");
const join = @import("join.zig");
const twins = @import("../../twins.zig");
const Compiled = @import("Compiled.zig");
const Script = @import("../Script.zig");

pub const Input = struct {
    /// Of the files, without an extension; for what is said.
    name: []const u8,
    text: ?[]const u8,
    compiled: ?[]const u8,
    /// The text was edited since it was compiled.
    edited: bool = false,
    /// Of the include files of the text.
    source: ?Script.Source = null,
    known: ?check.Known = null,
};

/// Null if neither can be read. What it gives lives in `arena` or points
/// into the two files.
pub fn load(arena: std.mem.Allocator, input: Input) error{OutOfMemory}!?join.Joined {
    if (input.text) |text| {
        const script: ?Script = Script.parse(arena, text, input.source) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            error.IsBinary => null,
        };
        if (script != null and (input.compiled == null or twins.preferred(script.?.cues.len > 0, true) == .text)) return try join.join(arena, .{
            .name = input.name,
            .text = text,
            .script = script.?,
            .compiled = input.compiled orelse return .{ .script = script.? },
            .edited = input.edited,
            .known = input.known,
        });
    }
    const compiled = Compiled.parse(arena, input.compiled orelse return null) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.TooShort, error.WrongMagic => return null,
    };
    if (compiled.cues.len == 0) return null;
    return .{ .script = compiled.script(), .said = if (input.text != null)
        try arena.print("{s}: the text cannot be read; {s}.sf is used", .{ input.name, input.name })
    else if (!compiled.whole)
        try arena.print("{s}.sf is damaged, and there is no text; {d} place{s} in it could not be read", .{ input.name, compiled.lost, if (compiled.lost == 1) "" else "s" })
    else
        null };
}
