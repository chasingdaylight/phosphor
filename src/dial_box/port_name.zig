//! The names of the serial ports that a dial box may be on: `COM1` to
//! `COM256`.
const std = @import("std");
const protocol = @import("../constants/dial_box.zig");

/// The longest name, in bytes.
pub const max_length = protocol.port_prefix.len + 3;

/// The number in `COM3`; null if `text` is not such a name. Lowercase
/// counts too.
pub fn parse(text: []const u8) ?u16 {
    if (!std.ascii.startsWithIgnoreCase(text, protocol.port_prefix)) return null;
    const digits = text[protocol.port_prefix.len..];
    if (digits.len == 0 or digits[0] == '0') return null;
    for (digits) |digit| if (!std.ascii.isDigit(digit)) return null;
    const number = std.fmt.parseInt(u16, digits, 10) catch return null;
    return if (number <= protocol.max_port_number) number else null;
}

/// `COM3` for 3.
pub fn format(buffer: *[max_length]u8, number: u16) []const u8 {
    return std.mem.print(buffer, protocol.port_prefix ++ "{d}", .{number}) catch unreachable;
}
