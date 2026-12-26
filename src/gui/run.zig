//! Opens the window and runs it until it is closed.
const std = @import("std");
const w = @import("win32.zig");
const App = @import("App.zig");
const Renderer = @import("Renderer.zig");
const Window = @import("Window.zig");
const cli = @import("../cli/gui.zig");
const Rows = @import("../cli/frames.zig").Rows;
const History = @import("../console/History.zig");
const Buffer = @import("../gpu/Buffer.zig");
const Swapchain = @import("../gpu/Swapchain.zig");
const png = @import("../render/png.zig");
const Library = @import("../show/Library.zig");
const Player = @import("../show/Player.zig");
const Office = @import("Office.zig");

const path = std.Io.Dir.path;

/// Longest step the show takes for one picture: after a stall it goes
/// on where it was, not where it would have been.
const longest_step = 0.1;
/// Step of the show while preparing a shot.
const shot_step = 1.0 / 30.0;
const fallback_wait: std.Io.Duration = .fromMilliseconds(16);

pub fn run(init: std.process.Init, out: *std.Io.Writer, options: cli.Options, files: cli.Files) !void {
    const gpa = init.gpa;
    const io = init.io;
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var office: Office = try .init(arena, io, init.environ_map, options.given, files.settings);
    defer office.deinit();
    var library: Library = .init(gpa, io, office.site.dsuser, office.site.ad);
    defer library.deinit();
    library.aliases = office.site.aliases;
    var player: Player = try .init(arena, &library, office.site.position);
    try office.furnish(&player);
    // A shot must not depend on what was typed before, nor add to it.
    const store: History = .{ .io = io, .path = if (options.shot == null) files.history else null };
    var app: App = try .init(gpa, io, &player, options.look, options.room, store);
    defer app.deinit();
    try app.console.say(.answer, "Type a command. Tab completes, Up and Down choose or go through earlier commands, exit quits.");
    try app.console.say(.answer, "F11 fills the screen with the dome; there, Tab changes to the audience's view.");
    try office.complain(&app);
    if (options.show) |show| {
        if (!try player.play(path.basename(show), .{ .beside = path.dirname(show) orelse "." }, 1)) {
            return out.print("cannot read {s}\n", .{show});
        }
    }
    if (options.shot) |shot| return shoot(gpa, io, &app, shot, options);
    office.begin();
    leaveConsole();
    var window: Window = .{};
    try window.open("Phosphor");
    defer window.close();
    defer office.dialog.close();
    try office.title(&window);
    var renderer: ?Renderer = if (options.gpu) startRenderer(gpa, io, &app, options.dome, true) else null;
    defer if (renderer) |*it| it.deinit();
    var chain: ?Swapchain = null;
    defer if (chain) |*it| it.deinit(&renderer.?.gpu);
    if (renderer) |*it| {
        chain = Swapchain.init(&it.gpu, w.GetModuleHandleA(null), window.handle) catch |err| blk: {
            try app.console.say(.problem, try app.console.arena.allocator().print("The GPU cannot show pictures here: {t}", .{err}));
            break :blk null;
        };
        if (chain == null) {
            it.deinit();
            renderer = null;
        }
    }
    if (renderer == null) app.fallback = .{ .table = .init(options.look) };
    var last = std.Io.Clock.awake.now(io);
    while (!window.closed and !app.console.ended) {
        for (window.poll()) |event| {
            switch (event) {
                .paste => try paste(gpa, &window, &app),
                .menu => |command| switch (command) {
                    .settings => try office.open(&window),
                    .exit => window.closed = true,
                    .full => app.toggleFull(),
                    _ => {},
                },
                else => try app.handle(event),
            }
        }
        try office.attend(&window, &app);
        if ((app.full != .none) != (window.before != null)) window.toggleFull();
        const now = std.Io.Clock.awake.now(io);
        const passed = @as(f64, @floatFromInt(last.durationTo(now).toNanoseconds())) / std.time.ns_per_s;
        last = now;
        if (passed > 0) app.rate += (1 / passed - app.rate) * 0.05;
        const step = @min(passed, longest_step);
        if (app.walking) walk(&app, &window, step);
        try app.advance(step);
        if (window.size()) |size| {
            if (chain == null) window.shown = null;
            try app.resize(size[0], size[1], window.scale());
            if (chain) |*it| {
                if (try renderer.?.show(&app, it, size[0], size[1])) continue;
            } else {
                _ = try app.draw();
                if (window.present(&app.screen.?.canvas)) continue;
            }
        }
        try io.sleep(fallback_wait, .awake);
    }
}

/// Null, with a word to the operator, if there is no fitting GPU.
fn startRenderer(gpa: std.mem.Allocator, io: std.Io, app: *App, size: u32, for_window: bool) ?Renderer {
    if (Renderer.init(gpa, io, size, for_window)) |made| return made else |err| {
        const arena = app.console.arena.allocator();
        const words = arena.print("Drawing without the GPU: {t}", .{err}) catch "Drawing without the GPU.";
        app.console.say(.problem, words) catch {};
        return null;
    }
}

fn walk(app: *App, window: *const Window, seconds: f64) void {
    const held = &window.held;
    const axis = struct {
        fn of(more: bool, less: bool) f64 {
            return @as(f64, @floatFromInt(@intFromBool(more))) - @as(f64, @floatFromInt(@intFromBool(less)));
        }
    }.of;
    app.theater.walk(seconds, axis(held['W'], held['S']), axis(held['D'], held['A']), axis(held['E'], held['Q']));
}

fn paste(gpa: std.mem.Allocator, window: *Window, app: *App) error{OutOfMemory}!void {
    const words = try window.clipboard(gpa) orelse return;
    defer gpa.free(words);
    // One line: a pasted text must not run by itself.
    for (std.mem.sliceTo(words, '\n')) |char| if (char >= 32) try app.handle(.{ .char = char });
}

/// A console window opened only for this program is of no use.
fn leaveConsole() void {
    var list: [2]u32 = undefined;
    if (w.GetConsoleProcessList(&list, list.len) == 1) _ = w.FreeConsole();
}

fn shoot(gpa: std.mem.Allocator, io: std.Io, app: *App, shot: cli.Shot, options: cli.Options) !void {
    var renderer: ?Renderer = if (options.gpu) startRenderer(gpa, io, app, options.dome, false) else null;
    defer if (renderer) |*it| it.deinit();
    if (renderer == null) app.fallback = .{ .table = .init(options.look) };
    try app.resize(shot.width, shot.height, 1);
    var step: usize = 0;
    while (@as(f64, @floatFromInt(step)) * shot_step < shot.at) : (step += 1) try app.advance(shot_step);
    for (shot.text) |char| try app.handle(switch (char) {
        '\n' => .{ .key = .enter },
        '\t' => .{ .key = .tab },
        else => .{ .char = char },
    });
    // Let the commands typed show.
    for (0..2) |_| try app.advance(shot_step);
    app.full = shot.full;
    if (shot.look) |look| {
        app.theater.heading = look[0];
        app.theater.pitch = std.math.clamp(look[1], -89, 89);
    }
    app.rate = @round(1.0 / shot_step);
    var back: Buffer = .{ .use = .download };
    defer if (renderer) |*it| back.deinit(&it.gpu);
    const pixels: []const u8 = if (renderer) |*it| blk: {
        try it.shoot(app, &back, shot.width, shot.height);
        break :blk back.bytes;
    } else std.mem.sliceAsBytes((try app.draw() orelse return).pixels);
    var file = try std.Io.Dir.cwd().createFile(io, shot.file, .{});
    defer file.close(io);
    var buffer: [1 << 16]u8 = undefined;
    var writer = file.writerStreaming(io, &buffer);
    const rows: Rows = .{ .pixels = pixels, .width = shot.width };
    try png.encode(gpa, &writer.interface, shot.width, shot.height, &rows);
    try writer.interface.flush();
}
