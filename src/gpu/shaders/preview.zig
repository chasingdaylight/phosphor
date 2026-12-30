//! The front of the round monitor on the desk of the operator: the preview of
//! the dome behind glass, and the product name. The rest is clear, for the case
//! behind it to show.
const size = @import("console").preview;
const projector_mark = @import("projector_mark");
const io = @import("io.zig");
const lighting = @import("lighting.zig");
const letters = @import("letters.zig");

const corner = io.in(io.Vec4, "corner", 3);
const color = io.out(io.Vec4, "color", 0);

const first_letter = projector_mark.letters.product[0];

export fn preview_fragment() callconv(.{ .spirv_fragment = .{} }) void {
    // Meters from the middle, to the right and down for the operator.
    const x = -corner.*[0] * size.half[0];
    const y = -corner.*[2] * size.half[2];
    const down = y + size.glass_up;
    const pixel = @max(@max(io.fwidth(x), io.fwidth(y)), 1e-6);
    // Sampled outside the branches: neighbors decide the level of detail.
    const found = io.sample(.{ 0.5 + 0.5 * x / size.image_radius, 0.5 + 0.5 * down / size.image_radius });
    const off = @sqrt(x * x + down * down);
    const glass = letters.edgeCoverage(size.glass_radius - off, pixel);
    const picture = letters.edgeCoverage(size.image_radius - off, pixel);
    const at: io.Vec2 = .{ (x - size.name.left) / size.name.scale + first_letter.least[0], (y - size.name.top) / size.name.scale + first_letter.least[1] };
    const lettered = letters.cover(at);
    // Only the last line of the lettering.
    const named = if (at[1] > projector_mark.between) lettered else 0;

    const light: io.Vec3 = io.scale(size.glass, glass) + io.scale(lighting.seen(found), picture);
    const shown = lighting.encodeColor(light);
    // Only the side toward the operator.
    const alpha: f32 = if (corner.*[1] > 0.999) @max(letters.edgeCoverage(size.glass_radius + size.edge - off, pixel), named) else 0;
    color.* = .{ shown[0] * alpha, shown[1] * alpha, shown[2] * alpha, alpha };
}
