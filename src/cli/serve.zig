//! `phosphor serve`: draws for another program, such as the Blender
//! add-on, over standard input and output.
//!
//! A request is a line; an answer is a line that begins with `ok` or
//! `error`. Numbers after a line are little-endian.
//!
//! - `model PATH`: `ok COUNT PARAMETRIC`, then COUNT records of nine
//!   f32: kind (0 dot, 1 move, 2 draw), position in light-years,
//!   brightness, and what parameter 1 adds to the last four.
//! - `show PATH`: loads a show; `ok SECONDS`, its length.
//! - `problems`: `ok BYTES`, then lines of what the show could not do.
//! - `frame SIZE EXPOSURE WIDTH WHITE TIME COUNT`, then COUNT records
//!   of five f32 (as above) in dome space, +z the zenith and -y the
//!   front: `ok BYTES`, then rows from the bottom of red, green, blue
//!   and alpha bytes. TIME is the show's, in seconds, or `-` for none.
const std = @import("std");
const limits = @import("../constants/limits.zig");
const Model = @import("../model/Model.zig");
const draw = @import("../render/draw.zig");
const tone = @import("../render/tone.zig");
const Library = @import("../show/Library.zig");
const Player = @import("../show/Player.zig");
const paint = @import("../show/paint.zig");
const Sky = @import("../sky/Sky.zig");
const Settings = @import("../site/Settings.zig");
const Site = @import("../site/Site.zig");
const places = @import("../site/places.zig");
const frames = @import("frames.zig");
const readModel = @import("render.zig").readModel;

const Server = @This();

const path = std.Io.Dir.path;

pub const usage =
    \\usage: phosphor serve [--dsuser DIR] [--ad DIR] [--cpu]
    \\  Draws for another program, over standard input and output.
    \\
;

/// Of the show, so that a frame does not depend on the ones asked for
/// before it.
const step = 1.0 / 30.0;

const Show = struct { file: []const u8, player: Player };

gpa: std.mem.Allocator,
io: std.Io,
site: Site,
gpu: bool,
sky: Sky = .{},
library: Library,
/// What the player makes.
arena: std.heap.ArenaAllocator,
show: ?Show = null,
studio: ?frames.Studio = null,
painter: paint.Painter = undefined,
records: std.ArrayList(Model.Record) = .empty,
pixels: std.ArrayList(u8) = .empty,

pub fn run(process: std.process.Init, out: *std.Io.Writer, args: []const []const u8) !void {
    var given = Site.nothing;
    var gpu = true;
    var at: usize = 0;
    while (at < args.len) : (at += 1) {
        const field = Site.option(args[at]) orelse {
            if (!std.mem.eql(u8, args[at], "--cpu")) return out.writeAll(usage);
            gpu = false;
            continue;
        };
        at += 1;
        if (at == args.len) return out.writeAll(usage);
        given.set(field, args[at]);
    }
    const file = try places.besideProgram(process.arena.allocator(), process.io, Settings.file_name);
    const site: Site = try .fromFile(process.arena.allocator(), process.io, process.environ_map, given, file);
    var server: Server = .init(process.gpa, process.io, site, gpu);
    server.sky.slots = try .beside(process.arena.allocator(), process.io);
    defer server.deinit();
    const buffer = try process.arena.allocator().alloc(u8, 1 << 16);
    var reader = std.Io.File.stdin().readerStreaming(process.io, buffer);
    while (try reader.interface.takeDelimiter('\n')) |raw| {
        // The buffer is used again for what follows the line.
        const line = try process.gpa.dupe(u8, std.mem.trimEnd(u8, raw, "\r"));
        defer process.gpa.free(line);
        try server.answer(line, &reader.interface, out);
        try out.flush();
    }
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
    if (server.studio) |*studio| studio.deinit();
    server.records.deinit(server.gpa);
    server.pixels.deinit(server.gpa);
    server.arena.deinit();
    server.library.deinit();
}

/// Fails only if the other program is gone or there is no going on.
pub fn answer(server: *Server, line: []const u8, in: *std.Io.Reader, out: *std.Io.Writer) !void {
    const verb, const rest = std.mem.cutScalar(u8, line, ' ') orelse .{ line, "" };
    if (std.mem.eql(u8, verb, "frame")) {
        // The records are taken in any case, to stay in step.
        const request = Frame.parse(rest) catch return error.BadRequest;
        try server.take(request.count, in);
        const pixels = server.picture(request) catch |err| return refuse(out, err);
        try out.print("ok {d}\n", .{pixels.len});
        return out.writeAll(pixels);
    }
    if (std.mem.eql(u8, verb, "show")) {
        const seconds = server.load(rest) catch |err| return refuse(out, err);
        return out.print("ok {d}\n", .{seconds});
    }
    if (std.mem.eql(u8, verb, "model")) return server.model(rest, out);
    if (std.mem.eql(u8, verb, "problems")) return server.problems(out);
    return refuse(out, error.BadRequest);
}

fn refuse(out: *std.Io.Writer, err: anyerror) std.Io.Writer.Error!void {
    return out.print("error {t}\n", .{err});
}

fn model(server: *Server, file: []const u8, out: *std.Io.Writer) std.Io.Writer.Error!void {
    var read = readModel(server.gpa, server.io, file) catch |err| return refuse(out, err);
    defer read.deinit();
    try out.print("ok {d} {d}\n", .{ read.records.len, @intFromBool(read.parametric) });
    for (read.records) |record| {
        const delta: Model.Point = record.delta orelse .{ .pos = .{ 0, 0, 0 }, .brightness = 0 };
        try float(out, switch (record.kind) {
            .dot => 0,
            .move => 1,
            .draw => 2,
        });
        for ([_]Model.Point{ record.point, delta }) |point| {
            for (point.pos) |part| try float(out, @floatCast(part));
            try float(out, point.brightness);
        }
    }
}

fn float(out: *std.Io.Writer, value: f32) std.Io.Writer.Error!void {
    return out.writeInt(u32, @bitCast(value), .little);
}

/// Loads the show anew, files and all, and finds its length.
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

/// The show from its beginning.
fn start(server: *Server, file: []const u8) !void {
    const kept = try server.gpa.dupe(u8, file);
    defer server.gpa.free(kept);
    server.show = null;
    _ = server.arena.reset(.retain_capacity);
    const arena = server.arena.allocator();
    var player: Player = try .init(arena, &server.library, server.site.position);
    player.stage.setSky(server.sky);
    player.wall = .{ .show = .now(server.io, server.site.position.zone) };
    if (!try player.play(path.basename(kept), .{ .beside = try arena.dupe(u8, path.dirname(kept) orelse ".") }, 1)) return error.ShowNotRead;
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

fn problems(server: *Server, out: *std.Io.Writer) !void {
    var text: std.Io.Writer.Allocating = .init(server.gpa);
    defer text.deinit();
    var arena: std.heap.ArenaAllocator = .init(server.gpa);
    defer arena.deinit();
    if (try server.site.complaint(arena.allocator())) |words| try text.writer.print("{s}\n", .{words});
    if (server.sky.slots.problem) |problem| try text.writer.print("{f}\n", .{problem});
    if (server.show) |*show| {
        var notes = show.player.notes.iterator();
        while (notes.next()) |entry| try text.writer.print("{d} x {s}\n", .{ entry.value_ptr.*, entry.key_ptr.* });
    }
    try out.print("ok {d}\n{s}", .{ text.written().len, text.written() });
}

const Frame = struct {
    size: u32,
    look: tone.Look,
    width: f32,
    time: ?f64,
    count: usize,

    fn parse(text: []const u8) !Frame {
        var words = std.mem.tokenizeScalar(u8, text, ' ');
        var all: [6][]const u8 = undefined;
        for (&all) |*word| word.* = words.next() orelse return error.BadRequest;
        const time: ?f64 = if (std.mem.eql(u8, all[4], "-")) null else try std.fmt.parseFloat(f64, all[4]);
        if (time) |seconds| if (!(seconds >= 0 and seconds <= 10 * limits.show_seconds)) return error.BadRequest;
        var frame: Frame = .{
            .size = try std.fmt.parseInt(u32, all[0], 10),
            .look = .{ .exposure = try std.fmt.parseFloat(f32, all[1]) },
            .width = try std.fmt.parseFloat(f32, all[2]),
            .time = time,
            .count = try std.fmt.parseInt(usize, all[5], 10),
        };
        if (std.mem.eql(u8, all[3], "1")) frame.look.color = .{ 1, 1, 1 };
        if (frame.size < 16 or frame.size > limits.picture or frame.count > limits.served_records) return error.BadRequest;
        if (!(frame.look.exposure >= 0) or !(frame.width > 0)) return error.BadRequest;
        return frame;
    }
};

fn take(server: *Server, count: usize, in: *std.Io.Reader) !void {
    server.records.clearRetainingCapacity();
    try server.records.ensureTotalCapacity(server.gpa, count);
    for (0..count) |_| {
        var parts: [5]f32 = undefined;
        for (&parts) |*part| part.* = @bitCast(try in.takeInt(u32, .little));
        for (parts[1..4]) |part| {
            if (!std.math.isFinite(part)) break;
        } else server.records.appendAssumeCapacity(.{
            .kind = if (parts[0] == 0) .dot else if (parts[0] == 1) .move else .draw,
            .point = .{ .pos = .{ parts[1], parts[2], parts[3] }, .brightness = parts[4] },
        });
    }
}

/// The maker's rows, blue first and from the top, as they are sent.
fn order(bytes: []u8, size: usize) void {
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

fn picture(server: *Server, request: Frame) ![]const u8 {
    if (request.time) |time| try server.seek(time);
    if (server.studio) |*studio| if (server.painter.view.size != request.size) {
        studio.deinit();
        server.studio = null;
    };
    if (server.studio == null) {
        server.studio = try .init(server.gpa, server.io, request.size, request.look, server.gpu);
        server.painter = .init(request.size);
    }
    const studio = &server.studio.?;
    server.painter.setBeam(request.width, server.site.defocus);
    if (request.time != null) try server.painter.paint(&studio.raster, &server.show.?.player.stage);
    // The arena is empty: the records are the server's.
    const scene: Model = .{ .arena = .init(server.gpa), .records = server.records.items };
    try draw.model(&studio.raster, &server.painter.view, server.painter.beams[3], &scene, 0, .{});
    try server.pixels.resize(server.gpa, @as(usize, request.size) * request.size * 4);
    try studio.make(request.look, if (request.time != null) .at(server.show.?.player.stage.cover.opening) else .open, server.pixels.items);
    order(server.pixels.items, request.size);
    return server.pixels.items;
}
