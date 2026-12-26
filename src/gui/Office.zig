//! Keeps the site's settings while the window is open: the dialog for
//! them, their file, and what changes when they do.
const std = @import("std");
const App = @import("App.zig");
const SettingsDialog = @import("SettingsDialog.zig");
const Window = @import("Window.zig");
const Settings = @import("../site/Settings.zig");
const Player = @import("../show/Player.zig");
const Site = @import("../site/Site.zig");
const Kernels = @import("../sky/Kernels.zig");

const Office = @This();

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
/// Of the planets, if SPICE is chosen.
kernels: ?Kernels = null,
dialog: SettingsDialog = .{},

pub fn init(arena: std.mem.Allocator, io: std.Io, environ: *const std.process.Environ.Map, given: Site.Given, file: ?[]const u8) error{OutOfMemory}!Office {
    var settings: Settings = try .usual(arena);
    var unread: ?anyerror = null;
    var new = false;
    if (file) |name| {
        if (Settings.load(arena, io, name)) |found| {
            if (found) |saved| settings = saved else new = true;
        } else |err| unread = err;
    }
    const site: Site = try .of(arena, &settings, environ, given);
    return .{ .arena = arena, .io = io, .environ = environ, .given = given, .file = file, .settings = settings, .site = site, .unread = unread, .new = new };
}

pub fn deinit(office: *Office) void {
    office.dialog.close();
    if (office.kernels) |*kernels| kernels.deinit();
}

/// Gives the player the kernels the settings name. `office` must not
/// move after this.
pub fn furnish(office: *Office, player: *Player) error{OutOfMemory}!void {
    const fresh = try office.site.furnish(player.library.gpa, office.io);
    player.stage.setKernels(null);
    if (office.kernels) |*old| old.deinit();
    office.kernels = fresh;
    if (office.kernels) |*kernels| player.stage.setKernels(kernels);
}

/// Writes the file the first time. If that fails there is time to say
/// so when something is changed.
pub fn begin(office: *Office) void {
    if (office.new) office.settings.save(office.io, office.file.?) catch {};
    office.new = false;
}

/// Says in the command window what is wrong with the settings.
pub fn complain(office: *const Office, app: *App) error{OutOfMemory}!void {
    if (office.unread) |err| try app.console.say(.problem, try office.arena.print("Cannot read {s}: {t}", .{ office.file.?, err }));
    try office.complainOfSky(app);
    if (!office.isFolder(office.site.dsuser)) {
        try app.console.say(.problem, try office.arena.print("No folder {s} with the user files; set it in File, Settings, or with --dsuser.", .{office.site.dsuser}));
    } else if (!office.isFolder(office.site.ad)) {
        try app.console.say(.problem, try office.arena.print("No folder {s} with the object library (ad:); set it in File, Settings, or with --ad.", .{office.site.ad}));
    }
}

fn complainOfSky(office: *const Office, app: *App) error{OutOfMemory}!void {
    if (try office.site.complaint(office.arena)) |words| try app.console.say(.problem, words);
    const kernels = office.kernels orelse return;
    for (kernels.problems.items) |problem| try app.console.say(.problem, try office.arena.print("{f}", .{problem}));
}

fn isFolder(office: *const Office, path: []const u8) bool {
    var found = std.Io.Dir.cwd().openDir(office.io, path, .{}) catch return false;
    found.close(office.io);
    return true;
}

pub fn title(office: *const Office, window: *Window) error{OutOfMemory}!void {
    const name = office.site.values.get(.site);
    const words = if (name.len > 0) try office.arena.print("Phosphor - {s}", .{name}) else "Phosphor";
    window.setTitle(std.unicode.utf8ToUtf16LeAllocZ(office.arena, words) catch return);
}

pub fn open(office: *Office, window: *Window) error{OutOfMemory}!void {
    office.dialog.open(office.arena, window.handle, window.scale(), &office.settings, &office.site, office.file) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.WindowSystem => {},
    };
    window.dialog = office.dialog.handle;
}

/// Does what the dialog was told since the last call.
pub fn attend(office: *Office, window: *Window, app: *App) error{OutOfMemory}!void {
    const answer = office.dialog.answer;
    office.dialog.answer = .none;
    switch (answer) {
        .none => return,
        .cancel => {},
        .ok => {
            if (!try office.dialog.take(office.arena, office.io, &office.settings)) return;
            try office.apply(window, app);
            try office.save(app);
        },
    }
    office.dialog.close();
    window.dialog = null;
}

fn apply(office: *Office, window: *Window, app: *App) error{OutOfMemory}!void {
    office.site = try .of(office.arena, &office.settings, office.environ, office.given);
    app.player.library.move(office.site.dsuser, office.site.ad, office.site.aliases);
    app.player.resettle(office.site.position);
    try office.furnish(app.player);
    try office.title(window);
    try office.complainOfSky(app);
    try app.console.say(.answer, "The settings are changed.");
    app.touched = true;
}

fn save(office: *Office, app: *App) error{OutOfMemory}!void {
    const file = office.file orelse return;
    if (office.unread != null) return app.console.say(.problem, "They hold for this run only: the settings file could not be read, and is left as it is.");
    office.settings.save(office.io, file) catch |err| {
        try app.console.say(.problem, try office.arena.print("They hold for this run only: cannot write {s}: {t}", .{ file, err }));
    };
}
