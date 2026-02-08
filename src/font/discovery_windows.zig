/// Font discovery on Windows using the DirectWrite API.
///
/// DirectWrite provides the canonical way to enumerate and discover fonts
/// on Windows. This module implements the font discovery interface used by
/// Ghostty's font system, allowing automatic font lookup by family name,
/// style, weight, and other properties.
///
/// For rendering, we still use FreeType (cross-platform). DirectWrite is
/// only used here for font discovery / enumeration / file path resolution.
const DirectWrite = @This();

const std = @import("std");
const Allocator = std.mem.Allocator;
const opentype = @import("opentype.zig");
const Collection = @import("main.zig").Collection;
const DeferredFace = @import("main.zig").DeferredFace;
const Variation = @import("main.zig").face.Variation;
const Descriptor = @import("discovery.zig").Descriptor;

const w = std.os.windows;

const log = std.log.scoped(.font_discover_dwrite);

/// GUID for IDWriteFactory
const IID_IDWriteFactory = GUID{
    .Data1 = 0xb859ee5a,
    .Data2 = 0xd838,
    .Data3 = 0x4b5b,
    .Data4 = .{ 0xa2, 0xe8, 0x1a, 0xdc, 0x7d, 0x93, 0xdb, 0x48 },
};

/// GUID for IDWriteFontFileLoader
const DWRITE_FACTORY_TYPE_SHARED: u32 = 0;

/// The DirectWrite factory instance
factory: ?*anyopaque = null,

pub fn init(self: *DirectWrite) void {
    // Create the DirectWrite factory
    const hr = DWriteCreateFactory(
        DWRITE_FACTORY_TYPE_SHARED,
        &IID_IDWriteFactory,
        &self.factory,
    );

    if (hr < 0) {
        log.warn("failed to create DirectWrite factory, hr=0x{x}", .{@as(u32, @bitCast(hr))});
        self.factory = null;
    }
}

pub fn deinit(self: *DirectWrite) void {
    // Release COM objects
    if (self.factory) |factory| {
        const vtable = @as(*const IUnknownVtbl, @ptrCast(@alignCast(factory)));
        _ = vtable.Release(factory);
        self.factory = null;
    }
}

/// Discover fonts matching the given descriptor.
///
/// This uses the Windows font collection to find matching fonts.
/// For the initial port, this provides a simplified lookup that resolves
/// the font family name to a file path, which FreeType can then load.
pub fn discover(
    self: *const DirectWrite,
    alloc: Allocator,
    desc: Descriptor,
) !?[]const u8 {
    _ = self;

    // For now, use a simplified approach: look up fonts from known Windows
    // font directories. A full implementation would use DirectWrite's
    // IDWriteFontCollection to enumerate and match fonts.
    const family = desc.family orelse return null;

    // Try common Windows font paths
    const font_dirs = [_][]const u8{
        "C:\\Windows\\Fonts",
    };

    // Map common family names to filenames
    const mapping = getCommonFontMapping(family);
    if (mapping) |filename| {
        for (font_dirs) |dir| {
            const path = try std.fmt.allocPrint(alloc, "{s}\\{s}", .{ dir, filename });
            // Check if file exists
            const file = std.fs.openFileAbsolute(path, .{}) catch {
                alloc.free(path);
                continue;
            };
            file.close();
            return path;
        }
    }

    return null;
}

/// Map common font family names to their Windows filenames.
fn getCommonFontMapping(family: [:0]const u8) ?[]const u8 {
    const mappings = .{
        .{ "Consolas", "consola.ttf" },
        .{ "Courier New", "cour.ttf" },
        .{ "Cascadia Code", "CascadiaCode.ttf" },
        .{ "Cascadia Mono", "CascadiaMono.ttf" },
        .{ "Segoe UI", "segoeui.ttf" },
        .{ "Arial", "arial.ttf" },
        .{ "Times New Roman", "times.ttf" },
        .{ "Lucida Console", "lucon.ttf" },
        .{ "JetBrains Mono", "JetBrainsMono-Regular.ttf" },
        .{ "Fira Code", "FiraCode-Regular.ttf" },
    };

    inline for (mappings) |entry| {
        if (std.ascii.eqlIgnoreCase(std.mem.sliceTo(family, 0), entry[0])) {
            return entry[1];
        }
    }
    return null;
}

// ---------------------------------------------------------------
// COM / DirectWrite Type Declarations
// ---------------------------------------------------------------

const GUID = extern struct {
    Data1: u32,
    Data2: u16,
    Data3: u16,
    Data4: [8]u8,
};

const IUnknownVtbl = extern struct {
    QueryInterface: *const fn (*anyopaque, *const GUID, *?*anyopaque) callconv(w.WINAPI) i32,
    AddRef: *const fn (*anyopaque) callconv(w.WINAPI) u32,
    Release: *const fn (*anyopaque) callconv(w.WINAPI) u32,
};

extern "dwrite" fn DWriteCreateFactory(
    factoryType: u32,
    iid: *const GUID,
    factory: *?*anyopaque,
) callconv(w.WINAPI) i32;
