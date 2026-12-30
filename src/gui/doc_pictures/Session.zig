//! What the makers of the pictures share: the window with the scene
//! playing, the renderer, and what the dialogs show.
const std = @import("std");
const w = @import("win32").everything;
const App = @import("../App.zig");
const Canvas = @import("../Canvas.zig");
const Preferences = @import("../Preferences.zig");
const LabeledPicture = @import("LabeledPicture.zig");
const capture = @import("capture.zig");
const shot = @import("../shot.zig");
const doc_pictures_constants = @import("../../constants/doc_pictures.zig");
const shot_step = @import("../../constants/frames.zig").shot_step;
const Buffer = @import("../../gpu/Buffer.zig");
const Renderer = @import("../../renderer/Renderer.zig");
const Site = @import("../../site/Site.zig");

const Session = @This();

pub const Error = shot.Error || error{ WindowSystem, FileTooBig, CannotRead, CannotWrite };

gpa: std.mem.Allocator,
/// Lasts as long as the session.
arena: std.mem.Allocator,
io: std.Io,
app: *App,
renderer: *Renderer,
/// Takes the pictures of the renderer on their way.
readback: Buffer = .{ .use = .download },
preferences: *Preferences,
/// The site as a new installation has it, for the dialogs.
site: *const Site,
/// Without variables of this computer.
environ: *const std.process.Environ.Map,
/// The windows of the dialogs belong to it and stay unseen.
owner: w.HWND,
/// A folder for files that a picture needs.
work: std.Io.Dir,
work_path: []const u8,

/// The window as it is now, in the usual size. The canvas is that of the
/// window and changes with the next call.
pub fn window(session: *Session) Error!*Canvas {
    try session.app.resize(doc_pictures_constants.window_width, doc_pictures_constants.window_height, 1);
    return session.draw();
}

/// One view alone, as F11 shows it. Afterward, call `leaveFull`.
pub fn full(session: *Session, view: App.Full, width: u32, height: u32) Error!*Canvas {
    session.app.full = view;
    try session.app.resize(width, height, 1);
    return session.draw();
}

pub fn leaveFull(session: *Session) Error!void {
    session.app.full = .none;
    try session.app.resize(doc_pictures_constants.window_width, doc_pictures_constants.window_height, 1);
}

fn draw(session: *Session) Error!*Canvas {
    return try shot.draw(session.app, session.renderer, &session.readback) orelse error.WindowSystem;
}

/// Lets the scene play until it is `seconds` old; never back.
pub fn playTo(session: *Session, seconds: f64) error{OutOfMemory}!void {
    while (session.app.player.time < seconds) try session.app.advance(shot_step);
}

/// Types into the command window.
pub fn typeText(session: *Session, text: []const u8) error{OutOfMemory}!void {
    for (text) |char| try session.app.handle(.{ .char = char });
}

/// Takes back that many typed characters.
pub fn eraseTyped(session: *Session, count: usize) error{OutOfMemory}!void {
    try session.app.handle(.{ .key = .escape });
    for (0..count) |_| try session.app.handle(.{ .key = .backspace });
}

/// The picture of a window of this program, all of what is inside its
/// frame.
pub fn captured(session: *Session, handle: ?w.HWND, steady: capture.Steady) Error!LabeledPicture {
    var canvas = try capture.client(session.gpa, handle, steady);
    defer canvas.deinit();
    return .cut(&canvas, canvas.bounds(), .{});
}
