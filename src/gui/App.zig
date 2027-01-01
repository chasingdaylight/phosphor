//! The operator's screen: runs the player, draws the panes, and takes the
//! input. The renderer, a separate process, draws the dome and the audience
//! view; see Link.zig. Without a GPU the dome is drawn here.
const std = @import("std");
const Box = @import("Box.zig");
const ButtonPane = @import("ButtonPane.zig");
const CatchUp = @import("CatchUp.zig");
const text_panes = @import("text_panes.zig");
const Canvas = @import("Canvas.zig");
const ConsolePane = @import("ConsolePane.zig");
const CpuRenderer = @import("CpuRenderer.zig");
const MessagePane = @import("MessagePane.zig");
const Screen = @import("Screen.zig");
const Stepping = @import("Stepping.zig");
const ValueField = @import("ValueField.zig");
const View = @import("View.zig");
const RendererState = @import("renderer_button.zig").State;
const layout = @import("layout.zig");
const theme = @import("theme.zig");
const scrollback_constants = @import("../constants/scrollback.zig");
const Event = @import("Window.zig").Event;
const Console = @import("../console/Console.zig");
const History = @import("../console/History.zig");
const Defocus = @import("../render/beam.zig").Defocus;
const tone = @import("../render/tone.zig");
const Lids = @import("../gpu/cover.zig").Lids;
const Player = @import("../show/Player.zig");
const ShowHistory = @import("../show/History.zig");
const room_buttons = @import("../show/room_buttons.zig");
const DialInput = @import("../show/dials/Input.zig");
const Steering = @import("../theater/Steering.zig");
const Theater = @import("../theater/Theater.zig");

const App = @This();

pub const Error = Canvas.Error || error{OutOfMemory};

/// What F11 fills the window with.
pub const Full = @import("../cli/gui.zig").Full;

const TextTarget = text_panes.Target;

const cursor_period = 1.0;

gpa: std.mem.Allocator,
io: std.Io,
player: *Player,
/// Takes all input to the player, so that a paused show can step back.
show_history: *ShowHistory,
stepping: Stepping = .{},
theater: Theater,
console: Console,
look: tone.Look,
/// From the settings.
defocus: Defocus = .{},
/// Lines of text kept for scrolling back, from the settings.
scrollback: usize = scrollback_constants.default,
/// Draws the dome if there is no GPU.
fallback: ?CpuRenderer = null,
screen: ?Screen = null,
scale: f64 = 1,
full: Full = .none,
/// The pictures that have a window of their own besides.
separate: View.Separate = .{},
/// The keys walk through the theater instead of typing.
walking: bool = false,
/// In the theater view.
steering: Steering = .{},
text_target: TextTarget = .line,
/// Where the mouse is while it selects or holds a scroll bar.
drag_position: ?Event.At = null,
pressed: ?ButtonPane.Button = null,
/// Lets external dials turn those here, from their own thread.
dial_input: DialInput = .{},
/// Factor that Shift or Ctrl applies to the turn of a dial.
dial_factor: f64 = 1,
/// Pictures per second, smoothed.
rate: f64 = 0,
/// Time since the last key, for the blinking cursor.
idle: f64 = 0,
renderer: RendererState = .none,
/// Runs the show fast after a long gap.
catch_up: CatchUp = .{},
/// The renderer button asked for another, until there is one.
restart: bool = false,
/// The dome changed.
dome_needs_redraw: bool = true,
/// Input changed something in the panes.
panes_need_redraw: bool = true,
last_drawn: PaneState = .{},

/// What changes by itself in the panes. Between tenths of a second only the
/// clocks, the status bar, and the dials are drawn.
const PaneState = struct { tenths: i64 = -1, rate: i64 = 0, messages: usize = 0, playing: usize = 0, blink: bool = false, beam: bool = false, lens_closed: bool = false, paused: bool = false, steps: bool = false, strobe: bool = false, house: bool = false, cove: u32 = 0, cove_up: bool = false, renderer: RendererState = .none };

pub fn init(gpa: std.mem.Allocator, io: std.Io, player: *Player, look: tone.Look, room: Theater.Settings, history: History) error{OutOfMemory}!App {
    player.holds = true;
    player.applySettings(&room);
    var theater: Theater = try .init(gpa, room);
    errdefer theater.deinit(gpa);
    const show_history: *ShowHistory = try .create(gpa, player);
    errdefer show_history.destroy();
    var app: App = .{ .gpa = gpa, .io = io, .player = player, .show_history = show_history, .theater = theater, .console = try .init(gpa, player, history), .look = look };
    app.console.show_history = show_history;
    return app;
}

pub fn deinit(app: *App) void {
    if (app.fallback) |*fallback| fallback.deinit(app.gpa);
    if (app.screen) |*screen| screen.deinit();
    app.console.deinit();
    app.show_history.destroy();
    app.theater.deinit(app.gpa);
}

/// Fits the panes to the window. The canvas moves only here.
pub fn resize(app: *App, width: u32, height: u32, scale: f64) Error!void {
    if (app.screen) |*screen| {
        if (screen.canvas.width == width and screen.canvas.height == height and app.scale == scale) return;
    }
    var new_screen: Screen = try .init(width, height, scale);
    if (app.screen) |*old| {
        new_screen.inspector.kind = old.inspector.kind;
        old.deinit();
    }
    app.screen = new_screen;
    app.console.width = new_screen.console.columns();
    app.scale = scale;
    app.panes_need_redraw = true;
    app.dome_needs_redraw = true;
}

/// Where the dome master is shown; null if it is not.
pub fn domeBox(app: *const App) ?Box {
    const screen = if (app.screen) |*it| it else return null;
    return switch (app.full) {
        .none => screen.dome,
        .dome => layout.square(screen.canvas.width, screen.canvas.height),
        .theater => null,
    };
}

/// The color around the dome master. Null in the full screen, which may be
/// the picture of a projector.
pub fn bezel(app: *const App) ?u32 {
    return if (app.full == .none) theme.bezel else null;
}

/// Where the theater view is shown; null if it is not.
pub fn theaterBox(app: *const App) ?Box {
    const screen = if (app.screen) |*it| it else return null;
    const box: Box = switch (app.full) {
        // The line below it is for text.
        .none => .{ .x = screen.theater.x, .y = screen.theater.y, .width = screen.theater.width, .height = screen.theater.height - screen.lineHeight() },
        .dome => return null,
        .theater => .{ .width = @intCast(screen.canvas.width), .height = screen.status.box.y },
    };
    return if (box.width > 0 and box.height > 0) box else null;
}

/// Fills the screen with `mode`, or goes back if already filled.
pub fn toggleFull(app: *App, mode: Full) void {
    app.setFull(if (app.full == .none) mode else .none);
}

/// The theater view needs a GPU.
fn setFull(app: *App, mode: Full) void {
    app.full = if (mode == .theater and app.fallback != null) .dome else mode;
    app.steering = .{};
    app.walking = app.full == .theater;
    app.panes_need_redraw = true;
    app.dome_needs_redraw = true;
}

pub fn handle(app: *App, event: Event) error{OutOfMemory}!void {
    const screen = if (app.screen) |*it| it else return;
    switch (event) {
        .move => |at| return app.moved(at),
        .full => |mode| return app.toggleFull(mode),
        .cut, .copy, .paste, .context, .menu, .twice, .other_down, .other_up => return,
        .step => |step| return app.stepping.step(app, step),
        .blur => {
            if (try screen.dials.endEdit(app.show_history)) app.dome_needs_redraw = true;
            app.panes_need_redraw = true;
            return;
        },
        else => {},
    }
    app.idle = 0;
    app.panes_need_redraw = true;
    if (app.full == .none and screen.dials.busy() and try app.toDials(screen, event)) return;
    switch (event) {
        .char => |char| if (!app.walking and app.full == .none) {
            app.typing(screen);
            try app.console.insert(char);
        },
        .key => |key| if (app.full != .none) switch (key) {
            .escape => app.setFull(.none),
            .tab => app.setFull(if (app.full == .dome) .theater else .dome),
            .backspace => if (app.full == .theater) app.theater.reset(),
            else => {},
        } else if (app.walking) {
            if (key == .escape) app.walking = false;
            if (key == .backspace) app.theater.reset();
        } else if ((key == .page_up or key == .page_down) and app.console.items().len == 0) {
            const pages: i64 = if (key == .page_up) 1 else -1;
            text_panes.page(app, screen, pages);
        } else {
            app.typing(screen);
            try app.console.press(key);
            app.dome_needs_redraw = true;
        },
        .mark => |key| if (!app.walking and app.full == .none) {
            app.typing(screen);
            try app.console.extendSelection(key);
        },
        .select_all => if (app.full == .none) text_panes.selectAll(app, screen),
        .up => {
            app.pressed = null;
            app.drag_position = null;
            app.stepping.release();
            screen.steps.release();
            screen.dials.release();
            text_panes.release(screen);
            if (app.theaterBox()) |box| app.steering.release(&app.theater, box.width, box.height) else app.steering = .{};
        },
        .down => |at| try app.pressedAt(screen, at),
        .wheel => |it| try app.wheeled(screen, it.at, it.lines),
        .move, .full, .cut, .copy, .paste, .context, .menu, .blur, .step, .twice, .other_down, .other_up => {},
    }
}

/// Handles keys while the dials take them. False for any other event.
fn toDials(app: *App, screen: *Screen, event: Event) error{OutOfMemory}!bool {
    const field = screen.dials.editing();
    switch (event) {
        .char => |char| if (field) |it| it.insert(&.{char}),
        .select_all => if (field) |it| it.selectAll(),
        .key, .mark => |key| if (try screen.dials.key(app.show_history, key, event == .mark)) {
            app.dome_needs_redraw = true;
        },
        else => return false,
    }
    return true;
}

fn pressedAt(app: *App, screen: *Screen, at: Event.At) error{OutOfMemory}!void {
    if (app.full == .none and try screen.dials.press(app.show_history, at.x, at.y)) {
        app.walking = false;
        app.dome_needs_redraw = true;
        return;
    }
    if (app.theaterBox()) |box| if (box.contains(at.x, at.y)) {
        app.walking = true;
        app.steering.press(at.x - box.x, at.y - box.y);
        return;
    };
    if (app.full != .none) return;
    app.dome_needs_redraw = true;
    if (screen.steps.at(at.x, at.y)) |forward| {
        screen.steps.pressed = forward;
        return app.stepping.press(app, forward);
    }
    if (screen.steps.onWheel(at.x, at.y)) return screen.steps.grab(at.x);
    if (screen.console.at(&app.console, at.x, at.y)) |index| {
        app.walking = false;
        return app.console.accept(index);
    }
    if (screen.buttons.at(at.x, at.y)) |button| {
        app.pressed = button;
        const input: ShowHistory.Input = switch (button) {
            .box => |number| .{ .press = number },
            .system => |it| .{ .system = it },
            .room => |it| .{ .room = .{ .button = it, .taper = app.theater.settings.taper } },
            .renderer => {
                if (app.renderer.restarts()) app.restart = true;
                return;
            },
            .previous => .{ .level = .previous },
            .next => .{ .level = .next },
        };
        _ = try app.show_history.submit(input);
        return;
    }
    app.walking = false;
    try text_panes.press(app, screen, at);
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
    text_panes.clear(screen);
    app.text_target = .line;
}

/// Repeats while the button is held, so that the text scrolls.
fn repeatDrag(app: *App) error{OutOfMemory}!void {
    const at = app.drag_position orelse return;
    const screen = if (app.screen) |*it| it else return;
    app.panes_need_redraw = true;
    try text_panes.drag(app, screen, at);
}

/// True over the messages, the command window, and a dial value being edited.
/// Not in full screen.
pub fn overText(app: *const App, at: Event.At) bool {
    const screen = if (app.screen) |*it| it else return false;
    if (app.full != .none) return false;
    if (screen.dials.editsAt(at.x, at.y)) return true;
    return text_panes.holds(screen, at);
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
    return text_panes.copy(app, screen, gpa);
}

/// Only typed text can be cut.
pub fn cut(app: *App) error{OutOfMemory}!void {
    app.panes_need_redraw = true;
    if (app.dialField()) |field| return field.remove();
    if (app.text_target == .line) try app.console.removeSelected();
}

pub fn paste(app: *App, text: []const u8) error{OutOfMemory}!void {
    const screen = if (app.screen) |*it| it else return;
    if (app.full != .none) return;
    app.idle = 0;
    app.panes_need_redraw = true;
    if (screen.dials.editing()) |field| return field.insert(text);
    app.walking = false;
    app.typing(screen);
    try app.console.paste(text);
}

pub fn setTheater(app: *App, settings: Theater.Settings) error{OutOfMemory}!void {
    app.panes_need_redraw = true;
    app.dome_needs_redraw = true;
    if (settings.render_fps != app.theater.settings.render_fps) _ = try app.show_history.submit(.{ .pictures_per_second = settings.render_fps });
    if (settings.taper != app.player.taper) _ = try app.show_history.submit(.{ .taper = settings.taper });
    if (settings.syncSpeed() != app.player.code.speed) _ = try app.show_history.submit(.{ .speed = settings.syncSpeed() });
    return app.theater.configure(app.gpa, settings);
}

fn wheeled(app: *App, screen: *Screen, at: Event.At, lines: i32) error{OutOfMemory}!void {
    // With Alt, or while the jog wheel or a dial is held, the mouse wheel
    // turns that one, wherever the mouse is.
    const picture = @as(f64, @floatFromInt(std.math.sign(lines))) * app.player.pictureSeconds();
    if (app.stepping.alt or screen.steps.drag_x != null) return app.stepping.jog(app, picture);
    if (app.full == .none and screen.dials.dragged != null) {
        if (try screen.dials.wheel(app.show_history, at.x, at.y, lines, app.dial_factor) == .turned) app.dome_needs_redraw = true;
        return;
    }
    if (app.theaterBox()) |box| if (box.contains(at.x, at.y)) return app.theater.zoom(@floatFromInt(lines));
    if (app.full != .none) return;
    // A step of the mouse wheel is one picture.
    if (screen.steps.onWheel(at.x, at.y)) return app.stepping.jog(app, picture);
    switch (try screen.dials.wheel(app.show_history, at.x, at.y, lines, app.dial_factor)) {
        .turned => {
            app.dome_needs_redraw = true;
            return;
        },
        .here => return,
        .elsewhere => {},
    }
    text_panes.wheel(app, screen, at, lines);
}

fn moved(app: *App, at: Event.At) error{OutOfMemory}!void {
    if (app.drag_position != null) app.drag_position = at;
    if (app.full == .none) if (app.screen) |*screen| {
        if (try screen.dials.moved(app.show_history, at.x, at.y, app.dial_factor)) app.dome_needs_redraw = true;
        if (screen.steps.drag(at.x)) |turns| try app.stepping.jog(app, turns);
        if (screen.inspector.hover(at.x, at.y)) app.panes_need_redraw = true;
        if (screen.dials.busy()) app.panes_need_redraw = true;
    };
    const box = app.theaterBox() orelse return;
    app.steering.move(&app.theater, at.x - box.x, at.y - box.y, box.height);
}

/// The present position of the lens cover.
pub fn lids(app: *const App) Lids {
    return .at(app.player.stage.cover.opening);
}

/// What the renderer is told about the picture in the window.
pub fn view(app: *const App) View {
    return .{
        .dome = app.domeBox(),
        .theater = app.theaterBox(),
        .corners = if (app.full != .none) null else if (app.screen) |*screen| screen.corners() else null,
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
    look.color = tone.phosphor(app.theater.settings.saturation);
    return look;
}

/// Advances the show by `seconds`.
pub fn advance(app: *App, seconds: f64) error{OutOfMemory}!void {
    app.idle += seconds;
    try app.repeatDrag();
    try app.stepping.advance(app, seconds);
    if (try app.show_history.poll()) app.dome_needs_redraw = true;
    if (try app.dial_input.apply(app.show_history, seconds)) app.dome_needs_redraw = true;
    if (app.player.waitsForOperator() and !app.player.stage.roomChanges()) return;
    try app.show_history.advance(app.player.time + seconds);
    app.dome_needs_redraw = true;
}

/// Draws the panes if they changed. Null if not, or before the first
/// `resize`.
pub fn draw(app: *App) error{OutOfMemory}!?*Canvas {
    const screen = if (app.screen) |*it| it else return null;
    screen.clocks.getPtr(.sync).setSyncRate(&app.theater.settings);
    screen.steps.angle = @mod(-@as(f64, @floatFromInt(app.show_history.picturesBehind())) * app.player.pictureSeconds(), 1);
    const blink = @mod(app.idle, cursor_period) < cursor_period / 2.0;
    const state: PaneState = .{
        .tenths = @intFromFloat(app.player.stage.now * 10),
        .rate = if (app.full == .theater) @intFromFloat(@round(app.rate)) else 0,
        .messages = app.player.messages.items.len,
        .playing = app.player.playingCount(),
        .blink = blink and !app.walking and !screen.dials.busy(),
        .beam = app.player.stage.beam_on,
        .lens_closed = app.player.stage.cover.wanted == .closed,
        .paused = app.player.paused,
        .steps = app.full == .none and app.player.waitsForOperator(),
        .strobe = app.player.stage.strobe.age != null,
        .house = app.player.stage.house,
        .cove = room_buttons.percent(app.player),
        .cove_up = app.player.stage.cove.up,
        .renderer = app.renderer.withCatchUp(&app.catch_up),
    };
    const draw_dome = app.fallback != null and app.dome_needs_redraw;
    if (!app.panes_need_redraw and !draw_dome and std.meta.eql(state, app.last_drawn)) return if (app.full == .none) screen.drawLive(app.player, app.rate, &app.catch_up, blink) else null;
    app.panes_need_redraw = false;
    app.last_drawn = state;
    screen.steps.visible = state.steps;
    const canvas = &screen.canvas;
    canvas.updated_boxes = null;
    if (app.full != .none) {
        canvas.fill(canvas.bounds(), 0);
        if (app.full == .theater) screen.status.drawFull(canvas, app.player, app.rate, &app.catch_up);
    } else {
        screen.messages.view.limit = app.scrollback;
        screen.console.view.limit = app.scrollback;
        screen.messages.draw(canvas, app.player);
        screen.steps.draw(canvas);
        screen.buttons.draw(canvas, app.player, state.renderer, app.pressed);
        screen.status.drawWindow(canvas, app.player, app.rate, &app.catch_up);
        screen.console.draw(canvas, &app.console, state.blink);
        screen.inspector.draw(canvas, app.player, .{ .renderer = state.renderer.label(), .rate = app.rate, .show_history = app.show_history });
        screen.drawTheaterLine(app.fallback == null, app.walking);
        if (app.fallback == null) if (app.renderer.placeholderMessage()) |message| screen.drawPlaceholder(message);
        for (&screen.clocks.values) |*clock| clock.draw(canvas, &screen.clock_fonts, app.player);
        // Drawn last: the list of the dials covers the other panes.
        screen.dials.draw(canvas, app.player, blink);
    }
    canvas.sync();
    if (app.fallback) |*fallback| if (app.domeBox()) |box| {
        fallback.setLook(app.lookNow());
        try fallback.draw(app.gpa, app.io, canvas, box, &app.player.stage, app.theater.settings.beamWidth(), app.defocus, app.bezel(), app.lids());
        if (app.full == .none) screen.writeClocks();
        app.dome_needs_redraw = false;
    };
    return canvas;
}
