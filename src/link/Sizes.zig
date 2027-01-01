//! Bytes of the parts of the shared memory.
const link_sizes = @import("../constants/link.zig").sizes;

table: usize = link_sizes.table,
ring: usize = link_sizes.ring,
store: usize = link_sizes.store,
