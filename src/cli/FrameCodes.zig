//! The time codes of the frames that `phosphor play` writes, as on the two
//! clocks of the operator window: one by the frames themselves, and one at the
//! rate of the time code that the show follows.
const std = @import("std");
const time_code_constants = @import("../constants/time_code.zig");
const Rate = @import("../show/frame_rate.zig").Rate;
const Settings = @import("../theater/Settings.zig");

const FrameCodes = @This();

pub const Kind = enum { render, sync };
pub const Buffer = [48]u8;

/// Frames per second of show time.
fps: f64,
/// `render` numbers the frames anew in each second, as the window does. If
/// `fps` is 23.976, 29.97, or 59.94, it is that rate, and the frames are counted.
render: Rate,
/// As in the settings; `render` there is the rate above.
sync: Rate,
drop_frame: bool,
/// Seconds of the code that the show follows in each second.
speed: f64,

pub fn init(fps: f64, settings: *const Settings) FrameCodes {
    const render: Rate = .ofPictures(fps);
    return .{
        .fps = fps,
        .render = render,
        .sync = if (settings.sync_fps == .render) render else settings.sync_fps,
        .drop_frame = settings.sync_dropframe,
        .speed = settings.syncSpeed(),
    };
}

/// `Render SMPTE 29.97 DF`.
pub fn title(codes: *const FrameCodes, buffer: *Buffer, kind: Kind) []const u8 {
    var out: std.Io.Writer = .fixed(buffer);
    out.writeAll(if (kind == .sync) "Sync SMPTE " else "Render SMPTE ") catch {};
    codes.rateOf(kind).writeTitle(&out, codes.drop_frame, codes.fps) catch {};
    return out.buffered();
}

/// The code of a frame, counted from the start of the show. `followed` is the
/// time code that the show follows, in seconds of that code; without one, the
/// codes are zero at the start of the show.
pub fn code(codes: *const FrameCodes, buffer: *Buffer, kind: Kind, frame: usize, followed: ?f64) []const u8 {
    const rate = codes.rateOf(kind);
    const index: f64 = @floatFromInt(frame);
    // The window writes the followed code at the rate of its pictures as it is.
    const seconds = if (rate == .render)
        followed orelse index / codes.fps
    else
        codes.sinceZero(index, followed) * rate.speed(codes.drop_frame);
    var out: std.Io.Writer = .fixed(buffer);
    rate.write(&out, seconds, codes.drop_frame, codes.fps) catch {};
    return out.buffered();
}

/// Whether both codes are the same, so that one says it all.
pub fn codesMatch(codes: *const FrameCodes) bool {
    var buffers: [2]Buffer = undefined;
    var titles: [2][]const u8 = undefined;
    for (&buffers, &titles, [_]Kind{ .render, .sync }) |*buffer, *title_out, kind| {
        var out: std.Io.Writer = .fixed(buffer);
        codes.rateOf(kind).writeTitle(&out, codes.drop_frame, codes.fps) catch {};
        title_out.* = out.buffered();
    }
    return std.mem.eql(u8, titles[0], titles[1]);
}

fn rateOf(codes: *const FrameCodes, kind: Kind) Rate {
    return if (kind == .sync) codes.sync else codes.render;
}

/// Seconds by a clock since the codes were zero.
fn sinceZero(codes: *const FrameCodes, index: f64, followed: ?f64) f64 {
    if (followed) |it| return it / codes.speed;
    return index / (codes.render.exact() orelse codes.fps);
}
