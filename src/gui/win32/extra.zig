//! What the windows need beyond zigwin32: undocumented parts of Windows,
//! numbers that zigwin32 lacks, and combinations used in several places.
const std = @import("std");
const w = @import("win32").everything;
const font_files = @import("fonts.zig");

/// WM_UAHDRAWMENU and WM_UAHDRAWMENUITEM, undocumented: Windows asks a window
/// with a visual style to draw its menu bar, and one item of the bar.
pub const draw_menu_bar = 0x0091;
pub const draw_menu_bar_item = 0x0092;

/// Functions of uxtheme.dll without names, by their numbers there, since
/// Windows 10 1809. Undocumented.
pub const dark_theme = .{ .refreshColorPolicy = 104, .allowForWindow = 133, .setAppMode = 135, .flushMenuThemes = 136 };

/// TBM_GETPOS: the position of a slider. The first message of its class.
pub const slider_position = w.WM_USER;

/// What WM_CHAR brings for Ctrl with a letter: its number in the alphabet.
pub const char_select_all = 'A' - '@';
pub const char_copy = 'C' - '@';
pub const char_paste = 'V' - '@';
pub const char_cut = 'X' - '@';

/// The number of the program icon in `../phosphor.rc`, in place of a name.
pub const program_icon: [*:0]const u8 = @ptrFromInt(1);

/// The system dialog color, as a brush: a color number plus 1.
pub const dialog_background: w.HBRUSH = @ptrFromInt(@backingInt(w.COLOR_3DFACE) + 1);

/// Styles of controls, to be combined with `|`. The lower half of a window
/// style means something else for each class, so these are plain numbers.
pub const style = struct {
    pub const visible_child = bits(w.WS_CHILD) | bits(w.WS_VISIBLE);
    pub const disabled = bits(w.WS_DISABLED);
    pub const tab_stop = bits(w.WS_TABSTOP);
    /// Begins a group for the arrow keys and the radio buttons.
    pub const group = bits(w.WS_GROUP);
    /// Scrolls sideways with the text.
    pub const edit = tab_stop | w.ES_AUTOHSCROLL;
    /// Scrolls down too; Enter begins a line.
    pub const multiline = bits(w.WS_VSCROLL) | w.ES_MULTILINE | w.ES_AUTOVSCROLL | w.ES_WANTRETURN;
    /// With `multiline`: scrolls sideways instead of wrapping.
    pub const horizontal_scroll = bits(w.WS_HSCROLL) | w.ES_AUTOHSCROLL;
    /// Read and copy only.
    pub const read_only: u32 = w.ES_READONLY;
    /// Keeps showing what is selected without the keyboard focus.
    pub const keep_selection: u32 = w.ES_NOHIDESEL;
    pub const default_button: u32 = w.BS_DEFPUSHBUTTON;
    /// Selects one of several.
    pub const radio: u32 = w.BS_AUTORADIOBUTTON;
    /// Turned on and off by a click.
    pub const check: u32 = w.BS_AUTOCHECKBOX;
    /// A drop-down list.
    pub const choice = tab_stop | bits(w.WS_VSCROLL) | w.CBS_DROPDOWNLIST;
    /// The same, but any text can be typed.
    pub const editable_choice = tab_stop | bits(w.WS_VSCROLL) | w.CBS_AUTOHSCROLL | w.CBS_DROPDOWN;
    /// Text that reports clicks.
    pub const notify: u32 = @backingInt(w.SS_NOTIFY);
    /// An icon instead of text.
    pub const icon: u32 = @backingInt(w.SS_ICON);
    /// Without tick marks.
    pub const slider = tab_stop | w.TBS_NOTICKS;
};

fn bits(it: w.WINDOW_STYLE) u32 {
    return @bitCast(it);
}

/// A main window. Its children are left out when it is painted.
pub const main_window: w.WINDOW_STYLE = @bitCast(bits(w.WS_OVERLAPPEDWINDOW) | bits(w.WS_CLIPCHILDREN));

/// Converts 0xRRGGBB to a system color.
pub fn colorOf(rgb: u32) w.COLORREF {
    return .rgb(@truncate(rgb >> 16), @truncate(rgb >> 8), @truncate(rgb));
}

/// Whether `ShellExecuteW` succeeded; up to 32 its result is an error code.
pub fn shellExecuteSucceeded(result: ?w.HINSTANCE) bool {
    return @intFromPtr(result) > 32;
}

/// Makes a class of windows with the arrow and the program icon. False if
/// there is one already, or if the system refuses.
pub fn register(comptime Char: type, name: [*:0]const Char, procedure: w.WNDPROC, background: ?w.HBRUSH) bool {
    return registerStyled(Char, name, procedure, background, .{});
}

/// The same, with a class style, such as the one for double clicks.
pub fn registerStyled(comptime Char: type, name: [*:0]const Char, procedure: w.WNDPROC, background: ?w.HBRUSH, class_style: w.WNDCLASS_STYLES) bool {
    const instance = w.GetModuleHandleA(null);
    const Class = if (Char == u8) w.WNDCLASSEXA else w.WNDCLASSEXW;
    var class = std.mem.zeroes(Class);
    class.cbSize = @sizeOf(Class);
    class.style = class_style;
    class.lpfnWndProc = procedure;
    class.hInstance = instance;
    class.hIcon = w.LoadIconA(instance, program_icon);
    class.hCursor = w.LoadCursorW(null, @alignCast(w.IDC_ARROW));
    class.hbrBackground = background;
    class.lpszClassName = name;
    return (if (Char == u8) w.RegisterClassExA(&class) else w.RegisterClassExW(&class)) != 0;
}

/// A font for the text in dialogs and lists, `height` pixels tall.
pub fn newFont(height: i32, face: [*:0]const u8, weight: w.FONT_WEIGHT) ?w.HFONT {
    return createFont(height, face, weight, false);
}

/// In italic. A face without an italic file, as the monospace one, is
/// slanted by the system.
pub fn newItalicFont(height: i32, face: [*:0]const u8, weight: w.FONT_WEIGHT) ?w.HFONT {
    return createFont(height, face, weight, true);
}

fn createFont(height: i32, face: [*:0]const u8, weight: w.FONT_WEIGHT, italic: bool) ?w.HFONT {
    font_files.load();
    return w.CreateFontA(-height, 0, 0, 0, @intCast(@backingInt(weight)), @intFromBool(italic), 0, 0, @backingInt(w.DEFAULT_CHARSET), 0, 0, @backingInt(w.CLEARTYPE_QUALITY), 0, face);
}
