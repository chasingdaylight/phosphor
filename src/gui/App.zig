//! The operator's screen: runs the player, draws the panes, and takes the
//! input. The renderer, a separate process, draws the dome and the audience
//! view; see Link.zig. Without a GPU the dome is drawn here.
const std = @import("std");
const Box = @import("Box.zig");
const ButtonPane = @import("ButtonPane.zig");
const Canvas = @import("Canvas.zig");
const ConsolePane = @import("ConsolePane.zig");
const Fallback = @import("Fallback.zig");
const MessagePane = @import("MessagePane.zig");
const Screen = @import("Screen.zig");
const ValueField = @import("ValueField.zig");
const View = @import("View.zig");
const renderer_buttons = @import("renderer_buttons.zig");
const layout = @import("layout.zig");
const theme = @import("theme.zig");
const lines_kept = @import("../constants/scrollback.zig");
const Event = @import("Window.zig").Event;
const Console = @import("../console/Console.zig");
const History = @import("../console/History.zig");
const Defocus = @import("../render/beam.zig").Defocus;
const tone = @import("../render/tone.zig");
const Lids = @import("../gpu/cover.zig").Lids;
const Player = @import("../show/Player.zig");
const DialInput = @import("../show/dials/Input.zig");
const Theater = @import("../theater/Theater.zig");

const App = @This();

pub const Error = Canvas.Error || error{OutOfMemory};

/// What F11 fills the window with.
pub const Full = @import("../cli/gui.zig").Full;

/// A mouse button held in the audience view.
const Drag = struct { last: Event.At, far: i32 = 0 };

/// Where the mouse selects, and what Copy and Select all apply to.
const Text = enum { line, commands, messages, playing };

/// Pixels the mouse may move during a click.
const click_slack = 4;
const cursor_period = 1.0;

gpa: std.mem.Allocator,
io: std.Io,
player: *Player,
theater: Theater,
console: Console,
look: tone.Look,
/// From the settings.
defocus: Defocus = .{},
/// Lines of text kept for scrolling back, from the settings.
scrollback: usize = lines_kept.usual,
/// Draws the dome if there is no GPU.
fallback: ?Fallback = null,
screen: ?Screen = null,
scale: f64 = 1,
full: Full = .none,
/// The keys walk through the theater instead of typing.
walking: bool = false,
drag: ?Drag = null,
text: Text = .line,
/// Where the mouse is while it selects or holds a scroll bar.
pulled: ?Event.At = null,
pressed: ?ButtonPane.Button = null,
/// Lets external dials turn those here, from their own thread.
dial_input: DialInput = .{},
/// Factor that Shift or Ctrl applies to the turn of a dial.
dial_share: f64 = 1,
/// Pictures per second, smoothed.
rate: f64 = 0,
/// Time since the last key, for the blinking cursor.
idle: f64 = 0,
/// Status of the renderer.
renderer: renderer_buttons.Status = .{},
/// What its buttons asked for, until it is done.
wanted: ?renderer_buttons.Wish = null,
/// The dome changed.
stale: bool = true,
/// Input changed something in the panes.
touched: bool = true,
drawn: Seen = .{},

/// What changes by itself in the panes. Between tenths of a second only the
/// status line and the dials are drawn.
const Seen = struct { tenths: i64 = -1, rate: i64 = 0, messages: usize = 0, playing: usize = 0, blink: bool = false, beam: bool = false, lens_closed: bool = false, paused: bool = false, renderer: renderer_buttons.Status = .{} };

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

/// Where the dome master is shown; null if it is not.
pub fn domeBox(app: *const App) ?Box {
    const screen = if (app.screen) |*it| it else return null;
    return switch (app.full) {
        .none => screen.dome,
        .dome => layout.square(screen.canvas.width, screen.canvas.height),
        .audience => null,
    };
}

/// The color around the dome master. Null in the full screen, which may be
/// the picture of a projector.
pub fn bezel(app: *const App) ?u32 {
    return if (app.full == .none) theme.bezel else null;
}

/// Where the audience view is shown; null if it is not.
pub fn audienceBox(app: *const App) ?Box {
    const screen = if (app.screen) |*it| it else return null;
    const box: Box = switch (app.full) {
        // The line below it is for text.
        .none => .{ .x = screen.audience.x, .y = screen.audience.y, .width = screen.audience.width, .height = screen.audience.height - screen.lineHeight() },
        .dome => return null,
        .audience => .{ .width = @intCast(screen.canvas.width), .height = screen.statusBar().box.y },
    };
    return if (box.width > 0 and box.height > 0) box else null;
}

/// Fills the screen with `wish`, or goes back if already filled.
pub fn toggleFull(app: *App, wish: Full) void {
    app.fill(if (app.full == .none) wish else .none);
}

/// The audience view needs a GPU.
fn fill(app: *App, wish: Full) void {
    app.full = if (wish == .audience and app.fallback != null) .dome else wish;
    app.drag = null;
    app.walking = app.full == .audience;
    app.touched = true;
    app.stale = true;
}

pub fn handle(app: *App, event: Event) error{OutOfMemory}!void {
    const screen = if (app.screen) |*it| it else return;
    switch (event) {
        .move => |at| return app.moved(at),
        .full => |wish| return app.toggleFull(wish),
        .cut, .copy, .paste, .context, .menu => return,
        .blur => {
            if (try screen.dials.leave(app.player)) app.stale = true;
            app.touched = true;
            return;
        },
        else => {},
    }
    app.idle = 0;
    app.touched = true;
    if (app.full == .none and screen.dials.busy() and try app.toDials(screen, event)) return;
    switch (event) {
        .char => |char| if (!app.walking and app.full == .none) {
            app.typing(screen);
            try app.console.insert(char);
        },
        .key => |key| if (app.full != .none) switch (key) {
            .escape => app.fill(.none),
            .tab => app.fill(if (app.full == .dome) .audience else .dome),
            .backspace => if (app.full == .audience) app.theater.reset(),
            else => {},
        } else if (app.walking) {
            if (key == .escape) app.walking = false;
            if (key == .backspace) app.theater.reset();
        } else if ((key == .page_up or key == .page_down) and app.console.items().len == 0) {
            const pages: i64 = if (key == .page_up) 1 else -1;
            switch (app.text) {
                .messages, .playing => screen.messages.view.page(app.messages(), pages),
                .line, .commands => screen.console.view.page(app.commands(), pages),
            }
        } else {
            app.typing(screen);
            try app.console.press(key);
            app.stale = true;
        },
        .mark => |key| if (!app.walking and app.full == .none) {
            app.typing(screen);
            try app.console.extend(key);
        },
        .select_all => if (app.full == .none) switch (app.text) {
            .line => app.console.selectAll(),
            .commands => screen.console.view.selectAll(app.commands()),
            .messages => screen.messages.view.selectAll(app.messages()),
            .playing => screen.messages.playing.selectAll(screen.messages.playingLine()),
        },
        .up => {
            app.pressed = null;
            app.pulled = null;
            screen.dials.release();
            screen.messages.view.held = .nothing;
            screen.messages.playing.held = .nothing;
            screen.console.view.held = .nothing;
            app.release();
        },
        .down => |at| try app.pressedAt(screen, at),
        .wheel => |it| try app.wheeled(screen, it.at, it.lines),
        .move, .full, .cut, .copy, .paste, .context, .menu, .blur => {},
    }
}

/// Handles keys while the dials take them. False for any other event.
fn toDials(app: *App, screen: *Screen, event: Event) error{OutOfMemory}!bool {
    const field = screen.dials.editing();
    switch (event) {
        .char => |char| if (field) |it| it.insert(&.{char}),
        .select_all => if (field) |it| it.selectAll(),
        .key, .mark => |key| if (try screen.dials.key(app.player, key, event == .mark)) {
            app.stale = true;
        },
        else => return false,
    }
    return true;
}

fn pressedAt(app: *App, screen: *Screen, at: Event.At) error{OutOfMemory}!void {
    if (app.full == .none and try screen.dials.press(app.player, at.x, at.y)) {
        app.walking = false;
        app.stale = true;
        return;
    }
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
    if (screen.buttons.at(at.x, at.y)) |button| {
        app.pressed = button;
        return switch (button) {
            .box => |number| app.player.press(number),
            .system => |it| it.press(app.player),
            .renderer => |it| if (it.wish(app.renderer)) |wish| {
                app.wanted = wish;
            },
            .previous => app.player.box.previousLevel(),
            .next => app.player.box.nextLevel(),
        };
    }
    app.walking = false;
    try app.pressedText(screen, at);
}

pub fn messages(app: *const App) MessagePane.Source {
    return .{ .player = app.player };
}

pub fn commands(app: *const App) ConsolePane.Output {
    return .{ .console = &app.console };
}

/// Shows the typed line and makes it the target of the clipboard.
fn typing(app: *App, screen: *Screen) void {
    screen.console.view.scroll = 0;
    screen.console.view.clear();
    screen.messages.view.clear();
    screen.messages.playing.clear();
    app.text = .line;
}

fn pressedText(app: *App, screen: *Screen, at: Event.At) error{OutOfMemory}!void {
    if (!screen.console.box.holds(at.x, at.y) and !screen.messages.box.holds(at.x, at.y)) return;
    // Only one has a selection, but a scroll bar can be held besides.
    if (screen.messages.playing.press(screen.messages.playingLine(), at.x, at.y)) {
        app.text = .playing;
        app.pulled = at;
        screen.messages.view.clear();
        screen.console.view.clear();
    } else if (screen.messages.view.press(app.messages(), at.x, at.y)) {
        app.text = .messages;
        app.pulled = at;
        if (screen.messages.view.held == .text) screen.console.view.clear();
    } else if (screen.console.view.press(app.commands(), at.x, at.y)) {
        app.text = .commands;
        app.pulled = at;
    } else if (screen.console.box.holds(at.x, at.y)) {
        app.text = .line;
        if (screen.console.charAt(at.x, at.y)) |place| {
            app.pulled = at;
            return app.console.point(place, false);
        }
    }
    if (screen.messages.view.held != .bar and screen.console.view.held != .bar) app.console.mark = null;
}

/// Repeats while the button is held, so that the text scrolls.
fn pull(app: *App) error{OutOfMemory}!void {
    const at = app.pulled orelse return;
    const screen = if (app.screen) |*it| it else return;
    app.touched = true;
    switch (app.text) {
        .messages => screen.messages.view.drag(app.messages(), at.x, at.y),
        .playing => screen.messages.playing.drag(screen.messages.playingLine(), at.x, at.y),
        .commands => screen.console.view.drag(app.commands(), at.x, at.y),
        .line => if (app.console.line.items.len > 0) try app.console.point(screen.console.charNear(at.x), true),
    }
}

/// True over the messages, the command window, and a dial value being edited.
/// Not in full screen.
pub fn overText(app: *const App, at: Event.At) bool {
    const screen = if (app.screen) |*it| it else return false;
    if (app.full != .none) return false;
    if (screen.dials.editsAt(at.x, at.y)) return true;
    return (screen.messages.box.holds(at.x, at.y) or screen.console.box.holds(at.x, at.y));
}

/// The dial value being edited.
fn dialField(app: *App) ?*ValueField {
    return if (app.screen) |*screen| screen.dials.editing() else null;
}

/// The selection, which the caller frees; null if there is none.
pub fn copy(app: *App, gpa: std.mem.Allocator) error{OutOfMemory}!?[]u8 {
    const screen = if (app.screen) |*it| it else return null;
    if (app.full != .none) return null;
    if (app.dialField()) |field| return if (field.selected().len > 0) try gpa.dupe(u8, field.selected()) else null;
    return switch (app.text) {
        .line => if (app.console.selected()) |it| try gpa.dupe(u8, app.console.line.items[it[0]..it[1]]) else null,
        .commands => screen.console.view.copy(gpa, app.commands()),
        .messages => screen.messages.view.copy(gpa, app.messages()),
        .playing => screen.messages.playing.copy(gpa, screen.messages.playingLine()),
    };
}

/// Only typed text can be cut.
pub fn cut(app: *App) error{OutOfMemory}!void {
    app.touched = true;
    if (app.dialField()) |field| return field.remove();
    if (app.text == .line) try app.console.removeSelected();
}

pub fn paste(app: *App, words: []const u8) error{OutOfMemory}!void {
    const screen = if (app.screen) |*it| it else return;
    if (app.full != .none) return;
    app.idle = 0;
    app.touched = true;
    if (screen.dials.editing()) |field| return field.insert(words);
    app.walking = false;
    app.typing(screen);
    try app.console.paste(words);
}

pub fn setTheater(app: *App, settings: Theater.Settings) error{OutOfMemory}!void {
    app.stale = true;
    return app.theater.configure(app.gpa, settings);
}

fn wheeled(app: *App, screen: *Screen, at: Event.At, lines: i32) error{OutOfMemory}!void {
    if (app.audienceBox()) |box| if (box.holds(at.x, at.y)) return app.theater.zoom(@floatFromInt(lines));
    if (app.full != .none) return;
    switch (try screen.dials.wheel(app.player, at.x, at.y, lines, app.dial_share)) {
        .turned => {
            app.stale = true;
            return;
        },
        .here => return,
        .elsewhere => {},
    }
    if (screen.console.box.holds(at.x, at.y)) screen.console.wheel(&app.console, at.x, at.y, lines);
    if (screen.messages.box.holds(at.x, at.y)) screen.messages.view.scrollBy(app.messages(), lines);
}

fn moved(app: *App, at: Event.At) error{OutOfMemory}!void {
    if (app.pulled != null) app.pulled = at;
    if (app.full == .none) if (app.screen) |*screen| {
        if (try screen.dials.moved(app.player, at.x, at.y, app.dial_share)) app.stale = true;
        if (screen.dials.busy()) app.touched = true;
    };
    const box = app.audienceBox() orelse return;
    const drag = if (app.drag) |*it| it else return;
    const dx = at.x - drag.last.x;
    const dy = at.y - drag.last.y;
    drag.last = at;
    drag.far += @as(i32, @intCast(@abs(dx) + @abs(dy)));
    const high: f64 = @floatFromInt(box.height);
    app.theater.look(@as(f64, @floatFromInt(dx)) / high, @as(f64, @floatFromInt(dy)) / high);
}

/// A press in the audience view that did not turn it is a click.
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

/// The present position of the lens cover.
pub fn lids(app: *const App) Lids {
    return .at(app.player.stage.cover.opening);
}

/// What the renderer is told about the picture in the window.
pub fn view(app: *const App) View {
    return .{
        .dome = app.domeBox(),
        .audience = app.audienceBox(),
        .bezel = app.bezel(),
        .full = app.full,
        .look = app.lookNow(),
        .defocus = app.defocus,
        .beam_width = app.theater.settings.beamWidth(),
    };
}

/// The present look of the dome, from the settings.
pub fn lookNow(app: *const App) tone.Look {
    var look = app.look;
    look.exposure *= app.theater.settings.beamBrightness();
    return look;
}

/// Advances the show by `seconds`.
pub fn advance(app: *App, seconds: f64) error{OutOfMemory}!void {
    app.idle += seconds;
    try app.pull();
    if (app.player.ahead) |ahead| if (try ahead.poll(app.player)) {
        app.stale = true;
    };
    if (try app.dial_input.apply(&app.player.devices.dials, &app.player.stage, seconds)) app.stale = true;
    if (app.player.paused and app.player.nap == null and !app.player.stage.cover.moving()) return;
    try app.player.advance(app.player.time + seconds);
    app.stale = true;
}

/// Draws the panes if they changed. Null if not, or before the first
/// `resize`.
pub fn draw(app: *App) error{OutOfMemory}!?*Canvas {
    const screen = if (app.screen) |*it| it else return null;
    const blink = @mod(app.idle, cursor_period) < cursor_period / 2.0;
    const seen: Seen = .{
        .tenths = @intFromFloat(app.player.stage.now * 10),
        .rate = if (app.full == .audience) @intFromFloat(@round(app.rate)) else 0,
        .messages = app.player.messages.items.len,
        .playing = app.player.playing(),
        .blink = blink and !app.walking and !screen.dials.busy(),
        .beam = app.player.stage.beam_on,
        .lens_closed = app.player.stage.cover.wanted == .closed,
        .paused = app.player.paused,
        .renderer = app.renderer,
    };
    const dome_here = app.fallback != null and app.stale;
    if (!app.touched and !dome_here and std.meta.eql(seen, app.drawn)) return if (app.full == .none) screen.drawLive(app.player, app.rate, blink) else null;
    app.touched = false;
    app.drawn = seen;
    const canvas = &screen.canvas;
    canvas.parts = null;
    if (app.full != .none) {
        canvas.fill(canvas.whole(), 0);
        if (app.full == .audience) screen.statusBar().draw(canvas, app.player, app.rate);
    } else {
        screen.messages.view.limit = app.scrollback;
        screen.console.view.limit = app.scrollback;
        screen.messages.draw(canvas, app.player, app.rate);
        screen.buttons.draw(canvas, app.player, app.renderer, app.pressed);
        screen.console.draw(canvas, &app.console, seen.blink);
        screen.drawAudienceLine(app.fallback == null, app.walking);
        if (app.fallback == null) if (app.renderer.absent()) |words| screen.drawAbsent(words);
        // Drawn last: the list of the dials covers the other panes.
        screen.dials.draw(canvas, app.player, blink);
    }
    canvas.sync();
    if (app.fallback) |*fallback| if (app.domeBox()) |box| {
        fallback.table.exposure = app.lookNow().exposure;
        try fallback.draw(app.gpa, app.io, canvas, box, &app.player.stage, app.theater.settings.beamWidth(), app.defocus, app.bezel(), app.lids());
        app.stale = false;
    };
    return canvas;
}
