//! The buttons for the lights in the theater, beside the system buttons.
//! The command `lights` does the same. On a Digistar II, they were not part of
//! it.
const std = @import("std");
const Lights = @import("Action.zig").Lights;
const Player = @import("Player.zig");
const Strobe = @import("Strobe.zig");

/// Space for a label.
pub const Space = [24]u8;

pub const Room = enum {
    house,
    strobe,
    cove,

    /// The lamp of the cove lights shows where they go, or went last.
    pub fn lit(button: Room, player: *const Player) bool {
        return switch (button) {
            .strobe => player.stage.strobe.age != null,
            .house => player.stage.house,
            .cove => player.stage.cove.up,
        };
    }

    /// Lines of text, the same size as on the system buttons.
    pub fn label(button: Room, player: *const Player, space: *Space) []const u8 {
        return switch (button) {
            .strobe => "Strobe\nFlash",
            .house => if (player.stage.house) "House\nLights\nOn" else "House\nLights\nOff",
            .cove => std.mem.print(space, "Cove\nLights\n{d} %", .{percent(player)}) catch "Cove\nLights",
        };
    }

    /// `taper` is that of the strobe, in seconds.
    pub fn press(button: Room, player: *Player, taper: f64) error{OutOfMemory}!void {
        switch (button) {
            .strobe => try player.stage.change(.{ .strobe = taper }),
            .house => try player.stage.change(.{ .house = !player.stage.house }),
            .cove => {
                var lights = player.stage.cove;
                lights.press();
                try player.stage.change(.{ .cove = lights });
            },
        }
    }
};

pub fn applyLights(player: *Player, command: Lights) error{OutOfMemory}!void {
    const stage = &player.stage;
    switch (command) {
        .house => |on| try stage.change(.{ .house = on }),
        .cove => |up| {
            var lights = stage.cove;
            lights.fade(up);
            try stage.change(.{ .cove = lights });
        },
        .strobe => try stage.change(.{ .strobe = player.taper }),
        .status => try player.addMessage(.message, try player.arena.print("house lights {s}, cove lights {d} %", .{ if (stage.house) "on" else "off", percent(player) })),
    }
}

/// How far up the cove lights are.
pub fn percent(player: *const Player) u32 {
    return @intFromFloat(@round(100 * player.stage.cove.level));
}
