//! Draws the files playing and the messages of the shows, under a title.
const std = @import("std");
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const Player = @import("../show/Player.zig");
const TextView = @import("TextView.zig");
const clear = @import("pane.zig").clear;
const theme = @import("theme.zig");

const MessagePane = @This();

box: Box,
font: Canvas.Font,
gap: i32,
view: TextView,
/// What is playing, as last drawn.
playing: TextView,
playing_buffer: [2048]u8 = undefined,
playing_length: usize = 0,

/// The line about what is playing.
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

pub fn draw(pane: *MessagePane, canvas: *Canvas, player: *const Player) void {
    const font = pane.font;
    const inner = clear(canvas, pane.box, pane.gap, font);
    var buffer: [2048]u8 = undefined;
    var out: std.Io.Writer = .fixed(&buffer);
    writePlaying(&out, player) catch {};
    pane.setPlaying(out.buffered());
    canvas.text(font, inner.x, inner.y, inner, theme.faint, "Messages");
    const playing_top = inner.y + font.height + pane.gap;
    const max_rows: usize = @intCast(@max(1, @divTrunc(inner.bottom() - playing_top, font.height)));
    const lines: i32 = @intCast(pane.playing.count(pane.playingLine(), inner.width, max_rows));
    pane.playing.draw(canvas, .{ .x = inner.x, .y = playing_top, .width = inner.width, .height = lines * font.height }, .{}, pane.playingLine());

    // From the top down, until the pane is full.
    const top = playing_top + lines * font.height + pane.gap;
    const source: Source = .{ .player = player };
    const visible_rows: usize = @intCast(@max(0, @divTrunc(inner.bottom() - top, font.height)));
    const rows: i32 = @intCast(pane.view.count(source, inner.width, visible_rows));
    pane.view.draw(canvas, .{ .x = inner.x, .y = top, .width = inner.width, .height = rows * font.height }, pane.box.edgeBar(top, pane.gap), source);
}

/// A new text ends the selection in the old one.
fn setPlaying(pane: *MessagePane, text: []const u8) void {
    if (std.mem.eql(u8, text, pane.playingLine().text)) return;
    @memcpy(pane.playing_buffer[0..text.len], text);
    pane.playing_length = text.len;
    pane.playing = .{ .font = pane.font };
}

/// The files playing, newest first.
fn writePlaying(out: *std.Io.Writer, player: *const Player) std.Io.Writer.Error!void {
    if (player.playingCount() == 0) return out.writeAll("nothing playing");
    try out.writeAll("playing");
    var i = player.runners.items.len;
    while (i > 0) {
        i -= 1;
        const runner = player.runners.items[i];
        if (runner.next < runner.script.cues.len) try out.print(" {s}", .{runner.name});
    }
}
