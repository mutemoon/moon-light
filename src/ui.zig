//! Immediate-mode 2D drawing. Coordinates are virtual pixels on a 720-high canvas.
const std = @import("std");
const scene = @import("gfx/scene.zig");
const text = @import("gfx/text.zig");
const style = @import("style.zig");

pub const Color = [4]f32;

pub fn rgb(r: f32, g: f32, b: f32) Color {
    return .{ r, g, b, 1 };
}
pub fn rgba(c: [3]f32, a: f32) Color {
    return .{ c[0], c[1], c[2], a };
}

pub const Align = enum { left, center, right };

pub const Rect = struct {
    x: f32,
    y: f32,
    w: f32,
    h: f32,
    pub fn has(r: Rect, x: f32, y: f32) bool {
        return x >= r.x and y >= r.y and x < r.x + r.w and y < r.y + r.h;
    }
};

pub const Ui = struct {
    gpa: std.mem.Allocator,
    s: *scene.Scene,
    font: *text.Font,
    k: f32 = 1, // virtual -> framebuffer pixels
    w: f32 = 1280,
    h: f32 = 720,
    safe_top: f32 = 0,
    safe_left: f32 = 0,
    safe_right: f32 = 0,
    safe_bottom: f32 = 0,
    mx: f32 = 0,
    my: f32 = 0,
    clicked: bool = false,
    rclicked: bool = false,
    captured: bool = false, // pointer is over a panel
    hot: ?Rect = null, // button under the pointer this frame
    pressed: bool = false, // a button was clicked this frame

    pub fn quad(u: *Ui, r: Rect, uv: [4]f32, col: Color, border: Color, param: [4]f32) void {
        u.s.ui.append(u.gpa, .{
            .rect = .{ r.x * u.k, r.y * u.k, r.w * u.k, r.h * u.k },
            .uv = uv,
            .color = col,
            .border = border,
            .param = .{ param[0], param[1] * u.k, param[2] * u.k, param[3] },
        }) catch {};
    }
    /// Rounds a virtual-pixel coordinate or length to the nearest framebuffer pixel.
    pub fn snap(u: *const Ui, v: f32) f32 {
        return @round(v * u.k) / u.k;
    }
    pub fn rect(u: *Ui, r: Rect, col: Color) void {
        u.quad(r, @splat(0), col, @splat(0), .{ 0, 0, 0, 0 });
    }
    pub fn round(u: *Ui, r: Rect, rad: f32, col: Color, border: Color, bw: f32) void {
        u.quad(r, @splat(0), col, border, .{ 0, rad, bw, 0 });
    }
    /// The one panel: a slab of pine-green wood with a bark rim (ui.frag mode 4).
    pub fn panel(u: *Ui, r: Rect) void {
        u.slab(r, 0);
        if (u.hover(r)) u.captured = true;
    }
    /// Square-cornered wood frame for the minimap (no deep top-left bevel).
    pub fn box(u: *Ui, r: Rect) void {
        u.quad(r, @splat(0), rgba(style.ui.panel, style.ui.panel_a), @splat(0), .{ 4, 1, 1, 0 });
        if (u.hover(r)) u.captured = true;
    }
    /// Panel face without capturing the pointer. `lit` 0..1 warms the rim (hover, selected).
    pub fn slab(u: *Ui, r: Rect, lit: f32) void {
        u.quad(r, @splat(0), rgba(style.ui.panel, style.ui.panel_a), @splat(0), .{ 4, 0, 1, lit });
    }
    /// Moss and one sprig growing over a panel's top-left corner. Use on one panel only (art.md: 单点夸张).
    pub fn sprig(u: *Ui, r: Rect) void {
        u.quad(r, @splat(0), @splat(1), @splat(0), .{ 7, 0, 1, 0 });
    }
    /// Empty hollow cut into a panel.
    pub fn slot(u: *Ui, r: Rect) void {
        u.round(r, 3, rgba(style.ui.slot, 0.9), rgba(style.ui.bark, 0.8), 1);
    }
    /// Dark wood tile with an icon (icons.zig). `lit` 0..1 fades it out when unavailable.
    pub fn icon(u: *Ui, r: Rect, rad: f32, id: u8, hue: [3]f32, lit: f32, border: Color) void {
        const f: f32 = @floatFromInt(id);
        u.quad(r, .{ f, 0, f, 0 }, rgba(hue, lit), border, .{ 3, rad, 1.5, 0 });
    }
    /// Chamfered obsidian tactical slate (ui.frag mode 13).
    pub fn slate(u: *Ui, r: Rect, chamfer: f32, col: Color, border: Color, lit: f32) void {
        u.quad(r, @splat(0), col, border, .{ 13, chamfer, 0, lit });
    }
    /// Chamfered obsidian slate with an accent rail (`bar_side`: 1 left, 2 right, 3 bottom).
    pub fn slateBar(u: *Ui, r: Rect, chamfer: f32, col: Color, border: Color, bar_side: f32, lit: f32) void {
        u.quad(r, .{ bar_side, 0, bar_side, 0 }, col, border, .{ 13, chamfer, 0, lit });
    }
    /// Directional gradient scrim over 3D viewport (dir: 0 L->R, 1 R->L, 2 B->T, 3 T->B, 4 vignette).
    pub fn scrim(u: *Ui, r: Rect, dir: f32, col: Color) void {
        u.quad(r, .{ dir, 0, dir, 0 }, col, @splat(0), .{ 14, 0, 0, 0 });
    }
    /// 1px crisp tactical hairline divider.
    pub fn hairline(u: *Ui, r: Rect, col: Color) void {
        u.rect(r, col);
    }
    /// Chamfered primary CTA button with diagonal sheen sweep (ui.frag mode 15).
    pub fn cta(u: *Ui, r: Rect, chamfer: f32, text_str: []const u8, enabled: bool) bool {
        const hov = enabled and u.hover(r);
        const col = if (enabled) rgba(style.ui.obs_cta, 1) else rgba(style.ui.obs_bg, 0.35);
        const brd = if (enabled) rgba(style.ui.obs_accent, 0.95) else rgba(style.ui.obs_rim, 0.6);
        u.quad(r, @splat(0), col, brd, .{ 15, chamfer, 0, if (hov) 1.0 else 0.0 });
        u.label(r.x + r.w * 0.5, r.y + r.h * 0.5, 16, .center, if (enabled) rgba(style.ui.text, 1) else rgba(style.ui.dim, 0.7), text_str);
        return enabled and u.button(r);
    }
    pub fn sweep(u: *Ui, r: Rect, rad: f32, frac: f32) void {
        u.quad(r, @splat(0), rgba(style.ink, 0.74), @splat(0), .{ 2, rad, 0, frac });
    }
    /// Meter: dark hollow, glossy fill (top lit, bottom dark, lighter edge), ticks every tenth on long bars.
    pub fn bar(u: *Ui, r: Rect, frac: f32, col: Color) void {
        u.rect(r, rgba(style.ui.slot, 0.95));
        const f = std.math.clamp(frac, 0, 1);
        if (f > 0) {
            const edge: Color = .{ @min(col[0] * 1.4, 1), @min(col[1] * 1.4, 1), @min(col[2] * 1.4, 1), 1 };
            u.quad(.{ .x = r.x + 1, .y = r.y + 1, .w = (r.w - 2) * f, .h = r.h - 2 }, @splat(0), col, edge, .{ 6, 0, 0, 0 });
        }
        if (r.w >= 60) {
            var t: f32 = 0.1;
            while (t < 1) : (t += 0.1) u.rect(.{ .x = r.x + r.w * t - 0.5, .y = r.y + 1, .w = 1, .h = r.h - 2 }, rgba(style.ink, 0.55));
        }
    }
    pub fn hover(u: *Ui, r: Rect) bool {
        return r.has(u.mx, u.my);
    }
    pub fn button(u: *Ui, r: Rect) bool {
        if (!u.hover(r)) return false;
        u.captured = true;
        u.hot = r;
        u.pressed = u.pressed or u.clicked;
        return u.clicked;
    }
    pub fn rbutton(u: *Ui, r: Rect) bool {
        if (!u.hover(r)) return false;
        u.captured = true;
        u.hot = r;
        return u.rclicked;
    }

    /// `y` is the vertical centre of the line.
    pub fn label(u: *Ui, x: f32, y: f32, size: f32, al: Align, col: Color, str: []const u8) void {
        u.drawLabel(x, y, size, al, col, str, true);
    }
    /// Subpixel-positioned label for world-space markers moving smoothly across frames.
    pub fn labelSmooth(u: *Ui, x: f32, y: f32, size: f32, al: Align, col: Color, str: []const u8) void {
        u.drawLabel(x, y, size, al, col, str, false);
    }
    fn drawLabel(u: *Ui, x: f32, y: f32, size: f32, al: Align, col: Color, str: []const u8, align_px: bool) void {
        const px: u16 = @intFromFloat(@max(6, @round(size * u.k)));
        const tw = u.font.width(str, px);
        const raw_pen = switch (al) {
            .left => x * u.k,
            .center => x * u.k - tw / 2,
            .right => x * u.k - tw,
        };
        const raw_base = y * u.k + @as(f32, @floatFromInt(px)) * 0.36;
        var pen = if (align_px) @round(raw_pen) else raw_pen;
        const base = if (align_px) @round(raw_base) else raw_base;
        var it = (std.unicode.Utf8View.init(str) catch return).iterator();
        while (it.nextCodepoint()) |cp| {
            const g = u.font.glyph(cp, px);
            if (g.w > 0) u.s.ui.append(u.gpa, .{
                .rect = .{ (if (align_px) @round(pen) else pen) + g.left, base - g.top, g.w, g.h },
                .uv = g.uv,
                .color = col,
                .border = @splat(0),
                .param = .{ 1, 0, 0, 0 }, // lint:ok
            }) catch {};
            pen += g.advance;
        }
    }
    pub fn print(u: *Ui, x: f32, y: f32, size: f32, al: Align, col: Color, comptime fmt: []const u8, args: anytype) void {
        u.drawPrint(x, y, size, al, col, true, fmt, args);
    }
    pub fn printSmooth(u: *Ui, x: f32, y: f32, size: f32, al: Align, col: Color, comptime fmt: []const u8, args: anytype) void {
        u.drawPrint(x, y, size, al, col, false, fmt, args);
    }
    fn drawPrint(u: *Ui, x: f32, y: f32, size: f32, al: Align, col: Color, align_px: bool, comptime fmt: []const u8, args: anytype) void {
        var buf: [256]u8 = undefined;
        const s = std.fmt.bufPrint(&buf, fmt, args) catch return;
        u.drawLabel(x, y, size, al, col, s, align_px);
    }
    pub fn shadowed(u: *Ui, x: f32, y: f32, size: f32, al: Align, col: Color, comptime fmt: []const u8, args: anytype) void {
        u.drawShadowed(x, y, size, al, col, true, fmt, args);
    }
    pub fn shadowedSmooth(u: *Ui, x: f32, y: f32, size: f32, al: Align, col: Color, comptime fmt: []const u8, args: anytype) void {
        u.drawShadowed(x, y, size, al, col, false, fmt, args);
    }
    fn drawShadowed(u: *Ui, x: f32, y: f32, size: f32, al: Align, col: Color, align_px: bool, comptime fmt: []const u8, args: anytype) void {
        u.drawPrint(x + 1, y + 1, size, al, rgba(style.ink, col[3] * 0.9), align_px, fmt, args);
        u.drawPrint(x, y, size, al, col, align_px, fmt, args);
    }
    /// Subpixel-positioned text with a dark outline and optional bold horizontal doubling.
    pub fn outlinedSmooth(u: *Ui, x: f32, y: f32, size: f32, al: Align, col: Color, border_col: Color, bold: bool, comptime fmt: []const u8, args: anytype) void {
        var buf: [256]u8 = undefined;
        const s = std.fmt.bufPrint(&buf, fmt, args) catch return;
        const ox: f32 = if (bold) 1.7 else 1.4;
        const oy: f32 = 1.4;
        const dx: f32 = if (bold) 1.3 else 1.0;
        const dy: f32 = 1.0;
        const offsets = [_][2]f32{
            .{ 0, oy + 0.6 }, .{ -ox, 0 }, .{ ox, 0 }, .{ 0, -oy }, .{ 0, oy },
            .{ -dx, -dy },    .{ dx, -dy }, .{ -dx, dy }, .{ dx, dy },
        };
        for (offsets) |o| u.drawLabel(x + o[0], y + o[1], size, al, border_col, s, false);
        if (bold) {
            u.drawLabel(x - 0.38, y, size, al, col, s, false);
            u.drawLabel(x + 0.38, y, size, al, col, s, false);
        } else u.drawLabel(x, y, size, al, col, s, false);
    }
    pub fn textWidth(u: *Ui, size: f32, str: []const u8) f32 {
        return u.font.width(str, @intFromFloat(@max(6, @round(size * u.k)))) / u.k;
    }
    /// Draws `str` wrapped to `max_w` with `line_h` spacing and returns the number of lines drawn.
    pub fn labelWrap(u: *Ui, x: f32, y: f32, size: f32, max_w: f32, line_h: f32, col: Color, str: []const u8, draw: bool) usize {
        var lines: usize = 0;
        var start: usize = 0;
        var pos: usize = 0;
        var it = (std.unicode.Utf8View.init(str) catch return 0).iterator();
        while (it.nextCodepointSlice()) |cp| {
            const next = pos + cp.len;
            if (cp.len == 1 and cp[0] == '\n') {
                if (draw) u.label(x, y + @as(f32, @floatFromInt(lines)) * line_h, size, .left, col, str[start..pos]);
                lines += 1;
                start = next;
            } else if (pos > start and u.textWidth(size, str[start..next]) > max_w) {
                if (draw) u.label(x, y + @as(f32, @floatFromInt(lines)) * line_h, size, .left, col, str[start..pos]);
                lines += 1;
                start = pos;
            }
            pos = next;
        }
        if (start < str.len or lines == 0) {
            if (draw) u.label(x, y + @as(f32, @floatFromInt(lines)) * line_h, size, .left, col, str[start..]);
            lines += 1;
        }
        return lines;
    }
};
