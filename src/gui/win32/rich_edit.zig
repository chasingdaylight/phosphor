//! The control for long texts.
const constants = @import("constants.zig");
const control = constants.control;
const wm = constants.wm;

pub const message = struct {
    pub const line_count = 0x00ba;
    pub const line_index = 0x00bb;
    pub const first_line = 0x00ce;
    pub const char_from_point = 0x00d7;
    pub const scroll_to_caret = 0x00b7;
    pub const scroll_lines = 0x00b6;
    pub const select = 0x00b1;
    pub const line_of = wm.user + 54;
    pub const limit = wm.user + 53;
    pub const interface = wm.user + 60;
    pub const paste_special = wm.user + 64;
    pub const back_color = wm.user + 67;
    pub const select_range = wm.user + 55;
    pub const format = wm.user + 68;
    pub const event_mask = wm.user + 69;
    pub const get_text = wm.user + 94;
    pub const set_text = wm.user + 97;
};

/// Tells its window of changes and keys.
pub const changes_and_keys = 0x0001 | 0x0001_0000;
/// Tells its window of clicks on links.
pub const links = 0x0400_0000;
pub const changed = 0x0300;
pub const key_pressed = 0x0700;
pub const link_event = 0x070b;
/// What a format applies to (the selection or all), and what it changes.
pub const of_selection = 1;
pub const of_all = 4;
pub const link = 0x0020;
pub const bold = 0x0001;
pub const text_color = 0x4000_0000;
pub const utf16 = 1200;
pub const unicode_text = 13;
pub const style = control.visible_child | 0x0020_0000 | 0x0004 | 0x0040 | 0x0100 | 0x1000;
/// Scrolls sideways instead of wrapping.
pub const across = 0x0010_0000 | 0x0080;
pub const read_only = 0x0800;

/// Function numbers in the interface tables of the control.
pub const call = struct {
    pub const freeze = 18;
    pub const unfreeze = 19;
    pub const undo = 22;
    pub const range = 24;
    pub const font = 18;
    pub const set_range = 28;
    pub const text_color = 25;
    pub const underline = 59;
};
pub const suspend_undo = -9999995;
pub const resume_undo = -9999994;
pub const wave = 8;
pub const document_id: [16]u8 = .{ 0xc0, 0x97, 0xc4, 0x8c, 0xdf, 0xa1, 0xce, 0x11, 0x80, 0x98, 0x00, 0xaa, 0x00, 0x47, 0xbe, 0x5d };
