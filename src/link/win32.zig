//! What the link needs from Windows: shared memory, processes, and a question
//! to the operator.
const std = @import("std");
const Space = @import("Space.zig");

pub const Handle = ?*anyopaque;

const read_write = 0x04;
const reserve = 0x0400_0000;
const commit = 0x1000;
const map_write = 0x0002;
const invalid: Handle = @ptrFromInt(std.math.maxInt(usize));
/// To wait for its end, query it, and end it.
const process_rights = 0x0010_0000 | 0x1000 | 0x0001;
const above_normal = 0x8000;

/// Shared memory found by name.
pub const Mapping = struct {
    handle: Handle,
    memory: Space.Memory,

    pub fn close(mapping: Mapping) void {
        _ = UnmapViewOfFile(mapping.memory.ptr);
        _ = CloseHandle(mapping.handle);
    }
};

/// Visible to this login only.
fn wideName(gpa: std.mem.Allocator, name: []const u8) error{ OutOfMemory, WindowSystem }![:0]u16 {
    const whole = try std.mem.concat(gpa, u8, &.{ "Local\\", name });
    defer gpa.free(whole);
    return std.unicode.utf8ToUtf16LeAllocZ(gpa, whole) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.InvalidUtf8 => return error.WindowSystem,
    };
}

/// New memory, with only the head backed so far; null if the name exists.
pub fn create(gpa: std.mem.Allocator, name: []const u8, size: usize, head: usize) error{ OutOfMemory, WindowSystem }!?Mapping {
    const wide = try wideName(gpa, name);
    defer gpa.free(wide);
    SetLastError(0);
    const handle = CreateFileMappingW(invalid, null, read_write | reserve, @truncate(size >> 32), @truncate(size), wide) orelse return error.WindowSystem;
    if (GetLastError() == already_exists) {
        _ = CloseHandle(handle);
        return null;
    }
    errdefer _ = CloseHandle(handle);
    const mapping = try view(handle, size);
    if (!back(mapping.memory[0..head])) {
        _ = UnmapViewOfFile(mapping.memory.ptr);
        return error.WindowSystem;
    }
    return mapping;
}

/// Null if the name does not exist.
pub fn open(gpa: std.mem.Allocator, name: []const u8, size: usize) error{ OutOfMemory, WindowSystem }!?Mapping {
    const wide = try wideName(gpa, name);
    defer gpa.free(wide);
    const handle = OpenFileMappingW(map_write, 0, wide) orelse return null;
    errdefer _ = CloseHandle(handle);
    return try view(handle, size);
}

fn view(handle: Handle, size: usize) error{WindowSystem}!Mapping {
    const start = MapViewOfFile(handle, map_write, 0, 0, size) orelse return error.WindowSystem;
    const memory: [*]align(Space.page) u8 = @ptrCast(@alignCast(start));
    return .{ .handle = handle, .memory = memory[0..size] };
}

/// Backs a part of the shared memory.
pub fn back(part: []u8) bool {
    return part.len == 0 or VirtualAlloc(part.ptr, part.len, commit, read_write) != null;
}

pub fn thisProcess() Space.Process {
    return .{ .number = GetCurrentProcessId(), .began = beganAt(GetCurrentProcess()) };
}

fn beganAt(process: Handle) u64 {
    var times: [4]u64 = @splat(0);
    return if (GetProcessTimes(process, &times[0], &times[1], &times[2], &times[3]) != 0) times[0] else 0;
}

/// A handle of the process if it still runs, for the caller to close; null if
/// it is gone.
pub fn running(process: Space.Process) Handle {
    if (process.number == 0) return null;
    const handle = OpenProcess(process_rights, 0, process.number) orelse return null;
    if (beganAt(handle) == process.began and !hasEnded(handle, 0)) return handle;
    _ = CloseHandle(handle);
    return null;
}

/// Waits at most `milliseconds`.
pub fn hasEnded(process: Handle, milliseconds: u32) bool {
    return WaitForSingleObject(process, milliseconds) == 0;
}

/// Ends a process at once and waits until it is gone. False if it stays.
pub fn end(process: Handle, milliseconds: u32) bool {
    _ = TerminateProcess(process, 1);
    return hasEnded(process, milliseconds);
}

pub fn exitCode(process: Handle) u32 {
    var code: u32 = 0;
    _ = GetExitCodeProcess(process, &code);
    return code;
}

/// Keeps the picture going when other programs are busy.
pub fn raisePriority() void {
    _ = SetPriorityClass(GetCurrentProcess(), above_normal);
}

pub fn hasConsole() bool {
    return GetConsoleWindow() != null;
}

/// Asks the operator; true for yes.
pub fn ask(window: Handle, title: [*:0]const u16, question: [*:0]const u16) bool {
    const yes_no_warning = 0x0004 | 0x0030;
    const yes = 6;
    return MessageBoxW(window, question, title, yes_no_warning) == yes;
}

const already_exists = 183;

extern "kernel32" fn CreateFileMappingW(file: Handle, security: ?*const anyopaque, protection: u32, size_high: u32, size_low: u32, name: [*:0]const u16) callconv(.winapi) Handle;
extern "kernel32" fn OpenFileMappingW(access: u32, inherit: i32, name: [*:0]const u16) callconv(.winapi) Handle;
extern "kernel32" fn MapViewOfFile(mapping: Handle, access: u32, offset_high: u32, offset_low: u32, size: usize) callconv(.winapi) Handle;
extern "kernel32" fn UnmapViewOfFile(start: *const anyopaque) callconv(.winapi) i32;
extern "kernel32" fn VirtualAlloc(start: ?*anyopaque, size: usize, kind: u32, protection: u32) callconv(.winapi) Handle;
pub extern "kernel32" fn CloseHandle(handle: Handle) callconv(.winapi) i32;
extern "kernel32" fn OpenProcess(access: u32, inherit: i32, number: u32) callconv(.winapi) Handle;
extern "kernel32" fn GetProcessTimes(process: Handle, began: *u64, ended: *u64, kernel: *u64, user: *u64) callconv(.winapi) i32;
extern "kernel32" fn WaitForSingleObject(handle: Handle, milliseconds: u32) callconv(.winapi) u32;
extern "kernel32" fn TerminateProcess(process: Handle, code: u32) callconv(.winapi) i32;
extern "kernel32" fn GetExitCodeProcess(process: Handle, code: *u32) callconv(.winapi) i32;
extern "kernel32" fn SetPriorityClass(process: Handle, class: u32) callconv(.winapi) i32;
extern "kernel32" fn GetCurrentProcess() callconv(.winapi) Handle;
extern "kernel32" fn GetCurrentProcessId() callconv(.winapi) u32;
extern "kernel32" fn GetConsoleWindow() callconv(.winapi) Handle;
extern "kernel32" fn GetLastError() callconv(.winapi) u32;
extern "kernel32" fn SetLastError(code: u32) callconv(.winapi) void;
extern "user32" fn MessageBoxW(window: Handle, text: [*:0]const u16, title: [*:0]const u16, kind: u32) callconv(.winapi) i32;
