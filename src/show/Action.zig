//! What one show-file command does, in the interpreter's terms.

/// A value of an object, or of the observer, that commands set and
/// `/until` changes gradually. Each is up to three numbers.
pub const Prop = enum {
    /// Light years.
    position,
    /// Right ascension, declination, heading; all in degrees.
    attitude,
    scale,
    /// Percent. The observer's is the brightness of everything.
    brightness,
    parameter,
    frame,
    /// Animation frames per second.
    animate,
    position_rate,
    attitude_rate,
    /// Observer only from here on. Yaw, pitch, roll in degrees.
    zenith,
    zenith_rate,
    backaway,
    /// Julian ephemeris date.
    date,
    /// Days per second.
    date_rate,
};

pub const Frame = enum { stellar, obstinate, galactic, precess };

pub const Set = struct {
    /// Null for the observer.
    target: ?[]const u8 = null,
    prop: Prop,
    value: [3]f64,
    relative: bool = false,
};

pub const Pair = struct { name: []const u8, other: []const u8 };
pub const Drawn = struct { name: []const u8, frame: Frame };

pub const Action = union(enum) {
    declare: struct { name: []const u8, global: bool },
    picture: struct { name: []const u8, path: []const u8 },
    /// `other` is the object whose shape is shared.
    ibid: Pair,
    undefine: []const u8,
    set: Set,
    terrestrial: struct { latitude: f64 = 0, longitude: f64 = 0, heading: f64 = 0, here: bool = false },
    goto_object: struct { target: ?[]const u8, name: []const u8 },
    draw: Drawn,
    erase: Drawn,
    erase_all,
    /// `other` is the member.
    member_add: Pair,
    member_remove: Pair,
    member_none: []const u8,
    focus: struct { name: []const u8, level: u8 },
    sharp: struct { name: []const u8, on: bool },
    passes: struct { name: []const u8, count: u8 },
    /// Null resets everything.
    reset: ?[]const u8,
    directory: []const u8,
    play: struct { path: []const u8, clock: f64 },
    include: []const u8,
    tour_begin,
    tour_end,
    end,
    /// Understood; without effect on the picture.
    ignored,
    /// Affects the picture; not interpreted yet.
    unsupported,
};
