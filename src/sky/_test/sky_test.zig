const std = @import("std");
const Kernels = @import("../Kernels.zig");
const Name = @import("../Name.zig").Name;
const theory = @import("../theory.zig");
const vec = @import("../../render/vec.zig");
const horizons = @import("horizons.zig");

const testing = std.testing;

/// Degrees between two directions.
fn apart(a: vec.Vec, b: vec.Vec) f64 {
    const cosine = vec.dot(vec.normalize(a).?, vec.normalize(b).?);
    return std.math.radiansToDegrees(std.math.acos(std.math.clamp(cosine, -1, 1)));
}

fn center(name: Name) Name {
    return switch (@backingInt(name)) {
        301 => .earth,
        400...498 => .mars,
        500...598 => .jupiter,
        600...698 => .saturn,
        700...798 => .uranus,
        800...898 => .neptune,
        900...998 => .pluto,
        else => .sun,
    };
}

test "sky: the theories agree with JPL Horizons" {
    for (horizons.places) |place| {
        const name, const jed, const wanted = place;
        const got = vec.scale(vec.sub(theory.position(name, jed), theory.position(center(name), jed)), theory.au_km);
        const most: f64 = switch (name) {
            .pluto => 0.05,
            .halley => 0.1,
            .moon => 0.003,
            .titan, .phobos, .enceladus => 4,
            .io, .ganymede, .triton, .charon => 1,
            else => 0.002,
        };
        errdefer std.debug.print("{t} at {d}: {d:.5} degrees\n", .{ name, jed, apart(got, wanted) });
        try testing.expect(apart(got, wanted) < most);
        const far: f64 = if (most > 0.01) 0.05 else 0.0001;
        try testing.expectApproxEqRel(vec.length(wanted), vec.length(got), far);
    }
}

test "sky: far dates stay on the orbits" {
    for (std.enums.values(Name)) |name| for ([_]f64{ -1e6, 1e6 }) |years| {
        const far = vec.length(theory.position(name, theory.j2000 + years * 365.25));
        try testing.expect(far < 60);
    };
}

/// A small SPK: `target` from `center`, still at `place` for ten days.
fn kernel(buffer: *[3 * 1024 + 256]u8, endian: std.lang.Endian, target: i32, from: i32, place: [3]f64) []const u8 {
    @memset(buffer, 0);
    const put = struct {
        fn int(bytes: *[4]u8, value: i32, order: std.lang.Endian) void {
            std.mem.writeInt(i32, bytes, value, order);
        }
        fn double(bytes: *[8]u8, value: f64, order: std.lang.Endian) void {
            std.mem.writeInt(u64, bytes, @bitCast(value), order);
        }
    };
    @memcpy(buffer[0..8], "DAF/SPK ");
    for ([_]struct { usize, i32 }{ .{ 8, 2 }, .{ 12, 6 }, .{ 76, 2 }, .{ 80, 2 } }) |it| put.int(buffer[it[0]..][0..4], it[1], endian);
    @memcpy(buffer[88..96], if (endian == .big) "BIG-IEEE" else "LTL-IEEE");
    const days = 86400.0;
    const page = buffer[1024..2048];
    for ([_]f64{ 0, 0, 1, -5 * days, 5 * days }, 0..) |value, i| put.double(page[8 * i ..][0..8], value, endian);
    for ([_]i32{ target, from, 1, 2, 385, 396 }, 0..) |value, i| put.int(page[40 + 4 * i ..][0..4], value, endian);
    // One record of two factors for each axis, then the directory.
    const words = [_]f64{ 0, 5 * days, place[0], 0, place[1], 0, place[2], 0 } ++ [_]f64{ -5 * days, 10 * days, 8, 1 };
    for (words, 0..) |value, i| put.double(buffer[3072 + 8 * i ..][0..8], value, endian);
    return buffer[0 .. 3072 + 8 * words.len];
}

test "sky: kernels, the later one first, and a list of them" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const au = theory.au_km;
    var buffer: [3 * 1024 + 256]u8 = undefined;
    const files = [_]struct { []const u8, std.lang.Endian, i32, i32, [3]f64 }{
        .{ "sun.bsp", .little, 10, 0, .{ au, 0, 0 } },
        .{ "mars.bsp", .big, 4, 0, .{ 3 * au, 0, 0 } },
        .{ "late.bsp", .little, 4, 0, .{ au, 0, 5 * au } },
    };
    for (files) |it| try tmp.dir.writeFile(testing.io, .{ .sub_path = it[0], .data = kernel(&buffer, it[1], it[2], it[3], it[4]) });
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "all.tm", .data =
        \\KPL/MK
        \\ KERNELS_TO_LOAD = ( 'not this' )
        \\\begindata
        \\ PATH_VALUES = ( 'la' )
        \\ PATH_SYMBOLS = ( 'A' )
        \\ KERNELS_TO_LOAD = ( 'leap.tls', 'mars.+'
        \\   'bsp', '$Ate.bsp' )
        \\\begintext
        \\
    });
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "leap.tls", .data = "KPL/LSK\n" });
    var names: [512]u8 = undefined;
    const at = ".zig-cache/tmp/";
    var kernels: Kernels = .init(testing.allocator, testing.io);
    defer kernels.deinit();
    try kernels.furnish(try std.mem.print(&names, at ++ "{s}/sun.bsp", .{tmp.sub_path}));
    try kernels.furnish(try std.mem.print(&names, at ++ "{s}/mars.bsp", .{tmp.sub_path}));
    for ([_]f64{ 2, 0, 0 }, kernels.position(.mars, theory.j2000 + 1).?) |a, b| try testing.expectApproxEqAbs(a, b, 1e-12);
    try testing.expect(kernels.position(.mars, theory.j2000 + 6) == null);
    try testing.expect(kernels.position(.venus, theory.j2000) == null);
    try kernels.furnish(try std.mem.print(&names, at ++ "{s}/all.tm", .{tmp.sub_path}));
    try kernels.furnish("no/such.bsp");
    for ([_]f64{ 0, 0, 5 }, kernels.position(.mars, theory.j2000 + 1).?) |a, b| try testing.expectApproxEqAbs(a, b, 1e-12);
    try testing.expectEqual(@as(usize, 1), kernels.problems.items.len);
    try testing.expectEqual(error.KernelNotRead, kernels.problems.items[0].err);
}

test "sky: DE405, where someone has put it" {
    std.Io.Dir.cwd().access(testing.io, "kernels/de405.bsp", .{}) catch return error.SkipZigTest;
    var kernels: Kernels = .init(testing.allocator, testing.io);
    defer kernels.deinit();
    try kernels.furnish("kernels/de405.bsp");
    try testing.expectEqual(@as(usize, 0), kernels.problems.items.len);
    var seen: usize = 0;
    for (horizons.places) |place| {
        const name, const jed, const wanted = place;
        if (center(name) != .sun and name != .moon) continue;
        const from = kernels.position(center(name), jed) orelse vec.Vec{ 0, 0, 0 };
        const got = vec.scale(vec.sub(kernels.position(name, jed) orelse continue, from), theory.au_km);
        errdefer std.debug.print("{t} at {d}: {d:.6} degrees\n", .{ name, jed, apart(got, wanted) });
        try testing.expect(apart(got, wanted) < 0.0002);
        seen += 1;
    }
    try testing.expect(seen > 12);
}
