//! Reads the commands for what stands around the projector: the button
//! box, the dials, the projector itself, those for the Sun and the Moon,
//! and the time code's output.
const std = @import("std");
const act = @import("../Action.zig");
const DiscProjector = @import("../DiscProjector.zig");
const lex = @import("../lex.zig");
const value = @import("../value.zig");
const Cursor = @import("Cursor.zig");

const Action = act.Action;
const Error = Cursor.Error;
const Switch = enum { off, on };

fn switched(cursor: *Cursor) Error!bool {
    return try cursor.keyword(Switch) == .on;
}

fn numberNext(cursor: *const Cursor) bool {
    return !cursor.atEnd() and value.number(cursor.words[cursor.at]) != null;
}

pub fn buttons(cursor: *Cursor) Error!act.Buttons {
    if (!cursor.atEnd() and !numberNext(cursor)) {
        return switch (try cursor.keyword(enum { all, level, off, on })) {
            // `clear` is all that can follow.
            .all => blk: {
                _ = cursor.accept("clear");
                break :blk .clear_all;
            },
            .level => .{ .level = try cursor.small() },
            .off => .off,
            .on => .on,
        };
    }
    var level: u8 = 1;
    var number = try cursor.small();
    if (numberNext(cursor)) {
        level = number;
        number = try cursor.small();
    }
    const job: act.Job = switch (try cursor.keyword(enum { body, clear, label, level, object, pause, play })) {
        .body => .{ .body = .{
            .name = try cursor.next(),
            .show = if (cursor.atEnd()) .dot else try cursor.keyword(@FieldType(@FieldType(act.Job, "body"), "show")),
        } },
        .clear => return .{ .clear = .{ .level = level, .number = number } },
        .label => {
            const quoted = try cursor.next();
            return .{ .label = .{ .level = level, .number = number, .text = if (quoted[0] == '\'') quoted[1..] else quoted } };
        },
        .level => .{ .level = try cursor.small() },
        .object => .{ .object = .{
            .name = try cursor.next(),
            .frame = if (cursor.atEnd()) .stellar else try cursor.keyword(act.Frame),
        } },
        .pause => .pause,
        .play => .{ .play = try cursor.next() },
    };
    return .{ .job = .{ .level = level, .number = number, .job = job } };
}

pub fn dials(cursor: *Cursor, object: ?[]const u8) Error!act.Dials {
    if (!numberNext(cursor)) return switch (try cursor.keyword(Switch)) {
        .on => .on,
        .off => .off,
    };
    return .{ .column = .{ .number = try cursor.small(), .command = cursor.rest(.name), .object = object } };
}

pub fn projector(cursor: *Cursor) Error!Action {
    return switch (try cursor.keyword(enum { beam, lenscover })) {
        .beam => .{ .beam = try switched(cursor) },
        .lenscover => .{ .lens_cover = try cursor.keyword(enum { close, open }) == .open },
    };
}

pub fn output(cursor: *Cursor, line: lex.Line) Error!Action {
    if (cursor.accept("stop")) return .{ .output = .stop };
    return .{ .output = .{ .run = .{
        .seconds = if (cursor.atEnd()) null else try cursor.seconds(),
        .continuous = line.option(.continuous) != null,
    } } };
}

pub fn disc(cursor: *Cursor, which: DiscProjector.Which) Error!Action {
    return .{ .disc = .{ .which = which, .change = try discChange(cursor) } };
}

fn discChange(cursor: *Cursor) Error!DiscProjector.Change {
    if (cursor.atEnd()) return .status;
    const Word = enum {
        ambient,
        attitude,
        aureole,
        autoiris,
        beam,
        brightness,
        color,
        setcolor,
        cutoff,
        cutangle,
        elevator,
        flatstart,
        flatend,
        iris,
        picture,
        reset,
        scale,
        setstart,
        setend,
        status,
    };
    const word = try cursor.keyword(Word);
    const setting: DiscProjector.Setting = switch (word) {
        .status => return .status,
        .reset => return .reset,
        .autoiris => return .{ .autoiris = try switched(cursor) },
        .beam => return .{ .beam = try switched(cursor) },
        .elevator => return .{ .raised = try cursor.keyword(enum { down, up }) == .up },
        .attitude => if (cursor.accept("rate")) .attitude_rate else .attitude,
        inline else => |tag| @field(DiscProjector.Setting, @tagName(tag)),
    };
    var numbers: [3]f64 = @splat(0);
    for (numbers[0..setting.count()]) |*slot| slot.* = try cursor.angle();
    return .{ .set = .{ .setting = setting, .value = numbers } };
}
