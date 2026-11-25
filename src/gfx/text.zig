//! Glyph atlas filled on demand. The system's own text engine draws each glyph, CJK included (raster_mac.zig, raster_win.zig).
const std = @import("std");
const atlas_size = @import("renderer.zig").atlas_size;
const native = if (@import("builtin").os.tag == .windows) @import("raster_win.zig") else @import("raster_mac.zig");

/// A glyph's bitmap box in pixels around the pen, one clear pixel on every side; w = 0 is blank.
pub const Metrics = struct { advance: f32, left: f32 = 0, top: f32 = 0, w: u32 = 0, h: u32 = 0 };

pub const Glyph = struct { uv: [4]f32, w: f32, h: f32, left: f32, top: f32, advance: f32 };

const Key = struct { cp: u21, px: u16 };

pub const Font = struct {
    gpa: std.mem.Allocator,
    pixels: []u8,
    glyphs: std.AutoHashMap(Key, Glyph),
    faces: native.Faces,
    x: u32 = 1,
    y: u32 = 1,
    row: u32 = 0,
    dirty_lo: u32 = atlas_size,
    dirty_hi: u32 = 0,

    pub fn init(gpa: std.mem.Allocator) !Font {
        const px = try gpa.alloc(u8, atlas_size * atlas_size);
        @memset(px, 0);
        return .{ .gpa = gpa, .pixels = px, .glyphs = .init(gpa), .faces = .init(gpa) };
    }

    pub fn deinit(f: *Font) void {
        f.faces.deinit();
        f.glyphs.deinit();
        f.gpa.free(f.pixels);
    }

    pub fn glyph(f: *Font, cp: u21, px: u16) Glyph {
        const key: Key = .{ .cp = cp, .px = px };
        if (f.glyphs.get(key)) |g| return g;
        const g = f.rasterize(cp, px);
        f.glyphs.put(key, g) catch {};
        return g;
    }

    fn rasterize(f: *Font, cp: u21, px: u16) Glyph {
        const m = f.faces.measure(cp, px);
        var g: Glyph = .{ .uv = @splat(0), .w = 0, .h = 0, .left = 0, .top = 0, .advance = m.advance };
        if (m.w == 0) return g;
        const w = m.w;
        const h = m.h;
        if (f.x + w + 1 >= atlas_size) {
            f.x = 1;
            f.y += f.row + 1;
            f.row = 0;
        }
        if (f.y + h + 1 >= atlas_size) return g; // atlas full: draw nothing
        const tmp = f.gpa.alloc(u8, w * h) catch return g;
        defer f.gpa.free(tmp);
        @memset(tmp, 0);
        if (!f.faces.draw(cp, px, m, tmp)) return g;
        for (0..h) |yy| @memcpy(f.pixels[(f.y + yy) * atlas_size + f.x ..][0..w], tmp[yy * w ..][0..w]);
        f.dirty_lo = @min(f.dirty_lo, f.y);
        f.dirty_hi = @max(f.dirty_hi, f.y + h);
        const s: f32 = atlas_size;
        const fx: f32 = @floatFromInt(f.x);
        const fy: f32 = @floatFromInt(f.y);
        g.w = @floatFromInt(w);
        g.h = @floatFromInt(h);
        g.left = m.left;
        g.top = m.top;
        g.uv = .{ fx / s, fy / s, (fx + g.w) / s, (fy + g.h) / s };
        f.x += w + 1;
        f.row = @max(f.row, h);
        return g;
    }

    pub fn width(f: *Font, str: []const u8, px: u16) f32 {
        var w: f32 = 0;
        var it = (std.unicode.Utf8View.init(str) catch return 0).iterator();
        while (it.nextCodepoint()) |cp| w += f.glyph(cp, px).advance;
        return w;
    }
};
