//! What shows set of the devices around the Digistar that Phosphor does
//! not have: kept, but without effect.
const std = @import("std");
const act = @import("Action.zig");
const DiscProjector = @import("DiscProjector.zig");

const Devices = @This();

/// What a dial turns: the words of the command, and the object.
pub const Dial = struct { command: []const []const u8, object: ?[]const u8 };
/// Time code sent out, from `from` on, since the stage time `began`.
pub const Output = struct { from: f64, continuous: bool, began: f64 };

discs: std.EnumArray(DiscProjector.Which, DiscProjector) = .initFill(.{}),
dials_on: bool = false,
/// By the number of the column.
dials: std.AutoHashMapUnmanaged(u8, Dial) = .empty,
output: ?Output = null,
/// Of `set target`, whose use is not known.
target: ?[]const u8 = null,

pub fn turn(devices: *Devices, arena: std.mem.Allocator, change: act.Dials) error{OutOfMemory}!void {
    switch (change) {
        .on => devices.dials_on = true,
        .off => devices.dials_on = false,
        .column => |it| if (it.command.len == 0) {
            _ = devices.dials.remove(it.number);
        } else {
            try devices.dials.put(arena, it.number, .{ .command = it.command, .object = it.object });
        },
    }
}
