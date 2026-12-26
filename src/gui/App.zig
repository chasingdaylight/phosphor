//! The operator's screen: runs the player, draws the panes and takes
//! the input. The dome and the audience's view come from the GPU; see
//! Renderer.zig. Without one the dome is drawn here.
const std = @import("std");
const Box = @import("Box.zig");
const ButtonPane = @import("ButtonPane.zig");
const Canvas = @import("Canvas.zig");
const ConsolePane = @import("ConsolePane.zig");
const Fallback = @import("Fallback.zig");
const MessagePane = @import("MessagePane.zig");
const RoomPane = @import("RoomPane.zig");
const layout = @import("layout.zig");
const theme = @import("theme.zig");
const Event = @import("Window.zig").Event;
const Console = @import("../console/Console.zig");
const History = @import("../console/History.zig");
const tone = @import("../render/tone.zig");
const Player = @import("../show/Player.zig");
const Theater = @import("../theater/Theater.zig");

const App = @This();

pub const Error = Canvas.Error || error{OutOfMemory};

/// What F11 fills the window with.
pub const Full = @import("../cli/gui.zig").Full;

/// What depends on the window's size.
const Screen = struct {
    canvas: Canvas,
    font: Canvas.Font,
    dome: Box,
    audience: Box,
    messages: MessagePane,
    buttons: ButtonPane,
    room: RoomPane,
    console: ConsolePane,

    fn init(width: u32, height: u32, scale: f64) Error!Screen {
        const panes = layout.of(width, height, scale);
        const gap: i32 = @intFromFloat(@round(8 * scale));
        var canvas: Canvas = try .init(width, height);
        errdefer canvas.deinit();
        const font = try canvas.newFont(@intFromFloat(@round(18 * scale)), false);
        errdefer font.deinit();
        return .{
            .canvas = canvas,
            .font = font,
            .dome = panes.dome,
            .audience = panes.audience,
            .messages = .{ .box = panes.messages, .font = font, .gap = gap },
            .buttons = try .init(&canvas, panes.buttons, font, gap),
            .room = .{ .box = panes.room, .font = font, .gap = gap },
            .console = .{ .box = panes.console, .font = font, .gap = gap },
        };
    }

    fn deinit(screen: *Screen) void {
        screen.buttons.deinit();
        screen.font.deinit();
        screen.canvas.deinit();
    }
};

/// A mouse button held in the audience's view.
const Drag = struct { last: Event.At, far: i32 = 0 };

/// Pixels a click may stray.
const click_slack = 4;
const cursor_period = 1.0;

gpa: std.mem.Allocator,
io: std.Io,
player: *Player,
theater: Theater,
console: Console,
look: tone.Look,
/// Draws the dome where there is no GPU to do it.
fallback: ?Fallback = null,
screen: ?Screen = null,
scale: f64 = 1,
full: Full = .none,
/// The keys walk through the theater instead of typing.
walking: bool = false,
drag: ?Drag = null,
pressed: ?u8 = null,
/// Pictures per second, smoothed.
rate: f64 = 0,
/// Time since the last key, for the cursor.
idle: f64 = 0,
/// The dome changed.
stale: bool = true,
/// Something in the panes was changed by input.
touched: bool = true,
drawn: Seen = .{},

/// What the panes show that changes by itself.
const Seen = struct { tenths: i64 = -1, messages: usize = 0, playing: usize = 0, blink: bool = false };

pub fn init(gpa: std.mem.Allocator, io: std.Io, player: *Player, look: tone.Look, room: Theater.Settings, history: History) error{OutOfMemory}!App {
    player.holds = true;
    var theater: Theater = try .init(gpa, room);
    errdefer theater.deinit(gpa);
    return .{ .gpa = gpa, .io = io, .player = player, .theater = theater, .console = try .init(gpa, player, history), .look = look };
}

pub fn deinit(app: *App) void {
    if (app.fallback) |*fallback| fallback.deinit(app.gpa);
    if (app.screen) |*screen| screen.deinit();
    app.console.deinit();
    app.theater.deinit(app.gpa);
}

/// Fits the panes to the window. The canvas moves only here.
pub fn resize(app: *App, width: u32, height: u32, scale: f64) Error!void {
    if (app.screen) |*screen| {
        if (screen.canvas.width == width and screen.canvas.height == height and app.scale == scale) return;
    }
    const made: Screen = try .init(width, height, scale);
    if (app.screen) |*old| old.deinit();
    app.screen = made;
    app.scale = scale;
    app.touched = true;
    app.stale = true;
}

/// Where the dome master is shown now; null if it is not.
pub fn domeBox(app: *const App) ?Box {
    const screen = if (app.screen) |*it| it else return null;
    return switch (app.full) {
        .none => screen.dome,
        .dome => layout.square(screen.canvas.width, screen.canvas.height),
        .audience => null,
    };
}

/// What is around the dome master. Null in the full screen, which may
/// be a projector's picture.
pub fn bezel(app: *const App) ?u32 {
    return if (app.full == .none) theme.bezel else null;
}

/// Where the audience's view is shown now; null if it is not.
pub fn audienceBox(app: *const App) ?Box {
    const screen = if (app.screen) |*it| it else return null;
    const box: Box = switch (app.full) {
        // The line below is for words.
        .none => .{ .x = screen.audience.x, .y = screen.audience.y, .width = screen.audience.width, .height = screen.audience.height - screen.font.height - 4 },
        .dome => return null,
        .audience => .{ .width = @intCast(screen.canvas.width), .height = @intCast(screen.canvas.height) },
    };
    return if (box.width > 0 and box.height > 0) box else null;
}

pub fn toggleFull(app: *App) void {
    app.full = if (app.full == .none) .dome else .none;
    app.drag = null;
    app.walking = false;
    app.touched = true;
}

pub fn handle(app: *App, event: Event) error{OutOfMemory}!void {
    const screen = if (app.screen) |*it| it else return;
    switch (event) {
        .move => |at| return app.moved(at),
        .full => return app.toggleFull(),
        .paste, .menu => return,
        else => {},
    }
    app.idle = 0;
    app.touched = true;
    switch (event) {
        .char => |char| if (!app.walking and app.full == .none) {
            screen.console.scroll = 0;
            try app.console.insert(char);
        },
        .key => |key| if (app.full != .none) switch (key) {
            .escape => app.toggleFull(),
            .tab => {
                app.full = if (app.full == .dome) .audience else .dome;
                app.walking = app.full == .audience;
            },
            else => {},
        } else if (app.walking) {
            if (key == .escape) app.walking = false;
        } else {
            screen.console.scroll = 0;
            try app.console.press(key);
            app.stale = true;
        },
        .up => {
            app.pressed = null;
            app.release();
        },
        .down => |at| try app.pressedAt(screen, at),
        .wheel => |it| try app.wheeled(screen, it.at, it.lines),
        .move, .full, .paste, .menu => {},
    }
}

fn pressedAt(app: *App, screen: *Screen, at: Event.At) error{OutOfMemory}!void {
    if (app.audienceBox()) |box| if (box.holds(at.x, at.y)) {
        app.walking = true;
        app.drag = .{ .last = at };
        return;
    };
    if (app.full != .none) return;
    app.stale = true;
    if (screen.console.at(&app.console, at.x, at.y)) |index| {
        app.walking = false;
        return app.console.accept(index);
    }
    if (screen.room.at(at.x, at.y)) |change| return app.configure(change);
    if (screen.buttons.at(at.x, at.y)) |number| {
        app.pressed = number;
        return app.player.press(number);
    }
    app.walking = false;
}

fn configure(app: *App, what: RoomPane.Change) error{OutOfMemory}!void {
    app.stale = true;
    return app.theater.configure(app.gpa, RoomPane.apply(app.theater.settings, what));
}

fn wheeled(app: *App, screen: *Screen, at: Event.At, lines: i32) error{OutOfMemory}!void {
    if (app.audienceBox()) |box| if (box.holds(at.x, at.y)) return app.theater.zoom(@floatFromInt(lines));
    if (app.full != .none) return;
    if (screen.room.wheel(at.x, at.y, lines)) |change| return app.configure(change);
    if (screen.console.box.holds(at.x, at.y)) screen.console.wheel(&app.console, at.x, at.y, lines);
}

fn moved(app: *App, at: Event.At) void {
    const box = app.audienceBox() orelse return;
    const drag = if (app.drag) |*it| it else return;
    const dx = at.x - drag.last.x;
    const dy = at.y - drag.last.y;
    drag.last = at;
    drag.far += @as(i32, @intCast(@abs(dx) + @abs(dy)));
    const high: f64 = @floatFromInt(box.height);
    app.theater.look(@as(f64, @floatFromInt(dx)) / high, @as(f64, @floatFromInt(dy)) / high);
}

/// A press in the audience's view that did not turn it is a click.
fn release(app: *App) void {
    const drag = app.drag orelse return;
    app.drag = null;
    const box = app.audienceBox() orelse return;
    if (drag.far > click_slack) return;
    const wide: f64 = @floatFromInt(box.width);
    const high: f64 = @floatFromInt(box.height);
    const x = (@as(f64, @floatFromInt(drag.last.x - box.x)) + 0.5) / wide * 2 - 1;
    const y = 1 - (@as(f64, @floatFromInt(drag.last.y - box.y)) + 0.5) / high * 2;
    _ = app.theater.click(x, y, wide / high);
}

/// How the dome is shown now, by the settings.
pub fn lookNow(app: *const App) tone.Look {
    var look = app.look;
    look.exposure *= app.theater.settings.beamBrightness();
    return look;
}

/// Lets `seconds` pass in the show.
pub fn advance(app: *App, seconds: f64) error{OutOfMemory}!void {
    app.idle += seconds;
    if (app.player.paused) return;
    try app.player.advance(app.player.stage.now + seconds);
    app.stale = true;
}

/// Draws the panes if they changed; null if not, or before the first
/// `resize`.
pub fn draw(app: *App) error{OutOfMemory}!?*Canvas {
    const screen = if (app.screen) |*it| it else return null;
    const seen: Seen = .{
        .tenths = @intFromFloat(app.player.stage.now * 10),
        .messages = app.player.messages.items.len,
        .playing = app.player.playing(),
        .blink = !app.walking and @mod(app.idle, cursor_period) < cursor_period / 2.0,
    };
    const dome_here = app.fallback != null and app.stale;
    if (!app.touched and !dome_here and std.meta.eql(seen, app.drawn)) return null;
    app.touched = false;
    app.drawn = seen;
    const canvas = &screen.canvas;
    if (app.full != .none) {
        canvas.fill(.{ .width = @intCast(canvas.width), .height = @intCast(canvas.height) }, 0);
    } else {
        screen.messages.draw(canvas, app.player, app.rate);
        screen.buttons.draw(canvas, &app.player.box, app.pressed);
        screen.room.draw(canvas, app.theater.settings);
        screen.console.draw(canvas, &app.console, seen.blink);
        app.drawAudienceLine(screen);
    }
    canvas.sync();
    if (app.fallback) |*fallback| if (app.domeBox()) |box| {
        fallback.table.exposure = app.lookNow().exposure;
        try fallback.draw(app.gpa, app.io, canvas, box, &app.player.stage, app.theater.settings.beamWidth(), app.bezel() orelse 0);
        app.stale = false;
    };
    return canvas;
}

fn drawAudienceLine(app: *App, screen: *Screen) void {
    const canvas = &screen.canvas;
    const box = screen.audience;
    canvas.fill(box, theme.background);
    const words = if (app.fallback != null)
        "The audience's view needs Vulkan 1.3."
    else if (app.walking)
        "W A S D walk, E Q up and down, wheel zooms, Esc back to typing"
    else
        "AUDIENCE  drag to look, click a seat or the floor to go there";
    canvas.text(screen.font, box.x + screen.messages.gap, box.bottom() - screen.font.height - 2, box, if (app.walking) theme.phosphor else theme.faint, words);
}
