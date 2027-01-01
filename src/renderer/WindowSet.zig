//! Where the pictures of the show appear: on the surfaces that the operator
//! window hands over, one for each picture, and in the separate windows. When
//! the operator window is gone and there is no separate one, one picture
//! continues in a window that says so.
const std = @import("std");
const w = @import("win32").everything;
const Gpu = @import("../gpu/Gpu.zig");
const View = @import("../gui/View.zig");
const Theater = @import("../theater/Theater.zig");
const PictureWindow = @import("PictureWindow.zig");
const SeparateWindow = @import("SeparateWindow.zig");
const Target = @import("Renderer.zig").Target;
const WindowThread = @import("WindowThread.zig");

const WindowSet = @This();

const title = "Phosphor: the control window is gone. Start Phosphor again to take over, or close this window to end the picture.";

const Picture = View.Picture;
const pictures = std.enums.values(Picture);

/// Room for all that can be shown at once.
pub const TargetBuffer = [2 * pictures.len]Target;

/// Has the windows; not to be moved, nor ended before `close`.
thread: *const WindowThread,
surfaces: std.EnumArray(Picture, PictureWindow) = .initFill(.{}),
separate: std.EnumArray(Picture, SeparateWindow),
/// The operator window; null while it is gone.
parent: ?w.HWND = null,

pub fn init(gpa: std.mem.Allocator, io: std.Io, thread: *const WindowThread) error{OutOfMemory}!WindowSet {
    var set: WindowSet = .{ .thread = thread, .separate = undefined };
    for (pictures) |picture| set.separate.set(picture, .{ .io = io, .picture = picture, .theater = .{} });
    try set.configure(gpa, .{});
    return set;
}

/// Close it first.
pub fn deinit(set: *WindowSet, gpa: std.mem.Allocator) void {
    set.separate.getPtr(.theater).theater.deinit(gpa);
}

/// The theater was changed.
pub fn configure(set: *WindowSet, gpa: std.mem.Allocator, settings: Theater.Settings) error{OutOfMemory}!void {
    return set.separate.getPtr(.theater).theater.configure(gpa, settings);
}

/// Moves the surfaces to this window. `set` must not move afterward.
pub fn attach(set: *WindowSet, gpu: *Gpu, parent: ?w.HWND) void {
    set.closeSurfaces(gpu);
    set.parent = parent;
}

/// Continues without the operator window: in the separate ones, or else in a
/// new one with the dome, or whatever filled the screen, where it was. False
/// if nothing was shown yet that could continue.
pub fn standAlone(set: *WindowSet, gpu: *Gpu, view: *const View) PictureWindow.Error!bool {
    set.parent = null;
    set.closeSurfaces(gpu);
    if (set.separateOpen().any()) return true;
    const picture_window = set.surfaces.getPtr(if (view.full == .theater) .theater else .dome);
    try picture_window.standAlone(set.thread, gpu, title, picture_window.screen_rect orelse return false, view.full == .none);
    return true;
}

fn closeSurfaces(set: *WindowSet, gpu: *Gpu) void {
    for (pictures) |picture| set.surfaces.getPtr(picture).close(set.thread, gpu);
}

pub fn close(set: *WindowSet, gpu: *Gpu) void {
    set.closeSurfaces(gpu);
    for (pictures) |picture| set.separate.getPtr(picture).close(set.thread, gpu);
}

/// The separate windows that are open.
pub fn separateOpen(set: *const WindowSet) View.Separate {
    return .{ .dome = set.separate.getPtrConst(.dome).isOpen(), .theater = set.separate.getPtrConst(.theater).isOpen() };
}

/// Opens and closes the separate windows as wished. The visitor of a new one
/// begins where `visitor` is.
pub fn arrange(set: *WindowSet, gpu: *Gpu, requested: View.Separate, visitor: Theater.Visitor) PictureWindow.Error!void {
    for (pictures) |picture| {
        const window = set.separate.getPtr(picture);
        if (requested.has(picture) == window.isOpen()) continue;
        if (!requested.has(picture)) {
            window.close(set.thread, gpu);
            continue;
        }
        window.theater.setVisitor(visitor);
        const other: Picture = if (picture == .dome) .theater else .dome;
        try window.open(set.thread, gpu, &.{ set.parent, set.separate.getPtr(other).picture_window.handle });
    }
}

/// Ends the separate windows that the operator closed. True if there were
/// any.
pub fn dropClosed(set: *WindowSet, gpu: *Gpu) bool {
    var any = false;
    for (pictures) |picture| {
        const window = set.separate.getPtr(picture);
        if (!window.isClosed()) continue;
        window.close(set.thread, gpu);
        any = true;
    }
    return any;
}

/// The operator closed the picture that stood alone.
pub fn standAloneClosed(set: *const WindowSet) bool {
    for (pictures) |picture| if (set.surfaces.getPtrConst(picture).closed.load(.monotonic)) return true;
    return false;
}

/// The visible surfaces, after moving them to where the view has them.
/// `theater` is that of the operator window. `seconds` have passed since the
/// last call.
pub fn targets(set: *WindowSet, gpu: *Gpu, view: *const View, theater: *Theater, seconds: f64, buffer: *TargetBuffer) PictureWindow.Error![]const Target {
    const hidden = if (set.parent) |parent| w.IsIconic(parent) != 0 else false;
    if (set.parent != null and !hidden) for (pictures) |picture| {
        const picture_window = set.surfaces.getPtr(picture);
        if (view.box(picture)) |box| try picture_window.place(set.thread, gpu, set.parent, box, if (picture == .dome) view.corners else null) else picture_window.close(set.thread, gpu);
    };
    var list: std.ArrayList(Target) = .initBuffer(buffer);
    if (!hidden) for (pictures) |picture| {
        const picture_window = set.surfaces.getPtr(picture);
        const size = picture_window.size() orelse continue;
        list.appendAssumeCapacity(.{ .swapchain = &picture_window.swapchain.?, .display = .{ .picture = picture, .width = size[0], .height = size[1], .theater = theater } });
    };
    for (pictures) |picture| {
        const window = set.separate.getPtr(picture);
        window.steer(seconds);
        const size = window.picture_window.size() orelse continue;
        const kind: Target.Display.Kind = if (window.is_full_screen.load(.monotonic)) .separate_full else .separate;
        list.appendAssumeCapacity(.{ .swapchain = &window.picture_window.swapchain.?, .display = .{ .picture = picture, .width = size[0], .height = size[1], .theater = &window.theater, .kind = kind } });
    }
    return list.items;
}
