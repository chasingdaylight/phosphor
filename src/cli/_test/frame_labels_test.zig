const std = @import("std");
const sysinfo = @import("builtin");
const FrameCodes = @import("../FrameCodes.zig");
const FrameLabels = @import("../FrameLabels.zig");
const Settings = @import("../../theater/Settings.zig");

const testing = std.testing;

fn expectCodes(codes: FrameCodes, frame: usize, followed: ?f64, render: []const u8, sync: []const u8) !void {
    var buffer: FrameCodes.Buffer = undefined;
    try testing.expectEqualStrings(render, codes.code(&buffer, .render, frame, followed));
    try testing.expectEqualStrings(sync, codes.code(&buffer, .sync, frame, followed));
}

fn expectTitles(codes: FrameCodes, render: []const u8, sync: []const u8) !void {
    var buffer: FrameCodes.Buffer = undefined;
    try testing.expectEqualStrings(render, codes.title(&buffer, .render));
    try testing.expectEqualStrings(sync, codes.title(&buffer, .sync));
}

test "frame codes: whole rates as the window" {
    const codes: FrameCodes = .init(30, &.{});
    try expectTitles(codes, "Render SMPTE 30", "Sync SMPTE 30");
    try testing.expect(codes.codesMatch());
    try expectCodes(codes, 0, null, "00:00:00:00", "00:00:00:00");
    try expectCodes(codes, 45, null, "00:00:01:15", "00:00:01:15");
    try expectCodes(codes, 30 * 3725 + 29, null, "01:02:05:29", "01:02:05:29");
    // A show that follows a code.
    try expectCodes(codes, 45, 3600.5, "01:00:00:15", "01:00:00:15");
    const odd: FrameCodes = .init(12.5, &.{});
    try expectTitles(odd, "Render SMPTE 12.5", "Sync SMPTE 12.5");
    try expectCodes(odd, 13, null, "00:00:01:00", "00:00:01:00");
}

test "frame codes: NTSC rates count the frames" {
    const drops: FrameCodes = .init(29.97, &.{ .sync_dropframe = true });
    try expectTitles(drops, "Render SMPTE 29.97 DF", "Sync SMPTE 29.97 DF");
    try testing.expect(drops.codesMatch());
    try expectCodes(drops, 1799, null, "00:00:59;29", "00:00:59;29");
    try expectCodes(drops, 1800, null, "00:01:00;02", "00:01:00;02");
    try expectCodes(drops, 17982, null, "00:10:00;00", "00:10:00;00");
    const plain: FrameCodes = .init(30000.0 / 1001.0, &.{ .sync_dropframe = false });
    try expectTitles(plain, "Render SMPTE 29.97 NDF", "Sync SMPTE 29.97 NDF");
    try expectCodes(plain, 1800, null, "00:01:00:00", "00:01:00:00");
    try expectCodes(plain, 107_999, null, "00:59:59:29", "00:59:59:29");
    const film: FrameCodes = .init(23.976, &.{});
    try expectTitles(film, "Render SMPTE 23.976", "Sync SMPTE 23.976");
    try expectCodes(film, 24 * 61 + 23, null, "00:01:01:23", "00:01:01:23");
}

test "frame codes: another rate for the code that the show follows" {
    const codes: FrameCodes = .init(60, &.{ .sync_fps = .@"29.97", .sync_dropframe = true });
    try expectTitles(codes, "Render SMPTE 60", "Sync SMPTE 29.97 DF");
    try testing.expect(!codes.codesMatch());
    try expectCodes(codes, 90, null, "00:00:01:30", "00:00:01;14");
    try expectCodes(codes, 3600, null, "00:01:00:00", "00:00:59;28");
    try expectCodes(codes, 90, 60.5, "00:01:00:30", "00:01:00;15");
    const slow: FrameCodes = .init(25, &.{ .sync_fps = .@"29.97", .sync_dropframe = false });
    try expectTitles(slow, "Render SMPTE 25", "Sync SMPTE 29.97 NDF");
    try expectCodes(slow, 25 * 1001, null, "00:16:41:00", "00:16:40:00");
}

test "frame labels: beside the dome or left out" {
    if (sysinfo.target.os.tag != .windows) return error.SkipZigTest;
    const same: FrameCodes = .init(30, &.{});
    const two: FrameCodes = .init(30, &.{ .sync_fps = .@"59.94", .sync_dropframe = false });
    for ([_]u32{ 512, 1024, 2048, 4096, 16384 }) |side| {
        try testing.expect(FrameLabels.init(side, &same).render);
        try testing.expect(!FrameLabels.init(side, &same).sync);
        try testing.expect(FrameLabels.init(side, &two).sync);
    }
    try testing.expect(FrameLabels.init(4096, &same).height < 4 * FrameLabels.init(1024, &same).height);
    try testing.expect(!FrameLabels.init(64, &same).render);
    try testing.expect(!FrameLabels.init(16, &two).sync);
}

test "frame labels: no pixel of the dome is touched" {
    if (sysinfo.target.os.tag != .windows) return error.SkipZigTest;
    const side = 512;
    const codes: FrameCodes = .init(30, &.{ .sync_fps = .@"59.94", .sync_dropframe = false });
    const labels: FrameLabels = .init(side, &codes);
    const pixels = try testing.allocator.alloc(u8, side * side * 4);
    defer testing.allocator.free(pixels);
    @memset(pixels, 0);
    labels.stamp(pixels, &codes, 123, null);
    var lit: usize = 0;
    for (0..side) |row| for (0..side) |column| {
        if (pixels[4 * (row * side + column)] == 0) continue;
        lit += 1;
        const x = @as(f32, @floatFromInt(column)) + 0.5 - side / 2;
        const y = @as(f32, @floatFromInt(row)) + 0.5 - side / 2;
        try testing.expect(x < 0 and @sqrt(x * x + y * y) > side / 2);
    };
    try testing.expect(lit > 500);
}
