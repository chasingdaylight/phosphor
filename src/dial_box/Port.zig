//! A serial port of Windows, set up for the dial box. Its calls wait, so
//! only the thread of `Reader.zig` uses it.
const std = @import("std");
const w = @import("win32").everything;
const protocol = @import("../constants/dial_box.zig");
const port_name = @import("port_name.zig");

const Port = @This();

pub const OpenError = error{ NotFound, InUse, OpenFailed };

/// In `DCB`: binary mode, with DTR and RTS held on. Windows gives these
/// bits no names.
const dcb_flags = 0x1 | 0x10 | 0x1000;
/// For `COMMTIMEOUTS`: together with a total timeout, a read returns as
/// soon as there are bytes.
const return_immediately = std.math.maxInt(u32);

const device_prefix = "\\\\.\\";

handle: w.HANDLE,

/// `name` is as `port_name.parse` accepts it.
pub fn open(name: []const u8) OpenError!Port {
    if (port_name.parse(name) == null) return error.NotFound;
    var path: [device_prefix.len + port_name.max_length:0]u16 = @splat(0);
    for (device_prefix, 0..) |char, i| path[i] = char;
    for (name, device_prefix.len..) |char, i| path[i] = char;
    const access: w.FILE_ACCESS_FLAGS = @bitCast(@as(u32, @bitCast(w.FILE_GENERIC_READ)) | @as(u32, @bitCast(w.FILE_GENERIC_WRITE)));
    const handle = w.CreateFileW(&path, access, .{}, null, w.OPEN_EXISTING, .{}, null);
    if (handle == w.INVALID_HANDLE_VALUE) return switch (w.GetLastError()) {
        .ERROR_FILE_NOT_FOUND, .ERROR_PATH_NOT_FOUND => error.NotFound,
        .ERROR_ACCESS_DENIED, .ERROR_SHARING_VIOLATION => error.InUse,
        else => error.OpenFailed,
    };
    const port: Port = .{ .handle = handle };
    errdefer port.close();
    var dcb: w.DCB = std.mem.zeroes(w.DCB);
    dcb.DCBlength = @sizeOf(w.DCB);
    if (w.GetCommState(handle, &dcb) == 0) return error.OpenFailed;
    dcb.BaudRate = protocol.baud;
    dcb._bitfield = dcb_flags;
    dcb.ByteSize = protocol.data_bits;
    dcb.Parity = .NOPARITY;
    dcb.StopBits = .ONESTOPBIT;
    if (w.SetCommState(handle, &dcb) == 0) return error.OpenFailed;
    var timeouts: w.COMMTIMEOUTS = .{
        .ReadIntervalTimeout = return_immediately,
        .ReadTotalTimeoutMultiplier = return_immediately,
        .ReadTotalTimeoutConstant = protocol.read_timeout_ms,
        .WriteTotalTimeoutMultiplier = 0,
        .WriteTotalTimeoutConstant = protocol.write_timeout_ms,
    };
    if (w.SetCommTimeouts(handle, &timeouts) == 0) return error.OpenFailed;
    // Bytes from before the port was opened belong to nobody.
    _ = w.PurgeComm(handle, .{ .RXCLEAR = 1, .TXCLEAR = 1 });
    return port;
}

pub fn close(port: Port) void {
    _ = w.CloseHandle(port.handle);
}

/// Waits for bytes, but no longer than `read_timeout_ms`; then returns none.
pub fn read(port: Port, buffer: []u8) error{Disconnected}![]u8 {
    var count: u32 = 0;
    if (w.ReadFile(port.handle, buffer.ptr, @intCast(buffer.len), &count, null) == 0) return error.Disconnected;
    return buffer[0..count];
}

pub fn write(port: Port, bytes: []const u8) error{Disconnected}!void {
    var count: u32 = 0;
    if (w.WriteFile(port.handle, bytes.ptr, @intCast(bytes.len), &count, null) == 0 or count != bytes.len) return error.Disconnected;
}
