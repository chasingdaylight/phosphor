//! The default site settings, for `../site/Settings.zig`: the Boonshoft
//! Museum of Discovery in Dayton, Ohio, whose user files Phosphor was made
//! with. The beam settings are in `display.zig`, those of the theater in
//! `theater.zig`.
const Source = @import("../sky/catalogs/source.zig").Source;

pub const name = "Boonshoft Museum of Discovery";
/// Degrees and minutes; south and west are negative.
pub const latitude = "39:46";
pub const longitude = "-84:12";
/// That of the computer Phosphor runs on.
pub const time_zone = "system";
/// Beside the current folder.
pub const dsuser = "../dsuser";
pub const stars: Source = .sao;
