/// Win32 Application Runtime for Ghostty on Windows.
///
/// This implements the apprt interface using the Win32 API directly,
/// providing a native Windows experience. It creates a Win32 window with
/// an OpenGL rendering context (via WGL) and manages the application
/// lifecycle including the message pump.
const App = @This();

const std = @import("std");
const builtin = @import("builtin");
const Allocator = std.mem.Allocator;
const apprt = @import("../../apprt.zig");
const configpkg = @import("../../config.zig");
const Config = configpkg.Config;
const CoreApp = @import("../../App.zig");
const Surface = @import("Surface.zig");
const internal_os = @import("../../os/main.zig");

const log = std.log.scoped(.win32);

const win32 = @import("../../os/windows.zig");
const w = std.os.windows;

// Win32 constants
const WS_OVERLAPPEDWINDOW = 0x00CF0000;
const WS_VISIBLE = 0x10000000;
const WS_CLIPCHILDREN = 0x02000000;
const WS_CLIPSIBLINGS = 0x04000000;
const CW_USEDEFAULT: i32 = @bitCast(@as(u32, 0x80000000));

const WM_DESTROY = 0x0002;
const WM_SIZE = 0x0005;
const WM_CLOSE = 0x0010;
const WM_QUIT = 0x0012;
const WM_PAINT = 0x000F;
const WM_KEYDOWN = 0x0100;
const WM_KEYUP = 0x0101;
const WM_CHAR = 0x0102;
const WM_MOUSEMOVE = 0x0200;
const WM_LBUTTONDOWN = 0x0201;
const WM_LBUTTONUP = 0x0202;
const WM_RBUTTONDOWN = 0x0204;
const WM_RBUTTONUP = 0x0205;
const WM_MOUSEWHEEL = 0x020A;
const WM_TIMER = 0x0113;
const WM_USER = 0x0400;

// Custom messages
const WM_APP_WAKEUP = WM_USER + 1;

const CS_HREDRAW = 0x0002;
const CS_VREDRAW = 0x0001;
const CS_OWNDC = 0x0020;

const IDC_ARROW = @as([*:0]const u16, @ptrFromInt(32512));

/// OpenGL context wrapper for Win32 will handle drawing from app thread.
/// GTK has this same requirement for its GLArea.
pub const must_draw_from_app_thread = true;

/// The Win32 application class name
const CLASS_NAME = std.unicode.utf8ToUtf16LeStringLiteral("GhosttyWindowClass");

/// Core app reference
core_app: *CoreApp,

/// The HWND for the main window
hwnd: ?w.HWND = null,

/// The HDC (device context)
hdc: ?w.HDC = null,

/// Running flag
running: bool = false,

/// The surface, if any
surface: ?*Surface = null,

pub fn init(
    self: *App,
    core_app: *CoreApp,
    opts: struct {},
) !void {
    _ = opts;

    self.* = .{
        .core_app = core_app,
    };

    // Register the window class
    try self.registerWindowClass();

    // Create the main window
    try self.createWindow();

    log.info("Win32 app runtime initialized", .{});
}

pub fn run(self: *App) !void {
    self.running = true;

    // Create initial surface/terminal
    // In a full implementation, this would create a Surface that
    // manages the terminal+renderer pair.

    log.info("entering Win32 message loop", .{});

    // Win32 message loop
    while (self.running) {
        var msg: MSG = undefined;
        const result = GetMessageW(&msg, null, 0, 0);

        if (result == 0) {
            // WM_QUIT received
            break;
        }

        if (result == -1) {
            // Error
            log.err("GetMessage failed", .{});
            break;
        }

        _ = TranslateMessage(&msg);
        _ = DispatchMessageW(&msg);
    }

    log.info("Win32 message loop exited", .{});
}

pub fn terminate(self: *App) void {
    self.running = false;

    if (self.hwnd) |hwnd| {
        _ = DestroyWindow(hwnd);
        self.hwnd = null;
    }

    _ = UnregisterClassW(CLASS_NAME, GetModuleHandleW(null));
}

/// Called by CoreApp to wake up the event loop.
pub fn wakeup(self: *App) void {
    if (self.hwnd) |hwnd| {
        _ = PostMessageW(hwnd, WM_APP_WAKEUP, 0, 0);
    }
}

pub fn performAction(
    self: *App,
    target: apprt.Target,
    comptime action: apprt.Action.Key,
    value: apprt.Action.Value(action),
) !bool {
    _ = self;
    _ = target;
    _ = value;
    // TODO: Implement action handling for Win32
    return false;
}

pub fn performIpc(
    alloc: Allocator,
    target: apprt.ipc.Target,
    comptime action: apprt.ipc.Action.Key,
    value: apprt.ipc.Action.Value(action),
) !bool {
    _ = alloc;
    _ = target;
    _ = value;
    // TODO: Implement IPC for Win32 (e.g., via named pipes)
    return false;
}

pub fn redrawInspector(_: *App, surface: *Surface) void {
    _ = surface;
    // TODO: Implement inspector redraw for Win32
}

pub fn startQuitTimer(self: *App) void {
    // Set a timer that checks if we should quit
    if (self.hwnd) |hwnd| {
        _ = SetTimer(hwnd, 1, 10000, null); // 10 second timer
    }
}

// ---------------------------------------------------------------
// Private Implementation
// ---------------------------------------------------------------

fn registerWindowClass(self: *App) !void {
    _ = self;

    const wc = WNDCLASSEXW{
        .cbSize = @sizeOf(WNDCLASSEXW),
        .style = CS_HREDRAW | CS_VREDRAW | CS_OWNDC,
        .lpfnWndProc = windowProc,
        .cbClsExtra = 0,
        .cbWndExtra = 0,
        .hInstance = GetModuleHandleW(null),
        .hIcon = null,
        .hCursor = LoadCursorW(null, IDC_ARROW),
        .hbrBackground = null,
        .lpszMenuName = null,
        .lpszClassName = CLASS_NAME,
        .hIconSm = null,
    };

    if (RegisterClassExW(&wc) == 0) {
        log.err("failed to register window class", .{});
        return error.WindowClassRegistrationFailed;
    }
}

fn createWindow(self: *App) !void {
    const title = std.unicode.utf8ToUtf16LeStringLiteral("Ghostty");

    self.hwnd = CreateWindowExW(
        0, // dwExStyle
        CLASS_NAME,
        title,
        WS_OVERLAPPEDWINDOW | WS_CLIPCHILDREN | WS_CLIPSIBLINGS,
        CW_USEDEFAULT,
        CW_USEDEFAULT,
        1280,
        800,
        null,
        null,
        GetModuleHandleW(null),
        @ptrCast(self),
    );

    if (self.hwnd == null) {
        log.err("failed to create window", .{});
        return error.WindowCreationFailed;
    }

    _ = ShowWindow(self.hwnd.?, SW_SHOW);
    _ = UpdateWindow(self.hwnd.?);
}

fn windowProc(
    hwnd: w.HWND,
    msg: u32,
    wparam: w.WPARAM,
    lparam: w.LPARAM,
) callconv(w.WINAPI) w.LRESULT {
    switch (msg) {
        WM_CLOSE => {
            _ = DestroyWindow(hwnd);
            return 0;
        },
        WM_DESTROY => {
            PostQuitMessage(0);
            return 0;
        },
        WM_SIZE => {
            // Handle resize - notify the renderer
            // const width: u16 = @truncate(@as(u32, @bitCast(@as(i32, @truncate(lparam)))));
            // const height: u16 = @truncate(@as(u32, @bitCast(@as(i32, @truncate(lparam >> 16)))));
            _ = lparam;
            return 0;
        },
        WM_PAINT => {
            var ps: PAINTSTRUCT = undefined;
            const hdc = BeginPaint(hwnd, &ps);
            // The actual rendering is done by the OpenGL renderer thread.
            // This just validates the region.
            _ = hdc;
            _ = EndPaint(hwnd, &ps);
            return 0;
        },
        WM_KEYDOWN, WM_KEYUP => {
            // TODO: Forward keyboard events to the terminal
            _ = wparam;
            return 0;
        },
        WM_CHAR => {
            // TODO: Forward character input to the terminal
            _ = wparam;
            return 0;
        },
        WM_MOUSEMOVE => {
            // TODO: Forward mouse movement to the terminal
            return 0;
        },
        WM_LBUTTONDOWN, WM_LBUTTONUP, WM_RBUTTONDOWN, WM_RBUTTONUP => {
            // TODO: Forward mouse button events to the terminal
            return 0;
        },
        WM_MOUSEWHEEL => {
            // TODO: Forward mouse wheel events to the terminal
            return 0;
        },
        WM_APP_WAKEUP => {
            // Wakeup from the core app - process any pending mailbox messages
            return 0;
        },
        WM_TIMER => {
            // Quit timer expired
            return 0;
        },
        else => {},
    }

    return DefWindowProcW(hwnd, msg, wparam, lparam);
}

// ---------------------------------------------------------------
// Win32 API declarations
// ---------------------------------------------------------------

const WNDCLASSEXW = extern struct {
    cbSize: u32,
    style: u32,
    lpfnWndProc: *const fn (w.HWND, u32, w.WPARAM, w.LPARAM) callconv(w.WINAPI) w.LRESULT,
    cbClsExtra: i32,
    cbWndExtra: i32,
    hInstance: ?w.HINSTANCE,
    hIcon: ?w.HICON,
    hCursor: ?w.HCURSOR,
    hbrBackground: ?w.HBRUSH,
    lpszMenuName: ?[*:0]const u16,
    lpszClassName: [*:0]const u16,
    hIconSm: ?w.HICON,
};

const PAINTSTRUCT = extern struct {
    hdc: w.HDC,
    fErase: w.BOOL,
    rcPaint: w.RECT,
    fRestore: w.BOOL,
    fIncUpdate: w.BOOL,
    rgbReserved: [32]u8,
};

const MSG = extern struct {
    hwnd: ?w.HWND,
    message: u32,
    wParam: w.WPARAM,
    lParam: w.LPARAM,
    time: u32,
    pt: w.POINT,
};

const SW_SHOW = 5;

extern "user32" fn RegisterClassExW(*const WNDCLASSEXW) callconv(w.WINAPI) u16;
extern "user32" fn UnregisterClassW([*:0]const u16, ?w.HINSTANCE) callconv(w.WINAPI) w.BOOL;
extern "user32" fn CreateWindowExW(
    u32,
    [*:0]const u16,
    [*:0]const u16,
    u32,
    i32,
    i32,
    i32,
    i32,
    ?w.HWND,
    ?w.HMENU,
    ?w.HINSTANCE,
    ?w.LPVOID,
) callconv(w.WINAPI) ?w.HWND;
extern "user32" fn DestroyWindow(w.HWND) callconv(w.WINAPI) w.BOOL;
extern "user32" fn ShowWindow(w.HWND, i32) callconv(w.WINAPI) w.BOOL;
extern "user32" fn UpdateWindow(w.HWND) callconv(w.WINAPI) w.BOOL;
extern "user32" fn GetMessageW(*MSG, ?w.HWND, u32, u32) callconv(w.WINAPI) i32;
extern "user32" fn TranslateMessage(*const MSG) callconv(w.WINAPI) w.BOOL;
extern "user32" fn DispatchMessageW(*const MSG) callconv(w.WINAPI) w.LRESULT;
extern "user32" fn DefWindowProcW(w.HWND, u32, w.WPARAM, w.LPARAM) callconv(w.WINAPI) w.LRESULT;
extern "user32" fn PostMessageW(w.HWND, u32, w.WPARAM, w.LPARAM) callconv(w.WINAPI) w.BOOL;
extern "user32" fn PostQuitMessage(i32) callconv(w.WINAPI) void;
extern "user32" fn BeginPaint(w.HWND, *PAINTSTRUCT) callconv(w.WINAPI) w.HDC;
extern "user32" fn EndPaint(w.HWND, *const PAINTSTRUCT) callconv(w.WINAPI) w.BOOL;
extern "user32" fn LoadCursorW(?w.HINSTANCE, [*:0]const u16) callconv(w.WINAPI) ?w.HCURSOR;
extern "user32" fn SetTimer(w.HWND, usize, u32, ?*anyopaque) callconv(w.WINAPI) usize;
extern "kernel32" fn GetModuleHandleW(?[*:0]const u16) callconv(w.WINAPI) ?w.HINSTANCE;
