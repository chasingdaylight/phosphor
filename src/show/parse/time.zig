//! Reads the commands about the date and show time.
const std = @import("std");
const act = @import("../Action.zig");
const calendar = @import("../calendar.zig");
const physical = @import("../../constants/physical.zig");
const lex = @import("../lex.zig");
const value = @import("../value.zig");
const Cursor = @import("Cursor.zig");

const Action = act.Action;
const Error = Cursor.Error;

/// A number of days, or of years if followed by `y` or a longer prefix of
/// `years`.
fn days(cursor: *Cursor) Error!f64 {
    const word = try cursor.consume(.number, &.{});
    const digits = std.mem.trimEnd(u8, word, std.ascii.letters);
    const count = value.number(digits) orelse return error.BadValue;
    const unit = word[digits.len..];
    const years = if (unit.len > 0)
        std.ascii.startsWithIgnoreCase("years", unit)
    else
        cursor.accept("years");
    if (years) return count * physical.days_per_gregorian_year;
    if (unit.len > 0 and !std.ascii.startsWithIgnoreCase("days", unit)) return error.BadValue;
    if (unit.len == 0) _ = cursor.accept("days");
    return count;
}

pub fn date(cursor: *Cursor, line: lex.Line) Error!Action {
    if (cursor.accept("rate")) {
        return .{ .set = .{ .prop = .date_rate, .value = .{ try days(cursor), 0, 0 }, .relative = line.option(.relative) != null } };
    }
    if (cursor.accept("step")) {
        const step = try days(cursor);
        const clock = line.option(.clock) orelse return .{ .date_step = .{ .days = step, .every = null } };
        cursor.last = if (clock.args.len > 0) clock.args[0] else null;
        const every = lex.parseTime(cursor.last orelse return error.MissingWord) orelse return error.BadValue;
        return if (every.seconds > 0) .{ .date_step = .{ .days = step, .every = every.seconds } } else error.BadValue;
    }
    if (cursor.accept("now")) return .date_now;
    // Midnight if no time is given.
    if (cursor.accept("today")) return .{ .date_today = if (cursor.atEnd()) 0 else try cursor.angle() };
    const written = cursor.remaining(.number);
    if (written.len == 1) {
        if (value.number(written[0])) |jed| return .{ .set = .{ .prop = .date, .value = .{ jed, 0, 0 } } };
    }
    cursor.last = if (written.len > 0) written[0] else return error.MissingWord;
    const jd = calendar.julianDate(written) orelse return error.BadValue;
    return .{ .set = .{ .prop = .date, .value = .{ jd, 0, 0 } } };
}

pub fn diurnal(cursor: *Cursor, line: lex.Line) Error!Action {
    return .{ .set = .{ .prop = .diurnal, .value = .{ try cursor.number(), 0, 0 }, .relative = line.option(.relative) != null } };
}

/// `/wait` waits for a time code or the operator; without a time code, it is
/// the same as `/pause`.
pub fn forward(cursor: *Cursor, line: lex.Line) Error!act.Forward {
    return .{ .seconds = try cursor.seconds(), .hold = line.option(.pause) != null or line.option(.wait) != null };
}

pub fn synchronize(cursor: *Cursor, line: lex.Line) Error!act.Synchronize {
    if (!cursor.atEnd() and std.ascii.isAlphabetic(cursor.words[cursor.at][0])) {
        return .{ .mode = try cursor.keyword(@FieldType(act.Synchronize, "mode")) };
    }
    return .{ .at = .{ .code = try cursor.seconds(), .wait = line.option(.wait) != null } };
}
