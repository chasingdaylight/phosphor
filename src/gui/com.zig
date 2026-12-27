//! System objects that are used through function tables (COM).
const w = @import("win32/constants.zig");

pub const Object = *align(@alignOf(usize)) anyopaque;

pub const Id = [16]u8;

pub const query = w.object.query;

/// The function with this number in the table of the object.
pub fn method(object: Object, index: usize, comptime Function: type) *const Function {
    const table: *const [*]const *const anyopaque = @ptrCast(object);
    return @ptrCast(@alignCast(table.*[index]));
}

pub fn free(object: ?Object) void {
    const it = object orelse return;
    _ = method(it, w.object.release, fn (Object) callconv(.winapi) u32)(it);
}
