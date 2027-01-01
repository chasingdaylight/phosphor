//! Opens the window and runs it until closed.
const std = @import("std");
const w = @import("win32").everything;
const AboutDialog = @import("AboutDialog.zig");
const App = @import("App.zig");
const OpenEditors = @import("OpenEditors.zig");
const Link = @import("Link.zig");
const Form = @import("Form.zig");
const Frames = @import("Frames.zig");
const HelpWindow = @import("HelpWindow.zig");
const help_pages = @import("help_pages.zig");
const View = @import("View.zig");
const Window = @import("Window.zig");
const menu = @import("menu.zig");
const shot_picture = @import("shot.zig");
const constellation_page = @import("constellation_page.zig");
const cli = @import("../cli/gui.zig");
const dials_constants = @import("../constants/dials.zig");
const shot_step = @import("../constants/frames.zig").shot_step;
const web_pages = @import("../constants/web_pages.zig");
const History = @import("../console/History.zig");
const Buffer = @import("../gpu/Buffer.zig");
const win32 = @import("../link/win32.zig");
const Renderer = @import("../renderer/Renderer.zig");
const Library = @import("../show/Library.zig");
const Player = @import("../show/Player.zig");
const ShapeReader = @import("../show/ShapeReader.zig");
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
    var player: Player = try .init(arena, &library, preferences.site.position);
    try player.stage.change(.{ .sky = .{ .slots = preferences.slots } });
    // A shot must not depend on earlier commands or add to them.
    const history: History = .{ .io = io, .path = if (options.shot == null) files.history else null };
    var app: App = try .init(gpa, io, &player, options.look, preferences.site.theater, history);
    defer app.deinit();
    try printWelcome(&app);
    app.defocus = preferences.site.defocus;
    app.scrollback = preferences.site.scrollback;
    try preferences.reportProblems(&app);
    // Otherwise, they would be loaded in the middle of a show.
    _ = try library.starTable();
    var ahead: ShapeReader = try .init(&library);
    defer ahead.deinit();
    // A shot must have everything loaded in time.
    if (options.shot == null) player.ahead = &ahead;
    if (options.show) |show| {
        if (!try app.show_history.submit(.{ .play = .{ .name = path.basename(show), .where = .{ .real_folder = path.dirname(show) orelse "." } } })) {
            return out.print("cannot read {s}\n", .{show});
        }
    }
    if (options.shot) |shot| return takeShot(gpa, io, &app, shot, options);
    preferences.begin(&app);
    detachConsole();
    var window: Window = .{};
    try window.open("Phosphor");
    defer window.close();
    defer preferences.close();
    var about: AboutDialog = .{};
    defer about.close();
    var statistics: StatsDialog = .init(gpa);
    defer statistics.deinit();
    var help: HelpWindow = .{};
    defer help.close();
    var editors: OpenEditors = .{ .gpa = gpa, .io = io };
    defer editors.deinit();
    try preferences.title(&window);
    var link: Link = .init(gpa, io, options.link, options.dome, window.handle);
    defer link.deinit();
    const linked = options.gpu and try findRenderer(&link, &app, window.handle);
    if (!linked) {
        app.player.stage.record = null;
        app.renderer = .no_gpu;
        app.fallback = .init(options.look);
    }
    if (linked) window.useGpu() catch |err| try app.console.appendOutput(.problem, try app.console.arena.allocator().print("The GPU cannot show the panes ({t}): they may lag.", .{err}));
    var frames: Frames = .init(io, &app, &window, if (linked) &link else null);
    defer frames.deinit();
    frames.enableModalDrawing();
    defer window.modal_callback = null;
    // As the menu shows it.
    var menu_separate: View.Separate = .{};
    while (true) {
        if (window.closed or app.console.exit_requested) {
            if (try editors.closeAll()) break;
            window.closed = false;
            app.console.exit_requested = false;
            try app.console.appendOutput(.problem, "A file being edited is not saved.");
        }
        const events = window.poll();
        app.stepping.shift = window.keys_down[@backingInt(w.VK_SHIFT)];
        app.stepping.alt = w.GetKeyState(@backingInt(w.VK_MENU)) < 0;
        app.dial_factor = if (window.keys_down[@backingInt(w.VK_SHIFT)]) dials_constants.fine else if (window.keys_down[@backingInt(w.VK_CONTROL)]) dials_constants.coarse else 1;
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
                    .full_theater => app.toggleFull(.theater),
                    .separate_dome => try toggleSeparate(&app, .dome),
                    .separate_theater => try toggleSeparate(&app, .theater),
                    .step_back, .step_forward => try frames.handle(.{ .step = .{ .forward = command == .step_forward } }),
                    .documentation => try help.open(gpa, window.handle, window.scale(), help_pages.start),
                    .reference => try help.open(gpa, window.handle, window.scale(), help_pages.reference),
                    .constellations => try constellation_page.open(arena, io, init.environ_map, &app, window.handle),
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
        if (try help.update(arena)) |file| {
            // The page of the constellations is in the program.
            if (std.mem.endsWith(u8, file, web_pages.constellations)) {
                try constellation_page.open(arena, io, init.environ_map, &app, window.handle);
            } else try Form.browse(arena, window.handle, try help_pages.addressOf(arena, file));
        }
        if ((app.full != .none) != (window.full_screen != null)) window.toggleFull();
        if (!std.meta.eql(app.separate, menu_separate)) {
            menu_separate = app.separate;
            menu.check(window.menu_bar, .separate_dome, menu_separate.dome);
            menu.check(window.menu_bar, .separate_theater, menu_separate.theater);
        }
        try editors.update(&window, &app, frames.takeElapsed());
        try frames.next();
    }
}

/// What the command window says first.
pub fn printWelcome(app: *App) error{OutOfMemory}!void {
    try app.console.appendOutput(.answer, "Tab completes, Up and Down pick or recall commands, exit quits.");
    try app.console.appendOutput(.answer, "Full screen: F11 dome, Shift+F11 theater, Tab swaps, Esc ends.");
}

/// Opens a window with one picture, or closes it.
fn toggleSeparate(app: *App, picture: View.Picture) error{OutOfMemory}!void {
    if (app.fallback != null) return app.console.appendOutput(.problem, "A separate window needs the renderer, and so Vulkan 1.3.");
    app.separate.toggle(picture);
}

/// Finds the renderer or starts it. One that belongs to another window or is
/// unusable is ended only if the operator agrees. False if there is none.
fn findRenderer(link: *Link, app: *App, window: ?w.HWND) !bool {
    const question = switch (try link.begin(app.player)) {
        .nothing => return true,
        .orphan => {
            app.separate = link.separate orelse .{};
            try app.show_history.startOver(.taken_over);
            try app.console.appendOutput(.answer, "The renderer was still running after its window had gone, and goes on here. `reset` clears the dome.");
            return true;
        },
        .taken => w.L("Another Phosphor window is using the renderer, and there can be only one.\n\nEnd it and begin a new one for this window? The other window then has no picture."),
        .strange => w.L("A renderer of Phosphor is running, but this window cannot connect to it.\n\nEnd it and begin a new one?"),
    };
    if (win32.confirm(window, w.L("Phosphor"), question)) {
        if (try link.replace()) return true;
        try app.console.appendOutput(.problem, "The renderer that is running cannot be replaced. Close the other Phosphor windows and start again.");
    }
    try app.console.appendOutput(.problem, "This window draws the dome itself, without the GPU.");
    return false;
}

/// For a shot. If there is no suitable GPU, tells the operator and returns
/// null.
fn startRenderer(gpa: std.mem.Allocator, io: std.Io, app: *App, size: u32) ?Renderer {
    if (Renderer.init(gpa, io, size, false)) |renderer| return renderer else |err| {
        const arena = app.console.arena.allocator();
        const message = arena.print("Drawing without the GPU: {t}", .{err}) catch "Drawing without the GPU.";
        app.console.appendOutput(.problem, message) catch {};
        return null;
    }
}

fn paste(gpa: std.mem.Allocator, window: *Window, app: *App) error{OutOfMemory}!void {
    const text = window.clipboard(gpa) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.InvalidUtf16, error.ClipboardBusy, error.Unsupported => return clipboardProblem(app, "Nothing was pasted", err),
    } orelse return;
    defer gpa.free(text);
    try app.paste(text);
}

/// After a failed copy, a cut removes nothing.
fn copy(gpa: std.mem.Allocator, window: *Window, app: *App, cut: bool) error{OutOfMemory}!void {
    const text = try app.copy(gpa) orelse return;
    defer gpa.free(text);
    window.setClipboard(gpa, text) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.InvalidUtf8, error.ClipboardBusy, error.SetFailed, error.Unsupported => return clipboardProblem(app, "Nothing was copied", err),
    };
    if (cut) try app.cut();
}

/// Tells the operator why the clipboard did not work.
fn clipboardProblem(app: *App, what: []const u8, err: anyerror) error{OutOfMemory}!void {
    const message = try app.console.arena.allocator().print("{s}: the clipboard reports {t}.", .{ what, err });
    try app.console.appendOutput(.problem, message);
    app.panes_need_redraw = true;
}

/// Leaves a console window that was opened only for this program.
fn detachConsole() void {
    var list: [2]u32 = undefined;
    if (w.GetConsoleProcessList(&list, list.len) == 1) _ = w.FreeConsole();
}

fn takeShot(gpa: std.mem.Allocator, io: std.Io, app: *App, shot: cli.Shot, options: cli.Options) !void {
    var renderer: ?Renderer = if (options.gpu) startRenderer(gpa, io, app, options.dome) else null;
    defer if (renderer) |*it| it.deinit();
    if (renderer == null) app.fallback = .init(options.look);
    app.renderer = if (renderer == null) .no_gpu else .draws;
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
    if (shot.eye) |eye| app.theater.stand(eye);
    if (shot.look) |look| {
        app.theater.heading = look[0];
        app.theater.pitch = std.math.clamp(look[1], -89, 89);
    }
    app.rate = @round(1.0 / shot_step);
    var readback: Buffer = .{ .use = .download };
    defer if (renderer) |*it| readback.deinit(&it.gpu);
    const canvas = try shot_picture.draw(app, if (renderer) |*it| it else null, &readback) orelse return;
    try shot_picture.save(gpa, io, shot.file, canvas);
}
