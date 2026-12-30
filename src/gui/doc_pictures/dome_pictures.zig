//! The pictures of the readme: the theater from a seat and from the desk
//! of the operator, and two dome masters.
const Session = @import("Session.zig");
const Sheet = @import("Sheet.zig");
const sizes = @import("../../constants/doc_pictures.zig");

const Error = Session.Error;

/// The dome master alone, as F11 shows it.
fn dome(session: *Session) Error!Sheet {
    const canvas = try session.full(.dome, sizes.dome_size, sizes.dome_size);
    var sheet: Sheet = try .cut(canvas, canvas.whole(), .{});
    errdefer sheet.deinit();
    try session.leaveFull();
    return sheet;
}

pub fn winterSky(session: *Session) Error!Sheet {
    return dome(session);
}

/// Later in the scene: the planets seen from above, with their trails.
pub fn solarSystem(session: *Session) Error!Sheet {
    try session.playTo(sizes.solar_system_at);
    return dome(session);
}

/// The theater view alone, without the line of words below it.
fn theater(session: *Session) Error!Sheet {
    const line = session.app.screen.?.status.box.height;
    const canvas = try session.full(.theater, sizes.theater_width, sizes.theater_height + @as(u32, @intCast(line)));
    var sheet: Sheet = try .cut(canvas, session.app.theaterBox() orelse canvas.whole(), .{});
    errdefer sheet.deinit();
    try session.leaveFull();
    return sheet;
}

/// From a seat in the audience.
pub fn audience(session: *Session) Error!Sheet {
    const room = &session.app.theater;
    defer room.reset();
    room.stand(sizes.seat.eye);
    room.heading = sizes.seat.heading;
    room.pitch = sizes.seat.pitch;
    room.view = sizes.seat.view;
    return theater(session);
}

/// From the desk of the operator, where the theater view begins, but
/// turned, so that the desk and its monitors are in the picture.
pub fn operator(session: *Session) Error!Sheet {
    const room = &session.app.theater;
    room.reset();
    defer room.reset();
    room.heading = sizes.operator.heading;
    room.pitch = sizes.operator.pitch;
    return theater(session);
}
