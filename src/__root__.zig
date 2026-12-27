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
    _ = @import("twins.zig");
    _ = @import("_test/connect_test.zig");
    _ = @import("model/numbers.zig");
    _ = @import("model/_test/join_test.zig");
    _ = @import("anim/_test/join_test.zig");
    _ = @import("show/compiled/align.zig");
    _ = @import("show/compiled/_test/records_test.zig");
    _ = @import("show/compiled/_test/join_test.zig");
    _ = @import("show/_test/show_test.zig");
    _ = @import("show/_test/check_test.zig");
    _ = @import("show/_test/motion_test.zig");
    _ = @import("show/_test/tour_test.zig");
    _ = @import("show/_test/bodies_test.zig");
    _ = @import("show/_test/time_test.zig");
    _ = @import("show/_test/pace_test.zig");
    _ = @import("show/_test/scope_test.zig");
    _ = @import("show/_test/paint_test.zig");
    _ = @import("show/_test/devices_test.zig");
    _ = @import("show/dials/_test/dials_test.zig");
    _ = @import("show/_test/system_buttons_test.zig");
    _ = @import("show/_test/report_test.zig");
    _ = @import("show/_test/library_test.zig");
    _ = @import("show/_test/ahead_test.zig");
    _ = @import("show/glyphs.zig");
    _ = @import("console/_test/console_test.zig");
    _ = @import("console/_test/complete_test.zig");
    _ = @import("cli/gui.zig");
    _ = @import("cli/_test/serve_test.zig");
    _ = @import("gui/layout.zig");
    _ = @import("site/_test/site_test.zig");
    _ = @import("site/tz/_test/time_zone_test.zig");
    _ = @import("gpu/_test/gpu_test.zig");
    _ = @import("sky/_test/sky_test.zig");
    _ = @import("sky/_test/stars_test.zig");
    _ = @import("sky/catalogs/_test/catalogs_test.zig");
    _ = @import("sky/catalogs/_test/download_test.zig");
    _ = @import("theater/_test/theater_test.zig");
    _ = @import("gui/_test/sources_test.zig");
    _ = @import("gui/_test/licenses_test.zig");
    if (@import("builtin").target.os.tag == .windows) {
        _ = @import("gui/_test/app_test.zig");
        _ = @import("gui/TheaterDialog.zig");
        _ = @import("gui/_test/dial_pane_test.zig");
        _ = @import("gui/show_clock.zig");
        _ = @import("gui/ValueField.zig");
    }
    _ = @import("objects/_test/objects_test.zig");
    _ = @import("objects/_test/figures_test.zig");
    _ = @import("objects/_test/boundaries_test.zig");
    _ = @import("model/_test/vla_test.zig");
    _ = @import("model/_test/vl_test.zig");
    _ = @import("anim/_test/anim_test.zig");
    _ = @import("render/_test/render_test.zig");
}
