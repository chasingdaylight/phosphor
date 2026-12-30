//! Puts the time codes of `FrameCodes.zig` on a frame, in the corners that
//! the dome leaves free, where the operator window has its clocks: lower left
//! the code by the frames, upper left the one at the rate that the show follows.
//! The text is in the monospace font of the window, so there are labels only
//! where the window exists.
const std = @import("std");
const frame_labels_constants = @import("../constants/frame_labels.zig");
const FrameCodes = @import("FrameCodes.zig");
const sysinfo = @import("builtin");
const frame_text = @import("frame_text.zig");

const FrameLabels = @This();

const labels_supported = sysinfo.target.os.tag == .windows;

/// Height of the two lines, in heights of a line.
const label_lines = 2 + frame_labels_constants.line_gap;

side: usize,
/// Of a line and width of a character, in pixels.
height: f32,
cell_width: f32,
/// A label that would reach the dome is left out, and so is a sync label that
/// only repeats the other.
render: bool,
sync: bool,

pub fn init(side: u32, codes: *const FrameCodes) FrameLabels {
    const height = std.math.clamp(@round(@as(f32, @floatFromInt(side)) * frame_labels_constants.height), frame_labels_constants.min_height, frame_labels_constants.max_height);
    var buffer: FrameCodes.Buffer = undefined;
    const cell_width = (if (labels_supported) frame_text.cellWidth(height) else null) orelse return .{ .side = side, .height = height, .cell_width = 0, .render = false, .sync = false };
    return .{
        .side = side,
        .height = height,
        .cell_width = cell_width,
        .render = fits(side, height, cell_width, codes.title(&buffer, .render).len),
        .sync = !codes.codesMatch() and fits(side, height, cell_width, codes.title(&buffer, .sync).len),
    };
}

/// `pixels` are those of `frame_text.write`; `frame` and `followed` as for
/// `FrameCodes.code`.
pub fn stamp(labels: *const FrameLabels, pixels: []u8, codes: *const FrameCodes, frame: usize, followed: ?f64) void {
    if (!labels_supported) return;
    const height = labels.height;
    const left = frame_labels_constants.margin * height;
    for ([_]FrameCodes.Kind{ .render, .sync }, [_]bool{ labels.render, labels.sync }) |kind, shown| {
        if (!shown) continue;
        const top = if (kind == .sync) left else @as(f32, @floatFromInt(labels.side)) - left - label_lines * height;
        var buffer: FrameCodes.Buffer = undefined;
        frame_text.write(pixels, labels.side, left, top, height, frame_labels_constants.title_gray, codes.title(&buffer, kind));
        frame_text.write(pixels, labels.side, left, top + (1 + frame_labels_constants.line_gap) * height, height, frame_labels_constants.code_gray, codes.code(&buffer, kind, frame, followed));
    }
}

/// Whether a label with a title of so many characters stays clear of the dome.
fn fits(side: u32, height: f32, cell_width: f32, columns: usize) bool {
    const radius = @as(f32, @floatFromInt(side)) / 2;
    const margin = frame_labels_constants.margin * height;
    const across = radius - margin - cell_width * @as(f32, @floatFromInt(@max(columns, frame_labels_constants.code_columns)));
    const down = radius - margin - label_lines * height;
    if (across <= 0 or down <= 0) return false;
    return @sqrt(across * across + down * down) >= radius + frame_labels_constants.clearance * height;
}
