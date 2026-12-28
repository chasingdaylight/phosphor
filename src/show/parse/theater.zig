//! Reads the commands that only Phosphor has: the lights in the theater, and
//! sound.
const act = @import("../Action.zig");
const Cursor = @import("Cursor.zig");

const Error = Cursor.Error;

pub fn lights(cursor: *Cursor) Error!act.Lights {
    if (cursor.atEnd()) return .status;
    const Switch = enum { off, on };
    return switch (try cursor.keyword(enum { cove, house, status, strobe })) {
        .cove => .{ .cove = try cursor.keyword(Switch) == .on },
        .house => .{ .house = try cursor.keyword(Switch) == .on },
        .status => .status,
        .strobe => .strobe,
    };
}

pub fn audio(cursor: *Cursor) Error!act.Audio {
    if (cursor.atEnd()) return .status;
    return switch (try cursor.keyword(enum { goto, pause, play, source, status, stop, volume })) {
        .goto => if (cursor.accept("code"))
            .{ .goto_code = try cursor.seconds() }
        else
            .{ .goto = try cursor.seconds() },
        .pause => .pause,
        .play => .{ .play = if (cursor.atEnd()) null else try fileName(cursor) },
        .source => .{ .source = try cursor.keyword(act.AudioSource) },
        .status => .status,
        .stop => .stop,
        .volume => .{ .volume = try percent(cursor) },
    };
}

/// Without its quotes.
fn fileName(cursor: *Cursor) Error![]const u8 {
    const name = try cursor.next();
    return if (name[0] == '\'') name[1..] else name;
}

fn percent(cursor: *Cursor) Error!f64 {
    const number = try cursor.number();
    return if (number >= 0 and number <= 100) number else error.BadValue;
}
