//! Opens the window and runs it until closed.
const std = @import("std");
const w = @import("win32/constants.zig");
const AboutDialog = @import("AboutDialog.zig");
const App = @import("App.zig");
const OpenEditors = @import("OpenEditors.zig");
const Link = @import("Link.zig");
const Form = @import("Form.zig");
const Frames = @import("Frames.zig");
const View = @import("View.zig");
const Window = @import("Window.zig");
const constellation_page = @import("constellation_page.zig");
const cli = @import("../cli/gui.zig");
const dials = @import("../constants/dials.zig");
const shot_step = @import("../constants/frames.zig").shot_step;
const links = @import("../constants/links.zig");
const Rows = @import("../cli/frames.zig").Rows;
const History = @import("../console/History.zig");
const Buffer = @import("../gpu/Buffer.zig");
const win32 = @import("../link/win32.zig");
const Renderer = @import("../renderer/Renderer.zig");
const png = @import("../render/png.zig");
const Library = @import("../show/Library.zig");
const Player = @import("../show/Player.zig");
const Ahead = @import("../show/Ahead.zig");
const Preferences = @import("Preferences.zig");
const StatsDialog = @import("StatsDialog.zig");

const path = std.Io.Dir.path;

pub fn run(init: std.process.Init, out: *std.Io.Writer, options: cli.Options, files: cli.Files) !void {
    const gpa = init.gpa;
    const io = init.io;
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var preferences: Preferences = try .init(gpa, arena, io, init.environ_map, options.given, files);
    var library: Library = .init(gpa, io, preferences.site.dsuser, preferences.site.ad);
    defer library.deinit();
    library.aliases = preferences.site.aliases;
    library.star_choice = preferences.site.stars;
    library.text_font = preferences.site.text_font;
    var player: Player = try .init(arena, &library, preferences.site.position);
    try player.stage.change(.{ .sky = .{ .slots = preferences.slots } });
    // A shot must not depend on earlier commands or add to them.
    const store: History = .{ .io = io, .path = if (options.shot == null) files.history else null };
    var app: App = try .init(gpa, io, &player, options.look, preferences.site.theater, store);
    defer app.deinit();
    try app.console.say(.answer, "Type a command. Tab completes, Up and Down choose or go through earlier commands, exit quits.");
    try app.console.say(.answer, "F11 fills the screen with the dome, Shift+F11 with the audience view; Tab changes between them, Esc goes back.");
    app.defocus = preferences.site.defocus;
    app.scrollback = preferences.site.scrollback;
    try preferences.complain(&app);
    // Otherwise, they would be loaded in the middle of a show.
    _ = try library.starTable();
    var ahead: Ahead = try .init(&library);
    defer ahead.deinit();
    // A shot must have everything loaded in time.
    if (options.shot == null) player.ahead = &ahead;
    if (options.show) |show| {
        if (!try player.play(path.basename(show), .{ .beside = path.dirname(show) orelse "." }, 1)) {
            return out.print("cannot read {s}\n", .{show});
        }
    }
    if (options.shot) |shot| return shoot(gpa, io, &app, shot, options);
    preferences.begin();
    leaveConsole();
    var window: Window = .{};
    try window.open("Phosphor");
    defer window.close();
    defer preferences.close();
    var about: AboutDialog = .{};
    defer about.close();
    var statistics: StatsDialog = .init(gpa);
    defer statistics.deinit();
    var editors: OpenEditors = .{ .gpa = gpa, .io = io };
    defer editors.deinit();
    try preferences.title(&window);
    var link: Link = .init(gpa, io, options.link, options.dome, window.handle);
    defer link.deinit();
    const linked = options.gpu and try findRenderer(&link, &app, window.handle);
    if (!linked) {
        app.player.stage.record = null;
        app.renderer = .{ .state = .no_gpu };
        app.fallback = .{ .table = .init(options.look) };
    }
    if (linked) window.useGpu() catch |err| try app.console.say(.problem, try app.console.arena.allocator().print("The GPU cannot show the panes ({t}): they may lag.", .{err}));
    var frames: Frames = .init(io, &app, &window, if (linked) &link else null);
    defer frames.deinit();
    frames.goOnWaiting();
    defer window.waiting = null;
    while (true) {
        if (window.closed or app.console.ended) {
            if (try editors.leave()) break;
            window.closed = false;
            app.console.ended = false;
            try app.console.say(.problem, "A file being edited is not saved.");
        }
        const events = window.poll();
        app.dial_share = if (window.held[w.key.shift]) dials.fine else if (window.held[w.key.control]) dials.coarse else 1;
        for (events) |event| {
            switch (event) {
                .cut, .copy => try copy(gpa, &window, &app, event == .cut),
                .paste => try paste(gpa, &window, &app),
                .context => |at| if (app.overText(at)) window.showEditMenu(at),
                .menu => |command| switch (command) {
                    .settings => try preferences.openSettings(&window),
                    .planets => try preferences.openPlanets(&window),
                    .theater => try preferences.openTheater(&window, &app),
                    .exit => window.closed = true,
                    .cut, .copy => try copy(gpa, &window, &app, command == .cut),
                    .paste => try paste(gpa, &window, &app),
                    .select_all => try app.handle(.select_all),
                    .full_dome => app.toggleFull(.dome),
                    .full_audience => app.toggleFull(.audience),
                    .documentation => try Form.browse(arena, window.handle, links.documentation),
                    .constellations => try constellation_page.open(arena, io, &app, window.handle),
                    .statistics => try statistics.open(window.handle, window.scale(), &.{
                        .stars = try library.starTable(),
                        .source = library.star_choice.source,
                        .slots = &preferences.slots,
                        .aliases = library.aliases.len,
                        .ad = preferences.site.ad,
                        .zones = &preferences.zones,
                    }),
                    .about => try about.open(arena, window.handle, window.scale()),
                    _ => {},
                },
                else => try frames.handle(event),
            }
        }
        try preferences.update(&window, &app);
        try about.update(arena);
        try statistics.update();
        if ((app.full != .none) != (window.before != null)) window.toggleFull();
        try editors.update(&window, &app, frames.takePassed());
        try frames.next();
    }
}

/// Finds the renderer or starts it. One that belongs to another window or is
/// unusable is ended only if the operator agrees. False if there is none.
fn findRenderer(link: *Link, app: *App, window: w.Handle) !bool {
    const question = switch (try link.begin(app.player)) {
        .nothing => return true,
        .orphan => {
            try app.console.say(.answer, "The renderer was still running after its window had gone, and goes on here. `reset` clears the dome.");
            return true;
        },
        .taken => w.wide("Another Phosphor window is using the renderer, and there can be only one.\n\nEnd it and begin a new one for this window? The other window then has no picture."),
        .strange => w.wide("A renderer of Phosphor is running, but this window cannot connect to it.\n\nEnd it and begin a new one?"),
    };
    if (win32.ask(window, w.wide("Phosphor"), question)) {
        if (try link.replace()) return true;
        try app.console.say(.problem, "The renderer that is running cannot be replaced. Close the other Phosphor windows and start again.");
    }
    try app.console.say(.problem, "This window draws the dome itself, without the GPU.");
    return false;
}

/// For a shot. If there is no suitable GPU, tells the operator and returns
/// null.
fn startRenderer(gpa: std.mem.Allocator, io: std.Io, app: *App, size: u32) ?Renderer {
    if (Renderer.init(gpa, io, size, false)) |made| return made else |err| {
        const arena = app.console.arena.allocator();
        const words = arena.print("Drawing without the GPU: {t}", .{err}) catch "Drawing without the GPU.";
        app.console.say(.problem, words) catch {};
        return null;
    }
}

fn paste(gpa: std.mem.Allocator, window: *Window, app: *App) error{OutOfMemory}!void {
    const words = try window.clipboard(gpa) orelse return;
    defer gpa.free(words);
    try app.paste(words);
}

fn copy(gpa: std.mem.Allocator, window: *Window, app: *App, cut: bool) error{OutOfMemory}!void {
    const words = try app.copy(gpa) orelse return;
    defer gpa.free(words);
    window.setClipboard(words);
    if (cut) try app.cut();
}

/// Leaves a console window that was opened only for this program.
fn leaveConsole() void {
    var list: [2]u32 = undefined;
    if (w.GetConsoleProcessList(&list, list.len) == 1) _ = w.FreeConsole();
}

fn shoot(gpa: std.mem.Allocator, io: std.Io, app: *App, shot: cli.Shot, options: cli.Options) !void {
    var renderer: ?Renderer = if (options.gpu) startRenderer(gpa, io, app, options.dome) else null;
    defer if (renderer) |*it| it.deinit();
    if (renderer == null) app.fallback = .{ .table = .init(options.look) };
    app.renderer = if (renderer == null) .{ .state = .no_gpu } else .{ .state = .draws, .rate = @round(1.0 / shot_step) };
    try app.resize(shot.width, shot.height, 1);
    var step: usize = 0;
    while (@as(f64, @floatFromInt(step)) * shot_step < shot.at) : (step += 1) try app.advance(shot_step);
    for (shot.text) |char| try app.handle(switch (char) {
        '\n' => .{ .key = .enter },
        '\t' => .{ .key = .tab },
        else => .{ .char = char },
    });
    // Lets the typed commands take effect.
    for (0..2) |_| try app.advance(shot_step);
    app.full = shot.full;
    if (shot.look) |look| {
        app.theater.heading = look[0];
        app.theater.pitch = std.math.clamp(look[1], -89, 89);
    }
    app.rate = @round(1.0 / shot_step);
    var back: Buffer = .{ .use = .download };
    defer if (renderer) |*it| back.deinit(&it.gpu);
    const canvas = try app.draw() orelse return;
    if (renderer) |*it| {
        const view = app.view();
        var frame: Renderer.Frame = .{ .stage = &app.player.stage, .view = &view, .theater = &app.theater, .stale = true };
        for (std.enums.values(View.Picture)) |picture| {
            const box = view.box(picture) orelse continue;
            try it.shoot(&frame, picture, &back, @intCast(box.width), @intCast(box.height));
            canvas.put(box, back.bytes[0..@intCast(box.width * box.height * 4)]);
            frame.stale = false;
        }
    }
    var file = try std.Io.Dir.cwd().createFile(io, shot.file, .{});
    defer file.close(io);
    var buffer: [1 << 16]u8 = undefined;
    var writer = file.writerStreaming(io, &buffer);
    const rows: Rows = .{ .pixels = std.mem.sliceAsBytes(canvas.pixels), .width = shot.width };
    try png.encode(gpa, &writer.interface, shot.width, shot.height, &rows);
    try writer.interface.flush();
}
