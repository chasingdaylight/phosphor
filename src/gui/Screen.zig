//! The canvas and the panes: what depends on the window size.
const std = @import("std");
const Box = @import("Box.zig");
const ButtonPane = @import("ButtonPane.zig");
const Canvas = @import("Canvas.zig");
const CatchUp = @import("CatchUp.zig");
const ConsolePane = @import("ConsolePane.zig");
const DialPane = @import("DialPane.zig");
const DomeClock = @import("DomeClock.zig");
const MessagePane = @import("MessagePane.zig");
const StatusBar = @import("StatusBar.zig");
const View = @import("View.zig");
const layout = @import("layout.zig");
const theme = @import("theme.zig");
const Player = @import("../show/Player.zig");

const Screen = @This();

/// The clocks, the status bar, the dials, and the list that opens from them.
pub const most_parts = 6;

canvas: Canvas,
font: Canvas.Font,
dome: Box,
audience: Box,
/// In the corners of the dome.
clocks: std.EnumArray(DomeClock.Kind, DomeClock),
status: StatusBar,
messages: MessagePane,
buttons: ButtonPane,
dials: DialPane,
console: ConsolePane,
/// What `drawLive` drew.
parts: [most_parts]Box = undefined,

pub fn init(width: u32, height: u32, scale: f64) (Canvas.Error || error{OutOfMemory})!Screen {
    const panes = layout.of(width, height, scale);
    const gap: i32 = @intFromFloat(@round(8 * scale));
    var canvas: Canvas = try .init(width, height);
    errdefer canvas.deinit();
    const font = try canvas.newFont(@intFromFloat(@round(18 * scale)), false);
    errdefer font.deinit();
    const buttons: ButtonPane = try .init(&canvas, panes.buttons, font, gap);
    errdefer buttons.deinit();
    return .{
        .canvas = canvas,
        .font = font,
        .dome = panes.dome,
        .audience = panes.audience,
        .clocks = .init(.{ .render = .init(.render, panes.dome, font, gap), .sync = .init(.sync, panes.dome, font, gap), .sky = .init(.sky, panes.dome, font, gap) }),
        .status = .{ .box = panes.status, .font = font, .gap = gap },
        .messages = .{ .box = panes.messages, .font = font, .gap = gap, .view = .{ .font = font }, .playing = .{ .font = font } },
        .buttons = buttons,
        .dials = try .init(&canvas, panes.dials, font, gap),
        .console = .{ .box = panes.console, .font = font, .gap = gap, .view = .{ .font = font } },
    };
}

pub fn deinit(screen: *Screen) void {
    screen.dials.deinit();
    screen.buttons.deinit();
    screen.font.deinit();
    screen.canvas.deinit();
}

/// Height of the line below the audience view.
pub fn lineHeight(screen: *const Screen) i32 {
    return screen.font.height + 4;
}

/// Draws only what changes with every picture; null if nothing changed.
pub fn drawLive(screen: *Screen, player: *const Player, rate: f64, catch_up: *const CatchUp, blink: bool) ?*Canvas {
    const canvas = &screen.canvas;
    var parts: std.ArrayList(Box) = .initBuffer(&screen.parts);
    for (&screen.clocks.values) |*clock| if (clock.refresh(canvas, player)) parts.appendAssumeCapacity(clock.box);
    var covers = false;
    if (screen.status.refresh(canvas, player, rate, catch_up)) {
        parts.appendAssumeCapacity(screen.status.box);
        // An open list may reach over the bar.
        if (screen.dials.listBox()) |list| covers = list.bottom() > screen.status.box.y;
    }
    if (covers or screen.dials.changed(player, blink)) {
        screen.dials.draw(canvas, player, blink);
        parts.appendAssumeCapacity(screen.dials.box);
        if (screen.dials.listBox()) |box| parts.appendAssumeCapacity(box);
    }
    if (parts.items.len == 0) return null;
    canvas.sync();
    canvas.parts = parts.items;
    return canvas;
}

/// Where the clocks are.
pub fn corners(screen: *const Screen) View.Corners {
    var boxes: View.Corners = undefined;
    for (&boxes, screen.clocks.values) |*box, clock| box.* = clock.box;
    return boxes;
}

/// Only the words of the clocks, over a dome drawn on the canvas.
pub fn writeClocks(screen: *Screen) void {
    for (&screen.clocks.values) |*clock| clock.write(&screen.canvas);
    screen.canvas.sync();
}

/// Shown in place of the dome while nobody draws it.
pub fn drawAbsent(screen: *Screen, words: []const u8) void {
    const box = screen.dome;
    screen.canvas.fill(box, theme.bezel);
    const width = @as(i32, @intCast(words.len)) * screen.font.width;
    screen.canvas.text(screen.font, box.x + @divTrunc(box.width - width, 2), box.y + @divTrunc(box.height - screen.font.height, 2), box, theme.faint, words);
}

pub fn drawAudienceLine(screen: *Screen, has_gpu: bool, walking: bool) void {
    const canvas = &screen.canvas;
    const box = screen.audience;
    canvas.fill(box, theme.background);
    const words = if (!has_gpu)
        "The audience view needs Vulkan 1.3."
    else if (walking)
        "W A S D E Q move, wheel zooms, Backspace resets, Esc back to typing"
    else
        "AUDIENCE  drag to look, click a seat or the floor to go there";
    canvas.text(screen.font, box.x + screen.messages.gap, box.bottom() - screen.font.height - 2, box, if (walking) theme.phosphor else theme.faint, words);
}
