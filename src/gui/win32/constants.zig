//! What the window needs from Windows: types, numbers, and functions.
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
    /// Negative if the first row is the top one.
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

pub const HighContrast = extern struct { size: u32 = @sizeOf(HighContrast), flags: u32 = 0, scheme: Handle = null };

pub const MenuBarInfo = extern struct {
    size: u32 = @sizeOf(MenuBarInfo),
    bar: Rect = .{},
    menu: Handle = null,
    window: Handle = null,
    focused: u32 = 0,
};

pub const DrawItem = extern struct {
    kind: u32,
    control: u32,
    item: u32,
    action: u32,
    state: u32,
    window: Handle,
    context: Handle,
    box: Rect,
    data: usize,
};

/// Sent by a control to its window.
pub const Notification = extern struct { from: Handle, id: usize, code: u32 };

/// Converts 0xRRGGBB to a system color.
pub fn colorOf(rgb: u32) u32 {
    return @byteSwap(rgb) >> 8;
}

pub const wm = struct {
    pub const set_text = 0x000c;
    pub const notify = 0x004e;
    pub const left_button_up = 0x0202;
    pub const set_focus = 0x0007;
    pub const user = 0x0400;
    pub const get_text_length = 0x000e;
    pub const frame_paint = 0x0085;
    pub const frame_activate = 0x0086;
    /// Undocumented: draw the menu bar, and an item of it.
    pub const menu_bar = 0x0091;
    pub const menu_bar_item = 0x0092;
    pub const color_edit = 0x0133;
    pub const color_list = 0x0134;
    pub const color_button = 0x0135;
    pub const color_dialog = 0x0136;
    pub const color_static = 0x0138;
    pub const destroy = 0x0002;
    pub const size = 0x0005;
    pub const paint = 0x000f;
    pub const close = 0x0010;
    pub const erase_background = 0x0014;
    pub const draw_item = 0x002b;
    pub const set_font = 0x0030;
    /// For an edit control: tab stops, in quarters of the mean letter width.
    pub const set_tab_stops = 0x00cb;
    pub const command = 0x0111;
    pub const timer = 0x0113;
    pub const key_down = 0x0100;
    pub const key_up = 0x0101;
    pub const char = 0x0102;
    pub const kill_focus = 0x0008;
    pub const mouse_move = 0x0200;
    pub const left_down = 0x0201;
    pub const left_up = 0x0202;
    pub const right_up = 0x0205;
    pub const wheel = 0x020a;
    pub const dpi_changed = 0x02e0;
};

/// Styles of dialog controls.
pub const control = struct {
    pub const visible_child = 0x5000_0000;
    pub const disabled = 0x0800_0000;
    pub const tab_stop = 0x0001_0000;
    /// Scrolls sideways with the text.
    pub const edit = tab_stop | 0x0080;
    /// Scrolls down too; Enter begins a line.
    pub const many_lines = 0x0020_0000 | 0x0004 | 0x0040 | 0x1000;
    pub const default_button = 0x0001;
    /// With `many_lines`: scrolls sideways instead of wrapping.
    pub const scroll_across = 0x0010_0000 | 0x0080;
    /// Read and copy only.
    pub const read_only = 0x0800;
    /// A drop-down list.
    pub const choice = tab_stop | 0x0020_0000 | 0x0003;
    /// The same, but any text can be typed.
    pub const typed_choice = tab_stop | 0x0020_0000 | 0x0040 | 0x0002;
    /// A list that reports the choice and may show partial lines.
    pub const list = 0x0020_0000 | 0x0100 | 0x0001;
    /// A list whose rows are drawn by its window; it still keeps their texts.
    pub const drawn_list = 0x0010 | 0x0040;
    /// Selects one of several.
    pub const radio = 0x0009;
    /// Begins a group for the arrow keys and the radio buttons.
    pub const group = 0x0002_0000;
    /// Text that reports clicks.
    pub const told = 0x0100;
    /// An icon instead of text.
    pub const icon = 0x0003;
    /// An extended style.
    pub const sunken = 0x0000_0200;
};

/// The message that gives a control its icon.
pub const set_icon = 0x0170;
/// The number of the program icon in `../phosphor.rc`.
pub const program_icon: *const anyopaque = @ptrFromInt(1);
/// For `LoadImageA`.
pub const image_icon = 1;

/// Messages to a radio button.
pub const get_mark = 0x00f0;
pub const set_mark = 0x00f1;

pub const list_box = struct {
    pub const add = 0x0180;
    pub const clear = 0x0184;
    pub const selected = 0x0188;
    pub const get_text = 0x0189;
    pub const get_text_length = 0x018a;
    pub const set_row_height = 0x01a0;
    /// The notification it sends.
    pub const chosen = 1;
};

pub const combo_box = struct {
    pub const add = 0x0143;
    pub const selected = 0x0147;
    pub const select = 0x014e;
};

/// A slider.
pub const track_bar = struct {
    pub const class = "msctls_trackbar32";
    /// Without tick marks.
    pub const style = control.tab_stop | 0x0010;
    pub const place = 0x0400;
    pub const set_place = 0x0405;
    pub const set_least = 0x0407;
    pub const set_most = 0x0408;
    pub const set_page = 0x0415;
};

/// Flags of `DrawItem.state`.
pub const item_selected = 0x0001;
pub const item_gray = 0x0002;
pub const item_hot = 0x0040;
pub const item_inactive = 0x0080;
pub const item_no_keys = 0x0100;
/// For `DrawTextW`: in the middle, one line.
pub const middle_line = 0x0004 | 0x0020 | 0x0800 | 0x8000;
pub const centered_line = 0x0001 | 0x0004 | 0x0020;
pub const hide_prefix = 0x0010_0000;
pub const by_position = 0x0400;
pub const menu_object = -3;
pub const get_high_contrast = 0x0042;
/// Flag of `HighContrast.flags`.
pub const high_contrast_on = 0x0001;
/// For `DwmSetWindowAttribute`.
pub const immersive_dark_mode = 20;
pub const root_window = 2;

/// System key codes. Letters and digits have their ASCII codes.
pub const key = struct {
    pub const backspace = 0x08;
    pub const tab = 0x09;
    pub const enter = 0x0d;
    pub const shift = 0x10;
    pub const control = 0x11;
    pub const alt = 0x12;
    pub const escape = 0x1b;
    pub const page_up = 0x21;
    pub const page_down = 0x22;
    pub const end = 0x23;
    pub const home = 0x24;
    pub const left = 0x25;
    pub const up = 0x26;
    pub const right = 0x27;
    pub const down = 0x28;
    pub const delete = 0x2e;
    pub const f11 = 0x7a;
    /// The punctuation keys, which differ between keyboards.
    pub const first_sign = 0xba;
    pub const last_sign = 0xe2;
};
/// The `wm.char` codes for Ctrl with A, C, V, and X.
pub const char_select_all = 0x01;
pub const char_copy = 0x03;
pub const char_paste = 0x16;
pub const char_cut = 0x18;
/// The `wm.wheel` value of one wheel step.
pub const wheel_notch = 120;
/// Dots per inch at 100 percent.
pub const usual_dpi = 96;

/// The buttons that Enter and Escape press in a dialog.
pub const id_ok = 1;
pub const id_cancel = 2;

/// For `CreateFontA`.
pub const font = struct {
    pub const normal = 400;
    pub const bold = 700;
    pub const any_charset = 1;
    pub const smooth = 5;
    pub const fixed_pitch = 1;
};

pub const popup = 0x8000_0000;
pub const shown = 0x1000_0000;
/// Extended style: the parent is not told of its events.
pub const quiet_child = 0x0000_0004;
pub const caption = 0x00c0_0000;
pub const system_menu = 0x0008_0000;
pub const clip_children = 0x0200_0000;
pub const menu_popup = 0x0010;
pub const show_normal = 1;
pub const show_restored = 9;
/// The system dialog color, as a brush.
pub const dialog_background: Handle = @ptrFromInt(16);
pub const apartment = 2;
pub const in_process = 1;
pub const overlapped_window = 0x00cf0000;
pub const use_default: i32 = @bitCast(@as(u32, 0x80000000));
pub const show_maximized = 3;
pub const user_data = -21;
pub const style_data = -16;
pub const maximized_style = 0x01000000;
pub const nearest_monitor = 2;
/// Frame changed, order kept, shown.
pub const apply_style = 0x0020 | 0x0004 | 0x0040;
pub const keep_size = 0x0001;
pub const keep_place = 0x0002;
pub const keep_order = 0x0004;
pub const keep_focus = 0x0010;
pub const peek_remove = 1;
pub const source_copy = 0x00cc0020;
pub const transparent = 1;
pub const text_clipped = 4;
pub const clipboard_text = 1;
/// Memory that the clipboard can take over.
pub const movable = 0x0002;
pub const arrow: ?*const anyopaque = @ptrFromInt(32512);
/// Per monitor, version 2.
pub const dpi_per_monitor: Handle = @ptrFromInt(@as(usize, @bitCast(@as(isize, -4))));

/// The control for long texts.
pub const rich_edit = struct {
    pub const message = struct {
        pub const line_count = 0x00ba;
        pub const line_index = 0x00bb;
        pub const first_line = 0x00ce;
        pub const char_from_point = 0x00d7;
        pub const scroll_to_caret = 0x00b7;
        pub const scroll_lines = 0x00b6;
        pub const select = 0x00b1;
        pub const line_of = wm.user + 54;
        pub const limit = wm.user + 53;
        pub const interface = wm.user + 60;
        pub const paste_special = wm.user + 64;
        pub const back_color = wm.user + 67;
        pub const select_range = wm.user + 55;
        pub const format = wm.user + 68;
        pub const event_mask = wm.user + 69;
        pub const get_text = wm.user + 94;
        pub const set_text = wm.user + 97;
    };

    /// Tells its window of changes and keys.
    pub const changes_and_keys = 0x0001 | 0x0001_0000;
    /// Tells its window of clicks on links.
    pub const links = 0x0400_0000;
    pub const changed = 0x0300;
    pub const key_pressed = 0x0700;
    pub const link_event = 0x070b;
    /// What a format applies to (the selection or all), and what it changes.
    pub const of_selection = 1;
    pub const of_all = 4;
    pub const link = 0x0020;
    pub const bold = 0x0001;
    pub const text_color = 0x4000_0000;
    pub const utf16 = 1200;
    pub const unicode_text = 13;
    pub const style = control.visible_child | 0x0020_0000 | 0x0004 | 0x0040 | 0x0100 | 0x1000;
    /// Scrolls sideways instead of wrapping.
    pub const across = 0x0010_0000 | 0x0080;
    pub const read_only = 0x0800;

    /// Function numbers in the interface tables of the control.
    pub const call = struct {
        pub const freeze = 18;
        pub const unfreeze = 19;
        pub const undo = 22;
        pub const range = 24;
        pub const font = 18;
        pub const set_range = 28;
        pub const text_color = 25;
        pub const underline = 59;
    };
    pub const suspend_undo = -9999995;
    pub const resume_undo = -9999994;
    pub const wave = 8;
    pub const document_id: [16]u8 = .{ 0xc0, 0x97, 0xc4, 0x8c, 0xdf, 0xa1, 0xce, 0x11, 0x80, 0x98, 0x00, 0xaa, 0x00, 0x47, 0xbe, 0x5d };
};

/// The dialog for choosing a folder or a file.
pub const file_dialog = struct {
    pub const class: [16]u8 = .{ 0x9c, 0x5a, 0x1c, 0xdc, 0x8a, 0xe8, 0xde, 0x4d, 0xa5, 0xa1, 0x60, 0xf8, 0x2a, 0x20, 0xae, 0xf7 };
    pub const id: [16]u8 = .{ 0x88, 0x72, 0x7c, 0xd5, 0xad, 0xd4, 0x68, 0x47, 0xbe, 0x02, 0x9d, 0x96, 0x95, 0x32, 0xd9, 0x60 };

    /// Function numbers in the tables of the dialog and of the chosen item.
    pub const call = struct {
        pub const show = 3;
        pub const set_options = 9;
        pub const set_title = 17;
        pub const result = 20;
        pub const name = 5;
    };
    /// Only folders, and only those of the file system.
    pub const folders_only = 0x0020 | 0x0040;
    pub const files_only = 0x0040 | 0x1000;
    pub const file_path: i32 = @bitCast(@as(u32, 0x8005_8000));
};

/// Numbers of the functions that begin the table of every object.
pub const object = struct {
    pub const query = 0;
    pub const release = 2;
};

/// Numbers of unnamed functions in uxtheme.dll, since Windows 10 1809.
pub const dark_theme = .{ .refreshColorPolicy = 104, .allowForWindow = 133, .setAppMode = 135, .flushMenuThemes = 136 };

pub extern "kernel32" fn GetModuleHandleA(name: ?[*:0]const u8) callconv(.winapi) Handle;
pub extern "kernel32" fn GetConsoleProcessList(list: [*]u32, count: u32) callconv(.winapi) u32;
pub extern "kernel32" fn FreeConsole() callconv(.winapi) i32;
pub extern "kernel32" fn GlobalLock(memory: Handle) callconv(.winapi) ?[*:0]u8;
pub extern "kernel32" fn GlobalAlloc(flags: u32, size: usize) callconv(.winapi) Handle;
pub extern "kernel32" fn GlobalFree(memory: Handle) callconv(.winapi) Handle;
pub extern "kernel32" fn GlobalUnlock(memory: Handle) callconv(.winapi) i32;

pub extern "kernel32" fn LoadLibraryA(name: [*:0]const u8) callconv(.winapi) Handle;
/// `name` is the address of a text, or a number.
pub extern "kernel32" fn GetProcAddress(library: Handle, name: usize) callconv(.winapi) ?*const anyopaque;

pub extern "user32" fn GetMenu(window: Handle) callconv(.winapi) Handle;
pub extern "user32" fn GetSubMenu(menu: Handle, at: i32) callconv(.winapi) Handle;
pub extern "user32" fn TrackPopupMenu(menu: Handle, flags: u32, x: i32, y: i32, reserved: i32, window: Handle, rect: ?*const Rect) callconv(.winapi) i32;
pub extern "user32" fn GetMenuBarInfo(window: Handle, object: i32, item: i32, info: *MenuBarInfo) callconv(.winapi) i32;
pub extern "user32" fn GetMenuStringW(menu: Handle, item: u32, text: [*]u16, room: i32, flags: u32) callconv(.winapi) i32;
pub extern "user32" fn GetWindowDC(window: Handle) callconv(.winapi) Handle;
pub extern "user32" fn GetAncestor(window: Handle, which: u32) callconv(.winapi) Handle;
pub extern "user32" fn GetClassNameW(window: Handle, name: [*]u16, room: i32) callconv(.winapi) i32;
pub extern "user32" fn GetKeyState(key: i32) callconv(.winapi) i16;
pub extern "user32" fn SetForegroundWindow(window: Handle) callconv(.winapi) i32;
pub extern "user32" fn MoveWindow(window: Handle, x: i32, y: i32, width: i32, height: i32, draw: i32) callconv(.winapi) i32;
pub extern "user32" fn FillRect(context: Handle, rect: *const Rect, brush: Handle) callconv(.winapi) i32;
pub extern "user32" fn DrawTextW(context: Handle, text: [*]const u16, length: i32, rect: *Rect, format: u32) callconv(.winapi) i32;
pub extern "user32" fn SystemParametersInfoW(action: u32, parameter: u32, info: ?*anyopaque, flags: u32) callconv(.winapi) i32;
pub extern "user32" fn SetProcessDpiAwarenessContext(context: Handle) callconv(.winapi) i32;
pub extern "user32" fn GetDpiForWindow(window: Handle) callconv(.winapi) u32;
pub extern "user32" fn RegisterClassExA(class: *const Class) callconv(.winapi) u16;
pub extern "user32" fn CreateWindowExA(extended: u32, class: [*:0]const u8, title: [*:0]const u8, style: u32, x: i32, y: i32, width: i32, height: i32, parent: Handle, menu: Handle, instance: Handle, parameter: ?*anyopaque) callconv(.winapi) Handle;
pub extern "user32" fn DestroyWindow(window: Handle) callconv(.winapi) i32;
pub extern "user32" fn ShowWindow(window: Handle, how: i32) callconv(.winapi) i32;
pub extern "user32" fn DefWindowProcA(window: Handle, id: u32, wparam: usize, lparam: isize) callconv(.winapi) isize;
pub extern "user32" fn SetWindowLongPtrA(window: Handle, index: i32, value: isize) callconv(.winapi) isize;
pub extern "user32" fn GetWindowLongPtrA(window: Handle, index: i32) callconv(.winapi) isize;
pub extern "user32" fn SetTimer(window: Handle, id: usize, milliseconds: u32, call: ?*const anyopaque) callconv(.winapi) usize;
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
pub extern "user32" fn ClientToScreen(window: Handle, point: *Point) callconv(.winapi) i32;
pub extern "user32" fn ScreenToClient(window: Handle, point: *Point) callconv(.winapi) i32;
pub extern "user32" fn SetCapture(window: Handle) callconv(.winapi) Handle;
pub extern "user32" fn ReleaseCapture() callconv(.winapi) i32;
pub extern "user32" fn LoadCursorA(instance: Handle, name: ?*const anyopaque) callconv(.winapi) Handle;
pub extern "user32" fn LoadIconA(instance: Handle, name: ?*const anyopaque) callconv(.winapi) Handle;
pub extern "user32" fn LoadImageA(instance: Handle, name: ?*const anyopaque, kind: u32, width: i32, height: i32, flags: u32) callconv(.winapi) Handle;
pub extern "user32" fn DestroyIcon(icon: Handle) callconv(.winapi) i32;
pub extern "user32" fn GetDC(window: Handle) callconv(.winapi) Handle;
pub extern "user32" fn ReleaseDC(window: Handle, context: Handle) callconv(.winapi) i32;
pub extern "user32" fn BeginPaint(window: Handle, paint: *Paint) callconv(.winapi) Handle;
pub extern "user32" fn EndPaint(window: Handle, paint: *const Paint) callconv(.winapi) i32;
pub extern "user32" fn OpenClipboard(window: Handle) callconv(.winapi) i32;
pub extern "user32" fn GetClipboardData(format: u32) callconv(.winapi) Handle;
pub extern "user32" fn CloseClipboard() callconv(.winapi) i32;
pub extern "user32" fn EmptyClipboard() callconv(.winapi) i32;
pub extern "user32" fn SetClipboardData(format: u32, memory: Handle) callconv(.winapi) Handle;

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

pub extern "shell32" fn ShellExecuteW(window: Handle, verb: [*:0]const u16, file: [*:0]const u16, arguments: ?[*:0]const u16, folder: ?[*:0]const u16, how: i32) callconv(.winapi) Handle;
pub extern "comctl32" fn InitCommonControls() callconv(.winapi) void;
pub extern "ole32" fn CoInitializeEx(reserved: Handle, kind: u32) callconv(.winapi) i32;
pub extern "ole32" fn CoUninitialize() callconv(.winapi) void;
pub extern "ole32" fn CoTaskMemFree(memory: Handle) callconv(.winapi) void;
pub extern "ole32" fn CoCreateInstance(class: *const [16]u8, outer: Handle, where: u32, id: *const [16]u8, made: *?*align(@alignOf(usize)) anyopaque) callconv(.winapi) i32;

pub extern "gdi32" fn CreateCompatibleDC(context: Handle) callconv(.winapi) Handle;
pub extern "gdi32" fn DeleteDC(context: Handle) callconv(.winapi) i32;
pub extern "gdi32" fn CreateDIBSection(context: Handle, info: *const BitmapInfo, usage: u32, bits: *?*anyopaque, section: Handle, offset: u32) callconv(.winapi) Handle;
pub extern "gdi32" fn SelectObject(context: Handle, object: Handle) callconv(.winapi) Handle;
pub extern "gdi32" fn DeleteObject(object: Handle) callconv(.winapi) i32;
pub extern "gdi32" fn CreateFontA(height: i32, width: i32, escapement: i32, orientation: i32, weight: i32, italic: u32, underline: u32, strike: u32, charset: u32, precision: u32, clip: u32, quality: u32, pitch: u32, face: [*:0]const u8) callconv(.winapi) Handle;
pub extern "gdi32" fn GetTextExtentPoint32A(context: Handle, text: [*]const u8, length: i32, size: *Point) callconv(.winapi) i32;
pub extern "gdi32" fn SetTextColor(context: Handle, color: u32) callconv(.winapi) u32;
pub extern "gdi32" fn SetBkColor(context: Handle, color: u32) callconv(.winapi) u32;
pub extern "gdi32" fn CreateSolidBrush(color: u32) callconv(.winapi) Handle;
pub extern "gdi32" fn SetBkMode(context: Handle, mode: i32) callconv(.winapi) i32;
pub extern "gdi32" fn ExtTextOutA(context: Handle, x: i32, y: i32, options: u32, rect: *const Rect, text: [*]const u8, length: u32, gaps: ?[*]const i32) callconv(.winapi) i32;
pub extern "gdi32" fn BitBlt(to: Handle, x: i32, y: i32, width: i32, height: i32, from: Handle, from_x: i32, from_y: i32, operation: u32) callconv(.winapi) i32;
pub extern "gdi32" fn GdiFlush() callconv(.winapi) i32;

pub extern "uxtheme" fn SetWindowTheme(window: Handle, name: ?[*:0]const u16, ids: ?[*:0]const u16) callconv(.winapi) i32;

pub extern "dwmapi" fn DwmSetWindowAttribute(window: Handle, attribute: u32, value: *const anyopaque, size: u32) callconv(.winapi) i32;
pub extern "dwmapi" fn DwmFlush() callconv(.winapi) i32;
