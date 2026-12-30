//! The house lights, the cove lights, and the strobe of the theater. The shaders
//! also use it, by the name that `build.zig` gives it. All but the time of the
//! fade are our own guesses. The color of the cove lights and how bright the
//! room is with the house lights off and on are settings, the latter on a
//! fader up to the full light here; `usual` in `theater.zig` has their defaults.

/// The room light is its setting to this power, as in a fader for sound: fine
/// steps near the dark.
pub const fader = 4;

/// The fully lit room. Light is as on the screen: 1 is white.
pub const house = struct {
    /// A little warm.
    pub const color = [3]f32{ 1.15, 1.08, 0.97 };
    /// On a surface: the part from all sides, and more if it faces up.
    pub const around = 0.55;
    pub const above = 0.45;
    /// The little light of the dark room hardly reaches the screen: this part
    /// of it does.
    pub const dark_on_screen = 0.2;
};

/// The cove lights, along the rim. They light the dome, and the dome the room.
pub const cove = struct {
    /// Seconds from dark to full.
    pub const fade_seconds = 10;
    /// Light is the position of the fader to this power, so that the fade looks
    /// even.
    pub const dimmer = 2.2;
    /// The dome shows just their color.
    pub const on_screen = 1.0 / reflectance.screen;
    /// On a surface below it, as for `house`.
    pub const around = 0.3;
    pub const above = 0.4;
};

/// The strobe: a flashbulb, pure white. In Dayton it hung over the desk of the
/// operator; here it is in the pit.
pub const strobe = struct {
    /// Seconds at full light, long enough for one picture at least.
    pub const hold = 0.04;
    /// How steeply it then falls: to 1/e this many times in its taper, which is
    /// a setting.
    pub const steepness = 7;
    /// Where it is, in meters from the middle of the floor.
    pub const place = [3]f32{ 0, 0, 1.3 };
    /// On a surface: the part thrown back by the dome, and that of the bulb if
    /// it faces it. Far more than white, as for an eye used to the dark.
    pub const around = 2.5;
    pub const direct = 4;
};

/// The share of any of them that a surface throws back. The screen is light, and
/// the carpet on the floor and the wall are dark.
pub const reflectance = struct {
    pub const screen = 0.6;
    pub const wall = 0.18;
    pub const floor = 0.1;
    /// Lit screens and lamps on the desk.
    pub const lit = 0.06;
};
/// The light of those themselves, times their shade.
pub const glow = 0.0112;
