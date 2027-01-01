//! The names of the variables with the site settings, in the environment and
//! in the file `site_info`, for `../site/Settings.zig`.

// Digistar variables.

pub const site = "DS_SITE";
pub const latitude = "DS_SITE_LATITUDE";
pub const longitude = "DS_SITE_LONGITUDE";

// Phosphor variables.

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
pub const theater_dark = "PHOSPHOR_THEATER_DARK";
pub const theater_bright = "PHOSPHOR_THEATER_BRIGHT";
pub const theater_seat_reflectivity = "PHOSPHOR_THEATER_SEAT_REFLECTIVITY";
pub const cove_red = "PHOSPHOR_COVE_RED";
pub const cove_green = "PHOSPHOR_COVE_GREEN";
pub const cove_blue = "PHOSPHOR_COVE_BLUE";
pub const strobe_taper = "PHOSPHOR_STROBE_TAPER";
pub const theater_seats = "PHOSPHOR_THEATER_SEATS";
pub const render_fps = "PHOSPHOR_RENDER_FPS";
pub const sync_fps = "PHOSPHOR_SYNC_FPS";
pub const sync_dropframe = "PHOSPHOR_SYNC_DROPFRAME";
pub const beam_width = "PHOSPHOR_BEAM_WIDTH";
pub const beam_brightness = "PHOSPHOR_BEAM_BRIGHTNESS";
pub const beam_saturation = "PHOSPHOR_BEAM_SATURATION";
pub const stars = "PHOSPHOR_STARS";
pub const stars_hyg = "PHOSPHOR_STARS_HYG";
pub const stars_gaia = "PHOSPHOR_STARS_GAIA";
pub const stars_hipparcos = "PHOSPHOR_STARS_HIPPARCOS";
pub const stars_yale = "PHOSPHOR_STARS_YALE";
/// The serial port of the dial box, such as `COM3`.
pub const dialbox_port = "PHOSPHOR_DIALBOX_PORT";
/// Added to the variable of a star catalog: where to download it.
pub const mirrors_suffix = "_MIRRORS";

/// Variables with these prefixes are settings; others may stand for a folder.
pub const prefixes = [_][]const u8{ "DS_", "PHOSPHOR_" };
