//! The dialog for choosing a folder or a file.

pub const class: [16]u8 = .{
    0x9c,
    0x5a,
    0x1c,
    0xdc,
    0x8a,
    0xe8,
    0xde,
    0x4d,
    0xa5,
    0xa1,
    0x60,
    0xf8,
    0x2a,
    0x20,
    0xae,
    0xf7,
};
pub const id: [16]u8 = .{
    0x88,
    0x72,
    0x7c,
    0xd5,
    0xad,
    0xd4,
    0x68,
    0x47,
    0xbe,
    0x02,
    0x9d,
    0x96,
    0x95,
    0x32,
    0xd9,
    0x60,
};

/// Function numbers in the tables of the dialog and of the chosen item.
pub const call = struct {
    pub const show = 3;
    pub const set_options = 9;
    pub const set_title = 17;
    pub const result = 20;
    pub const name = 5;
};
/// Only folders, and only those of the file system.
pub const folders_only = 0x0020 | 0x0040;
pub const files_only = 0x0040 | 0x1000;
pub const file_path: i32 = @bitCast(@as(u32, 0x8005_8000));
