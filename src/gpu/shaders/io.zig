//! Shader inputs and outputs, and math that the language lacks.
const std = @import("std");
const shared = @import("../shared.zig");

pub const Vec2 = shared.Vec2;
pub const Vec3 = @Vector(3, f32);
pub const Vec4 = shared.Vec4;

pub fn in(comptime T: type, comptime name: []const u8, comptime location: u32) *addrspace(.input) const T {
    return @extern(*addrspace(.input) const T, .{ .name = name, .decoration = .{ .location = location } });
}

pub fn out(comptime T: type, comptime name: []const u8, comptime location: u32) *addrspace(.output) T {
    return @extern(*addrspace(.output) T, .{ .name = name, .decoration = .{ .location = location } });
}

pub fn constants(comptime T: type) *addrspace(.push_constant) const T {
    return @extern(*addrspace(.push_constant) const T, .{ .name = "push" });
}

const Image = @SpirvType(.{ .image = .{
    .usage = .{ .sampled = f32 },
    .format = .unknown,
    .dim = .@"2d",
    .depth = .not_depth,
    .access = .unknown,
    .arrayed = false,
    .multisampled = false,
} });
const Sampled = @SpirvType(.{ .sampled_image = Image });

/// The picture a shader reads.
const texture = @extern(*addrspace(.constant) const Sampled, .{ .name = "picture", .decoration = .{ .descriptor = .{ .set = 0, .binding = 0 } } });

pub fn sample(at: Vec2) Vec4 {
    return std.spirv.imageSampleImplicitLod(texture, at);
}

/// The lettering of the projector, for those that use it.
const lettering = @extern(*addrspace(.constant) const Sampled, .{ .name = "lettering", .decoration = .{ .descriptor = .{ .set = 1, .binding = 0 } } });

pub fn sampleLettering(at: Vec2) Vec4 {
    return std.spirv.imageSampleImplicitLod(lettering, at);
}

pub fn sampleLevel(at: Vec2, level: f32) Vec4 {
    return asm volatile (
        \\%loaded = OpLoad %Sampled %texture
        \\%ret = OpImageSampleExplicitLod %Result %loaded %at Lod %level
        : [ret] "" (-> Vec4),
        : [Sampled] "t" (Sampled),
          [texture] "" (texture),
          [Result] "t" (Vec4),
          [at] "" (at),
          [level] "" (level),
    );
}

/// How much a value differs between neighboring pixels. Not for use inside
/// branches.
pub fn fwidth(value: f32) f32 {
    return asm volatile (
        \\%ret = OpFwidth %Result %value
        : [ret] "" (-> f32),
        : [Result] "t" (f32),
          [value] "" (value),
    );
}

pub fn power(base: f32, exponent: f32) f32 {
    return if (base <= 0) 0 else @exp(@log(base) * exponent);
}

/// Light to screen values, by the sRGB curve.
pub fn encodeSrgb(light: f32) f32 {
    return if (light <= 0.0031308) 12.92 * light else 1.055 * power(light, 1.0 / 2.4) - 0.055;
}

pub fn dot(a: Vec3, b: Vec3) f32 {
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
}

pub fn scale(a: Vec3, by: f32) Vec3 {
    return a * @as(Vec3, @splat(by));
}

pub fn normalize(a: Vec3) Vec3 {
    return scale(a, 1 / @sqrt(dot(a, a)));
}

/// Abramowitz and Stegun 4.4.45; absolute error under 7e-5.
pub fn acos(x: f32) f32 {
    const a = @min(@abs(x), 1);
    const value = @sqrt(1 - a) * (1.5707288 + a * (-0.2121144 + a * (0.0742610 - a * 0.0187293)));
    return if (x < 0) std.math.pi - value else value;
}
