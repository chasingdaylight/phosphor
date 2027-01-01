//! The renderer process: draws the stage and shows it at its own pace. It
//! obeys the operator window but does not need it: if that ends without a
//! word, the picture gets a separate window until another takes over. The
//! panes of the operator window are not its concern.
const std = @import("std");
const PictureWindow = @import("PictureWindow.zig");
const WindowSet = @import("WindowSet.zig");
const WindowThread = @import("WindowThread.zig");
const Renderer = @import("Renderer.zig");
const timing = @import("../constants/frames.zig");
const Sizes = @import("../link/Sizes.zig");
const View = @import("../gui/View.zig");
const w = @import("win32").everything;
const Gpu = @import("../gpu/Gpu.zig");
const Follower = @import("../link/Follower.zig");
const Shapes = @import("../link/Shapes.zig");
const SharedMemory = @import("../link/SharedMemory.zig");
const message = @import("../link/message.zig");
const state = @import("../link/state.zig");
const version = @import("../link/version.zig");
const win32 = @import("../link/win32.zig");
const wire = @import("../link/wire.zig");
const Theater = @import("../theater/Theater.zig");

const Drawing = struct {
    gpa: std.mem.Allocator,
    space: SharedMemory,
    shapes: *Shapes,
    follower: *Follower,
    /// For message contents that nothing keeps.
    message_arena: *std.heap.ArenaAllocator,
    theater: Theater,
    window_set: WindowSet,
    /// The separate windows to have.
    separate: View.Separate = .{},
    /// The window to show the pictures in; null once they are there.
    pending_window: ?w.HWND = null,
    /// The process in charge.
    master: win32.Handle,
    /// The master is gone.
    standalone: bool = false,
    view: View = .{},
    needs_redraw: bool = true,
    quit_requested: bool = false,

    /// Carries out a message.
    fn handleMessage(it: *Drawing, bytes: []const u8) !void {
        _ = it.message_arena.reset(.retain_capacity);
        var reader: wire.Reader = .{ .arena = it.message_arena.allocator(), .remaining = bytes };
        const Tag = std.meta.Tag(message.ToRenderer);
        switch (try reader.get(Tag, it.shapes)) {
            .attach => it.pending_window = @ptrFromInt(@as(usize, @intCast(try reader.get(u64, it.shapes)))),
            .state => try it.follower.queueState(&reader),
            .change => try it.follower.queueChange(&reader),
            .tick => it.follower.addTick(try reader.get(message.Tick, it.shapes)),
            .view => {
                it.view = try reader.get(View, it.shapes);
                it.needs_redraw = true;
            },
            .theater => {
                const settings = try reader.get(Theater.Settings, it.shapes);
                try it.theater.configure(it.gpa, settings);
                try it.window_set.configure(it.gpa, settings);
            },
            .separate => it.separate = try reader.get(View.Separate, it.shapes),
            .visitor => it.theater.setVisitor(try reader.get(Theater.Visitor, it.shapes)),
            .adopt => {
                const master = win32.openIfRunning(it.space.header.window) orelse return;
                _ = win32.CloseHandle(it.master);
                it.master = master;
                try it.sendToWindow(.{ .separate = it.separate }, null);
                try it.sendToWindow(.state, it.follower.stageNow());
            },
            .quit => it.quit_requested = true,
            // Only for programs without a window.
            .model, .show, .frame => return error.BadMessage,
        }
    }

    fn sendToWindow(it: *Drawing, what: message.FromRenderer, stage: ?*const @import("../show/Stage.zig")) !void {
        var out: std.ArrayList(u8) = .empty;
        defer out.deinit(it.gpa);
        const writer: wire.Writer = .{ .gpa = it.gpa, .out = &out };
        try writer.put(what, it.shapes);
        if (stage) |all| try state.write(writer, all, it.shapes);
        // If there is no room, the window has not listened for a long time.
        _ = it.space.to_window.send(out.items);
    }

    /// Opens and closes the separate windows as wished, by the operator window
    /// or in themselves.
    fn arrange(it: *Drawing, gpu: *Gpu) !void {
        if (it.window_set.dropClosed(gpu)) {
            it.separate = it.window_set.separateOpen();
            try it.sendToWindow(.{ .separate = it.separate }, null);
            // Without the operator window, the last one ends the picture.
            if (it.standalone and !it.separate.any()) it.quit_requested = true;
        }
        try it.window_set.arrange(gpu, it.separate, it.theater.visitor());
    }

    /// False if nothing was shown.
    fn present(it: *Drawing, renderer: *Renderer, seconds: f64, room: *WindowSet.TargetBuffer) !bool {
        try it.arrange(&renderer.gpu);
        const targets = try it.window_set.targets(&renderer.gpu, &it.view, &it.theater, seconds, room);
        if (targets.len == 0) return false;
        return renderer.show(&.{ .stage = it.follower.stageNow(), .view = &it.view, .needs_redraw = it.needs_redraw }, targets);
    }
};

pub fn run(init: std.process.Init, name: []const u8, size: u32) !void {
    const gpa = init.gpa;
    const io = init.io;
    win32.raisePriority();
    const mapping = try win32.open(gpa, name, SharedMemory.total(.{})) orelse return error.NoLink;
    defer mapping.close();
    const space: SharedMemory = .of(mapping.memory, Sizes{});
    const header = space.header;
    if (header.build != try version.buildId(gpa, io)) return error.OtherVersion;
    header.renderer = win32.thisProcess();
    const master = win32.openIfRunning(header.window) orelse return;

    var shapes: Shapes = .init(gpa, space, null);
    defer shapes.deinit();
    var follower: Follower = try .init(gpa, &shapes);
    defer follower.deinit();
    var message_arena: std.heap.ArenaAllocator = .init(gpa);
    defer message_arena.deinit();
    try PictureWindow.begin();
    var window_thread: WindowThread = .{};
    try window_thread.begin(io);
    defer window_thread.end();
    var it: Drawing = .{ .window_set = try .init(gpa, io, &window_thread), .gpa = gpa, .space = space, .shapes = &shapes, .follower = &follower, .message_arena = &message_arena, .theater = try .init(gpa, .{}), .master = master };
    defer it.theater.deinit(gpa);
    defer it.window_set.deinit(gpa);
    defer _ = win32.CloseHandle(it.master);

    var renderer = Renderer.init(gpa, io, size, true) catch |err| return it.sendToWindow(.{ .refused = @errorName(err) }, null);
    defer renderer.deinit();
    defer it.window_set.close(&renderer.gpu);
    var message_buffer: std.ArrayList(u8) = .empty;
    defer message_buffer.deinit(gpa);
    var late_reported = false;
    var shown_at = std.Io.Clock.awake.now(io);
    var rate: f64 = 0;
    var targets: WindowSet.TargetBuffer = undefined;
    var stepped_at = shown_at;
    while (!it.quit_requested and !it.window_set.standAloneClosed()) {
        while (try space.to_renderer.receive(gpa, &message_buffer)) |bytes| try it.handleMessage(bytes);
        if (it.pending_window) |window| {
            it.window_set.attach(&renderer.gpu, window);
            it.pending_window = null;
            it.standalone = false;
            it.needs_redraw = true;
            try it.sendToWindow(.{ .ready = renderer.gpu.title() }, null);
        } else if (!it.standalone and win32.hasEnded(it.master, 0)) {
            if (!try it.window_set.standAlone(&renderer.gpu, &it.view)) return;
            it.standalone = true;
            it.needs_redraw = true;
        }
        const now = std.Io.Clock.awake.now(io);
        if (try follower.advance(@intCast(now.toNanoseconds()))) it.needs_redraw = true;
        if (follower.late and !late_reported) try it.sendToWindow(.late, null);
        late_reported = follower.late;
        _ = header.beats.fetchAdd(1, .monotonic);
        const step = @as(f64, @floatFromInt(stepped_at.durationTo(now).toNanoseconds())) / std.time.ns_per_s;
        stepped_at = now;
        const shown = it.present(&renderer, step, &targets) catch |err| {
            // The window and its surfaces went just before its process.
            if (!it.standalone and win32.hasEnded(it.master, timing.end_wait)) continue;
            try it.sendToWindow(.{ .refused = @errorName(err) }, null);
            return err;
        };
        if (!shown) {
            try io.sleep(timing.undrawn_wait, .awake);
            continue;
        }
        it.needs_redraw = false;
        const then = std.Io.Clock.awake.now(io);
        const seconds = @as(f64, @floatFromInt(shown_at.durationTo(then).toNanoseconds())) / std.time.ns_per_s;
        shown_at = then;
        if (seconds > 0) rate += (1 / seconds - rate) * timing.rate_share;
        header.rate.store(@floatCast(rate), .monotonic);
    }
}
