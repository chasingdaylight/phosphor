//! What the site's settings are until they are changed, for
//! `../site/Settings.zig`: the Boonshoft Museum of Discovery in Dayton, Ohio,
//! whose user files Phosphor was made with. The beam's are in `display.zig`,
//! the theater's in `theater.zig`.
const Source = @import("../sky/catalogs/source.zig").Source;

pub const name = "Boonshoft Museum of Discovery";
/// Degrees and minutes; south and west are negative.
pub const latitude = "39:46";
pub const longitude = "-84:12";
/// Beside the current folder.
pub const dsuser = "../dsuser";
pub const stars: Source = .sao;
