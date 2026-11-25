//! GDI glyphs (Windows): the first of `families` that has the character.
const std = @import("std");
const Metrics = @import("text.zig").Metrics;

const Handle = ?*anyopaque;
const GlyphBox = extern struct { w: u32 = 0, h: u32 = 0, x: i32 = 0, y: i32 = 0, adv_x: i16 = 0, adv_y: i16 = 0 };
const Fixed = extern struct { fract: u16 = 0, value: i16 = 0 };
const Mat = extern struct { xx: Fixed = .{ .value = 1 }, xy: Fixed = .{}, yx: Fixed = .{}, yy: Fixed = .{ .value = 1 } };
extern "gdi32" fn CreateCompatibleDC(Handle) callconv(.winapi) Handle;
extern "gdi32" fn DeleteDC(Handle) callconv(.winapi) i32;
extern "gdi32" fn DeleteObject(Handle) callconv(.winapi) i32;
extern "gdi32" fn SelectObject(Handle, Handle) callconv(.winapi) Handle;
extern "gdi32" fn CreateFontW(i32, i32, i32, i32, i32, u32, u32, u32, u32, u32, u32, u32, u32, [*:0]const u16) callconv(.winapi) Handle;
extern "gdi32" fn GetGlyphIndicesW(Handle, [*]const u16, i32, [*]u16, u32) callconv(.winapi) u32;
extern "gdi32" fn GetGlyphOutlineW(Handle, u32, u32, *GlyphBox, u32, ?[*]u8, *const Mat) callconv(.winapi) u32;

const W = std.unicode.utf8ToUtf16LeStringLiteral;
const families = [_][*:0]const u16{ W("Microsoft YaHei UI"), W("SimSun"), W("Segoe UI Symbol"), W("Segoe UI") };
const none = std.math.maxInt(u32);
const gray: u32 = 6 | 0x100; // 65 levels, unhinted

pub const Faces = struct {
    dc: Handle,
    gpa: std.mem.Allocator,
    fonts: std.AutoHashMap(u16, [families.len]Handle),

    pub fn init(gpa: std.mem.Allocator) Faces {
        return .{ .dc = CreateCompatibleDC(null), .gpa = gpa, .fonts = .init(gpa) };
    }
    pub fn deinit(f: *Faces) void {
        _ = DeleteDC(f.dc);
        var it = f.fonts.valueIterator();
        while (it.next()) |set| for (set) |h| {
            _ = DeleteObject(h);
        };
        f.fonts.deinit();
    }

    /// Selects a font that has the character.
    fn select(f: *Faces, cp: u16, px: u16) void {
        const set = f.fonts.get(px) orelse make: {
            var s: [families.len]Handle = undefined;
            for (families, &s) |name, *h| h.* = CreateFontW(-@as(i32, px), 0, 0, 0, 500, 0, 0, 0, 1, 0, 0, 4, 0, name);
            f.fonts.put(px, s) catch {};
            break :make s;
        };
        for (set) |h| {
            _ = SelectObject(f.dc, h);
            var id: [1]u16 = .{0xffff};
            if (GetGlyphIndicesW(f.dc, &.{cp}, 1, &id, 1) != none and id[0] != 0xffff) return;
        }
        _ = SelectObject(f.dc, set[0]);
    }

    pub fn measure(f: *Faces, cp: u21, px: u16) Metrics {
        if (cp > 0xffff) return .{ .advance = 0 };
        f.select(@intCast(cp), px);
        var b: GlyphBox = .{};
        const n = GetGlyphOutlineW(f.dc, cp, gray, &b, 0, null, &.{});
        if (n == none) return .{ .advance = 0 };
        const adv: f32 = @floatFromInt(b.adv_x);
        if (n == 0) return .{ .advance = adv }; // blank
        return .{ .advance = adv, .left = @floatFromInt(b.x - 1), .top = @floatFromInt(b.y + 1), .w = b.w + 2, .h = b.h + 2 };
    }

    /// Coverage, one byte a pixel, top row first.
    pub fn draw(f: *Faces, cp: u21, px: u16, m: Metrics, out: []u8) bool {
        f.select(@intCast(cp), px);
        var b: GlyphBox = .{};
        const n = GetGlyphOutlineW(f.dc, cp, gray, &b, 0, null, &.{});
        if (n == none or n == 0) return false;
        const buf = f.gpa.alloc(u8, n) catch return false;
        defer f.gpa.free(buf);
        if (GetGlyphOutlineW(f.dc, cp, gray, &b, n, buf.ptr, &.{}) == none) return false;
        const pitch = std.mem.alignForward(usize, b.w, 4);
        for (0..b.h) |y| for (0..b.w) |x| {
            out[(y + 1) * m.w + x + 1] = @intCast(@as(u32, buf[y * pitch + x]) * 255 / 64);
        };
        return true;
    }
};
