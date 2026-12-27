//! Draws the messages of the shows and a line on what is running.
const std = @import("std");
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const Player = @import("../show/Player.zig");
const TextView = @import("TextView.zig");
const show_clock = @import("show_clock.zig");
const clear = @import("pane.zig").clear;
const Stage = @import("../show/Stage.zig");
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
/// The line above it, as drawn last: the clock of the show, and at the
/// right that of the sky.
status: Status = .{},

const Status = struct {
    buffer: [96]u8 = undefined,
    length: usize = 0,
    sky_buffer: show_clock.Buffer = undefined,
    sky_length: usize = 0,

    fn of(player: *const Player, rate: f64) Status {
        var status: Status = .{};
        var out: std.Io.Writer = .fixed(&status.buffer);
        writeClock(&out, player, rate) catch {};
        status.length = out.buffered().len;
        const date = player.stage.bodies.items[Stage.observer].values.get(.date)[0];
        status.sky_length = show_clock.text(&status.sky_buffer, date, player.site.zone).len;
        return status;
    }

    fn text(status: *const Status) []const u8 {
        return status.buffer[0..status.length];
    }

    pub fn sky(status: *const Status) []const u8 {
        return status.sky_buffer[0..status.sky_length];
    }
};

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
    const inner = clear(canvas, pane.box, pane.gap);
    var buffer: [2048]u8 = undefined;
    const font = pane.font;
    pane.drawStatus(canvas, player, rate);
    var out: std.Io.Writer = .fixed(&buffer);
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

pub fn statusBox(pane: *const MessagePane) Box {
    const inner = pane.box.inset(pane.gap);
    return .{ .x = inner.x, .y = inner.y, .width = inner.width, .height = pane.font.height };
}

/// Whether the status line is another than the one drawn last.
pub fn statusChanged(pane: *const MessagePane, player: *const Player, rate: f64) bool {
    const now: Status = .of(player, rate);
    return !std.mem.eql(u8, now.text(), pane.status.text()) or !std.mem.eql(u8, now.sky(), pane.status.sky());
}

pub fn drawStatus(pane: *MessagePane, canvas: *Canvas, player: *const Player, rate: f64) void {
    pane.status = .of(player, rate);
    const box = pane.statusBox();
    const width = pane.font.width;
    const words = pane.status.text();
    const sky = pane.status.sky();
    canvas.fill(box, theme.background);
    canvas.text(pane.font, box.x, box.y, box, theme.phosphor, words);
    const after = box.x + @as(i32, @intCast(words.len + 2)) * width;
    canvas.text(pane.font, @max(after, box.right() - @as(i32, @intCast(sky.len)) * width), box.y, box, theme.text, sky);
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
