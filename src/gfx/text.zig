//! Glyph atlas filled on demand through CoreText (macOS). Supports CJK via font fallback.
//! Porting to another OS only means replacing `rasterize`.
const std = @import("std");
const atlas_size = @import("renderer.zig").atlas_size;

const CFTypeRef = ?*anyopaque;
const CGSize = extern struct { w: f64, h: f64 };
const CGPoint = extern struct { x: f64, y: f64 };
const CGRect = extern struct { origin: CGPoint, size: CGSize };
const CFRange = extern struct { loc: c_long, len: c_long };

extern "c" fn CFRelease(CFTypeRef) void;
extern "c" fn CFStringCreateWithCharacters(CFTypeRef, [*]const u16, c_long) CFTypeRef;
extern "c" fn CFStringCreateWithCString(CFTypeRef, [*:0]const u8, u32) CFTypeRef;
extern "c" fn CTFontCreateWithName(CFTypeRef, f64, ?*const anyopaque) CFTypeRef;
extern "c" fn CTFontCreateForString(CFTypeRef, CFTypeRef, CFRange) CFTypeRef;
extern "c" fn CTFontGetGlyphsForCharacters(CFTypeRef, [*]const u16, [*]u16, c_long) bool;
extern "c" fn CTFontGetAdvancesForGlyphs(CFTypeRef, u32, [*]const u16, ?[*]CGSize, c_long) f64;
extern "c" fn CTFontGetBoundingRectsForGlyphs(CFTypeRef, u32, [*]const u16, ?[*]CGRect, c_long) CGRect;
extern "c" fn CTFontDrawGlyphs(CFTypeRef, [*]const u16, [*]const CGPoint, usize, CFTypeRef) void;
extern "c" fn CGBitmapContextCreate(?*anyopaque, usize, usize, usize, usize, CFTypeRef, u32) CFTypeRef;
extern "c" fn CGContextRelease(CFTypeRef) void;

pub const Glyph = struct { uv: [4]f32, w: f32, h: f32, left: f32, top: f32, advance: f32 };

const Key = struct { cp: u21, px: u16 };

pub const Font = struct {
    gpa: std.mem.Allocator,
    pixels: []u8,
    glyphs: std.AutoHashMap(Key, Glyph),
    fonts: std.AutoHashMap(u16, CFTypeRef),
    x: u32 = 1,
    y: u32 = 1,
    row: u32 = 0,
    dirty_lo: u32 = atlas_size,
    dirty_hi: u32 = 0,

    pub fn init(gpa: std.mem.Allocator) !Font {
        const px = try gpa.alloc(u8, atlas_size * atlas_size);
        @memset(px, 0);
        return .{ .gpa = gpa, .pixels = px, .glyphs = .init(gpa), .fonts = .init(gpa) };
    }

    pub fn deinit(f: *Font) void {
        var it = f.fonts.valueIterator();
        while (it.next()) |v| CFRelease(v.*);
        f.fonts.deinit();
        f.glyphs.deinit();
        f.gpa.free(f.pixels);
    }

    fn base(f: *Font, px: u16) CFTypeRef {
        if (f.fonts.get(px)) |r| return r;
        const name = CFStringCreateWithCString(null, "PingFangSC-Medium", 0x08000100);
        defer CFRelease(name);
        const font = CTFontCreateWithName(name, @floatFromInt(px), null);
        f.fonts.put(px, font) catch {};
        return font;
    }

    pub fn glyph(f: *Font, cp: u21, px: u16) Glyph {
        const key: Key = .{ .cp = cp, .px = px };
        if (f.glyphs.get(key)) |g| return g;
        const g = f.rasterize(cp, px);
        f.glyphs.put(key, g) catch {};
        return g;
    }

    fn rasterize(f: *Font, cp: u21, px: u16) Glyph {
        var utf16: [2]u16 = undefined;
        var n: c_long = 1;
        if (cp >= 0x10000) {
            const v = cp - 0x10000;
            utf16 = .{ @intCast(0xD800 + (v >> 10)), @intCast(0xDC00 + (v & 0x3ff)) };
            n = 2;
        } else utf16[0] = @intCast(cp);
        const str = CFStringCreateWithCharacters(null, &utf16, n);
        defer CFRelease(str);
        const font = CTFontCreateForString(f.base(px), str, .{ .loc = 0, .len = n });
        defer CFRelease(font);
        var ids: [2]u16 = .{ 0, 0 };
        _ = CTFontGetGlyphsForCharacters(font, &utf16, &ids, n);
        var adv: [1]CGSize = undefined;
        _ = CTFontGetAdvancesForGlyphs(font, 0, &ids, &adv, 1);
        var box: [1]CGRect = undefined;
        _ = CTFontGetBoundingRectsForGlyphs(font, 0, &ids, &box, 1);
        var g: Glyph = .{ .uv = @splat(0), .w = 0, .h = 0, .left = 0, .top = 0, .advance = @floatCast(adv[0].w) };
        if (box[0].size.w < 0.01) return g;
        const l = @floor(box[0].origin.x) - 1;
        const bot = @floor(box[0].origin.y) - 1;
        const w: u32 = @intFromFloat(@ceil(box[0].origin.x + box[0].size.w) + 1 - l);
        const h: u32 = @intFromFloat(@ceil(box[0].origin.y + box[0].size.h) + 1 - bot);
        if (f.x + w + 1 >= atlas_size) {
            f.x = 1;
            f.y += f.row + 1;
            f.row = 0;
        }
        if (f.y + h + 1 >= atlas_size) return g; // atlas full: draw nothing
        const tmp = f.gpa.alloc(u8, w * h) catch return g;
        defer f.gpa.free(tmp);
        @memset(tmp, 0);
        const ctx = CGBitmapContextCreate(tmp.ptr, w, h, 8, w, null, 7); // alpha only
        if (ctx == null) return g;
        const origin = [_]CGPoint{.{ .x = -l, .y = -bot }};
        CTFontDrawGlyphs(font, &ids, &origin, 1, ctx);
        CGContextRelease(ctx);
        for (0..h) |yy| @memcpy(f.pixels[(f.y + yy) * atlas_size + f.x ..][0..w], tmp[yy * w ..][0..w]);
        f.dirty_lo = @min(f.dirty_lo, f.y);
        f.dirty_hi = @max(f.dirty_hi, f.y + h);
        const s: f32 = atlas_size;
        const fx: f32 = @floatFromInt(f.x);
        const fy: f32 = @floatFromInt(f.y);
        g.w = @floatFromInt(w);
        g.h = @floatFromInt(h);
        g.left = @floatCast(l);
        g.top = @floatCast(bot + @as(f64, @floatFromInt(h)));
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
