//! The time code that `synchronize` speaks of. There is no device that
//! gives one, so it is taken to begin with the first code a show asks
//! for, and to run along with the show.
const TimeCode = @This();

/// `ignore` lets `synchronize` do nothing. The other two differ only in
/// what they do when the show and the code drift apart, which these
/// cannot.
pub const Mode = enum { follow, ignore, lock };

const Point = struct { code: f64, stage: f64 };

mode: Mode = .follow,
/// Null while no show has asked for a code.
known: ?Point = null,

pub fn at(code: *const TimeCode, stage: f64) ?f64 {
    const known = code.known orelse return null;
    return known.code + stage - known.stage;
}

pub fn set(code: *TimeCode, seconds: f64, stage: f64) void {
    if (code.mode != .ignore) code.known = .{ .code = seconds, .stage = stage };
}

/// How long to wait for a code, in seconds of the stage. One that is
/// past, or the first, is there at once.
pub fn wait(code: *TimeCode, seconds: f64, stage: f64) f64 {
    if (code.mode == .ignore) return 0;
    if (code.at(stage)) |now| if (seconds > now) return seconds - now;
    code.set(seconds, stage);
    return 0;
}
