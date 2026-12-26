//! `phosphor play SHOW OUTDIR [options]`: runs a show file and writes
//! dome master frames.
const std = @import("std");
const Raster = @import("../render/Raster.zig");
const tone = @import("../render/tone.zig");
const Library = @import("../show/Library.zig");
const Player = @import("../show/Player.zig");
const beam = @import("../render/beam.zig");
const paint = @import("../show/paint.zig");
const frames = @import("frames.zig");
const Site = @import("../site/Site.zig");
const Settings = @import("../site/Settings.zig");
const places = @import("../site/places.zig");

const path = std.Io.Dir.path;

pub const usage =
    \\usage: phosphor play SHOW.sfa OUTDIR [--dsuser DIR] [--ad DIR] [--size N]
    \\           [--fps F] [--from S] [--to S] [--exposure E] [--white]
    \\           [--site LAT LON] [--beam PERCENT] [--cpu]
    \\  Writes OUTDIR/frame-NNNNNN.png. --dsuser is the user files' folder,
    \\  --ad the standard object library. Both, and the site, are looked
    \\  for as by the window. Without --to the show runs to its end, at
    \\  most two hours. --beam is the thickness of the lines
    \\  (default 100). --cpu draws without the GPU.
    \\
;

const Options = struct {
    given: Site.Given = Site.nothing,
    size: u32 = 1024,
    fps: f64 = 30,
    from: f64 = 0,
    to: ?f64 = null,
    look: tone.Look = .{},
    /// The beam's thickness, 1 being usual.
    width: f32 = 1,
    gpu: bool = true,
};

const max_seconds = 7200;
const waiting_pixels = 1 << 28;

const ArgError = error{ MissingValue, BadNumber };

fn next(args: []const []const u8, at: *usize) ArgError![]const u8 {
    at.* += 1;
    if (at.* >= args.len) return error.MissingValue;
    return args[at.*];
}

fn number(args: []const []const u8, at: *usize) ArgError!f64 {
    return std.fmt.parseFloat(f64, try next(args, at)) catch error.BadNumber;
}

pub fn run(init: std.process.Init, out: *std.Io.Writer, args: []const []const u8) !void {
    if (args.len < 2) return out.writeAll(usage);
    const gpa = init.gpa;
    const io = init.io;
    var options: Options = .{};
    var at: usize = 1;
    while (at + 1 < args.len) {
        at += 1;
        const arg = args[at];
        if (std.mem.eql(u8, arg, "--dsuser")) {
            options.given.set(.dsuser, try next(args, &at));
        } else if (std.mem.eql(u8, arg, "--ad")) {
            options.given.set(.ad, try next(args, &at));
        } else if (std.mem.eql(u8, arg, "--size")) {
            options.size = @intFromFloat(std.math.clamp(try number(args, &at), 16, 16384));
        } else if (std.mem.eql(u8, arg, "--fps")) {
            options.fps = try number(args, &at);
        } else if (std.mem.eql(u8, arg, "--from")) {
            options.from = try number(args, &at);
        } else if (std.mem.eql(u8, arg, "--to")) {
            options.to = try number(args, &at);
        } else if (std.mem.eql(u8, arg, "--exposure")) {
            options.look.exposure = @floatCast(try number(args, &at));
        } else if (std.mem.eql(u8, arg, "--white")) {
            options.look.color = .{ 1, 1, 1 };
        } else if (std.mem.eql(u8, arg, "--site")) {
            for ([_]Site.Field{ .latitude, .longitude }) |field| {
                const text = try next(args, &at);
                if (Site.readPlace(field, text) == null) return error.BadNumber;
                options.given.set(field, text);
            }
        } else if (std.mem.eql(u8, arg, "--beam")) {
            options.width = @floatCast(std.math.clamp(try number(args, &at) / 100, beam.least_width, beam.most_width));
        } else if (std.mem.eql(u8, arg, "--cpu")) {
            options.gpu = false;
        } else return out.writeAll(usage);
    }
    if (!(options.fps > 0)) return error.BadNumber;

    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const file = try places.file(arena, init.environ_map, .config, Settings.file_name);
    const settings: Settings = if (file) |name| try .load(arena, io, name) else .{ .arena = arena };
    const site: Site = try .of(arena, &settings, init.environ_map, options.given);
    var library: Library = .init(gpa, io, site.dsuser, site.ad);
    defer library.deinit();
    library.aliases = site.aliases;
    var player: Player = try .init(arena, &library, site.position);
    const show = args[0];
    if (!try player.play(path.basename(show), .{ .beside = path.dirname(show) orelse "." }, 1)) {
        return out.print("cannot read {s}\n", .{show});
    }

    const cwd = std.Io.Dir.cwd();
    try cwd.createDirPath(io, args[1]);
    var raster: Raster = .collector(gpa, io, options.size);
    defer raster.deinit();
    var maker: frames.Maker = blk: {
        if (options.gpu) {
            if (frames.Maker.initGpu(&raster)) |made| break :blk made else |err| {
                try out.print("drawing without the GPU: {t}\n", .{err});
            }
        }
        raster = try .init(gpa, io, options.size);
        break :blk try .initProcessor(gpa, options.size, options.look);
    };
    defer maker.deinit();
    // Memory for the frames that wait to be written.
    const pixels: usize = @as(usize, options.size) * options.size;
    const waiting = std.math.clamp(waiting_pixels / pixels, 2, std.Thread.getCpuCount() catch 4);
    var writer: frames.Writer = try .init(gpa, io, options.size, waiting);
    defer writer.deinit();
    var painter: paint.Painter = .init(options.size);
    painter.setWidth(options.width);
    const end = options.to orelse max_seconds;
    var frame: usize = 0;
    var written: usize = 0;
    while (true) : (frame += 1) {
        const time = @as(f64, @floatFromInt(frame)) / options.fps;
        if (time > end) break;
        try player.advance(time);
        if (time >= options.from) {
            try painter.paint(&raster, &player.stage);
            const name = try arena.print("{s}/frame-{d:0>6}.png", .{ args[1], frame });
            try maker.make(&raster, options.look, try writer.room());
            writer.send(name);
            written += 1;
        }
        if (options.to == null and player.finished()) break;
    }
    try writer.finish();
    try out.print("{d} frames written by {s}, {d:.2} s of show, {d} objects, {d} files playing or played\n", .{
        written, maker.title(), player.stage.now, player.stage.bodies.items.len - 1, player.runners.items.len - 1,
    });
    var notes = player.notes.iterator();
    while (notes.next()) |entry| try out.print("  {d} x {s}\n", .{ entry.value_ptr.*, entry.key_ptr.* });
}
