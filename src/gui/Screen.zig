//! The canvas and the panes: what depends on the window size.
const std = @import("std");
const Box = @import("Box.zig");
const ButtonPane = @import("ButtonPane.zig");
const Canvas = @import("Canvas.zig");
const CatchUp = @import("CatchUp.zig");
const ConsolePane = @import("ConsolePane.zig");
const DialPane = @import("DialPane.zig");
const ClockFonts = @import("ClockFonts.zig");
const DomeClock = @import("DomeClock.zig");
const InspectorPane = @import("InspectorPane.zig");
const MessagePane = @import("MessagePane.zig");
const StatusBar = @import("StatusBar.zig");
const StepPane = @import("StepPane.zig");
const View = @import("View.zig");
const layout = @import("layout.zig");
const theme = @import("theme.zig");
const widgets = @import("widgets.zig");
const Player = @import("../show/Player.zig");

const Screen = @This();

/// The clocks, the status bar, the dials, and the list that opens from them.
pub const max_updated_boxes = 6;

canvas: Canvas,
font: Canvas.Font,
/// The same in bold, for the inspector.
bold: Canvas.Font,
dome: Box,
theater: Box,
/// In the corners of the dome.
clocks: std.EnumArray(DomeClock.Kind, DomeClock),
clock_fonts: ClockFonts,
/// In the title row of the messages, under the dome.
steps: StepPane,
status: StatusBar,
messages: MessagePane,
buttons: ButtonPane,
dials: DialPane,
console: ConsolePane,
inspector: InspectorPane,
/// What `drawLive` drew.
updated_boxes: [max_updated_boxes]Box = undefined,

pub fn init(width: u32, height: u32, scale: f64) (Canvas.Error || error{OutOfMemory})!Screen {
    const panes = layout.of(width, height, scale);
    const gap: i32 = @intFromFloat(@round(8 * scale));
    var canvas: Canvas = try .init(width, height);
    errdefer canvas.deinit();
    const font = try canvas.newFont(@intFromFloat(@round(18 * scale)), false);
    errdefer font.deinit();
    const bold = try canvas.newFont(@intFromFloat(@round(18 * scale)), true);
    errdefer bold.deinit();
    const buttons: ButtonPane = try .init(&canvas, panes.buttons, font, gap);
    errdefer buttons.deinit();
    return .{
        .canvas = canvas,
        .font = font,
        .bold = bold,
        .dome = panes.dome,
        .theater = panes.theater,
        .clocks = .init(.{ .render = .init(.render, panes.dome, font, gap), .sync = .init(.sync, panes.dome, font, gap), .sky = .init(.sky, panes.dome, font, gap) }),
        .clock_fonts = .init(@intFromFloat(@round(18 * scale))),
        .steps = .init(panes.messages, font, gap, scale),
        .status = .{ .box = panes.status, .font = font, .gap = gap },
        .messages = .{ .box = panes.messages, .font = font, .gap = gap, .view = .{ .font = font }, .playing = .{ .font = font } },
        .buttons = buttons,
        .dials = try .init(&canvas, panes.dials, font, gap),
        .console = .{ .box = panes.console, .font = font, .gap = gap, .view = .{ .font = font } },
        .inspector = .{ .box = panes.inspector, .font = font, .gap = gap, .view = .{ .font = font, .bold = bold } },
    };
}

pub fn deinit(screen: *Screen) void {
    screen.dials.deinit();
    screen.buttons.deinit();
    screen.clock_fonts.deinit();
    screen.bold.deinit();
    screen.font.deinit();
    screen.canvas.deinit();
}

/// Height of the line below the theater view.
pub fn lineHeight(screen: *const Screen) i32 {
    return screen.font.height + 4;
}

/// Draws only what changes with every picture; null if nothing changed.
pub fn drawLive(screen: *Screen, player: *const Player, rate: f64, catch_up: *const CatchUp, blink: bool) ?*Canvas {
    const canvas = &screen.canvas;
    var parts: std.ArrayList(Box) = .initBuffer(&screen.updated_boxes);
    for (&screen.clocks.values) |*clock| if (clock.refresh(canvas, &screen.clock_fonts, player)) parts.appendAssumeCapacity(clock.box);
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
    canvas.updated_boxes = parts.items;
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
pub fn drawPlaceholder(screen: *Screen, message: []const u8) void {
    widgets.textBox(&screen.canvas, screen.font, screen.dome, message, .{ .fill = theme.bezel, .edge = null, .color = theme.faint });
}

pub fn drawTheaterLine(screen: *Screen, has_gpu: bool, walking: bool) void {
    const canvas = &screen.canvas;
    const box = screen.theater;
    canvas.fill(box, theme.background);
    const hint = if (!has_gpu)
        "The theater view needs Vulkan 1.3."
    else if (walking)
        "W A S D E Q move, Z C or wheel zoom, Backspace resets, Esc back to typing"
    else
        "Theater: drag to look, click a seat or the floor to go there";
    canvas.text(screen.font, box.x + screen.messages.gap, box.bottom() - screen.font.height - 2, box, if (walking) theme.phosphor else theme.faint, hint);
}
