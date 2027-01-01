//! The time code for `synchronize`. No device supplies one, so it starts with
//! the first code a show asks for and runs along with the show.
const TimeCode = @This();

/// `ignore` makes `synchronize` do nothing. The other two differ only when
/// the show and the code drift apart, which cannot happen here.
pub const Mode = enum { follow, ignore, lock };

const Point = struct { code: f64, stage: f64 };

mode: Mode = .follow,
/// Null until a show asks for a code.
anchor: ?Point = null,
/// Seconds of the code in each second of the show.
speed: f64 = 1,

pub fn at(code: *const TimeCode, stage: f64) ?f64 {
    const anchor = code.anchor orelse return null;
    return anchor.code + (stage - anchor.stage) * code.speed;
}

/// The code goes on from where it is.
pub fn setSpeed(code: *TimeCode, speed: f64, stage: f64) void {
    if (code.at(stage)) |now| code.anchor = .{ .code = now, .stage = stage };
    code.speed = speed;
}

pub fn set(code: *TimeCode, seconds: f64, stage: f64) void {
    if (code.mode != .ignore) code.anchor = .{ .code = seconds, .stage = stage };
}

/// How long to wait for a code, in stage seconds; 0 if it is past or the
/// first.
pub fn wait(code: *TimeCode, seconds: f64, stage: f64) f64 {
    if (code.mode == .ignore) return 0;
    if (code.at(stage)) |now| if (seconds > now) return (seconds - now) / code.speed;
    code.set(seconds, stage);
    return 0;
}
