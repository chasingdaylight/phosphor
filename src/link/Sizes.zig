//! Bytes of the parts of the shared memory.
const usual = @import("../constants/link.zig").sizes;

table: usize = usual.table,
ring: usize = usual.ring,
store: usize = usual.store,
