//! Messages to and from a renderer, for the window or another program such as
//! the Blender add-on. wire.zig has the encoding. Those of the window go
//! through shared memory (`Ring`) to `../renderer/run.zig`, those of others
//! through a pipe (`Pipe`) to `../renderer/Server.zig`.
//!
//! The first few of each have numbers that must stay: a program of another
//! version may send them (`blender/phosphor/client.py`). Those of the window
//! are for one build only.
const View = @import("../gui/View.zig");
const Timed = @import("../show/change.zig").Timed;
const Theater = @import("../theater/Theater.zig");

/// Where the show was at a moment.
pub const Tick = struct {
    /// Nanoseconds by the system clock, which all processes share.
    clock: i64,
    /// Stage time.
    time: f64,
    /// Stage seconds per second from then on, until told otherwise.
    speed: f64,
};

/// A picture for another program.
pub const Frame = struct {
    /// Pixels per side.
    size: u32,
    exposure: f32,
    /// Of the beam.
    width: f32,
    /// Percent: how green the beam is.
    saturation: f32,
    /// Show time in seconds; null for a picture without the show.
    time: ?f64,
    /// Five for each dot or line: kind (0 dot, 1 move, 2 draw), position in dome
    /// space (+z the zenith, -y the front), and brightness.
    records: []const f32,

    pub const parts = 5;
};

/// The contents of a model file.
pub const Records = struct {
    parametric: bool,
    /// Nine for each: kind as above, position in light-years, brightness, and
    /// what parameter 1 adds to the last four.
    records: []const f32,

    pub const parts = 9;
};

pub const Loaded = struct {
    /// Length of the show.
    seconds: f64,
    /// What the show could not do, one per line.
    problems: []const u8,
};

pub const ToRenderer = union(enum(u32)) {
    /// Asks for the records of the model in this file.
    model: []const u8 = 0,
    /// Loads the show in this file.
    show: []const u8 = 1,
    frame: Frame = 2,

    /// The system handle of the window to show the pictures in; `view` says where
    /// in it.
    attach: u64 = 16,
    /// Replaces the stage, from the time of the new one on.
    state,
    change: Timed,
    tick: Tick,
    view: View,
    theater: Theater.Settings,
    visitor: Theater.Visitor,
    /// The separate windows to have.
    separate: View.Separate,
    /// Asks for the stage of the renderer, to continue from it.
    adopt,
    quit,
};

pub const FromRenderer = union(enum(u32)) {
    /// Why the request failed.
    refused: []const u8 = 0,
    model: Records = 1,
    show: Loaded = 2,
    /// Rows from the bottom; red, green, blue, and alpha.
    picture: []const u8 = 3,

    /// Name of the device that draws.
    ready: []const u8 = 16,
    /// Something came too late: send the whole stage.
    late,
    state,
    /// The separate windows there are, after the operator closed one or when a
    /// window asks to `adopt` the renderer.
    separate: View.Separate,
};
