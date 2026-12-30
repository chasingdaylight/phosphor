//! Joins the text of a show and its compiled file. The text wins
//! (`file_pairs.preferred`); the compiled file supplies what the text has
//! lost: the commands of a missing include file, lines with a damaged byte,
//! and the end of a text that was cut off. A line that the Digistar compiler
//! refused is in neither, and stays refused.
const std = @import("std");
const align_ = @import("align.zig");
const check = @import("../check.zig");
const repair = @import("repair.zig");
const file_pairs = @import("../../file_pairs.zig");
const Compiled = @import("Compiled.zig");
const Records = @import("Records.zig");
const Script = @import("../Script.zig");
const comparing = @import("same.zig");

pub const Input = struct {
    /// Name of the files without extension, for messages.
    name: []const u8,
    text: []const u8,
    /// Read from the text.
    script: Script,
    compiled: []const u8,
    /// The text was edited since it was compiled: nothing is added to it.
    edited: bool = false,
    known: ?check.Known = null,
};

pub const Joined = struct {
    script: Script,
    /// Message for the operator; null if none.
    said: ?[]const u8 = null,
};

/// Seconds. The clock of the compiled file is coarser.
const same_time = 0.02;

const Pairing = struct {
    mine: []const Script.Cue,
    theirs: []const Script.Cue,

    pub fn same(pairing: Pairing, i: usize, k: usize) bool {
        return comparing.same(pairing.mine[i].action, pairing.theirs[k].action);
    }
};

/// Everything lives in `arena` or points into the input.
pub fn join(arena: std.mem.Allocator, input: Input) error{OutOfMemory}!Joined {
    if (input.edited) return .{ .script = input.script };
    const damaged = try arena.print("{s}.sf is damaged; the text is used", .{input.name});
    var records = Records.read(arena, input.compiled) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.TooShort, error.WrongMagic => return .{ .script = input.script, .said = damaged },
    };
    var mine: std.ArrayList(Script.Cue) = .empty;
    // For each cue of the script, how many of `mine` come before it.
    const places = try arena.alloc(usize, input.script.cues.len + 1);
    for (input.script.cues, places[0..input.script.cues.len]) |cue, *place| {
        place.* = mine.items.len;
        if (!comparing.leftOut(cue.action, cue.verb)) try mine.append(arena, cue);
    }
    places[input.script.cues.len] = mine.items.len;

    var compiled: Compiled = try .of(arena, records);
    var repaired = false;
    const partner = while (true) {
        const found = try align_.pairs(arena, mine.items.len, compiled.cues.len, Pairing{ .mine = mine.items, .theirs = compiled.cues });
        // A repaired name also changes the commands after it.
        records = try repair.record(arena, records, mine.items, compiled.cues, found) orelse break found;
        compiled = try .of(arena, records);
        repaired = true;
    };
    var weaver: Weaver = .{ .arena = arena, .input = input, .mine = mine.items, .theirs = compiled.cues, .partner = partner, .places = places };
    try weaver.weave();
    const said: ?[]const u8 = if (weaver.taken > 0)
        try arena.print("{s}: {d} command{s} missing or damaged in the text {s} taken from {s}.sf", .{
            input.name, weaver.taken, if (weaver.taken == 1) "" else "s", if (weaver.taken == 1) "is" else "are", input.name,
        })
    else if (repaired or !compiled.whole)
        damaged
    else if (weaver.differing > 0)
        try arena.print("{s}: the compiled file differs in {d} line{s}; the text is used", .{ input.name, weaver.differing, if (weaver.differing == 1) "" else "s" })
    else
        null;
    if (weaver.taken == 0) return .{ .script = input.script, .said = said };
    return .{ .script = .{ .cues = weaver.cues.items, .problems = weaver.problems.items, .files = input.script.files }, .said = said };
}

/// Goes through both in step. Between two matching commands is a stretch of
/// commands that do not match.
const Weaver = struct {
    arena: std.mem.Allocator,
    input: Input,
    mine: []const Script.Cue,
    theirs: []const Script.Cue,
    partner: []const ?u32,
    places: []const usize,
    cues: std.ArrayList(Script.Cue) = .empty,
    problems: std.ArrayList(Script.Problem) = .empty,
    /// The next problem of the text.
    problem: usize = 0,
    taken: usize = 0,
    differing: usize = 0,
    /// Lines that the Digistar compiler refused; found when needed.
    refused: ?std.AutoHashMapUnmanaged(u32, void) = null,
    /// How much later the compiled file is, and whether its clock counts, as it
    /// does after an include file missing from the text.
    offset: f64 = 0,
    theirs_count: bool = false,

    fn weave(weaver: *Weaver) error{OutOfMemory}!void {
        var i: usize = 0;
        var k: usize = 0;
        while (true) {
            const start = i;
            while (i < weaver.mine.len and weaver.partner[i] == null) i += 1;
            const met: usize = if (i < weaver.mine.len) weaver.partner[i].? else weaver.theirs.len;
            try weaver.stretch(start, i, k, met);
            if (i == weaver.mine.len) break;
            try weaver.meet(weaver.mine[i], weaver.theirs[met]);
            i += 1;
            k = met + 1;
        }
        for (weaver.input.script.problems[weaver.problem..]) |problem| try weaver.keepProblem(problem);
    }

    fn meet(weaver: *Weaver, my: Script.Cue, their: Script.Cue) error{OutOfMemory}!void {
        const offset = their.time - my.time;
        const span = if (my.until) |until| until - my.time else 0;
        const their_span = if (their.until) |until| until - their.time else 0;
        if (@abs(offset - weaver.offset) > same_time or @abs(span - their_span) > same_time) {
            if (!weaver.theirs_count) weaver.differing += 1;
        }
        weaver.offset = offset;
        try weaver.put(my);
    }

    fn put(weaver: *Weaver, my: Script.Cue) error{OutOfMemory}!void {
        var cue = my;
        if (weaver.theirs_count) {
            cue.time += weaver.offset;
            if (cue.until) |*until| until.* += weaver.offset;
        }
        try weaver.cues.append(weaver.arena, cue);
    }

    fn take(weaver: *Weaver, theirs: []const Script.Cue) error{OutOfMemory}!void {
        try weaver.cues.appendSlice(weaver.arena, theirs);
        weaver.taken += theirs.len;
    }

    fn keepProblem(weaver: *Weaver, problem: Script.Problem) error{OutOfMemory}!void {
        var kept = problem;
        kept.before = weaver.cues.items.len;
        try weaver.problems.append(weaver.arena, kept);
    }

    /// The problems of the text up to its command `to`.
    fn problemsUntil(weaver: *Weaver, to: usize) []const Script.Problem {
        const all = weaver.input.script.problems[weaver.problem..];
        var count: usize = 0;
        while (count < all.len and weaver.places[all[count].before] <= to) count += 1;
        weaver.problem += count;
        return all[0..count];
    }

    fn stretch(weaver: *Weaver, from: usize, to: usize, first: usize, last: usize) error{OutOfMemory}!void {
        const my = weaver.mine[from..to];
        const theirs = weaver.theirs[first..last];
        const problems = weaver.problemsUntil(to);
        for (problems, 0..) |problem, at| if (problem.err == error.IncludeNotFound) {
            return weaver.included(from, my, theirs, problems, at);
        };
        const cut_off = to == weaver.mine.len and my.len == 0 and theirs.len > 0 and problems.len <= 1 and !weaver.ended();
        if (cut_off) return weaver.take(theirs);

        // Line by line, if there are as many lines as commands.
        const paired = theirs.len == my.len + problems.len;
        var next: usize = 0;
        var given: usize = 0;
        for (my, from..) |cue, index| {
            while (next < problems.len and weaver.places[problems[next].before] <= index) : (next += 1) {
                try weaver.refusedLine(problems[next], if (paired) theirs[next + given] else null);
            }
            const their: ?Script.Cue = if (paired) theirs[next + given] else null;
            given += 1;
            if (their) |it| if (!cue.included and try repair.line(weaver.arena, weaver.input.text, cue.line, it.action)) {
                try weaver.take(&.{it});
                continue;
            };
            try weaver.put(cue);
            if (their != null or !try weaver.wasRefused(cue)) weaver.differing += 1;
        }
        for (problems[next..], next..) |problem, at| try weaver.refusedLine(problem, if (paired) theirs[at + given] else null);
        if (theirs.len > my.len and !paired) weaver.differing += theirs.len - my.len;
    }

    /// Handles an unreadable line and what may be its command.
    fn refusedLine(weaver: *Weaver, problem: Script.Problem, their: ?Script.Cue) error{OutOfMemory}!void {
        if (their) |it| {
            if (problem.file.len == 0 and try repair.line(weaver.arena, weaver.input.text, problem.line, it.action)) return weaver.take(&.{it});
            weaver.differing += 1;
        }
        try weaver.keepProblem(problem);
    }

    /// Keeps what the text has around the include; the extra commands of the
    /// compiled file are from the include.
    fn included(weaver: *Weaver, from: usize, my: []const Script.Cue, theirs: []const Script.Cue, problems: []const Script.Problem, at: usize) error{OutOfMemory}!void {
        const before = weaver.places[problems[at].before] - from;
        const after = my.len - before;
        const missing: []const Script.Cue = if (theirs.len > my.len) theirs[before .. theirs.len - after] else &.{};
        for (my[0..before]) |cue| try weaver.put(cue);
        try weaver.take(missing);
        if (missing.len > 0) weaver.theirs_count = true;
        for (my[before..]) |cue| try weaver.put(cue);
        for (problems) |problem| {
            if (problem.err != error.IncludeNotFound or missing.len == 0) try weaver.keepProblem(problem);
        }
    }

    fn ended(weaver: *const Weaver) bool {
        return weaver.mine.len > 0 and weaver.mine[weaver.mine.len - 1].action == .end;
    }

    fn wasRefused(weaver: *Weaver, cue: Script.Cue) error{OutOfMemory}!bool {
        if (cue.included) return false;
        if (weaver.refused == null) {
            weaver.refused = .empty;
            for (try check.check(weaver.arena, weaver.input.text, weaver.input.known)) |flaw| try weaver.refused.?.put(weaver.arena, flaw.line, {});
        }
        return weaver.refused.?.contains(cue.line);
    }
};
