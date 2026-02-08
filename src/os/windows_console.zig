/// Windows console management utilities.
///
/// On Windows, GUI applications (subsystem:windows) don't get a console
/// by default. This module provides utilities to attach to or allocate
/// a console for debug output, and to set up the console for proper
/// UTF-8 handling.
const std = @import("std");
const builtin = @import("builtin");

const w = std.os.windows;

const log = std.log.scoped(.windows_console);

/// The Windows console output code page for UTF-8.
const CP_UTF8: u32 = 65001;

/// Initialize the Windows console for proper Unicode support.
/// This should be called early in the application startup.
pub fn init() void {
    if (comptime builtin.os.tag != .windows) return;

    // Try to attach to the parent console (if launched from cmd/powershell)
    if (AttachConsole(ATTACH_PARENT_PROCESS) == 0) {
        // If that fails, allocate a new console for debug builds
        if (comptime builtin.mode == .Debug) {
            _ = AllocConsole();
        }
    }

    // Set console code pages to UTF-8
    _ = SetConsoleOutputCP(CP_UTF8);
    _ = SetConsoleCP(CP_UTF8);

    // Enable virtual terminal processing for ANSI escape sequences
    // on the console output. This allows us to use ANSI colors in
    // log output.
    enableVirtualTerminalProcessing();
}

fn enableVirtualTerminalProcessing() void {
    const STD_OUTPUT_HANDLE: u32 = @bitCast(@as(i32, -11));
    const ENABLE_VIRTUAL_TERMINAL_PROCESSING: u32 = 0x0004;

    const handle = GetStdHandle(STD_OUTPUT_HANDLE);
    if (handle == INVALID_HANDLE_VALUE) return;

    var mode: u32 = 0;
    if (GetConsoleMode(handle, &mode) == 0) return;

    mode |= ENABLE_VIRTUAL_TERMINAL_PROCESSING;
    _ = SetConsoleMode(handle, mode);
}

const ATTACH_PARENT_PROCESS: u32 = @bitCast(@as(i32, -1));
const INVALID_HANDLE_VALUE: w.HANDLE = @ptrFromInt(std.math.maxInt(usize));

extern "kernel32" fn AttachConsole(u32) callconv(w.WINAPI) w.BOOL;
extern "kernel32" fn AllocConsole() callconv(w.WINAPI) w.BOOL;
extern "kernel32" fn SetConsoleOutputCP(u32) callconv(w.WINAPI) w.BOOL;
extern "kernel32" fn SetConsoleCP(u32) callconv(w.WINAPI) w.BOOL;
extern "kernel32" fn GetStdHandle(u32) callconv(w.WINAPI) w.HANDLE;
extern "kernel32" fn GetConsoleMode(w.HANDLE, *u32) callconv(w.WINAPI) w.BOOL;
extern "kernel32" fn SetConsoleMode(w.HANDLE, u32) callconv(w.WINAPI) w.BOOL;
