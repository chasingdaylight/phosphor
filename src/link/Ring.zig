//! Messages from one process to another through shared memory: a ring of
//! bytes that one writes and the other reads, without waiting for each other.
//! Each message is preceded by its length.
const std = @import("std");

const Ring = @This();

/// Bytes since the beginning. On separate cache lines, so that the two
/// processors do not take them from each other.
pub const Cursors = extern struct {
    written: std.atomic.Value(u64) align(std.atomic.cache_line) = .init(0),
    taken: std.atomic.Value(u64) align(std.atomic.cache_line) = .init(0),
};

const Length = u32;

cursors: *Cursors,
/// The length is a power of two.
bytes: []u8,

/// False for a message that is too long to be sent at all.
pub fn fits(ring: Ring, length: usize) bool {
    return length <= ring.bytes.len - @sizeOf(Length);
}

/// False if there is no room now; then nothing is sent.
pub fn send(ring: Ring, message: []const u8) bool {
    const written = ring.cursors.written.raw;
    const used = written - ring.cursors.taken.load(.acquire);
    const size = @sizeOf(Length) + message.len;
    if (size > ring.bytes.len - used) return false;
    const length: Length = @intCast(message.len);
    ring.copyIn(written, std.mem.asBytes(&length));
    ring.copyIn(written + @sizeOf(Length), message);
    ring.cursors.written.store(written + size, .release);
    return true;
}

/// The next message, in `buffer`; null if there is none.
pub fn receive(ring: Ring, gpa: std.mem.Allocator, buffer: *std.ArrayList(u8)) error{ BadMessage, OutOfMemory }!?[]const u8 {
    const taken = ring.cursors.taken.raw;
    const ready = ring.cursors.written.load(.acquire) -% taken;
    if (ready == 0) return null;
    if (ready > ring.bytes.len or ready < @sizeOf(Length)) return error.BadMessage;
    var length: Length = 0;
    ring.copyOut(taken, std.mem.asBytes(&length));
    if (length > ready - @sizeOf(Length)) return error.BadMessage;
    try buffer.resize(gpa, length);
    ring.copyOut(taken + @sizeOf(Length), buffer.items);
    ring.cursors.taken.store(taken + @sizeOf(Length) + length, .release);
    return buffer.items;
}

fn copyIn(ring: Ring, at: u64, from: []const u8) void {
    const start: usize = @intCast(at & (ring.bytes.len - 1));
    const first = @min(from.len, ring.bytes.len - start);
    @memcpy(ring.bytes[start..][0..first], from[0..first]);
    @memcpy(ring.bytes[0 .. from.len - first], from[first..]);
}

fn copyOut(ring: Ring, at: u64, to: []u8) void {
    const start: usize = @intCast(at & (ring.bytes.len - 1));
    const first = @min(to.len, ring.bytes.len - start);
    @memcpy(to[0..first], ring.bytes[start..][0..first]);
    @memcpy(to[first..], ring.bytes[0 .. to.len - first]);
}
