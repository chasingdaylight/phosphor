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
    _ = @import("show/_test/motion_test.zig");
    _ = @import("show/_test/bodies_test.zig");
    _ = @import("show/glyphs.zig");
    _ = @import("console/_test/console_test.zig");
    _ = @import("cli/gui.zig");
    _ = @import("cli/_test/serve_test.zig");
    _ = @import("gui/layout.zig");
    _ = @import("site/_test/site_test.zig");
    _ = @import("gpu/_test/gpu_test.zig");
    _ = @import("sky/_test/sky_test.zig");
    _ = @import("theater/_test/theater_test.zig");
    _ = @import("model/_test/vla_test.zig");
    _ = @import("model/_test/vl_test.zig");
    _ = @import("anim/_test/anim_test.zig");
    _ = @import("render/_test/render_test.zig");
}
