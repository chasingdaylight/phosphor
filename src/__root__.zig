//! Digistar II file readers, show interpreter and beam renderer.
pub const Model = @import("model/Model.zig");
pub const vla = @import("model/vla.zig");
pub const vl = @import("model/vl.zig");

test {
    _ = @import("model/_test/vla_test.zig");
    _ = @import("model/_test/vl_test.zig");
}
