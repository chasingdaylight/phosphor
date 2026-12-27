//! A compiled show as a list of timed actions, as `Script.zig` makes it
//! from a text. Its includes are in it already.
const std = @import("std");
const read = @import("read.zig");
const Names = @import("Names.zig");
const Records = @import("Records.zig");
const Script = @import("../Script.zig");

const Compiled = @This();

pub const Error = Records.Error;

/// The number of the record is the line of the cue.
cues: []const Script.Cue,
/// Nothing is damaged and every record is understood.
whole: bool,
/// Records that could not be read, as far as that can be told.
lost: usize,

/// The cues point into `bytes`, which must stay.
pub fn parse(arena: std.mem.Allocator, bytes: []const u8) Error!Compiled {
    const records: Records = try .read(arena, bytes);
    return of(arena, records);
}

pub fn of(arena: std.mem.Allocator, records: Records) error{OutOfMemory}!Compiled {
    var names: Names = .{};
    var cues: std.ArrayList(Script.Cue) = try .initCapacity(arena, records.list.len);
    var lost: usize = records.gaps;
    for (records.list, 1..) |record, number| {
        const found = read.read(arena, &names, record) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            error.UnknownCommand, error.UnknownObject => {
                lost += 1;
                continue;
            },
        };
        cues.appendAssumeCapacity(.{
            .time = Records.float(record, 4),
            // An end at 0 is none.
            .until = if (found.until > 0) found.until else null,
            .verb = found.verb,
            .action = found.action,
            .line = @intCast(number),
        });
    }
    return .{ .cues = cues.items, .whole = records.whole and lost == 0, .lost = lost };
}

/// As a show that has no text.
pub fn script(compiled: Compiled) Script {
    return .{ .cues = compiled.cues, .problems = &.{} };
}
