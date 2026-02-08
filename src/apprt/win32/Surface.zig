/// Win32 Surface implementation.
///
/// A surface represents a single terminal view within the Win32 application.
/// It manages the OpenGL rendering context, terminal state, and input
/// handling for one terminal instance.
const Self = @This();

const std = @import("std");
const apprt = @import("../../apprt.zig");
const CoreSurface = @import("../../Surface.zig");
const ApprtApp = @import("App.zig");
const internal_os = @import("../../os/main.zig");

const w = std.os.windows;
const log = std.log.scoped(.win32_surface);

/// Reference to the Win32 App
app: *ApprtApp,

/// The HWND for this surface (may be a child window)
hwnd: ?w.HWND = null,

/// The OpenGL rendering context for this surface
hglrc: ?HGLRC = null,

/// The device context
hdc: ?w.HDC = null,

/// The core surface (terminal state)
core_surface: ?*CoreSurface = null,

/// Surface dimensions in pixels
width: u32 = 0,
height: u32 = 0,

/// Content scale (DPI scaling)
scale_x: f64 = 1.0,
scale_y: f64 = 1.0,

pub fn init(self: *Self, app: *ApprtApp) !void {
    self.* = .{
        .app = app,
    };

    // Initialize WGL context for OpenGL rendering
    try self.initOpenGL();
}

pub fn deinit(self: *Self) void {
    if (self.hglrc) |hglrc| {
        _ = wglMakeCurrent(null, null);
        _ = wglDeleteContext(hglrc);
        self.hglrc = null;
    }
}

pub fn core(self: *Self) *CoreSurface {
    return self.core_surface.?;
}

pub fn rtApp(self: *Self) *ApprtApp {
    return self.app;
}

pub fn close(self: *Self, process_active: bool) void {
    _ = process_active;
    self.deinit();
}

pub fn cgroup(self: *Self) ?[]const u8 {
    _ = self;
    return null; // cgroups are Linux-only
}

pub fn getTitle(self: *Self) ?[:0]const u8 {
    _ = self;
    return null; // TODO: Get window title
}

pub fn getContentScale(self: *const Self) !apprt.ContentScale {
    return .{
        .x = @floatCast(self.scale_x),
        .y = @floatCast(self.scale_y),
    };
}

pub fn getSize(self: *const Self) !apprt.SurfaceSize {
    return .{
        .width = self.width,
        .height = self.height,
    };
}

pub fn getCursorPos(self: *const Self) !apprt.CursorPos {
    _ = self;
    // TODO: Track cursor position from WM_MOUSEMOVE
    return .{
        .x = 0,
        .y = 0,
    };
}

pub fn supportsClipboard(
    self: *const Self,
    clipboard_type: apprt.Clipboard,
) bool {
    _ = self;
    return switch (clipboard_type) {
        .standard => true,
        // Windows doesn't have a separate selection/primary clipboard
        .selection, .primary => false,
    };
}

pub fn clipboardRequest(
    self: *Self,
    clipboard_type: apprt.Clipboard,
    state: apprt.ClipboardRequest,
) !bool {
    _ = self;
    _ = clipboard_type;
    _ = state;
    // TODO: Implement clipboard via Win32 API
    // OpenClipboard, GetClipboardData, CloseClipboard
    return false;
}

pub fn setClipboard(
    self: *Self,
    clipboard_type: apprt.Clipboard,
    contents: []const apprt.ClipboardContent,
    confirm: bool,
) !void {
    _ = self;
    _ = clipboard_type;
    _ = contents;
    _ = confirm;
    // TODO: Implement clipboard via Win32 API
    // OpenClipboard, EmptyClipboard, SetClipboardData, CloseClipboard
}

pub fn defaultTermioEnv(self: *Self) !std.process.EnvMap {
    _ = self;
    var env = std.process.EnvMap.init(std.heap.page_allocator);
    // Set basic environment variables for Windows terminal
    try env.put("TERM", "xterm-256color");
    try env.put("COLORTERM", "truecolor");
    return env;
}

pub fn redrawInspector(self: *Self) void {
    _ = self;
    // TODO: Implement inspector redraw
}

// ---------------------------------------------------------------
// OpenGL / WGL Initialization
// ---------------------------------------------------------------

fn initOpenGL(self: *Self) !void {
    const hwnd = self.app.hwnd orelse return error.NoWindow;
    const hdc = GetDC(hwnd) orelse return error.NoDeviceContext;
    self.hdc = hdc;

    // Set up pixel format for OpenGL
    var pfd = PIXELFORMATDESCRIPTOR{
        .nSize = @sizeOf(PIXELFORMATDESCRIPTOR),
        .nVersion = 1,
        .dwFlags = PFD_DRAW_TO_WINDOW | PFD_SUPPORT_OPENGL | PFD_DOUBLEBUFFER,
        .iPixelType = PFD_TYPE_RGBA,
        .cColorBits = 32,
        .cRedBits = 0,
        .cRedShift = 0,
        .cGreenBits = 0,
        .cGreenShift = 0,
        .cBlueBits = 0,
        .cBlueShift = 0,
        .cAlphaBits = 8,
        .cAlphaShift = 0,
        .cAccumBits = 0,
        .cAccumRedBits = 0,
        .cAccumGreenBits = 0,
        .cAccumBlueBits = 0,
        .cAccumAlphaBits = 0,
        .cDepthBits = 24,
        .cStencilBits = 8,
        .cAuxBuffers = 0,
        .iLayerType = PFD_MAIN_PLANE,
        .bReserved = 0,
        .dwLayerMask = 0,
        .dwVisibleMask = 0,
        .dwDamageMask = 0,
    };

    const pixel_format = ChoosePixelFormat(hdc, &pfd);
    if (pixel_format == 0) {
        log.err("failed to choose pixel format", .{});
        return error.PixelFormatFailed;
    }

    if (SetPixelFormat(hdc, pixel_format, &pfd) == 0) {
        log.err("failed to set pixel format", .{});
        return error.PixelFormatFailed;
    }

    // Create the initial OpenGL context (legacy, to bootstrap WGL extensions)
    const hglrc = wglCreateContext(hdc) orelse {
        log.err("failed to create WGL context", .{});
        return error.WGLContextFailed;
    };

    if (wglMakeCurrent(hdc, hglrc) == 0) {
        log.err("failed to make WGL context current", .{});
        _ = wglDeleteContext(hglrc);
        return error.WGLContextFailed;
    }

    // Try to create an OpenGL 4.3+ core profile context via WGL_ARB_create_context
    const wglCreateContextAttribsARB = getWglCreateContextAttribsARB();
    if (wglCreateContextAttribsARB) |createCtx| {
        const attribs = [_]i32{
            WGL_CONTEXT_MAJOR_VERSION_ARB, 4,
            WGL_CONTEXT_MINOR_VERSION_ARB, 3,
            WGL_CONTEXT_PROFILE_MASK_ARB,  WGL_CONTEXT_CORE_PROFILE_BIT_ARB,
            0, // terminator
        };

        const modern_hglrc = createCtx(hdc, null, &attribs);
        if (modern_hglrc) |ctx| {
            _ = wglMakeCurrent(null, null);
            _ = wglDeleteContext(hglrc);
            if (wglMakeCurrent(hdc, ctx) != 0) {
                self.hglrc = ctx;
                log.info("created OpenGL 4.3 core profile context", .{});
                return;
            }
            _ = wglDeleteContext(ctx);
        }
    }

    // Fall back to the legacy context
    self.hglrc = hglrc;
    log.info("using legacy OpenGL context (4.3 core profile unavailable)", .{});
}

fn getWglCreateContextAttribsARB() ?WglCreateContextAttribsARBFn {
    const proc = wglGetProcAddress("wglCreateContextAttribsARB");
    if (proc) |p| {
        return @ptrCast(p);
    }
    return null;
}

pub fn swapBuffers(self: *Self) void {
    if (self.hdc) |hdc| {
        _ = SwapBuffers(hdc);
    }
}

pub fn makeContextCurrent(self: *Self) bool {
    if (self.hdc) |hdc| {
        if (self.hglrc) |hglrc| {
            return wglMakeCurrent(hdc, hglrc) != 0;
        }
    }
    return false;
}

// ---------------------------------------------------------------
// Win32 / WGL API Declarations
// ---------------------------------------------------------------

const HGLRC = *anyopaque;

const WGL_CONTEXT_MAJOR_VERSION_ARB = 0x2091;
const WGL_CONTEXT_MINOR_VERSION_ARB = 0x2092;
const WGL_CONTEXT_PROFILE_MASK_ARB = 0x9126;
const WGL_CONTEXT_CORE_PROFILE_BIT_ARB = 0x00000001;

const PFD_DRAW_TO_WINDOW = 0x00000004;
const PFD_SUPPORT_OPENGL = 0x00000020;
const PFD_DOUBLEBUFFER = 0x00000001;
const PFD_TYPE_RGBA = 0;
const PFD_MAIN_PLANE = 0;

const WglCreateContextAttribsARBFn = *const fn (
    ?w.HDC,
    ?HGLRC,
    [*]const i32,
) callconv(w.WINAPI) ?HGLRC;

const PIXELFORMATDESCRIPTOR = extern struct {
    nSize: u16,
    nVersion: u16,
    dwFlags: u32,
    iPixelType: u8,
    cColorBits: u8,
    cRedBits: u8,
    cRedShift: u8,
    cGreenBits: u8,
    cGreenShift: u8,
    cBlueBits: u8,
    cBlueShift: u8,
    cAlphaBits: u8,
    cAlphaShift: u8,
    cAccumBits: u8,
    cAccumRedBits: u8,
    cAccumGreenBits: u8,
    cAccumBlueBits: u8,
    cAccumAlphaBits: u8,
    cDepthBits: u8,
    cStencilBits: u8,
    cAuxBuffers: u8,
    iLayerType: u8,
    bReserved: u8,
    dwLayerMask: u32,
    dwVisibleMask: u32,
    dwDamageMask: u32,
};

extern "user32" fn GetDC(w.HWND) callconv(w.WINAPI) ?w.HDC;
extern "gdi32" fn ChoosePixelFormat(w.HDC, *const PIXELFORMATDESCRIPTOR) callconv(w.WINAPI) i32;
extern "gdi32" fn SetPixelFormat(w.HDC, i32, *const PIXELFORMATDESCRIPTOR) callconv(w.WINAPI) w.BOOL;
extern "gdi32" fn SwapBuffers(w.HDC) callconv(w.WINAPI) w.BOOL;
extern "opengl32" fn wglCreateContext(w.HDC) callconv(w.WINAPI) ?HGLRC;
extern "opengl32" fn wglDeleteContext(HGLRC) callconv(w.WINAPI) w.BOOL;
extern "opengl32" fn wglMakeCurrent(?w.HDC, ?HGLRC) callconv(w.WINAPI) w.BOOL;
extern "opengl32" fn wglGetProcAddress([*:0]const u8) callconv(w.WINAPI) ?*anyopaque;
