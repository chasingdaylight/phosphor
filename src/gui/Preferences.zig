//! Keeps the site's settings and its own planets while the window is open:
//! the dialogs for them, their files, and what changes when they do.
const std = @import("std");
const App = @import("App.zig");
const Files = @import("../cli/gui.zig").Files;
const Form = @import("Form.zig");
const PlanetEditor = @import("PlanetEditor.zig");
const SettingsDialog = @import("SettingsDialog.zig");
const Window = @import("Window.zig");
const Settings = @import("../site/Settings.zig");
const Site = @import("../site/Site.zig");
const Slots = @import("../sky/Slots.zig");
const version = @import("build_options").version;

const Preferences = @This();

gpa: std.mem.Allocator,
arena: std.mem.Allocator,
io: std.Io,
environ: *const std.process.Environ.Map,
given: Site.Given,
/// Null if there is no place for one.
file: ?[]const u8,
settings: Settings,
site: Site,
/// Why the file was not read; it is not written over then.
unread: ?anyerror = null,
/// There is no file yet.
new: bool = false,
/// The operator's asteroids and comets.
slots: Slots,
/// Their file; null if there is no place for one.
slots_file: ?[]const u8,
dialog: SettingsDialog = .{},
editor: PlanetEditor = .{},

pub fn init(gpa: std.mem.Allocator, arena: std.mem.Allocator, io: std.Io, environ: *const std.process.Environ.Map, given: Site.Given, files: Files) error{OutOfMemory}!Preferences {
    var settings: Settings = try .usual(arena);
    var unread: ?anyerror = null;
    var new = false;
    const file = files.settings;
    if (file) |name| {
        if (Settings.load(arena, io, name)) |found| {
            if (found) |saved| settings = saved else new = true;
        } else |err| unread = err;
    }
    const site: Site = try .of(arena, &settings, environ, given);
    const slots: Slots = if (files.planets) |name| try .load(arena, io, name) else .{};
    return .{ .slots = slots, .slots_file = files.planets, .gpa = gpa, .arena = arena, .io = io, .environ = environ, .given = given, .file = file, .settings = settings, .site = site, .unread = unread, .new = new };
}

pub fn close(preferences: *Preferences) void {
    preferences.dialog.close();
    preferences.editor.form.close();
}

/// Writes the file the first time. If that fails there is time to say
/// so when something is changed.
pub fn begin(preferences: *Preferences) void {
    if (preferences.new) preferences.settings.save(preferences.io, preferences.file.?) catch {};
    preferences.new = false;
}

/// Says in the command window what is wrong with the settings.
pub fn complain(preferences: *const Preferences, app: *App) error{OutOfMemory}!void {
    if (preferences.unread) |err| try app.console.say(.problem, try preferences.arena.print("Cannot read {s}: {t}", .{ preferences.file.?, err }));
    if (try preferences.site.complaint(preferences.arena)) |words| try app.console.say(.problem, words);
    if (preferences.slots.problem) |problem| try app.console.say(.problem, try preferences.arena.print("{f}", .{problem}));
    if (!preferences.isFolder(preferences.site.dsuser)) {
        try app.console.say(.problem, try preferences.arena.print("No folder {s} with the user files; set it in File, Settings, or with --dsuser.", .{preferences.site.dsuser}));
    } else if (preferences.site.ad.len > 0 and !preferences.isFolder(preferences.site.ad)) {
        try app.console.say(.problem, try preferences.arena.print("No folder {s} with the object library (ad:); set it in File, Settings, or with --ad.", .{preferences.site.ad}));
    }
}

fn isFolder(preferences: *const Preferences, path: []const u8) bool {
    var found = std.Io.Dir.cwd().openDir(preferences.io, path, .{}) catch return false;
    found.close(preferences.io);
    return true;
}

const program = "Phosphor v" ++ version;

/// The program, its version and the site.
pub fn title(preferences: *const Preferences, window: *Window) error{OutOfMemory}!void {
    const name = preferences.site.values.get(.site);
    const words = if (name.len > 0) try preferences.arena.print(program ++ " - {s}", .{name}) else program;
    window.setTitle(std.unicode.utf8ToUtf16LeAllocZ(preferences.arena, words) catch return);
}

pub fn openSettings(preferences: *Preferences, window: *Window) error{OutOfMemory}!void {
    preferences.dialog.open(preferences.gpa, preferences.arena, preferences.io, preferences.environ, window.handle, window.scale(), &preferences.settings, &preferences.site, preferences.file) catch |err| switch (err) {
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

/// Does what the open dialog was told since the last call.
pub fn update(preferences: *Preferences, window: *Window, app: *App) error{OutOfMemory}!void {
    try preferences.dialog.update();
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

fn takePlanets(preferences: *Preferences, app: *App) error{OutOfMemory}!bool {
    // One that could not be read is not written over.
    const kept = if (preferences.slots.problem) |problem| problem == .not_read else false;
    const before = preferences.slots.problem;
    if (!try preferences.editor.take(preferences.arena, &preferences.slots)) return false;
    app.player.stage.setSky(.{ .slots = preferences.slots });
    app.touched = true;
    try app.console.say(.answer, "The asteroids and comets are changed.");
    const file = preferences.slots_file orelse return true;
    if (kept) {
        preferences.slots.problem = before;
        try app.console.say(.problem, "They hold for this run only: their file could not be read, and is left as it is.");
    } else preferences.slots.save(preferences.io, file) catch |err| {
        try app.console.say(.problem, try preferences.arena.print("They hold for this run only: cannot write {s}: {t}", .{ file, err }));
    };
    return true;
}

fn apply(preferences: *Preferences, window: *Window, app: *App) error{OutOfMemory}!void {
    preferences.site = try .of(preferences.arena, &preferences.settings, preferences.environ, preferences.given);
    app.player.library.move(preferences.site.dsuser, preferences.site.ad, preferences.site.aliases);
    app.player.library.chooseStars(preferences.site.stars);
    app.player.resettle(preferences.site.position);
    app.defocus = preferences.site.defocus;
    app.scrollback = preferences.site.scrollback;
    app.stale = true;
    try preferences.title(window);
    if (try preferences.site.complaint(preferences.arena)) |words| try app.console.say(.problem, words);
    try app.console.say(.answer, "The settings are changed.");
    app.touched = true;
}

fn save(preferences: *Preferences, app: *App) error{OutOfMemory}!void {
    const file = preferences.file orelse return;
    if (preferences.unread != null) return app.console.say(.problem, "They hold for this run only: the settings file could not be read, and is left as it is.");
    preferences.settings.save(preferences.io, file) catch |err| {
        try app.console.say(.problem, try preferences.arena.print("They hold for this run only: cannot write {s}: {t}", .{ file, err }));
    };
}
