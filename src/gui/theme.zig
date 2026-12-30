//! Colors, 0xRRGGBB.
pub const background = 0x0c0f0d;
pub const panel = 0x141916;
pub const edge = 0x2a332d;
/// Behind the title of a text pane.
pub const title_bar = 0x1d2621;
/// Around the dome master: a beige monitor in a dark room.
pub const bezel = 0x2d2b26;
pub const text = 0xc4d2c8;
pub const faint = 0x748078;
pub const phosphor = 0x9cff7a;
pub const problem = 0xff9a6b;
/// The parts of a show in the editor, in addition to those above.
pub const syntax_keyword = 0x7fb8e8;
pub const syntax_qualifier = 0xc79bea;
pub const syntax_number = 0xe6d28a;
pub const syntax_string = 0xe0a98f;
pub const selection = 0x2c4a34;
/// The filled part of the status bar, and the text on it.
pub const progress = 0x4f7fbe;
pub const on_progress = background;
/// The lamps of the button box.
pub const lamp = 0xf0a020;
pub const lamp_dim = 0x6b4a14;
pub const lamp_pressed = 0x58d848;
pub const lamp_empty = 0x2a2214;
pub const on_lamp = 0x1a1206;
/// The dials.
pub const knob = 0x4a4f4c;
pub const knob_dim = 0x262b28;
pub const knob_rim = 0x5f6963;
pub const knob_notch = 0xf2f5f2;
/// The buttons beside the box: lamp and text colors, on and off.
pub const Lamps = struct { lit: u32, dark: u32, on_lit: u32, on_dark: u32 };
pub const system_lamps: Lamps = .{ .lit = 0x5ab4f0, .dark = 0x16303f, .on_lit = 0x08141c, .on_dark = 0x6f9cb8 };
pub const renderer_lamps: Lamps = .{ .lit = 0x6fd39a, .dark = 0x17352a, .on_lit = 0x08160f, .on_dark = 0x74a98f };
pub const forward_lamps: Lamps = .{ .lit = 0xf0c050, .dark = 0x3a2c10, .on_lit = 0x1a1206, .on_dark = 0xb09860 };
pub const room_lamps: Lamps = .{ .lit = 0xf4ecd6, .dark = 0x34302a, .on_lit = 0x16130c, .on_dark = 0xaaa08c };
/// Stop and reset: dark red, and bright while pressed.
pub const stop_lamps: Lamps = .{ .lit = 0xe83a30, .dark = 0x5a1410, .on_lit = 0x1c0606, .on_dark = 0xe0a8a0 };
pub const warning_lamps: Lamps = .{ .lit = 0xf06a4a, .dark = 0x40190f, .on_lit = 0x1c0a06, .on_dark = 0xc08070 };
