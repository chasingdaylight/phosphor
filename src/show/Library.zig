//! Finds and loads the files a show names: models, animations,
//! other shows and include files. Digistar paths are mapped onto a
//! copy of the user files and of the standard object library (`ad:`).
const std = @import("std");
const Model = @import("../model/Model.zig");
const Animation = @import("../anim/Animation.zig");
const vla = @import("../model/vla.zig");
const vl = @import("../model/vl.zig");
const afa = @import("../anim/afa.zig");
const af = @import("../anim/af.zig");
const Shape = @import("Stage.zig").Shape;

const Library = @This();

const path = std.Io.Dir.path;

/// Where shows expect the user files, by the Digistar's own path.
pub const system_root = "/dsuser/";

/// A name for a folder: `obj:ship` is `ship` in the folder of `obj`.
pub const Alias = struct { name: []const u8, folder: []const u8 };

/// Where a relative name is looked for.
pub const Where = struct {
    /// The show's `set directory` value, as written; may be empty.
    directory: []const u8 = "",
    /// The real folder of the file that names it.
    beside: []const u8,
};

pub const Text = struct {
    bytes: []const u8,
    /// The real folder the file was found in.
    beside: []const u8,
};

const shape_extensions = [_][]const u8{ ".vla", ".vl", ".afa", ".af" };
const max_animation_depth = 2;

gpa: std.mem.Allocator,
io: std.Io,
arena: std.heap.ArenaAllocator,
/// The real folder of the user files.
root: []const u8,
/// The real folder standing for `ad:` and `/digistar/data/vl`.
ad: []const u8,
/// The site's own, besides `ad:`.
aliases: []const Alias = &.{},
shapes: std.StringHashMapUnmanaged(?*const Shape) = .empty,
models: std.ArrayList(*Model) = .empty,
animations: std.ArrayList(*Animation) = .empty,

pub fn init(gpa: std.mem.Allocator, io: std.Io, root: []const u8, ad: []const u8) Library {
    return .{ .gpa = gpa, .io = io, .arena = .init(gpa), .root = root, .ad = ad };
}

pub fn deinit(library: *Library) void {
    for (library.models.items) |model| model.deinit();
    for (library.animations.items) |animation| animation.deinit();
    library.models.deinit(library.gpa);
    library.animations.deinit(library.gpa);
    library.shapes.deinit(library.gpa);
    library.arena.deinit();
}

fn startsWith(whole: []const u8, prefix: []const u8) bool {
    return std.ascii.startsWithIgnoreCase(whole, prefix);
}

/// The real path of an absolute or aliased Digistar path; null for
/// a relative one and for what has no place in our copies.
pub fn real(library: *Library, name: []const u8) error{OutOfMemory}!?[]const u8 {
    const arena = library.arena.allocator();
    const maps = [_]struct { []const u8, []const u8 }{
        .{ "ad:", library.ad },
        .{ "/digistar/data/vl/", library.ad },
        .{ system_root, library.root },
    };
    for (maps) |map| {
        if (startsWith(name, map[0])) return try path.join(arena, &.{ map[1], name[map[0].len..] });
    }
    const colon = std.mem.findScalar(u8, name, ':') orelse return null;
    for (library.aliases) |alias| {
        if (!std.ascii.eqlIgnoreCase(alias.name, name[0..colon])) continue;
        // The folder is a path of the Digistar or one of this system.
        const whole = try std.mem.concat(arena, u8, &.{ std.mem.trimEnd(u8, alias.folder, "/\\"), "/", std.mem.trimStart(u8, name[colon + 1 ..], "/") });
        for (maps[1..]) |map| if (startsWith(whole, map[0])) return try path.join(arena, &.{ map[1], whole[map[0].len..] });
        return whole;
    }
    return null;
}

/// Changes where things are. What was not found before is looked for
/// again; what was stays as it is.
pub fn move(library: *Library, root: []const u8, ad: []const u8, aliases: []const Alias) void {
    library.root = root;
    library.ad = ad;
    library.aliases = aliases;
    library.shapes.clearRetainingCapacity();
}

fn isRelative(name: []const u8) bool {
    return name.len > 0 and name[0] != '/' and name[0] != '[' and std.mem.findScalar(u8, name, ':') == null;
}

/// The real folder a relative name starts from; null if the show's
/// directory has no place in our copies.
pub fn folder(library: *Library, where: Where) error{OutOfMemory}!?[]const u8 {
    if (where.directory.len == 0) return where.beside;
    const arena = library.arena.allocator();
    if (try library.real(try std.mem.concat(arena, u8, &.{ where.directory, "/" }))) |found| return found;
    return if (isRelative(where.directory)) try path.join(arena, &.{ where.beside, where.directory }) else null;
}

/// The name so that it means the same from anywhere: as it is if it
/// is absolute or not found under the root.
pub fn absolute(library: *Library, name: []const u8, where: Where) error{OutOfMemory}![]const u8 {
    if (!isRelative(name)) return name;
    const base = try library.folder(where) orelse return name;
    if (!std.mem.startsWith(u8, base, library.root)) return name;
    const inside = std.mem.trim(u8, base[library.root.len..], "/\\");
    return std.mem.concat(library.arena.allocator(), u8, &.{ system_root, inside, if (inside.len > 0) "/" else "", name });
}

/// Real paths to try for `name`, most likely first.
fn candidates(library: *Library, name: []const u8, where: Where) error{OutOfMemory}![]const []const u8 {
    const arena = library.arena.allocator();
    var list: std.ArrayList([]const u8) = .empty;
    const lower = try std.ascii.allocLowerString(arena, name);
    for ([_][]const u8{ name, lower }) |spelling| {
        if (try library.real(spelling)) |found| {
            try list.append(arena, found);
            continue;
        }
        if (!isRelative(spelling)) continue;
        if (where.directory.len > 0) {
            if (try library.folder(where)) |directory| try list.append(arena, try path.join(arena, &.{ directory, spelling }));
        }
        try list.append(arena, try path.join(arena, &.{ where.beside, spelling }));
    }
    return list.items;
}

fn read(library: *Library, file: []const u8) error{OutOfMemory}!?[]const u8 {
    return std.Io.Dir.cwd().readFileAlloc(library.io, file, library.arena.allocator(), .limited(1 << 30)) catch |err| switch (err) {
        error.OutOfMemory => error.OutOfMemory,
        else => null,
    };
}

const Found = struct { bytes: []const u8, file: []const u8 };

/// The first file that exists among the candidates, each tried as
/// written if it has one of the extensions, else with each in turn.
fn open(library: *Library, bases: []const []const u8, extensions: []const []const u8) error{OutOfMemory}!?Found {
    const arena = library.arena.allocator();
    for (bases) |base| {
        for (extensions) |extension| {
            if (std.ascii.endsWithIgnoreCase(base, extension)) {
                if (try library.read(base)) |bytes| return .{ .bytes = bytes, .file = base };
            }
        }
        for (extensions) |extension| {
            const file = try std.mem.concat(arena, u8, &.{ base, extension });
            if (try library.read(file)) |bytes| return .{ .bytes = bytes, .file = file };
        }
    }
    return null;
}

/// A show (`.sfa`) or include (`.inc`) file; null if not found.
pub fn text(library: *Library, name: []const u8, where: Where, extension: []const u8) error{OutOfMemory}!?Text {
    const found = try library.open(try library.candidates(name, where), &.{extension}) orelse return null;
    return .{ .bytes = found.bytes, .beside = path.dirname(found.file) orelse "." };
}

/// The model or animation of that name; null if it is not found or
/// cannot be read. Loaded once.
pub fn shape(library: *Library, name: []const u8, where: Where) error{OutOfMemory}!?*const Shape {
    return library.shapeAt(name, where, 0);
}

fn shapeAt(library: *Library, name: []const u8, where: Where, depth: usize) error{OutOfMemory}!?*const Shape {
    const bases = try library.candidates(name, where);
    if (bases.len == 0) return null;
    if (library.shapes.get(bases[0])) |known| return known;
    const loaded = try library.load(bases, depth);
    try library.shapes.put(library.gpa, bases[0], loaded);
    return loaded;
}

fn keep(library: *Library, model: Model) error{OutOfMemory}!*const Model {
    const slot = try library.arena.allocator().create(Model);
    slot.* = model;
    try library.models.append(library.gpa, slot);
    return slot;
}

fn load(library: *Library, bases: []const []const u8, depth: usize) error{OutOfMemory}!?*const Shape {
    const arena = library.arena.allocator();
    const found = try library.open(bases, &shape_extensions) orelse return null;
    const result = try arena.create(Shape);
    if (std.ascii.endsWithIgnoreCase(found.file, ".vla")) {
        const frames = try arena.alloc(?*const Model, 1);
        frames[0] = try library.keep(try vla.parse(library.gpa, found.bytes));
        result.* = .{ .frames = frames };
        return result;
    }
    if (std.ascii.endsWithIgnoreCase(found.file, ".vl")) {
        const model = vl.parse(library.gpa, found.bytes) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            else => return null,
        };
        const frames = try arena.alloc(?*const Model, 1);
        frames[0] = try library.keep(model);
        result.* = .{ .frames = frames };
        return result;
    }
    if (depth >= max_animation_depth) return null;
    const parsed = if (std.ascii.endsWithIgnoreCase(found.file, ".afa"))
        try afa.parse(library.gpa, found.bytes)
    else
        af.parse(library.gpa, found.bytes) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            else => return null,
        };
    const animation = try arena.create(Animation);
    animation.* = parsed;
    try library.animations.append(library.gpa, animation);
    const frames = try arena.alloc(?*const Model, animation.frameCount());
    switch (animation.frames) {
        .models => |models| for (frames, models) |*frame, *model| {
            frame.* = model;
        },
        .names => |names| for (frames, names) |*frame, frame_name| {
            const beside = path.dirname(found.file) orelse ".";
            const still = try library.shapeAt(frame_name, .{ .beside = beside }, depth + 1);
            frame.* = if (still) |one| (if (one.frames.len > 0) one.frames[0] else null) else null;
        },
    }
    result.* = .{ .frames = frames };
    return result;
}
