//! The SPICE kernels in use. As with SPICE's `furnsh`, a kernel
//! counts before those furnished earlier, and a meta-kernel (`.tm`)
//! stands for the kernels it lists.
const std = @import("std");
const vec = @import("../render/vec.zig");
const Spk = @import("Spk.zig");
const theory = @import("theory.zig");
const Name = @import("Name.zig").Name;

const Kernels = @This();

const path = std.Io.Dir.path;

/// Between the kernels of a list written as one text.
pub const separator = ';';
const max_text = 1 << 20;
const max_depth = 4;

/// What is wrong with a kernel; it is left out.
pub const Problem = struct {
    file: []const u8,
    err: Error,

    pub fn format(problem: Problem, out: *std.Io.Writer) std.Io.Writer.Error!void {
        if (problem.err == error.KindNotRead) return out.print("Parts of the kernel {s} are of a kind that is not read.", .{problem.file});
        return out.print("Cannot use the kernel {s}: {t}", .{ problem.file, problem.err });
    }
};
pub const Error = Spk.Error || error{ TooManyLevels, KindNotRead };

io: std.Io,
arena: std.heap.ArenaAllocator,
files: std.ArrayList(Spk) = .empty,
problems: std.ArrayList(Problem) = .empty,

pub fn init(gpa: std.mem.Allocator, io: std.Io) Kernels {
    return .{ .io = io, .arena = .init(gpa) };
}

pub fn deinit(kernels: *Kernels) void {
    for (kernels.files.items) |*file| file.close();
    kernels.arena.deinit();
}

pub fn furnish(kernels: *Kernels, name: []const u8) error{OutOfMemory}!void {
    return kernels.furnishAt(name, 0);
}

fn furnishAt(kernels: *Kernels, name: []const u8, depth: usize) error{OutOfMemory}!void {
    const arena = kernels.arena.allocator();
    const file = try arena.dupe(u8, name);
    kernels.load(file, depth) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => |e| try kernels.problems.append(arena, .{ .file = file, .err = e }),
    };
}

fn load(kernels: *Kernels, file: []const u8, depth: usize) Error!void {
    if (depth > max_depth) return error.TooManyLevels;
    const arena = kernels.arena.allocator();
    var head: [16]u8 = undefined;
    const start = blk: {
        const opened = std.Io.Dir.cwd().openFile(kernels.io, file, .{}) catch return error.KernelNotRead;
        defer opened.close(kernels.io);
        const count = opened.readPositionalAll(kernels.io, &head, 0) catch return error.KernelNotRead;
        break :blk head[0..count];
    };
    if (Spk.is(start)) {
        var spk: Spk = try .open(arena, kernels.io, file);
        errdefer spk.close();
        try kernels.files.append(arena, spk);
        for (spk.segments) |*segment| {
            if (!segment.readable()) return kernels.problems.append(arena, .{ .file = file, .err = error.KindNotRead });
        }
        return;
    }
    // Attitudes, leap seconds and constants are not needed here.
    if (std.mem.startsWith(u8, start, "DAF/") or std.mem.startsWith(u8, start, "DAS/")) return;
    if (!std.mem.startsWith(u8, start, "KPL/")) return error.NotAKernel;
    if (!std.mem.startsWith(u8, start, "KPL/MK")) return;
    const text = std.Io.Dir.cwd().readFileAlloc(kernels.io, file, arena, .limited(max_text)) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return error.KernelNotRead,
    };
    const listed = try values(arena, text, "KERNELS_TO_LOAD");
    const symbols = try values(arena, text, "PATH_SYMBOLS");
    const folders = try values(arena, text, "PATH_VALUES");
    for (listed) |written| {
        var name = written;
        for (symbols, 0..) |symbol, i| {
            if (i >= folders.len) break;
            name = try std.mem.replaceOwned(u8, arena, name, try arena.print("${s}", .{symbol}), folders[i]);
        }
        try kernels.furnishAt(try kernels.beside(file, name), depth + 1);
    }
}

/// A relative name in a meta-kernel is meant from the current folder;
/// if nothing is there, the meta-kernel's own is tried.
fn beside(kernels: *Kernels, meta: []const u8, name: []const u8) error{OutOfMemory}![]const u8 {
    if (path.isAbsolute(name)) return name;
    if (std.Io.Dir.cwd().access(kernels.io, name, .{})) |_| return name else |_| {}
    return path.join(kernels.arena.allocator(), &.{ path.dirname(meta) orelse ".", name });
}

/// The texts of `NAME = ( 'a', 'b' )` in the data parts of a text
/// kernel. One that ends in `+` goes on in the next.
fn values(arena: std.mem.Allocator, text: []const u8, name: []const u8) error{OutOfMemory}![]const []const u8 {
    var found: std.ArrayList([]const u8) = .empty;
    var carried: []const u8 = "";
    var data = false;
    var inside = false;
    var lines = std.mem.tokenizeAny(u8, text, "\r\n");
    while (lines.next()) |raw| {
        const line = std.mem.trim(u8, raw, " \t");
        if (std.mem.eql(u8, line, "\\begindata") or std.mem.eql(u8, line, "\\begintext")) {
            data = std.mem.eql(u8, line, "\\begindata");
            continue;
        }
        if (!data) continue;
        var rest = line;
        if (!inside) {
            const key, const after = std.mem.cutScalar(u8, line, '=') orelse continue;
            if (!std.mem.eql(u8, std.mem.trim(u8, key, " \t+"), name)) continue;
            inside = true;
            rest = after;
        }
        while (std.mem.findAny(u8, rest, "')")) |at| {
            if (rest[at] == ')') {
                inside = false;
                break;
            }
            const end = std.mem.findScalarPos(u8, rest, at + 1, '\'') orelse break;
            const part = rest[at + 1 .. end];
            rest = rest[end + 1 ..];
            if (std.mem.endsWith(u8, part, "+")) {
                carried = try arena.print("{s}{s}", .{ carried, part[0 .. part.len - 1] });
            } else {
                try found.append(arena, try arena.print("{s}{s}", .{ carried, part }));
                carried = "";
            }
        }
        // `NAME = 'a'` without brackets is one line long.
        if (std.mem.findScalar(u8, line, '(') == null and std.mem.findScalar(u8, line, '=') != null) inside = false;
    }
    return found.items;
}

/// A body from the Sun in astronomical units, on the equator of J2000;
/// null if the kernels do not have it at that time.
pub fn position(kernels: *Kernels, name: Name, jed: f64) ?vec.Vec {
    if (kernels.files.items.len == 0) return null;
    const seconds = (jed - theory.j2000) * 86400;
    const body = kernels.fromBarycenter(@backingInt(name), seconds) orelse blk: {
        // Without a kernel of a planet's moons only the center of mass
        // of planet and moons is there, which is next to the planet.
        const code = @backingInt(name);
        if (@mod(code, 100) != 99 or name == .earth) return null;
        break :blk kernels.fromBarycenter(@divTrunc(code, 100), seconds) orelse return null;
    };
    const sun = kernels.fromBarycenter(@backingInt(Name.sun), seconds) orelse return null;
    return vec.scale(vec.sub(body, sun), 1.0 / theory.au_km);
}

/// In kilometers from the solar system's center of mass.
fn fromBarycenter(kernels: *Kernels, code: i32, seconds: f64) ?vec.Vec {
    var total: vec.Vec = .{ 0, 0, 0 };
    var body = code;
    // Centers of centers are few; more is a circle.
    for (0..8) |_| {
        if (body == 0) return total;
        const step, body = kernels.fromCenter(body, seconds) orelse return null;
        total = vec.add(total, step);
    }
    return null;
}

fn fromCenter(kernels: *Kernels, code: i32, seconds: f64) ?struct { vec.Vec, i32 } {
    var file = kernels.files.items.len;
    while (file > 0) {
        file -= 1;
        const spk = &kernels.files.items[file];
        var at = spk.segments.len;
        while (at > 0) {
            at -= 1;
            const segment = &spk.segments[at];
            if (segment.target != code or !segment.readable() or !segment.covers(seconds)) continue;
            const place = spk.position(segment, seconds) catch continue;
            return .{ if (segment.frame == 17) fromEcliptic(place) else place, segment.center };
        }
    }
    return null;
}

/// SPICE's ECLIPJ2000 to J2000.
fn fromEcliptic(v: vec.Vec) vec.Vec {
    const tilt = std.math.degreesToRadians(84381.448 / 3600.0);
    return .{ v[0], v[1] * @cos(tilt) - v[2] * @sin(tilt), v[1] * @sin(tilt) + v[2] * @cos(tilt) };
}
