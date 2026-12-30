//! Finds and loads the files a show names: models, animations, other shows,
//! and include files. Maps Digistar paths onto a copy of the user files and
//! of the standard object library (`ad:`).
const std = @import("std");
const limits = @import("../constants/limits.zig");
const catalog = @import("../objects/catalog.zig");
const Model = @import("../model/Model.zig");
const Animation = @import("../anim/Animation.zig");
const animation_join = @import("../anim/join.zig");
const model_join = @import("../model/join.zig");
const file_pairs = @import("../file_pairs.zig");
const Shape = @import("Stage.zig").Shape;
const Stars = @import("../sky/Stars.zig");
const Source = @import("../sky/catalogs/source.zig").Source;
const star_file = @import("../sky/catalogs/load.zig");

const Library = @This();

/// Stands for the object library folder if there is none. No folder can have
/// this name on Windows.
const built_in = "<built-in>";

const path = std.Io.Dir.path;

/// The Digistar path where shows expect the user files.
pub const system_root = "/dsuser/";

/// A name for a folder: `obj:ship` is `ship` in the folder of `obj`.
pub const Alias = struct { name: []const u8, folder: []const u8 };

/// Where to look for a relative name.
pub const Where = struct {
    /// The `set directory` value of the show, as written; may be empty.
    directory: []const u8 = "",
    /// The real folder of the file that names it.
    real_folder: []const u8,
};

pub const Text = struct {
    bytes: []const u8,
    /// The real folder the file was found in.
    real_folder: []const u8,
};

/// Files that people write.
pub const text_extensions = [_][]const u8{ ".sfa", ".inc", ".vla", ".afa" };
/// The extensions of a text and its compiled file.
pub const Kind = struct { text: []const u8, compiled: []const u8 };
pub const show_kind: Kind = .{ .text = ".sfa", .compiled = ".sf" };
pub const model_kind: Kind = .{ .text = ".vla", .compiled = ".vl" };
pub const animation_kind: Kind = .{ .text = ".afa", .compiled = ".af" };

/// A file that exists as text, compiled, or both.
pub const Pair = struct {
    text: ?[]const u8,
    compiled: ?[]const u8,
    /// The real path without an extension.
    stem: []const u8,
    /// The text was edited since it was compiled.
    edited: bool,
    kind: Kind,

    pub fn realFolder(pair: Pair) []const u8 {
        return path.dirname(pair.stem) orelse ".";
    }

    pub fn name(pair: Pair) []const u8 {
        return path.basename(pair.stem);
    }
};

/// Which star catalog, and its file.
pub const StarChoice = struct { source: Source = .sao, file: []const u8 = "" };

gpa: std.mem.Allocator,
io: std.Io,
arena: std.heap.ArenaAllocator,
/// The real folder of the user files.
root: []const u8,
/// The real folder for `ad:` and `/digistar/data/vl`.
ad: []const u8,
/// Those of the site, besides `ad:`.
aliases: []const Alias = &.{},
star_choice: StarChoice = .{},
/// Whether the stars in a model are moved to their true places
/// (`Stars.correct`); if not, a model is shown as its file has it.
correct_stars: bool = true,
/// Null until asked for.
stars: ?Stars = null,
shapes: std.StringHashMapUnmanaged(?*const Shape) = .empty,
models: std.ArrayList(*Model) = .empty,
animations: std.ArrayList(*Animation) = .empty,
/// Remarks on the files, until the player takes them.
remarks: std.ArrayList([]const u8) = .empty,
/// All past remarks, so that each is made once.
past_remarks: std.StringHashMapUnmanaged(void) = .empty,
/// The files edited here, by real path.
edited: std.StringHashMapUnmanaged(void) = .empty,
/// Counts the changes that make loaded shapes outdated.
version: u32 = 0,

/// An empty `ad` leaves only the built-in objects.
pub fn init(gpa: std.mem.Allocator, io: std.Io, root: []const u8, ad: []const u8) Library {
    return .{ .gpa = gpa, .io = io, .arena = .init(gpa), .root = root, .ad = orBuiltIn(ad) };
}

pub fn deinit(library: *Library) void {
    for (library.models.items) |model| model.deinit();
    for (library.animations.items) |animation| animation.deinit();
    library.models.deinit(library.gpa);
    library.animations.deinit(library.gpa);
    library.shapes.deinit(library.gpa);
    library.arena.deinit();
}

/// An empty path would be the current folder.
fn orBuiltIn(ad: []const u8) []const u8 {
    return if (ad.len > 0) ad else built_in;
}

/// No folder is set for the object library.
pub fn onlyBuiltIn(library: *const Library) bool {
    return library.ad.ptr == built_in.ptr;
}

fn startsWith(text: []const u8, prefix: []const u8) bool {
    return std.ascii.startsWithIgnoreCase(text, prefix);
}

/// The real path of an absolute or aliased Digistar path; null if relative or
/// not in our copies.
pub fn realPath(library: *Library, name: []const u8) error{OutOfMemory}!?[]const u8 {
    const arena = library.arena.allocator();
    const maps = [_]struct { []const u8, []const u8 }{
        .{ "ad:", library.ad },
        .{ "/digistar/data/vl/", library.ad },
        // The user files have a copy of this system folder.
        .{ "/digistar/data/buttons/", try path.join(arena, &.{ library.root, "buttons" }) },
        // Shows use it for the folders at the top of the user files.
        .{ "/digistar/shows/", library.root },
        .{ system_root, library.root },
    };
    for (maps) |map| {
        if (startsWith(name, map[0])) return try path.join(arena, &.{ map[1], name[map[0].len..] });
    }
    const colon = std.mem.findScalar(u8, name, ':') orelse return null;
    for (library.aliases) |alias| {
        if (!std.ascii.eqlIgnoreCase(alias.name, name[0..colon])) continue;
        // The folder is a path of the Digistar or of this system.
        const full_path = try std.mem.concat(arena, u8, &.{ std.mem.trimEnd(u8, alias.folder, "/\\"), "/", std.mem.trimStart(u8, name[colon + 1 ..], "/") });
        for (maps[1..]) |map| if (startsWith(full_path, map[0])) return try path.join(arena, &.{ map[1], full_path[map[0].len..] });
        return full_path;
    }
    return null;
}

/// Changes the folders. Names not found before are looked for again; found
/// ones stay as they are.
pub fn setFolders(library: *Library, root: []const u8, ad: []const u8, aliases: []const Alias) void {
    library.root = root;
    library.ad = orBuiltIn(ad);
    library.aliases = aliases;
    library.clearShapes();
}

/// A file was edited: it now wins over its compiled one, and shapes are read
/// again when next asked for.
pub fn markEdited(library: *Library, file: []const u8) error{OutOfMemory}!void {
    try library.edited.put(library.arena.allocator(), try library.normalizePath(file), {});
    library.clearShapes();
}

fn clearShapes(library: *Library) void {
    library.shapes.clearRetainingCapacity();
    library.version += 1;
}

/// Read once. If the chosen catalog cannot be read, adds a remark and uses
/// the built-in stars.
pub fn starTable(library: *Library) error{OutOfMemory}!*const Stars {
    if (library.stars == null) library.stars = try library.readStars();
    return &library.stars.?;
}

fn readStars(library: *Library) error{OutOfMemory}!Stars {
    const arena = library.arena.allocator();
    const choice = library.star_choice;
    if (choice.source == .sao) return .init(arena);
    if (star_file.stars(library.gpa, arena, library.io, choice.source, choice.file)) |merged| return merged.stars else |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => |other| try library.remark(try arena.print("The stars of {s} cannot be read from \"{s}\": {s}. The built-in ones are used.", .{ choice.source.title(), choice.file, star_file.message(other) })),
    }
    return .init(arena);
}

/// Changes the star catalog. Drawn objects keep their stars until declared
/// again.
pub fn chooseStars(library: *Library, choice: StarChoice) void {
    library.star_choice = choice;
    library.stars = null;
    library.clearShapes();
}

/// Our own object for one missing from the object library.
fn fallbackShape(library: *Library, bases: []const []const u8) error{OutOfMemory}!?*const Shape {
    const inside = std.mem.trimEnd(u8, library.ad, "/\\");
    for (bases) |base| {
        const parent_folder = path.dirname(base) orelse continue;
        if (!std.mem.eql(u8, std.mem.trimEnd(u8, parent_folder, "/\\"), inside)) continue;
        if (try catalog.make(library.gpa, try library.starTable(), path.stem(base))) |model| return try library.oneFrame(try library.storeModel(model));
    }
    return null;
}

pub fn isRelative(name: []const u8) bool {
    return name.len > 0 and name[0] != '/' and name[0] != '[' and std.mem.findScalar(u8, name, ':') == null;
}

/// The real folder a relative name starts from; null if the directory of the
/// show is not in our copies.
pub fn folder(library: *Library, where: Where) error{OutOfMemory}!?[]const u8 {
    if (where.directory.len == 0) return where.real_folder;
    const arena = library.arena.allocator();
    if (try library.realPath(try std.mem.concat(arena, u8, &.{ where.directory, "/" }))) |found| return found;
    return if (isRelative(where.directory)) try path.join(arena, &.{ where.real_folder, where.directory }) else null;
}

/// The name in a form that works from anywhere; unchanged if absolute or not
/// under the root.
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
        if (try library.realPath(spelling)) |found| {
            try list.append(arena, found);
            continue;
        }
        if (!isRelative(spelling)) continue;
        if (where.directory.len > 0) {
            if (try library.folder(where)) |directory| try list.append(arena, try path.join(arena, &.{ directory, spelling }));
        }
        try list.append(arena, try path.join(arena, &.{ where.real_folder, spelling }));
    }
    return list.items;
}

fn read(library: *Library, file: []const u8) error{OutOfMemory}!?[]const u8 {
    return std.Io.Dir.cwd().readFileAlloc(library.io, file, library.arena.allocator(), .limited(limits.file_bytes)) catch |err| switch (err) {
        error.OutOfMemory => error.OutOfMemory,
        else => null,
    };
}

/// The path in one uniform spelling.
fn normalizePath(library: *Library, file: []const u8) error{OutOfMemory}![]const u8 {
    const arena = library.arena.allocator();
    const resolved = try path.resolve(arena, &.{file});
    std.mem.replaceScalar(u8, resolved, '\\', '/');
    return std.ascii.allocLowerString(arena, resolved);
}

/// Adds a remark, once.
pub fn remark(library: *Library, words: ?[]const u8) error{OutOfMemory}!void {
    const arena = library.arena.allocator();
    const text_ = words orelse return;
    if (library.past_remarks.contains(text_)) return;
    const kept = try arena.dupe(u8, text_);
    try library.past_remarks.put(arena, kept, {});
    try library.remarks.append(arena, kept);
}

fn wasEdited(library: *Library, text_file: []const u8, compiled_file: []const u8) error{OutOfMemory}!bool {
    if (library.edited.count() > 0 and library.edited.contains(try library.normalizePath(text_file))) return true;
    const cwd = std.Io.Dir.cwd();
    const text_stat = cwd.statFile(library.io, text_file, .{}) catch return false;
    const compiled_stat = cwd.statFile(library.io, compiled_file, .{}) catch return false;
    return text_stat.mtime.nanoseconds - compiled_stat.mtime.nanoseconds > file_pairs.newer_threshold_ns;
}

/// The first candidate that exists, as text or compiled. An extension in the
/// name limits it to that kind.
fn pairOf(library: *Library, bases: []const []const u8, kinds: []const Kind) error{OutOfMemory}!?Pair {
    const arena = library.arena.allocator();
    for (bases) |base| for (kinds) |kind| {
        const extension: []const u8 = for (kinds) |each| {
            if (std.ascii.endsWithIgnoreCase(base, each.text)) break each.text;
            if (std.ascii.endsWithIgnoreCase(base, each.compiled)) break each.compiled;
        } else "";
        const kind_matches = extension.len == 0 or std.mem.eql(u8, extension, kind.text) or std.mem.eql(u8, extension, kind.compiled);
        if (!kind_matches) continue;
        const stem = base[0 .. base.len - extension.len];
        const text_file = try std.mem.concat(arena, u8, &.{ stem, kind.text });
        const compiled_file = try std.mem.concat(arena, u8, &.{ stem, kind.compiled });
        const found: Pair = .{
            .text = try library.read(text_file),
            .compiled = try library.read(compiled_file),
            .stem = stem,
            .edited = false,
            .kind = kind,
        };
        if (found.text == null and found.compiled == null) continue;
        if (found.text == null or found.compiled == null) return found;
        var both = found;
        both.edited = try library.wasEdited(text_file, compiled_file);
        return both;
    };
    return null;
}

/// The show, model, or animation in a real file, paired with its text or
/// compiled counterpart; null if neither can be opened.
pub fn at(library: *Library, file: []const u8) error{OutOfMemory}!?Pair {
    return library.pairOf(&.{file}, &.{ show_kind, model_kind, animation_kind });
}

/// A show; null if not found. The extension `.sf` gives the compiled one
/// alone.
pub fn show(library: *Library, name: []const u8, where: Where) error{OutOfMemory}!?Pair {
    var found = try library.pairOf(try library.candidates(name, where), &.{show_kind}) orelse return null;
    if (std.ascii.endsWithIgnoreCase(name, show_kind.compiled) and found.compiled != null) found.text = null;
    return found;
}

const Found = struct { bytes: []const u8, file: []const u8 };

/// The first candidate that exists, tried as written if it has one of the
/// extensions, else with each in turn.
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

/// An include file; null if not found.
pub fn include(library: *Library, name: []const u8, where: Where) error{OutOfMemory}!?Text {
    const found = try library.open(try library.candidates(name, where), &.{".inc"}) orelse return null;
    return .{ .bytes = found.bytes, .real_folder = path.dirname(found.file) orelse "." };
}

/// The real path of a file to edit. Without an extension: the first that
/// exists of `text_extensions`. With one, the file may be missing, but its
/// folder must exist.
pub fn textFile(library: *Library, name: []const u8, where: Where) error{OutOfMemory}!?[]const u8 {
    const bases = try library.candidates(name, where);
    if (try library.open(bases, &text_extensions)) |found| return found.file;
    for (text_extensions) |extension| {
        if (!std.ascii.endsWithIgnoreCase(name, extension)) continue;
        for (bases) |base| if (library.isFolder(path.dirname(base) orelse ".")) return base;
    }
    return null;
}

pub fn isFolder(library: *const Library, real_path: []const u8) bool {
    var found = std.Io.Dir.cwd().openDir(library.io, real_path, .{}) catch return false;
    found.close(library.io);
    return true;
}

/// The Digistar path of the folder that `name` means from `where`; null if
/// not in our copies.
pub fn resolveDirectory(library: *Library, name: []const u8, where: Where) error{OutOfMemory}!?[]const u8 {
    const arena = library.arena.allocator();
    const top = system_root[0 .. system_root.len - 1];
    if (name.len == 0) return top;
    const now = if (where.directory.len > 0) where.directory else top;
    const full_path = if (isRelative(name)) try std.mem.concat(arena, u8, &.{ now, "/", name }) else name;
    // An alias is a root of its own.
    const root = if (std.mem.findScalar(u8, full_path, ':')) |colon| full_path[0 .. colon + 1] else "";
    const inside = try path.resolveAllocPosix(arena, &.{ if (root.len > 0) "." else "/", std.mem.trimStart(u8, full_path[root.len..], if (root.len > 0) "/" else "") });
    if (std.mem.startsWith(u8, inside, "..")) return null;
    const found = if (std.mem.eql(u8, inside, ".")) root else try std.mem.concat(arena, u8, &.{ root, inside });
    const folder_ = try library.realPath(try std.mem.concat(arena, u8, &.{ found, "/" })) orelse return null;
    return if (library.isFolder(folder_)) found else null;
}

/// The model or animation of that name, loaded once; null if not found or
/// unreadable.
pub fn shape(library: *Library, name: []const u8, where: Where) error{OutOfMemory}!?*const Shape {
    return library.shapeAt(name, where, 0);
}

/// The key in `shapes` for that name; null if the name is not in our copies.
pub fn keyOf(library: *Library, name: []const u8, where: Where) error{OutOfMemory}!?[]const u8 {
    const bases = try library.candidates(name, where);
    return if (bases.len > 0) bases[0] else null;
}

fn shapeAt(library: *Library, name: []const u8, where: Where, depth: usize) error{OutOfMemory}!?*const Shape {
    const bases = try library.candidates(name, where);
    if (bases.len == 0) return null;
    if (library.shapes.get(bases[0])) |known| return known;
    const loaded = try library.load(bases, depth) orelse try library.fallbackShape(bases);
    try library.shapes.put(library.gpa, bases[0], loaded);
    return loaded;
}

fn storeModel(library: *Library, model: Model) error{OutOfMemory}!*Model {
    const slot = try library.arena.allocator().create(Model);
    slot.* = model;
    try library.models.append(library.gpa, slot);
    return slot;
}

/// A shape of one frame, from a file.
fn oneFrameShape(library: *Library, model: Model) error{OutOfMemory}!*const Shape {
    const kept = try library.storeModel(model);
    if (library.correct_stars) (try library.starTable()).correct(kept);
    return library.oneFrame(kept);
}

fn oneFrame(library: *Library, model: *const Model) error{OutOfMemory}!*const Shape {
    const arena = library.arena.allocator();
    const frames = try arena.alloc(?*const Model, 1);
    frames[0] = model;
    const made = try arena.create(Shape);
    made.* = .{ .frames = frames };
    return made;
}

fn load(library: *Library, bases: []const []const u8, depth: usize) error{OutOfMemory}!?*const Shape {
    const arena = library.arena.allocator();
    const found = try library.pairOf(bases, &.{ model_kind, animation_kind }) orelse return null;
    if (std.mem.eql(u8, found.kind.text, model_kind.text)) {
        const joined = try model_join.join(library.gpa, arena, found.name(), found.text, found.compiled, found.edited);
        try library.remark(joined.message);
        return if (joined.model) |model| try library.oneFrameShape(model) else null;
    }
    if (depth >= limits.animation_nesting) return null;
    const joined = try animation_join.join(library.gpa, arena, found.name(), found.text, found.compiled, found.edited);
    try library.remark(joined.message);
    const parsed = joined.animation orelse return null;
    const animation = try arena.create(Animation);
    animation.* = parsed;
    try library.animations.append(library.gpa, animation);
    const frames = try arena.alloc(?*const Model, animation.frameCount());
    switch (animation.frames) {
        .models => |models| for (frames, models) |*frame, *model| {
            frame.* = model;
        },
        .names => |names| for (frames, names) |*frame, frame_name| {
            const one_shape = try library.shapeAt(frame_name, .{ .real_folder = found.realFolder() }, depth + 1);
            frame.* = if (one_shape) |one| (if (one.frames.len > 0) one.frames[0] else null) else null;
        },
    }
    const result = try arena.create(Shape);
    result.* = .{ .frames = frames };
    return result;
}
