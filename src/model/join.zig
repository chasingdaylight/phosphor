//! Combines the text of a model with its compiled file. The text wins
//! (`file_pairs.preferred`); if it cannot be read, or has one damaged digit,
//! the compiled file fills in.
const std = @import("std");
const physical = @import("../constants/physical.zig");
const file_pairs = @import("../file_pairs.zig");
const vl = @import("vl.zig");
const vla = @import("vla.zig");
const Model = @import("Model.zig");

pub const Joined = struct {
    /// Null if neither can be read.
    model: ?Model,
    /// For the operator, in the arena; null if there is nothing to report.
    said: ?[]const u8 = null,
};

/// If more records than this differ, it is not damage.
const most_repaired = 3;

/// `name` is shared by both files, without an extension. `edited`: the text
/// is newer than the compiled file, so nothing is put into it.
pub fn join(gpa: std.mem.Allocator, arena: std.mem.Allocator, name: []const u8, text: ?[]const u8, compiled: ?[]const u8, edited: bool) error{OutOfMemory}!Joined {
    const their_bytes = compiled orelse return .{ .model = try vla.parse(gpa, text orelse return .{ .model = null }) };
    const my_text = text orelse return alone(gpa, arena, name, their_bytes);
    var report: vla.Report = .{};
    defer report.unreadable.deinit(gpa);
    var mine = try vla.parseWith(gpa, my_text, .{}, &report);
    errdefer mine.deinit();
    if (edited) return .{ .model = mine };
    var theirs = try readCompiled(gpa, their_bytes) orelse {
        if (mine.records.len > 0) return .{ .model = mine, .said = try arena.print("{s}.vl is damaged; the text is used", .{name}) };
        const said = try arena.print("{s}: neither the text nor {s}.vl can be read", .{ name, name });
        mine.deinit();
        return .{ .model = null, .said = said };
    };
    errdefer theirs.deinit();

    var differing = compare(&mine, &theirs);
    var other_hand = false;
    if (!report.says_coordinates and differing.count > 0) {
        var right = try vla.parseWith(gpa, my_text, .{ .left = false }, null);
        const found = compare(&right, &theirs);
        other_hand = found.count < differing.count;
        if (other_hand) {
            std.mem.swap(Model, &mine, &right);
            differing = found;
        }
        right.deinit();
    }
    if (file_pairs.preferred(!isBroken(my_text, &mine, &theirs, report, differing), true) == .compiled) {
        const said = try arena.print("{s}: the text cannot be read whole; {s}.vl is used", .{ name, name });
        mine.deinit();
        return .{ .model = theirs, .said = said };
    }
    defer theirs.deinit();
    if (differing.count == 0) return .{ .model = mine, .said = if (other_hand)
        try arena.print("{s}: the text does not say its coordinates; they are as in {s}.vl", .{ name, name })
    else
        null };
    if (mine.records.len == theirs.records.len and differing.count <= most_repaired) switch (try repair(arena, my_text, &mine, &theirs, differing, report)) {
        .none => {},
        .text => return .{ .model = mine, .said = try arena.print("{s}: a damaged number in the text is taken from {s}.vl", .{ name, name }) },
        .compiled => return .{ .model = mine, .said = try arena.print("{s}.vl is damaged; the text is used", .{name}) },
    };
    return .{ .model = mine, .said = try arena.print("{s}: the compiled file differs; the text is used", .{name}) };
}

fn alone(gpa: std.mem.Allocator, arena: std.mem.Allocator, name: []const u8, bytes: []const u8) error{OutOfMemory}!Joined {
    if (try readCompiled(gpa, bytes)) |model| return .{ .model = model };
    return .{ .model = null, .said = try arena.print("{s}.vl is damaged, and there is no text", .{name}) };
}

fn readCompiled(gpa: std.mem.Allocator, bytes: []const u8) error{OutOfMemory}!?Model {
    return vl.parse(gpa, bytes) catch |err| switch (err) {
        error.OutOfMemory => error.OutOfMemory,
        else => null,
    };
}

const Differing = struct {
    /// Records that differ or that only one file has.
    count: usize = 0,
    first: [most_repaired]usize = undefined,

    fn add(differing: *Differing, index: usize) void {
        if (differing.count < most_repaired) differing.first[differing.count] = index;
        differing.count += 1;
    }
};

fn compare(mine: *const Model, theirs: *const Model) Differing {
    var result: Differing = .{};
    const both = @min(mine.records.len, theirs.records.len);
    const cued = mine.depth_cue != 0 or theirs.depth_cue != 0;
    for (mine.records[0..both], theirs.records[0..both], 0..) |a, b, i| {
        if (!sameRecord(a, b, cued)) result.add(i);
    }
    result.count += @max(mine.records.len, theirs.records.len) - both;
    return result;
}

fn sameRecord(a: Model.Record, b: Model.Record, cued: bool) bool {
    if (a.kind != b.kind or (a.delta == null) != (b.delta == null)) return false;
    if (!samePlace(a.point.pos, b.point.pos) or !sameLight(a.point.brightness, b.point.brightness, cued)) return false;
    const change = a.delta orelse return true;
    return samePlace(change.pos, b.delta.?.pos) and (cued or file_pairs.near(change.brightness, b.delta.?.brightness));
}

fn samePlace(a: [3]f64, b: [3]f64) bool {
    return file_pairs.near(a[0], b[0]) and file_pairs.near(a[1], b[1]) and file_pairs.near(a[2], b[2]);
}

/// The compiler clamps brightness to 0 to 1. In depth-cued models it is not
/// compared: the compiled file stores the light, and converting that back is
/// not exact.
fn sameLight(a: f32, b: f32, cued: bool) bool {
    return cued or file_pairs.near(std.math.clamp(a, 0, 1), b);
}

/// Whether the text has lost records that the compiled file has. Garbage that
/// the compiler skipped too is no loss.
fn isBroken(text: []const u8, mine: *const Model, theirs: *const Model, report: vla.Report, differing: Differing) bool {
    if (theirs.records.len <= mine.records.len) return false;
    if (mine.records.len == 0 or report.unreadable.items.len > 0) return true;
    // Cut off: the same as far as it goes, except perhaps the last number.
    const missing = theirs.records.len - mine.records.len;
    const last = text[text.len - 1];
    return last != '\n' and last != '\r' and last != 0x1A and differing.count <= missing + 1;
}

const Fault = enum { none, text, compiled };

/// Looks for a single lost bit that explains each difference. What the text
/// has lost is put into `mine`.
fn repair(arena: std.mem.Allocator, text: []const u8, mine: *Model, theirs: *const Model, differing: Differing, report: vla.Report) error{OutOfMemory}!Fault {
    var fault: Fault = .none;
    for (differing.first[0..differing.count]) |index| {
        const a = &mine.records[index];
        const b = theirs.records[index];
        if (restoredCompiled(a.*, b)) {
            if (fault == .none) fault = .compiled;
        } else if (try restoredText(arena, text, mine, index, b, report)) {
            a.* = b;
            fault = .text;
        } else return .none;
    }
    return fault;
}

/// Whether the compiled record matches the text but for one lost bit.
fn restoredCompiled(a: Model.Record, b: Model.Record) bool {
    if (a.kind != b.kind or (a.delta == null) != (b.delta == null)) return false;
    var off: usize = 0;
    for ([_]?Model.Point{ a.point, a.delta }, [_]?Model.Point{ b.point, b.delta }, 0..) |my, their, which| {
        const x = my orelse continue;
        const y = their orelse continue;
        for (x.pos, y.pos) |p, q| {
            if (file_pairs.near(p, q)) continue;
            if (!lostOne(@floatCast(q * physical.light_year), p * physical.light_year)) return false;
            off += 1;
        }
        const light = if (which == 0) std.math.clamp(x.brightness, 0, 1) else x.brightness;
        if (file_pairs.near(light, y.brightness)) continue;
        if (!lostOne(y.brightness, light)) return false;
        off += 1;
    }
    return off == 1;
}

fn lostOne(stored: f32, right: f64) bool {
    const bits: u32 = @bitCast(stored);
    for (0..4) |i| {
        const bit = @as(u32, file_pairs.lost_bit) << @intCast(8 * i);
        if (bits & bit == 0 and file_pairs.near(@as(f32, @bitCast(bits | bit)), right)) return true;
    }
    return false;
}

/// Whether the lines of one record match the compiled one but for one lost
/// bit.
fn restoredText(arena: std.mem.Allocator, text: []const u8, mine: *const Model, index: usize, their: Model.Record, report: vla.Report) error{OutOfMemory}!bool {
    if (report.unreadable.items.len > 0) return false;
    const step: usize = report.lines / @max(mine.records.len, 1);
    if (step == 0) return false;
    // Only the settings and these lines.
    var piece: std.ArrayList(u8) = .empty;
    var settings: usize = 0;
    var lines: vla.LineReader = .init(text);
    var count: usize = 0;
    while (lines.next()) |each| switch (each) {
        .set => |line| {
            try piece.appendSlice(arena, line);
            try piece.append(arena, '\n');
            settings = piece.items.len;
        },
        .data => |line| {
            if (count >= (index + 1) * step) break;
            if (count >= index * step) {
                try piece.appendSlice(arena, line);
                try piece.append(arena, '\n');
            }
            count += 1;
        },
    };
    for (piece.items[settings..]) |*byte| {
        if (byte.* & file_pairs.lost_bit != 0) continue;
        byte.* |= file_pairs.lost_bit;
        defer byte.* &= ~@as(u8, file_pairs.lost_bit);
        var model = try vla.parse(arena, piece.items);
        defer model.deinit();
        if (model.records.len != 1) continue;
        // Alone, it is the first point, which is always a move.
        model.records[0].kind = mine.records[index].kind;
        if (sameRecord(model.records[0], their, mine.depth_cue != 0)) return true;
    }
    return false;
}
