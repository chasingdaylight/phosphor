//! `phosphor play SHOW OUTDIR [options]`: runs a show file and writes
//! dome master frames.
const std = @import("std");
const Image = @import("../render/Image.zig");
const png = @import("../render/png.zig");
const Library = @import("../show/Library.zig");
const Player = @import("../show/Player.zig");
const paint = @import("../show/paint.zig");

const path = std.Io.Dir.path;

pub const usage =
    \\usage: phosphor play SHOW.sfa OUTDIR [--root DIR] [--ad DIR] [--size N]
    \\           [--fps F] [--from S] [--to S] [--exposure E] [--white]
    \\           [--site LAT LON]
    \\  Writes OUTDIR/frame-NNNNNN.png. --root is the user files' folder
    \\  (default .), --ad the standard object library (default
    \\  ROOT/dug/1996/ad). Without --to the show runs to its end, at
    \\  most ten minutes.
    \\
;

const Options = struct {
    root: []const u8 = ".",
    ad: ?[]const u8 = null,
    size: u32 = 1024,
    fps: f64 = 30,
    from: f64 = 0,
    to: ?f64 = null,
    look: png.Look = .{},
    // What `attitude terrestrial here` means until --site says.
    site: Player.Site = .{ .latitude = 40, .longitude = -84 },
};

const max_seconds = 600;

const ArgError = error{ MissingValue, BadNumber };

fn next(args: []const []const u8, at: *usize) ArgError![]const u8 {
    at.* += 1;
    if (at.* >= args.len) return error.MissingValue;
    return args[at.*];
}

fn number(args: []const []const u8, at: *usize) ArgError!f64 {
    return std.fmt.parseFloat(f64, try next(args, at)) catch error.BadNumber;
}

pub fn run(gpa: std.mem.Allocator, io: std.Io, out: *std.Io.Writer, args: []const []const u8) !void {
    if (args.len < 2) return out.writeAll(usage);
    var options: Options = .{};
    var at: usize = 1;
    while (at + 1 < args.len) {
        at += 1;
        const arg = args[at];
        if (std.mem.eql(u8, arg, "--root")) {
            options.root = try next(args, &at);
        } else if (std.mem.eql(u8, arg, "--ad")) {
            options.ad = try next(args, &at);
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
            options.site = .{ .latitude = try number(args, &at), .longitude = try number(args, &at) };
        } else return out.writeAll(usage);
    }
    if (!(options.fps > 0)) return error.BadNumber;

    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const ad = options.ad orelse try path.join(arena, &.{ options.root, "dug/1996/ad" });
    var library: Library = .init(gpa, io, options.root, ad);
    defer library.deinit();
    var player: Player = try .init(arena, &library, options.site);
    const show = args[0];
    if (!try player.play(path.basename(show), .{ .beside = path.dirname(show) orelse "." }, 1)) {
        return out.print("cannot read {s}\n", .{show});
    }

    const cwd = std.Io.Dir.cwd();
    try cwd.createDirPath(io, args[1]);
    var image: Image = try .init(gpa, options.size);
    defer image.deinit(gpa);
    const painter: paint.Painter = .init(options.size);
    const end = options.to orelse max_seconds;
    var frame: usize = 0;
    var written: usize = 0;
    while (true) : (frame += 1) {
        const time = @as(f64, @floatFromInt(frame)) / options.fps;
        if (time > end) break;
        try player.advance(time);
        if (time >= options.from) {
            @memset(image.energy, 0);
            painter.paint(&image, &player.stage);
            const name = try arena.print("{s}/frame-{d:0>6}.png", .{ args[1], frame });
            var file = try cwd.createFile(io, name, .{});
            defer file.close(io);
            var buffer: [1 << 16]u8 = undefined;
            var writer = file.writerStreaming(io, &buffer);
            try png.write(gpa, &writer.interface, &image, options.look);
            try writer.interface.flush();
            written += 1;
        }
        if (options.to == null and player.finished()) break;
    }
    try out.print("{d} frames written, {d:.2} s of show, {d} objects, {d} files playing or played\n", .{
        written, player.stage.now, player.stage.bodies.items.len - 1, player.runners.items.len,
    });
    var notes = player.notes.iterator();
    while (notes.next()) |entry| try out.print("  {d} x {s}\n", .{ entry.value_ptr.*, entry.key_ptr.* });
}
