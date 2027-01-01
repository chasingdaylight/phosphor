//! A show file as a list of timed actions, with includes inserted.
const std = @import("std");
const limits = @import("../constants/limits.zig");
const lex = @import("lex.zig");
const explain = @import("explain.zig");
const parser = @import("parse.zig");
const keywords = @import("keywords.zig");
const Action = @import("Action.zig").Action;

const Script = @This();

pub const Cue = struct {
    /// Seconds on the file clock.
    time: f64,
    /// When a gradual change ends, on the same clock.
    until: ?f64,
    verb: keywords.Verb,
    action: Action,
    line: u32,
    /// From an include file; `line` then counts in that file.
    included: bool = false,
    /// The text it is from, as its place in `files`.
    file: u16 = 0,
};

/// A text that the cues come from.
pub const File = struct {
    /// As the include names it; empty for the show itself.
    name: []const u8,
    text: []const u8,
    /// The text that includes it, and the line there.
    parent: u16 = 0,
    line: u32 = 0,
};

pub const ProblemError = parser.Error || error{ IncludeNotFound, IncludeTooDeep };

pub const Problem = struct {
    line: u32,
    /// The include file it is in, as named there; empty for the show itself.
    file: []const u8,
    err: ProblemError,
    /// What is wrong, in readable words.
    message: []const u8,
    /// How many cues come before it.
    cues_before: usize = 0,
};

/// Supplies the text of include files.
pub const Source = struct {
    context: *anyopaque,
    /// Null if there is no such file. `name` is as written.
    read: *const fn (context: *anyopaque, arena: std.mem.Allocator, name: []const u8) error{OutOfMemory}!?[]const u8,
};

pub const Error = error{ OutOfMemory, IsBinary };

cues: []const Cue,
problems: []const Problem,
/// The show itself, then its include files as they are read. None for a
/// compiled file.
files: []const File = &.{},

const Builder = struct {
    arena: std.mem.Allocator,
    source: ?Source,
    cues: std.ArrayList(Cue) = .empty,
    problems: std.ArrayList(Problem) = .empty,
    files: std.ArrayList(File) = .empty,
    clock: f64 = 0,

    /// `parent` and `from` say where the text is included.
    fn add(builder: *Builder, text: []const u8, file: []const u8, depth: usize, parent: u16, from: u32) error{OutOfMemory}!void {
        const index: u16 = @intCast(builder.files.items.len);
        try builder.files.append(builder.arena, .{ .name = file, .text = text, .parent = parent, .line = from });
        var number: u32 = 0;
        var lines = std.mem.splitScalar(u8, text, '\n');
        while (lines.next()) |raw| {
            number += 1;
            const line = try lex.split(builder.arena, raw);
            if (line.time) |time| builder.clock = if (time.relative) builder.clock + time.seconds else time.seconds;
            if (line.words.len == 0) continue;
            const parsed = parser.parse(line) catch |err| {
                const reason = if (parser.faultOf(line)) |fault| try explain.fault(builder.arena, fault) else @errorName(err);
                try builder.problems.append(builder.arena, .{ .line = number, .file = file, .err = err, .message = reason, .cues_before = builder.cues.items.len });
                continue;
            };
            if (parsed.action == .include) {
                if (builder.source) |source| {
                    try builder.include(source, parsed.action.include, .{ .line = number, .file = file, .err = error.IncludeNotFound, .message = "", .cues_before = builder.cues.items.len }, depth, index);
                    continue;
                }
            }
            try builder.cues.append(builder.arena, .{
                .time = builder.clock,
                .until = builder.until(line),
                .verb = parsed.verb,
                .action = parsed.action,
                .line = number,
                .included = depth > 0,
                .file = index,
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

    fn include(builder: *Builder, source: Source, name: []const u8, at: Problem, depth: usize, parent: u16) error{OutOfMemory}!void {
        var problem = at;
        const many = builder.files.items.len >= limits.include_files;
        if (many or depth >= limits.include_nesting) {
            problem.err = error.IncludeTooDeep;
            problem.message = if (many) "the show has too many include files" else "include files name each other too deeply";
            return builder.problems.append(builder.arena, problem);
        }
        const text = try source.read(source.context, builder.arena, name) orelse {
            problem.message = try builder.arena.print("no include file {s}", .{name});
            return builder.problems.append(builder.arena, problem);
        };
        const before = builder.cues.items.len;
        try builder.add(text, name, depth + 1, parent, at.line);
        // The `end` of an included file does not end the including one.
        if (builder.cues.items.len > before and builder.cues.items[builder.cues.items.len - 1].action == .end) {
            _ = builder.cues.pop();
        }
    }
};

/// The result lives in `arena` and points into `text`. Without a source,
/// includes stay in the list as actions.
pub fn parse(arena: std.mem.Allocator, text: []const u8, source: ?Source) Error!Script {
    if (std.mem.findScalar(u8, text[0..@min(text.len, 512)], 0) != null) return error.IsBinary;
    var builder: Builder = .{ .arena = arena, .source = source };
    try builder.add(text, "", 0, 0, 0);
    return .{
        .cues = try builder.cues.toOwnedSlice(arena),
        .problems = try builder.problems.toOwnedSlice(arena),
        .files = try builder.files.toOwnedSlice(arena),
    };
}
