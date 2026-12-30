//! Checks a show file as the Digistar compiler did, for its author: what is
//! refused, and what Phosphor accepts but the Digistar did not.
const std = @import("std");
const Action = @import("Action.zig").Action;
const explain = @import("explain.zig");
const lex = @import("lex.zig");
const parser = @import("parse.zig");

pub const Flaw = struct {
    /// Counted from 1.
    line: u32,
    /// The part of the line at fault, in bytes.
    start: usize,
    end: usize,
    /// Phosphor also refuses it.
    refused: bool,
    message: []const u8,
};

/// Tells whether a name needs no declaration; `star` also allows the names of
/// stars.
pub const Known = struct {
    context: *anyopaque,
    has: *const fn (context: *anyopaque, name: []const u8, star: bool) error{OutOfMemory}!bool,
};

const Checker = struct {
    arena: std.mem.Allocator,
    known: ?Known,
    flaws: std.ArrayList(Flaw) = .empty,
    /// Lower case.
    declared: std.StringHashMapUnmanaged(void) = .empty,
    in_tour: bool = false,
    raw: []const u8 = "",
    number: u32 = 0,

    /// `part` is a slice of the line, or null for its end.
    fn add(checker: *Checker, part: ?[]const u8, refused: bool, message: []const u8) error{OutOfMemory}!void {
        const code = lex.stripComment(checker.raw);
        const end = if (code.len > 0) offsetIn(checker.raw, code) + code.len else 0;
        const start = if (part) |it| offsetIn(checker.raw, it) else end -| 1;
        try checker.flaws.append(checker.arena, .{
            .line = checker.number,
            .start = start,
            .end = if (part) |it| start + it.len else end,
            .refused = refused,
            .message = message,
        });
    }

    fn check(checker: *Checker) error{OutOfMemory}!bool {
        const line = try lex.split(checker.arena, checker.raw);
        if (line.words.len == 0) return true;
        if (parser.faultOf(line)) |fault| {
            try checker.add(fault.word, true, try explain.fault(checker.arena, fault));
            return true;
        }
        const action = (parser.parse(line) catch return true).action;
        if (std.mem.count(u8, lex.stripComment(checker.raw), "'") % 2 == 1) {
            try checker.add(null, false, "a closing quote is missing");
        } else try checker.leftOver(line, action);
        if (action == .set and action.set.prop == .scale and line.words[2].len == 1) {
            try checker.add(line.words[2], false, "only the oldest Digistar took s for scale; write sc");
        }
        if (line.option(.until)) |until| if (until.args.len == 0 or lex.parseTime(until.args[0]) == null) {
            try checker.add(if (until.args.len > 0) until.args[0] else until.text, false, "/until needs a time, as +2 or 1:30");
        };
        if (checker.in_tour) switch (action) {
            .set, .slide => if (!isGoto(action)) try checker.add(line.words[0], false, only_goto),
            .goto_object, .goto_star, .goto_stop, .tour_begin, .tour_end, .end => {},
            else => try checker.add(line.words[0], false, only_goto),
        };
        if (line.option(.until)) |until| {
            const after = offsetIn(checker.raw, until.text) + until.text.len;
            if (after < checker.raw.len and checker.raw[after] == '+') try checker.add(until.text, false, "a space is missing before the +");
        }
        switch (action) {
            .tour_begin => {
                if (checker.in_tour) try checker.add(line.words[0], false, "a tour is under way already");
                checker.in_tour = true;
            },
            .tour_end => {
                if (!checker.in_tour) try checker.add(line.words[0], false, "no tour has begun");
                checker.in_tour = false;
            },
            .declare => |it| {
                const name = try std.ascii.allocLowerString(checker.arena, it.name);
                if ((try checker.declared.getOrPut(checker.arena, name)).found_existing) {
                    try checker.add(it.name, false, "declared before in this file");
                }
            },
            // What it declares is unknown here.
            .include => checker.known = null,
            .end => return false,
            .audio, .lights => try checker.add(line.words[0], false, "only Phosphor has this command"),
            else => {},
        }
        try checker.names(line, action);
        return true;
    }

    fn names(checker: *Checker, line: lex.Line, action: Action) error{OutOfMemory}!void {
        switch (action) {
            .picture => |it| try checker.requireObject(it.name),
            .characters => |it| try checker.requireObject(it.name),
            .blink => |it| try checker.requireObject(it.name),
            .focus => |it| try checker.requireObject(it.name),
            .sharp => |it| try checker.requireObject(it.name),
            .passes => |it| try checker.requireObject(it.name),
            .depth => |name| try checker.requireObject(name),
            .body => |it| try checker.requireObject(it.name),
            .trail => |it| try checker.requireObject(it.name),
            .face => |it| if (it.goal == .object) try checker.requireName(it.goal.object, true),
            .buttons => |it| if (it == .job) switch (it.job.job) {
                .object => |drawn| try checker.requireObject(drawn.name),
                .body => |shown| try checker.requireObject(shown.name),
                .none, .play, .level, .pause => {},
            },
            .draw, .erase => |it| try checker.requireObject(it.name),
            .undefine, .member_none => |name| try checker.requireObject(name),
            .ibid, .member_add, .member_remove => |it| {
                try checker.requireObject(it.name);
                try checker.requireObject(it.other);
            },
            .set => |it| if (it.target) |name| try checker.requireObject(name),
            .goto_object => |it| try checker.requireName(it.name, true),
            .save => |name| if (name) |it| try checker.requireObject(it),
            else => {},
        }
        // The target of `set` was checked above.
        if (action == .set) return;
        const target = line.option(.object) orelse return;
        if (target.args.len > 0) try checker.requireObject(target.args[0]);
    }

    /// Finds what no command takes: words after its end, and a qualifier
    /// swallowed by a file name.
    fn leftOver(checker: *Checker, line: lex.Line, action: Action) error{OutOfMemory}!void {
        const path = switch (action) {
            .play => |it| it.path,
            .include, .directory => |name| name,
            .picture => |it| it.path,
            .buttons => |it| if (it == .job and it.job.job == .play) it.job.job.play else null,
            else => null,
        };
        if (action == .ignored) return;
        const roles = try checker.arena.alloc(parser.Role, line.words.len);
        _ = parser.examine(line, roles);
        for (line.words, roles) |word, role| if (role == .unread) {
            if (path) |name| if (std.mem.findScalarLast(u8, name, '/')) |slash| {
                if (slash + 1 < name.len and lex.qualifierNamed(name[slash + 1 ..]) != null) {
                    return checker.add(name, false, "a space is missing before the /: a file name goes on to the next blank");
                }
            };
            return checker.add(word, false, "the command ends before this");
        };
    }

    fn requireObject(checker: *Checker, name: []const u8) error{OutOfMemory}!void {
        return checker.requireName(name, false);
    }

    fn requireName(checker: *Checker, name: []const u8, star: bool) error{OutOfMemory}!void {
        const known = checker.known orelse return;
        const lower = try std.ascii.allocLowerString(checker.arena, name);
        if (checker.declared.contains(lower) or try known.has(known.context, lower, star)) return;
        try checker.add(name, false, try checker.arena.print("{s} is not declared in this file", .{name}));
    }
};

const only_goto = "a tour takes only goto until tour end";

fn isGoto(action: Action) bool {
    return switch (action) {
        .slide => true,
        .set => |it| switch (it.prop) {
            .position, .position_rate, .slide_rate => true,
            else => false,
        },
        else => false,
    };
}

/// The offset of `part`, a slice of `text`.
fn offsetIn(text: []const u8, part: []const u8) usize {
    return @intFromPtr(part.ptr) - @intFromPtr(text.ptr);
}

/// The flaws in line order, in `arena`. A null `known` skips the search for
/// undeclared objects, as for a part of a show.
pub fn check(arena: std.mem.Allocator, text: []const u8, known: ?Known) error{OutOfMemory}![]const Flaw {
    var checker: Checker = .{ .arena = arena, .known = known };
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        checker.raw = raw;
        checker.number += 1;
        if (!try checker.check()) break;
    }
    return checker.flaws.items;
}
