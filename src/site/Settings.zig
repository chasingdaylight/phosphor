//! The saved settings of the site. The file is like `site_info`, where the
//! Digistar kept its own: `setenv NAME value` lines. Whatever Phosphor does
//! not know there stays as it is.
const std = @import("std");
const beam_constants = @import("../constants/beam.zig");
const limits = @import("../constants/limits.zig");
const scrollback = @import("../constants/scrollback.zig");
const site_constants = @import("../constants/site.zig");
const theater_defaults = @import("../constants/theater.zig").defaults;
const variables = @import("../constants/variables.zig");
const files = @import("../files.zig");
const Library = @import("../show/Library.zig");
const Alias = Library.Alias;
const Source = @import("../sky/catalogs/source.zig").Source;
const Number = @import("../theater/Settings.zig").Number;

const Settings = @This();

/// The settings Phosphor uses, named after their variables.
pub const Field = enum {
    site,
    latitude,
    longitude,
    /// By name, such as `US/Central`; empty for that of this computer.
    time_zone,
    dsuser,
    ad,
    defocus_core,
    defocus_penumbra,
    defocus_share,
    /// Lines of text that the window keeps.
    scrollback,
    theater_diameter,
    theater_tilt,
    theater_rim,
    theater_field,
    theater_light,
    theater_dark,
    theater_bright,
    theater_seat_reflectivity,
    cove_red,
    cove_green,
    cove_blue,
    strobe_taper,
    theater_seats,
    render_fps,
    /// By the name in `Rate`.
    sync_fps,
    /// `true` or `false`.
    sync_dropframe,
    beam_width,
    beam_brightness,
    beam_saturation,
    /// The star catalog, by its name in `Source`.
    stars,
    stars_hyg,
    stars_gaia,
    stars_hipparcos,
    stars_yale,
    /// The serial port of the dial box, such as `COM3`; empty for none.
    dialbox_port,

    pub fn variable(field: Field) []const u8 {
        return switch (field) {
            .site => variables.site,
            .latitude => variables.latitude,
            .longitude => variables.longitude,
            .time_zone => variables.time_zone,
            .dsuser => variables.dsuser,
            .ad => variables.ad,
            .defocus_core => variables.defocus_core,
            .defocus_penumbra => variables.defocus_penumbra,
            .defocus_share => variables.defocus_share,
            .scrollback => variables.scrollback,
            .theater_diameter => variables.theater_diameter,
            .theater_tilt => variables.theater_tilt,
            .theater_rim => variables.theater_rim,
            .theater_field => variables.theater_field,
            .theater_light => variables.theater_light,
            .theater_dark => variables.theater_dark,
            .theater_bright => variables.theater_bright,
            .theater_seat_reflectivity => variables.theater_seat_reflectivity,
            .cove_red => variables.cove_red,
            .cove_green => variables.cove_green,
            .cove_blue => variables.cove_blue,
            .strobe_taper => variables.strobe_taper,
            .theater_seats => variables.theater_seats,
            .render_fps => variables.render_fps,
            .sync_fps => variables.sync_fps,
            .sync_dropframe => variables.sync_dropframe,
            .beam_width => variables.beam_width,
            .beam_brightness => variables.beam_brightness,
            .beam_saturation => variables.beam_saturation,
            .stars => variables.stars,
            .stars_hyg => variables.stars_hyg,
            .stars_gaia => variables.stars_gaia,
            .stars_hipparcos => variables.stars_hipparcos,
            .stars_yale => variables.stars_yale,
            .dialbox_port => variables.dialbox_port,
        };
    }

    /// The value in a new file.
    pub fn defaultValue(field: Field) []const u8 {
        @setEvalBranchQuota(10_000);
        return switch (field) {
            .site => site_constants.name,
            .latitude => site_constants.latitude,
            .longitude => site_constants.longitude,
            .dsuser => site_constants.dsuser,
            .defocus_core => std.fmt.comptimePrint("{d}", .{beam_constants.defocus.core}),
            .defocus_penumbra => std.fmt.comptimePrint("{d}", .{beam_constants.defocus.penumbra}),
            .defocus_share => std.fmt.comptimePrint("{d}", .{100 * beam_constants.defocus.share}),
            .scrollback => std.fmt.comptimePrint("{d}", .{scrollback.default}),
            .theater_diameter => std.fmt.comptimePrint("{d}", .{theater_defaults.diameter}),
            .theater_tilt => std.fmt.comptimePrint("{d}", .{theater_defaults.tilt}),
            .theater_rim => std.fmt.comptimePrint("{d}", .{theater_defaults.rim}),
            .theater_field => std.fmt.comptimePrint("{d}", .{theater_defaults.field}),
            .theater_light => std.fmt.comptimePrint("{d}", .{theater_defaults.light}),
            .theater_dark => std.fmt.comptimePrint("{d}", .{theater_defaults.dark}),
            .theater_bright => std.fmt.comptimePrint("{d}", .{theater_defaults.bright}),
            .theater_seat_reflectivity => std.fmt.comptimePrint("{d}", .{theater_defaults.reflectivity}),
            .cove_red => std.fmt.comptimePrint("{d}", .{theater_defaults.cove_red}),
            .cove_green => std.fmt.comptimePrint("{d}", .{theater_defaults.cove_green}),
            .cove_blue => std.fmt.comptimePrint("{d}", .{theater_defaults.cove_blue}),
            .strobe_taper => std.fmt.comptimePrint("{d}", .{theater_defaults.taper}),
            .theater_seats => @tagName(theater_defaults.seats),
            .render_fps => std.fmt.comptimePrint("{d}", .{theater_defaults.render_fps}),
            .sync_fps => @tagName(theater_defaults.sync_fps),
            .sync_dropframe => if (theater_defaults.sync_dropframe) "true" else "false",
            .beam_width => std.fmt.comptimePrint("{d}", .{theater_defaults.beam}),
            .beam_brightness => std.fmt.comptimePrint("{d}", .{theater_defaults.brightness}),
            .beam_saturation => std.fmt.comptimePrint("{d}", .{theater_defaults.saturation}),
            .stars => @tagName(site_constants.stars),
            .time_zone => site_constants.time_zone,
            // Without a folder, only the built-in objects are used; without a
            // port, there is no dial box.
            .ad, .stars_hyg, .stars_gaia, .stars_hipparcos, .stars_yale, .dialbox_port => "",
        };
    }
};

/// The setting for the file of a star catalog; null for the built-in one.
pub fn starFile(source: Source) ?Field {
    return switch (source) {
        .sao => null,
        .hyg => .stars_hyg,
        .gaia => .stars_gaia,
        .hipparcos => .stars_hipparcos,
        .yale => .stars_yale,
    };
}

/// The setting for a number of the theater.
pub fn theaterField(number: Number) Field {
    return switch (number) {
        .diameter => .theater_diameter,
        .tilt => .theater_tilt,
        .rim => .theater_rim,
        .field => .theater_field,
        .light => .theater_light,
        .dark => .theater_dark,
        .bright => .theater_bright,
        .reflectivity => .theater_seat_reflectivity,
        .cove_red => .cove_red,
        .cove_green => .cove_green,
        .cove_blue => .cove_blue,
        .taper => .strobe_taper,
        .beam => .beam_width,
        .brightness => .beam_brightness,
        .saturation => .beam_saturation,
        .render_fps => .render_fps,
    };
}

const Line = union(enum) {
    variable: struct { name: []const u8, value: []const u8 },
    other: []const u8,
};

pub const file_name = "site_info";

arena: std.mem.Allocator,
lines: std.ArrayList(Line) = .empty,

/// For a site that has no file yet.
pub fn initDefaults(arena: std.mem.Allocator) error{OutOfMemory}!Settings {
    var settings: Settings = .{ .arena = arena };
    for (std.enums.values(Field)) |field| try settings.set(field.variable(), field.defaultValue());
    return settings;
}

/// Null if the file does not exist.
pub fn load(arena: std.mem.Allocator, io: std.Io, file: []const u8) !?Settings {
    const bytes = std.Io.Dir.cwd().readFileAlloc(io, file, arena, .limited(limits.settings_bytes)) catch |err| switch (err) {
        error.FileNotFound => return null,
        else => return err,
    };
    return try parse(arena, bytes);
}

pub fn save(settings: *const Settings, io: std.Io, file: []const u8) !void {
    return files.saveFrom(io, file, settings, .make);
}

pub fn parse(arena: std.mem.Allocator, bytes: []const u8) error{OutOfMemory}!Settings {
    var settings: Settings = .{ .arena = arena };
    var each = std.mem.splitScalar(u8, std.mem.trimEnd(u8, bytes, "\r\n"), '\n');
    while (each.next()) |raw| {
        const line = std.mem.trimEnd(u8, raw, "\r");
        if (bytes.len == 0) break;
        try settings.lines.append(arena, try parseVariable(arena, line) orelse .{ .other = line });
    }
    return settings;
}

fn parseVariable(arena: std.mem.Allocator, line: []const u8) error{OutOfMemory}!?Line {
    const blank = " \t";
    var words = std.mem.tokenizeAny(u8, line, blank);
    if (!std.mem.eql(u8, words.next() orelse return null, "setenv")) return null;
    const name = words.next() orelse return null;
    return .{ .variable = .{ .name = name, .value = try unquote(arena, std.mem.trim(u8, words.rest(), blank)) } };
}

/// The first word of `text`, as the shell reads it.
fn unquote(arena: std.mem.Allocator, text: []const u8) error{OutOfMemory}![]const u8 {
    var made: std.ArrayList(u8) = .empty;
    var quote: ?u8 = null;
    for (text) |char| {
        if (quote) |open| {
            if (char == open) quote = null else try made.append(arena, char);
        } else switch (char) {
            '\'', '"' => quote = char,
            ' ', '\t' => break,
            else => try made.append(arena, char),
        }
    }
    return made.items;
}

pub fn write(settings: *const Settings, out: *std.Io.Writer) std.Io.Writer.Error!void {
    for (settings.lines.items) |line| switch (line) {
        .other => |text| try out.print("{s}\n", .{text}),
        .variable => |it| {
            try out.print("setenv {s} '", .{it.name});
            for (it.value) |char| {
                if (char == '\'') try out.writeAll("'\"'\"'") else if (char >= ' ') try out.writeByte(char);
            }
            try out.writeAll("'\n");
        },
    };
}

/// Null if unset or empty. The last line counts.
pub fn get(settings: *const Settings, name: []const u8) ?[]const u8 {
    var found: ?[]const u8 = null;
    for (settings.lines.items) |line| {
        if (line == .variable and std.mem.eql(u8, line.variable.name, name)) found = line.variable.value;
    }
    return if (found) |value| (if (value.len > 0) value else null) else null;
}

/// Where to download a star catalog, in this order. The file may replace the
/// usual places with others, separated by blanks:
/// `setenv PHOSPHOR_STARS_HYG_MIRRORS 'https://... https://...'`.
pub fn mirrors(settings: *const Settings, arena: std.mem.Allocator, source: Source) error{OutOfMemory}![]const []const u8 {
    const field = starFile(source) orelse return source.mirrors();
    const custom = settings.get(try arena.print("{s}{s}", .{ field.variable(), variables.mirrors_suffix })) orelse return source.mirrors();
    var list: std.ArrayList([]const u8) = .empty;
    var each = std.mem.tokenizeAny(u8, custom, " \t");
    while (each.next()) |address| try list.append(arena, address);
    return if (list.items.len > 0) list.items else source.mirrors();
}

/// An empty value removes the variable.
pub fn set(settings: *Settings, name: []const u8, value: []const u8) error{OutOfMemory}!void {
    const line: Line = .{ .variable = .{ .name = try settings.arena.dupe(u8, name), .value = try settings.arena.dupe(u8, value) } };
    var placed = value.len == 0;
    var at: usize = 0;
    while (at < settings.lines.items.len) {
        const old = settings.lines.items[at];
        if (old != .variable or !std.mem.eql(u8, old.variable.name, name)) {
            at += 1;
        } else if (placed) {
            _ = settings.lines.orderedRemove(at);
        } else {
            settings.lines.items[at] = line;
            placed = true;
            at += 1;
        }
    }
    if (!placed) try settings.lines.append(settings.arena, line);
}

/// True for a variable that stands for a folder in names used by shows: `obj`
/// for `obj:`.
pub fn isAlias(name: []const u8, value: []const u8) bool {
    for (variables.prefixes) |prefix| if (std.mem.startsWith(u8, name, prefix)) return false;
    return value.len > 0 and (value[0] == '/' or (value.len > 2 and value[1] == ':'));
}

pub fn aliases(settings: *const Settings, arena: std.mem.Allocator) error{OutOfMemory}![]const Alias {
    var list: std.ArrayList(Alias) = .empty;
    for (settings.lines.items) |line| {
        if (line == .variable and isAlias(line.variable.name, line.variable.value)) try list.append(arena, .{ .name = line.variable.name, .folder = line.variable.value });
    }
    return list.items;
}

/// Replaces all of them.
pub fn setAliases(settings: *Settings, list: []const Alias) error{OutOfMemory}!void {
    var at: usize = 0;
    while (at < settings.lines.items.len) {
        const line = settings.lines.items[at];
        const kept = line != .variable or !isAlias(line.variable.name, line.variable.value) or for (list) |alias| {
            if (std.mem.eql(u8, alias.name, line.variable.name)) break true;
        } else false;
        if (kept) at += 1 else _ = settings.lines.orderedRemove(at);
    }
    for (list) |alias| try settings.set(alias.name, alias.folder);
}
