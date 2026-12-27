//! The star catalogs that an operator may choose from: what they are
//! called, whose terms they are under, where they are downloaded and who
//! reads them. None but the first comes with Phosphor.
const std = @import("std");
const Entry = @import("Entry.zig");
const gaia = @import("gaia.zig");
const hipparcos = @import("hipparcos.zig");
const hyg = @import("hyg.zig");
const yale = @import("yale.zig");

pub const Source = enum {
    /// The built-in table, made from the SAO catalog and Wikidata.
    sao,
    hyg,
    gaia,
    hipparcos,
    yale,

    pub fn title(source: Source) []const u8 {
        return switch (source) {
            .sao => "SAO and others, built in",
            .hyg => "HYG",
            .gaia => "Gaia DR3",
            .hipparcos => "Hipparcos",
            .yale => "Yale, the Digistar II's own",
        };
    }

    /// A word for the operator on what may be done with it.
    pub fn terms(source: Source) []const u8 {
        return switch (source) {
            .sao => "",
            .hyg => "CC BY-SA 4.0",
            .gaia, .hipparcos => "ESA, not for commercial use",
            .yale => "no terms stated",
        };
    }

    /// Where a download is kept, in Phosphor's folder.
    pub fn fileName(source: Source) []const u8 {
        return switch (source) {
            .sao => "",
            .hyg => "stars/hyg.csv.gz",
            .gaia => "stars/gaia.csv",
            .hipparcos => "stars/hip_main.dat",
            .yale => "stars/bsc5.dat.gz",
        };
    }

    /// Tried one after the other.
    pub fn mirrors(source: Source) []const []const u8 {
        return switch (source) {
            .sao => &.{},
            .hyg => &.{
                "https://codeberg.org/astronexus/hyg/media/branch/main/data/hyg/CURRENT/hyg_v44.csv.gz",
                "https://raw.githubusercontent.com/astronexus/HYG-Database/main/hyg/CURRENT/hygdata_v40.csv.gz",
                "https://raw.githubusercontent.com/astronexus/HYG-Database/main/hyg/v3/hyg_v38.csv.gz",
            },
            .gaia => &.{
                "https://gea.esac.esa.int/tap-server/tap/sync" ++ gaia_query,
                "https://gaia.aip.de/tap/sync" ++ gaia_query,
                "https://gaia.ari.uni-heidelberg.de/tap/sync" ++ gaia_query,
            },
            .hipparcos => &.{
                "https://cdsarc.cds.unistra.fr/ftp/I/239/hip_main.dat",
                "https://vizier.cfa.harvard.edu/ftp/cats/I/239/hip_main.dat",
                "https://vizier.cfa.harvard.edu" ++ hipparcos_table,
                "https://vizier.idia.ac.za" ++ hipparcos_table,
            },
            .yale => &.{
                "https://cdsarc.cds.unistra.fr/ftp/V/50/catalog.gz",
                "https://vizier.cfa.harvard.edu/ftp/cats/V/50/catalog.gz",
                "http://tdc-www.harvard.edu/catalogs/bsc5.dat.gz",
            },
        };
    }

    /// `bytes` must stay as long as the entries.
    pub fn read(source: Source, arena: std.mem.Allocator, bytes: []const u8) Entry.ReadError![]Entry {
        return switch (source) {
            .sao => error.NotThisCatalog,
            .hyg => hyg.read(arena, bytes),
            .gaia => gaia.read(arena, bytes),
            .hipparcos => hipparcos.read(arena, bytes),
            .yale => yale.read(arena, bytes),
        };
    }
};

/// All that is as bright as the faintest star of the Digistar.
const gaia_query = "?REQUEST=doQuery&LANG=ADQL&FORMAT=csv&QUERY=SELECT%20source_id,ra,dec,parallax,parallax_error,pmra,pmdec,radial_velocity,phot_g_mean_mag,bp_rp%20FROM%20gaiadr3.gaia_source%20WHERE%20phot_g_mean_mag%3C8.1";
const hipparcos_table = "/viz-bin/asu-tsv?-source=I/239/hip_main&-out=HIP,HD,Vmag,RAICRS,DEICRS,Plx,e_Plx,pmRA,pmDE,SpType&-out.max=unlimited&Vmag=%3C8.5";
