//! Turns the rules of a time zone into the times at which its clocks were
//! changed, and will be. It reads them as the database's own compiler, zic,
//! does; its manual, zic(8), describes the format.
const std = @import("std");
const When = @import("when.zig").When;

/// A line on summer time: from the first year to the last, on such a day,
/// the clocks go to `save` seconds ahead of standard time.
pub const Rule = struct { name: []const u8, first: i64, last: i64, when: When, save: i64 };

pub const Saving = union(enum) {
    /// All the time so many seconds.
    fixed: i64,
    /// By the rules of this name.
    rules: []const u8,
};

pub const Until = struct { year: i64, when: When };

/// A line on a zone: how far its standard time is ahead of Universal Time,
/// until when.
pub const Era = struct { standard: i64, saving: Saving, until: ?Until };

pub const Change = struct { time: i64, offset: i64 };

/// The times are in order, and end in `last_year`. The rules are only those
/// of names that `eras` have, or others too.
pub fn changes(arena: std.mem.Allocator, eras: []const Era, rules: []const Rule, last_year: i64) error{OutOfMemory}![]const Change {
    var made: std.ArrayList(Change) = .empty;
    var due: std.ArrayList(Due) = .empty;
    // When the era began; the first always was.
    var begin: ?i64 = null;
    for (eras) |era| {
        const save = switch (era.saving) {
            .fixed => |save| blk: {
                if (begin) |time| try made.append(arena, .{ .time = time, .offset = era.standard + save });
                break :blk save;
            },
            .rules => |name| try seasons(arena, &made, &due, era, name, rules, begin, last_year),
        };
        if (era.until) |until| begin = universal(until.when.in(until.year), until.when, era.standard, save);
    }
    return inOrder(made.items);
}

const Due = struct { rule: *const Rule, time: i64 };

fn universal(time: i64, when: When, standard: i64, save: i64) i64 {
    return switch (when.clock) {
        .universal => time,
        .standard => time - standard,
        .wall => time - standard - save,
    };
}

/// The changes of an era that goes by rules. Returns what is saved at its
/// end.
fn seasons(arena: std.mem.Allocator, made: *std.ArrayList(Change), due: *std.ArrayList(Due), era: Era, name: []const u8, rules: []const Rule, begin: ?i64, last_year: i64) error{OutOfMemory}!i64 {
    var save: i64 = 0;
    // What holds when the era begins, by the rules before that.
    var at_begin = era.standard;
    var waiting = begin != null;
    var year: i64 = std.math.maxInt(i64);
    for (rules) |rule| if (std.mem.eql(u8, rule.name, name)) {
        year = @min(year, rule.first);
    };
    const end = if (era.until) |until| @min(until.year, last_year) else last_year;
    while (year <= end) : (year += 1) {
        due.clearRetainingCapacity();
        for (rules) |*rule| {
            if (rule.first <= year and year <= rule.last and std.mem.eql(u8, rule.name, name)) try due.append(arena, .{ .rule = rule, .time = rule.when.in(year) });
        }
        while (due.items.len > 0) {
            // Which is next depends on what is saved now.
            var next: usize = 0;
            var time: i64 = std.math.maxInt(i64);
            for (due.items, 0..) |it, i| {
                const there = universal(it.time, it.rule.when, era.standard, save);
                if (there < time) {
                    next = i;
                    time = there;
                }
            }
            const rule = due.swapRemove(next).rule;
            if (era.until) |until| if (time >= universal(until.when.in(until.year), until.when, era.standard, save)) break;
            save = rule.save;
            if (waiting) {
                if (time < begin.?) {
                    at_begin = era.standard + save;
                    continue;
                }
                if (time > begin.?) try made.append(arena, .{ .time = begin.?, .offset = at_begin });
                waiting = false;
            }
            try made.append(arena, .{ .time = time, .offset = era.standard + save });
        }
    }
    if (waiting) try made.append(arena, .{ .time = begin.?, .offset = at_begin });
    return save;
}

/// A change that by the clocks is not after the one before takes its place,
/// as when a zone and its summer time change together.
fn inOrder(made: []Change) []const Change {
    std.mem.sort(Change, made, {}, struct {
        fn before(_: void, a: Change, b: Change) bool {
            return a.time < b.time;
        }
    }.before);
    var count: usize = 0;
    for (made) |change| {
        if (count > 0) {
            const last = &made[count - 1];
            const earlier = if (count > 1) made[count - 2].offset else last.offset;
            if (change.time + last.offset <= last.time + earlier) {
                last.offset = change.offset;
                continue;
            }
            if (change.offset == last.offset) continue;
        }
        made[count] = change;
        count += 1;
    }
    return made[0..count];
}
