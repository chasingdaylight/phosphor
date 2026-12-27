//! What shows set of the devices around the Digistar. The dials are on the
//! screen; the others Phosphor does not have, and keeps without effect.
const std = @import("std");
const Dials = @import("dials/Dials.zig");
const DiscProjector = @import("DiscProjector.zig");

/// Time code sent out, from `from` on, since the stage time `began`.
pub const Output = struct { from: f64, continuous: bool, began: f64 };

discs: std.EnumArray(DiscProjector.Which, DiscProjector) = .initFill(.{}),
dials: Dials = .{},
output: ?Output = null,
/// Of `set target`, whose use is not known.
target: ?[]const u8 = null,
