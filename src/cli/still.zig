//! `phosphor still OUT.png [options] MODEL...`: a still dome master of
//! models seen from the origin.
const std = @import("std");
const limits = @import("../constants/limits.zig");
const Image = @import("../render/Image.zig");
const Model = @import("../model/Model.zig");
const View = @import("../render/View.zig");
const beam_mod = @import("../render/beam.zig");
const draw = @import("../render/draw.zig");
const Raster = @import("../render/Raster.zig");
const png = @import("../render/png.zig");
const tone = @import("../render/tone.zig");
const vla = @import("../model/vla.zig");
const vl = @import("../model/vl.zig");

pub const usage =
    \\usage: phosphor still OUT.png [--size N] [--fov DEGREES] [--up X Y Z]
    \\           [--front X Y Z] [--focus F] [--exposure E] [--white] MODEL...
    \\  The view looks along --up (default 0 0 1, the north celestial pole)
    \\  with --front (default 0 -1 0) at the bottom of the frame.
    \\
;

const Options = struct {
    size: u32 = 2048,
    fov: f64 = 180,
    up: [3]f64 = .{ 0, 0, 1 },
    front: [3]f64 = .{ 0, -1, 0 },
    focus: f32 = 1,
    look: tone.Look = .{},
    models: std.ArrayList([]const u8) = .empty,
};

const ArgError = error{ MissingValue, BadNumber };

fn number(comptime T: type, args: []const []const u8, at: *usize) ArgError!T {
    at.* += 1;
    if (at.* >= args.len) return error.MissingValue;
    return switch (@typeInfo(T)) {
        .int => std.fmt.parseInt(T, args[at.*], 10) catch error.BadNumber,
        else => std.fmt.parseFloat(T, args[at.*]) catch error.BadNumber,
    };
}

fn vector(args: []const []const u8, at: *usize) ArgError![3]f64 {
    return .{ try number(f64, args, at), try number(f64, args, at), try number(f64, args, at) };
}

pub fn readModel(gpa: std.mem.Allocator, io: std.Io, path: []const u8) !Model {
    const bytes = try std.Io.Dir.cwd().readFileAlloc(io, path, gpa, .limited(limits.file_bytes));
    defer gpa.free(bytes);
    return if (std.ascii.endsWithIgnoreCase(path, ".vla")) vla.parse(gpa, bytes) else vl.parse(gpa, bytes);
}

pub fn run(gpa: std.mem.Allocator, io: std.Io, out: *std.Io.Writer, args: []const []const u8) !void {
    if (args.len < 2) {
        try out.writeAll(usage);
        return error.BadUsage;
    }
    var options: Options = .{};
    defer options.models.deinit(gpa);
    var at: usize = 1;
    while (at < args.len) : (at += 1) {
        const arg = args[at];
        if (std.mem.eql(u8, arg, "--size")) {
            options.size = try number(u32, args, &at);
        } else if (std.mem.eql(u8, arg, "--fov")) {
            options.fov = try number(f64, args, &at);
        } else if (std.mem.eql(u8, arg, "--up")) {
            options.up = try vector(args, &at);
        } else if (std.mem.eql(u8, arg, "--front")) {
            options.front = try vector(args, &at);
        } else if (std.mem.eql(u8, arg, "--focus")) {
            options.focus = try number(f32, args, &at);
        } else if (std.mem.eql(u8, arg, "--exposure")) {
            options.look.exposure = try number(f32, args, &at);
        } else if (std.mem.eql(u8, arg, "--white")) {
            options.look.color = .{ 1, 1, 1 };
        } else {
            try options.models.append(gpa, arg);
        }
    }
    if (options.size == 0 or options.size > limits.picture or options.focus <= 0) return error.BadNumber;
    const view: View = try .init(options.up, options.front, options.fov, options.size);
    var image: Image = try .init(gpa, options.size);
    defer image.deinit(gpa);
    var raster: Raster = try .init(gpa, io, options.size);
    defer raster.deinit();
    const beam: beam_mod.Beam = .init(options.size, options.focus);
    const cwd = std.Io.Dir.cwd();
    for (options.models.items) |path| {
        var model = try readModel(gpa, io, path);
        defer model.deinit();
        try draw.model(&raster, &view, beam, &model, 0, .{});
        try out.print("{s}: {d} records\n", .{ path, model.records.len });
    }
    raster.finish(&image, .square);
    var file = try cwd.createFile(io, args[0], .{});
    defer file.close(io);
    var buffer: [1 << 16]u8 = undefined;
    var writer = file.writerStreaming(io, &buffer);
    try png.write(gpa, &writer.interface, &image, options.look);
    try writer.interface.flush();
}
