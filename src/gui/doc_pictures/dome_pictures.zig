//! The pictures of the readme: the theater from a seat and from the desk
//! of the operator, and two dome masters.
const Session = @import("Session.zig");
const LabeledPicture = @import("LabeledPicture.zig");
const doc_pictures_constants = @import("../../constants/doc_pictures.zig");

const Error = Session.Error;

/// The dome master alone, as F11 shows it.
fn dome(session: *Session) Error!LabeledPicture {
    const canvas = try session.full(.dome, doc_pictures_constants.dome_size, doc_pictures_constants.dome_size);
    var sheet: LabeledPicture = try .cut(canvas, canvas.bounds(), .{});
    errdefer sheet.deinit();
    try session.leaveFull();
    return sheet;
}

pub fn winterSky(session: *Session) Error!LabeledPicture {
    return dome(session);
}

/// Later in the scene: the planets seen from above, with their trails.
pub fn solarSystem(session: *Session) Error!LabeledPicture {
    try session.playTo(doc_pictures_constants.solar_system_at);
    return dome(session);
}

/// The theater view alone, without the line of words below it.
fn theater(session: *Session) Error!LabeledPicture {
    const status_height = session.app.screen.?.status.box.height;
    const canvas = try session.full(.theater, doc_pictures_constants.theater_width, doc_pictures_constants.theater_height + @as(u32, @intCast(status_height)));
    var sheet: LabeledPicture = try .cut(canvas, session.app.theaterBox() orelse canvas.bounds(), .{});
    errdefer sheet.deinit();
    try session.leaveFull();
    return sheet;
}

/// From a seat in the audience.
pub fn audience(session: *Session) Error!LabeledPicture {
    const theater_state = &session.app.theater;
    defer theater_state.reset();
    theater_state.stand(doc_pictures_constants.seat.eye);
    theater_state.heading = doc_pictures_constants.seat.heading;
    theater_state.pitch = doc_pictures_constants.seat.pitch;
    theater_state.view = doc_pictures_constants.seat.view;
    return theater(session);
}

/// From the desk of the operator, where the theater view begins, but
/// turned, so that the desk and its monitors are in the picture.
pub fn operator(session: *Session) Error!LabeledPicture {
    const theater_state = &session.app.theater;
    theater_state.reset();
    defer theater_state.reset();
    theater_state.heading = doc_pictures_constants.operator.heading;
    theater_state.pitch = doc_pictures_constants.operator.pitch;
    return theater(session);
}
