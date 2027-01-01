//! The two fonts of the window, the dialogs, and the labels: change a
//! font here and nowhere else. Both are carried in the program, in regular,
//! bold, and italic, so that it looks the same on every computer.
//!
//! The font files are from the releases of
//! <https://github.com/chasingdaylight/fonts>, unchanged; `build.zig` takes
//! them from the archives that `build.zig.zon` names. Arimo 1.33 of
//! <https://github.com/googlefonts/Arimo> is in `arimo.tar.gz` of the
//! release `v0.1.1`. RHyperCommitMono is in `rhcm-1.143-r2.zip` of the
//! release `rhcnm-1.143-r2`: Commit Mono 1.143 with four glyphs of Atkinson
//! Hyperlegible Mono 2.001. Both are under the SIL OFL 1.1; see
//! `../../data/licenses.md`.
const w = @import("win32").everything;

/// The names to ask the system for, once `load` has run. `sans` is for
/// dialogs, lists, and picture labels; `mono` for the panes of the window,
/// the editor, code in the help, and the time codes on frames.
pub const sans = "Arimo";
pub const mono = "RHyperCommitMono";

const files = [_][]const u8{
    @embedFile("arimo_regular.ttf"),
    @embedFile("arimo_bold.ttf"),
    @embedFile("arimo_italic.ttf"),
    @embedFile("mono_regular.ttf"),
    @embedFile("mono_bold.ttf"),
    @embedFile("mono_italic.ttf"),
};

var loaded = false;

/// Makes the carried fonts known to this program only. Without it, the
/// system picks a font of its own for the name.
pub fn load() void {
    if (loaded) return;
    loaded = true;
    for (files) |file| {
        var count: u32 = 0;
        _ = w.AddFontMemResourceEx(@constCast(file.ptr), @intCast(file.len), null, &count);
    }
}
