//! The numbers in compiled models (`.vl`) and animations (`.af`), for the
//! readers in `../model/` and `../anim/`. Both begin with the same header.

/// Which file it is.
pub const magic = struct {
    pub const model = 0x00853453;
    /// An animation that lists the names of its frames, or has them inside.
    pub const frame_names = 0xAFAFAFAF;
    pub const packed_frames = 0xAAAAAAAA;
};

/// In bytes: forty words, and the first eleven of them before each packed
/// frame.
pub const header_size = 160;
pub const packed_header_size = 44;

/// Where the header has what, in words of 32 bits from 0.
pub const at = struct {
    pub const parametric = 1;
    pub const depth_cue = 2;
    pub const frame = 3;
    pub const magic = 4;
    /// Below 0 for a packed frame that is empty.
    pub const empty = 5;
    pub const dots = 7;
    pub const parametric_dots = 8;
    pub const lines = 9;
    pub const parametric_lines = 10;
    // The offsets of texts, then of the first record or name.
    pub const author = 32;
    pub const site = 33;
    pub const library_id = 34;
    pub const comments = 35;
    pub const data = 36;
    /// The number of frames of an animation.
    pub const frames = 37;
};

/// The size of each kind of record, in bytes.
pub const record_size = struct {
    pub const dot = 16;
    pub const parametric_dot = 32;
    pub const line = 20;
    pub const parametric_line = 36;
};

/// 1 and 2 are assumed to be galactic and precess in this order.
pub const Frame = enum(i32) { stellar = 0, galactic = 1, precess = 2, obstinate = 3 };

/// What a record of the lines is; there are two numbers for each.
pub const kind = struct {
    pub const dot = [2]u32{ 1, 4 };
    pub const draw = [2]u32{ 2, 5 };
    pub const move = [2]u32{ 3, 6 };
};
