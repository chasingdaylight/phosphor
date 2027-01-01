//! Makes every picture of the documentation: plays the scene in a window
//! that is never opened, lets each maker of `table.zig` draw its picture,
//! and writes it. A checked-in copy is written again only if the picture
//! changed.
const std = @import("std");
const w = @import("win32").everything;
const App = @import("../App.zig");
const Preferences = @import("../Preferences.zig");
const Session = @import("Session.zig");
const capture = @import("capture.zig");
const dark = @import("../win32/dark.zig");
const printWelcome = @import("../run.zig").printWelcome;
const help_pages = @import("../help_pages.zig");
const show_window = @import("../win32/show.zig");
const svg_file = @import("svg_file.zig");
const table = @import("table.zig");
const doc_pictures_constants = @import("../../constants/doc_pictures.zig");
const file_ending = @import("file_ending.zig");
const picture_compare = @import("../../render/picture_compare.zig");
const Renderer = @import("../../renderer/Renderer.zig");
const Library = @import("../../show/Library.zig");
const Player = @import("../../show/Player.zig");
const Site = @import("../../site/Site.zig");

const scene_name = "scene.sfa";
const scene = @embedFile(scene_name);

/// The files that the scene plays; they are written into the work folder.
const SceneFile = struct { name: []const u8, text: []const u8 };
const scene_files = [_]SceneFile{
    .{ .name = "winter_sky.sfa", .text = @embedFile("winter_sky.sfa") },
    .{ .name = "solar_system.sfa", .text = @embedFile("solar_system.sfa") },
};

/// What the pictures of each run are listed in, in the work folder.
const report_name = "changed.txt";

/// `images` is the folder of the checked-in copies. `work` gets the
/// pictures as this run makes them, and the other files of the run. `notes`
/// gets a line for each copy that changed.
pub fn run(init: std.process.Init, notes: *std.Io.Writer, images_path: []const u8, work_path: []const u8) !void {
    const gpa = init.gpa;
    const io = init.io;
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const cwd = std.Io.Dir.cwd();
    var images = try cwd.openDir(io, images_path, .{});
    defer images.close(io);
    try cwd.createDirPath(io, work_path);
    var work = try cwd.openDir(io, work_path, .{});
    defer work.close(io);
    var report: std.Io.Writer.Allocating = .init(arena);
    for (scene_files) |part| try work.writeFile(io, .{ .sub_path = part.name, .data = part.text });

    // Nothing of this computer shows: no settings, no user files, and a
    // time zone of our own.
    const environ: std.process.Environ.Map = .init(arena);
    var given = Site.empty_command_line;
    given.set(.dsuser, work_path);
    given.set(.time_zone, doc_pictures_constants.time_zone);
    var preferences: Preferences = try .init(gpa, arena, io, &environ, given, .{ .history = null, .settings = null, .planets = null, .time_zones = null });
    const site: Site = try .of(arena, &preferences.settings, &environ, Site.empty_command_line);
    var library: Library = .init(gpa, io, preferences.site.dsuser, preferences.site.ad);
    defer library.deinit();
    library.star_choice = preferences.site.stars;
    var player: Player = try .init(arena, &library, preferences.site.position);
    try player.stage.change(.{ .sky = .{ .slots = preferences.slots } });
    var app: App = try .init(gpa, io, &player, .{}, preferences.site.theater, .{ .io = io, .path = null });
    defer app.deinit();
    try printWelcome(&app);
    _ = try library.starTable();

    var renderer = Renderer.init(gpa, io, doc_pictures_constants.dome_drawn, false) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.NoVulkan, error.GpuFailed => {
            try notes.print("No Vulkan 1.3 device ({t}): the pictures of the documentation stay as they are.\n", .{err});
            for (table.all) |entry| {
                const name = try arena.print("{s}{s}", .{ entry.name, file_ending.of(entry.name) });
                try images.copyFile(name, work, name, io, .{});
            }
            return work.writeFile(io, .{ .sub_path = report_name, .data = "" });
        },
    };
    defer renderer.deinit();
    app.renderer = .draws;
    app.rate = doc_pictures_constants.shown_rate;

    _ = w.SetProcessDpiAwarenessContext(w.DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
    dark.init();
    const owner = try capture.offscreenOwner(doc_pictures_constants.window_width, doc_pictures_constants.window_height);
    defer _ = w.DestroyWindow(owner);
    show_window.offscreen_owner = owner;
    defer show_window.offscreen_owner = null;

    var session: Session = .{ .gpa = gpa, .arena = arena, .io = io, .app = &app, .renderer = &renderer, .preferences = &preferences, .site = &site, .environ = &environ, .owner = owner, .work = work, .work_path = work_path };
    defer session.readback.deinit(&renderer.gpu);
    try app.resize(doc_pictures_constants.window_width, doc_pictures_constants.window_height, 1);
    _ = try app.show_history.submit(.{ .text = .{ .name = scene_name, .bytes = scene } });
    try session.playTo(doc_pictures_constants.window_at);

    var pictures: std.ArrayList(help_pages.Picture) = .empty;
    defer help_pages.replacement_pictures = &.{};
    for (table.all) |entry| {
        help_pages.replacement_pictures = pictures.items;
        var sheet = try entry.make(&session);
        defer sheet.deinit();
        const ending = file_ending.of(entry.name);
        const labeled = std.mem.eql(u8, ending, ".svg");
        if (labeled != (sheet.label_count > 0)) return error.LabelsDifferFromTheList;
        const name = try arena.print("{s}{s}", .{ entry.name, ending });
        const tolerance: picture_compare.Tolerance = .{ .channel = doc_pictures_constants.tolerance.channel, .pixels_per_million = doc_pictures_constants.tolerance.pixels_per_million };
        // The folder of the run has no picture yet, so the first is new.
        var made: picture_compare.Written = undefined;
        var written: picture_compare.Written = undefined;
        for ([_]std.Io.Dir{ work, images }, [_]*picture_compare.Written{ &made, &written }) |folder, result| {
            result.* = if (labeled) try svg_file.writeIfChanged(arena, io, folder, name, &sheet, tolerance) else plain: {
                const rgb = try sheet.rgb(gpa);
                defer gpa.free(rgb);
                break :plain try picture_compare.writeIfChanged(arena, io, folder, name, .{ .width = sheet.canvas.width, .height = sheet.canvas.height, .rgb = rgb }, tolerance);
            };
        }
        try pictures.append(arena, .{ .path = try arena.print("{s}{s}", .{ doc_pictures_constants.folder, name }), .bytes = made.bytes });
        if (written.state == .kept) continue;
        try notes.print("{s}{s} {s}\n", .{ doc_pictures_constants.folder, name, if (written.state == .new) "is new" else "changed" });
        try report.writer.print("{s}{s}\n", .{ doc_pictures_constants.folder, name });
    }
    try work.writeFile(io, .{ .sub_path = report_name, .data = report.written() });
}
