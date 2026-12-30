const std = @import("std");
const Bench = @import("Bench.zig");
const Settings = @import("../Settings.zig");
const Site = @import("../Site.zig");
const Zones = @import("../tz/Zones.zig");
const Library = @import("../../show/Library.zig");
const beam_constants = @import("../../constants/beam.zig");
const Defocus = @import("../../render/beam.zig").Defocus;

const Source = @import("../../sky/catalogs/source.zig").Source;
const TheaterSettings = @import("../../theater/Settings.zig");

const testing = std.testing;

const file =
    \\# our dome
    \\setenv DS_SITE 'The O'"'"'Neill Dome'
    \\setenv DS_SITE_LATITUDE -40:30:00
    \\setenv DS_GP_GAMMA 1
    \\setenv obj /dsuser/shows/objects
    \\#setenv DS_FRANCE
    \\
;

test "settings: a file is read, changed and written, the rest kept" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var settings = try Settings.parse(arena.allocator(), file);
    try testing.expectEqualStrings("The O'Neill Dome", settings.get("DS_SITE").?);
    const aliases = try settings.aliases(arena.allocator());
    try testing.expectEqual(@as(usize, 1), aliases.len);
    try testing.expectEqualStrings("obj", aliases[0].name);
    try settings.set("DS_SITE_LATITUDE", "");
    try settings.set("PHOSPHOR_DSUSER", "D:\\old shows");
    try settings.setAliases(&.{.{ .name = "maps", .folder = "/dsuser/maps" }});
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const path = try arena.allocator().print(".zig-cache/tmp/{s}/new/site_info", .{tmp.sub_path});
    for (0..2) |_| try settings.save(testing.io, path);
    const again = try std.Io.Dir.cwd().readFileAlloc(testing.io, path, arena.allocator(), .limited(4096));
    try testing.expectEqualStrings(
        \\# our dome
        \\setenv DS_SITE 'The O'"'"'Neill Dome'
        \\setenv DS_GP_GAMMA '1'
        \\#setenv DS_FRANCE
        \\setenv PHOSPHOR_DSUSER 'D:\old shows'
        \\setenv maps '/dsuser/maps'
        \\
    , again);
    try testing.expect(try Settings.load(arena.allocator(), testing.io, "no/such/file") == null);
}

test "site: the command line, the environment, the file, the usual" {
    var bench: Bench = undefined;
    bench.init();
    defer bench.deinit();
    const arena = bench.arena.allocator();
    const settings = &bench.settings;
    var site: Site = try bench.site(Site.empty_command_line);
    try testing.expectEqualStrings("../dsuser", site.dsuser);
    try testing.expectEqual(@as(usize, 0), site.overridden.count());
    // A new file gives the same as none.
    const new: Settings = try .initDefaults(arena);
    const same: Site = try .of(arena, &new, &bench.environ, Site.empty_command_line);
    try testing.expectEqualStrings("Boonshoft Museum of Discovery", same.values.get(.site));
    try testing.expectEqual(site.position, same.position);
    try testing.expectApproxEqAbs(@as(f64, -84.2), same.position.longitude, 1e-9);
    try testing.expectEqualStrings(site.ad, same.ad);
    try settings.set("PHOSPHOR_DSUSER", "saved");
    try settings.set("DS_SITE_LATITUDE", "-40:30");
    try settings.set("DS_SITE_LONGITUDE", "200");
    site = try bench.site(Site.empty_command_line);
    try testing.expectEqualStrings("saved", site.dsuser);
    try testing.expectEqual(@as(f64, -40.5), site.position.latitude);
    try testing.expectEqual(Site.Field.longitude, site.unreadable.?);
    try bench.environ.put("PHOSPHOR_DSUSER", "outside");
    site = try bench.site(Site.empty_command_line);
    try testing.expectEqualStrings("outside", site.dsuser);
    try testing.expect(site.overridden.contains(.dsuser) and !site.overridden.contains(.latitude));
    var given = Site.empty_command_line;
    given.set(.dsuser, "typed");
    site = try bench.site(given);
    try testing.expectEqualStrings("typed", site.dsuser);
}

test "site: the object library by the Digistar path or a real one" {
    var bench: Bench = undefined;
    bench.init();
    defer bench.deinit();
    const arena = bench.arena.allocator();
    var given = Site.empty_command_line;
    given.set(.dsuser, "copy");
    const join = std.Io.Dir.path.join;
    for ([_][2]?[]const u8{ .{ null, null }, .{ "/dsuser/other/ad", "other/ad" }, .{ "real/ad", null } }) |case| {
        given.set(.ad, case[0]);
        const site: Site = try bench.site(given);
        const wanted = if (case[1]) |inside| try join(arena, &.{ "copy", inside }) else case[0] orelse "";
        try testing.expectEqualStrings(wanted, site.ad);
    }
}

test "site: how far the beam goes out of focus" {
    var bench: Bench = undefined;
    bench.init();
    defer bench.deinit();
    const arena = bench.arena.allocator();
    const settings = &bench.settings;
    var site: Site = try bench.site(Site.empty_command_line);
    // The usual values are the defaults of the beam.
    try testing.expectEqual(Defocus{}, site.defocus);
    try testing.expectEqual(null, try site.errorMessage(arena));
    try settings.set("PHOSPHOR_DEFOCUS_CORE", "4");
    try settings.set("PHOSPHOR_DEFOCUS_SHARE", "50");
    site = try bench.site(Site.empty_command_line);
    try testing.expectEqual(Defocus{ .core = 4, .share = 0.5 }, site.defocus);
    for ([_][]const u8{ "0", "1000", "nan", "wide" }) |text| {
        try settings.set("PHOSPHOR_DEFOCUS_CORE", text);
        site = try bench.site(Site.empty_command_line);
        try testing.expectEqual(Site.Field.defocus_core, site.unreadable.?);
        try testing.expectEqual(@as(f32, beam_constants.defocus.core), site.defocus.core);
    }
}

test "settings: the star catalog, its file and its mirrors" {
    var bench: Bench = undefined;
    bench.init();
    defer bench.deinit();
    const arena = bench.arena.allocator();
    const settings = &bench.settings;
    settings.* = try .initDefaults(arena);
    var site: Site = try bench.site(Site.empty_command_line);
    try testing.expectEqual(.sao, site.stars.source);
    try testing.expectEqual(Source.hyg.mirrors().ptr, (try settings.mirrors(arena, .hyg)).ptr);
    settings.* = try .parse(arena,
        \\setenv PHOSPHOR_STARS hyg
        \\setenv PHOSPHOR_STARS_HYG D:/hyg.csv
        \\setenv PHOSPHOR_STARS_HYG_MIRRORS 'https://one/hyg.csv  https://two/hyg.csv.gz'
    );
    site = try bench.site(Site.empty_command_line);
    try testing.expectEqual(.hyg, site.stars.source);
    try testing.expectEqualStrings("D:/hyg.csv", site.stars.file);
    const mirrors = try settings.mirrors(arena, .hyg);
    try testing.expectEqual(2, mirrors.len);
    try testing.expectEqualStrings("https://two/hyg.csv.gz", mirrors[1]);
    try testing.expectEqual(Source.yale.mirrors().ptr, (try settings.mirrors(arena, .yale)).ptr);
    try settings.set("PHOSPHOR_STARS", "messier");
    site = try bench.site(Site.empty_command_line);
    try testing.expectEqual(Site.Field.stars, site.unreadable.?);
    try testing.expectEqual(.sao, site.stars.source);
}

test "settings: the time zone follows the system until another is chosen" {
    var bench: Bench = undefined;
    bench.init();
    defer bench.deinit();
    const arena = bench.arena.allocator();
    const zones: Zones = try .load(arena, testing.io, null);
    bench.settings = try .initDefaults(arena);
    try testing.expectEqualStrings("system", bench.settings.get("PHOSPHOR_TIME_ZONE").?);
    for ([_][]const u8{ "system", "System", "" }) |name| {
        try bench.settings.set("PHOSPHOR_TIME_ZONE", name);
        var site = try bench.site(Site.empty_command_line);
        try site.resolveTimeZone(arena, &zones);
        try testing.expectEqual(.computer, std.meta.activeTag(site.position.zone));
        try testing.expectEqual(null, site.unreadable);
    }
    try bench.settings.set("PHOSPHOR_TIME_ZONE", "US/Eastern");
    var site = try bench.site(Site.empty_command_line);
    try site.resolveTimeZone(arena, &zones);
    try testing.expectEqual(-5 * 3600, site.position.zone.offsetAt(0));
    try bench.settings.set("PHOSPHOR_TIME_ZONE", "Mars/Olympus");
    site = try bench.site(Site.empty_command_line);
    try site.resolveTimeZone(arena, &zones);
    try testing.expectEqual(Site.Field.time_zone, site.unreadable.?);
}

test "library: without the file of a catalog, the built-in stars" {
    var library: Library = .init(testing.allocator, testing.io, "copy", "copy/ad");
    defer library.deinit();
    library.star_choice = .{ .source = .gaia, .file = "no/such/file" };
    try testing.expect((try library.starTable()).find("vega") != null);
    try testing.expectEqual(1, library.remarks.items.len);
    try testing.expect(std.mem.find(u8, library.remarks.items[0], "there is no such file") != null);
}

test "library: aliases of folders" {
    var library: Library = .init(testing.allocator, testing.io, "copy", "copy/ad");
    defer library.deinit();
    library.aliases = &.{ .{ .name = "obj", .folder = "/dsuser/shows/objects" }, .{ .name = "own", .folder = "/mnt/own" } };
    const join = std.Io.Dir.path.join;
    const wanted = try join(testing.allocator, &.{ "copy", "shows/objects/ship" });
    defer testing.allocator.free(wanted);
    try testing.expectEqualStrings(wanted, (try library.realPath("OBJ:ship")).?);
    try testing.expectEqualStrings("/mnt/own/ship", (try library.realPath("own:ship")).?);
    try testing.expect(try library.realPath("other:ship") == null);
    // The top of the user files, as shows name it.
    const show = try join(testing.allocator, &.{ "copy", "astro/ship" });
    defer testing.allocator.free(show);
    try testing.expectEqualStrings(show, (try library.realPath("/digistar/shows/astro/ship")).?);
}

test "site: the lines kept to scroll back to" {
    try testing.expectEqual(250, Site.readScrollback("250"));
    for ([_][]const u8{ "", "0", "99", "1000001", "-500", "many" }) |text| try testing.expectEqual(null, Site.readScrollback(text));
}

test "site: the port of the dial box" {
    var bench: Bench = undefined;
    bench.init();
    defer bench.deinit();
    var site: Site = try bench.site(Site.empty_command_line);
    try testing.expectEqualStrings("", site.dialbox_port);
    try bench.settings.set("PHOSPHOR_DIALBOX_PORT", "COM3");
    site = try bench.site(Site.empty_command_line);
    try testing.expectEqualStrings("COM3", site.dialbox_port);
    try testing.expect(site.unreadable == null);
    try bench.settings.set("PHOSPHOR_DIALBOX_PORT", "the left one");
    site = try bench.site(Site.empty_command_line);
    try testing.expectEqualStrings("", site.dialbox_port);
    try testing.expectEqual(.dialbox_port, site.unreadable.?);
}

test "site: the theater and the beam" {
    var bench: Bench = undefined;
    bench.init();
    defer bench.deinit();
    const arena = bench.arena.allocator();
    const settings = &bench.settings;
    settings.* = try .initDefaults(arena);
    var site: Site = try bench.site(Site.empty_command_line);
    try testing.expectEqual(TheaterSettings{}, site.theater);
    try settings.set("PHOSPHOR_THEATER_RIM", "3.1");
    try settings.set("PHOSPHOR_THEATER_SEATS", "rings");
    try settings.set("PHOSPHOR_BEAM_WIDTH", "80");
    try settings.set("PHOSPHOR_RENDER_FPS", "60");
    try settings.set("PHOSPHOR_SYNC_FPS", "29.97");
    try settings.set("PHOSPHOR_SYNC_DROPFRAME", "false");
    var given = Site.empty_command_line;
    given.set(.beam_width, "120");
    site = try bench.site(given);
    try testing.expectEqual(TheaterSettings{ .rim = 3.1, .seats = .rings, .render_fps = 60, .sync_fps = .@"29.97", .sync_dropframe = false, .beam = 120 }, site.theater);
    try testing.expect(site.unreadable == null);
    try settings.set("PHOSPHOR_THEATER_DIAMETER", "nan");
    site = try bench.site(Site.empty_command_line);
    try testing.expectEqual(.theater_diameter, site.unreadable.?);
    try testing.expectEqual(15.24, site.theater.diameter);
}
