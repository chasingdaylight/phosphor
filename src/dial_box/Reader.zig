//! Reads the dial box in a worker thread for as long as the window is open.
//! Everything on the serial line happens in that thread, also opening and
//! testing a port, so that a slow port never holds up the window. A port
//! that is missing, in use, or unplugged is retried until it is there.
const std = @import("std");
const w = @import("win32").everything;
const protocol = @import("../constants/dial_box.zig");
const Input = @import("../show/dials/Input.zig");
const Port = @import("Port.zig");
const Session = @import("Session.zig");
const port_name = @import("port_name.zig");
const self_test = @import("self_test.zig");

const Reader = @This();

pub const State = enum(u8) {
    /// No port is set, or it is being opened.
    idle,
    connected,
    not_found,
    /// Another program has it.
    in_use,
    open_failed,
    /// It was open and is gone, as when the adapter is unplugged.
    disconnected,
};

/// The state of a port, by its number.
pub const Status = struct { state: State, port: u16 };

/// More than the box sends during one read.
const buffer_length = 256;
/// How often a wait checks for a new request.
const poll_interval_ms = 50;
/// In `test_result`: no result yet.
const no_result = std.math.maxInt(u8);

input: *Input = undefined,
thread: ?std.Thread = null,
stop_requested: std.atomic.Value(bool) = .init(false),
/// The number of the port to read; 0 for none.
requested_port: std.atomic.Value(u16) = .init(0),
/// The number of a port to test; 0 for none.
test_request: std.atomic.Value(u16) = .init(0),
test_result: std.atomic.Value(u8) = .init(no_result),
/// A `Status`, as `packStatus` packs it.
status: std.atomic.Value(u32) = .init(0),
/// What `pollStatus` returned last.
last_polled: u32 = 0,

/// Starts the thread, which reads no port until `setPort`. `reader` and
/// `input` must not move until `stop`. If the thread cannot start, nothing
/// is read.
pub fn start(reader: *Reader, input: *Input) void {
    if (reader.thread != null) return;
    reader.input = input;
    reader.thread = std.Thread.spawn(.{}, run, .{reader}) catch null;
}

/// Waits for the thread, which takes up to one read timeout.
pub fn stop(reader: *Reader) void {
    const thread = reader.thread orelse return;
    reader.stop_requested.store(true, .release);
    thread.join();
    reader.thread = null;
    reader.stop_requested.store(false, .release);
}

/// Reads the port `name` from now on, which `port_name.parse` accepts; any
/// other text means none. Returns at once.
pub fn setPort(reader: *Reader, name: []const u8) void {
    reader.requested_port.store(port_name.parse(name) orelse 0, .release);
}

/// Tests whether a dial box is on the port with this number; see
/// `pollTestResult`. Returns at once.
pub fn requestTest(reader: *Reader, port: u16) void {
    reader.test_result.store(no_result, .release);
    reader.test_request.store(port, .release);
}

/// The result of the test, once; null before and after.
pub fn pollTestResult(reader: *Reader) ?self_test.Result {
    const result = reader.test_result.swap(no_result, .acq_rel);
    return if (result == no_result) null else @fromBackingInt(result);
}

/// The status, if it changed since the last call. Only for the thread that
/// calls `start`.
pub fn pollStatus(reader: *Reader) ?Status {
    const packed_status = reader.status.load(.acquire);
    if (packed_status == reader.last_polled) return null;
    reader.last_polled = packed_status;
    return .{ .state = @fromBackingInt(@as(u8, @truncate(packed_status))), .port = @intCast(packed_status >> 8) };
}

fn packStatus(state: State, port: u16) u32 {
    return (@as(u32, port) << 8) | @backingInt(state);
}

fn setStatus(reader: *Reader, state: State, port: u16) void {
    reader.status.store(packStatus(state, port), .release);
}

fn currentState(reader: *const Reader) State {
    return @fromBackingInt(@as(u8, @truncate(reader.status.load(.acquire))));
}

fn run(reader: *Reader) void {
    var name_buffer: [port_name.max_length]u8 = undefined;
    var status_port: u16 = 0;
    while (!reader.stop_requested.load(.acquire)) {
        reader.runPendingTest(&name_buffer);
        const number = reader.requested_port.load(.acquire);
        if (number != status_port) reader.setStatus(.idle, number);
        status_port = number;
        if (number == 0) {
            reader.waitForRetry();
            continue;
        }
        const port = Port.open(port_name.format(&name_buffer, number)) catch |err| {
            // A port that was disconnected stays so until it is back.
            if (reader.currentState() != .disconnected) reader.setStatus(switch (err) {
                error.NotFound => .not_found,
                error.InUse => .in_use,
                error.OpenFailed => .open_failed,
            }, number);
            reader.waitForRetry();
            continue;
        };
        reader.setStatus(.connected, number);
        const disconnected = reader.readUntilChange(port, number);
        port.close();
        if (disconnected) {
            reader.setStatus(.disconnected, number);
            reader.waitForRetry();
        }
    }
}

/// Reads until another port or a test is requested. True if the port is
/// gone.
fn readUntilChange(reader: *Reader, port: Port, number: u16) bool {
    var session: Session = .{};
    var buffer: [buffer_length]u8 = undefined;
    while (reader.hasNoRequest() and reader.requested_port.load(.acquire) == number) {
        if (session.shouldSendInit(w.GetTickCount64())) port.write(&protocol.init_command) catch return true;
        const bytes = port.read(&buffer) catch return true;
        if (bytes.len == 0) session.handleTimeout() else session.handleBytes(bytes, w.GetTickCount64(), reader.input);
    }
    return false;
}

/// Runs a requested test, while no port is open.
fn runPendingTest(reader: *Reader, name_buffer: *[port_name.max_length]u8) void {
    const number = reader.test_request.swap(0, .acq_rel);
    if (number == 0) return;
    const result = self_test.run(port_name.format(name_buffer, number), &reader.stop_requested);
    reader.test_result.store(@backingInt(result), .release);
}

/// False once a stop or a test is requested.
fn hasNoRequest(reader: *const Reader) bool {
    return !reader.stop_requested.load(.acquire) and reader.test_request.load(.acquire) == 0;
}

/// Until the retry interval passes, or something new is requested.
fn waitForRetry(reader: *const Reader) void {
    const number = reader.requested_port.load(.acquire);
    var waited_ms: u32 = 0;
    while (waited_ms < protocol.retry_interval_ms and reader.hasNoRequest() and reader.requested_port.load(.acquire) == number) : (waited_ms += poll_interval_ms) w.Sleep(poll_interval_ms);
}
