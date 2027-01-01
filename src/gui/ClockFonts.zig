//! The fonts of the clocks beside the dome, one for each height down from
//! that of the window font. A clock takes the tallest whose words stay out
//! of the dome circle. Each is made when first asked for.
const Canvas = @import("Canvas.zig");
const layout_constants = @import("../constants/layout.zig");

const ClockFonts = @This();

/// The tallest, in pixels: the height asked for the window font.
tallest: i32,
/// By height, from `clock_font_min_height`.
fonts: [count]?Canvas.Font = @splat(null),
/// The same heights in italic.
italics: [count]?Canvas.Font = @splat(null),

const count = layout_constants.clock_font_max_height - layout_constants.clock_font_min_height + 1;

pub fn init(tallest: i32) ClockFonts {
    const min = layout_constants.clock_font_min_height;
    return .{ .tallest = @max(min, @min(tallest, layout_constants.clock_font_max_height)) };
}

pub fn deinit(fonts: *const ClockFonts) void {
    for (fonts.fonts) |font| if (font) |it| it.deinit();
    for (fonts.italics) |font| if (font) |it| it.deinit();
}

/// The font of that height, or null if the system gives none.
pub fn get(fonts: *ClockFonts, canvas: *Canvas, height: i32) ?Canvas.Font {
    const min = layout_constants.clock_font_min_height;
    const slot = &fonts.fonts[@intCast(@max(min, @min(height, fonts.tallest)) - min)];
    if (slot.* == null) slot.* = canvas.newFont(@max(min, @min(height, fonts.tallest)), false) catch return null;
    return slot.*;
}

/// The italic font of that height, or null if the system gives none.
pub fn getItalic(fonts: *ClockFonts, canvas: *Canvas, height: i32) ?Canvas.Font {
    const min = layout_constants.clock_font_min_height;
    const fitting = @max(min, @min(height, fonts.tallest));
    const slot = &fonts.italics[@intCast(fitting - min)];
    if (slot.* == null) slot.* = canvas.newItalicFont(fitting) catch return null;
    return slot.*;
}
