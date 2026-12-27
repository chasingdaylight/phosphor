//! Finds the byte that has lost a bit (`twins.lost_bit`), by what the
//! other file of the two says.
const std = @import("std");
const lex = @import("../lex.zig");
const parser = @import("../parse.zig");
const read = @import("read.zig");
const same = @import("same.zig").same;
const twins = @import("../../twins.zig");
const Action = @import("../Action.zig").Action;
const Names = @import("Names.zig");
const Records = @import("Records.zig");
const Script = @import("../Script.zig");

const longest_line = 256;

/// Whether the line of that number, from 1, gives `wanted` once one byte
/// has its bit again.
pub fn line(arena: std.mem.Allocator, text: []const u8, number: usize, wanted: Action) error{OutOfMemory}!bool {
    var lines = std.mem.splitScalar(u8, text, '\n');
    for (1..number) |_| _ = lines.next();
    const raw = lines.next() orelse return false;
    if (raw.len > longest_line) return false;
    var copy: [longest_line]u8 = undefined;
    @memcpy(copy[0..raw.len], raw);
    for (copy[0..raw.len]) |*byte| {
        if (byte.* & twins.lost_bit != 0) continue;
        byte.* |= twins.lost_bit;
        defer byte.* &= ~@as(u8, twins.lost_bit);
        const parsed = parser.parse(try lex.split(arena, copy[0..raw.len])) catch continue;
        if (same(parsed.action, wanted)) return true;
    }
    return false;
}

/// The records with the first one mended that then says what the text
/// does; null if there is none. `theirs` are the commands of the records
/// and `partner` which of them those of the text are.
pub fn record(arena: std.mem.Allocator, records: Records, mine: []const Script.Cue, theirs: []const Script.Cue, partner: []const ?u32) error{OutOfMemory}!?Records {
    var names: ?Names = null;
    var i: usize = 0;
    var k: usize = 0;
    while (i < mine.len) : (i += 1) {
        if (partner[i]) |met| {
            k = met + 1;
            continue;
        }
        const start = i;
        while (i < mine.len and partner[i] == null) i += 1;
        const met = if (i < mine.len) partner[i].? else theirs.len;
        defer {
            k = met + 1;
        }
        // Only line by line can it be told which two belong together.
        if (met < k or met - k != i - start) continue;
        for (mine[start..i], theirs[k..met]) |cue, their| {
            const at = their.line - 1;
            if (names == null) names = try declared(arena, records);
            const mended = try oneOf(arena, &names.?, records.list[at], cue.action) orelse continue;
            const list = try arena.dupe([]const u8, records.list);
            list[at] = mended;
            return .{ .list = list, .whole = records.whole, .gaps = records.gaps };
        }
    }
    return null;
}

fn declared(arena: std.mem.Allocator, records: Records) error{OutOfMemory}!Names {
    var names: Names = .{};
    for (records.list) |it| _ = read.read(arena, &names, it) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.UnknownCommand, error.UnknownObject => continue,
    };
    return names;
}

fn oneOf(arena: std.mem.Allocator, names: *Names, damaged: []const u8, wanted: Action) error{OutOfMemory}!?[]const u8 {
    const copy = try arena.dupe(u8, damaged);
    // The length, the time and the command are right, or it were no record.
    for (copy[16..]) |*byte| {
        if (byte.* & twins.lost_bit != 0) continue;
        byte.* |= twins.lost_bit;
        if (read.read(arena, names, copy)) |found| {
            if (same(wanted, found.action)) return copy;
        } else |err| if (err == error.OutOfMemory) return error.OutOfMemory;
        byte.* &= ~@as(u8, twins.lost_bit);
    }
    // A declaration was put among the names.
    _ = read.read(arena, names, damaged) catch |err| if (err == error.OutOfMemory) return error.OutOfMemory;
    return null;
}
