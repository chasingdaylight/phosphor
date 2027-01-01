const std = @import("std");
const Server = @import("../Server.zig");
const Site = @import("../../site/Site.zig");
const Settings = @import("../../site/Settings.zig");
const Pipe = @import("../../link/Pipe.zig");
const message = @import("../../link/message.zig");
const wire = @import("../../link/wire.zig");

const testing = std.testing;

const Fixture = struct {
    arena: std.heap.ArenaAllocator,
    server: Server,

    fn init(fixture: *Fixture, root: []const u8) !void {
        fixture.arena = .init(testing.allocator);
        const arena = fixture.arena.allocator();
        const environ: std.process.Environ.Map = .init(arena);
        var given = Site.empty_command_line;
        given.set(.dsuser, root);
        const settings: Settings = try .initDefaults(arena);
        fixture.server = .init(testing.allocator, testing.io, try .of(arena, &settings, &environ, given), false);
    }

    fn deinit(fixture: *Fixture) void {
        fixture.server.deinit();
        fixture.arena.deinit();
    }

    fn ask(fixture: *Fixture, request: message.ToRenderer) !message.FromRenderer {
        const arena = fixture.arena.allocator();
        var asked: std.ArrayList(u8) = .empty;
        const writer: wire.Writer = .{ .gpa = arena, .out = &asked };
        try writer.put(request, wire.no_shapes);
        var reader: wire.Reader = .{ .arena = arena, .remaining = try fixture.server.handleRequest(asked.items) };
        defer testing.expectEqual(0, reader.remaining.len) catch unreachable;
        return reader.get(message.FromRenderer, wire.no_shapes);
    }

    fn expectRefused(fixture: *Fixture, why: []const u8, request: message.ToRenderer) !void {
        try testing.expectEqualStrings(why, (try fixture.ask(request)).refused);
    }
};

fn plain(time: ?f64, records: []const f32) message.ToRenderer {
    return .{ .frame = .{ .size = 64, .exposure = 1, .width = 1, .saturation = 50, .time = time, .records = records } };
}

fn greenAt(pixels: []const u8, size: usize, x: usize, y: usize) u8 {
    return pixels[(y * size + x) * 4 + 1];
}

test "server: a frame of records, and requests that cannot be done" {
    var fixture: Fixture = undefined;
    try fixture.init(".");
    defer fixture.deinit();
    // A dot at the zenith, and one that is not a number and is left out.
    const records = [_]f32{ 0, 0, 0, 1, 1 } ++ [_]f32{ 0, std.math.nan(f32), 0, 1, 1 };
    const pixels = (try fixture.ask(plain(null, &records))).picture;
    try testing.expectEqual(64 * 64 * 4, pixels.len);
    try testing.expect(greenAt(pixels, 64, 32, 32) > 100);
    // The phosphor has more red than blue.
    const middle = pixels[(32 * 64 + 32) * 4 ..][0..4];
    try testing.expect(middle[0] > middle[2] and middle[2] > 0 and middle[3] == 255);
    try testing.expectEqual(@as(u8, 0), greenAt(pixels, 64, 5, 32));
    try fixture.expectRefused("NoShow", plain(2.5, &.{}));
    try fixture.expectRefused("BadMessage", plain(-1, &.{}));
    try fixture.expectRefused("BadMessage", plain(null, records[0..4]));
    try fixture.expectRefused("FileNotFound", .{ .model = "no/such.vla" });
    // Only a window may send this.
    try fixture.expectRefused("BadMessage", .quit);
}

test "server: the bytes as another program writes them" {
    var fixture: Fixture = undefined;
    try fixture.init(".");
    defer fixture.deinit();
    // As `blender/phosphor/client.py` packs them: a frame, then no message.
    const frame = "\x02\x00\x00\x00" ++ "\x10\x00\x00\x00" ++ "\x00\x00\x80\x3f" ++ "\x00\x00\x80\x3f" ++ "\x00\x00\x48\x42" ++ "\x00" ++ "\x00\x00\x00\x00";
    const bytes = "\x19\x00\x00\x00" ++ frame ++ "\x04\x00\x00\x00" ++ "\xff\x00\x00\x00";
    var in: std.Io.Reader = .fixed(bytes);
    var out: std.Io.Writer.Allocating = .init(fixture.arena.allocator());
    try fixture.server.run(&in, &out.writer);
    const all = out.written();
    try testing.expectEqualStrings("\x08\x04\x00\x00" ++ "\x03\x00\x00\x00" ++ "\x00\x04\x00\x00", all[0..12]);
    try testing.expectEqualStrings("\x12\x00\x00\x00" ++ "\x00\x00\x00\x00" ++ "\x0a\x00\x00\x00" ++ "BadMessage", all[12 + 1024 ..]);
    // One cut off, and one too long to be real.
    in = .fixed(bytes[0..20]);
    try testing.expectError(error.EndOfStream, fixture.server.run(&in, &out.writer));
    in = .fixed("\xff\xff\xff\xff");
    try testing.expectError(error.BadMessage, fixture.server.run(&in, &out.writer));
}

test "server: a model, and a show forward and back" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "up.vla", .data =
        \\set coordsys RIGHT
        \\set parametric NON_PARAMETRIC
        \\set filecontent DOTS
        \\set libtype LINE
        \\set filetype NEW
        \\D 0 1 0 1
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
    const model = (try fixture.ask(.{ .model = try arena.print("{s}/up.vla", .{root}) })).model;
    try testing.expect(!model.parametric);
    try testing.expectEqual(9, model.records.len);
    const loaded = (try fixture.ask(.{ .show = try arena.print("{s}/main.sfa", .{root}) })).show;
    try testing.expectEqual(4, loaded.seconds);
    try testing.expect(std.mem.find(u8, loaded.problems, "other") != null);
    for ([_]struct { f64, bool }{ .{ 2, true }, .{ 3.5, false }, .{ 1.5, true }, .{ 0, false } }) |case| {
        const pixels = (try fixture.ask(plain(case[0], &.{}))).picture;
        try testing.expectEqual(case[1], greenAt(pixels, 64, 32, 32) > 50);
    }
    try fixture.expectRefused("ShowNotRead", .{ .show = "no/such.sfa" });
}
