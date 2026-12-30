//! A clock in a corner of the dome view. Lower left: the time code by the
//! pictures of the show. Upper left: the time code that the show follows.
//! Lower right: the date and time of the sky. The operator window draws it, not
//! the renderer, so that no picture of the dome has it.
const std = @import("std");
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const Player = @import("../show/Player.zig");
const Stage = @import("../show/Stage.zig");
const layout_constants = @import("../constants/layout.zig");
const show_clock = @import("show_clock.zig");
const theme = @import("theme.zig");
const Settings = @import("../theater/Settings.zig");
const Rate = @import("../show/frame_rate.zig").Rate;
const updateRate = @import("../show/pace.zig").updateRate;

const DomeClock = @This();

pub const Kind = enum { render, sync, sky };

kind: Kind,
box: Box,
font: Canvas.Font,
gap: i32,
/// Of the time code that the show follows.
rate: Rate = .render,
drop_frame: bool = true,
/// As last drawn.
buffer: show_clock.Buffer = undefined,
length: usize = 0,

pub fn init(kind: Kind, dome: Box, font: Canvas.Font, gap: i32) DomeClock {
    const width = @min(layout_constants.clock_columns * font.width + gap, dome.width);
    const height = @min(switch (kind) {
        .sync => 2 * (font.height + gap),
        .render => 3 * font.height + gap,
        .sky => 4 * font.height + gap,
    }, dome.height);
    const left = if (kind == .sky) dome.right() - width else dome.x;
    const top = if (kind == .sync) dome.y else dome.bottom() - height;
    return .{ .kind = kind, .box = .{ .x = left, .y = top, .width = width, .height = height }, .font = font, .gap = gap };
}

pub fn setSyncRate(clock: *DomeClock, settings: *const Settings) void {
    clock.rate = settings.sync_fps;
    clock.drop_frame = settings.sync_dropframe;
}

pub fn text(clock: *const DomeClock) []const u8 {
    return clock.buffer[0..clock.length];
}

/// Draws it, if it is not as last drawn.
pub fn refresh(clock: *DomeClock, canvas: *Canvas, player: *const Player) bool {
    var buffer: show_clock.Buffer = undefined;
    const new_text = clock.textOf(&buffer, player);
    if (std.mem.eql(u8, new_text, clock.text())) return false;
    clock.draw(canvas, player);
    return true;
}

pub fn draw(clock: *DomeClock, canvas: *Canvas, player: *const Player) void {
    clock.length = clock.textOf(&clock.buffer, player).len;
    canvas.fill(clock.box, theme.bezel);
    clock.write(canvas);
}

/// Only the words, over what is there.
pub fn write(clock: *const DomeClock, canvas: *Canvas) void {
    const font = clock.font;
    const lines: [4][]const u8 = switch (clock.kind) {
        .render, .sync => blk: {
            const label, const code = std.mem.cutScalar(u8, clock.text(), '\n') orelse .{ "", "" };
            break :blk .{ "", "", label, code };
        },
        .sky => blk: {
            const parts = show_clock.lines(clock.text());
            break :blk .{ "Sky", parts[0], parts[1], parts[2] };
        },
    };
    // From the bottom up, without the empty ones.
    var y = clock.box.bottom() - clock.gap;
    var i = lines.len;
    while (i > 0) {
        i -= 1;
        const line = lines[i];
        if (line.len == 0) continue;
        y -= font.height;
        const x = switch (clock.kind) {
            .render, .sync => clock.box.x + clock.gap,
            .sky => clock.box.right() - clock.gap - @as(i32, @intCast(line.len)) * font.width,
        };
        const faint = if (clock.kind == .sky) i == 0 else i + 1 < lines.len;
        canvas.text(font, x, y, clock.box, if (faint) theme.faint else theme.text, line);
    }
}

fn textOf(clock: *const DomeClock, buffer: *show_clock.Buffer, player: *const Player) []const u8 {
    if (clock.kind != .sky) {
        var out: std.Io.Writer = .fixed(buffer);
        clock.writeCode(&out, player) catch {};
        return out.buffered();
    }
    const date = player.stage.bodies.items[Stage.observer].values.get(.date)[0];
    return show_clock.withJulian(buffer, date, player.site.zone);
}

/// The label and, on the next line, the code. For the pictures, it is the time
/// that the show follows, or else the show clock.
fn writeCode(clock: *const DomeClock, out: *std.Io.Writer, player: *const Player) std.Io.Writer.Error!void {
    const updates = updateRate(player);
    const now = player.stage.now;
    const followed = if (player.code.mode == .ignore) null else player.code.at(now);
    const sync = clock.kind == .sync;
    // 29.97 pictures a second are counted as that, not as about 30.
    const pictures: Rate = .ofPictures(updates);
    const rate = if (sync and clock.rate != .render) clock.rate else pictures;
    try out.writeAll(if (sync) "Sync SMPTE " else "Render SMPTE ");
    try rate.writeTitle(out, clock.drop_frame, updates);
    try out.writeByte('\n');
    if (sync and followed == null) return out.writeAll("--:--:--:--");
    if (rate == .render) return rate.write(out, followed orelse now, clock.drop_frame, updates);
    // The followed code runs at the speed of its own rate.
    const followed_rate = if (clock.rate == .render) pictures else clock.rate;
    const real = if (followed) |it| it / followed_rate.speed(clock.drop_frame) else now;
    try rate.write(out, real * rate.speed(clock.drop_frame), clock.drop_frame, updates);
}
