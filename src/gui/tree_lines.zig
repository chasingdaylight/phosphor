//! The lines of a tree in a text pane: single bytes that `Canvas.text` draws as
//! line art, each one column wide, so that they join from row to row.
const Box = @import("Box.zig");

pub const down = '\x01';
pub const branch = '\x02';
pub const last = '\x03';

/// Before a file that others follow, the last one, and below one that others
/// follow.
pub const more = "\x02 ";
pub const end = "\x03 ";
pub const past = "\x01 ";
pub const none = "  ";

pub fn has(char: u8) bool {
    return char >= down and char <= last;
}

/// As plain text, for the clipboard.
pub fn plain(char: u8) u8 {
    return switch (char) {
        down => '|',
        branch, last => '+',
        else => char,
    };
}

/// The bars of one of them in its cell: at most an upright and a level one.
pub fn bars(char: u8, cell: Box) [2]Box {
    const x = cell.x + @divTrunc(cell.width, 2);
    const y = cell.y + @divTrunc(cell.height, 2);
    const nothing: Box = .{ .x = x, .y = y, .width = 0, .height = 0 };
    const whole: Box = .{ .x = x, .y = cell.y, .width = 1, .height = cell.height };
    const upper: Box = .{ .x = x, .y = cell.y, .width = 1, .height = y - cell.y + 1 };
    const right: Box = .{ .x = x, .y = y, .width = cell.right() - x, .height = 1 };
    return switch (char) {
        down => .{ whole, nothing },
        branch => .{ whole, right },
        last => .{ upper, right },
        else => .{ nothing, nothing },
    };
}
