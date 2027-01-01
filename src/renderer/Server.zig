//! The renderer for another program, such as the Blender add-on, through a
//! pipe. That program controls the time: it asks for each frame, at any
//! moment of the show, and gets it back. Of `../link/message.zig` it answers
//! `model`, `show`, and `frame`, each with one message.
const std = @import("std");
const limits = @import("../constants/limits.zig");
const theater = @import("../constants/theater.zig");
const Model = @import("../model/Model.zig");
const draw = @import("../render/draw.zig");
const tone = @import("../render/tone.zig");
const Library = @import("../show/Library.zig");
const Player = @import("../show/Player.zig");
const paint = @import("../show/paint.zig");
const Sky = @import("../sky/Sky.zig");
const Site = @import("../site/Site.zig");
const frames = @import("../cli/frames.zig");
const readModel = @import("../cli/still.zig").readModel;
const Pipe = @import("../link/Pipe.zig");
const message = @import("../link/message.zig");
const wire = @import("../link/wire.zig");

const Server = @This();

const path = std.Io.Dir.path;

/// Step of the show in seconds; fixed, so that a frame does not depend on the
/// ones asked for before it.
const step = 1.0 / 30.0;

const Show = struct { file: []const u8, player: Player };

gpa: std.mem.Allocator,
io: std.Io,
site: Site,
gpu: bool,
sky: Sky = .{},
library: Library,
/// For what the player makes.
arena: std.heap.ArenaAllocator,
show: ?Show = null,
studio: ?frames.Studio = null,
painter: paint.Painter = undefined,
records: std.ArrayList(Model.Record) = .empty,
/// The answer.
response: std.ArrayList(u8) = .empty,

/// Runs until the other program closes the pipe.
pub fn run(server: *Server, in: *std.Io.Reader, out: *std.Io.Writer) !void {
    const pipe: Pipe = .{ .in = in, .out = out, .max_length = limits.request_bytes };
    var buffer: std.ArrayList(u8) = .empty;
    defer buffer.deinit(server.gpa);
    while (try pipe.receive(server.gpa, &buffer)) |request| try pipe.send(try server.handleRequest(request));
}

pub fn init(gpa: std.mem.Allocator, io: std.Io, site: Site, gpu: bool) Server {
    return .{ .gpa = gpa, .io = io, .site = site, .gpu = gpu, .library = openLibrary(gpa, io, &site), .arena = .init(gpa) };
}

fn openLibrary(gpa: std.mem.Allocator, io: std.Io, site: *const Site) Library {
    var library: Library = .init(gpa, io, site.dsuser, site.ad);
    library.aliases = site.aliases;
    library.star_choice = site.stars;
    return library;
}

pub fn deinit(server: *Server) void {
    if (server.studio) |*studio| {
        studio.deinit();
        server.painter.deinit();
    }
    server.records.deinit(server.gpa);
    server.response.deinit(server.gpa);
    server.arena.deinit();
    server.library.deinit();
}

/// The answer to a message, valid until the next. Fails only if out of
/// memory.
pub fn handleRequest(server: *Server, request: []const u8) error{OutOfMemory}![]const u8 {
    server.response.clearRetainingCapacity();
    server.dispatch(request) catch |err| {
        server.response.clearRetainingCapacity();
        try server.writeResponse(.{ .refused = @errorName(err) });
    };
    return server.response.items;
}

fn writeResponse(server: *Server, what: message.FromRenderer) error{OutOfMemory}!void {
    const writer: wire.Writer = .{ .gpa = server.gpa, .out = &server.response };
    return writer.put(what, wire.no_shapes);
}

fn dispatch(server: *Server, request: []const u8) !void {
    var request_arena: std.heap.ArenaAllocator = .init(server.gpa);
    defer request_arena.deinit();
    const arena = request_arena.allocator();
    var reader: wire.Reader = .{ .arena = arena, .remaining = request };
    switch (try reader.get(std.meta.Tag(message.ToRenderer), wire.no_shapes)) {
        .model => try server.model(arena, try reader.get([]const u8, wire.no_shapes)),
        .show => {
            const seconds = try server.load(try reader.get([]const u8, wire.no_shapes));
            try server.writeResponse(.{ .show = .{ .seconds = seconds, .problems = try server.problems(arena) } });
        },
        .frame => try server.renderFrame(try reader.get(message.Frame, wire.no_shapes)),
        else => return error.BadMessage,
    }
}

fn model(server: *Server, arena: std.mem.Allocator, file: []const u8) !void {
    var read = try readModel(server.gpa, server.io, file);
    defer read.deinit();
    const numbers = try arena.alloc([message.Records.parts]f32, read.records.len);
    for (numbers, read.records) |*to, record| {
        const delta: Model.Point = record.delta orelse .{ .pos = .{ 0, 0, 0 }, .brightness = 0 };
        to[0] = switch (record.kind) {
            .dot => 0,
            .move => 1,
            .draw => 2,
        };
        for ([_]Model.Point{ record.point, delta }, 0..) |point, i| {
            for (point.pos, to[1 + 4 * i ..][0..3]) |part, *number| number.* = @floatCast(part);
            to[4 + 4 * i] = point.brightness;
        }
    }
    try server.writeResponse(.{ .model = .{ .parametric = read.parametric, .records = @ptrCast(numbers) } });
}

/// Reloads the show and all its files, and finds its length.
fn load(server: *Server, file: []const u8) !f64 {
    const name = try server.gpa.dupe(u8, file);
    defer server.gpa.free(name);
    server.show = null;
    server.library.deinit();
    server.library = openLibrary(server.gpa, server.io, &server.site);
    try server.start(name);
    const player = &server.show.?.player;
    var tick: usize = 0;
    while (!player.finished() and player.time < limits.show_seconds) : (tick += 1) try player.advance(@as(f64, @floatFromInt(tick)) * step);
    return player.time;
}

/// Starts the show from its beginning.
fn start(server: *Server, file: []const u8) !void {
    const kept = try server.gpa.dupe(u8, file);
    defer server.gpa.free(kept);
    server.show = null;
    _ = server.arena.reset(.retain_capacity);
    const arena = server.arena.allocator();
    var player: Player = try .init(arena, &server.library, server.site.position);
    player.applySettings(&server.site.theater);
    try player.stage.change(.{ .sky = server.sky });
    player.wall = .{ .show = .now(server.io, server.site.position.zone) };
    if (!try player.play(path.basename(kept), .{ .real_folder = try arena.dupe(u8, path.dirname(kept) orelse ".") }, 1)) return error.ShowNotRead;
    server.show = .{ .file = try arena.dupe(u8, kept), .player = player };
}

fn seek(server: *Server, to: f64) !void {
    if (server.show == null) return error.NoShow;
    if (to < server.show.?.player.time) try server.start(server.show.?.file);
    const player = &server.show.?.player;
    var tick: usize = @intFromFloat(@floor(player.time / step));
    while (true) {
        tick += 1;
        const time = @as(f64, @floatFromInt(tick)) * step;
        if (time >= to) break;
        if (time > player.time) try player.advance(time);
    }
    try player.advance(to);
}

fn problems(server: *Server, arena: std.mem.Allocator) ![]const u8 {
    var text: std.Io.Writer.Allocating = .init(arena);
    if (try server.site.errorMessage(arena)) |words| try text.writer.print("{s}\n", .{words});
    if (server.sky.slots.problem) |problem| try text.writer.print("{f}\n", .{problem});
    var notes = server.show.?.player.notes.iterator();
    while (notes.next()) |entry| try text.writer.print("{d} x {s}\n", .{ entry.value_ptr.*, entry.key_ptr.* });
    return text.written();
}

/// Keeps the records that can be drawn.
fn setRecords(server: *Server, numbers: []const f32) error{OutOfMemory}!void {
    server.records.clearRetainingCapacity();
    try server.records.ensureTotalCapacity(server.gpa, numbers.len / message.Frame.parts);
    var at: usize = 0;
    while (at < numbers.len) : (at += message.Frame.parts) {
        const kind, const x, const y, const z, const brightness = numbers[at..][0..message.Frame.parts].*;
        if (!std.math.isFinite(x) or !std.math.isFinite(y) or !std.math.isFinite(z)) continue;
        server.records.appendAssumeCapacity(.{
            .kind = if (kind == 0) .dot else if (kind == 1) .move else .draw,
            .point = .{ .pos = .{ x, y, z }, .brightness = brightness },
        });
    }
}

/// Turns the rows of the maker, blue first and from the top, into those that
/// are sent.
fn toRgbaBottomUp(bytes: []u8, size: usize) void {
    const pixels: [][4]u8 = @ptrCast(bytes);
    for (pixels) |*pixel| {
        std.mem.swap(u8, &pixel[0], &pixel[2]);
        pixel[3] = 255;
    }
    for (0..size / 2) |y| {
        const low = pixels[(size - 1 - y) * size ..][0..size];
        for (pixels[y * size ..][0..size], low) |*one, *other| std.mem.swap([4]u8, one, other);
    }
}

fn isValid(request: *const message.Frame) bool {
    if (request.time) |seconds| if (!(seconds >= 0 and seconds <= 10 * limits.show_seconds)) return false;
    if (request.size < 16 or request.size > limits.picture or request.records.len % message.Frame.parts != 0) return false;
    if (!(request.saturation >= 0 and request.saturation <= theater.max.share)) return false;
    return request.exposure >= 0 and request.width > 0;
}

fn renderFrame(server: *Server, request: message.Frame) !void {
    if (!isValid(&request)) return error.BadMessage;
    try server.setRecords(request.records);
    if (request.time) |time| try server.seek(time);
    const look: tone.Look = .{ .exposure = request.exposure, .color = tone.phosphor(request.saturation) };
    if (server.studio) |*studio| if (server.painter.view.size != request.size) {
        studio.deinit();
        server.painter.deinit();
        server.studio = null;
    };
    if (server.studio == null) {
        server.studio = try .init(server.gpa, server.io, request.size, look, server.gpu);
        server.painter = .init(server.gpa, request.size);
    }
    const studio = &server.studio.?;
    server.painter.setBeam(request.width, server.site.defocus);
    if (request.time != null) try server.painter.paint(&studio.raster, &server.show.?.player.stage);
    // The arena is empty: the server owns the records.
    const scene: Model = .{ .arena = .init(server.gpa), .records = server.records.items };
    try draw.model(&studio.raster, &server.painter.view, server.painter.beams[3], &scene, 0, .{});
    // Drawn right into the message, which is that of a slice, without a copy.
    const count = @as(u32, request.size) * request.size * 4;
    try server.writeResponse(.{ .picture = "" });
    const head = server.response.items.len;
    std.mem.writeInt(u32, server.response.items[head - 4 ..][0..4], count, .little);
    const pixels = try server.response.addManyAsSlice(server.gpa, count);
    try studio.render(look, if (request.time != null) .at(server.show.?.player.stage.cover.opening) else .open, pixels);
    toRgbaBottomUp(pixels, request.size);
}
