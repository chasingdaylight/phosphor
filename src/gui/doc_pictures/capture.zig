//! Takes the picture of a window of this program as the window draws
//! itself. Nothing of the screen or of another program gets into it.
const std = @import("std");
const w = @import("win32").everything;
const Canvas = @import("../Canvas.zig");
const Form = @import("../Form.zig");

/// Tries of a capture that comes back in one color or still changes.
const tries = 60;
const wait_between = 50;

/// A window that is never shown, far off the screen, for the others to
/// belong to and to be placed over.
pub fn unseenOwner(width: i32, height: i32) error{WindowSystem}!w.HWND {
    return w.CreateWindowExW(.{}, w.L("STATIC"), w.L(""), w.WS_POPUP, off_screen, off_screen, width, height, null, null, w.GetModuleHandleA(null), null) orelse error.WindowSystem;
}

/// Left and top of the unseen window. No screen reaches there.
const off_screen = -30000;

/// Handles what the windows of this thread have waiting.
pub fn pump() void {
    var message: w.MSG = undefined;
    while (w.PeekMessageW(&message, null, 0, 0, w.PM_REMOVE) != 0) {
        const root = w.GetAncestor(message.hwnd, w.GA_ROOT);
        if (Form.isOne(root) and w.IsDialogMessageW(root, &message) != 0) continue;
        _ = w.TranslateMessage(&message);
        _ = w.DispatchMessageW(&message);
    }
}

/// Captures in a row that must be the same. Controls paint one after
/// another, and a text control shows its pictures a while after its text.
pub const Steady = enum(u8) { controls = 2, pictures = 3 };

/// The inside of a window, once it stays the same. The caller owns the
/// canvas.
pub fn client(gpa: std.mem.Allocator, window: ?w.HWND, steady: Steady) (Canvas.Error || error{OutOfMemory})!Canvas {
    var inside: w.RECT = std.mem.zeroes(w.RECT);
    if (w.GetClientRect(window, &inside) == 0 or inside.right <= 0 or inside.bottom <= 0) return error.WindowSystem;
    var canvas: Canvas = try .init(@intCast(inside.right), @intCast(inside.bottom));
    errdefer canvas.deinit();
    const before = try gpa.alloc(u32, canvas.pixels.len);
    defer gpa.free(before);
    var same: usize = 0;
    for (0..tries) |_| {
        pump();
        _ = w.RedrawWindow(window, null, null, .{ .INVALIDATE = 1, .ERASE = 1, .ALLCHILDREN = 1, .UPDATENOW = 1 });
        const taken = w.PrintWindow(window, canvas.context, w.PW_CLIENTONLY) != 0;
        if (taken) canvas.sync();
        if (taken and !blank(&canvas)) {
            same = if (same > 0 and std.mem.eql(u32, before, canvas.pixels)) same + 1 else 1;
            if (same == @backingInt(steady)) return canvas;
            @memcpy(before, canvas.pixels);
        } else same = 0;
        w.Sleep(wait_between);
    }
    return error.WindowSystem;
}

/// True for a capture that failed: one color all over.
fn blank(canvas: *const Canvas) bool {
    return std.mem.allEqual(u32, canvas.pixels, canvas.pixels[0]);
}
