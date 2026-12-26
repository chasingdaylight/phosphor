//! What holds for this run: the command line first, then the
//! environment, then the saved settings, then the usual values.
const std = @import("std");
const Library = @import("../show/Library.zig");
const Player = @import("../show/Player.zig");
const Settings = @import("Settings.zig");
const angle = @import("../show/value.zig").angle;

const Site = @This();

pub const Field = Settings.Field;

/// What the command line says.
pub const Given = std.EnumArray(Field, ?[]const u8);
pub const nothing: Given = .initFill(null);

/// Beside the current folder.
pub const usual_dsuser = "../dsuser";
/// The standard object library's copy in the user files.
pub const usual_ad = "dug/1996/ad";
const usual_position: Player.Site = .{ .latitude = 40, .longitude = -84 };

/// As written; empty where nothing is.
values: std.EnumArray(Field, []const u8),
/// Those the command line or the environment decides.
fixed: std.EnumSet(Field),
/// The real folder of the user files.
dsuser: []const u8,
ad: []const u8,
position: Player.Site,
aliases: []const Library.Alias,
/// A place that cannot be read; the usual one is used.
unreadable: ?Field = null,

pub fn of(arena: std.mem.Allocator, settings: *const Settings, environ: *const std.process.Environ.Map, given: Given) error{OutOfMemory}!Site {
    var values: std.EnumArray(Field, []const u8) = .initFill("");
    var fixed: std.EnumSet(Field) = .empty;
    for (std.enums.values(Field)) |field| {
        const outside = given.get(field) orelse environ.get(field.variable()) orelse "";
        if (outside.len > 0) fixed.insert(field);
        values.set(field, if (outside.len > 0) outside else settings.get(field.variable()) orelse "");
    }
    const dsuser = orElse(values.get(.dsuser), usual_dsuser);
    var site: Site = .{
        .values = values,
        .fixed = fixed,
        .dsuser = dsuser,
        .ad = if (values.get(.ad).len > 0) values.get(.ad) else try std.Io.Dir.path.join(arena, &.{ dsuser, usual_ad }),
        .position = usual_position,
        .aliases = try settings.aliases(arena),
    };
    for ([_]Field{ .latitude, .longitude }) |field| {
        const text = values.get(field);
        if (text.len == 0) continue;
        const slot = if (field == .latitude) &site.position.latitude else &site.position.longitude;
        if (readPlace(field, text)) |degrees| slot.* = degrees else site.unreadable = field;
    }
    return site;
}

fn orElse(text: []const u8, usual: []const u8) []const u8 {
    return if (text.len > 0) text else usual;
}

/// Degrees, or `dd:mm:ss`; south and west are negative.
pub fn readPlace(field: Field, text: []const u8) ?f64 {
    const degrees = angle(text) orelse return null;
    const most: f64 = if (field == .latitude) 90 else 180;
    return if (@abs(degrees) <= most) degrees else null;
}
