//! The names of the variables that hold the site's settings, in the
//! environment and in the file `site_info`, for `../site/Settings.zig`.

// The Digistar's own.

pub const site = "DS_SITE";
pub const latitude = "DS_SITE_LATITUDE";
pub const longitude = "DS_SITE_LONGITUDE";

// Phosphor's.

pub const dsuser = "PHOSPHOR_DSUSER";
pub const ad = "PHOSPHOR_AD";
pub const defocus_core = "PHOSPHOR_DEFOCUS_CORE";
pub const defocus_penumbra = "PHOSPHOR_DEFOCUS_PENUMBRA";
pub const defocus_share = "PHOSPHOR_DEFOCUS_SHARE";
pub const scrollback = "PHOSPHOR_SCROLLBACK";
pub const stars = "PHOSPHOR_STARS";
pub const stars_hyg = "PHOSPHOR_STARS_HYG";
pub const stars_gaia = "PHOSPHOR_STARS_GAIA";
pub const stars_hipparcos = "PHOSPHOR_STARS_HIPPARCOS";
pub const stars_yale = "PHOSPHOR_STARS_YALE";
/// After the name of a star catalog's variable: where to download it.
pub const mirrors_suffix = "_MIRRORS";

/// Variables that begin so are settings; others may stand for a folder.
pub const prefixes = [_][]const u8{ "DS_", "PHOSPHOR_" };
