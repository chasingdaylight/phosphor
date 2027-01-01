//! `phosphor play SHOW OUTDIR [options]`: runs a show file and writes dome
//! master frames.
const std = @import("std");
const beam_constants = @import("../constants/beam.zig");
const limits = @import("../constants/limits.zig");
const tone = @import("../render/tone.zig");
const Library = @import("../show/Library.zig");
const Player = @import("../show/Player.zig");
const paint = @import("../show/paint.zig");
const frames = @import("frames.zig");
const FrameCodes = @import("FrameCodes.zig");
const FrameLabels = @import("FrameLabels.zig");
const frame_labels_constants = @import("../constants/frame_labels.zig");
const Site = @import("../site/Site.zig");
const SmallBodies = @import("../sky/SmallBodies.zig");
const Settings = @import("../site/Settings.zig");
const places = @import("../site/places.zig");

const path = std.Io.Dir.path;

pub const usage =
    \\usage: phosphor play SHOW.sfa OUTDIR [--dsuser DIR] [--ad DIR] [--size N]
    \\           [--fps F] [--from S] [--to S] [--exposure E] [--white]
    \\           [--site LAT LON] [--beam PERCENT] [--cpu] [--no-labels]
    \\  Writes OUTDIR/frame-NNNNNN.png, and their time codes as frames.csv.
    \\  The codes are also in the corners of the frames, beside the dome,
    \\  unless --no-labels is given. --dsuser is the user files' folder,
    \\  --ad the standard object library. Both, and the site, are looked
    \\  for as by the window. Without --to the show runs to its end, at
    \\  most two hours. --beam is the thickness of the lines in percent,
    \\  --exposure their brightness, 1 for 100 percent; without them what
    \\  the window saved, or 100 and 0.6. --cpu draws without the GPU.
    \\
;

const Options = struct {
    given: Site.CommandLineValues = Site.empty_command_line,
    size: u32 = 1024,
    fps: f64 = 30,
    from: f64 = 0,
    to: ?f64 = null,
    look: tone.Look = .{},
    /// Of the beam; null for the saved ones. Width 1 is `beam_constants.sharp_sigma`.
    exposure: ?f32 = null,
    width: ?f32 = null,
    white: bool = false,
    gpu: bool = true,
    labels: bool = true,
};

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
    if (args.len < 2) {
        try out.writeAll(usage);
        return error.BadUsage;
    }
    const gpa = init.gpa;
    const io = init.io;
    var options: Options = .{};
    var at: usize = 1;
    while (at + 1 < args.len) {
        at += 1;
        const arg = args[at];
        if (Site.option(arg)) |field| {
            options.given.set(field, try next(args, &at));
        } else if (std.mem.eql(u8, arg, "--size")) {
            options.size = @intFromFloat(std.math.clamp(try number(args, &at), 16, limits.picture));
        } else if (std.mem.eql(u8, arg, "--fps")) {
            options.fps = try number(args, &at);
        } else if (std.mem.eql(u8, arg, "--from")) {
            options.from = try number(args, &at);
        } else if (std.mem.eql(u8, arg, "--to")) {
            options.to = try number(args, &at);
        } else if (std.mem.eql(u8, arg, "--exposure")) {
            options.exposure = @floatCast(try number(args, &at));
        } else if (std.mem.eql(u8, arg, "--white")) {
            options.white = true;
        } else if (std.mem.eql(u8, arg, "--site")) {
            for ([_]Site.Field{ .latitude, .longitude }) |field| {
                const text = try next(args, &at);
                if (Site.readPlace(field, text) == null) return error.BadNumber;
                options.given.set(field, text);
            }
        } else if (std.mem.eql(u8, arg, "--beam")) {
            options.width = @floatCast(std.math.clamp(try number(args, &at) / 100, beam_constants.min_width, beam_constants.max_width));
        } else if (std.mem.eql(u8, arg, "--cpu")) {
            options.gpu = false;
        } else if (std.mem.eql(u8, arg, "--no-labels")) {
            options.labels = false;
        } else {
            try out.writeAll(usage);
            return error.BadUsage;
        }
    }
    if (!(options.fps > 0) or !std.math.isFinite(options.fps)) return error.BadNumber;
    if (options.to) |to| if (!std.math.isFinite(to)) return error.BadNumber;
    if (!std.math.isFinite(options.from)) return error.BadNumber;

    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const file = try places.besideProgram(arena, io, Settings.file_name);
    const site: Site = try .fromFile(arena, io, init.environ_map, options.given, file);
    options.look.exposure = options.exposure orelse site.theater.beamBrightness();
    options.look.color = tone.phosphor(if (options.white) 0 else site.theater.saturation);
    var library: Library = .init(gpa, io, site.dsuser, site.ad);
    defer library.deinit();
    library.aliases = site.aliases;
    library.star_choice = site.stars;
    if (try site.errorMessage(arena)) |words| try out.print("{s}\n", .{words});
    const slots = try SmallBodies.loadBesideProgram(arena, io);
    if (slots.problem) |problem| try out.print("{f}\n", .{problem});
    var player: Player = try .init(arena, &library, site.position);
    player.applySettings(&site.theater);
    try player.stage.change(.{ .sky = .{ .slots = slots } });
    player.wall = .{ .show = .now(io, site.position.zone) };
    const show = args[0];
    if (!try player.play(path.basename(show), .{ .real_folder = path.dirname(show) orelse "." }, 1)) {
        return out.print("cannot read {s}\n", .{show});
    }

    const cwd = std.Io.Dir.cwd();
    try cwd.createDirPath(io, args[1]);
    var studio: frames.Studio = try .init(gpa, io, options.size, options.look, options.gpu);
    defer studio.deinit();
    if (studio.gpu_error) |err| try out.print("drawing without the GPU: {t}\n", .{err});
    // Memory for frames waiting to be written.
    const pixels: usize = @as(usize, options.size) * options.size;
    const queued_frames = std.math.clamp(limits.waiting_pixels / pixels, 2, std.Thread.getCpuCount() catch 4);
    var writer: frames.Writer = try .init(gpa, io, options.size, queued_frames);
    defer writer.deinit();
    var painter: paint.Painter = .init(gpa, options.size);
    defer painter.deinit();
    painter.setBeam(options.width orelse site.theater.beamWidth(), site.defocus);
    const codes: FrameCodes = .init(options.fps, &site.theater);
    const labels: FrameLabels = .init(options.size, &codes);
    var list_file = try cwd.createFile(io, try path.join(arena, &.{ args[1], frame_labels_constants.list_name }), .{});
    defer list_file.close(io);
    var list_buffer: [1 << 12]u8 = undefined;
    var list_out = list_file.writerStreaming(io, &list_buffer);
    try list_out.interface.writeAll(frame_labels_constants.list_heading);
    const end = options.to orelse limits.show_seconds;
    var frame: usize = 0;
    var written: usize = 0;
    while (true) : (frame += 1) {
        const time = @as(f64, @floatFromInt(frame)) / options.fps;
        if (time > end) break;
        try player.advance(time);
        if (time >= options.from) {
            try painter.paint(&studio.raster, &player.stage);
            const name = try arena.print("{s}/frame-{d:0>6}.png", .{ args[1], frame });
            const frame_pixels = try writer.nextPixels();
            try studio.render(options.look, .at(player.stage.cover.opening), frame_pixels);
            const followed = if (player.code.mode == .ignore) null else player.code.at(player.stage.now);
            if (options.labels) labels.stamp(frame_pixels, &codes, frame, followed);
            var texts: [2]FrameCodes.Buffer = undefined;
            const render = codes.code(&texts[0], .render, frame, followed);
            const sync = codes.code(&texts[1], .sync, frame, followed);
            try list_out.interface.print("{s},{d:.6},{s},{s}\n", .{ path.basename(name), time, render, sync });
            writer.submit(name);
            written += 1;
        }
        if (options.to == null and player.finished()) break;
    }
    try writer.finish();
    try list_out.interface.flush();
    try out.print("{d} frames written by {s}, {d:.2} s of show, {d} objects, {d} files playing or played\n", .{
        written, studio.maker.title(), player.stage.now, player.stage.bodies.items.len - 1, player.runners.items.len - 1,
    });
    var notes = player.notes.iterator();
    while (notes.next()) |entry| try out.print("  {d} x {s}\n", .{ entry.value_ptr.*, entry.key_ptr.* });
}
