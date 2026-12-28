//! What the renderer is told about the picture: where the dome and the
//! audience view are in the window, and how the beam draws.
const Box = @import("Box.zig");
const Full = @import("../cli/gui.zig").Full;
const Lids = @import("../gpu/cover.zig").Lids;
const Defocus = @import("../render/beam.zig").Defocus;
const tone = @import("../render/tone.zig");

const View = @This();

/// One for each clock beside the dome.
pub const Corners = [3]Box;

/// The pictures the renderer makes.
pub const Picture = enum { dome, audience };

/// Which pictures have a window of their own besides.
pub const Separate = struct {
    dome: bool = false,
    audience: bool = false,

    pub fn has(separate: Separate, picture: Picture) bool {
        return switch (picture) {
            .dome => separate.dome,
            .audience => separate.audience,
        };
    }

    pub fn any(separate: Separate) bool {
        return separate.dome or separate.audience;
    }

    pub fn toggle(separate: *Separate, picture: Picture) void {
        const slot = switch (picture) {
            .dome => &separate.dome,
            .audience => &separate.audience,
        };
        slot.* = !slot.*;
    }
};

/// Null if it is not shown.
dome: ?Box = null,
audience: ?Box = null,
/// Outside the circle, the operator window draws these parts of the dome box.
corners: ?Corners = null,
/// The color around the dome master; null in the full screen, which may be
/// the picture of a projector.
bezel: ?u32 = null,
full: Full = .none,
look: tone.Look = .{},
defocus: Defocus = .{},
beam_width: f32 = 1,

pub fn box(view: *const View, picture: Picture) ?Box {
    return switch (picture) {
        .dome => view.dome,
        .audience => view.audience,
    };
}

/// Only in the full screen is the dome master itself dark behind the lids;
/// otherwise they are shown as glass.
pub fn onPicture(view: *const View, lids: Lids) Lids {
    return if (view.full == .dome) lids else .open;
}

pub fn asGlass(view: *const View, lids: Lids) Lids {
    return if (view.full == .none) lids else .open;
}
