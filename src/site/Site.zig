//! What holds for this run: the command line first, then the
//! environment, then the saved settings, then the usual values.
const std = @import("std");
const Library = @import("../show/Library.zig");
const Player = @import("../show/Player.zig");
const Settings = @import("Settings.zig");
const Sky = @import("../sky/Sky.zig");
const Kernels = Sky.Kernels;
const angle = @import("../show/value.zig").angle;

const Site = @This();

pub const Field = Settings.Field;

/// What the command line says.
pub const Given = std.EnumArray(Field, ?[]const u8);
pub const nothing: Given = .initFill(null);

/// As written; empty where nothing is.
values: std.EnumArray(Field, []const u8),
/// Those the command line or the environment decides.
fixed: std.EnumSet(Field),
/// The real folder of the user files.
dsuser: []const u8,
ad: []const u8,
position: Player.Site,
aliases: []const Library.Alias,
/// Where the places of the planets come from.
source: Sky.Source,
/// SPICE kernels by their real paths, in the order to furnish them.
kernels: []const []const u8,
/// What cannot be read; the usual value is used.
unreadable: ?Field = null,

pub fn of(arena: std.mem.Allocator, settings: *const Settings, environ: *const std.process.Environ.Map, given: Given) error{OutOfMemory}!Site {
    var values: std.EnumArray(Field, []const u8) = .initFill("");
    var fixed: std.EnumSet(Field) = .empty;
    for (std.enums.values(Field)) |field| {
        const outside = given.get(field) orelse environ.get(field.variable()) orelse "";
        if (outside.len > 0) fixed.insert(field);
        values.set(field, if (outside.len > 0) outside else settings.get(field.variable()) orelse "");
    }
    const dsuser = orUsual(&values, .dsuser);
    var site: Site = .{
        .values = values,
        .fixed = fixed,
        .dsuser = dsuser,
        .ad = try real(arena, orUsual(&values, .ad), dsuser),
        .position = .{ .latitude = usualPlace(.latitude), .longitude = usualPlace(.longitude) },
        .aliases = try settings.aliases(arena),
        .source = comptime std.meta.stringToEnum(Sky.Source, Field.usual(.ephemeris)).?,
        .kernels = try realList(arena, values.get(.kernels), dsuser),
    };
    const source = orUsual(&values, .ephemeris);
    if (std.meta.stringToEnum(Sky.Source, source)) |known| site.source = known else site.unreadable = .ephemeris;
    for ([_]Field{ .latitude, .longitude }) |field| {
        const text = values.get(field);
        if (text.len == 0) continue;
        const slot = if (field == .latitude) &site.position.latitude else &site.position.longitude;
        if (readPlace(field, text)) |degrees| slot.* = degrees else site.unreadable = field;
    }
    return site;
}

/// For a program without the window: the settings are read from
/// `file`, if there is one.
pub fn fromFile(arena: std.mem.Allocator, io: std.Io, environ: *const std.process.Environ.Map, given: Given, file: ?[]const u8) !Site {
    const saved: ?Settings = if (file) |name| try Settings.load(arena, io, name) else null;
    const settings: Settings = saved orelse try .usual(arena);
    return .of(arena, &settings, environ, given);
}

/// The real folder for a path that may be the Digistar's, `/dsuser/...`.
pub fn real(arena: std.mem.Allocator, path: []const u8, dsuser: []const u8) error{OutOfMemory}![]const u8 {
    const root = Library.system_root;
    if (std.ascii.eqlIgnoreCase(path, root[0 .. root.len - 1])) return dsuser;
    if (!std.ascii.startsWithIgnoreCase(path, root)) return path;
    return std.Io.Dir.path.join(arena, &.{ dsuser, path[root.len..] });
}

/// The files of a list written as one text.
pub fn realList(arena: std.mem.Allocator, text: []const u8, dsuser: []const u8) error{OutOfMemory}![]const []const u8 {
    var list: std.ArrayList([]const u8) = .empty;
    var each = std.mem.tokenizeScalar(u8, text, Kernels.separator);
    while (each.next()) |raw| {
        const file = std.mem.trim(u8, raw, " \t");
        if (file.len > 0) try list.append(arena, try real(arena, file, dsuser));
    }
    return list.items;
}

/// The kernels to take the planets from; null for the built-in
/// theories. What is wrong with them is in their `problems`.
pub fn furnish(site: *const Site, gpa: std.mem.Allocator, io: std.Io) error{OutOfMemory}!?Kernels {
    if (site.source != .spice) return null;
    var kernels: Kernels = .init(gpa, io);
    errdefer kernels.deinit();
    for (site.kernels) |file| try kernels.furnish(file);
    return kernels;
}

/// What is wrong with the values, in words; null if nothing is.
pub fn complaint(site: *const Site, arena: std.mem.Allocator) error{OutOfMemory}!?[]const u8 {
    if (site.unreadable) |field| return try arena.print("{s} cannot be \"{s}\"; the usual value is used.", .{ field.variable(), site.values.get(field) });
    if (site.source == .spice and site.kernels.len == 0) return "No SPICE kernels are listed; the planets go by the built-in theories.";
    return null;
}

/// The field that an option of the command line gives a value.
pub fn option(arg: []const u8) ?Field {
    if (!std.mem.startsWith(u8, arg, "--")) return null;
    const field = std.meta.stringToEnum(Field, arg[2..]) orelse return null;
    return switch (field) {
        .dsuser, .ad, .ephemeris, .kernels => field,
        // `--site` is the place, two numbers.
        .site, .latitude, .longitude => null,
    };
}

fn orUsual(values: *const std.EnumArray(Field, []const u8), field: Field) []const u8 {
    const text = values.get(field);
    return if (text.len > 0) text else field.usual();
}

fn usualPlace(field: Field) f64 {
    return readPlace(field, field.usual()).?;
}

/// Degrees, or `dd:mm:ss`; south and west are negative.
pub fn readPlace(field: Field, text: []const u8) ?f64 {
    const degrees = angle(text) orelse return null;
    const most: f64 = if (field == .latitude) 90 else 180;
    return if (@abs(degrees) <= most) degrees else null;
}
