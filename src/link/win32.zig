//! What the link needs from Windows: shared memory, processes, and a question
//! to the operator.
const std = @import("std");
const w = @import("win32").everything;
const os = @import("../os.zig");
const SharedMemory = @import("SharedMemory.zig");

pub const Handle = ?w.HANDLE;
pub const CloseHandle = w.CloseHandle;

/// To wait for its end, query it, and end it.
const process_rights: w.PROCESS_ACCESS_RIGHTS = .{ .SYNCHRONIZE = 1, .QUERY_LIMITED_INFORMATION = 1, .TERMINATE = 1 };

/// Shared memory found by name.
pub const Mapping = struct {
    handle: Handle,
    memory: SharedMemory.Memory,

    pub fn close(mapping: Mapping) void {
        _ = w.UnmapViewOfFile(mapping.memory.ptr);
        _ = CloseHandle(mapping.handle);
    }
};

/// Visible to this login only.
fn wideName(gpa: std.mem.Allocator, name: []const u8) error{ OutOfMemory, WindowSystem }![:0]u16 {
    const prefixed = try std.mem.concat(gpa, u8, &.{ "Local\\", name });
    defer gpa.free(prefixed);
    return std.unicode.utf8ToUtf16LeAllocZ(gpa, prefixed) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.InvalidUtf8 => return error.WindowSystem,
    };
}

/// New memory, with only the head backed so far; null if the name exists.
pub fn create(gpa: std.mem.Allocator, name: []const u8, size: usize, head: usize) error{ OutOfMemory, WindowSystem }!?Mapping {
    const wide = try wideName(gpa, name);
    defer gpa.free(wide);
    w.SetLastError(.NO_ERROR);
    const handle = w.CreateFileMappingW(w.INVALID_HANDLE_VALUE, null, .{ .PAGE_READWRITE = 1, .SEC_RESERVE = 1 }, @truncate(size >> 32), @truncate(size), wide) orelse return error.WindowSystem;
    if (w.GetLastError() == .ERROR_ALREADY_EXISTS) {
        _ = CloseHandle(handle);
        return null;
    }
    errdefer _ = CloseHandle(handle);
    const mapping = try mapView(handle, size);
    if (!commit(mapping.memory[0..head])) {
        _ = w.UnmapViewOfFile(mapping.memory.ptr);
        return error.WindowSystem;
    }
    return mapping;
}

/// Null if the name does not exist.
pub fn open(gpa: std.mem.Allocator, name: []const u8, size: usize) error{ OutOfMemory, WindowSystem }!?Mapping {
    const wide = try wideName(gpa, name);
    defer gpa.free(wide);
    const handle = w.OpenFileMappingW(@bitCast(w.FILE_MAP_WRITE), 0, wide) orelse return null;
    errdefer _ = CloseHandle(handle);
    return try mapView(handle, size);
}

fn mapView(handle: Handle, size: usize) error{WindowSystem}!Mapping {
    const start = w.MapViewOfFile(handle, w.FILE_MAP_WRITE, 0, 0, size) orelse return error.WindowSystem;
    const memory: [*]align(SharedMemory.page) u8 = @ptrCast(@alignCast(start));
    return .{ .handle = handle, .memory = memory[0..size] };
}

/// Backs a part of the shared memory.
pub fn commit(part: []u8) bool {
    return part.len == 0 or w.VirtualAlloc(part.ptr, part.len, w.MEM_COMMIT, w.PAGE_READWRITE) != null;
}

pub fn thisProcess() SharedMemory.Process {
    return .{ .number = w.GetCurrentProcessId(), .began = startTimeOf(w.GetCurrentProcess()) };
}

fn startTimeOf(process: Handle) u64 {
    var times: [4]w.FILETIME = undefined;
    return if (w.GetProcessTimes(process, &times[0], &times[1], &times[2], &times[3]) != 0) os.ticksOf(times[0]) else 0;
}

/// A handle of the process if it still runs, for the caller to close; null if
/// it is gone.
pub fn openIfRunning(process: SharedMemory.Process) Handle {
    if (process.number == 0) return null;
    const handle = w.OpenProcess(process_rights, 0, process.number) orelse return null;
    if (startTimeOf(handle) == process.began and !hasEnded(handle, 0)) return handle;
    _ = CloseHandle(handle);
    return null;
}

/// Waits at most `milliseconds`.
pub fn hasEnded(process: Handle, milliseconds: u32) bool {
    return w.WaitForSingleObject(process, milliseconds) == .NO_ERROR;
}

/// Ends a process at once and waits until it is gone. False if it stays.
pub fn terminate(process: Handle, milliseconds: u32) bool {
    _ = w.TerminateProcess(process, 1);
    return hasEnded(process, milliseconds);
}

pub fn exitCode(process: Handle) u32 {
    var code: u32 = 0;
    _ = w.GetExitCodeProcess(process, &code);
    return code;
}

/// Keeps the picture going when other programs are busy.
pub fn raisePriority() void {
    _ = w.SetPriorityClass(w.GetCurrentProcess(), w.ABOVE_NORMAL_PRIORITY_CLASS);
}

pub fn hasConsole() bool {
    return w.GetConsoleWindow() != null;
}

/// Asks the operator; true for yes.
pub fn confirm(window: ?w.HWND, title: [*:0]const u16, question: [*:0]const u16) bool {
    // zigwin32 has no name for the pair that is the warning sign.
    return w.MessageBoxW(window, question, title, .{ .YESNO = 1, .ICONHAND = 1, .ICONQUESTION = 1 }) == .YES;
}
