//! The line at the bottom of the window: the pictures per second and what the
//! show does. Below the theater view in the full screen, it has the latest
//! message and what the keys and the mouse do. After a long gap, it is a
//! progress bar too: it fills below the text, and the text in the filled part
//! has the colors swapped.
const std = @import("std");
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const CatchUp = @import("CatchUp.zig");
const Player = @import("../show/Player.zig");
const theme = @import("theme.zig");
const widgets = @import("widgets.zig");

const StatusBar = @This();

const key_hint = "drag to look, click to sit or stand, W A S D walk, E Q up and down, Z C or wheel zoom, Backspace resets, Tab dome, Esc back";

box: Box,
font: Canvas.Font,
gap: i32,
/// As last drawn in the window.
line: Line = .{},

const ProgressBuffer = [96]u8;

pub const Line = struct {
    buffer: [192]u8 = undefined,
    length: usize = 0,
    /// How far the fast-forward is, in a place of its own; empty without one.
    progress_buffer: ProgressBuffer = undefined,
    progress_length: usize = 0,
    /// Width of the filled part.
    filled: i32 = 0,

    fn text(line: *const Line) []const u8 {
        return line.buffer[0..line.length];
    }

    pub fn progress(line: *const Line) []const u8 {
        return line.progress_buffer[0..line.progress_length];
    }

    fn equals(line: *const Line, other: *const Line) bool {
        return line.filled == other.filled and std.mem.eql(u8, line.text(), other.text()) and std.mem.eql(u8, line.progress(), other.progress());
    }
};

/// Draws the bar in the window, if it is not as last drawn.
pub fn refresh(bar: *StatusBar, canvas: *Canvas, player: *const Player, rate: f64, catch_up: *const CatchUp) bool {
    const line = bar.buildLine(player, rate, catch_up);
    if (line.equals(&bar.line)) return false;
    bar.drawLine(canvas, &line);
    return true;
}

pub fn drawWindow(bar: *StatusBar, canvas: *Canvas, player: *const Player, rate: f64, catch_up: *const CatchUp) void {
    bar.drawLine(canvas, &bar.buildLine(player, rate, catch_up));
}

fn buildLine(bar: *const StatusBar, player: *const Player, rate: f64, catch_up: *const CatchUp) Line {
    var line: Line = .{};
    var out: std.Io.Writer = .fixed(&line.buffer);
    writeState(&out, player, rate) catch {};
    line.length = out.buffered().len;
    line.progress_length = progressOf(&line.progress_buffer, catch_up).len;
    line.filled = bar.filledWidth(catch_up);
    return line;
}

fn progressOf(buffer: *ProgressBuffer, catch_up: *const CatchUp) []const u8 {
    var out: std.Io.Writer = .fixed(buffer);
    if (catch_up.isRunning()) catch_up.write(&out) catch {};
    return out.buffered();
}

/// Fills from the left as the show comes closer to the present.
fn filledWidth(bar: *const StatusBar, catch_up: *const CatchUp) i32 {
    return if (catch_up.isRunning()) @intFromFloat(@as(f64, @floatFromInt(bar.box.width)) * catch_up.progress()) else 0;
}

fn clear(bar: *const StatusBar, canvas: *Canvas, color: Canvas.Color, filled: i32) void {
    canvas.fill(bar.box, color);
    canvas.fill(bar.box.clipped(bar.box.x, bar.box.x + filled), theme.progress);
}

/// Text from `x` to `end` at most, dark where the bar is filled.
fn write(bar: *const StatusBar, canvas: *Canvas, filled: i32, x: i32, end: i32, color: Canvas.Color, text: []const u8) void {
    const y = widgets.textTop(bar.font, bar.box);
    const edge = bar.box.x + filled;
    canvas.text(bar.font, x, y, bar.box.clipped(edge, end), color, text);
    canvas.text(bar.font, x, y, bar.box.clipped(bar.box.x, @min(edge, end)), theme.on_progress, text);
}

fn drawLine(bar: *StatusBar, canvas: *Canvas, line: *const Line) void {
    bar.line = line.*;
    bar.clear(canvas, theme.panel, line.filled);
    const end = bar.box.right();
    const left = bar.box.x + bar.gap;
    const width = bar.font.width;
    bar.write(canvas, line.filled, left, end, theme.phosphor, line.text());
    const after = left + @as(i32, @intCast(line.length + 2)) * width;
    const middle = bar.box.x + @divTrunc(bar.box.width - @as(i32, @intCast(line.progress_length)) * width, 2);
    bar.write(canvas, line.filled, @max(after, middle), end, theme.text, line.progress());
}

/// The pictures shown per second, with a fixed width, so that what follows
/// stays in place.
fn writeRate(out: *std.Io.Writer, rate: f64) std.Io.Writer.Error!void {
    var buffer: [32]u8 = undefined;
    const text = std.mem.print(&buffer, "Window {d:.0} fps", .{rate}) catch "";
    try out.print("{s:<14}  ", .{text});
}

fn writeState(out: *std.Io.Writer, player: *const Player, rate: f64) std.Io.Writer.Error!void {
    try writeRate(out, rate);
    try out.writeAll(if (player.paused) "Paused" else if (player.fast_run != null) "Fast" else if (player.playingCount() > 0) "Playing" else "Ready");
    if (!player.stage.beam_on) try out.writeAll("  Beam off");
    if (player.stage.cover.wanted == .closed) try out.writeAll("  Lens closed");
}

/// In the full screen.
pub fn drawFull(bar: *const StatusBar, canvas: *Canvas, player: *const Player, rate: f64, catch_up: *const CatchUp) void {
    const filled = bar.filledWidth(catch_up);
    bar.clear(canvas, theme.background, filled);
    const width = bar.font.width;
    var buffer: [32]u8 = undefined;
    var out: std.Io.Writer = .fixed(&buffer);
    writeRate(&out, rate) catch {};
    const rate_text = out.buffered();
    const left = bar.box.x + bar.gap;
    bar.write(canvas, filled, left, bar.box.right(), theme.phosphor, rate_text);
    const start = left + @as(i32, @intCast(rate_text.len)) * width;
    const end = @max(start, bar.box.right() - bar.gap - @as(i32, key_hint.len) * width);
    bar.write(canvas, filled, end, bar.box.right(), theme.faint, key_hint);
    var progress_buffer: ProgressBuffer = undefined;
    const progress = progressOf(&progress_buffer, catch_up);
    var message_end = end - 2 * width;
    if (progress.len > 0) {
        const at = @max(start, message_end - @as(i32, @intCast(progress.len)) * width);
        bar.write(canvas, filled, at, message_end, theme.text, progress);
        message_end = at - 2 * width;
    }
    const messages = player.messages.items;
    if (messages.len == 0) return;
    const latest = messages[messages.len - 1];
    bar.write(canvas, filled, start, message_end, if (latest.kind == .problem) theme.problem else theme.text, lastLine(latest.text));
}

pub fn lastLine(text: []const u8) []const u8 {
    const trimmed = std.mem.trimEnd(u8, text, " \t\r\n");
    return if (std.mem.findScalarLast(u8, trimmed, '\n')) |at| trimmed[at + 1 ..] else trimmed;
}
