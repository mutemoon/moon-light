//! CoreText glyphs (macOS), with the system's font fallback.
const std = @import("std");
const Metrics = @import("text.zig").Metrics;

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

pub const Faces = struct {
    fonts: std.AutoHashMap(u16, CFTypeRef),

    pub fn init(gpa: std.mem.Allocator) Faces {
        return .{ .fonts = .init(gpa) };
    }
    pub fn deinit(f: *Faces) void {
        var it = f.fonts.valueIterator();
        while (it.next()) |v| CFRelease(v.*);
        f.fonts.deinit();
    }

    fn base(f: *Faces, px: u16) CFTypeRef {
        if (f.fonts.get(px)) |r| return r;
        const name = CFStringCreateWithCString(null, "PingFangSC-Medium", 0x08000100);
        defer CFRelease(name);
        const font = CTFontCreateWithName(name, @floatFromInt(px), null);
        f.fonts.put(px, font) catch {};
        return font;
    }

    /// The font that has this character (caller releases) and its glyph ids.
    fn find(f: *Faces, cp: u21, px: u16) struct { CFTypeRef, [2]u16 } {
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
        var ids: [2]u16 = .{ 0, 0 };
        _ = CTFontGetGlyphsForCharacters(font, &utf16, &ids, n);
        return .{ font, ids };
    }

    pub fn measure(f: *Faces, cp: u21, px: u16) Metrics {
        const font, const ids = f.find(cp, px);
        defer CFRelease(font);
        var adv: [1]CGSize = undefined;
        _ = CTFontGetAdvancesForGlyphs(font, 0, &ids, &adv, 1);
        var box: [1]CGRect = undefined;
        _ = CTFontGetBoundingRectsForGlyphs(font, 0, &ids, &box, 1);
        if (box[0].size.w < 0.01) return .{ .advance = @floatCast(adv[0].w) };
        const l = @floor(box[0].origin.x) - 1;
        const bot = @floor(box[0].origin.y) - 1;
        const w: u32 = @intFromFloat(@ceil(box[0].origin.x + box[0].size.w) + 1 - l);
        const h: u32 = @intFromFloat(@ceil(box[0].origin.y + box[0].size.h) + 1 - bot);
        return .{ .advance = @floatCast(adv[0].w), .left = @floatCast(l), .top = @floatCast(bot + @as(f64, @floatFromInt(h))), .w = w, .h = h };
    }

    /// Coverage, one byte a pixel, top row first.
    pub fn draw(f: *Faces, cp: u21, px: u16, m: Metrics, out: []u8) bool {
        const font, const ids = f.find(cp, px);
        defer CFRelease(font);
        const ctx = CGBitmapContextCreate(out.ptr, m.w, m.h, 8, m.w, null, 7); // alpha only
        if (ctx == null) return false;
        const origin = [_]CGPoint{.{ .x = -m.left, .y = @as(f64, @floatFromInt(m.h)) - m.top }};
        CTFontDrawGlyphs(font, &ids, &origin, 1, ctx);
        CGContextRelease(ctx);
        return true;
    }
};
