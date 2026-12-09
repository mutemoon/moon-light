//! CPU-side draw-list builder: appends skinned meshes, decals, and point lights to a Scene.
const std = @import("std");
const math = @import("math");
const style = @import("../style.zig");
const assets = @import("../assets.zig");
const scene = @import("scene.zig");

const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const Mat4 = math.Mat4;
const Asset = assets.Asset;

pub const Builder = struct {
    gpa: std.mem.Allocator,
    s: *scene.Scene,
    /// Dissolve applied to every body drawn through this builder (sight fade-in and ghosts); 0 = solid.
    fade: f32 = 0,

    pub const Look = struct { team: [3]f32 = style.porcelain, flash: f32 = 0, hit: [4]f32 = .{ 0, 0, 0, 0 }, frozen: bool = false, stasis: bool = false, petrify: bool = false, tint_override: bool = false, tint_alpha: f32 = 1.0, rim_k: f32 = 0, glow: f32 = 0, hue: [3]f32 = style.gold, crack: f32 = 0, lod: u8 = 1, fade: f32 = 0, pal_base: f32 = -1 };

    /// Upload an 8-color sRGB palette into the Bones SSBO (2 Mat4s) and return its base index.
    pub fn pushPalette(b: Builder, pal: [8][3]f32) f32 {
        const base = b.s.bones.items.len;
        const m0: Mat4 = .{ .m = .{
            pal[0][0], pal[0][1], pal[0][2], 1,
            pal[1][0], pal[1][1], pal[1][2], 1,
            pal[2][0], pal[2][1], pal[2][2], 1,
            pal[3][0], pal[3][1], pal[3][2], 1,
        } };
        const m1: Mat4 = .{ .m = .{
            pal[4][0], pal[4][1], pal[4][2], 1,
            pal[5][0], pal[5][1], pal[5][2], 1,
            pal[6][0], pal[6][1], pal[6][2], 1,
            pal[7][0], pal[7][1], pal[7][2], 1,
        } };
        b.s.bones.appendSlice(b.gpa, &.{ m0, m1 }) catch return -1;
        return @floatFromInt(base);
    }

    pub fn draw(b: Builder, a: Asset, bones: []const Mat4, o: Look) void {
        const base = b.s.bones.items.len;
        b.s.bones.appendSlice(b.gpa, bones) catch return;
        b.drawAt(a, base, o);
    }

    pub fn drawAt(b: Builder, a: Asset, base: usize, o: Look) void {
        const freeze_mode: f32 = if (o.tint_override) (if (o.tint_alpha < 0.999) 10.0 + std.math.clamp(o.tint_alpha, 0, 1) else 4) else if (o.petrify) 3 else if (o.stasis) 2 else if (o.frozen) 1 else 0;
        const flash_or_rim: f32 = if (o.flash > 0.001) o.flash else if (o.rim_k > 0.001) -o.rim_k else 0;
        b.s.skinned[@as(usize, @backingInt(a)) * 2 + o.lod].append(b.gpa, .{
            .inst = .{ @floatFromInt(base), flash_or_rim, freeze_mode, o.glow },
            .team = .{ o.team[0], o.team[1], o.team[2], assets.seamFreq(a) },
            .hue = .{ o.hue[0], o.hue[1], o.hue[2], o.crack },
            .hit = o.hit,
            .fade_pal = .{ @max(o.fade, b.fade), o.pal_base },
        }) catch {};
    }

    /// Static one-bone asset.
    pub fn prop(b: Builder, a: Asset, m: Mat4, tint: [3]f32) void {
        b.draw(a, &.{m}, .{ .team = tint });
    }

    /// Static one-bone asset with explicit color tint override & moss suppression.
    pub fn propTinted(b: Builder, a: Asset, m: Mat4, tint: [3]f32) void {
        b.draw(a, &.{m}, .{ .team = tint, .tint_override = true });
    }

    /// Static one-bone asset with emissive self-illumination boost and tint override.
    pub fn propGlow(b: Builder, a: Asset, m: Mat4, tint: [3]f32, glow: f32) void {
        b.draw(a, &.{m}, .{ .team = tint, .tint_override = true, .glow = glow, .flash = @min(glow * 0.15, 0.35) });
    }

    pub fn decal(b: Builder, p: Vec2, hx: f32, hy: f32, col: [3]f32, a: f32, kind: f32, rot: f32, param: f32) void {
        b.s.decals.append(b.gpa, .{ .rect = .{ p.x, p.y, hx, hy }, .color = .{ col[0], col[1], col[2], a }, .shape = .{ kind, rot, param, 0 }, .extra = .{ 0.06, 0, 0, 0 } }) catch {}; // lint:ok
    }

    /// Full-control decal: `add` 0 = alpha blended, 1 = additive; `t` is effect progress.
    pub fn decalX(b: Builder, p: Vec2, hx: f32, hy: f32, col: [3]f32, a: f32, kind: scene.DK, rot: f32, param: f32, h: f32, add_: f32, t: f32, seed: f32) void {
        b.decalT(p, hx, hy, col, a, kind, rot, param, h, add_, t, seed, 0, .{ -1, 0, 0, 1 });
    }
    /// `tex` = procedural texture layer + 1 (0 = analytic `kind`); `tex2` = mask (scene.Decal).
    pub fn decalT(b: Builder, p: Vec2, hx: f32, hy: f32, col: [3]f32, a: f32, kind: scene.DK, rot: f32, param: f32, h: f32, add_: f32, t: f32, seed: f32, tex: u16, tex2: [4]f32) void {
        b.s.decals.append(b.gpa, .{ .rect = .{ p.x, p.y, hx, hy }, .color = .{ col[0], col[1], col[2], a }, .shape = .{ @floatFromInt(@backingInt(kind)), rot, param, @floatFromInt(tex) }, .extra = .{ h, add_, t, seed }, .tex2 = tex2 }) catch {};
    }

    pub fn light(b: Builder, p: Vec3, col: [3]f32, r: f32) void {
        b.s.lights.append(b.gpa, .{ .{ p.x, p.y, p.z, r }, .{ col[0], col[1], col[2], 0 } }) catch {};
    }

    pub fn ring(b: Builder, p: Vec2, r: f32, w: f32, col: [3]f32, a: f32) void {
        b.decal(p, r, r, col, a, 0, 0, w);
    }
};
