// The required comptime API for any apprt (Win32 implementation).
const internal_os = @import("../os/main.zig");

pub const App = @import("win32/App.zig");
pub const Surface = @import("win32/Surface.zig");

/// Resource directory detection for Windows.
/// Delegates to the shared OS-level detection which checks environment
/// variables and standard paths.
pub const resourcesDir = internal_os.resourcesDir;

test {
    @import("std").testing.refAllDecls(@This());
}
