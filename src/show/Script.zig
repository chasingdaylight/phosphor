//! A show file as a list of timed actions, includes inserted.
const std = @import("std");
const lex = @import("lex.zig");
const parser = @import("parse.zig");
const words = @import("words.zig");
const Action = @import("Action.zig").Action;

const Script = @This();

pub const Cue = struct {
    /// Seconds on the file's clock.
    time: f64,
    /// When a gradual change ends, on the same clock.
    until: ?f64,
    verb: words.Verb,
    action: Action,
    line: u32,
};

pub const ProblemError = parser.Error || error{ IncludeNotFound, IncludeTooDeep };

pub const Problem = struct {
    line: u32,
    err: ProblemError,
};

/// Supplies the text of include files.
pub const Source = struct {
    context: *anyopaque,
    /// Null if there is no such file. `name` is as written.
    read: *const fn (context: *anyopaque, arena: std.mem.Allocator, name: []const u8) error{OutOfMemory}!?[]const u8,
};

pub const Error = error{ OutOfMemory, IsBinary };

const max_include_depth = 8;

cues: []const Cue,
problems: []const Problem,

const Builder = struct {
    arena: std.mem.Allocator,
    source: ?Source,
    cues: std.ArrayList(Cue) = .empty,
    problems: std.ArrayList(Problem) = .empty,
    clock: f64 = 0,

    fn add(builder: *Builder, text: []const u8, depth: usize) error{OutOfMemory}!void {
        var number: u32 = 0;
        var lines = std.mem.splitScalar(u8, text, '\n');
        while (lines.next()) |raw| {
            number += 1;
            const line = try lex.split(builder.arena, raw);
            if (line.time) |time| builder.clock = if (time.relative) builder.clock + time.seconds else time.seconds;
            if (line.words.len == 0) continue;
            const parsed = parser.parse(line) catch |err| {
                try builder.problems.append(builder.arena, .{ .line = number, .err = err });
                continue;
            };
            if (parsed.action == .include) {
                if (builder.source) |source| {
                    try builder.include(source, parsed.action.include, number, depth);
                    continue;
                }
            }
            try builder.cues.append(builder.arena, .{
                .time = builder.clock,
                .until = builder.until(line),
                .verb = parsed.verb,
                .action = parsed.action,
                .line = number,
            });
            if (parsed.action == .end) return;
        }
    }

    fn until(builder: *const Builder, line: lex.Line) ?f64 {
        const option = line.option(.until) orelse return null;
        if (option.args.len == 0) return null;
        const time = lex.parseTime(option.args[0]) orelse return null;
        return if (time.relative) builder.clock + time.seconds else time.seconds;
    }

    fn include(builder: *Builder, source: Source, name: []const u8, number: u32, depth: usize) error{OutOfMemory}!void {
        if (depth >= max_include_depth) {
            return builder.problems.append(builder.arena, .{ .line = number, .err = error.IncludeTooDeep });
        }
        const text = try source.read(source.context, builder.arena, name) orelse {
            return builder.problems.append(builder.arena, .{ .line = number, .err = error.IncludeNotFound });
        };
        const before = builder.cues.items.len;
        try builder.add(text, depth + 1);
        // An included file's `end` does not end the including file.
        if (builder.cues.items.len > before and builder.cues.items[builder.cues.items.len - 1].action == .end) {
            _ = builder.cues.pop();
        }
    }
};

/// The result lives in `arena` and points into `text`. Without a
/// source, an include stays in the list as an action.
pub fn parse(arena: std.mem.Allocator, text: []const u8, source: ?Source) Error!Script {
    if (std.mem.findScalar(u8, text[0..@min(text.len, 512)], 0) != null) return error.IsBinary;
    var builder: Builder = .{ .arena = arena, .source = source };
    try builder.add(text, 0);
    return .{
        .cues = try builder.cues.toOwnedSlice(arena),
        .problems = try builder.problems.toOwnedSlice(arena),
    };
}
