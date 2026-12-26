const std = @import("std");
const Settings = @import("../Settings.zig");
const Site = @import("../Site.zig");
const Library = @import("../../show/Library.zig");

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
    const none = try Settings.load(arena.allocator(), testing.io, "no/such/file");
    try testing.expectEqual(@as(usize, 0), none.lines.items.len);
}

test "site: the command line, the environment, the file, the usual" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var environ: std.process.Environ.Map = .init(testing.allocator);
    defer environ.deinit();
    var settings: Settings = .{ .arena = arena.allocator() };
    var site: Site = try .of(arena.allocator(), &settings, &environ, Site.nothing);
    try testing.expectEqualStrings("../dsuser", site.dsuser);
    try testing.expectEqual(@as(usize, 0), site.fixed.count());
    try settings.set("PHOSPHOR_DSUSER", "saved");
    try settings.set("DS_SITE_LATITUDE", "-40:30");
    try settings.set("DS_SITE_LONGITUDE", "200");
    site = try .of(arena.allocator(), &settings, &environ, Site.nothing);
    try testing.expectEqualStrings("saved", site.dsuser);
    try testing.expectEqual(@as(f64, -40.5), site.position.latitude);
    try testing.expectEqual(Site.Field.longitude, site.unreadable.?);
    try environ.put("PHOSPHOR_DSUSER", "outside");
    site = try .of(arena.allocator(), &settings, &environ, Site.nothing);
    try testing.expectEqualStrings("outside", site.dsuser);
    try testing.expect(site.fixed.contains(.dsuser) and !site.fixed.contains(.latitude));
    var given = Site.nothing;
    given.set(.dsuser, "typed");
    site = try .of(arena.allocator(), &settings, &environ, given);
    try testing.expectEqualStrings("typed", site.dsuser);
}

test "library: aliases of folders" {
    var library: Library = .init(testing.allocator, testing.io, "copy", "copy/ad");
    defer library.deinit();
    library.aliases = &.{ .{ .name = "obj", .folder = "/dsuser/shows/objects" }, .{ .name = "own", .folder = "/mnt/own" } };
    const join = std.Io.Dir.path.join;
    const wanted = try join(testing.allocator, &.{ "copy", "shows/objects/ship" });
    defer testing.allocator.free(wanted);
    try testing.expectEqualStrings(wanted, (try library.real("OBJ:ship")).?);
    try testing.expectEqualStrings("/mnt/own/ship", (try library.real("own:ship")).?);
    try testing.expect(try library.real("other:ship") == null);
}
