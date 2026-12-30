//! The asteroids and comets that are in the operator's slots at first, for
//! `../sky/SmallBodies.zig`, in the order of its `names`.
const physical = @import("physical.zig");
const SmallBodies = @import("../sky/SmallBodies.zig");

/// The defaults. The orbits of those with a name are from the JPL Small-Body
/// Database (solutions 103, 51, and 73),
/// <https://ssd.jpl.nasa.gov/tools/sbdb_lookup.html>; see
/// `../data/sources.csv`. Their radii are rounded: Eris from Sicardy et al.
/// 2011, Nature 478, 493; Sedna from Pal et al. 2012, A&A 541, L6; Hyakutake
/// from the same database. The others
/// are no real bodies, but what a Digistar II has there.
pub const defaults = [SmallBodies.names.len]SmallBodies.Slot{
    .{ .orbit = .{ .epoch = 2461200.5, .inclination = 43.92582795, .node = 36.00477044, .perihelion = 186.79969403, .axis = 67.93394688, .year = 559.9480644, .eccentricity = 0.4382385348, .longitude = 38.5741283, .parent = .sun }, .radius = 1163000, .notes = "Eris (2003 UB313)" },
    .{ .orbit = .{ .epoch = 2461200.5, .inclination = 11.92527583, .node = 144.50616627, .perihelion = 95.60493886, .axis = 543.71952891, .year = 12678.8503179, .eccentricity = 0.8598824585, .longitude = 94.20063326, .parent = .sun }, .radius = 500000, .notes = "Sedna" },
    .{ .orbit = .{ .epoch = physical.j2000, .inclination = 1.0000002, .node = 1.0000002, .perihelion = 2.0000004, .axis = 2.2, .year = 1.5, .eccentricity = 0.6, .longitude = 3.0000004, .parent = .sun }, .radius = 0.5, .notes = "" },
    .{ .orbit = .{ .epoch = physical.j2000, .inclination = 1.0000002, .node = 1.0000002, .perihelion = 2.0000004, .axis = 2.5, .year = 1.8, .eccentricity = 0.7, .longitude = 3.0000004, .parent = .sun }, .radius = 0.5, .notes = "" },
    .{ .orbit = .{ .epoch = 2456618.9968, .inclination = 162.23903, .node = 58.145008, .perihelion = 169.993028, .axis = 2.8, .year = 2, .eccentricity = 0.8, .longitude = 169.993028, .parent = .sun }, .radius = 8500000, .notes = "" },
    .{ .orbit = .{ .epoch = 2456618.9968, .inclination = 162.23903, .node = 58.145008, .perihelion = 169.993028, .axis = 38.0353015721, .year = 10.000393299, .eccentricity = 0.96275997, .longitude = 167.828018, .parent = .sun }, .radius = 8500000, .notes = "" },
    .{ .orbit = .{ .epoch = 2450157.5, .inclination = 124.92204939, .node = 188.04513199, .perihelion = 318.22025297, .axis = 2124.75544439, .year = 97944.6915593, .eccentricity = 0.999891647, .longitude = 318.21977603, .parent = .sun }, .radius = 2100, .notes = "Hyakutake (C/1996 B2)" },
    .{ .orbit = .{ .epoch = physical.j2000, .inclination = 1.0000002, .node = 1.0000002, .perihelion = 2.0000004, .axis = 3, .year = 2, .eccentricity = 0.95, .longitude = 3.0000004, .parent = .sun }, .radius = 0.5, .notes = "" },
    .{ .orbit = .{ .epoch = physical.j2000, .inclination = 1.0000002, .node = 1.0000002, .perihelion = 2.0000004, .axis = 4, .year = 3, .eccentricity = 0.91, .longitude = 3.0000004, .parent = .sun }, .radius = 0.5, .notes = "" },
    .{ .orbit = .{ .epoch = physical.j2000, .inclination = 1.0000002, .node = 1.0000002, .perihelion = 2.0000004, .axis = 5, .year = 4, .eccentricity = 0.92, .longitude = 3.0000004, .parent = .sun }, .radius = 0.5, .notes = "" },
};
