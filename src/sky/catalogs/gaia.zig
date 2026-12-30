//! Gaia Data Release 3: values of its table `gaia_source` from the archive,
//! separated by commas, or a table of VizieR (I/355/gaiadr3), separated by
//! tabs. It has no numbers of other catalogs and lacks the brightest stars.
//! <https://gea.esac.esa.int/archive/documentation/GDR3/>
const std = @import("std");
const physical = @import("../../constants/physical.zig");
const gaia_constants = @import("../../constants/gaia.zig");
const Csv = @import("../Csv.zig");
const Entry = @import("Entry.zig");

pub fn read(arena: std.mem.Allocator, bytes: []const u8) Entry.ReadError![]Entry {
    const tabs = std.mem.findScalar(u8, bytes[0..@min(bytes.len, 1 << 16)], '\t') != null;
    var csv: Csv = .initSeparator(bytes, if (tabs) '\t' else ',');
    if (!csv.has("phot_g_mean_mag") and !csv.has("Gmag")) return error.NotThisCatalog;
    var list: std.ArrayList(Entry) = .empty;
    while (csv.next()) {
        const ra = Entry.number(&csv, &.{ "ra", "RA_ICRS" }) orelse continue;
        const dec = Entry.number(&csv, &.{ "dec", "DE_ICRS" }) orelse continue;
        var entry: Entry = .at(physical.gaia_epoch, ra, dec, Entry.number(&csv, &.{ "pmra", "pmRA" }), Entry.number(&csv, &.{ "pmdec", "pmDE" }));
        entry.distance = Entry.distanceFromParallax(Entry.number(&csv, &.{ "parallax", "Plx" }), Entry.number(&csv, &.{ "parallax_error", "e_Plx" }));
        entry.radial_velocity = Entry.number(&csv, &.{ "radial_velocity", "RV" });
        if (Entry.number(&csv, &.{ "phot_g_mean_mag", "Gmag" })) |g_magnitude| {
            entry.magnitude = visualMagnitude(g_magnitude, Entry.number(&csv, &.{ "bp_rp", "BP-RP" }) orelse gaia_constants.default_color);
        }
        try list.append(arena, entry);
    }
    return list.items;
}

/// The magnitude V from the Gaia magnitude G and color.
fn visualMagnitude(g_magnitude: f64, color: f64) f64 {
    const factors = gaia_constants.factors;
    const c = std.math.clamp(color, gaia_constants.bluest, gaia_constants.reddest);
    return g_magnitude - (factors[0] + c * (factors[1] + c * (factors[2] + c * factors[3])));
}
