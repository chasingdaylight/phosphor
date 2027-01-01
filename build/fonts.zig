//! The font files that the program carries, from the archives that
//! `build.zig.zon` names; `src/gui/win32/fonts.zig` embeds them.
const rstd = @import("rstd");

const Build = rstd.buildutils.Build;
const Module = rstd.buildutils.Module;

pub fn addToModule(b: *Build, mod: *Module) void {
    // The font of the dialogs and of the labels on the pictures.
    const arimo = b.dependency("arimo", .{});
    mod.addAnonymousImport("arimo_regular.ttf", .{ .root_source_file = arimo.path("text-fonts/arimo/fonts/ttf/Arimo-Regular.ttf") });
    mod.addAnonymousImport("arimo_bold.ttf", .{ .root_source_file = arimo.path("text-fonts/arimo/fonts/ttf/Arimo-Bold.ttf") });
    mod.addAnonymousImport("arimo_italic.ttf", .{ .root_source_file = arimo.path("text-fonts/arimo/fonts/ttf/Arimo-Italic.ttf") });
    // The monospace font of the window.
    const mono = b.dependency("rhcm", .{});
    mod.addAnonymousImport("mono_regular.ttf", .{ .root_source_file = mono.path("RHyperCommitMono-Regular.ttf") });
    mod.addAnonymousImport("mono_bold.ttf", .{ .root_source_file = mono.path("RHyperCommitMono-Bold.ttf") });
    mod.addAnonymousImport("mono_italic.ttf", .{ .root_source_file = mono.path("RHyperCommitMono-Italic.ttf") });
}

/// The font inside the pages.
pub fn addWebFont(b: *Build, mod: *Module) void {
    mod.addAnonymousImport("arimo.woff2", .{ .root_source_file = b.dependency("arimo", .{}).path("text-fonts/arimo/fonts/webfonts/Arimo[wght].woff2") });
}
