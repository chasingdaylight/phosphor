//! Draws the messages of the shows and a line on what is running.
const std = @import("std");
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const Player = @import("../show/Player.zig");
const lines = @import("lines.zig");
const theme = @import("theme.zig");

const MessagePane = @This();

box: Box,
font: Canvas.Font,
gap: i32,

const Source = struct {
    player: *const Player,

    pub fn len(source: Source) usize {
        return source.player.messages.items.len;
    }

    pub fn get(source: Source, index: usize) lines.Line {
        const message = source.player.messages.items[index];
        return .{ .text = message.text, .color = if (message.kind == .problem) theme.problem else theme.text };
    }
};

pub fn draw(pane: *const MessagePane, canvas: *Canvas, player: *const Player, rate: f64) void {
    canvas.fill(pane.box, theme.background);
    canvas.fill(.{ .x = pane.box.x, .y = pane.box.y, .width = pane.box.width, .height = 1 }, theme.edge);
    const inner = pane.box.inset(pane.gap);
    var buffer: [512]u8 = undefined;
    const font = pane.font;
    var out: std.Io.Writer = .fixed(&buffer);
    writeClock(&out, player, rate) catch {};
    canvas.text(font, inner.x, inner.y, inner, theme.phosphor, out.buffered());
    out = .fixed(&buffer);
    writePlaying(&out, player) catch {};
    canvas.text(font, inner.x, inner.y + font.height, inner, theme.faint, out.buffered());

    // From the top down, until the pane is full.
    const top = inner.y + 2 * font.height + pane.gap;
    const source: Source = .{ .player = player };
    const columns: usize = @intCast(@max(1, @divTrunc(inner.width, font.width)));
    const room: usize = @intCast(@max(0, @divTrunc(inner.bottom() - top, font.height)));
    const rows: i32 = @intCast(lines.count(source, columns, room));
    lines.draw(canvas, font, .{ .x = inner.x, .y = top, .width = inner.width, .height = rows * font.height }, source, 0);
}

fn writeClock(out: *std.Io.Writer, player: *const Player, rate: f64) std.Io.Writer.Error!void {
    const tenths: u64 = @intFromFloat(@max(player.stage.now, 0) * 10);
    try out.print("{d}:{d:0>2}:{d:0>2}.{d}", .{ tenths / 36000, tenths / 600 % 60, tenths / 10 % 60, tenths % 10 });
    if (player.paused) try out.writeAll("  PAUSED");
    try out.print("  {d:.0} fps", .{rate});
}

/// The files playing, newest first.
fn writePlaying(out: *std.Io.Writer, player: *const Player) std.Io.Writer.Error!void {
    if (player.playing() == 0) return out.writeAll("nothing playing");
    try out.writeAll("playing");
    var i = player.runners.items.len;
    while (i > 0) {
        i -= 1;
        const runner = player.runners.items[i];
        if (runner.next < runner.script.cues.len) try out.print(" {s}", .{runner.name});
    }
}
