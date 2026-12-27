//! The orbits of the planets, for `../sky/planets.zig`.
//!
//! Source: E. M. Standish and J. G. Williams, "Keplerian Elements for
//! Approximate Positions of the Major Planets", JPL,
//! <https://ssd.jpl.nasa.gov/planets/approx_pos.html>. Both tables, the
//! formula and the rows for Pluto are from there; see `../data/sources.md`.
//! What `planet_waves.zig` has is added to the first.
const Name = @import("../sky/Name.zig").Name;

/// Centuries from J2000: from when to when the first table alone is
/// used, and how long it takes to pass into the other.
pub const near_from = -2.0;
pub const near_to = 0.5;
pub const passing = 0.5;

/// A value at J2000, and how much it changes in a century.
pub const Moving = struct {
    at_j2000: f64,
    per_century: f64 = 0,

    pub fn at(moving: Moving, time: f64) f64 {
        return moving.at_j2000 + moving.per_century * time;
    }
};

/// Degrees and astronomical units, on the ecliptic and equinox of J2000.
pub const Elements = struct {
    axis: Moving,
    eccentricity: Moving,
    inclination: Moving,
    /// Mean longitude.
    longitude: Moving,
    /// Longitude of the perihelion.
    perihelion: Moving,
    /// Longitude of the ascending node.
    node: Moving,
    sway: Sway = .{},
};

/// What the great planets do to one another, in degrees of longitude:
/// `square` times the square of the centuries, and a slow swing.
const Sway = struct { square: f64 = 0, cosine: f64 = 0, sine: f64 = 0, degrees_per_century: f64 = 0 };

/// JPL's table 1, for 1800 to 2050. The Earth stands for the middle of the Earth and the Moon.
pub fn near(name: Name) ?Elements {
    return switch (name) {
        .mercury => .{
            .axis = .{ .at_j2000 = 0.38709927, .per_century = 0.00000037 },
            .eccentricity = .{ .at_j2000 = 0.20563593, .per_century = 0.00001906 },
            .inclination = .{ .at_j2000 = 7.00497902, .per_century = -0.00594749 },
            .longitude = .{ .at_j2000 = 252.2503235, .per_century = 149472.67411175 },
            .perihelion = .{ .at_j2000 = 77.45779628, .per_century = 0.16047689 },
            .node = .{ .at_j2000 = 48.33076593, .per_century = -0.12534081 },
        },
        .venus => .{
            .axis = .{ .at_j2000 = 0.72333566, .per_century = 0.0000039 },
            .eccentricity = .{ .at_j2000 = 0.00677672, .per_century = -0.00004107 },
            .inclination = .{ .at_j2000 = 3.39467605, .per_century = -0.0007889 },
            .longitude = .{ .at_j2000 = 181.9790995, .per_century = 58517.81538729 },
            .perihelion = .{ .at_j2000 = 131.60246718, .per_century = 0.00268329 },
            .node = .{ .at_j2000 = 76.67984255, .per_century = -0.27769418 },
        },
        .earth => .{
            .axis = .{ .at_j2000 = 1.00000261, .per_century = 0.00000562 },
            .eccentricity = .{ .at_j2000 = 0.01671123, .per_century = -0.00004392 },
            .inclination = .{ .at_j2000 = -0.00001531, .per_century = -0.01294668 },
            .longitude = .{ .at_j2000 = 100.46457166, .per_century = 35999.37244981 },
            .perihelion = .{ .at_j2000 = 102.93768193, .per_century = 0.32327364 },
            .node = .{ .at_j2000 = 0 },
        },
        .mars => .{
            .axis = .{ .at_j2000 = 1.52371034, .per_century = 0.00001847 },
            .eccentricity = .{ .at_j2000 = 0.0933941, .per_century = 0.00007882 },
            .inclination = .{ .at_j2000 = 1.84969142, .per_century = -0.00813131 },
            .longitude = .{ .at_j2000 = -4.55343205, .per_century = 19140.30268499 },
            .perihelion = .{ .at_j2000 = -23.94362959, .per_century = 0.44441088 },
            .node = .{ .at_j2000 = 49.55953891, .per_century = -0.29257343 },
        },
        .jupiter => .{
            .axis = .{ .at_j2000 = 5.202887, .per_century = -0.00011607 },
            .eccentricity = .{ .at_j2000 = 0.04838624, .per_century = -0.00013253 },
            .inclination = .{ .at_j2000 = 1.30439695, .per_century = -0.00183714 },
            .longitude = .{ .at_j2000 = 34.39644051, .per_century = 3034.74612775 },
            .perihelion = .{ .at_j2000 = 14.72847983, .per_century = 0.21252668 },
            .node = .{ .at_j2000 = 100.47390909, .per_century = 0.20469106 },
        },
        .saturn => .{
            .axis = .{ .at_j2000 = 9.53667594, .per_century = -0.0012506 },
            .eccentricity = .{ .at_j2000 = 0.05386179, .per_century = -0.00050991 },
            .inclination = .{ .at_j2000 = 2.48599187, .per_century = 0.00193609 },
            .longitude = .{ .at_j2000 = 49.95424423, .per_century = 1222.49362201 },
            .perihelion = .{ .at_j2000 = 92.59887831, .per_century = -0.41897216 },
            .node = .{ .at_j2000 = 113.66242448, .per_century = -0.28867794 },
        },
        .uranus => .{
            .axis = .{ .at_j2000 = 19.18916464, .per_century = -0.00196176 },
            .eccentricity = .{ .at_j2000 = 0.04725744, .per_century = -0.00004397 },
            .inclination = .{ .at_j2000 = 0.77263783, .per_century = -0.00242939 },
            .longitude = .{ .at_j2000 = 313.23810451, .per_century = 428.48202785 },
            .perihelion = .{ .at_j2000 = 170.9542763, .per_century = 0.40805281 },
            .node = .{ .at_j2000 = 74.01692503, .per_century = 0.04240589 },
        },
        .neptune => .{
            .axis = .{ .at_j2000 = 30.06992276, .per_century = 0.00026291 },
            .eccentricity = .{ .at_j2000 = 0.00859048, .per_century = 0.00005105 },
            .inclination = .{ .at_j2000 = 1.77004347, .per_century = 0.00035372 },
            .longitude = .{ .at_j2000 = -55.12002969, .per_century = 218.45945325 },
            .perihelion = .{ .at_j2000 = 44.96476227, .per_century = -0.32241464 },
            .node = .{ .at_j2000 = 131.78422574, .per_century = -0.00508664 },
        },
        // From the edition of 2020; JPL has since taken Pluto out.
        .pluto => .{
            .axis = .{ .at_j2000 = 39.48211675, .per_century = -0.00031596 },
            .eccentricity = .{ .at_j2000 = 0.2488273, .per_century = 0.0000517 },
            .inclination = .{ .at_j2000 = 17.14001206, .per_century = 0.00004818 },
            .longitude = .{ .at_j2000 = 238.92903833, .per_century = 145.20780515 },
            .perihelion = .{ .at_j2000 = 224.06891629, .per_century = -0.04062942 },
            .node = .{ .at_j2000 = 110.30393684, .per_century = -0.01183482 },
        },
        else => null,
    };
}

/// JPL's table 2a, for 3000 BC to 3000 AD, with table 2b as `sway`.
pub fn far(name: Name) ?Elements {
    return switch (name) {
        .mercury => .{
            .axis = .{ .at_j2000 = 0.38709843 },
            .eccentricity = .{ .at_j2000 = 0.20563661, .per_century = 0.00002123 },
            .inclination = .{ .at_j2000 = 7.00559432, .per_century = -0.00590158 },
            .longitude = .{ .at_j2000 = 252.25166724, .per_century = 149472.67486623 },
            .perihelion = .{ .at_j2000 = 77.45771895, .per_century = 0.15940013 },
            .node = .{ .at_j2000 = 48.33961819, .per_century = -0.12214182 },
        },
        .venus => .{
            .axis = .{ .at_j2000 = 0.72332102, .per_century = -0.00000026 },
            .eccentricity = .{ .at_j2000 = 0.00676399, .per_century = -0.00005107 },
            .inclination = .{ .at_j2000 = 3.39777545, .per_century = 0.00043494 },
            .longitude = .{ .at_j2000 = 181.9797085, .per_century = 58517.8156026 },
            .perihelion = .{ .at_j2000 = 131.76755713, .per_century = 0.05679648 },
            .node = .{ .at_j2000 = 76.67261496, .per_century = -0.27274174 },
        },
        .earth => .{
            .axis = .{ .at_j2000 = 1.00000018, .per_century = -0.00000003 },
            .eccentricity = .{ .at_j2000 = 0.01673163, .per_century = -0.00003661 },
            .inclination = .{ .at_j2000 = -0.00054346, .per_century = -0.01337178 },
            .longitude = .{ .at_j2000 = 100.46691572, .per_century = 35999.37306329 },
            .perihelion = .{ .at_j2000 = 102.93005885, .per_century = 0.3179526 },
            .node = .{ .at_j2000 = -5.11260389, .per_century = -0.24123856 },
        },
        .mars => .{
            .axis = .{ .at_j2000 = 1.52371243, .per_century = 0.00000097 },
            .eccentricity = .{ .at_j2000 = 0.09336511, .per_century = 0.00009149 },
            .inclination = .{ .at_j2000 = 1.85181869, .per_century = -0.00724757 },
            .longitude = .{ .at_j2000 = -4.56813164, .per_century = 19140.29934243 },
            .perihelion = .{ .at_j2000 = -23.91744784, .per_century = 0.45223625 },
            .node = .{ .at_j2000 = 49.71320984, .per_century = -0.26852431 },
        },
        .jupiter => .{
            .axis = .{ .at_j2000 = 5.20248019, .per_century = -0.00002864 },
            .eccentricity = .{ .at_j2000 = 0.0485359, .per_century = 0.00018026 },
            .inclination = .{ .at_j2000 = 1.29861416, .per_century = -0.00322699 },
            .longitude = .{ .at_j2000 = 34.33479152, .per_century = 3034.90371757 },
            .perihelion = .{ .at_j2000 = 14.27495244, .per_century = 0.18199196 },
            .node = .{ .at_j2000 = 100.29282654, .per_century = 0.13024619 },
            .sway = .{ .square = -0.00012452, .cosine = 0.06064060, .sine = -0.35635438, .degrees_per_century = 38.35125 },
        },
        .saturn => .{
            .axis = .{ .at_j2000 = 9.54149883, .per_century = -0.00003065 },
            .eccentricity = .{ .at_j2000 = 0.05550825, .per_century = -0.00032044 },
            .inclination = .{ .at_j2000 = 2.49424102, .per_century = 0.00451969 },
            .longitude = .{ .at_j2000 = 50.07571329, .per_century = 1222.11494724 },
            .perihelion = .{ .at_j2000 = 92.86136063, .per_century = 0.54179478 },
            .node = .{ .at_j2000 = 113.63998702, .per_century = -0.25015002 },
            .sway = .{ .square = 0.00025899, .cosine = -0.13434469, .sine = 0.87320147, .degrees_per_century = 38.35125 },
        },
        .uranus => .{
            .axis = .{ .at_j2000 = 19.18797948, .per_century = -0.00020455 },
            .eccentricity = .{ .at_j2000 = 0.0468574, .per_century = -0.0000155 },
            .inclination = .{ .at_j2000 = 0.77298127, .per_century = -0.00180155 },
            .longitude = .{ .at_j2000 = 314.20276625, .per_century = 428.49512595 },
            .perihelion = .{ .at_j2000 = 172.43404441, .per_century = 0.09266985 },
            .node = .{ .at_j2000 = 73.96250215, .per_century = 0.05739699 },
            .sway = .{ .square = 0.00058331, .cosine = -0.97731848, .sine = 0.17689245, .degrees_per_century = 7.67025 },
        },
        .neptune => .{
            .axis = .{ .at_j2000 = 30.06952752, .per_century = 0.00006447 },
            .eccentricity = .{ .at_j2000 = 0.00895439, .per_century = 0.00000818 },
            .inclination = .{ .at_j2000 = 1.7700552, .per_century = 0.000224 },
            .longitude = .{ .at_j2000 = 304.22289287, .per_century = 218.46515314 },
            .perihelion = .{ .at_j2000 = 46.68158724, .per_century = 0.01009938 },
            .node = .{ .at_j2000 = 131.78635853, .per_century = -0.00606302 },
            .sway = .{ .square = -0.00041348, .cosine = 0.68346318, .sine = -0.10162547, .degrees_per_century = 7.67025 },
        },
        // From the edition of 2020; JPL has since taken Pluto out.
        .pluto => .{
            .axis = .{ .at_j2000 = 39.48686035, .per_century = 0.00449751 },
            .eccentricity = .{ .at_j2000 = 0.24885238, .per_century = 0.00006016 },
            .inclination = .{ .at_j2000 = 17.1410426, .per_century = 0.00000501 },
            .longitude = .{ .at_j2000 = 238.96535011, .per_century = 145.18042903 },
            .perihelion = .{ .at_j2000 = 224.09702598, .per_century = -0.00968827 },
            .node = .{ .at_j2000 = 110.30167986, .per_century = -0.00809981 },
            .sway = .{ .square = -0.01262724 },
        },
        else => null,
    };
}
