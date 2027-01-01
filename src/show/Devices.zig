//! What shows set of the devices around the Digistar. The dials are on the
//! screen; Phosphor lacks the others and only keeps their settings.
const std = @import("std");
const Dials = @import("dials/Dials.zig");
const DiscProjector = @import("DiscProjector.zig");

/// Time code output, from `from` on, since the stage time `began`.
pub const Output = struct { from: f64, continuous: bool, began: f64 };

discs: std.EnumArray(DiscProjector.Which, DiscProjector) = .initFill(.{}),
dials: Dials = .{},
output: ?Output = null,
/// From `set target`; purpose unknown.
target: ?[]const u8 = null,
