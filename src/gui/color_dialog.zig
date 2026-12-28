//! The system dialog for choosing a color.
const std = @import("std");
const w = @import("win32").everything;

/// Red, green, and blue.
pub const Color = [3]u8;

/// The custom colors in the dialog, kept for this run.
var custom: [w.NUM_CUSTOM_COLORS]w.COLORREF = @splat(.rgb(255, 255, 255));

/// Null if none was chosen. `main` takes no input until then either.
pub fn choose(owner: ?w.HWND, main: ?w.HWND, start: Color) ?Color {
    var asked = std.mem.zeroes(w.CHOOSECOLORW);
    asked.lStructSize = @sizeOf(w.CHOOSECOLORW);
    asked.hwndOwner = owner;
    asked.rgbResult = .rgb(start[0], start[1], start[2]);
    asked.lpCustColors = &custom[0];
    asked.Flags = .{ .RGBINIT = 1, .FULLOPEN = 1, .ANYCOLOR = 1 };
    _ = w.EnableWindow(main, 0);
    defer _ = w.EnableWindow(main, 1);
    if (w.ChooseColorW(&asked) == 0) return null;
    const found: u32 = @bitCast(asked.rgbResult);
    return .{ @truncate(found), @truncate(found >> 8), @truncate(found >> 16) };
}
