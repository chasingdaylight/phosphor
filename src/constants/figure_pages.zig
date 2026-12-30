//! The pages with the constellation figures: which stars they show and
//! label, how the stars of other sets are matched, and where those sets are.
const Asterism = @import("../figure_pages/Asterism.zig");
const IntendedStarRule = @import("../figure_pages/IntendedStarRule.zig");
const std = @import("std");

/// Stars to this magnitude are drawn, and can be labeled.
pub const faintest = 6;
/// Each region has labels for so many stars, however faint they are.
pub const min_labels = 5;
/// Degrees. Of stars closer than this, only the brightest is labeled.
pub const close = 0.05;
/// A star is in a region only if all of its corners are nearer than a third
/// of a turn: this is the least cosine.
pub const min_cosine = -0.5;

/// A region is searched as far as its corners reach, and this much more as
/// a cosine, for the rounding.
pub const cap_margin = 1e-9;

/// Degrees. A star is looked for this far from a given place.
pub const search_radius = 0.3;
/// A degree off counts like so many magnitudes.
pub const magnitudes_per_degree = 20;
/// Within `reach` degrees of a star, one that is `brighter` magnitudes
/// brighter is the one that is meant. The widest is last.
pub const meant = [_]IntendedStarRule{
    .{ .reach = 0.02, .brighter = 0 },
    .{ .reach = 0.15, .brighter = 0.5 },
    .{ .reach = 0.45, .brighter = 1 },
};

/// Figures that are not constellations: `../objects/figures.zig` has their
/// keys too.
pub const asterisms = [_]Asterism{
    .{ .key = "dip", .name = "Big Dipper" },
    .{ .key = "ldp", .name = "Little Dipper" },
    .{ .key = "str", .name = "Summer Triangle" },
    .{ .key = "wtr", .name = "Winter Triangle" },
    .{ .key = "wcr", .name = "Winter Circle" },
};
/// A constellation whose figure has another name than its abbreviation.
pub const renamed = [_][2][]const u8{.{ "crv", "cor" }};
/// The set that Phosphor has; the gallery page shows it.
pub const own_set = "Phosphor";

/// The Bayer letters as the labels show them, from alpha.
pub const letters = [_][]const u8{ "α", "β", "γ", "δ", "ε", "ζ", "η", "θ", "ι", "κ", "λ", "μ", "ν", "ξ", "ο", "π", "ρ", "σ", "τ", "υ", "φ", "χ", "ψ", "ω" }; // cspell:disable-line

/// The lines of the IAU and Sky & Telescope, as traced by O. Frohn, and
/// their license.
pub const iau_lines = "https://raw.githubusercontent.com/ofrohn/d3-celestial/master/data/constellations.lines.json";
pub const iau_license = "https://raw.githubusercontent.com/ofrohn/d3-celestial/master/LICENSE";
/// The western figures of Stellarium 0.19.2, by Hipparcos numbers.
pub const stellarium_lines = "https://raw.githubusercontent.com/Stellarium/stellarium/v0.19.2/skycultures/western/constellationship.fab";
/// Asked for the HR and HD numbers and the places of those stars.
pub const wikidata = "https://query.wikidata.org/sparql";
/// Stars by Hipparcos number; `{s}` is a list of these.
pub const hipparcos_query =
    \\SELECT ?hip ?hr ?hd ?ra ?dec WHERE {{ VALUES ?hip {{ {s} }}
    \\?it p:P528 ?s. ?s ps:P528 ?hip.
    \\OPTIONAL {{ ?it p:P528 ?a. ?a ps:P528 ?hr; pq:P972 wd:Q499138 }}
    \\OPTIONAL {{ ?it p:P528 ?b. ?b ps:P528 ?hd; pq:P972 wd:Q111130 }}
    \\OPTIONAL {{ ?it wdt:P6257 ?ra; wdt:P6258 ?dec }} }}
;
/// So many stars in one question.
pub const stars_per_query = 100;
/// The largest file that is read or fetched, in bytes.
pub const largest_file = 64 << 20;
/// A server that sends nothing for this long is given up.
pub const timeout: std.Io.Duration = .fromSeconds(60);

/// The files in the cache folder.
pub const cache = struct {
    pub const iau_lines = "iau-lines.json";
    pub const iau_license = "iau-lines-license.txt";
    pub const stellarium_lines = "stellarium-lines.fab";
    /// `{d}` counts the questions from 0.
    pub const hipparcos = "wikidata-hipparcos-{d}.csv";
};
