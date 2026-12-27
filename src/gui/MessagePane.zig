//! Draws the messages of the shows and a line on what is running.
const std = @import("std");
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const Player = @import("../show/Player.zig");
const TextView = @import("TextView.zig");
const theme = @import("theme.zig");

const MessagePane = @This();

box: Box,
font: Canvas.Font,
gap: i32,
view: TextView,
/// What is playing, as drawn last.
playing: TextView,
playing_buffer: [2048]u8 = undefined,
playing_length: usize = 0,

/// The one line on what is playing.
pub const Playing = struct {
    text: []const u8,

    pub fn len(_: Playing) usize {
        return 1;
    }

    pub fn get(source: Playing, _: usize) TextView.Line {
        return .{ .text = source.text, .color = theme.faint };
    }
};

pub fn playingLine(pane: *const MessagePane) Playing {
    return .{ .text = pane.playing_buffer[0..pane.playing_length] };
}

pub const Source = struct {
    player: *const Player,

    pub fn len(source: Source) usize {
        return source.player.messages.items.len;
    }

    pub fn get(source: Source, index: usize) TextView.Line {
        const message = source.player.messages.items[index];
        return .{ .text = message.text, .color = if (message.kind == .problem) theme.problem else theme.text };
    }
};

pub fn draw(pane: *MessagePane, canvas: *Canvas, player: *const Player, rate: f64) void {
    canvas.fill(pane.box, theme.background);
    canvas.fill(.{ .x = pane.box.x, .y = pane.box.y, .width = pane.box.width, .height = 1 }, theme.edge);
    const inner = pane.box.inset(pane.gap);
    var buffer: [2048]u8 = undefined;
    const font = pane.font;
    var out: std.Io.Writer = .fixed(&buffer);
    writeClock(&out, player, rate) catch {};
    canvas.text(font, inner.x, inner.y, inner, theme.phosphor, out.buffered());
    out = .fixed(&buffer);
    writePlaying(&out, player) catch {};
    pane.setPlaying(out.buffered());
    const below = inner.y + font.height;
    const most: usize = @intCast(@max(1, @divTrunc(inner.bottom() - below, font.height)));
    const lines: i32 = @intCast(pane.playing.count(pane.playingLine(), inner.width, most));
    pane.playing.draw(canvas, .{ .x = inner.x, .y = below, .width = inner.width, .height = lines * font.height }, .{}, pane.playingLine());

    // From the top down, until the pane is full.
    const top = below + lines * font.height + pane.gap;
    const source: Source = .{ .player = player };
    const room: usize = @intCast(@max(0, @divTrunc(inner.bottom() - top, font.height)));
    const rows: i32 = @intCast(pane.view.count(source, inner.width, room));
    pane.view.draw(canvas, .{ .x = inner.x, .y = top, .width = inner.width, .height = rows * font.height }, pane.box.edgeBar(top, pane.gap), source);
}

/// Another text ends the selection in the one before.
fn setPlaying(pane: *MessagePane, text: []const u8) void {
    if (std.mem.eql(u8, text, pane.playingLine().text)) return;
    @memcpy(pane.playing_buffer[0..text.len], text);
    pane.playing_length = text.len;
    pane.playing = .{ .font = pane.font };
}

fn writeClock(out: *std.Io.Writer, player: *const Player, rate: f64) std.Io.Writer.Error!void {
    const tenths: u64 = @intFromFloat(@max(player.stage.now, 0) * 10);
    try out.print("{d}:{d:0>2}:{d:0>2}.{d}", .{ tenths / 36000, tenths / 600 % 60, tenths / 10 % 60, tenths % 10 });
    if (player.paused) try out.writeAll("  PAUSED") else if (player.rush != null) try out.writeAll("  FAST");
    if (!player.stage.beam_on) try out.writeAll("  BEAM OFF");
    if (player.stage.cover.wanted == .closed) try out.writeAll("  LENS CLOSED");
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
