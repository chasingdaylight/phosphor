//! Keeps the settings and planets of the site while the window is open:
//! their dialogs, their files, and the effects of a change.
const std = @import("std");
const App = @import("App.zig");
const Files = @import("../cli/gui.zig").Files;
const Form = @import("Form.zig");
const PlanetEditor = @import("PlanetEditor.zig");
const SettingsDialog = @import("SettingsDialog.zig");
const TheaterDialog = @import("TheaterDialog.zig");
const Window = @import("Window.zig");
const Settings = @import("../site/Settings.zig");
const Site = @import("../site/Site.zig");
const Update = @import("../site/tz/Update.zig");
const Zones = @import("../site/tz/Zones.zig");
const Slots = @import("../sky/Slots.zig");
const DialBox = @import("../dial_box/Reader.zig");
const asked_every: f64 = @floatFromInt(@import("../constants/time_zone_data.zig").check_interval.toSeconds());
const Number = @import("../theater/Settings.zig").Number;
const version = @import("build_options").version;

const Preferences = @This();

gpa: std.mem.Allocator,
arena: std.mem.Allocator,
io: std.Io,
environ: *const std.process.Environ.Map,
given: Site.CommandLineValues,
/// Null if there is no place for one.
file: ?[]const u8,
settings: Settings,
site: Site,
/// Why the file could not be read; it is then not overwritten.
unread: ?anyerror = null,
/// There is no file yet.
new: bool = false,
/// The time zones of the world.
zones: Zones,
zones_update: Update,
/// When to look for newer ones again, in seconds since the start of 1970: at
/// midnight, site time, once the program has run for a day.
zones_due: f64 = std.math.inf(f64),
/// The operator's asteroids and comets.
slots: Slots,
/// Their file; null if there is no place for one.
slots_file: ?[]const u8,
dialog: SettingsDialog = .{},
editor: PlanetEditor = .{},
theater: TheaterDialog = .{},
/// Reads the dial box, if the settings name its port.
dial_box: DialBox = .{},

pub fn init(gpa: std.mem.Allocator, arena: std.mem.Allocator, io: std.Io, environ: *const std.process.Environ.Map, given: Site.CommandLineValues, files: Files) error{OutOfMemory}!Preferences {
    var settings: Settings = try .initDefaults(arena);
    var unread: ?anyerror = null;
    var new = false;
    const file = files.settings;
    if (file) |name| {
        if (Settings.load(arena, io, name)) |found| {
            if (found) |saved| settings = saved else new = true;
        } else |err| unread = err;
    }
    var site: Site = try .of(arena, &settings, environ, given);
    const zones: Zones = try .load(arena, io, files.time_zones);
    try site.resolveTimeZone(arena, &zones);
    const slots: Slots = if (files.planets) |name| try .load(arena, io, name) else .{};
    const update_zones: Update = .{ .gpa = gpa, .io = io, .file = files.time_zones, .version = zones.version };
    return .{ .zones = zones, .zones_update = update_zones, .slots = slots, .slots_file = files.planets, .gpa = gpa, .arena = arena, .io = io, .environ = environ, .given = given, .file = file, .settings = settings, .site = site, .unread = unread, .new = new };
}

pub fn close(preferences: *Preferences) void {
    preferences.dial_box.stop();
    preferences.zones_update.stop();
    preferences.dialog.close();
    preferences.editor.form.close();
    // Nobody is left to tell if it fails.
    const changed = preferences.takeTheater() catch false;
    preferences.theater.form.close();
    const file = preferences.file orelse return;
    if (changed and preferences.unread == null) preferences.settings.save(preferences.io, file) catch {};
}

/// Writes the file the first time, looks for newer time zones, and reads the
/// dial box, which then turns the dials of `app`. A failed write is reported
/// only when something is changed. `preferences` and `app` must not move
/// from then on.
pub fn begin(preferences: *Preferences, app: *App) void {
    preferences.dial_box.start(&app.dial_input);
    preferences.dial_box.setPort(preferences.site.dialbox_port);
    preferences.zones_update.start();
    preferences.zones_due = preferences.midnightAfter(preferences.seconds() + asked_every);
    if (preferences.new) preferences.settings.save(preferences.io, preferences.file.?) catch {};
    preferences.new = false;
}

/// Reports problems with the settings in the command window.
pub fn complain(preferences: *const Preferences, app: *App) error{OutOfMemory}!void {
    if (preferences.unread) |err| try app.console.appendOutput(.problem, try preferences.arena.print("Cannot read {s}: {t}", .{ preferences.file.?, err }));
    if (try preferences.site.errorMessage(preferences.arena)) |words| try app.console.appendOutput(.problem, words);
    if (preferences.slots.problem) |problem| try app.console.appendOutput(.problem, try preferences.arena.print("{f}", .{problem}));
    if (!preferences.isFolder(preferences.site.dsuser)) {
        try app.console.appendOutput(.problem, try preferences.arena.print("No folder {s} with the user files; set it in File, Settings, or with --dsuser.", .{preferences.site.dsuser}));
    } else if (preferences.site.ad.len > 0 and !preferences.isFolder(preferences.site.ad)) {
        try app.console.appendOutput(.problem, try preferences.arena.print("No folder {s} with the object library (ad:); set it in File, Settings, or with --ad.", .{preferences.site.ad}));
    }
}

fn isFolder(preferences: *const Preferences, path: []const u8) bool {
    var found = std.Io.Dir.cwd().openDir(preferences.io, path, .{}) catch return false;
    found.close(preferences.io);
    return true;
}

const program = "Phosphor v" ++ version;

/// Sets the title: the program, its version, and the site.
pub fn title(preferences: *const Preferences, window: *Window) error{OutOfMemory}!void {
    const name = preferences.site.values.get(.site);
    const words = if (name.len > 0) try preferences.arena.print(program ++ " - {s}", .{name}) else program;
    window.setTitle(std.unicode.utf8ToUtf16LeAllocZ(preferences.arena, words) catch return);
}

pub fn openSettings(preferences: *Preferences, window: *Window) error{OutOfMemory}!void {
    preferences.dialog.open(preferences.gpa, preferences.arena, preferences.io, preferences.environ, window.handle, window.scale(), &preferences.settings, &preferences.site, &preferences.zones, &preferences.dial_box, preferences.file) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.WindowSystem => {},
    };
}

pub fn openPlanets(preferences: *Preferences, window: *Window) error{OutOfMemory}!void {
    preferences.editor.open(preferences.arena, window.handle, window.scale(), &preferences.slots, preferences.slots_file) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.WindowSystem => {},
    };
}

pub fn openTheater(preferences: *Preferences, window: *Window, app: *const App) error{OutOfMemory}!void {
    preferences.theater.open(preferences.arena, window.handle, window.scale(), app.theater.settings, preferences.file) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.WindowSystem => {},
    };
}

/// Applies the input to the open dialogs since the last call.
pub fn update(preferences: *Preferences, window: *Window, app: *App) error{OutOfMemory}!void {
    try preferences.dialog.update();
    try preferences.updateTheater(app);
    try preferences.updateZones(app);
    try preferences.updateDialBox(app);
    for ([_]*Form{ &preferences.dialog.form, &preferences.editor.form }) |form| {
        const answer = form.answer;
        form.answer = .none;
        if (answer == .none) continue;
        if (answer == .ok) {
            const taken = if (form == &preferences.dialog.form) try preferences.takeSettings(window, app) else try preferences.takePlanets(app);
            if (!taken) continue;
        }
        if (form == &preferences.dialog.form) preferences.dialog.close() else form.close();
    }
}

fn takeSettings(preferences: *Preferences, window: *Window, app: *App) error{OutOfMemory}!bool {
    if (!try preferences.dialog.take(preferences.arena, preferences.io, &preferences.settings)) return false;
    try preferences.apply(window, app);
    try preferences.save(app);
    return true;
}

/// Since the start of 1970.
fn seconds(preferences: *const Preferences) f64 {
    return @as(f64, @floatFromInt(std.Io.Clock.real.now(preferences.io).toNanoseconds())) / std.time.ns_per_s;
}

fn midnightAfter(preferences: *const Preferences, time: f64) f64 {
    return preferences.site.position.zone.midnightAfter(time);
}

/// Looks for newer time zones when due, and applies them once downloaded.
fn updateZones(preferences: *Preferences, app: *App) error{OutOfMemory}!void {
    const arena = preferences.arena;
    const now = preferences.seconds();
    if (now >= preferences.zones_due) {
        preferences.zones_due = preferences.midnightAfter(now);
        preferences.zones_update.restart(preferences.zones.version);
    }
    const words = switch (preferences.zones_update.poll() orelse return) {
        .current => return,
        .failed => try arena.print("The latest time zone data could not be downloaded; release {s}, {s}, is used.", .{ preferences.zones.version, switch (preferences.zones.origin) {
            .kept => "downloaded before",
            .built_in => "built in",
        } }),
        .newer => |text| blk: {
            defer preferences.gpa.free(text);
            preferences.zones = Zones.parse(arena, try arena.dupe(u8, text)) catch |err| switch (err) {
                error.OutOfMemory => |it| return it,
                // It was already parsed before it was sent here.
                error.Malformed => return,
            };
            preferences.zones.origin = .kept;
            try preferences.site.resolveTimeZone(arena, &preferences.zones);
            _ = try app.past.submit(.{ .site = preferences.site.position });
            break :blk try arena.print("Time zone data: release {s} is downloaded.", .{preferences.zones.version});
        },
    };
    _ = try app.past.submit(.{ .say = .{ .problem = false, .text = words } });
}

/// Reports a change in the status of the dial box port.
fn updateDialBox(preferences: *Preferences, app: *App) error{OutOfMemory}!void {
    const status = preferences.dial_box.pollStatus() orelse return;
    const arena = preferences.arena;
    const port = status.port;
    const retry_note = "Phosphor keeps trying; File, Settings has the port.";
    switch (status.state) {
        .idle => return,
        .connected => try app.console.appendOutput(.answer, try arena.print("The dial box: COM{d} is open.", .{port})),
        .not_found => try app.console.appendOutput(.problem, try arena.print("The dial box: there is no port COM{d}. " ++ retry_note, .{port})),
        .in_use => try app.console.appendOutput(.problem, try arena.print("The dial box: another program is using COM{d}. " ++ retry_note, .{port})),
        .open_failed => try app.console.appendOutput(.problem, try arena.print("The dial box: COM{d} cannot be opened. " ++ retry_note, .{port})),
        .disconnected => try app.console.appendOutput(.problem, try arena.print("The dial box: COM{d} is disconnected. " ++ retry_note, .{port})),
    }
    app.touched = true;
}

fn updateTheater(preferences: *Preferences, app: *App) error{OutOfMemory}!void {
    const dialog = &preferences.theater;
    if (dialog.update()) try app.setTheater(dialog.settings);
    if (dialog.form.answer == .none) return;
    const changed = try preferences.takeTheater();
    dialog.form.close();
    if (changed) try preferences.save(app);
}

/// Puts the changes from the theater dialog into the settings, but not values
/// that only the command line or the environment gives. True if there were
/// any.
fn takeTheater(preferences: *Preferences) error{OutOfMemory}!bool {
    const dialog = &preferences.theater;
    if (dialog.form.handle == null) return false;
    var changed = false;
    for (std.enums.values(Number)) |number| {
        const value = number.fieldPtr(&dialog.settings).*;
        if (value == number.fieldPtr(&dialog.before).*) continue;
        try preferences.settings.set(Settings.theaterField(number).variable(), try preferences.arena.print("{d}", .{value}));
        changed = true;
    }
    if (dialog.settings.seats != dialog.before.seats) {
        try preferences.settings.set(Site.Field.variable(.theater_seats), @tagName(dialog.settings.seats));
        changed = true;
    }
    if (dialog.settings.sync_fps != dialog.before.sync_fps) {
        try preferences.settings.set(Site.Field.variable(.sync_fps), @tagName(dialog.settings.sync_fps));
        changed = true;
    }
    if (dialog.settings.sync_dropframe != dialog.before.sync_dropframe) {
        try preferences.settings.set(Site.Field.variable(.sync_dropframe), if (dialog.settings.sync_dropframe) "true" else "false");
        changed = true;
    }
    return changed;
}

fn takePlanets(preferences: *Preferences, app: *App) error{OutOfMemory}!bool {
    // A file that could not be read is not overwritten.
    const kept = if (preferences.slots.problem) |problem| problem == .not_read else false;
    const before = preferences.slots.problem;
    if (!try preferences.editor.take(preferences.arena, &preferences.slots)) return false;
    _ = try app.past.submit(.{ .sky = &.{ .slots = preferences.slots } });
    app.touched = true;
    try app.console.appendOutput(.answer, "The asteroids and comets are changed.");
    const file = preferences.slots_file orelse return true;
    if (kept) {
        preferences.slots.problem = before;
        try app.console.appendOutput(.problem, "They hold for this run only: their file could not be read, and is left as it is.");
    } else preferences.slots.save(preferences.io, file) catch |err| {
        try app.console.appendOutput(.problem, try preferences.arena.print("They hold for this run only: cannot write {s}: {t}", .{ file, err }));
    };
    return true;
}

fn apply(preferences: *Preferences, window: *Window, app: *App) error{OutOfMemory}!void {
    preferences.site = try .of(preferences.arena, &preferences.settings, preferences.environ, preferences.given);
    try preferences.site.resolveTimeZone(preferences.arena, &preferences.zones);
    app.player.library.setFolders(preferences.site.dsuser, preferences.site.ad, preferences.site.aliases);
    app.player.library.chooseStars(preferences.site.stars);
    app.player.updateLocation(preferences.site.position);
    // The files may be others now: nothing before this can be played again.
    try app.past.startOver(.settings);
    app.defocus = preferences.site.defocus;
    app.scrollback = preferences.site.scrollback;
    preferences.dial_box.setPort(preferences.site.dialbox_port);
    app.stale = true;
    try preferences.title(window);
    if (try preferences.site.errorMessage(preferences.arena)) |words| try app.console.appendOutput(.problem, words);
    try app.console.appendOutput(.answer, "The settings are changed.");
    app.touched = true;
}

fn save(preferences: *Preferences, app: *App) error{OutOfMemory}!void {
    const file = preferences.file orelse return;
    if (preferences.unread != null) return app.console.appendOutput(.problem, "They hold for this run only: the settings file could not be read, and is left as it is.");
    preferences.settings.save(preferences.io, file) catch |err| {
        try app.console.appendOutput(.problem, try preferences.arena.print("They hold for this run only: cannot write {s}: {t}", .{ file, err }));
    };
}
