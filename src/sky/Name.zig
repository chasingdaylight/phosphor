//! The solar system bodies that shows know by name.
const std = @import("std");

pub const Name = enum {
    sun,
    // The planets.
    mercury,
    venus,
    earth,
    mars,
    jupiter,
    saturn,
    uranus,
    neptune,
    pluto,
    // Their moons.
    moon,
    phobos,
    deimos,
    io,
    europa,
    ganymede,
    callisto,
    amalthea,
    himalia,
    elara,
    pasiphae,
    sinope,
    lysithea,
    carme,
    ananke,
    mimas,
    enceladus,
    tethys,
    dione,
    rhea,
    titan,
    hyperion,
    iapetus,
    phoebe,
    ariel,
    umbriel,
    titania,
    oberon,
    miranda,
    triton,
    nereid,
    charon,
    halley,
    // Bodies of the operator, set in the planet editor.
    asteroid1,
    asteroid2,
    asteroid3,
    asteroid4,
    asteroid5,
    comet1,
    comet2,
    comet3,
    comet4,
    comet5,

    pub fn find(word: []const u8) ?Name {
        for (std.enums.values(Name)) |name| {
            if (std.ascii.eqlIgnoreCase(word, @tagName(name))) return name;
        }
        return null;
    }
};
