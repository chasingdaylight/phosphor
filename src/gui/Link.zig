//! The window side of the link to the renderer: starts its process, tells it
//! what the show does, and watches it. There is only one renderer; if it lost
//! its window, it is taken over with what it shows.
const std = @import("std");
const App = @import("App.zig");
const View = @import("View.zig");
const link_constants = @import("../constants/link.zig");
const cli = @import("../cli/renderer.zig");
const Shapes = @import("../link/Shapes.zig");
const SharedMemory = @import("../link/SharedMemory.zig");
const message = @import("../link/message.zig");
const stage_state = @import("../link/state.zig");
const version = @import("../link/version.zig");
const win32 = @import("../link/win32.zig");
const wire = @import("../link/wire.zig");
const ShapeCopies = @import("../link/ShapeCopies.zig");
const Player = @import("../show/Player.zig");
const Record = @import("../show/change.zig").Record;
const Theater = @import("../theater/Theater.zig");

const Link = @This();

const State = @import("renderer_button.zig").State;

/// What `update` fails with.
pub const Error = error{OutOfMemory} || std.Io.Cancelable;
const SendError = error{ OutOfMemory, StoreFull };
/// Why a renderer was not found or started.
pub const StartError = error{WindowSystem} || Error || SendError || version.Error || std.process.SpawnError;

/// What the window found when it looked for a renderer.
pub const Found = enum {
    /// None; a new one is started.
    nothing,
    /// One that had lost its window. Its show is now the show here.
    orphan,
    /// One that belongs to another window.
    taken,
    /// One that does not answer or has another version.
    strange,
};

gpa: std.mem.Allocator,
io: std.Io,
name: []const u8,
/// Size of the dome master.
size: u32,
/// System handle of the operator's window.
window: win32.Handle,
/// Changes in the show since the renderer was last told.
record: Record,
mapping: ?win32.Mapping = null,
space: SharedMemory = undefined,
shapes: Shapes = undefined,
process: win32.Handle = null,
started_at: std.Io.Timestamp = .zero,
state: State = .none,
/// The renderer needs the whole stage.
needs_full_stage: bool = true,
/// The renderer was not yet told of this window: there was no room.
needs_attach: bool = false,
/// The whole stage did not fit, and the operator was told.
too_large: bool = false,
view: ?View = null,
theater: ?Theater.Settings = null,
visitor: ?Theater.Visitor = null,
/// The separate windows that the renderer has or was told to have.
separate: ?View.Separate = null,
heartbeats: u32 = 0,
last_heartbeat: std.Io.Timestamp = .zero,
send_buffer: std.ArrayList(u8) = .empty,
receive_buffer: std.ArrayList(u8) = .empty,

pub fn init(gpa: std.mem.Allocator, io: std.Io, name: []const u8, size: u32, window: win32.Handle) Link {
    return .{ .gpa = gpa, .io = io, .name = name, .size = size, .window = window, .record = .{ .gpa = gpa } };
}

/// Ends the renderer too, by force if needed.
pub fn deinit(link: *Link) void {
    if (link.process != null and link.isMine()) {
        _ = link.send(.quit) catch false;
        if (!win32.hasEnded(link.process, link_constants.timeouts.exit * std.time.ms_per_s)) _ = win32.terminate(link.process, link_constants.timeouts.exit * std.time.ms_per_s);
    }
    link.release();
    link.record.list.deinit(link.gpa);
    link.send_buffer.deinit(link.gpa);
    link.receive_buffer.deinit(link.gpa);
}

fn now(link: *const Link) std.Io.Timestamp {
    return std.Io.Clock.awake.now(link.io);
}

fn since(link: *const Link, time: std.Io.Timestamp) f64 {
    return @as(f64, @floatFromInt(time.durationTo(link.now()).toNanoseconds())) / std.time.ns_per_s;
}

fn release(link: *Link) void {
    if (link.process) |process| _ = win32.CloseHandle(process);
    link.process = null;
    if (link.mapping) |mapping| {
        link.shapes.deinit();
        mapping.close();
    }
    link.mapping = null;
}

fn useMapping(link: *Link, mapping: win32.Mapping) void {
    link.mapping = mapping;
    link.space = .of(mapping.memory, .{});
    link.shapes = .init(link.gpa, link.space, win32.commit);
}

/// False if another window has taken over the renderer.
fn isMine(link: *const Link) bool {
    return link.mapping != null and link.space.header.window.eql(win32.thisProcess());
}

/// Looks for a renderer, and starts one if there is none. After `taken` and
/// `strange` nothing is held; `replace` can end that renderer.
pub fn begin(link: *Link, player: *Player) StartError!Found {
    player.stage.record = &link.record;
    if (try win32.create(link.gpa, link.name, SharedMemory.total(.{}), SharedMemory.head(.{}))) |mapping| {
        link.useMapping(mapping);
        try link.start();
        return .nothing;
    }
    const process, const has_window = switch (try link.probe()) {
        .gone => return link.begin(player),
        .strange => return .strange,
        .found => |it| .{ it.renderer, it.has_window },
    };
    if (has_window) return .taken;
    const renderer = win32.openIfRunning(process) orelse return .strange;
    const mapping = try win32.open(link.gpa, link.name, SharedMemory.total(.{})) orelse {
        _ = win32.CloseHandle(renderer);
        return .strange;
    };
    link.useMapping(mapping);
    link.process = renderer;
    if (try link.adopt(player)) return .orphan;
    link.release();
    return .strange;
}

const Probe = union(enum) { gone, strange, found: struct { renderer: SharedMemory.Process, has_window: bool } };

/// Finds out which processes share the memory now.
fn probe(link: *Link) StartError!Probe {
    const header_mapping = try win32.open(link.gpa, link.name, SharedMemory.page) orelse return .gone;
    defer header_mapping.close();
    const header: *const SharedMemory.Header = @ptrCast(header_mapping.memory.ptr);
    if (header.magic != link_constants.magic or header.build != try version.buildId(link.gpa, link.io)) return .strange;
    const other = win32.openIfRunning(header.window);
    if (other) |handle| _ = win32.CloseHandle(handle);
    return .{ .found = .{ .renderer = header.renderer, .has_window = other != null } };
}

/// Ends the renderer that `begin` found and starts another. False if that
/// fails. Ask the operator first.
pub fn replace(link: *Link) StartError!bool {
    const wait = link_constants.timeouts.exit * std.time.ms_per_s;
    {
        const header_mapping = try win32.open(link.gpa, link.name, SharedMemory.page) orelse return link.startAnew();
        defer header_mapping.close();
        const header: *const SharedMemory.Header = @ptrCast(header_mapping.memory.ptr);
        if (header.magic != link_constants.magic) return false;
        if (win32.openIfRunning(header.renderer)) |process| {
            defer _ = win32.CloseHandle(process);
            if (!win32.terminate(process, wait)) return false;
        }
        if (header.build == try version.buildId(link.gpa, link.io)) {
            // Another window may still hold it, and will see that it lost it.
            link.useMapping(try win32.open(link.gpa, link.name, SharedMemory.total(.{})) orelse return false);
            try link.start();
            return true;
        }
    }
    return link.startAnew();
}

/// Starts with new shared memory, once the old memory is gone.
fn startAnew(link: *Link) StartError!bool {
    const from = link.now();
    while (link.since(from) < link_constants.timeouts.reply) {
        if (try win32.create(link.gpa, link.name, SharedMemory.total(.{}), SharedMemory.head(.{}))) |mapping| {
            link.useMapping(mapping);
            try link.start();
            return true;
        }
        try link.io.sleep(link_constants.poll_interval, .awake);
    }
    return false;
}

/// Starts the process, with the shared memory cleared.
fn start(link: *Link) StartError!void {
    if (link.process) |process| _ = win32.CloseHandle(process);
    link.process = null;
    link.space.header.* = .{ .build = try version.buildId(link.gpa, link.io), .window = win32.thisProcess() };
    link.shapes.clear();
    link.started_at = link.now();
    link.state = .down;
    const file = try std.process.executablePathAlloc(link.io, link.gpa);
    defer link.gpa.free(file);
    var number: [16]u8 = undefined;
    const size = std.mem.print(&number, "{d}", .{link.size}) catch unreachable;
    // Its errors go where those of the window go.
    const output: std.process.SpawnOptions.StdIo = if (win32.hasConsole()) .inherit else .ignore;
    const child = try std.process.spawn(link.io, .{ .argv = &.{ file, cli.command, cli.link_option, link.name, size }, .stdin = .ignore, .stdout = output, .stderr = output, .create_no_window = !win32.hasConsole() });
    _ = win32.CloseHandle(child.thread_handle);
    link.process = child.id.?;
    try link.sendAttach();
    link.state = .begins;
}

/// Sends what a renderer needs when it is new to this window. If there is no
/// room now, `sendUpdates` sends it.
fn sendAttach(link: *Link) SendError!void {
    link.needs_full_stage = true;
    link.view = null;
    link.theater = null;
    link.visitor = null;
    link.separate = null;
    link.last_heartbeat = link.now();
    link.needs_attach = !try link.send(.{ .attach = @intFromPtr(link.window) });
}

/// Takes over the renderer and its stage. False if it does not answer.
fn adopt(link: *Link, player: *Player) (Error || SendError)!bool {
    link.space.header.window = win32.thisProcess();
    if (!try link.send(.adopt)) return false;
    const from = link.now();
    var separate: ?View.Separate = null;
    while (link.since(from) < link_constants.timeouts.reply) {
        const bytes = (link.space.to_window.receive(link.gpa, &link.receive_buffer) catch |err| return notUnderstood(err)) orelse {
            try link.io.sleep(link_constants.poll_interval, .awake);
            continue;
        };
        var reader: wire.Reader = .{ .arena = player.arena, .remaining = bytes };
        const tag = reader.get(std.meta.Tag(message.FromRenderer), &link.shapes) catch |err| return notUnderstood(err);
        if (tag == .separate) separate = reader.get(View.Separate, &link.shapes) catch |err| return notUnderstood(err);
        // Other messages are from before.
        if (tag != .state) continue;
        var copies: ShapeCopies = .{ .shapes = &link.shapes, .arena = player.arena };
        var stage = stage_state.read(&reader, &copies) catch |err| return notUnderstood(err);
        stage.sky = player.stage.sky;
        stage.sky_date = null;
        // Their files are no longer playing.
        for (stage.bodies.items) |*body| if (body.owner != null) {
            body.owner = std.math.maxInt(u32);
        };
        stage.record = &link.record;
        player.stage = stage;
        link.started_at = from;
        try link.sendAttach();
        link.separate = separate;
        link.state = .begins;
        return true;
    }
    return false;
}

/// A renderer that sends this does not answer as this program expects.
fn notUnderstood(err: wire.Error) error{OutOfMemory}!bool {
    return switch (err) {
        error.OutOfMemory => error.OutOfMemory,
        error.BadMessage => false,
    };
}

/// False if there is no room now.
fn send(link: *Link, what: message.ToRenderer) SendError!bool {
    link.send_buffer.clearRetainingCapacity();
    const writer: wire.Writer = .{ .gpa = link.gpa, .out = &link.send_buffer };
    try writer.put(what, &link.shapes);
    return link.space.to_renderer.send(link.send_buffer.items);
}

fn sendFullStage(link: *Link, player: *const Player) SendError!bool {
    link.send_buffer.clearRetainingCapacity();
    const writer: wire.Writer = .{ .gpa = link.gpa, .out = &link.send_buffer };
    try writer.put(@as(message.ToRenderer, .state), &link.shapes);
    try stage_state.write(writer, &player.stage, &link.shapes);
    return link.space.to_renderer.send(link.send_buffer.items);
}

pub fn isDrawing(link: *const Link) bool {
    return link.state == .draws or link.state == .stuck;
}

/// Handles all traffic between the two. Call it after the show has advanced
/// to `clock`.
pub fn update(link: *Link, app: *App, clock: std.Io.Timestamp) Error!void {
    if (app.restart) try link.restart(app);
    app.restart = false;
    if (link.mapping != null and !link.isMine()) {
        link.release();
        link.state = .down;
        try app.console.appendOutput(.problem, "Another Phosphor window has taken over the renderer.");
    }
    // After a step, the changes do not lead from the old stage to the new.
    if (app.show_history.takeJumped()) link.needs_full_stage = true;
    if (link.mapping != null and link.state != .down and link.state != .no_gpu) {
        try link.receiveMessages(app);
        try link.checkHealth(app);
        link.sendUpdates(app, clock) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            error.StoreFull => {
                try app.console.appendOutput(.problem, "The memory for models is full: the renderer begins again without the old ones.");
                try link.restart(app);
            },
        };
    }
    link.record.list.clearRetainingCapacity();
    if (link.isDrawing()) app.rate = link.space.header.rate.load(.monotonic);
    app.renderer = link.state;
}

fn receiveMessages(link: *Link, app: *App) Error!void {
    var message_arena: std.heap.ArenaAllocator = .init(link.gpa);
    defer message_arena.deinit();
    while (link.space.to_window.receive(link.gpa, &link.receive_buffer) catch |err| return link.handleReadError(app, err)) |bytes| {
        var reader: wire.Reader = .{ .arena = message_arena.allocator(), .remaining = bytes };
        switch (reader.get(message.FromRenderer, &link.shapes) catch |err| return link.handleReadError(app, err)) {
            .ready => link.state = .draws,
            // It worked before: `checkHealth` starts another.
            .refused => |why| if (link.isDrawing()) {
                try app.console.appendOutput(.problem, try app.console.arena.allocator().print("The renderer failed: {s}", .{why}));
            } else {
                link.state = .no_gpu;
                app.fallback = .init(app.look);
                try app.console.appendOutput(.problem, try app.console.arena.allocator().print("Drawing without the GPU: {s}", .{why}));
            },
            .late => link.needs_full_stage = true,
            .separate => |windows| {
                link.separate = windows;
                app.separate = windows;
            },
            // A late answer to `adopt`, or not meant for a window.
            .state, .model, .show, .picture => {},
        }
    }
}

fn handleReadError(link: *Link, app: *App, err: wire.Error) Error!void {
    if (err == error.OutOfMemory) return error.OutOfMemory;
    try app.console.appendOutput(.problem, "The renderer cannot be understood: it begins again.");
    try link.restart(app);
}

/// Checks that the renderer is still running and drawing.
fn checkHealth(link: *Link, app: *App) Error!void {
    if (link.state == .no_gpu) return;
    const header = link.space.header;
    if (win32.hasEnded(link.process, 0)) {
        const arena = app.console.arena.allocator();
        const code = win32.exitCode(link.process);
        link.state = .down;
        if (link.since(link.started_at) < link_constants.min_uptime) return app.console.appendOutput(.problem, try arena.print("The renderer ended soon after it began (code {d}). Press Render to begin another.", .{code}));
        try app.console.appendOutput(.problem, try arena.print("The renderer ended (code {d}); another begins.", .{code}));
        return link.startOrReport(app);
    }
    const beats = header.beats.load(.monotonic);
    if (beats != link.heartbeats) {
        link.heartbeats = beats;
        if (link.state == .stuck) {
            link.state = .draws;
            try app.console.appendOutput(.problem, try app.console.arena.allocator().print("The renderer stood still for {d:.1} s.", .{link.since(link.last_heartbeat)}));
        }
        link.last_heartbeat = link.now();
    } else if (link.state == .draws and link.since(link.last_heartbeat) > link_constants.timeouts.picture) {
        link.state = .stuck;
    } else if (link.state == .begins and link.since(link.last_heartbeat) > link_constants.timeouts.begin) {
        link.state = .stuck;
    }
}

/// Starts the process. If that fails, the window goes on without it.
fn startOrReport(link: *Link, app: *App) Error!void {
    link.start() catch |err| return link.notStarted(app, err);
}

/// Tells the operator why, unless the error ends the program.
fn notStarted(link: *Link, app: *App, err: StartError) Error!void {
    switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.Canceled => return error.Canceled,
        else => {},
    }
    link.state = .down;
    return app.console.appendOutput(.problem, try app.console.arena.allocator().print("The renderer could not be started ({t}). Press Render to try again.", .{err}));
}

fn restart(link: *Link, app: *App) Error!void {
    if (link.mapping == null) {
        const started = link.startAnew() catch |err| return link.notStarted(app, err);
        if (started) return;
        link.state = .down;
        return app.console.appendOutput(.problem, "Another Phosphor window has the renderer.");
    }
    if (link.process) |process| if (!win32.terminate(process, link_constants.timeouts.exit * std.time.ms_per_s)) {
        return app.console.appendOutput(.problem, "The renderer cannot be ended.");
    };
    return link.startOrReport(app);
}

/// Sends what is new.
fn sendUpdates(link: *Link, app: *App, clock: std.Io.Timestamp) SendError!void {
    const player = app.player;
    if (link.needs_attach) {
        link.needs_attach = !try link.send(.{ .attach = @intFromPtr(link.window) });
        if (link.needs_attach) return;
    }
    if (link.needs_full_stage) {
        link.needs_full_stage = !try link.sendFullStage(player);
        const fits = link.space.to_renderer.fits(link.send_buffer.items.len);
        if (!fits and !link.too_large) try app.console.appendOutput(.problem, try app.console.arena.allocator().print("The stage takes {d} MiB, too much to send to the renderer: the dome is not drawn.", .{link.send_buffer.items.len >> 20}));
        link.too_large = !fits;
    } else for (link.record.list.items) |it| {
        if (try link.send(.{ .change = it })) continue;
        link.needs_full_stage = true;
        break;
    }
    _ = try link.send(.{ .tick = .{ .clock = @intCast(clock.toNanoseconds()), .time = player.stage.now, .speed = if (player.paused) 0 else player.speedOf() } });
    const settings = app.theater.settings;
    if (!std.meta.eql(link.theater, settings) and try link.send(.{ .theater = settings })) {
        link.theater = settings;
        // The new walls may have moved the visitor there.
        link.visitor = null;
    }
    const visitor = app.theater.visitor();
    if (!std.meta.eql(link.visitor, visitor) and try link.send(.{ .visitor = visitor })) link.visitor = visitor;
    if (!std.meta.eql(link.separate, app.separate) and try link.send(.{ .separate = app.separate })) link.separate = app.separate;
    const view = app.view();
    if (!std.meta.eql(link.view, view) and try link.send(.{ .view = view })) link.view = view;
}
