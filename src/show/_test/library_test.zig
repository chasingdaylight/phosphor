const std = @import("std");
const Library = @import("../Library.zig");
const Maker = @import("../compiled/_test/Maker.zig");
const Player = @import("../Player.zig");

const testing = std.testing;

/// The text says 30 percent, the compiled show 60.
const text = "0:00\tdeclare global tree\n\tadjust tree brightness 30\n\tend\n";

fn compiled(arena: std.mem.Allocator) ![]u8 {
    var maker: Maker = try .init(arena);
    try maker.declare(0, "tree");
    try maker.brightness(0, 1, 60, 0);
    try maker.end(0);
    return maker.finish();
}

const Bench = struct {
    state: std.heap.ArenaAllocator,
    tmp: testing.TmpDir,
    library: Library,
    player: Player,

    fn init(bench: *Bench) !void {
        bench.state = .init(testing.allocator);
        const arena = bench.state.allocator();
        bench.tmp = testing.tmpDir(.{});
        const root = try arena.print(".zig-cache/tmp/{s}", .{bench.tmp.sub_path});
        bench.library = .init(testing.allocator, testing.io, root, root);
        bench.player = try .init(arena, &bench.library, .{ .latitude = 0, .longitude = 0 });
    }

    fn deinit(bench: *Bench) void {
        bench.library.deinit();
        bench.tmp.cleanup();
        bench.state.deinit();
    }

    fn write(bench: *Bench, name: []const u8, bytes: []const u8) !void {
        try bench.tmp.dir.writeFile(testing.io, .{ .sub_path = name, .data = bytes });
    }

    /// Brightness of the tree after playing the show.
    fn brightness(bench: *Bench, show: []const u8) !f64 {
        try testing.expect(try bench.player.play(show, bench.player.whereLive(), 1));
        try bench.player.advance(bench.player.time + 1);
        const stage = &bench.player.stage;
        return stage.bodies.items[stage.find("tree").?].values.get(.brightness)[0];
    }
};

test "a show is found as a text, compiled, or both" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    const bytes = try compiled(bench.state.allocator());
    try bench.write("both.sfa", text);
    try bench.write("both.sf", bytes);
    try bench.write("alone.sf", bytes);
    try testing.expectEqual(60, try bench.brightness("alone"));
    try testing.expectEqual(0, bench.player.notes.count());
    try testing.expectEqual(30, try bench.brightness("both"));
    try testing.expectEqual(30, try bench.brightness("both.sfa"));
    // Reported once.
    const said = "both: the compiled file differs in 1 line; the text is used";
    try testing.expectEqual(1, bench.player.notes.get(said).?);
    try testing.expectEqual(60, try bench.brightness("both.sf"));
    try testing.expect(!try bench.player.play("neither", bench.player.whereLive(), 1));
}

test "a text that was edited here stands alone" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    try bench.write("park.sfa", text);
    try bench.write("park.sf", try compiled(bench.state.allocator()));
    const file = (try bench.library.textFile("park", bench.player.whereLive())).?;
    try bench.library.markEdited(file);
    try testing.expectEqual(30, try bench.brightness("park"));
    try testing.expectEqual(0, bench.player.notes.count());
}

test "a show that plays itself ends" {
    var bench: Bench = undefined;
    try bench.init();
    defer bench.deinit();
    try bench.write("loop.sfa", "0:00\tplay loop\n\tend\n");
    try testing.expect(try bench.player.play("loop", bench.player.whereLive(), 1));
    try bench.player.advance(bench.player.time + 1);
    try testing.expectEqual(1, bench.player.notes.count());
    try testing.expect(std.mem.endsWith(u8, bench.player.notes.keys()[0], "shows began at once, so loop does not begin"));
}
