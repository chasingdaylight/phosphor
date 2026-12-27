//! One of the two optional projectors beside the Digistar, for a picture of
//! the Sun or the Moon. Phosphor has neither: it only keeps and reports their
//! settings.
const std = @import("std");

const DiscProjector = @This();

pub const Which = enum { sun, moon };

pub const Setting = enum {
    ambient,
    attitude,
    attitude_rate,
    aureole,
    brightness,
    color,
    setcolor,
    cutoff,
    cutangle,
    flatstart,
    flatend,
    iris,
    picture,
    scale,
    setstart,
    setend,

    /// How many numbers the setting has.
    pub fn count(setting: Setting) usize {
        return switch (setting) {
            .attitude, .attitude_rate, .color, .setcolor => 3,
            .ambient, .aureole, .brightness, .cutoff, .cutangle, .flatstart, .flatend, .iris, .picture, .scale, .setstart, .setend => 1,
        };
    }
};

pub const Change = union(enum) {
    /// Reports the settings.
    status,
    reset,
    beam: bool,
    autoiris: bool,
    raised: bool,
    set: struct { setting: Setting, value: [3]f64 },
};

beam: bool = false,
autoiris: bool = false,
/// The elevator is up.
raised: bool = false,
/// Only those that a show has set.
settings: std.EnumMap(Setting, [3]f64) = .empty,

pub fn apply(disc: *DiscProjector, change: Change) void {
    switch (change) {
        .status => {},
        .reset => disc.* = .{},
        .beam => |on| disc.beam = on,
        .autoiris => |on| disc.autoiris = on,
        .raised => |up| disc.raised = up,
        .set => |it| disc.settings.put(it.setting, it.value),
    }
}

pub fn text(disc: *const DiscProjector, arena: std.mem.Allocator, which: Which) error{OutOfMemory}![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    try out.print(arena, "{t} projector: beam {s}, automatic iris {s}, elevator {s}", .{
        which, if (disc.beam) "on" else "off", if (disc.autoiris) "on" else "off", if (disc.raised) "up" else "down",
    });
    var settings = disc.settings;
    var each = settings.iterator();
    while (each.next()) |entry| {
        try out.print(arena, ", {t}", .{entry.key});
        for (entry.value[0..entry.key.count()]) |number| try out.print(arena, " {d}", .{number});
    }
    return out.items;
}
