//! Opens the page with the constellations, which comes with the program.
const std = @import("std");
const w = @import("win32").everything;
const extra = @import("win32/extra.zig");
const Form = @import("Form.zig");
const App = @import("App.zig");
const web_pages = @import("../constants/web_pages.zig");
const places = @import("../site/places.zig");

/// `over` is the window that asks.
pub fn open(arena: std.mem.Allocator, io: std.Io, app: *App, over: ?w.HWND) !void {
    const beside = try places.besideProgram(arena, io, web_pages.constellations) orelse
        return app.console.appendOutput(.problem, "Cannot open the constellations: the folder of the program is unknown.");
    const file = try std.Io.Dir.path.resolveAlloc(arena, &.{beside});
    std.Io.Dir.cwd().access(io, file, .{}) catch |err|
        return app.console.appendOutput(.problem, try app.console.arena.allocator().print("Cannot open {s}: {t}", .{ file, err }));
    if (try inBrowser(arena, over, file)) return;
    if (!extra.opened(w.ShellExecuteW(over, w.L("open"), try Form.wideOf(arena, file), null, null, w.SW_SHOWNORMAL)))
        return app.console.appendOutput(.problem, try app.console.arena.allocator().print("No program opens {s}.", .{file}));
}

/// Asks for the browser by name, because another program, such as an editor,
/// may be the one that opens `.html` files. False if it did not start.
fn inBrowser(arena: std.mem.Allocator, over: ?w.HWND, file: []const u8) !bool {
    var browser: [1024:0]u16 = undefined;
    var room: u32 = browser.len;
    if (w.AssocQueryStringW(w.ASSOCF_IS_PROTOCOL, w.ASSOCSTR_EXECUTABLE, w.L("https"), w.L("open"), &browser, &room).failed) return false;
    const quoted = try Form.wideOf(arena, try arena.print("\"{s}\"", .{file}));
    return extra.opened(w.ShellExecuteW(over, w.L("open"), &browser, quoted, null, w.SW_SHOWNORMAL));
}
