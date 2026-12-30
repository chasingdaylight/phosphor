//! Reads `show`, which tells the operator or the audience something, and
//! `clear`.
const std = @import("std");
const act = @import("../Action.zig");
const lex = @import("../lex.zig");
const value = @import("../value.zig");
const keywords = @import("../keywords.zig");
const Cursor = @import("Cursor.zig");

const Action = act.Action;
const Error = Cursor.Error;

const ShowKeyword = enum {
    all,
    backaway,
    bayer,
    blink,
    bodies,
    brightness,
    bs,
    cartesian,
    celestial,
    date,
    declination,
    definition,
    directory,
    distance,
    dm,
    draw,
    english,
    flamsteed,
    galactic,
    gc,
    globals,
    hd,
    inertial,
    info,
    jed,
    locals,
    memberships,
    message,
    obstinate,
    parallax,
    parent,
    precess,
    ra,
    resultant,
    sao,
    scale,
    showtime,
    spectral,
    spherical,
    starnumber,
    stellar,
    synchronize,
    trails,
    update,
    vmag,
    zenith,
};

/// The dome slot, if there is a `/dome`.
fn slot(cursor: *Cursor, line: lex.Line) Error!?u8 {
    const option = line.option(.dome) orelse return null;
    // Without a number, it is ignored.
    cursor.last = if (option.args.len > 0) option.args[0] else return null;
    const number = value.number(cursor.last.?) orelse return error.BadValue;
    return if (number >= 0 and number <= 255) @intFromFloat(number) else error.BadValue;
}

pub fn clear(cursor: *Cursor, line: lex.Line) Error!Action {
    return .{ .clear = try slot(cursor, line) };
}

pub fn show(cursor: *Cursor, line: lex.Line) Error!Action {
    // Before `star`, `par` can only be `parallax`.
    if (line.words.len > 2 and std.ascii.eqlIgnoreCase(line.words[2], "star")) {
        return .{ .star_report = .{ .what = try cursor.keyword(act.StarReport), .star = try starOf(cursor), .dome = try slot(cursor, line) } };
    }
    // A quote may be glued to nothing. An unknown form is no error, since none
    // of them changes the picture.
    const kind = cursor.keyword(ShowKeyword) catch return .ignored;
    if (kind == .message) {
        const quoted = try cursor.next();
        return .{ .message = .{ .text = if (quoted[0] == '\'') quoted[1..] else quoted, .dome = try slot(cursor, line) } };
    }
    const dome = try slot(cursor, line);
    const stage_report = std.meta.stringToEnum(act.Report, @tagName(kind)) orelse {
        const what = std.meta.stringToEnum(act.StarReport, @tagName(kind)).?;
        return .{ .star_report = .{ .what = what, .star = try starOf(cursor), .dome = dome } };
    };
    const what: act.Report = if (stage_report == .date and cursor.accept("rate")) .date_rate else stage_report;
    const unit: ?[]const u8 = switch (what) {
        .backaway, .cartesian, .resultant, .spherical => if (!cursor.atEnd() and value.unitSize(cursor.words[cursor.at]) != null)
            try cursor.consume(.keyword, &.{})
        else
            null,
        else => null,
    };
    const option = line.option(.object);
    const named: ?[]const u8 = if (!cursor.atEnd())
        try cursor.next()
    else if (option) |it| (if (it.args.len > 0) it.args[0] else null) else null;
    return .{ .report = .{ .what = what, .target = named, .unit = unit, .dome = dome } };
}

/// `star` and the one or two words that name it.
fn starOf(cursor: *Cursor) Error!act.Star {
    _ = try cursor.keyword(enum { star });
    return .{ try cursor.next(), if (cursor.atEnd()) "" else try cursor.next() };
}
