//! The settings in effect for this run: the command line first, then the
//! environment, the saved settings, and the usual values.
const std = @import("std");
const beam_constants = @import("../constants/beam.zig");
const lines_kept = @import("../constants/scrollback.zig");
const Library = @import("../show/Library.zig");
const Player = @import("../show/Player.zig");
const Settings = @import("Settings.zig");
const Zones = @import("tz/Zones.zig");
const places = @import("places.zig");
const port_name = @import("../dial_box/port_name.zig");
const Defocus = @import("../render/beam.zig").Defocus;
const angle = @import("../show/value.zig").angle;
const Source = @import("../sky/catalogs/source.zig").Source;
const TheaterSettings = @import("../theater/Settings.zig");
const seating = @import("../theater/seating.zig");
const Rate = @import("../show/frame_rate.zig").Rate;

const Site = @This();

pub const Field = Settings.Field;

/// Values from the command line.
pub const Given = std.EnumArray(Field, ?[]const u8);
pub const nothing: Given = .initFill(null);

/// As written; empty if not set.
values: std.EnumArray(Field, []const u8),
/// Fields set by the command line or the environment.
fixed: std.EnumSet(Field),
/// The real folder of the user files.
dsuser: []const u8,
/// Empty for only the built-in objects.
ad: []const u8,
position: Player.Site,
aliases: []const Library.Alias,
/// The beam of an object fully out of focus.
defocus: Defocus = .{},
/// Lines of text that the window keeps.
scrollback: usize = lines_kept.usual,
/// The theater and the projector beam.
theater: TheaterSettings = .{},
stars: Library.StarChoice = .{},
/// The serial port of the dial box; empty for none.
dialbox_port: []const u8 = "",
/// A field that cannot be read; its usual value is used.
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
    };
    if (std.meta.stringToEnum(Source, orUsual(&values, .stars))) |source| {
        site.stars = .{ .source = source, .file = if (Settings.starFile(source)) |field| values.get(field) else "" };
    } else site.unreadable = .stars;
    for ([_]Field{ .defocus_core, .defocus_penumbra, .defocus_share }) |field| {
        const number = readDefocus(field, orUsual(&values, field)) orelse {
            site.unreadable = field;
            continue;
        };
        switch (field) {
            .defocus_core => site.defocus.core = number,
            .defocus_penumbra => site.defocus.penumbra = number,
            else => site.defocus.share = number / 100,
        }
    }
    if (readScrollback(orUsual(&values, .scrollback))) |lines| site.scrollback = lines else site.unreadable = .scrollback;
    for (std.enums.values(TheaterSettings.Number)) |number| {
        const field = Settings.theaterField(number);
        if (number.read(orUsual(&values, field))) |value| number.in(&site.theater).* = value else site.unreadable = field;
    }
    if (std.meta.stringToEnum(seating.Plan, orUsual(&values, .theater_seats))) |plan| site.theater.seats = plan else site.unreadable = .theater_seats;
    if (std.meta.stringToEnum(Rate, orUsual(&values, .sync_fps))) |rate| site.theater.sync_fps = rate else site.unreadable = .sync_fps;
    if (readBool(orUsual(&values, .sync_dropframe))) |drops| site.theater.sync_dropframe = drops else site.unreadable = .sync_dropframe;
    const port = values.get(.dialbox_port);
    if (port.len > 0) {
        if (port_name.parse(port) != null) site.dialbox_port = port else site.unreadable = .dialbox_port;
    }
    for ([_]Field{ .latitude, .longitude }) |field| {
        const text = values.get(field);
        if (text.len == 0) continue;
        const slot = if (field == .latitude) &site.position.latitude else &site.position.longitude;
        if (readPlace(field, text)) |degrees| slot.* = degrees else site.unreadable = field;
    }
    return site;
}

/// For a program without the window: reads the settings from `file`, if there
/// is one.
pub fn fromFile(arena: std.mem.Allocator, io: std.Io, environ: *const std.process.Environ.Map, given: Given, file: ?[]const u8) !Site {
    const saved: ?Settings = if (file) |name| try Settings.load(arena, io, name) else null;
    const settings: Settings = saved orelse try .usual(arena);
    var site: Site = try .of(arena, &settings, environ, given);
    const zones: Zones = try .load(arena, io, try places.state(arena, environ, places.time_zones));
    try site.settle(arena, &zones);
    return site;
}

/// True for the time zone of this computer, whether named or empty.
pub fn followsSystem(time_zone: []const u8) bool {
    return time_zone.len == 0 or std.ascii.eqlIgnoreCase(time_zone, comptime Field.usual(.time_zone));
}

/// Finds the time zone; until then it is that of this computer.
pub fn settle(site: *Site, arena: std.mem.Allocator, zones: *const Zones) error{OutOfMemory}!void {
    const name = site.values.get(.time_zone);
    if (site.unreadable == .time_zone) site.unreadable = null;
    site.position.zone = .computer;
    if (followsSystem(name)) return;
    if (try zones.find(arena, name)) |zone| site.position.zone = .{ .named = zone } else site.unreadable = .time_zone;
}

/// The real folder for a path that may be a Digistar one, `/dsuser/...`.
pub fn real(arena: std.mem.Allocator, path: []const u8, dsuser: []const u8) error{OutOfMemory}![]const u8 {
    const root = Library.system_root;
    if (std.ascii.eqlIgnoreCase(path, root[0 .. root.len - 1])) return dsuser;
    if (!std.ascii.startsWithIgnoreCase(path, root)) return path;
    return std.Io.Dir.path.join(arena, &.{ dsuser, path[root.len..] });
}

/// Describes what is wrong with the values; null if nothing is.
pub fn complaint(site: *const Site, arena: std.mem.Allocator) error{OutOfMemory}!?[]const u8 {
    if (site.unreadable) |field| return try arena.print("{s} cannot be \"{s}\"; the usual value is used.", .{ field.variable(), site.values.get(field) });
    return null;
}

/// The field that a command line option sets.
pub fn option(arg: []const u8) ?Field {
    if (!std.mem.startsWith(u8, arg, "--")) return null;
    const field = std.meta.stringToEnum(Field, arg[2..]) orelse return null;
    return switch (field) {
        .dsuser, .ad => field,
        // `--site` is the place, as two numbers.
        .site, .latitude, .longitude, .time_zone, .defocus_core, .defocus_penumbra, .defocus_share, .scrollback => null,
        .stars, .stars_hyg, .stars_gaia, .stars_hipparcos, .stars_yale, .dialbox_port => null,
        // These have options of their own.
        .theater_diameter, .theater_tilt, .theater_rim, .theater_field, .theater_light, .theater_dark, .theater_bright, .theater_seat_reflectivity, .cove_red, .cove_green, .cove_blue, .strobe_taper, .theater_seats, .render_fps, .sync_fps, .sync_dropframe, .beam_width, .beam_brightness, .beam_saturation => null,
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

/// Null if it is neither `true` nor `false`.
fn readBool(text: []const u8) ?bool {
    if (std.ascii.eqlIgnoreCase(text, "true")) return true;
    return if (std.ascii.eqlIgnoreCase(text, "false")) false else null;
}

/// Null if it is not a whole number or is out of range.
pub fn readScrollback(text: []const u8) ?usize {
    const lines = std.fmt.parseInt(usize, text, 10) catch return null;
    return if (lines >= lines_kept.range[0] and lines <= lines_kept.range[1]) lines else null;
}

/// As written: the share is in percent. Null if it is not a number or is out
/// of range.
pub fn readDefocus(field: Field, text: []const u8) ?f32 {
    const number = std.fmt.parseFloat(f32, text) catch return null;
    const least: f32, const most: f32 = switch (field) {
        .defocus_core => beam_constants.defocus.core_range,
        .defocus_penumbra => beam_constants.defocus.penumbra_range,
        else => .{ 100 * beam_constants.defocus.share_range[0], 100 * beam_constants.defocus.share_range[1] },
    };
    return if (number >= least and number <= most) number else null;
}
