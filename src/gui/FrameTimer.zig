//! Times the parts of a frame, so that a frame that took too long can say
//! where the time went.
const std = @import("std");
const timing = @import("../constants/frames.zig");

const FrameTimer = @This();

pub const Part = enum { show, renderer, drawing, showing };

io: std.Io,
part_start: std.Io.Timestamp,
/// Seconds spent in each part.
spent: std.EnumArray(Part, f64) = .initFill(0),

pub fn begin(io: std.Io, now: std.Io.Timestamp) FrameTimer {
    return .{ .io = io, .part_start = now };
}

/// Call it when that part of the frame is done.
pub fn endPart(stall: *FrameTimer, part: Part) void {
    const now = std.Io.Clock.awake.now(stall.io);
    stall.spent.getPtr(part).* += @as(f64, @floatFromInt(stall.part_start.durationTo(now).toNanoseconds())) / std.time.ns_per_s;
    stall.part_start = now;
}

fn nameOf(part: Part) []const u8 {
    return switch (part) {
        .show => "running the show",
        .renderer => "waiting for the renderer",
        .drawing => "drawing the panes",
        .showing => "showing the panes",
    };
}

/// What to tell the operator; null if the frame was quick enough.
pub fn report(stall: *const FrameTimer, arena: std.mem.Allocator) error{OutOfMemory}!?[]const u8 {
    var total: f64 = 0;
    var longest: Part = .show;
    for (std.enums.values(Part)) |part| {
        total += stall.spent.get(part);
        if (stall.spent.get(part) > stall.spent.get(longest)) longest = part;
    }
    if (total <= timing.longest_frame) return null;
    return try arena.print("The window stood still for {d:.1} s, {d:.1} s of it {s}.", .{ total, stall.spent.get(longest), nameOf(longest) });
}
