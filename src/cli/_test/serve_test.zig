const std = @import("std");
const Server = @import("../serve.zig");
const Site = @import("../../site/Site.zig");
const Settings = @import("../../site/Settings.zig");

const testing = std.testing;

const Fixture = struct {
    arena: std.heap.ArenaAllocator,
    server: Server,

    fn init(fixture: *Fixture, root: []const u8) !void {
        fixture.arena = .init(testing.allocator);
        const arena = fixture.arena.allocator();
        const environ: std.process.Environ.Map = .init(arena);
        var given = Site.nothing;
        given.set(.dsuser, root);
        const settings: Settings = try .usual(arena);
        fixture.server = try .init(testing.allocator, testing.io, try .of(arena, &settings, &environ, given), false);
    }

    fn deinit(fixture: *Fixture) void {
        fixture.server.deinit();
        fixture.arena.deinit();
    }

    /// The answer to one request, with the bytes after its line.
    fn ask(fixture: *Fixture, line: []const u8, payload: []const u8) !struct { []const u8, []const u8 } {
        var in: std.Io.Reader = .fixed(payload);
        var out: std.Io.Writer.Allocating = .init(fixture.arena.allocator());
        try fixture.server.answer(line, &in, &out.writer);
        return std.mem.cutScalar(u8, out.written(), '\n').?;
    }
};

fn greenAt(pixels: []const u8, size: usize, x: usize, y: usize) u8 {
    return pixels[(y * size + x) * 4 + 1];
}

test "serve: a frame of records, and requests that cannot be done" {
    var fixture: Fixture = undefined;
    try fixture.init(".");
    defer fixture.deinit();
    // A dot at the zenith, and one that is no number and is left out.
    const records = [_]f32{ 0, 0, 0, 1, 1 } ++ [_]f32{ 0, std.math.nan(f32), 0, 1, 1 };
    var payload: [40]u8 = undefined;
    for (records, 0..) |part, i| std.mem.writeInt(u32, payload[4 * i ..][0..4], @bitCast(part), .little);
    const words, const pixels = try fixture.ask("frame 64 1 1 0 - 2", &payload);
    try testing.expectEqualStrings("ok 16384", words);
    try testing.expect(greenAt(pixels, 64, 32, 32) > 100);
    // The phosphor has more red than blue.
    const middle = pixels[(32 * 64 + 32) * 4 ..][0..4];
    try testing.expect(middle[0] > middle[2] and middle[2] > 0 and middle[3] == 255);
    try testing.expectEqual(@as(u8, 0), greenAt(pixels, 64, 5, 32));
    try testing.expectEqualStrings("error NoShow", (try fixture.ask("frame 64 1 1 0 2.5 0", ""))[0]);
    try testing.expectEqualStrings("error FileNotFound", (try fixture.ask("model no/such.vla", ""))[0]);
    try testing.expectEqualStrings("error BadRequest", (try fixture.ask("dance", ""))[0]);
    try testing.expectError(error.BadRequest, fixture.ask("frame 64 1 1 0 - many", ""));
}

test "serve: a model, and a show forward and back" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "up.vla", .data =
        \\set coordsys RIGHT
        \\set parametric NON_PARAMETRIC
        \\set filecontent DOTS
        \\set libtype LINE
        \\set filetype NEW
        \\D 0 0 1 1
        \\
    });
    try tmp.dir.writeFile(testing.io, .{
        .sub_path = "main.sfa",
        // A tab ends the time.
        .data = "0:00\tdeclare global dot\n\tadjust dot definition picture up\n\tadjust dot brightness 100\n" ++
            "0:01\tdraw obstinate dot\n0:03\terase obstinate dot\n0:04\tdraw stellar other\n",
    });
    var fixture: Fixture = undefined;
    var buffer: [128]u8 = undefined;
    const root = try std.mem.print(&buffer, ".zig-cache/tmp/{s}", .{tmp.sub_path});
    try fixture.init(root);
    defer fixture.deinit();
    const arena = fixture.arena.allocator();
    const words, const bytes = try fixture.ask(try arena.print("model {s}/up.vla", .{root}), "");
    try testing.expectEqualStrings("ok 1 0", words);
    try testing.expectEqual(@as(usize, 36), bytes.len);
    try testing.expectEqualStrings("ok 4", (try fixture.ask(try arena.print("show {s}/main.sfa", .{root}), ""))[0]);
    for ([_]struct { []const u8, bool }{ .{ "2", true }, .{ "3.5", false }, .{ "1.5", true }, .{ "0", false } }) |case| {
        _, const pixels = try fixture.ask(try arena.print("frame 64 1 1 0 {s} 0", .{case[0]}), "");
        try testing.expectEqual(case[1], greenAt(pixels, 64, 32, 32) > 50);
    }
    try testing.expectEqualStrings("error ShowNotRead", (try fixture.ask("show no/such.sfa", ""))[0]);
}
