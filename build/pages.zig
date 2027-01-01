//! The pages with the constellation figures, which a program for this
//! computer writes.
const rstd = @import("rstd");
const fonts = @import("fonts.zig");
const templates = @import("../src/figure_pages/templates.zig");
const web_pages = @import("../src/constants/web_pages.zig");

const rstdbuild = rstd.buildutils;
const Build = rstdbuild.Build;

/// Returns the gallery page, which the program has in it; the build
/// installs it too, and so does `constellations` alone.
pub fn add(b: *Build) rstdbuild.LazyPath {
    const mod = b.createModule(.{ .root_source_file = b.path("src/figure_pages.zig"), .target = b.graph.host });
    mod.addAnonymousImport("license", .{ .root_source_file = b.path("LICENSE") });
    addTemplates(b, mod);
    const tool = b.addExecutable(.{ .name = "figure_pages", .root_module = mod });

    const gallery = b.addRunArtifact(tool);
    gallery.addArg("gallery");
    const page = gallery.addOutputFileArg2(web_pages.constellations, .{});
    b.step("constellations", "Write the page of the constellations to zig-out").dependOn(&b.addInstallFile(page, web_pages.constellations).step);

    const output = b.option([]const u8, "figure-editor", "Where figure-editor writes the page (default: figure-editor.html)") orelse "figure-editor.html";
    const cache = b.option([]const u8, "figure-cache", "Where figure-editor keeps what it fetches (default: .zig-cache/figure-editor)") orelse ".zig-cache/figure-editor";
    const sets = b.option([]const []const u8, "figure-set", "One more set of figures for figure-editor, a file like src/data/figures.txt") orelse &.{};
    const editor = b.addRunArtifact(tool);
    // The paths are from the root of the repository.
    editor.setCwd(b.path("."));
    editor.has_side_effects = true;
    editor.addArgs(&.{ "editor", cache, output, "figure-sets" });
    editor.addArgs(sets);
    b.step("figure-editor", "Write the figure editor page; the first time, it fetches the other sets").dependOn(&editor.step);
    return page;
}

/// The pages without their data, by the names that `templates.zig` has.
pub fn addTemplates(b: *Build, mod: *rstdbuild.Module) void {
    inline for (templates.files) |file| {
        mod.addAnonymousImport(templates.importName(file), .{ .root_source_file = b.path(templates.importName(file)) });
    }
    fonts.addWebFont(b, mod);
}
