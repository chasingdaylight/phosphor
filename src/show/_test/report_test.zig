const std = @import("std");
const Bench = @import("Bench.zig");

const testing = std.testing;

test "show: about objects and the observer" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    for ([_][]const u8{
        "declare global ship",            "declare global crew",                   "adjust ship membership add crew",
        "goto cartesian 10 0 0 /o ship",  "goto cartesian 0 2 0 /o crew",          "attitude inertial 6 0 0 /o ship",
        "adjust ship scale vector 1 3 1", "adjust crew definition characters 'l'", "date 2451545",
        "draw stellar crew",              "set blink 2 1 0.5 0",
    }) |line| try bench.typeLine(line);
    for ([_][2][]const u8{
        .{ "show cartesian ship", "ship cartesian 10 0 0 ly" },
        .{ "sh car /object crew", "crew cartesian 0 2 0 ly" },
        .{ "show inertial ship", "ship inertial 6.0000h 0.0000 0.0000" },
        .{ "show spherical crew", "crew spherical 6.0000h 0.0000 2 ly" },
        .{ "show scale ship", "ship scale 1 3 1" },
        .{ "show brightness", "observer brightness 100.0" },
        .{ "show memberships ship", "ship members: crew" },
        .{ "show parent crew", "crew is a member of: ship" },
        .{ "show definition crew", "crew has 0 dots and 4 lines" },
        .{ "show definition ship", "ship has no definition" },
        .{ "show stellar", "stellar: crew" },
        .{ "show draw", "draw: crew" },
        .{ "show globals", "globals: ship crew" },
        .{ "show blink", "blink: 2: 1 0.5 0;" },
        .{ "show date", "date January 1, 2000 12:00:00" },
        .{ "show jed", "date 2451545.00000 JED" },
        .{ "show update", "update 20 ms, advance 1 s" },
        .{ "show showtime", "show time 0:00.00" },
        .{ "show directory", "directory of the user files" },
        .{ "show info", "2 objects, 1 drawn; 0 show files playing; beam on, lens cover open" },
    }) |case| try bench.expectReply(case[0], case[1]);
    // The crew is turned and stretched with the ship.
    try testing.expect(std.mem.startsWith(u8, try bench.typeLineReply("show resultant crew"), "crew resultant 4 "));
    try testing.expect(std.mem.endsWith(u8, try bench.typeLineReply("show cartesian km crew"), " km"));
    for ([_][]const u8{ "show all", "show all ship", "show bodies", "show trails", "show locals", "show obstinate", "show galactic", "show precess", "show zenith", "show backaway", "show celestial" }) |line| {
        _ = try bench.typeLineReply(line);
    }
    try bench.expectNoNotes();
}

test "show star: what the table has" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    for ([_][2][]const u8{
        .{ "show vmag star vega", "vega vmag 0.03" },
        .{ "show dm star vega", "vega dm unknown" },
        .{ "show bs star vega", "vega bs 7001" },
        .{ "show hd star vega", "vega hd 172167" },
        .{ "show bayer star vega", "vega bayer alpha Lyr" },
        .{ "show flamsteed star bs 7001", "bs 7001 flamsteed 3 Lyr" },
        .{ "show english star bs 7001", "bs 7001 english Vega" },
    }) |case| try bench.expectReply(case[0], case[1]);
    for ([_][]const u8{ "declination", "distance", "gc", "parallax", "ra", "sao", "spectral", "starnumber" }) |what| {
        const said = try bench.typeLineReply(try bench.arena.allocator().print("show {s} star vega /terminal 2", .{what}));
        try testing.expect(!std.mem.endsWith(u8, said, "unknown"));
    }
    try bench.typeLine("show vmag star vega/dome 2");
    try testing.expect(bench.player.stage.find("dome2") != null);
}
