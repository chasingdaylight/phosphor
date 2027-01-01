//! The pictures of the documentation, which `phosphor doc-pictures` makes
//! and `build.zig` asks for. It imports nothing, so that `build.zig` can
//! read it.

/// Where the checked-in copies of the pictures are, from the top of the
/// repository. The pages link to them, so that they show on the web. The
/// build writes them, and a program that makes its own does not read them.
pub const folder = "docs/images/";

/// Before the file name of a picture: the name by which the program imports
/// the one that `build.zig` gives it.
pub const import_prefix = "doc-picture/";

/// A picture of one pixel, without its ending: what the program that makes
/// the pictures has in their place.
pub const blank = "src/gui/doc_pictures/blank";

/// File names without their ending. Each has a maker in
/// `../gui/doc_pictures/table.zig`.
pub const names = [_][]const u8{
    "window",
    "clocks",
    "stepping",
    "button-box",
    "dials",
    "dial-menu",
    "command-window",
    "inspector",
    "theater",
    "operator",
    "dome-winter-sky",
    "dome-solar-system",
    "settings-dialog",
    "theater-dialog",
    "statistics",
    "about",
    "editor",
    "help",
};

/// The pictures with labels. They are SVG files, in which the labels are
/// shapes over the picture; the others are PNG files.
pub const labeled = [_][]const u8{ "window", "clocks", "stepping", "button-box", "dials" };

/// Pictures in that folder that are made elsewhere.
pub const made_elsewhere = [_][]const u8{ "blender-show", "blender-theater", "dial-box-wiring" };

/// A picture stays as it is while a new one differs no more than this, so
/// that another graphics driver or run does not change the files.
pub const tolerance = struct {
    /// The most that red, green, or blue of a pixel may differ, of 255.
    pub const channel = 12;
    /// How many pixels of a million may differ by more.
    pub const pixels_per_million = 10;
};

/// The window that the pictures show, in pixels.
pub const window_width = 1600;
pub const window_height = 860;
/// The theater view alone, and the dome master alone.
pub const theater_width = 1600;
pub const theater_height = 900;
pub const dome_size = 800;
/// The size at which the dome master is drawn.
pub const dome_drawn = 2048;

/// Seconds into the scene at which the window is shown, and at which the
/// second dome master is taken.
pub const window_at = 12;
pub const solar_system_at = 30;

/// The settings file that the dialogs name: no folder of a real computer.
pub const settings_file = "C:\\Phosphor\\bin\\site_info";
/// The time zone of the clocks, so that they do not depend on the computer.
pub const time_zone = "US/Eastern";

/// The labels on the pictures: a color that the window does not use, the
/// text on it, and the sizes in pixels.
pub const label = struct {
    pub const fill = 0xc49bff;
    pub const ink = 0x120a24;
    /// Of the letters, without the room between lines.
    pub const font_size = 15;
    /// How many times larger the outlines of the letters are read.
    pub const font_measure = 16;
    /// Of the corners of a label.
    pub const corner = 4;
    /// Around the words.
    pub const pad = 5;
    /// The line from a label to what it names, and the dot at its end.
    pub const line_width = 2;
    pub const dot_radius = 4;
    /// Room for a row of labels above or below a picture.
    pub const row = 36;
};

/// The seat of the audience picture: the place of the eye in meters, as
/// `Theater.stand` takes it, where it looks, and the height of the view, in
/// degrees.
pub const seat = struct {
    pub const eye = .{ -2.91, 1.26, 1.28 };
    pub const heading = -60;
    pub const pitch = 18;
    pub const view = 50;
};

/// Where the picture from the desk of the operator looks, in degrees: a
/// little left and lower, so that the desk and its monitors are in it.
pub const operator = struct {
    pub const heading = -8;
    pub const pitch = 4;
};

/// The inside of the editor window in its picture.
pub const editor_width = 640;
pub const editor_height = 300;

/// Pictures per second that the status bar names.
pub const shown_rate = 60;
