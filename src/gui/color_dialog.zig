//! The system dialog for choosing a color.
const std = @import("std");
const w = @import("win32").everything;

/// Red, green, and blue.
pub const Color = [3]u8;

/// The custom colors in the dialog, kept for this run.
var custom: [w.NUM_CUSTOM_COLORS]w.COLORREF = @splat(.rgb(255, 255, 255));

/// Null if none was chosen. `main_window` takes no input until then either.
pub fn choose(owner: ?w.HWND, main_window: ?w.HWND, start: Color) ?Color {
    var request = std.mem.zeroes(w.CHOOSECOLORW);
    request.lStructSize = @sizeOf(w.CHOOSECOLORW);
    request.hwndOwner = owner;
    request.rgbResult = .rgb(start[0], start[1], start[2]);
    request.lpCustColors = &custom[0];
    request.Flags = .{ .RGBINIT = 1, .FULLOPEN = 1, .ANYCOLOR = 1 };
    _ = w.EnableWindow(main_window, 0);
    defer _ = w.EnableWindow(main_window, 1);
    if (w.ChooseColorW(&request) == 0) return null;
    const rgb: u32 = @bitCast(request.rgbResult);
    return .{ @truncate(rgb), @truncate(rgb >> 8), @truncate(rgb >> 16) };
}
