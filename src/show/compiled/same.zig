//! Whether a command of a text and a compiled one are the same. Numbers
//! may differ by their rounding, and names by their case.
const std = @import("std");
const act = @import("../Action.zig");
const ButtonBox = @import("../ButtonBox.zig");
const twins = @import("../../twins.zig");

const Action = act.Action;

/// What the compiler took and left out: there is no record of it.
pub fn leftOut(action: Action, verb: anytype) bool {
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

/// The times are not looked at.
pub fn same(text: Action, compiled: Action) bool {
    switch (compiled) {
        // A star is a number there, whatever it was called.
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
        // Nor the words of a dial's command.
        .dials => |dials| if (dials == .column) return text == .dials and text.dials == .column and text.dials.column.number == dials.column.number,
        .advance => |to| return text == .advance and twins.near(text.advance.seconds, to.seconds),
        .showtime => |to| return text == .showtime and twins.near(text.showtime.seconds, to.seconds),
        .date_step => |step| return text == .date_step and twins.near(text.date_step.days, step.days),
        .pause => return text == .pause,
        else => {},
    }
    return equal(Action, text, compiled);
}

fn equal(comptime T: type, a: T, b: T) bool {
    switch (@typeInfo(T)) {
        .void => return true,
        .bool, .int, .@"enum" => return a == b,
        .float => return twins.near(a, b),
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
            for (a, b) |x, y| if (!twins.nearFor(x, y, size)) return false;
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
