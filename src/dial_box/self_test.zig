//! Asks whatever is on a serial port to test itself as a dial box does, for
//! the Test button in the settings. It waits for the reply, so only the
//! thread of `Reader.zig` runs it.
const std = @import("std");
const w = @import("win32").everything;
const protocol = @import("../constants/dial_box.zig");
const Port = @import("Port.zig");

pub const Result = enum(u8) {
    passed,
    /// Nothing came back: no box, or it is switched off.
    no_reply,
    /// Something came back, but not what a dial box sends.
    unexpected_reply,
    port_not_found,
    port_in_use,
    open_failed,

    pub fn message(result: Result) [:0]const u8 {
        return switch (result) {
            .passed => "A dial box replied on this port.",
            .no_reply => "Nothing replied on this port. Is the dial box switched on?",
            .unexpected_reply => "Something replied on this port, but not as a dial box does.",
            .port_not_found => "There is no such port.",
            .port_in_use => "Another program is using this port.",
            .open_failed => "This port cannot be opened.",
        };
    }
};

/// More than the box sends during the test.
const buffer_length = 64;

/// Takes up to `self_test_timeout_ms`, or less once `cancel` is set. Leaves
/// the box as it is after switching on, so it needs `init_command` again.
/// `name` is as `port_name.parse` accepts it.
pub fn run(name: []const u8, cancel: *const std.atomic.Value(bool)) Result {
    const port = Port.open(name) catch |err| return switch (err) {
        error.NotFound => .port_not_found,
        error.InUse => .port_in_use,
        error.OpenFailed => .open_failed,
    };
    defer port.close();
    port.write(&protocol.self_test_command) catch return .open_failed;
    // After the test, the box reports no turns until it is reset.
    defer port.write(&protocol.reset_command) catch {};
    var buffer: [buffer_length]u8 = undefined;
    var length: usize = 0;
    const start_ms = w.GetTickCount64();
    while (w.GetTickCount64() - start_ms < protocol.self_test_timeout_ms and length < buffer.len and !cancel.load(.acquire)) {
        length += (port.read(buffer[length..]) catch return .open_failed).len;
        if (containsReply(buffer[0..length])) return .passed;
    }
    return if (length == 0) .no_reply else .unexpected_reply;
}

/// Whether the reply of a working box is among `bytes`; a dial that moves
/// meanwhile sends its own reports.
pub fn containsReply(bytes: []const u8) bool {
    return std.mem.find(u8, bytes, &protocol.self_test_reply) != null;
}
