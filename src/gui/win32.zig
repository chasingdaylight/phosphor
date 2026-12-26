//! The few Windows calls the window needs.
const std = @import("std");

pub const wide = std.unicode.utf8ToUtf16LeStringLiteral;

pub const Handle = ?*anyopaque;
pub const Procedure = *const fn (Handle, u32, usize, isize) callconv(.winapi) isize;

pub const Point = extern struct { x: i32 = 0, y: i32 = 0 };
pub const Rect = extern struct { left: i32 = 0, top: i32 = 0, right: i32 = 0, bottom: i32 = 0 };

pub const Class = extern struct {
    size: u32 = @sizeOf(Class),
    style: u32 = 0,
    procedure: Procedure,
    class_extra: i32 = 0,
    window_extra: i32 = 0,
    instance: Handle,
    icon: Handle = null,
    cursor: Handle = null,
    background: Handle = null,
    menu: ?[*:0]const u8 = null,
    name: [*:0]const u8,
    small_icon: Handle = null,
};

pub const WideClass = extern struct {
    size: u32 = @sizeOf(WideClass),
    style: u32 = 0,
    procedure: Procedure,
    class_extra: i32 = 0,
    window_extra: i32 = 0,
    instance: Handle,
    icon: Handle = null,
    cursor: Handle = null,
    background: Handle = null,
    menu: ?[*:0]const u16 = null,
    name: [*:0]const u16,
    small_icon: Handle = null,
};

pub const FolderChoice = extern struct {
    owner: Handle,
    root: Handle = null,
    name: ?[*]u16 = null,
    title: [*:0]const u16,
    flags: u32,
    callback: Handle = null,
    parameter: isize = 0,
    image: i32 = 0,
};

pub const FileChoice = extern struct {
    size: u32 = @sizeOf(FileChoice),
    owner: Handle,
    instance: Handle = null,
    /// Pairs of a name and its patterns.
    filter: [*:0]const u16,
    own_filter: ?[*]u16 = null,
    own_filter_room: u32 = 0,
    filter_index: u32 = 1,
    file: [*]u16,
    room: u32,
    file_title: ?[*]u16 = null,
    file_title_room: u32 = 0,
    folder: ?[*:0]const u16 = null,
    title: [*:0]const u16,
    flags: u32,
    file_offset: u16 = 0,
    extension_offset: u16 = 0,
    default_extension: ?[*:0]const u16 = null,
    parameter: isize = 0,
    hook: Handle = null,
    template: ?[*:0]const u16 = null,
    reserved: Handle = null,
    reserved_number: u32 = 0,
    more_flags: u32 = 0,
};

pub const Message = extern struct {
    window: Handle = null,
    id: u32 = 0,
    wparam: usize = 0,
    lparam: isize = 0,
    time: u32 = 0,
    point: Point = .{},
    private: u32 = 0,
};

pub const Paint = extern struct {
    context: Handle = null,
    erase: i32 = 0,
    rect: Rect = .{},
    restore: i32 = 0,
    update: i32 = 0,
    reserved: [32]u8 = @splat(0),
};

pub const BitmapInfo = extern struct {
    size: u32 = 40,
    width: i32,
    /// Negative: the first row is the top one.
    height: i32,
    planes: u16 = 1,
    bits: u16 = 32,
    compression: u32 = 0,
    image_size: u32 = 0,
    x_per_meter: i32 = 0,
    y_per_meter: i32 = 0,
    used: u32 = 0,
    important: u32 = 0,
    colors: [1]u32 = .{0},
};

pub const Placement = extern struct {
    length: u32 = @sizeOf(Placement),
    flags: u32 = 0,
    show: u32 = 0,
    least: Point = .{},
    most: Point = .{},
    normal: Rect = .{},
};

pub const MonitorInfo = extern struct {
    size: u32 = @sizeOf(MonitorInfo),
    monitor: Rect = .{},
    work: Rect = .{},
    flags: u32 = 0,
};

pub const wm = struct {
    pub const destroy = 0x0002;
    pub const size = 0x0005;
    pub const paint = 0x000f;
    pub const close = 0x0010;
    pub const erase_background = 0x0014;
    pub const set_font = 0x0030;
    pub const command = 0x0111;
    pub const key_down = 0x0100;
    pub const key_up = 0x0101;
    pub const char = 0x0102;
    pub const kill_focus = 0x0008;
    pub const mouse_move = 0x0200;
    pub const left_down = 0x0201;
    pub const left_up = 0x0202;
    pub const wheel = 0x020a;
    pub const dpi_changed = 0x02e0;
};

/// Styles of what is in a dialog.
pub const control = struct {
    pub const visible_child = 0x5000_0000;
    pub const disabled = 0x0800_0000;
    pub const tab_stop = 0x0001_0000;
    /// Scrolls sideways with the text.
    pub const edit = tab_stop | 0x0080;
    /// Scrolls down too; Enter begins a line.
    pub const many_lines = 0x0020_0000 | 0x0004 | 0x0040 | 0x1000;
    pub const default_button = 0x0001;
    /// Scrolls both ways, of any height.
    pub const list = tab_stop | 0x0030_0000 | 0x0100;
    /// One of a list, that drops down.
    pub const choice = tab_stop | 0x0020_0000 | 0x0003;
    /// Of the extended styles.
    pub const sunken = 0x0000_0200;
};

pub const list_box = struct {
    pub const insert = 0x0181;
    pub const delete = 0x0182;
    pub const select = 0x0186;
    pub const selected = 0x0188;
    pub const text = 0x0189;
    pub const length = 0x018a;
    pub const count = 0x018b;
    pub const set_extent = 0x0194;
};

pub const combo_box = struct {
    pub const add = 0x0143;
    pub const selected = 0x0147;
    pub const select = 0x014e;
};

pub const popup = 0x8000_0000;
pub const caption = 0x00c0_0000;
pub const system_menu = 0x0008_0000;
pub const clip_children = 0x0200_0000;
pub const menu_popup = 0x0010;
pub const show_normal = 1;
/// The system's color for dialogs, as a brush.
pub const dialog_background: Handle = @ptrFromInt(16);
pub const apartment = 2;
/// Folders of the file system only, in the resizable window.
pub const folders_only = 0x0001 | 0x0040;
pub const max_path = 260;
/// Room for the paths Windows takes beyond that.
pub const long_path = 4096;
/// The explorer's window, for a file that is there.
pub const existing_file = 0x0008_0000 | 0x1000 | 0x0800 | 0x0004;
pub const overlapped_window = 0x00cf0000;
pub const use_default: i32 = @bitCast(@as(u32, 0x80000000));
pub const show_maximized = 3;
pub const user_data = -21;
pub const style_data = -16;
pub const maximized_style = 0x01000000;
pub const nearest_monitor = 2;
/// Frame changed, order kept, shown.
pub const apply_style = 0x0020 | 0x0004 | 0x0040;
pub const peek_remove = 1;
pub const source_copy = 0x00cc0020;
pub const transparent = 1;
pub const text_clipped = 4;
pub const clipboard_text = 1;
pub const arrow: ?*const anyopaque = @ptrFromInt(32512);
/// Per monitor, version 2.
pub const dpi_per_monitor: Handle = @ptrFromInt(@as(usize, @bitCast(@as(isize, -4))));

pub extern "kernel32" fn GetModuleHandleA(name: ?[*:0]const u8) callconv(.winapi) Handle;
pub extern "kernel32" fn GetConsoleProcessList(list: [*]u32, count: u32) callconv(.winapi) u32;
pub extern "kernel32" fn FreeConsole() callconv(.winapi) i32;
pub extern "kernel32" fn GlobalLock(memory: Handle) callconv(.winapi) ?[*:0]const u8;
pub extern "kernel32" fn GlobalUnlock(memory: Handle) callconv(.winapi) i32;

pub extern "kernel32" fn GetCurrentDirectoryW(room: u32, path: [*]u16) callconv(.winapi) u32;
pub extern "kernel32" fn SetCurrentDirectoryW(path: [*:0]const u16) callconv(.winapi) i32;

pub extern "user32" fn SetProcessDpiAwarenessContext(context: Handle) callconv(.winapi) i32;
pub extern "user32" fn GetDpiForWindow(window: Handle) callconv(.winapi) u32;
pub extern "user32" fn RegisterClassExA(class: *const Class) callconv(.winapi) u16;
pub extern "user32" fn CreateWindowExA(extended: u32, class: [*:0]const u8, title: [*:0]const u8, style: u32, x: i32, y: i32, width: i32, height: i32, parent: Handle, menu: Handle, instance: Handle, parameter: ?*anyopaque) callconv(.winapi) Handle;
pub extern "user32" fn DestroyWindow(window: Handle) callconv(.winapi) i32;
pub extern "user32" fn ShowWindow(window: Handle, how: i32) callconv(.winapi) i32;
pub extern "user32" fn DefWindowProcA(window: Handle, id: u32, wparam: usize, lparam: isize) callconv(.winapi) isize;
pub extern "user32" fn SetWindowLongPtrA(window: Handle, index: i32, value: isize) callconv(.winapi) isize;
pub extern "user32" fn GetWindowLongPtrA(window: Handle, index: i32) callconv(.winapi) isize;
pub extern "user32" fn PeekMessageW(message: *Message, window: Handle, first: u32, last: u32, remove: u32) callconv(.winapi) i32;
pub extern "user32" fn TranslateMessage(message: *const Message) callconv(.winapi) i32;
pub extern "user32" fn DispatchMessageW(message: *const Message) callconv(.winapi) isize;
pub extern "user32" fn GetWindowPlacement(window: Handle, placement: *Placement) callconv(.winapi) i32;
pub extern "user32" fn SetWindowPlacement(window: Handle, placement: *const Placement) callconv(.winapi) i32;
pub extern "user32" fn SetWindowPos(window: Handle, after: Handle, x: i32, y: i32, width: i32, height: i32, flags: u32) callconv(.winapi) i32;
pub extern "user32" fn MonitorFromWindow(window: Handle, otherwise: u32) callconv(.winapi) Handle;
pub extern "user32" fn GetMonitorInfoA(monitor: Handle, info: *MonitorInfo) callconv(.winapi) i32;
pub extern "user32" fn GetClientRect(window: Handle, rect: *Rect) callconv(.winapi) i32;
pub extern "user32" fn IsIconic(window: Handle) callconv(.winapi) i32;
pub extern "user32" fn ScreenToClient(window: Handle, point: *Point) callconv(.winapi) i32;
pub extern "user32" fn SetCapture(window: Handle) callconv(.winapi) Handle;
pub extern "user32" fn ReleaseCapture() callconv(.winapi) i32;
pub extern "user32" fn LoadCursorA(instance: Handle, name: ?*const anyopaque) callconv(.winapi) Handle;
pub extern "user32" fn GetDC(window: Handle) callconv(.winapi) Handle;
pub extern "user32" fn ReleaseDC(window: Handle, context: Handle) callconv(.winapi) i32;
pub extern "user32" fn BeginPaint(window: Handle, paint: *Paint) callconv(.winapi) Handle;
pub extern "user32" fn EndPaint(window: Handle, paint: *const Paint) callconv(.winapi) i32;
pub extern "user32" fn OpenClipboard(window: Handle) callconv(.winapi) i32;
pub extern "user32" fn GetClipboardData(format: u32) callconv(.winapi) Handle;
pub extern "user32" fn CloseClipboard() callconv(.winapi) i32;

pub extern "user32" fn RegisterClassExW(class: *const WideClass) callconv(.winapi) u16;
pub extern "user32" fn CreateWindowExW(extended: u32, class: [*:0]const u16, title: [*:0]const u16, style: u32, x: i32, y: i32, width: i32, height: i32, parent: Handle, menu: Handle, instance: Handle, parameter: ?*anyopaque) callconv(.winapi) Handle;
pub extern "user32" fn DefWindowProcW(window: Handle, id: u32, wparam: usize, lparam: isize) callconv(.winapi) isize;
pub extern "user32" fn SendMessageW(window: Handle, id: u32, wparam: usize, lparam: isize) callconv(.winapi) isize;
pub extern "user32" fn IsDialogMessageW(dialog: Handle, message: *Message) callconv(.winapi) i32;
pub extern "user32" fn SetWindowTextA(window: Handle, text: [*:0]const u8) callconv(.winapi) i32;
pub extern "user32" fn SetWindowTextW(window: Handle, text: [*:0]const u16) callconv(.winapi) i32;
pub extern "user32" fn GetWindowTextW(window: Handle, text: [*]u16, room: i32) callconv(.winapi) i32;
pub extern "user32" fn GetWindowRect(window: Handle, rect: *Rect) callconv(.winapi) i32;
pub extern "user32" fn AdjustWindowRectEx(rect: *Rect, style: u32, menu: i32, extended: u32) callconv(.winapi) i32;
pub extern "user32" fn EnableWindow(window: Handle, on: i32) callconv(.winapi) i32;
pub extern "user32" fn IsWindowEnabled(window: Handle) callconv(.winapi) i32;
pub extern "user32" fn SetFocus(window: Handle) callconv(.winapi) Handle;
pub extern "user32" fn CreateMenu() callconv(.winapi) Handle;
pub extern "user32" fn CreatePopupMenu() callconv(.winapi) Handle;
pub extern "user32" fn AppendMenuA(menu: Handle, flags: u32, item: usize, text: [*:0]const u8) callconv(.winapi) i32;
pub extern "user32" fn SetMenu(window: Handle, menu: Handle) callconv(.winapi) i32;

pub extern "comctl32" fn InitCommonControls() callconv(.winapi) void;
pub extern "comdlg32" fn GetOpenFileNameW(choice: *const FileChoice) callconv(.winapi) i32;
pub extern "ole32" fn CoInitializeEx(reserved: Handle, kind: u32) callconv(.winapi) i32;
pub extern "ole32" fn CoUninitialize() callconv(.winapi) void;
pub extern "ole32" fn CoTaskMemFree(memory: Handle) callconv(.winapi) void;
pub extern "shell32" fn SHBrowseForFolderW(choice: *const FolderChoice) callconv(.winapi) Handle;
pub extern "shell32" fn SHGetPathFromIDListW(list: Handle, path: [*]u16) callconv(.winapi) i32;

pub extern "gdi32" fn CreateCompatibleDC(context: Handle) callconv(.winapi) Handle;
pub extern "gdi32" fn DeleteDC(context: Handle) callconv(.winapi) i32;
pub extern "gdi32" fn CreateDIBSection(context: Handle, info: *const BitmapInfo, usage: u32, bits: *?*anyopaque, section: Handle, offset: u32) callconv(.winapi) Handle;
pub extern "gdi32" fn SelectObject(context: Handle, object: Handle) callconv(.winapi) Handle;
pub extern "gdi32" fn DeleteObject(object: Handle) callconv(.winapi) i32;
pub extern "gdi32" fn CreateFontA(height: i32, width: i32, escapement: i32, orientation: i32, weight: i32, italic: u32, underline: u32, strike: u32, charset: u32, precision: u32, clip: u32, quality: u32, pitch: u32, face: [*:0]const u8) callconv(.winapi) Handle;
pub extern "gdi32" fn GetTextExtentPoint32A(context: Handle, text: [*]const u8, length: i32, size: *Point) callconv(.winapi) i32;
pub extern "gdi32" fn SetTextColor(context: Handle, color: u32) callconv(.winapi) u32;
pub extern "gdi32" fn SetBkMode(context: Handle, mode: i32) callconv(.winapi) i32;
pub extern "gdi32" fn ExtTextOutA(context: Handle, x: i32, y: i32, options: u32, rect: *const Rect, text: [*]const u8, length: u32, gaps: ?[*]const i32) callconv(.winapi) i32;
pub extern "gdi32" fn BitBlt(to: Handle, x: i32, y: i32, width: i32, height: i32, from: Handle, from_x: i32, from_y: i32, operation: u32) callconv(.winapi) i32;
pub extern "gdi32" fn GdiFlush() callconv(.winapi) i32;

pub extern "dwmapi" fn DwmFlush() callconv(.winapi) i32;
