const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const mod = b.createModule(.{
        .root_source_file = b.path("src/__main__.zig"),
        .target = target,
        .optimize = optimize,
    });
    const shaders = compileShaders(b);
    const vulkan = b.dependency("vulkan", .{ .registry = b.dependency("vulkan_headers", .{}).path("registry/vk.xml") }).module("vulkan-zig");
    addImports(b, mod, shaders, vulkan);
    const options = b.addOptions();
    options.addOption([]const u8, "version", @import("build.zig.zon").version);
    mod.addOptions("build_options", options);
    const exe = b.addExecutable(.{ .name = "phosphor", .root_module = mod, .win32_manifest = b.path("src/gui/phosphor.manifest") });
    // Left out where programs have no resources.
    mod.addWin32ResourceFile(.{ .file = b.path("src/gui/phosphor.rc") });
    b.installArtifact(exe);
    // The window opens it from the Help menu.
    b.installFile("docs/constellations.html", "docs/constellations.html");

    const test_mod = b.createModule(.{
        .root_source_file = b.path("src/__root__.zig"),
        .target = target,
        .optimize = optimize,
    });
    addImports(b, test_mod, shaders, vulkan);
    const test_options = b.addOptions();
    test_options.addOption(bool, "require_gpu", b.option(bool, "require-gpu", "Fail the GPU test without Vulkan 1.3 instead of skipping it") orelse false);
    test_mod.addOptions("test_options", test_options);
    const tests = b.addTest(.{ .root_module = test_mod });
    b.step("test", "Run the unit tests").dependOn(&b.addRunArtifact(tests).step);
}

/// What the program and its tests import by name.
fn addImports(b: *std.Build, mod: *std.Build.Module, shaders: std.Build.LazyPath, vulkan: *std.Build.Module) void {
    mod.addImport("vulkan", vulkan);
    // Only used on Windows; elsewhere, nothing of it is compiled.
    mod.addImport("win32", b.dependency("win32", .{}).module("win32"));
    mod.addAnonymousImport("shaders.spv", .{ .root_source_file = shaders });
    mod.addAnonymousImport("erf", .{ .root_source_file = b.path("src/constants/erf.zig") });
    mod.addAnonymousImport("lens_cover", .{ .root_source_file = b.path("src/constants/lens_cover.zig") });
    mod.addAnonymousImport("room_lights", .{ .root_source_file = b.path("src/constants/room_lights.zig") });
    mod.addAnonymousImport("license", .{ .root_source_file = b.path("LICENSE") });
}

/// The shaders are Zig too; the compiler writes SPIR-V itself.
fn compileShaders(b: *std.Build) std.Build.LazyPath {
    const object = b.addObject(.{
        .name = "shaders",
        .use_llvm = false,
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/gpu/shaders.zig"),
            .target = b.resolveTargetQuery(.{
                .cpu_arch = .spirv32,
                .os_tag = .vulkan,
                .cpu_model = .{ .explicit = &std.Target.spirv.cpu.vulkan_v1_2 },
                .ofmt = .spirv,
            }),
            .optimize = .fast,
        }),
    });
    // A module does not import files from outside its own folder.
    object.root_module.addAnonymousImport("beam", .{ .root_source_file = b.path("src/constants/beam.zig") });
    const gaussian = b.createModule(.{ .root_source_file = b.path("src/render/gaussian.zig") });
    gaussian.addAnonymousImport("erf", .{ .root_source_file = b.path("src/constants/erf.zig") });
    object.root_module.addImport("gaussian", gaussian);
    object.root_module.addAnonymousImport("lens_cover", .{ .root_source_file = b.path("src/constants/lens_cover.zig") });
    object.root_module.addAnonymousImport("room_lights", .{ .root_source_file = b.path("src/constants/room_lights.zig") });
    object.root_module.addAnonymousImport("theater_light", .{ .root_source_file = b.path("src/constants/theater_light.zig") });
    object.root_module.addAnonymousImport("projector", .{ .root_source_file = b.path("src/constants/projector.zig") });
    object.root_module.addAnonymousImport("projector_mark", .{ .root_source_file = b.path("src/constants/projector_mark.zig") });
    object.root_module.addAnonymousImport("carpet", .{ .root_source_file = b.path("src/constants/carpet.zig") });
    object.root_module.addAnonymousImport("mouse", .{ .root_source_file = b.path("src/constants/mouse.zig") });
    object.root_module.addAnonymousImport("console", .{ .root_source_file = b.path("src/constants/console.zig") });
    b.step("shaders", "Write the shaders to zig-out/shaders.spv").dependOn(&b.addInstallFile(object.getEmittedBin(), "shaders.spv").step);
    return object.getEmittedBin();
}
