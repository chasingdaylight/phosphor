//! The surfaces that the operator window hands over, one for each picture
//! of the show; the rest of that window is its own. When it is gone, one
//! picture continues in a separate window.
const std = @import("std");
const w = @import("../gui/win32/constants.zig");
const View = @import("../gui/View.zig");
const Gpu = @import("../gpu/Gpu.zig");
const Output = @import("Output.zig");
const Target = @import("Renderer.zig").Target;

const Outputs = @This();

const title = "Phosphor: the control window is gone. Start Phosphor again to take over, or close this window to end the picture.";

const Picture = View.Picture;
const pictures = std.enums.values(Picture);

all: std.EnumArray(Picture, Output) = .initFill(.{}),
/// The operator's window; null while a picture stands alone.
parent: w.Handle = null,

/// Moves the surfaces to this window. `outputs` must not move afterward.
pub fn attach(outputs: *Outputs, gpu: *Gpu, parent: w.Handle) void {
    outputs.close(gpu);
    outputs.parent = parent;
}

/// Shows the dome, or whatever filled the screen, where it was. False if
/// nothing was shown yet that could continue.
pub fn standAlone(outputs: *Outputs, gpu: *Gpu, view: *const View) Output.Error!bool {
    outputs.parent = null;
    outputs.close(gpu);
    const output = outputs.all.getPtr(if (view.full == .audience) .audience else .dome);
    try output.standAlone(gpu, title, output.last orelse return false, view.full == .none);
    return true;
}

pub fn close(outputs: *Outputs, gpu: *Gpu) void {
    for (pictures) |picture| outputs.all.getPtr(picture).close(gpu);
}

/// The operator closed the picture that stood alone.
pub fn closed(outputs: *const Outputs) bool {
    for (pictures) |picture| if (outputs.all.getPtrConst(picture).closed) return true;
    return false;
}

/// Answers the system. Any delay here also holds up the operator window.
pub fn pump() void {
    var message: w.Message = .{};
    while (w.PeekMessageW(&message, null, 0, 0, w.peek_remove) != 0) _ = w.DispatchMessageW(&message);
}

/// The visible surfaces, after moving them to where the view has them.
pub fn targets(outputs: *Outputs, gpu: *Gpu, view: *const View, room: *[pictures.len]Target) Output.Error![]const Target {
    if (outputs.parent) |parent| {
        if (w.IsIconic(parent) != 0) return &.{};
        for (pictures) |picture| {
            const output = outputs.all.getPtr(picture);
            if (view.box(picture)) |box| try output.place(gpu, parent, box) else output.close(gpu);
        }
    }
    var count: usize = 0;
    for (pictures) |picture| {
        const output = outputs.all.getPtr(picture);
        const size = output.size() orelse continue;
        room[count] = .{ .picture = picture, .chain = &output.chain.?, .width = size[0], .height = size[1] };
        count += 1;
    }
    return room[0..count];
}
