//! What a show command does, in terms of the interpreter.
const DiscProjector = @import("DiscProjector.zig");
const TimeCode = @import("TimeCode.zig");

/// A value of an object or the observer, up to three numbers, that commands
/// set and `/until` changes gradually.
pub const Prop = enum {
    /// Light years.
    position,
    /// Right ascension, declination, and heading in degrees.
    attitude,
    scale,
    /// Percent. For the observer: the brightness of everything.
    brightness,
    parameter,
    frame,
    /// Animation frames per second.
    animate,
    position_rate,
    attitude_rate,
    /// Forward, left, and up per second, along the axes of the object.
    slide_rate,
    /// Yaw, pitch, and roll about its own axes, in degrees per second.
    turn_rate,
    /// Yaw, pitch, and roll of a gradual relative turn so far.
    turn,
    /// From here on, observer only. Brightness of trails in percent.
    trails,
    /// Yaw, pitch, and roll in degrees.
    zenith,
    zenith_rate,
    backaway,
    /// Julian ephemeris date.
    date,
    /// Days per second.
    date_rate,
    /// Speed of the rotation of the Earth; 1 is normal.
    diurnal,
};

pub const Frame = enum { stellar, obstinate, galactic, precess };

/// `disk` and `phased` face the observer; `phased` is lit on the side toward
/// the Sun.
pub const Rendering = enum { off, dot, disk, phased };

pub const Set = struct {
    /// Null for the observer.
    target: ?[]const u8 = null,
    prop: Prop,
    value: [3]f64,
    relative: bool = false,
};

/// A star in two words, `bs 4295` or `tau cet`; the second may be empty.
pub const Star = [2][]const u8;

/// The heading while facing something, or its rate in degrees per second.
pub const Roll = struct { angle: f64, rate: bool = false };

/// What `face` points the forward axis at.
pub const Goal = union(enum) {
    observer,
    object: []const u8,
    star: Star,
    point: [3]f64,
    attitude: [3]f64,
};

/// What pressing a programmed button does.
pub const Job = union(enum) {
    none,
    play: []const u8,
    /// Draws the object, or erases it if drawn.
    object: Drawn,
    body: struct { name: []const u8, show: enum { dot, orrery, trail } },
    level: u8,
    pause,
};

/// What `show` reports.
pub const Report = enum {
    all,
    backaway,
    blink,
    bodies,
    brightness,
    cartesian,
    celestial,
    date,
    date_rate,
    definition,
    directory,
    draw,
    galactic,
    globals,
    inertial,
    info,
    jed,
    locals,
    memberships,
    obstinate,
    parent,
    precess,
    resultant,
    scale,
    showtime,
    spherical,
    stellar,
    synchronize,
    trails,
    update,
    zenith,
};

pub const StarReport = enum {
    bayer,
    bs,
    declination,
    distance,
    dm,
    english,
    flamsteed,
    gc,
    hd,
    parallax,
    ra,
    sao,
    spectral,
    starnumber,
    vmag,
};

pub const Synchronize = union(enum) {
    mode: TimeCode.Mode,
    /// Seconds.
    at: struct { code: f64, wait: bool },
};

/// Runs the show fast up to a time; `hold` stops it there.
pub const Forward = struct { seconds: f64, hold: bool };

/// What the dials turn. The words are kept as written for
/// `dials/variable.zig`, which knows what a dial can have.
pub const Dials = union(enum) {
    on,
    off,
    column: struct { number: u8, command: []const []const u8, object: ?[]const u8 },
};

pub const Buttons = union(enum) {
    on,
    off,
    clear_all,
    level: u8,
    label: struct { level: u8, number: u8, text: []const u8 },
    job: struct { level: u8, number: u8, job: Job },
    clear: struct { level: u8, number: u8 },
};

/// The lights in the theater, as on their buttons.
pub const Lights = union(enum) { house: bool, cove: bool, strobe, status };

/// Where the time code comes from; `auto` is the file while it plays, or else
/// the input.
pub const AudioSource = enum { auto, file, input };

/// Sound, to come. Times are in seconds.
pub const Audio = union(enum) {
    /// Null goes on with the file at hand.
    play: ?[]const u8,
    pause,
    stop,
    goto: f64,
    goto_code: f64,
    /// Percent.
    volume: f64,
    source: AudioSource,
    status,
};

/// Null for the observer.
pub const Move = struct { target: ?[]const u8, by: [3]f64 };

pub const Pair = struct { name: []const u8, other: []const u8 };
pub const Drawn = struct { name: []const u8, frame: Frame };

pub const Action = union(enum) {
    declare: struct { name: []const u8, global: bool },
    picture: struct { name: []const u8, path: []const u8 },
    /// `other` is the object that shares its shape.
    ibid: Pair,
    undefine: []const u8,
    set: Set,
    terrestrial: struct { latitude: f64 = 0, longitude: f64 = 0, heading: f64 = 0, here: bool = false },
    /// Right ascension, declination, and heading on the equator of date.
    celestial: Set,
    goto_object: struct { target: ?[]const u8, name: []const u8 },
    goto_star: struct { target: ?[]const u8, star: Star },
    /// Yaw, pitch, and roll from the current attitude.
    turn: Move,
    /// Forward, left, and up from the current position.
    slide: Move,
    goto_stop: ?[]const u8,
    attitude_stop: ?[]const u8,
    face: struct { target: ?[]const u8, goal: Goal, roll: ?Roll },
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
    /// Has no effect.
    depth: []const u8,
    /// Null saves the observer.
    save: ?[]const u8,
    /// Null resets everything.
    reset: ?[]const u8,
    directory: []const u8,
    play: struct { path: []const u8, clock: f64 },
    include: []const u8,
    /// With a slot: for the audience.
    message: struct { text: []const u8, dome: ?u8 },
    /// `unit` is the unit for lengths.
    report: struct { what: Report, target: ?[]const u8, unit: ?[]const u8, dome: ?u8 },
    star_report: struct { what: StarReport, star: Star, dome: ?u8 },
    /// A dome slot; null for the operator display.
    clear: ?u8,
    buttons: Buttons,
    dials: Dials,
    beam: bool,
    lens_cover: bool,
    lights: Lights,
    audio: Audio,
    disc: struct { which: DiscProjector.Which, change: DiscProjector.Change },
    output: union(enum) { stop, run: struct { seconds: ?f64, continuous: bool } },
    /// The present moment.
    date_now,
    /// Hours of local time today.
    date_today: f64,
    /// `every` is in seconds; null means once.
    date_step: struct { days: f64, every: ?f64 },
    synchronize: Synchronize,
    advance: Forward,
    showtime: Forward,
    /// The most show time one picture may skip.
    most_advance: f64,
    /// Milliseconds between pictures.
    update: f64,
    /// Purpose unknown.
    target: []const u8,
    main,
    /// Seconds, or null until the operator goes on.
    pause: ?f64,
    @"continue",
    stop,
    tour_begin,
    tour_end,
    end,
    /// Understood, but does not affect the picture.
    ignored,
};
