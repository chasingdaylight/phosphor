//! The layout of the memory that the window and the renderer share: who the
//! two are, the rings of messages, and the models. The window makes
//! it. The renderer writes only the ring back, its own part of the header, and
//! how far it has read.
const std = @import("std");
const link_constants = @import("../constants/link.zig");
const Ring = @import("Ring.zig");

const SharedMemory = @This();

const Sizes = @import("Sizes.zig");

/// Identifies a process even if its number was given to another since.
pub const Process = extern struct {
    number: u32 = 0,
    reserved: u32 = 0,
    /// Start time, as the system counts it.
    began: u64 = 0,

    pub fn eql(process: Process, other: Process) bool {
        return process.number == other.number and process.began == other.began;
    }
};

/// The first four must stay in place: other versions read them.
pub const Header = extern struct {
    magic: u64 = link_constants.magic,
    /// Equal for two processes of the same program file.
    build: u64 = 0,
    renderer: Process = .{},
    window: Process = .{},
    /// Keeps counting while the renderer works.
    beats: std.atomic.Value(u32) = .init(0),
    /// Pictures per second.
    rate: std.atomic.Value(f32) = .init(0),
    shapes: std.atomic.Value(u32) = .init(0),
    /// Bytes of the store in use, and bytes backed by memory.
    stored: u64 = 0,
    backed: u64 = 0,
    to_renderer: Ring.Cursors = .{},
    to_window: Ring.Cursors = .{},
};

pub const page = 1 << 16;
pub const Memory = []align(page) u8;

header: *Header,
/// Where in `store` each shape begins.
table: []u64,
to_renderer: Ring,
to_window: Ring,
store: Memory,

/// Bytes at the beginning that must be backed by memory from the start.
pub fn head(sizes: Sizes) usize {
    return page + sizes.table + 2 * sizes.ring;
}

pub fn total(sizes: Sizes) usize {
    return head(sizes) + sizes.store;
}

/// Finds the parts of `memory`, which has `total` bytes. Contents stay.
pub fn of(memory: Memory, sizes: Sizes) SharedMemory {
    comptime std.debug.assert(@sizeOf(Header) <= page);
    std.debug.assert(memory.len >= total(sizes));
    const header: *Header = @ptrCast(memory.ptr);
    var at: usize = page;
    const next = struct {
        fn next(from: Memory, place: *usize, size: usize) Memory {
            defer place.* += size;
            return @alignCast(from[place.*..][0..size]);
        }
    }.next;
    return .{
        .header = header,
        .table = @ptrCast(next(memory, &at, sizes.table)),
        .to_renderer = .{ .cursors = &header.to_renderer, .bytes = next(memory, &at, sizes.ring) },
        .to_window = .{ .cursors = &header.to_window, .bytes = next(memory, &at, sizes.ring) },
        .store = next(memory, &at, sizes.store),
    };
}
