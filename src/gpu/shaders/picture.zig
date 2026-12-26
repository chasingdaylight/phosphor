//! Shows a picture as it is, across the viewport.
const io = @import("io.zig");
const shared = @import("../shared.zig");

const push = io.constants(shared.PicturePush);
const at = io.in(io.Vec2, "at", 0);
const color = io.out(io.Vec4, "color", 0);

export fn picture_fragment() callconv(.{ .spirv_fragment = .{} }) void {
    const found = io.sample(at.*);
    var shown: io.Vec3 = .{ found[0], found[1], found[2] };
    if (push.light > 0) shown = .{ io.coded(found[0]), io.coded(found[1]), io.coded(found[2]) };
    if (push.pixel > 0) {
        const x = at.*[0] - 0.5;
        const y = at.*[1] - 0.5;
        const outside = @min(@max((@sqrt(x * x + y * y) - 0.5) / push.pixel + 0.5, 0), 1);
        const frame: io.Vec3 = .{ push.frame[0], push.frame[1], push.frame[2] };
        shown = io.scale(shown, 1 - outside) + io.scale(frame, outside);
    }
    color.* = .{ shown[0], shown[1], shown[2], 1 };
}
