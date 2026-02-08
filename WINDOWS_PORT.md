# Ghostty Windows Port

This is a work-in-progress port of [Ghostty](https://github.com/ghostty-org/ghostty) to Windows. Ghostty is a fast, feature-rich, native terminal emulator originally developed for macOS (SwiftUI + Metal) and Linux (GTK4 + OpenGL).

## Architecture

The Windows port adds the following platform-specific layers while reusing Ghostty's cross-platform core:

### What's New

| Component | Location | Description |
|-----------|----------|-------------|
| **Win32 App Runtime** | `src/apprt/win32/` | Native Win32 application using `CreateWindowExW`, message pump, and Win32 APIs |
| **WGL OpenGL Context** | `src/apprt/win32/Surface.zig` | OpenGL 4.3 core profile via WGL (falls back to legacy context) |
| **DirectWrite Font Discovery** | `src/font/discovery_windows.zig` | Font enumeration using Windows DirectWrite API |
| **Windows Console Utils** | `src/os/windows_console.zig` | UTF-8 console setup, virtual terminal processing |
| **Windows OS Fixes** | Various `src/os/` files | Platform conditionals for `desktop.zig`, `homedir.zig`, `locale.zig` |

### What's Reused (Cross-Platform)

- **Terminal Emulation** (`src/terminal/`) - Full ANSI/VT100+ terminal emulator
- **OpenGL Renderer** (`src/renderer/OpenGL.zig`) - Cell-based OpenGL renderer
- **FreeType Font Rendering** (`src/font/face/freetype.zig`) - Glyph rasterization
- **HarfBuzz Text Shaping** (`src/font/shaper/harfbuzz.zig`) - Complex text layout
- **ConPTY Integration** (`src/pty.zig`) - Already had Windows pseudo-console support
- **Configuration** (`src/config/`) - TOML-based configuration system
- **Input Handling** (`src/input/`) - Keyboard/mouse binding system

## Build Configuration

When targeting Windows, the build system automatically selects:

| Setting | Value |
|---------|-------|
| `app-runtime` | `win32` |
| `renderer` | `opengl` |
| `font-backend` | `directwrite_freetype` |

### Building

```bash
# Cross-compile for Windows from any platform
zig build -Dtarget=x86_64-windows

# Or on Windows natively
zig build
```

### Required System Libraries (linked automatically)

- `user32.dll` - Window management
- `gdi32.dll` - Graphics device interface
- `opengl32.dll` - OpenGL
- `kernel32.dll` - Core Windows APIs
- `dwrite.dll` - DirectWrite font APIs

## Implementation Status

### Working
- [x] Win32 window creation and message loop
- [x] OpenGL context creation via WGL (4.3 core profile with fallback)
- [x] Build system integration (auto-detects Windows target)
- [x] Font backend selection (DirectWrite discovery + FreeType rendering)
- [x] ConPTY pseudo-terminal support (already existed)
- [x] Windows PTY/process spawning (already existed)
- [x] Home directory detection (HOMEDRIVE/HOMEPATH)
- [x] Tilde expansion on Windows paths
- [x] Console UTF-8 initialization
- [x] Desktop environment detection
- [x] Windows locale handling

### TODO (Future Work)
- [ ] Keyboard input forwarding (Win32 virtual key → terminal input)
- [ ] Mouse input forwarding (WM_MOUSEMOVE, WM_MOUSEWHEEL → terminal)
- [ ] Clipboard integration (OpenClipboard/SetClipboardData)
- [ ] DPI awareness and per-monitor scaling
- [ ] Multi-window and tab support
- [ ] Shell integration for PowerShell/cmd.exe
- [ ] Proper resource directory detection (next to .exe, AppData)
- [ ] Window decorations and system menu
- [ ] Installer/distribution packaging
- [ ] IPC mechanism (named pipes instead of D-Bus)
- [ ] System tray integration
- [ ] Windows notification support

## Key Design Decisions

1. **OpenGL over Direct3D**: Ghostty already has a mature OpenGL renderer. Using WGL to create an OpenGL context is the fastest path to a working Windows port. Direct3D 12 could be added as a separate renderer backend in the future.

2. **FreeType over DirectWrite rendering**: DirectWrite is used only for font discovery (finding font files on disk). FreeType handles the actual glyph rasterization, maintaining consistency with the Linux renderer.

3. **Win32 API over frameworks**: The port uses raw Win32 APIs rather than a framework like WinUI or wxWidgets. This matches Ghostty's philosophy of using native platform APIs and avoids additional dependencies.

4. **ConPTY for terminal I/O**: Windows 10 1809+ provides ConPTY (pseudo-console), which is the modern way to implement terminal emulators on Windows. The existing `pty.zig` already had ConPTY support.

## File Changes Summary

### New Files
- `src/apprt/win32.zig` - Win32 apprt module entry
- `src/apprt/win32/App.zig` - Win32 application runtime
- `src/apprt/win32/Surface.zig` - Win32 surface with WGL OpenGL
- `src/font/discovery_windows.zig` - DirectWrite font discovery
- `src/os/windows_console.zig` - Windows console utilities
- `WINDOWS_PORT.md` - This document

### Modified Files
- `src/apprt.zig` - Added `win32` runtime
- `src/apprt/runtime.zig` - Added `win32` enum variant with Windows default
- `src/font/backend.zig` - Added `directwrite_freetype` backend
- `src/font/face.zig` - Handle `directwrite_freetype` and `win32` runtime
- `src/font/shape.zig` - Handle `directwrite_freetype` shaper selection
- `src/font/discovery.zig` - Added DirectWrite discovery import
- `src/os/main.zig` - Added `windows_console` module
- `src/os/desktop.zig` - Fixed `unistd.h` include for Windows
- `src/os/homedir.zig` - Added `expandHomeWindows` function
- `src/os/locale.zig` - Added Windows locale initialization
- `src/build/SharedDeps.zig` - Added Win32 library linking
- `src/config/Config.zig` - Added `win32` cases (3 locations)
- `src/apprt/structs.zig` - Added `win32` cases (2 locations)
- `src/apprt/action.zig` - Added `win32` case
- `src/apprt/surface.zig` - Added `win32` case
- `src/datastruct/split_tree.zig` - Added `win32` case
- `src/input/Binding.zig` - Added `win32` case
- `src/terminal/mouse_shape.zig` - Added `win32` case
