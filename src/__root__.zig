//! Digistar II file readers, show interpreter and beam renderer.
pub const Model = @import("model/Model.zig");
pub const vla = @import("model/vla.zig");
pub const vl = @import("model/vl.zig");
pub const Animation = @import("anim/Animation.zig");
pub const afa = @import("anim/afa.zig");
pub const af = @import("anim/af.zig");
pub const Script = @import("show/Script.zig");
pub const Stage = @import("show/Stage.zig");
pub const Library = @import("show/Library.zig");
pub const Player = @import("show/Player.zig");

test {
    _ = @import("show/_test/show_test.zig");
    _ = @import("model/_test/vla_test.zig");
    _ = @import("model/_test/vl_test.zig");
    _ = @import("anim/_test/anim_test.zig");
    _ = @import("render/_test/render_test.zig");
}
