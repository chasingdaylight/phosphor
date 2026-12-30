//! The lines of a tree in a text pane: single bytes that `Canvas.text` draws as
//! line art, each one column wide, so that they join from row to row.
const Box = @import("Box.zig");

pub const vertical = '\x01';
pub const branch = '\x02';
pub const corner = '\x03';

/// Before a file that others follow, the last one, and below one that others
/// follow.
pub const branch_prefix = "\x02 ";
pub const last_prefix = "\x03 ";
pub const line_prefix = "\x01 ";
pub const blank_prefix = "  ";

pub fn has(char: u8) bool {
    return char >= vertical and char <= corner;
}

/// As plain text, for the clipboard.
pub fn plain(char: u8) u8 {
    return switch (char) {
        vertical => '|',
        branch, corner => '+',
        else => char,
    };
}

/// The bars of one of them in its cell: at most an upright and a level one.
pub fn bars(char: u8, cell: Box) [2]Box {
    const x = cell.x + @divTrunc(cell.width, 2);
    const y = cell.y + @divTrunc(cell.height, 2);
    const nothing: Box = .{ .x = x, .y = y, .width = 0, .height = 0 };
    const full_height: Box = .{ .x = x, .y = cell.y, .width = 1, .height = cell.height };
    const upper: Box = .{ .x = x, .y = cell.y, .width = 1, .height = y - cell.y + 1 };
    const right: Box = .{ .x = x, .y = y, .width = cell.right() - x, .height = 1 };
    return switch (char) {
        vertical => .{ full_height, nothing },
        branch => .{ full_height, right },
        corner => .{ upper, right },
        else => .{ nothing, nothing },
    };
}
