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
    /// Forward, left and up per second, along the object's own axes.
    slide_rate,
    /// Yaw, pitch and roll in degrees per second about its own axes.
    turn_rate,
    /// Yaw, pitch and roll of a gradual relative turn so far.
    turn,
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

/// `disk` faces the observer; `phased` does too, with the side toward
/// the Sun lit.
pub const Rendering = enum { off, dot, disk, phased };

pub const Set = struct {
    /// Null for the observer.
    target: ?[]const u8 = null,
    prop: Prop,
    value: [3]f64,
    relative: bool = false,
};

/// What `face` points the forward axis at.
pub const Goal = union(enum) {
    observer,
    object: []const u8,
    point: [3]f64,
    attitude: [3]f64,
};

/// What pressing a programmed button does.
pub const Job = union(enum) {
    none,
    play: []const u8,
    /// Draws the object, or erases it if it is drawn.
    object: Drawn,
    body: struct { name: []const u8, trail: bool },
    level: u8,
    pause,
};

/// What `show` tells about; `other` is not told yet.
pub const Report = enum { showtime, date, jed, zenith, backaway, cartesian, inertial, brightness, scale, globals, stellar, obstinate, galactic, precess, other };

pub const Buttons = union(enum) {
    on,
    off,
    clear_all,
    level: u8,
    label: struct { level: u8, number: u8, text: []const u8 },
    job: struct { level: u8, number: u8, job: Job },
    clear: struct { level: u8, number: u8 },
};

/// Null for the observer.
pub const Move = struct { target: ?[]const u8, by: [3]f64 };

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
    /// Yaw, pitch and roll from the current attitude.
    turn: Move,
    /// Forward, left and up from the current position.
    slide: Move,
    goto_stop: ?[]const u8,
    attitude_stop: ?[]const u8,
    face: struct { target: ?[]const u8, goal: Goal, roll: ?f64 },
    face_stop: ?[]const u8,
    /// Text without its quotes.
    characters: struct { name: []const u8, text: []const u8 },
    /// Null stops the blinking.
    blink: struct { name: []const u8, group: ?u8 },
    blink_group: struct { group: u8, period: f64, on: f64, offset: f64 },
    initialize: struct { definitions: bool, memberships: bool },
    /// How a body of the solar system is drawn; null for its trail.
    body: struct { name: []const u8, rendering: Rendering },
    trail: struct { name: []const u8, on: bool },
    init_bodies,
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
    message: []const u8,
    report: struct { what: Report, target: ?[]const u8 },
    buttons: Buttons,
    pause,
    @"continue",
    stop,
    tour_begin,
    tour_end,
    end,
    /// Understood; without effect on the picture.
    ignored,
    /// Affects the picture; not interpreted yet.
    unsupported,
};
