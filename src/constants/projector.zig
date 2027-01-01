//! The projector in the middle of the theater. Meters; z is up from the floor
//! unless it says otherwise. The shaders also use it, so all import it by the
//! name that `build.zig` gives it.
//! Shape and size follow the cabinet of a Digistar II; the glass is a guess.

// The cabinet.

pub const half_width = 0.38;
pub const half_depth = 0.405;
pub const foot = struct {
    pub const height = 0.03;
    pub const half = 0.025;
    /// From the edge of the cabinet to its middle.
    pub const inset = 0.05;
};
/// The doors stand out from the body and leave its corners and base free.
pub const door = struct {
    pub const thickness = 0.028;
    pub const inset = 0.02;
    pub const bottom = 0.13;
    pub const top = 1.15;
};
/// Bright metal along the upright edges.
pub const edge = struct {
    pub const half = 0.011;
};
/// The body ends below the top plate, with a narrower neck between.
pub const body_top = 1.157;
pub const neck_inset = 0.05;
pub const plate_bottom = 1.18;
pub const plate_top = 1.23;

pub const shade = struct {
    pub const foot = 0.05;
    pub const body = 0.09;
    pub const door = 0.16;
    pub const edge = 0.5;
    pub const neck = 0.04;
    pub const plate = 0.15;
    pub const cover = 0.3;
    pub const inside = 0.03;
    /// The opening around the lens, and the ring that holds the glass.
    pub const hole = 0.01;
    pub const ring = 0.06;
};

// The lens and its cover, both balls that rise through the opening in the top
// plate. Depths are from the top of the plate down to their centers.

pub const cover_radius = 0.222;
pub const cover_depth = 0.118;
pub const hole_radius = 0.2;
/// The glass is a low cap, 5.5 cm high and 27 cm wide.
pub const glass_radius = 0.193;
pub const glass_depth = 0.138;
pub const ring_radius = 0.155;
/// Height of the box that holds all that is above the plate, and the gap that
/// keeps it off the plate.
pub const lens_height = 0.106;
pub const lens_gap = 0.002;

// Light on the glass. It is only seen there and lights nothing else.

/// Half of the field of the lens, in radians: 160 degrees in all. The edge of
/// the picture leaves the edge of the glass this far from the zenith.
pub const half_field = 80.0 * 3.14159265 / 180.0;
/// Brightness of the outgoing picture on the glass: from all sides, near the
/// way of the light, and from inside the beam. The powers say how narrow the
/// last two are.
pub const scattered = 0.12;
pub const near_beam = 0.6;
pub const near_power = 8;
pub const in_beam = 30;
pub const beam_power = 200;
/// The beam is thick where it leaves the glass: levels of the picture above
/// the coarsest.
pub const sharpness = 6;
/// The same for what an eye in the beam sees.
pub const beam_sharpness = 5;
/// The phosphor, seen as a small green disk through the opening of the lens:
/// its share of the light from the dome.
pub const phosphor = [3]f32{ 0.08, 0.5, 0.14 };
/// Share of the dome light that the glass reflects straight on and at a
/// grazing angle. The glass is coated, so it is little.
pub const reflected = 0.015;
pub const grazing = 0.3;
