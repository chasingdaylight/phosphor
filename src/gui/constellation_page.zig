//! Opens the page with the constellations, which the program has in it: it
//! writes the page to its own folder for the browser.
const std = @import("std");
const w = @import("win32").everything;
const extra = @import("win32/extra.zig");
const Form = @import("Form.zig");
const App = @import("App.zig");
const web_pages = @import("../constants/web_pages.zig");
const places = @import("../site/places.zig");
const docs = @import("docs");

const page = docs.file(web_pages.constellations);

/// `owner` is the window that asks.
pub fn open(arena: std.mem.Allocator, io: std.Io, environ: *const std.process.Environ.Map, app: *App, owner: ?w.HWND) !void {
    const file = try places.statePath(arena, environ, web_pages.constellations) orelse
        return app.console.appendOutput(.problem, "Cannot open the constellations: there is no folder to write the page to.");
    write(io, file) catch |err|
        return app.console.appendOutput(.problem, try app.console.arena.allocator().print("Cannot write {s}: {t}", .{ file, err }));
    if (try openInBrowser(arena, owner, file)) return;
    if (!extra.shellExecuteSucceeded(w.ShellExecuteW(owner, w.L("open"), try Form.wideOf(arena, file), null, null, w.SW_SHOWNORMAL)))
        return app.console.appendOutput(.problem, try app.console.arena.allocator().print("No program opens {s}.", .{file}));
}

fn write(io: std.Io, file: []const u8) !void {
    const cwd = std.Io.Dir.cwd();
    if (std.Io.Dir.path.dirname(file)) |folder| try cwd.createDirPath(io, folder);
    try cwd.writeFile(io, .{ .sub_path = file, .data = page });
}

/// Asks for the browser by name, because another program, such as an editor,
/// may be the one that opens `.html` files. False if it did not start.
fn openInBrowser(arena: std.mem.Allocator, owner: ?w.HWND, file: []const u8) !bool {
    var browser: [1024:0]u16 = undefined;
    var browser_length: u32 = browser.len;
    if (w.AssocQueryStringW(w.ASSOCF_IS_PROTOCOL, w.ASSOCSTR_EXECUTABLE, w.L("https"), w.L("open"), &browser, &browser_length).failed) return false;
    const quoted = try Form.wideOf(arena, try arena.print("\"{s}\"", .{file}));
    return extra.shellExecuteSucceeded(w.ShellExecuteW(owner, w.L("open"), &browser, quoted, null, w.SW_SHOWNORMAL));
}
