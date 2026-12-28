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
const Sizes = @import("../constants/link.zig").Sizes;
const View = @import("../gui/View.zig");
const w = @import("win32").everything;
const Gpu = @import("../gpu/Gpu.zig");
const Follower = @import("../link/Follower.zig");
const Shapes = @import("../link/Shapes.zig");
const Space = @import("../link/Space.zig");
const message = @import("../link/message.zig");
const state = @import("../link/state.zig");
const version = @import("../link/version.zig");
const win32 = @import("../link/win32.zig");
const wire = @import("../link/wire.zig");
const Theater = @import("../theater/Theater.zig");

const Drawing = struct {
    gpa: std.mem.Allocator,
    space: Space,
    shapes: *Shapes,
    follower: *Follower,
    /// For message contents that nothing keeps.
    brief: *std.heap.ArenaAllocator,
    theater: Theater,
    window_set: WindowSet,
    /// The separate windows to have.
    separate: View.Separate = .{},
    /// The window to show the pictures in; null once they are there.
    wanted: ?w.HWND = null,
    /// The process in charge.
    master: win32.Handle,
    /// The master is gone.
    alone: bool = false,
    view: View = .{},
    stale: bool = true,
    leaves: bool = false,

    /// Carries out a message.
    fn hear(it: *Drawing, bytes: []const u8) !void {
        _ = it.brief.reset(.retain_capacity);
        var reader: wire.Reader = .{ .arena = it.brief.allocator(), .left = bytes };
        const Tag = std.meta.Tag(message.ToRenderer);
        switch (try reader.get(Tag, it.shapes)) {
            .attach => it.wanted = @ptrFromInt(@as(usize, @intCast(try reader.get(u64, it.shapes)))),
            .state => try it.follower.takeState(&reader),
            .change => try it.follower.takeChange(&reader),
            .tick => it.follower.takeTick(try reader.get(message.Tick, it.shapes)),
            .view => {
                it.view = try reader.get(View, it.shapes);
                it.stale = true;
            },
            .theater => {
                const settings = try reader.get(Theater.Settings, it.shapes);
                try it.theater.configure(it.gpa, settings);
                try it.window_set.configure(it.gpa, settings);
            },
            .separate => it.separate = try reader.get(View.Separate, it.shapes),
            .visitor => it.theater.follow(try reader.get(Theater.Visitor, it.shapes)),
            .adopt => {
                const master = win32.running(it.space.header.window) orelse return;
                _ = win32.CloseHandle(it.master);
                it.master = master;
                try it.answer(.{ .separate = it.separate }, null);
                try it.answer(.state, it.follower.stageNow());
            },
            .quit => it.leaves = true,
            // Only for programs without a window.
            .model, .show, .frame => return error.BadMessage,
        }
    }

    fn answer(it: *Drawing, what: message.FromRenderer, stage: ?*const @import("../show/Stage.zig")) !void {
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
            it.separate = it.window_set.open();
            try it.answer(.{ .separate = it.separate }, null);
            // Without the operator window, the last one ends the picture.
            if (it.alone and !it.separate.any()) it.leaves = true;
        }
        try it.window_set.arrange(gpu, it.separate, it.theater.visitor());
    }

    /// False if nothing was shown.
    fn present(it: *Drawing, renderer: *Renderer, seconds: f64, room: *WindowSet.TargetRoom) !bool {
        try it.arrange(&renderer.gpu);
        const targets = try it.window_set.targets(&renderer.gpu, &it.view, &it.theater, seconds, room);
        if (targets.len == 0) return false;
        return renderer.show(&.{ .stage = it.follower.stageNow(), .view = &it.view, .stale = it.stale }, targets);
    }
};

pub fn run(init: std.process.Init, name: []const u8, size: u32) !void {
    const gpa = init.gpa;
    const io = init.io;
    win32.raisePriority();
    const mapping = try win32.open(gpa, name, Space.total(.{})) orelse return error.NoLink;
    defer mapping.close();
    const space: Space = .of(mapping.memory, Sizes{});
    const header = space.header;
    if (header.build != version.number(gpa, io)) return error.OtherVersion;
    header.renderer = win32.thisProcess();
    const master = win32.running(header.window) orelse return;

    var shapes: Shapes = .init(gpa, space, null);
    defer shapes.deinit();
    var follower: Follower = try .init(gpa, &shapes);
    defer follower.deinit();
    var brief: std.heap.ArenaAllocator = .init(gpa);
    defer brief.deinit();
    try PictureWindow.begin();
    var window_thread: WindowThread = .{};
    try window_thread.begin(io);
    defer window_thread.end();
    var it: Drawing = .{ .window_set = try .init(gpa, io, &window_thread), .gpa = gpa, .space = space, .shapes = &shapes, .follower = &follower, .brief = &brief, .theater = try .init(gpa, .{}), .master = master };
    defer it.theater.deinit(gpa);
    defer it.window_set.deinit(gpa);
    defer _ = win32.CloseHandle(it.master);

    var renderer = Renderer.init(gpa, io, size, true) catch |err| return it.answer(.{ .refused = @errorName(err) }, null);
    defer renderer.deinit();
    defer it.window_set.close(&renderer.gpu);
    var room: std.ArrayList(u8) = .empty;
    defer room.deinit(gpa);
    var asked = false;
    var shown_at = std.Io.Clock.awake.now(io);
    var rate: f64 = 0;
    var targets: WindowSet.TargetRoom = undefined;
    var stepped_at = shown_at;
    while (!it.leaves and !it.window_set.closed()) {
        while (try space.to_renderer.take(gpa, &room)) |bytes| try it.hear(bytes);
        if (it.wanted) |window| {
            it.window_set.attach(&renderer.gpu, window);
            it.wanted = null;
            it.alone = false;
            it.stale = true;
            try it.answer(.{ .ready = renderer.gpu.title() }, null);
        } else if (!it.alone and win32.hasEnded(it.master, 0)) {
            if (!try it.window_set.standAlone(&renderer.gpu, &it.view)) return;
            it.alone = true;
            it.stale = true;
        }
        const now = std.Io.Clock.awake.now(io);
        if (try follower.advance(@intCast(now.toNanoseconds()))) it.stale = true;
        if (follower.late and !asked) try it.answer(.late, null);
        asked = follower.late;
        _ = header.beats.fetchAdd(1, .monotonic);
        const step = @as(f64, @floatFromInt(stepped_at.durationTo(now).toNanoseconds())) / std.time.ns_per_s;
        stepped_at = now;
        const shown = it.present(&renderer, step, &targets) catch |err| {
            // The window and its surfaces went just before its process.
            if (!it.alone and win32.hasEnded(it.master, timing.end_wait)) continue;
            try it.answer(.{ .refused = @errorName(err) }, null);
            return err;
        };
        if (!shown) {
            try io.sleep(timing.undrawn_wait, .awake);
            continue;
        }
        it.stale = false;
        const then = std.Io.Clock.awake.now(io);
        const seconds = @as(f64, @floatFromInt(shown_at.durationTo(then).toNanoseconds())) / std.time.ns_per_s;
        shown_at = then;
        if (seconds > 0) rate += (1 / seconds - rate) * timing.rate_share;
        header.rate.store(@floatCast(rate), .monotonic);
    }
}
