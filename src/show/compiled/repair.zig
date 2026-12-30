//! Finds the byte that has lost a bit (`file_pairs.lost_bit`) by comparing
//! with the other file of the pair.
const std = @import("std");
const lex = @import("../lex.zig");
const parser = @import("../parse.zig");
const read = @import("read.zig");
const same = @import("compare.zig").same;
const file_pairs = @import("../../file_pairs.zig");
const Action = @import("../Action.zig").Action;
const Names = @import("Names.zig");
const Records = @import("Records.zig");
const Script = @import("../Script.zig");

const max_line_length = 256;

/// Whether line `number`, from 1, gives `expected` once one byte has its bit
/// restored.
pub fn line(arena: std.mem.Allocator, text: []const u8, number: usize, expected: Action) error{OutOfMemory}!bool {
    var lines = std.mem.splitScalar(u8, text, '\n');
    for (1..number) |_| _ = lines.next();
    const raw = lines.next() orelse return false;
    if (raw.len > max_line_length) return false;
    var copy: [max_line_length]u8 = undefined;
    @memcpy(copy[0..raw.len], raw);
    for (copy[0..raw.len]) |*byte| {
        if (byte.* & file_pairs.lost_bit != 0) continue;
        byte.* |= file_pairs.lost_bit;
        defer byte.* &= ~@as(u8, file_pairs.lost_bit);
        const parsed = parser.parse(try lex.split(arena, copy[0..raw.len])) catch continue;
        if (same(parsed.action, expected)) return true;
    }
    return false;
}

/// The records with the first one repaired that then matches the text; null
/// if there is none. `compiled_cues` are the commands of the records; `partner` maps
/// the commands of the text to them.
pub fn record(arena: std.mem.Allocator, records: Records, text_cues: []const Script.Cue, compiled_cues: []const Script.Cue, partner: []const ?u32) error{OutOfMemory}!?Records {
    var names: ?Names = null;
    var i: usize = 0;
    var k: usize = 0;
    while (i < text_cues.len) : (i += 1) {
        if (partner[i]) |matched| {
            k = matched + 1;
            continue;
        }
        const start = i;
        while (i < text_cues.len and partner[i] == null) i += 1;
        const matched = if (i < text_cues.len) partner[i].? else compiled_cues.len;
        defer {
            k = matched + 1;
        }
        // Commands can be matched up only if there are equally many.
        if (matched < k or matched - k != i - start) continue;
        for (text_cues[start..i], compiled_cues[k..matched]) |cue, compiled_cue| {
            const at = compiled_cue.line - 1;
            if (names == null) names = try collectNames(arena, records);
            const repaired = try repairRecordBytes(arena, &names.?, records.list[at], cue.action) orelse continue;
            const list = try arena.dupe([]const u8, records.list);
            list[at] = repaired;
            return .{ .list = list, .complete = records.complete, .gaps = records.gaps };
        }
    }
    return null;
}

fn collectNames(arena: std.mem.Allocator, records: Records) error{OutOfMemory}!Names {
    var names: Names = .{};
    for (records.list) |it| _ = read.read(arena, &names, it) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.UnknownCommand, error.UnknownObject => continue,
    };
    return names;
}

fn repairRecordBytes(arena: std.mem.Allocator, names: *Names, damaged: []const u8, expected: Action) error{OutOfMemory}!?[]const u8 {
    const copy = try arena.dupe(u8, damaged);
    // The length, time, and command are right, or it would be no record.
    for (copy[16..]) |*byte| {
        if (byte.* & file_pairs.lost_bit != 0) continue;
        byte.* |= file_pairs.lost_bit;
        if (read.read(arena, names, copy)) |found| {
            if (same(expected, found.action)) return copy;
        } else |err| if (err == error.OutOfMemory) return error.OutOfMemory;
        byte.* &= ~@as(u8, file_pairs.lost_bit);
    }
    // Trying may have changed a declared name; restore it.
    _ = read.read(arena, names, damaged) catch |err| if (err == error.OutOfMemory) return error.OutOfMemory;
    return null;
}
