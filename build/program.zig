//! The program, and what it and its tests import by name.
const rstd = @import("rstd");
const fonts = @import("fonts.zig");
const pictures = @import("pictures.zig");
const shaders = @import("shaders.zig");
const web_pages = @import("../src/constants/web_pages.zig");

const rstdbuild = rstd.buildutils;
const Build = rstdbuild.Build;
const Module = rstdbuild.Module;

/// What every build of the program shares.
pub const Parts = struct {
    target: rstdbuild.ResolvedTarget,
    optimize: rstdbuild.Optimize,
    shaders: shaders.Shaders,
    rstd: rstdbuild.DepModule,
    constellations: rstdbuild.LazyPath,
    options: *rstdbuild.BuildOptions,
};

pub fn add(b: *Build, parts: Parts, with: pictures.Pictures) !*rstdbuild.CompileStep {
    const mod = b.createModule(.{
        .root_source_file = b.path("src/__main__.zig"),
        .target = parts.target,
        .optimize = parts.optimize,
    });
    addImports(b, mod, parts);
    try rstdbuild.addBuildOptsModToModule(parts.options, mod);
    // Left out where programs have no resources.
    mod.addWin32ResourceFile(.{ .file = b.path("src/gui/phosphor.rc") });
    pictures.addToModule(b, mod, with);
    return b.addExecutable(.{ .name = "phosphor", .root_module = mod, .win32_manifest = b.path("src/gui/phosphor.manifest") });
}

pub fn addImports(b: *Build, mod: *Module, parts: Parts) void {
    mod.addAnonymousImport(web_pages.constellations, .{ .root_source_file = parts.constellations });
    parts.rstd.addImportToModule(mod);
    // The bindings that rstd has, so that both use the same types.
    rstdbuild.addVulkanImportToModule(parts.rstd, mod);
    // Only used on Windows; elsewhere, nothing of it is compiled.
    rstdbuild.addWin32(b).addImportToModule(mod);
    mod.addAnonymousImport("shaders.spv", .{ .root_source_file = parts.shaders.all });
    mod.addAnonymousImport("line_shaders.spv", .{ .root_source_file = parts.shaders.lines });
    mod.addAnonymousImport("erf", .{ .root_source_file = b.path("src/constants/erf.zig") });
    mod.addAnonymousImport("lens_cover", .{ .root_source_file = b.path("src/constants/lens_cover.zig") });
    mod.addAnonymousImport("room_lights", .{ .root_source_file = b.path("src/constants/room_lights.zig") });
    mod.addAnonymousImport("letter", .{ .root_source_file = b.path("src/render/Letter.zig") });
    mod.addAnonymousImport("license", .{ .root_source_file = b.path("LICENSE") });
    fonts.addToModule(b, mod);
    // The pages of the help window.
    mod.addImport("docs", b.createModule(.{ .root_source_file = b.path("docs/pages.zig") }));
}
