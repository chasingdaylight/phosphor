//! The time code for `synchronize`. No device supplies one, so it starts with
//! the first code a show asks for and runs along with the show.
const TimeCode = @This();

/// `ignore` makes `synchronize` do nothing. The other two differ only when
/// the show and the code drift apart, which cannot happen here.
pub const Mode = enum { follow, ignore, lock };

const Point = struct { code: f64, stage: f64 };

mode: Mode = .follow,
/// Null until a show asks for a code.
known: ?Point = null,

pub fn at(code: *const TimeCode, stage: f64) ?f64 {
    const known = code.known orelse return null;
    return known.code + stage - known.stage;
}

pub fn set(code: *TimeCode, seconds: f64, stage: f64) void {
    if (code.mode != .ignore) code.known = .{ .code = seconds, .stage = stage };
}

/// How long to wait for a code, in stage seconds; 0 if it is past or the
/// first.
pub fn wait(code: *TimeCode, seconds: f64, stage: f64) f64 {
    if (code.mode == .ignore) return 0;
    if (code.at(stage)) |now| if (seconds > now) return seconds - now;
    code.set(seconds, stage);
    return 0;
}
