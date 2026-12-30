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
    message: ?[]const u8 = null,
};

/// Seconds. The clock of the compiled file is coarser.
const time_tolerance = 0.02;

const Pairing = struct {
    text_cues: []const Script.Cue,
    compiled_cues: []const Script.Cue,

    pub fn same(pairing: Pairing, i: usize, k: usize) bool {
        return comparing.same(pairing.text_cues[i].action, pairing.compiled_cues[k].action);
    }
};

/// Everything lives in `arena` or points into the input.
pub fn join(arena: std.mem.Allocator, input: Input) error{OutOfMemory}!Joined {
    if (input.edited) return .{ .script = input.script };
    const damaged = try arena.print("{s}.sf is damaged; the text is used", .{input.name});
    var records = Records.read(arena, input.compiled) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.TooShort, error.WrongMagic => return .{ .script = input.script, .message = damaged },
    };
    var text_cues: std.ArrayList(Script.Cue) = .empty;
    // For each cue of the script, how many of `text_cues` come before it.
    const places = try arena.alloc(usize, input.script.cues.len + 1);
    for (input.script.cues, places[0..input.script.cues.len]) |cue, *place| {
        place.* = text_cues.items.len;
        if (!comparing.hasNoRecord(cue.action, cue.verb)) try text_cues.append(arena, cue);
    }
    places[input.script.cues.len] = text_cues.items.len;

    var compiled: Compiled = try .of(arena, records);
    var repaired = false;
    const partner = while (true) {
        const found = try align_.pairs(arena, text_cues.items.len, compiled.cues.len, Pairing{ .text_cues = text_cues.items, .compiled_cues = compiled.cues });
        // A repaired name also changes the commands after it.
        records = try repair.record(arena, records, text_cues.items, compiled.cues, found) orelse break found;
        compiled = try .of(arena, records);
        repaired = true;
    };
    var weaver: Weaver = .{ .arena = arena, .input = input, .text_cues = text_cues.items, .compiled_cues = compiled.cues, .partner = partner, .places = places };
    try weaver.weave();
    const message: ?[]const u8 = if (weaver.compiled_used > 0)
        try arena.print("{s}: {d} command{s} missing or damaged in the text {s} taken from {s}.sf", .{
            input.name, weaver.compiled_used, if (weaver.compiled_used == 1) "" else "s", if (weaver.compiled_used == 1) "is" else "are", input.name,
        })
    else if (repaired or !compiled.complete)
        damaged
    else if (weaver.differing > 0)
        try arena.print("{s}: the compiled file differs in {d} line{s}; the text is used", .{ input.name, weaver.differing, if (weaver.differing == 1) "" else "s" })
    else
        null;
    if (weaver.compiled_used == 0) return .{ .script = input.script, .message = message };
    return .{ .script = .{ .cues = weaver.cues.items, .problems = weaver.problems.items, .files = input.script.files }, .message = message };
}

/// Goes through both in step. Between two matching commands is a stretch of
/// commands that do not match.
const Weaver = struct {
    arena: std.mem.Allocator,
    input: Input,
    text_cues: []const Script.Cue,
    compiled_cues: []const Script.Cue,
    partner: []const ?u32,
    places: []const usize,
    cues: std.ArrayList(Script.Cue) = .empty,
    problems: std.ArrayList(Script.Problem) = .empty,
    /// The next problem of the text.
    problem: usize = 0,
    compiled_used: usize = 0,
    differing: usize = 0,
    /// Lines that the Digistar compiler refused; found when needed.
    refused: ?std.AutoHashMapUnmanaged(u32, void) = null,
    /// How much later the compiled file is, and whether its clock counts, as it
    /// does after an include file missing from the text.
    offset: f64 = 0,
    use_compiled_clock: bool = false,

    fn weave(weaver: *Weaver) error{OutOfMemory}!void {
        var i: usize = 0;
        var k: usize = 0;
        while (true) {
            const start = i;
            while (i < weaver.text_cues.len and weaver.partner[i] == null) i += 1;
            const matched: usize = if (i < weaver.text_cues.len) weaver.partner[i].? else weaver.compiled_cues.len;
            try weaver.mergeUnmatched(start, i, k, matched);
            if (i == weaver.text_cues.len) break;
            try weaver.addMatched(weaver.text_cues[i], weaver.compiled_cues[matched]);
            i += 1;
            k = matched + 1;
        }
        for (weaver.input.script.problems[weaver.problem..]) |problem| try weaver.keepProblem(problem);
    }

    fn addMatched(weaver: *Weaver, text_cue: Script.Cue, compiled_cue: Script.Cue) error{OutOfMemory}!void {
        const offset = compiled_cue.time - text_cue.time;
        const span = if (text_cue.until) |until| until - text_cue.time else 0;
        const compiled_span = if (compiled_cue.until) |until| until - compiled_cue.time else 0;
        if (@abs(offset - weaver.offset) > time_tolerance or @abs(span - compiled_span) > time_tolerance) {
            if (!weaver.use_compiled_clock) weaver.differing += 1;
        }
        weaver.offset = offset;
        try weaver.addTextCue(text_cue);
    }

    fn addTextCue(weaver: *Weaver, text_cue: Script.Cue) error{OutOfMemory}!void {
        var cue = text_cue;
        if (weaver.use_compiled_clock) {
            cue.time += weaver.offset;
            if (cue.until) |*until| until.* += weaver.offset;
        }
        try weaver.cues.append(weaver.arena, cue);
    }

    fn addCompiledCues(weaver: *Weaver, compiled_cues: []const Script.Cue) error{OutOfMemory}!void {
        try weaver.cues.appendSlice(weaver.arena, compiled_cues);
        weaver.compiled_used += compiled_cues.len;
    }

    fn keepProblem(weaver: *Weaver, problem: Script.Problem) error{OutOfMemory}!void {
        var kept = problem;
        kept.cues_before = weaver.cues.items.len;
        try weaver.problems.append(weaver.arena, kept);
    }

    /// The problems of the text up to its command `to`.
    fn problemsUntil(weaver: *Weaver, to: usize) []const Script.Problem {
        const all = weaver.input.script.problems[weaver.problem..];
        var count: usize = 0;
        while (count < all.len and weaver.places[all[count].cues_before] <= to) count += 1;
        weaver.problem += count;
        return all[0..count];
    }

    fn mergeUnmatched(weaver: *Weaver, from: usize, to: usize, first: usize, last: usize) error{OutOfMemory}!void {
        const text_cues = weaver.text_cues[from..to];
        const compiled_cues = weaver.compiled_cues[first..last];
        const problems = weaver.problemsUntil(to);
        for (problems, 0..) |problem, at| if (problem.err == error.IncludeNotFound) {
            return weaver.mergeInclude(from, text_cues, compiled_cues, problems, at);
        };
        const cut_off = to == weaver.text_cues.len and text_cues.len == 0 and compiled_cues.len > 0 and problems.len <= 1 and !weaver.ended();
        if (cut_off) return weaver.addCompiledCues(compiled_cues);

        // Line by line, if there are as many lines as commands.
        const paired = compiled_cues.len == text_cues.len + problems.len;
        var next: usize = 0;
        var given: usize = 0;
        for (text_cues, from..) |cue, index| {
            while (next < problems.len and weaver.places[problems[next].cues_before] <= index) : (next += 1) {
                try weaver.refusedLine(problems[next], if (paired) compiled_cues[next + given] else null);
            }
            const compiled_cue: ?Script.Cue = if (paired) compiled_cues[next + given] else null;
            given += 1;
            if (compiled_cue) |it| if (!cue.included and try repair.line(weaver.arena, weaver.input.text, cue.line, it.action)) {
                try weaver.addCompiledCues(&.{it});
                continue;
            };
            try weaver.addTextCue(cue);
            if (compiled_cue != null or !try weaver.wasRefused(cue)) weaver.differing += 1;
        }
        for (problems[next..], next..) |problem, at| try weaver.refusedLine(problem, if (paired) compiled_cues[at + given] else null);
        if (compiled_cues.len > text_cues.len and !paired) weaver.differing += compiled_cues.len - text_cues.len;
    }

    /// Handles an unreadable line and what may be its command.
    fn refusedLine(weaver: *Weaver, problem: Script.Problem, compiled_cue: ?Script.Cue) error{OutOfMemory}!void {
        if (compiled_cue) |it| {
            if (problem.file.len == 0 and try repair.line(weaver.arena, weaver.input.text, problem.line, it.action)) return weaver.addCompiledCues(&.{it});
            weaver.differing += 1;
        }
        try weaver.keepProblem(problem);
    }

    /// Keeps what the text has around the include; the extra commands of the
    /// compiled file are from the include.
    fn mergeInclude(weaver: *Weaver, from: usize, text_cues: []const Script.Cue, compiled_cues: []const Script.Cue, problems: []const Script.Problem, at: usize) error{OutOfMemory}!void {
        const before = weaver.places[problems[at].cues_before] - from;
        const after = text_cues.len - before;
        const missing: []const Script.Cue = if (compiled_cues.len > text_cues.len) compiled_cues[before .. compiled_cues.len - after] else &.{};
        for (text_cues[0..before]) |cue| try weaver.addTextCue(cue);
        try weaver.addCompiledCues(missing);
        if (missing.len > 0) weaver.use_compiled_clock = true;
        for (text_cues[before..]) |cue| try weaver.addTextCue(cue);
        for (problems) |problem| {
            if (problem.err != error.IncludeNotFound or missing.len == 0) try weaver.keepProblem(problem);
        }
    }

    fn ended(weaver: *const Weaver) bool {
        return weaver.text_cues.len > 0 and weaver.text_cues[weaver.text_cues.len - 1].action == .end;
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
