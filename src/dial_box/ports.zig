//! The serial ports that this computer has now.
const std = @import("std");
const w = @import("win32").everything;
const port_name = @import("port_name.zig");

/// Where Windows lists them: each value is the name of a port.
const serial_comm_key = w.L("HARDWARE\\DEVICEMAP\\SERIALCOMM");
const max_value_name_chars = 256;

/// By number: `COM1`, `COM3`, and so on. Empty if Windows lists none.
pub fn list(arena: std.mem.Allocator) error{OutOfMemory}![]const []const u8 {
    var names: std.ArrayList([]const u8) = .empty;
    var key: ?w.HKEY = null;
    if (w.RegOpenKeyExW(w.HKEY_LOCAL_MACHINE, serial_comm_key, 0, w.KEY_QUERY_VALUE, &key) != .NO_ERROR) return names.items;
    defer _ = w.RegCloseKey(key);
    var index: u32 = 0;
    while (true) : (index += 1) {
        var value_name: [max_value_name_chars:0]u16 = undefined;
        var value_name_length: u32 = value_name.len;
        var value_type: u32 = 0;
        var value: [port_name.max_length + 1]u16 = @splat(0);
        var value_size: u32 = @sizeOf(@TypeOf(value));
        switch (w.RegEnumValueW(key, index, &value_name, &value_name_length, null, &value_type, @ptrCast(&value), &value_size)) {
            .NO_ERROR => {},
            // A value too long to be a port.
            .ERROR_MORE_DATA => continue,
            else => break,
        }
        if (value_type != @backingInt(w.REG_SZ)) continue;
        var text: [port_name.max_length]u8 = undefined;
        var length: usize = 0;
        for (value[0..@min(value_size / 2, port_name.max_length)]) |char| {
            if (char == 0 or char > 0x7f) break;
            text[length] = @intCast(char);
            length += 1;
        }
        if (port_name.parse(text[0..length]) != null) try names.append(arena, try arena.dupe(u8, text[0..length]));
    }
    std.mem.sort([]const u8, names.items, {}, lessThan);
    return names.items;
}

fn lessThan(_: void, a: []const u8, b: []const u8) bool {
    return port_name.parse(a).? < port_name.parse(b).?;
}
