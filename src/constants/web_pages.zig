//! The web pages of Phosphor.

pub const home = "https://github.com/chasingdaylight/phosphor";
/// Before the path of a file: on `main`, which matches the latest release.
pub const files = home ++ "/blob/main/";
/// The page of the constellations, which the build writes and the program
/// has in it.
pub const constellations = "constellations.html";
/// What the documentation links to for that page: the latest release, which
/// has it as a file. The help window opens the page of the program instead.
pub const constellations_download = home ++ "/releases/latest#constellations";
