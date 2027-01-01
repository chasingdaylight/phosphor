//! From beam energy to color: tone.zig on the GPU.
const std = @import("std");
const io = @import("io.zig");
const shared = @import("../shared.zig");
const cover = @import("../cover.zig");

const push = io.constants(shared.TonePush);
const color = io.out(io.Vec4, "color", 0);

export fn tone_fragment() callconv(.{ .spirv_fragment = .{} }) void {
    const pixel = std.spirv.frag_coord;
    const energy = io.sampleLevel(.{ pixel[0] / push.side, pixel[1] / push.side }, 0)[0];
    const half = push.side / 2;
    const x = pixel[0] - half;
    const y = pixel[1] - half;
    const light = 1 - @exp(-energy * cover.transmittance(push.lids, x / half, y / half) * push.color[3]);
    const inside: f32 = if (push.round > 0 and x * x + y * y > half * half) 0 else 1;
    const inverse_gamma = 1 / push.gamma;
    color.* = .{
        inside * io.power(light * push.color[0], inverse_gamma),
        inside * io.power(light * push.color[1], inverse_gamma),
        inside * io.power(light * push.color[2], inverse_gamma),
        1,
    };
}
