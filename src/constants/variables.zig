//! The names of the variables that hold the site's settings, in the
//! environment and in the file `site_info`, for `../site/Settings.zig`.

// The Digistar's own.

pub const site = "DS_SITE";
pub const latitude = "DS_SITE_LATITUDE";
pub const longitude = "DS_SITE_LONGITUDE";

// Phosphor's.

pub const dsuser = "PHOSPHOR_DSUSER";
pub const ad = "PHOSPHOR_AD";
/// Its name in the IANA Time Zone Database.
pub const time_zone = "PHOSPHOR_TIME_ZONE";
pub const defocus_core = "PHOSPHOR_DEFOCUS_CORE";
pub const defocus_penumbra = "PHOSPHOR_DEFOCUS_PENUMBRA";
pub const defocus_share = "PHOSPHOR_DEFOCUS_SHARE";
pub const scrollback = "PHOSPHOR_SCROLLBACK";
pub const theater_diameter = "PHOSPHOR_THEATER_DIAMETER";
pub const theater_tilt = "PHOSPHOR_THEATER_TILT";
pub const theater_rim = "PHOSPHOR_THEATER_RIM";
pub const theater_field = "PHOSPHOR_THEATER_FIELD";
pub const theater_light = "PHOSPHOR_THEATER_LIGHT";
pub const theater_seats = "PHOSPHOR_THEATER_SEATS";
pub const beam_width = "PHOSPHOR_BEAM_WIDTH";
pub const beam_brightness = "PHOSPHOR_BEAM_BRIGHTNESS";
pub const stars = "PHOSPHOR_STARS";
pub const stars_hyg = "PHOSPHOR_STARS_HYG";
pub const stars_gaia = "PHOSPHOR_STARS_GAIA";
pub const stars_hipparcos = "PHOSPHOR_STARS_HIPPARCOS";
pub const stars_yale = "PHOSPHOR_STARS_YALE";
/// After the name of a star catalog's variable: where to download it.
pub const mirrors_suffix = "_MIRRORS";

/// Variables that begin so are settings; others may stand for a folder.
pub const prefixes = [_][]const u8{ "DS_", "PHOSPHOR_" };
