//! `phosphor [SHOW] [options]`: opens the operator window.
const std = @import("std");
const limits = @import("../constants/limits.zig");
const link_name = @import("../constants/link.zig").name;
const sysinfo = @import("builtin");
const run_window = if (sysinfo.target.os.tag == .windows) @import("../gui/run.zig").run else unavailable;
const tone = @import("../render/tone.zig");
const Settings = @import("../site/Settings.zig");
const Site = @import("../site/Site.zig");
const Slots = @import("../sky/Slots.zig");
const places = @import("../site/places.zig");
const Number = @import("../theater/Settings.zig").Number;
const seating = @import("../theater/seating.zig");

/// Files kept across runs; null for nowhere.
pub const Files = struct {
    history: ?[]const u8,
    settings: ?[]const u8,
    planets: ?[]const u8,
    time_zones: ?[]const u8,
};

/// What fills the window.
pub const Full = enum { none, dome, audience };

pub const usage =
    \\usage: phosphor [SHOW.sfa] [--dsuser DIR] [--ad DIR] [--site LAT LON]
    \\           [--exposure E] [--white] [--dome N] [--cpu]
    \\           [--theater DIAMETER TILT RIM] [--seats rows|rings|none]
    \\           [--beam PERCENT]
    \\           [--shot OUT.png [--size W H] [--at S] [--type TEXT]
    \\           [--full dome|audience] [--look HEADING PITCH]]
    \\  Opens the operator window. --dsuser is the folder of the user
    \\  files; without it PHOSPHOR_DSUSER, the saved settings (File,
    \\  Settings), or ../dsuser. --dome is the size the dome master is
    \\  drawn at (default 2048), --theater the theater dome in meters and degrees, --beam
    \\  the thickness of the lines in percent, --exposure their
    \\  brightness, 1 for 100 percent; without them what View, Theater
    \\  saved. --shot draws the window
    \\  at --at seconds, after typing TEXT, into a file instead of opening
    \\  it.
    \\
;

pub const Shot = struct { file: []const u8, width: u32 = 1920, height: u32 = 1017, at: f64 = 0, text: []const u8 = "", full: Full = .none, look: ?[2]f64 = null };

pub const Options = struct {
    show: ?[]const u8 = null,
    given: Site.Given = Site.nothing,
    look: tone.Look = .{},
    gpu: bool = true,
    /// The name the renderer is found by. For tests, a different one lets two
    /// windows run side by side.
    link: []const u8 = link_name,
    /// Dome master size in pixels.
    dome: u32 = 2048,
    shot: ?Shot = null,

    /// Sets the nearest allowed value.
    fn setTheater(options: *Options, arena: std.mem.Allocator, number: Number, value: f64) error{OutOfMemory}!void {
        options.given.set(Settings.theaterField(number), try arena.print("{d}", .{number.clamp(value)}));
    }
};

const ParseError = error{ MissingValue, BadNumber, UnknownOption };

const Reader = struct {
    args: []const []const u8,
    at: usize = 0,

    fn next(reader: *Reader) ?[]const u8 {
        if (reader.at == reader.args.len) return null;
        defer reader.at += 1;
        return reader.args[reader.at];
    }

    fn value(reader: *Reader) ParseError![]const u8 {
        return reader.next() orelse error.MissingValue;
    }

    fn number(reader: *Reader) ParseError!f64 {
        const found = std.fmt.parseFloat(f64, try reader.value()) catch return error.BadNumber;
        return if (std.math.isFinite(found)) found else error.BadNumber;
    }

    fn pixels(reader: *Reader) ParseError!u32 {
        return @intFromFloat(std.math.clamp(try reader.number(), 64, limits.picture));
    }
};

fn parse(arena: std.mem.Allocator, args: []const []const u8) (ParseError || error{OutOfMemory})!Options {
    var options: Options = .{};
    var shot: Shot = .{ .file = "" };
    var reader: Reader = .{ .args = args };
    while (reader.next()) |arg| {
        if (Site.option(arg)) |field| {
            options.given.set(field, try reader.value());
        } else if (std.mem.eql(u8, arg, "--site")) {
            for ([_]Site.Field{ .latitude, .longitude }) |field| {
                const text = try reader.value();
                if (Site.readPlace(field, text) == null) return error.BadNumber;
                options.given.set(field, text);
            }
        } else if (std.mem.eql(u8, arg, "--exposure")) {
            try options.setTheater(arena, .brightness, 100 * try reader.number());
        } else if (std.mem.eql(u8, arg, "--white")) {
            try options.setTheater(arena, .saturation, 0);
        } else if (std.mem.eql(u8, arg, "--shot")) {
            shot.file = try reader.value();
        } else if (std.mem.eql(u8, arg, "--size")) {
            shot.width = try reader.pixels();
            shot.height = try reader.pixels();
        } else if (std.mem.eql(u8, arg, "--dome")) {
            options.dome = try reader.pixels();
        } else if (std.mem.eql(u8, arg, "--cpu")) {
            options.gpu = false;
        } else if (std.mem.eql(u8, arg, "--link")) {
            options.link = try reader.value();
        } else if (std.mem.eql(u8, arg, "--theater")) {
            for ([_]Number{ .diameter, .tilt, .rim }) |number| try options.setTheater(arena, number, try reader.number());
        } else if (std.mem.eql(u8, arg, "--seats")) {
            const text = try reader.value();
            if (std.meta.stringToEnum(seating.Plan, text) == null) return error.UnknownOption;
            options.given.set(.theater_seats, text);
        } else if (std.mem.eql(u8, arg, "--beam")) {
            try options.setTheater(arena, .beam, try reader.number());
        } else if (std.mem.eql(u8, arg, "--full")) {
            shot.full = std.meta.stringToEnum(Full, try reader.value()) orelse return error.UnknownOption;
        } else if (std.mem.eql(u8, arg, "--look")) {
            shot.look = .{ try reader.number(), try reader.number() };
        } else if (std.mem.eql(u8, arg, "--at")) {
            shot.at = try reader.number();
        } else if (std.mem.eql(u8, arg, "--type")) {
            shot.text = try reader.value();
        } else if (std.mem.startsWith(u8, arg, "-") or options.show != null) {
            return error.UnknownOption;
        } else options.show = arg;
    }
    if (shot.file.len > 0) options.shot = shot;
    return options;
}

/// True if the arguments are for the window, not a subcommand.
pub fn wanted(args: []const []const u8) bool {
    if (args.len == 0) return true;
    if (std.mem.eql(u8, args[0], "--help")) return false;
    return std.mem.startsWith(u8, args[0], "--") or std.ascii.endsWithIgnoreCase(args[0], ".sfa") or std.ascii.endsWithIgnoreCase(args[0], ".sf");
}

pub fn run(init: std.process.Init, out: *std.Io.Writer, args: []const []const u8) !void {
    const arena = init.arena.allocator();
    const options = parse(arena, args) catch |err| {
        try out.print("{t}\n", .{err});
        return out.writeAll(usage);
    };
    return run_window(init, out, options, .{
        .history = try places.state(arena, init.environ_map, "history.txt"),
        .time_zones = try places.state(arena, init.environ_map, places.time_zones),
        .settings = try places.besideProgram(arena, init.io, Settings.file_name),
        .planets = try places.besideProgram(arena, init.io, Slots.file_name),
    });
}

fn unavailable(_: std.process.Init, out: *std.Io.Writer, _: Options, _: Files) !void {
    try out.writeAll("The window needs Windows for now; `phosphor play` works here.\n");
}

test "window options" {
    var state: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer state.deinit();
    const arena = state.allocator();
    const options = try parse(arena, &.{ "main.sfa", "--site", "30", "-95", "--shot", "a.png", "--at", "2", "--exposure", "0.5", "--theater", "20", "10", "3.5", "--beam", "9000" });
    try std.testing.expectEqualStrings("main.sfa", options.show.?);
    try std.testing.expectEqualStrings("-95", options.given.get(.longitude).?);
    try std.testing.expectEqual(@as(f64, 2), options.shot.?.at);
    try std.testing.expectEqualStrings("50", options.given.get(.beam_brightness).?);
    try std.testing.expectEqualStrings("3.5", options.given.get(.theater_rim).?);
    try std.testing.expectEqualStrings("500", options.given.get(.beam_width).?);
    try std.testing.expect(options.given.get(.theater_light) == null);
    try std.testing.expectError(error.UnknownOption, parse(arena, &.{"--rot"}));
    try std.testing.expect(!wanted(&.{ "play", "x" }));
}
