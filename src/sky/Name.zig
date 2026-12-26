//! The bodies of the solar system that the Digistar knows by name.
//! Its five asteroids and five comets were the user's to choose, and
//! are not here.
const std = @import("std");

pub const Name = enum(i32) {
    // The numbers are SPICE's.
    sun = 10,
    mercury = 199,
    venus = 299,
    earth = 399,
    mars = 499,
    jupiter = 599,
    saturn = 699,
    uranus = 799,
    neptune = 899,
    pluto = 999,
    moon = 301,
    phobos = 401,
    deimos = 402,
    io = 501,
    europa = 502,
    ganymede = 503,
    callisto = 504,
    amalthea = 505,
    himalia = 506,
    elara = 507,
    pasiphae = 508,
    sinope = 509,
    lysithea = 510,
    carme = 511,
    ananke = 512,
    mimas = 601,
    enceladus = 602,
    tethys = 603,
    dione = 604,
    rhea = 605,
    titan = 606,
    hyperion = 607,
    iapetus = 608,
    phoebe = 609,
    ariel = 701,
    umbriel = 702,
    titania = 703,
    oberon = 704,
    miranda = 705,
    triton = 801,
    nereid = 802,
    charon = 901,
    halley = 1000036,

    pub fn find(word: []const u8) ?Name {
        for (std.enums.values(Name)) |name| {
            if (std.ascii.eqlIgnoreCase(word, @tagName(name))) return name;
        }
        return null;
    }
};
