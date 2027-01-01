//! A clock in a corner of the dome view. Lower left: the time code by the
//! pictures of the show. Upper left: the time code that the show follows.
//! Lower right: the date and time of the sky. The operator window draws it, not
//! the renderer, so that no picture of the dome has it. Its words are written
//! smaller, never wrapped, where they would reach into the dome circle.
const std = @import("std");
const Box = @import("Box.zig");
const Canvas = @import("Canvas.zig");
const ClockFonts = @import("ClockFonts.zig");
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
/// The square of the dome view, whose circle the words stay out of.
dome: Box,
/// Of the words as last drawn.
font: Canvas.Font,
/// The same in italic, for the Julian date; null until the clock is drawn.
italic: ?Canvas.Font = null,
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
    return .{ .kind = kind, .box = .{ .x = left, .y = top, .width = width, .height = height }, .dome = dome, .font = font, .gap = gap };
}

pub fn setSyncRate(clock: *DomeClock, settings: *const Settings) void {
    clock.rate = settings.sync_fps;
    clock.drop_frame = settings.sync_dropframe;
}

pub fn text(clock: *const DomeClock) []const u8 {
    return clock.buffer[0..clock.length];
}

/// Draws it, if it is not as last drawn.
pub fn refresh(clock: *DomeClock, canvas: *Canvas, fonts: *ClockFonts, player: *const Player) bool {
    var buffer: show_clock.Buffer = undefined;
    const new_text = clock.textOf(&buffer, player);
    if (std.mem.eql(u8, new_text, clock.text())) return false;
    clock.draw(canvas, fonts, player);
    return true;
}

pub fn draw(clock: *DomeClock, canvas: *Canvas, fonts: *ClockFonts, player: *const Player) void {
    clock.length = clock.textOf(&clock.buffer, player).len;
    clock.fit(canvas, fonts);
    canvas.fill(clock.box, theme.bezel);
    clock.write(canvas);
}

/// Only the words, over what is there.
pub fn write(clock: *const DomeClock, canvas: *Canvas) void {
    const words = clock.lines();
    for (words, clock.rows(clock.font), 0..) |line, row, i| {
        if (line.len == 0) continue;
        // Under a calendar date, the Julian date is a note.
        const julian = clock.kind == .sky and i == 3;
        const faint = if (clock.kind == .sky) i == 0 or julian else i + 1 < words.len;
        const font = if (julian) clock.italic orelse clock.font else clock.font;
        canvas.text(font, row.x, row.y, clock.box, if (faint) theme.faint else theme.text, line);
    }
}

/// True if no word written in `font` reaches into the dome circle.
pub fn clearOfDome(clock: *const DomeClock, font: Canvas.Font) bool {
    const radius = @divTrunc(@min(clock.dome.width, clock.dome.height), 2) + clock.gap;
    const center_x = clock.dome.x + @divTrunc(clock.dome.width, 2);
    const center_y = clock.dome.y + @divTrunc(clock.dome.height, 2);
    for (clock.lines(), clock.rows(font)) |line, row| {
        if (line.len == 0) continue;
        // The point of the row nearest to the middle of the dome.
        const dx: i64 = center_x - std.math.clamp(center_x, row.x, row.right());
        const dy: i64 = center_y - std.math.clamp(center_y, row.y, row.bottom());
        if (dx * dx + dy * dy < @as(i64, radius) * radius) return false;
    }
    return true;
}

/// Takes the tallest font whose words stay out of the dome circle; the
/// smallest if none does.
fn fit(clock: *DomeClock, canvas: *Canvas, fonts: *ClockFonts) void {
    var height = fonts.tallest;
    while (true) : (height -= 1) {
        const font = fonts.get(canvas, height) orelse return;
        clock.font = font;
        clock.italic = fonts.getItalic(canvas, height);
        if (height <= layout_constants.clock_font_min_height or clock.clearOfDome(font)) return;
    }
}

fn lines(clock: *const DomeClock) [4][]const u8 {
    switch (clock.kind) {
        .render, .sync => {
            const label, const code = std.mem.cutScalar(u8, clock.text(), '\n') orelse .{ "", "" };
            return .{ "", "", label, code };
        },
        .sky => {
            const parts = show_clock.lines(clock.text());
            return .{ "Sky", parts[0], parts[1], parts[2] };
        },
    }
}

/// Where each line is written in `font`: from the bottom up, without the
/// empty ones, which get an empty box.
fn rows(clock: *const DomeClock, font: Canvas.Font) [4]Box {
    var out: [4]Box = @splat(.{});
    var y = clock.box.bottom() - clock.gap;
    const all = clock.lines();
    var i = all.len;
    while (i > 0) {
        i -= 1;
        const line = all[i];
        if (line.len == 0) continue;
        y -= font.height;
        const width = @as(i32, @intCast(line.len)) * font.width;
        const x = switch (clock.kind) {
            .render, .sync => clock.box.x + clock.gap,
            .sky => clock.box.right() - clock.gap - width,
        };
        out[i] = .{ .x = x, .y = y, .width = width, .height = font.height };
    }
    return out;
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
