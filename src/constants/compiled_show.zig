//! The numbers that a compiled show (`.sf`) has for its commands and their
//! forms, for the readers in `../show/compiled/`. No show that is known has
//! the numbers that are missing here.

/// The file around the records.
pub const file = struct {
    pub const magic = 0x8F9E8D9C;
    pub const header_size = 24;
    /// Where the header has the size of the file and the number of records.
    pub const size_at = 4;
    pub const count_at = 8;
    /// Zeros at the end.
    pub const trailer_size = 8;
};

/// The size of a record, in bytes.
pub const size = struct {
    /// Without operands but for the older ones: length, time, command and
    /// a zero.
    pub const least = 24;
    /// A longer one is taken for damage.
    pub const most = 1024;
    pub const multiple = 8;
};

/// Where the words that every record begins with are, in bytes.
pub const at = struct {
    pub const size = 0;
    pub const time = 4;
    pub const command = 8;
    /// Always 0.
    pub const zero = 12;
};

/// The table that an object is in. The locals of a show have other numbers.
pub const table = struct {
    pub const bodies = -1;
    pub const globals = -2;
    pub const observer = -4;
    pub const stars = -5;
};

/// The bodies of the solar system, from 1.
pub const body_names = [_][]const u8{
    "earth",  "jupiter",   "mars",   "mercury",   "neptune",   "pluto",     "saturn",    "uranus",    "venus",
    "sun",    "amalthea",  "ananke", "ariel",     "callisto",  "carme",     "charon",    "deimos",    "dione",
    "elara",  "enceladus", "europa", "ganymede",  "himalia",   "hyperion",  "iapetus",   "io",        "lysithea",
    "mimas",  "miranda",   "moon",   "nereid",    "oberon",    "pasiphae",  "phobos",    "phoebe",    "rhea",
    "sinope", "tethys",    "titan",  "titania",   "triton",    "umbriel",   "halley",    "comet1",    "comet2",
    "comet3", "comet4",    "comet5", "asteroid1", "asteroid2", "asteroid3", "asteroid4", "asteroid5",
};

pub const Command = enum(u32) {
    adjust = 0,
    attitude = 1,
    backaway = 2,
    body = 3,
    buttons = 4,
    clear = 5,
    @"continue" = 6,
    date = 7,
    declare = 8,
    dials = 9,
    draw = 10,
    end = 11,
    erase = 12,
    face = 13,
    goto = 14,
    initialize = 16,
    main = 17,
    pause = 19,
    play = 20,
    projector = 21,
    reset = 22,
    set = 23,
    show = 24,
    stop = 25,
    synchronize = 26,
    tour = 27,
    save = 31,
    initialize_bodies = 32,
    initialize_memberships = 34,
};

/// Where a thing is drawn.
pub const Frame = enum(u32) { stellar = 0, galactic = 1, precess = 2, obstinate = 3 };
/// In place of a frame, for `erase`.
pub const erase_all = 4;
/// Any other number ends the tour.
pub const tour_begin = 1;

pub const Projector = enum(u32) { beam_on = 0, beam_off = 1, cover_closed = 2, cover_open = 3 };

pub const Synchronize = enum(u32) { follow = 0, ignore = 1, lock = 2, at = 3 };

pub const Adjust = enum(u32) {
    blink = 0,
    brightness = 1,
    animate = 2,
    picture = 3,
    ibid = 4,
    undefine = 5,
    characters = 7,
    focus = 8,
    member_add = 9,
    member_none = 10,
    member_remove = 11,
    scale = 12,
    parameter = 13,
    frame = 14,
    sharp = 15,
    passes = 16,
};

pub const Attitude = enum(u32) {
    celestial = 0,
    celestial_rate = 1,
    inertial = 2,
    inertial_rate = 3,
    relative = 4,
    relative_rate = 5,
    stop = 6,
    terrestrial = 7,
    terrestrial_here = 8,
    /// Added to the rate it has.
    rate_change = 10,
};

pub const Goto = enum(u32) { position = 0, rate = 1, relative = 2, relative_rate = 3, object = 4, stop = 5 };

pub const Face = enum(u32) { point = 0, object = 1, stop = 2, attitude = 3 };
/// Any other number is without a roll.
pub const Roll = enum(u32) { rate = 1, angle = 2 };

pub const Body = enum(u32) { disk = 0, phased = 1, dot = 2, off = 3, trail_on = 4, trail_off = 5 };

pub const Buttons = enum(u32) {
    clear = 0,
    pause = 1,
    level_button = 2,
    on = 3,
    off = 4,
    object = 5,
    body = 6,
    play = 7,
    label = 9,
    level = 10,
};
pub const ButtonBody = enum(u32) { dot = 0, orrery = 1, trail = 2 };

pub const Dials = enum(u32) { on = 0, off = 1, column = 2 };
/// What a dial turns.
pub const Dial = enum(u32) {
    scale = @bitCast(@as(i32, -1)),
    nothing = 0,
    goto_cartesian = 1,
    attitude_inertial = 5,
    attitude_inertial_rate = 6,
    backaway = 7,
    brightness = 13,
    date = 14,
    vectors = 15,
};

pub const Date = enum(u32) { date = 0, rate = 1, now = 2, today = 3, diurnal = 4, step = 5, diurnal_change = 6, rate_change = 7 };

pub const Set = enum(u32) {
    /// Also `advance`, if `advance` is what follows.
    showtime = 1,
    zenith = 2,
    most_advance = 3,
    directory = 4,
    update = 5,
    zenith_rate = 6,
    brightness = 7,
    trails = 8,
    blink = 9,
};
pub const advance = 1;

/// The reports that show something in the picture.
pub const Show = enum(u32) {
    update = 0,
    cartesian = 1,
    inertial = 4,
    star_name = 13,
    date = 15,
    showtime = 16,
    message = 17,
    star_ra = 21,
    star_declination = 22,
    star_distance = 23,
    synchronize = 28,
    all = 32,
    date_rate = 43,
};
