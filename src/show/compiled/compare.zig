//! Compares a command of a text with a compiled one. Numbers may differ by
//! rounding, and names by case.
const std = @import("std");
const act = @import("../Action.zig");
const ButtonBox = @import("../ButtonBox.zig");
const file_pairs = @import("../../file_pairs.zig");

const Action = act.Action;

/// Accepted by the compiler but left out: there is no record of it.
pub fn hasNoRecord(action: Action, verb: anytype) bool {
    return switch (action) {
        .depth => true,
        // The 16th button changes the level and cannot be programmed.
        .buttons => |it| switch (it) {
            .job => |job| job.number >= ButtonBox.count,
            .label => |label| label.number >= ButtonBox.count,
            .clear => |clear| clear.number >= ButtonBox.count,
            else => false,
        },
        else => verb == .make,
    };
}

/// Ignores the times.
pub fn same(text: Action, compiled: Action) bool {
    switch (compiled) {
        // The compiled file has only a number for a star, whatever its name was.
        .goto_star => |star| {
            const target = switch (text) {
                .goto_star => |it| it.target,
                .goto_object => |it| it.target,
                else => return false,
            };
            return equal(?[]const u8, target, star.target);
        },
        .face => |face| if (face.goal == .star) return text == .face and (text.face.goal == .star or text.face.goal == .object) and
            equal(?[]const u8, text.face.target, face.target),
        .star_report => |report| return text == .star_report and text.star_report.what == report.what,
        // The unit is not kept.
        .report => |report| return text == .report and text.report.what == report.what and equal(?[]const u8, text.report.target, report.target),
        // Nor are the words of a dial command.
        .dials => |dials| if (dials == .column) return text == .dials and text.dials == .column and text.dials.column.number == dials.column.number,
        .advance => |to| return text == .advance and file_pairs.near(text.advance.seconds, to.seconds),
        .showtime => |to| return text == .showtime and file_pairs.near(text.showtime.seconds, to.seconds),
        .date_step => |step| return text == .date_step and file_pairs.near(text.date_step.days, step.days),
        .pause => return text == .pause,
        else => {},
    }
    return equal(Action, text, compiled);
}

fn equal(comptime T: type, a: T, b: T) bool {
    switch (@typeInfo(T)) {
        .void => return true,
        .bool, .int, .@"enum" => return a == b,
        .float => return file_pairs.near(a, b),
        .optional => |it| {
            if (a == null or b == null) return a == null and b == null;
            return equal(it.child, a.?, b.?);
        },
        .array => |it| {
            if (it.child != f64) {
                for (a, b) |x, y| if (!equal(it.child, x, y)) return false;
                return true;
            }
            var size: f64 = 0;
            for (a, b) |x, y| size = @max(size, @abs(x), @abs(y));
            for (a, b) |x, y| if (!file_pairs.nearFor(x, y, size)) return false;
            return true;
        },
        .pointer => |it| {
            if (it.child == u8) return std.ascii.eqlIgnoreCase(std.mem.trimEnd(u8, a, " "), std.mem.trimEnd(u8, b, " "));
            if (a.len != b.len) return false;
            for (a, b) |x, y| if (!equal(it.child, x, y)) return false;
            return true;
        },
        .@"struct" => |it| {
            inline for (it.field_names) |name| if (!equal(@FieldType(T, name), @field(a, name), @field(b, name))) return false;
            return true;
        },
        .@"union" => {
            if (std.meta.activeTag(a) != std.meta.activeTag(b)) return false;
            switch (a) {
                inline else => |value, tag| return equal(@TypeOf(value), value, @field(b, @tagName(tag))),
            }
        },
        else => comptime unreachable,
    }
}
