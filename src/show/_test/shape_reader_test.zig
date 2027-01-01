const std = @import("std");
const ShapeReader = @import("../ShapeReader.zig");
const Library = @import("../Library.zig");
const Player = @import("../Player.zig");
const Stage = @import("../Stage.zig");

const testing = std.testing;

const Bench = struct {
    state: std.heap.ArenaAllocator,
    tmp: testing.TmpDir,
    library: Library,
    player: Player,
    ahead: ShapeReader,

    fn init(bench: *Bench) !void {
        bench.state = .init(testing.allocator);
        const arena = bench.state.allocator();
        bench.tmp = testing.tmpDir(.{});
        const root = try arena.print(".zig-cache/tmp/{s}", .{bench.tmp.sub_path});
        bench.library = .init(testing.allocator, testing.io, root, "");
        bench.player = try .init(arena, &bench.library, .{ .latitude = 0, .longitude = 0 });
        bench.ahead = try .init(&bench.library);
        bench.player.ahead = &bench.ahead;
    }

    fn deinit(bench: *Bench) void {
        bench.ahead.deinit();
        bench.library.deinit();
        bench.tmp.cleanup();
        bench.state.deinit();
    }

    fn write(bench: *Bench, name: []const u8, bytes: []const u8) !void {
        try bench.tmp.dir.writeFile(testing.io, .{ .sub_path = name, .data = bytes });
    }

    fn body(bench: *Bench, name: []const u8) *Stage.Body {
        return &bench.player.stage.bodies.items[bench.player.stage.find(name).?];
    }

    /// Waits until everything is read.
    fn wait(bench: *Bench) !void {
        for (0..5000) |_| {
            _ = try bench.ahead.poll(&bench.player);
            if (bench.ahead.size == 0) return;
            try testing.io.sleep(.fromMilliseconds(1), .awake);
        }
        return error.TestUnexpectedResult;
    }
};

test "ahead: a show goes on while its shapes are read" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    try bench.write("one.vla", "P 1 0 0 1\nL 0 1 0 1\n");
    try bench.write("two.vla", "P 1 0 0 1\n");
    try bench.write("show.sfa",
        \\0:00  declare global a
        \\      declare global b
        \\      declare global c
        \\      adjust a definition picture one
        \\      adjust b definition ibid a
        \\      adjust c definition picture nothing
        \\0:05  adjust a definition picture two
        \\      end
        \\
    );
    try testing.expect(try bench.player.play("show", bench.player.whereLive(), 1));
    try bench.player.advance(1);
    try testing.expectEqual(1, bench.player.stage.now);
    try testing.expect(bench.body("a").shape == null and bench.body("a").pending_shape != null);
    try bench.wait();
    try testing.expectEqual(2, bench.body("a").shape.?.frames[0].?.records.len);
    try testing.expectEqual(bench.body("a").shape, bench.body("b").shape);
    try testing.expect(bench.body("c").shape == null and bench.body("c").pending_shape == null);
    try testing.expect(bench.player.notes.contains("file not found: nothing"));
    // Later shapes were read as well, and are there at once.
    try bench.player.advance(6);
    try testing.expectEqual(1, bench.body("a").shape.?.frames[0].?.records.len);
}

test "ahead: what was asked for before the files changed is read again" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    try bench.write("one.vla", "P 1 0 0 1\n");
    try bench.player.command("declare global a");
    try bench.player.command("adjust a definition picture one");
    _ = try bench.ahead.poll(&bench.player);
    try bench.write("one.vla", "P 1 0 0 1\nL 0 1 0 1\n");
    try bench.library.markEdited("one.vla");
    try bench.wait();
    try testing.expectEqual(2, bench.body("a").shape.?.frames[0].?.records.len);
    // A change in the meantime counts.
    try bench.library.markEdited("one.vla");
    try bench.player.command("adjust a definition picture one");
    try bench.player.command("adjust a definition null");
    try bench.wait();
    try testing.expect(bench.body("a").shape == null);
}
