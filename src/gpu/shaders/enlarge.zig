//! The picture of the wider spots, enlarged twofold. Also has the vertex
//! shader that covers the whole target.
const std = @import("std");
const io = @import("io.zig");
const shared = @import("../shared.zig");

const push = io.constants(shared.EnlargePush);
const at_out = io.out(io.Vec2, "at", 0);
const energy = io.out(io.Vec4, "energy", 0);

/// One triangle over everything; `at` is 0 to 1 across the target.
export fn cover_vertex() callconv(.spirv_vertex) void {
    const i = std.spirv.vertex_index;
    const x: f32 = if (i == 1) 2 else 0;
    const y: f32 = if (i == 2) 2 else 0;
    at_out.* = .{ x, y };
    std.spirv.position_out.* = .{ x * 2 - 1, y * 2 - 1, 0, 1 };
}

export fn enlarge_fragment() callconv(.{ .spirv_fragment = .{} }) void {
    const pixel = std.spirv.frag_coord;
    energy.* = io.sampleLevel(.{ pixel[0] * push.step[0], pixel[1] * push.step[1] }, 0);
}
