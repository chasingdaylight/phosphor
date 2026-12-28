//! The desk of the operator, behind the seats. Meters; `side` is to the left
//! of the operator, who faces the front, and `back` is from the wall of the
//! desk. It follows photos of the theater in Dayton: all black, with a walkway
//! in front, and a wing on the left with the light board. Its place at the
//! middle of the back and the sizes are estimates.
//! The shaders import it by the name that `build.zig` gives it.

/// From the wall of the desk to the edge of the floor.
pub const room = 1.28;
/// From the last row in front to the wall of the desk. The backs of the seats
/// take 0.7 of it, and the rest is a walkway.
pub const passage = 1.74;
/// Smaller theaters have no desk: its least distance from the middle.
pub const least_away = 4.5;

/// The wall goes from here to where it bends, at the round monitor.
pub const right_end = -1.45;
pub const bend = 0.72;
/// The part to the left of the bend, turned toward the operator.
pub const wing = struct {
    pub const length = 1.15;
    pub const turn = 0.7;
};
pub const wall = struct {
    pub const height = 1.05;
    pub const thickness = 0.06;
};
pub const ledge = struct {
    pub const half_depth = 0.12;
    pub const height = 0.03;
};
pub const desk = struct {
    pub const height = 0.74;
    pub const depth = 0.66;
    pub const thickness = 0.04;
};

/// The operator sits here, `back` from the wall of the desk, and first looks
/// this many degrees up, to have the monitors and the dome in view.
pub const seat = struct {
    pub const back = 0.98;
    pub const pitch = 10;

    /// The boxes of the chair: the middle, up from the floor and toward the
    /// back from that of the seat.
    pub const Piece = struct { back: f64 = 0, height: f64, half: [3]f32, lean: f32 = 0, shade: f32 };
    pub const pieces = [_]Piece{
        // The foot, a cross, and the post.
        .{ .height = 0.03, .half = .{ 0.25, 0.03, 0.03 }, .shade = shade.dark },
        .{ .height = 0.03, .half = .{ 0.03, 0.25, 0.03 }, .shade = shade.dark },
        .{ .height = 0.22, .half = .{ 0.03, 0.03, 0.18 }, .shade = shade.dark },
        // The seat and the back.
        .{ .height = 0.44, .half = .{ 0.25, 0.23, 0.05 }, .shade = shade.fabric },
        .{ .back = 0.27, .height = 0.78, .half = .{ 0.24, 0.05, 0.32 }, .lean = 0.15, .shade = shade.fabric },
    };
};

/// The round monitor that previews the dome: a tube with a white phosphor and
/// an image of ten inches, by the guide of the Digistar II.
pub const preview = struct {
    pub const side = 0.607;
    pub const back = 0.31;
    pub const turn = 0.35;
    pub const half = [3]f32{ 0.19, 0.2, 0.205 };
    /// Of the round opening in the case, and its dark edge.
    pub const glass_radius = 0.15;
    pub const edge = 0.008;
    pub const image_radius = 0.127;
    /// The middle of the glass, up from the middle of the case.
    pub const glass_up = -0.012;
    /// The front that has the glass stands out from the case.
    pub const front = 0.002;
    /// Pixels across. The spot of the tube is about 1/830 of the image.
    pub const pixels = 1024;
    /// Linear color of a line that is fully lit, at a brightness of 1: half of
    /// what a screen can show, as the monitor would outshine the dome.
    pub const white = [3]f32{ 0.5, 0.5, 0.5 };
    /// Factor on the energy, as `beam.exposure`: more brings out what is faint,
    /// but a line that is fully lit gets no brighter.
    pub const exposure = 6;
    /// Factor on `white`: it dims all of the picture alike.
    pub const brightness = 0.75;
    /// Light of the glass where there is no picture.
    pub const glass = [3]f32{ 0.002, 0.0028, 0.0023 };
    /// The product name: its height as a part of that on the projector, and
    /// its upper left corner, from the middle.
    pub const name = struct {
        pub const scale = 0.045;
        pub const left = -0.17;
        pub const top = -0.19;
    };
};

/// The SunDials: eight knobs in two columns. Each is a wide, flat disk with a
/// narrow knob in the middle, as in a service video of the Digistar II.
pub const dials = struct {
    pub const side = -0.31;
    pub const back = 0.4;
    pub const half = [3]f32{ 0.075, 0.135, 0.022 };
    /// They stand on a leg behind them, and lean back: the face is this steep,
    /// in radians (60 degrees).
    pub const lean = 1.047;
    /// All of it has the beige of the round monitor. The disks are a little
    /// darker, to stand out from the box.
    pub const tint = cream;
    pub const body_shade = shade.case;
    pub const stand = struct {
        /// Where it begins, as a part of the way from the middle to the top.
        pub const at = 0.5;
        pub const half_width = 0.045;
        pub const half_thickness = 0.002;
        pub const shade_of_leg = 0.7 * shade.case;
        pub const lean = 0.5;
    };
    pub const columns = 2;
    pub const rows = 4;
    pub const across = 0.074;
    pub const along = 0.064;
    pub const disk = struct {
        pub const radius = 0.031;
        pub const height = 0.007;
        pub const shade_of_disk = 0.75 * shade.case;
    };
    pub const knob = struct {
        pub const radius = 0.013;
        pub const height = 0.024;
        pub const shade_of_knob = shade.case;
    };
};

/// The light board, with rows of red buttons. On the wing, from the bend.
pub const board = struct {
    pub const side = 0.8;
    pub const back = 0.36;
    pub const half = [3]f32{ 0.27, 0.22, 0.03 };
    pub const rows = 3;
    pub const columns = 10;
    /// The part of the board that the buttons take.
    pub const share = 0.9;
    pub const button = [3]f32{ 0.011, 0.02, 0.004 };
};
/// Black, with units that each have a red display.
pub const rack = struct {
    pub const side = -1.18;
    pub const back = 0.33;
    pub const half = [3]f32{ 0.25, 0.27, 0.6 };
    pub const units = 5;
    /// From the top to the middle of the first unit, and to the next one.
    pub const first = 0.1;
    pub const pitch = 0.12;
    /// The front of a unit, and how much narrower it is than the rack on each
    /// side.
    pub const inset = 0.02;
    pub const half_depth = 0.004;
    pub const half_height = 0.05;
    pub const unit_shade = 2 * shade.dark;
    /// In turn.
    pub const tints = [_][3]f32{ .{ 1, 1, 1 }, .{ 0.7, 0.85, 1.4 } };
    /// To the left of the middle, and out from the front.
    pub const display = struct {
        pub const side = 0.12;
        pub const out = 0.004;
        pub const half = [3]f32{ 0.05, 0.003, 0.006 };
    };
};

pub const shade = struct {
    pub const wall = 0.03;
    pub const ledge = 0.055;
    pub const desk = 0.035;
    pub const case = 0.55;
    pub const dark = 0.05;
    pub const knob = 0.85;
    pub const pad = 0.4;
    pub const button = 2.5;
    /// The screen of the workstation: its black background, a window, and the
    /// title and frame, text, and buttons in it.
    pub const screen = 0.03;
    pub const window = 0.03;
    pub const title = 7;
    pub const text = 7;
    pub const button_lit = 6;
    pub const fabric = 0.13;
};
pub const beige = [3]f32{ 1, 0.95, 0.8 };
pub const cream = [3]f32{ 1.08, 1.04, 0.86 };
/// The feet of the computer and the palm rest of the keyboard.
pub const lilac = [3]f32{ 0.72, 0.74, 1 };
pub const violet = [3]f32{ 0.55, 0.5, 1 };
pub const blue = [3]f32{ 0.08, 0.16, 1 };
pub const green = [3]f32{ 0.25, 1, 0.35 };
pub const red = [3]f32{ 1, 0.08, 0.04 };
