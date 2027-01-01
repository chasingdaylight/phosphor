//! The asteroids and comets that are in the operator's slots at first, for
//! `../sky/SmallBodies.zig`, in the order of its `names`.
const physical = @import("physical.zig");
const Orbit = @import("../sky/Orbit.zig");
const SmallBodies = @import("../sky/SmallBodies.zig");

/// The defaults. The orbits of those with a name are from the JPL Small-Body
/// Database (solutions 103, 51, and 73),
/// <https://ssd.jpl.nasa.gov/tools/sbdb_lookup.html>; see
/// `../data/sources.csv`. Their radii are rounded: Eris from Sicardy et al.
/// 2011, Nature 478, 493; Sedna from Pal et al. 2012, A&A 541, L6; Hyakutake
/// from the same database. The others
/// are no real bodies, but what a Digistar II has there.
pub const defaults = [SmallBodies.names.len]SmallBodies.Slot{
    .{
        .orbit = .{
            .epoch_mjd_jpl = Orbit.mjdJplOf(2461200.5),
            .inclination = 43.92582795,
            .lan = 36.00477044,
            .lop = 186.79969403,
            .sma = 67.93394688,
            .period = 559.9480644,
            .ecc = 0.4382385348,
            .mean_lon = 38.5741283,
            .parent = .sun,
        },
        .radius = 1163000,
        .notes = "Eris (2003 UB313)",
    },
    .{
        .orbit = .{
            .epoch_mjd_jpl = Orbit.mjdJplOf(2461200.5),
            .inclination = 11.92527583,
            .lan = 144.50616627,
            .lop = 95.60493886,
            .sma = 543.71952891,
            .period = 12678.8503179,
            .ecc = 0.8598824585,
            .mean_lon = 94.20063326,
            .parent = .sun,
        },
        .radius = 500000,
        .notes = "Sedna",
    },
    .{
        .orbit = .{
            .epoch_mjd_jpl = 0,
            .inclination = 1.0000002,
            .lan = 1.0000002,
            .lop = 2.0000004,
            .sma = 2.2,
            .period = 1.5,
            .ecc = 0.6,
            .mean_lon = 3.0000004,
            .parent = .sun,
        },
        .radius = 0.5,
        .notes = "",
    },
    .{
        .orbit = .{
            .epoch_mjd_jpl = 0,
            .inclination = 1.0000002,
            .lan = 1.0000002,
            .lop = 2.0000004,
            .sma = 2.5,
            .period = 1.8,
            .ecc = 0.7,
            .mean_lon = 3.0000004,
            .parent = .sun,
        },
        .radius = 0.5,
        .notes = "",
    },
    .{
        .orbit = .{
            .epoch_mjd_jpl = Orbit.mjdJplOf(2456618.9968),
            .inclination = 162.23903,
            .lan = 58.145008,
            .lop = 169.993028,
            .sma = 2.8,
            .period = 2,
            .ecc = 0.8,
            .mean_lon = 169.993028,
            .parent = .sun,
        },
        .radius = 8500000,
        .notes = "",
    },
    .{
        .orbit = .{
            .epoch_mjd_jpl = Orbit.mjdJplOf(2456618.9968),
            .inclination = 162.23903,
            .lan = 58.145008,
            .lop = 169.993028,
            .sma = 38.0353015721,
            .period = 10.000393299,
            .ecc = 0.96275997,
            .mean_lon = 167.828018,
            .parent = .sun,
        },
        .radius = 8500000,
        .notes = "",
    },
    .{
        .orbit = .{
            .epoch_mjd_jpl = Orbit.mjdJplOf(2450157.5),
            .inclination = 124.92204939,
            .lan = 188.04513199,
            .lop = 318.22025297,
            .sma = 2124.75544439,
            .period = 97944.6915593,
            .ecc = 0.999891647,
            .mean_lon = 318.21977603,
            .parent = .sun,
        },
        .radius = 2100,
        .notes = "Hyakutake (C/1996 B2)",
    },
    .{
        .orbit = .{
            .epoch_mjd_jpl = 0,
            .inclination = 1.0000002,
            .lan = 1.0000002,
            .lop = 2.0000004,
            .sma = 3,
            .period = 2,
            .ecc = 0.95,
            .mean_lon = 3.0000004,
            .parent = .sun,
        },
        .radius = 0.5,
        .notes = "",
    },
    .{
        .orbit = .{
            .epoch_mjd_jpl = 0,
            .inclination = 1.0000002,
            .lan = 1.0000002,
            .lop = 2.0000004,
            .sma = 4,
            .period = 3,
            .ecc = 0.91,
            .mean_lon = 3.0000004,
            .parent = .sun,
        },
        .radius = 0.5,
        .notes = "",
    },
    .{
        .orbit = .{
            .epoch_mjd_jpl = 0,
            .inclination = 1.0000002,
            .lan = 1.0000002,
            .lop = 2.0000004,
            .sma = 5,
            .period = 4,
            .ecc = 0.92,
            .mean_lon = 3.0000004,
            .parent = .sun,
        },
        .radius = 0.5,
        .notes = "",
    },
};
