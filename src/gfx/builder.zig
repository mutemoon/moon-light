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

    pub const Look = struct { team: [3]f32 = style.porcelain, flash: f32 = 0, hit: [4]f32 = .{ 0, 0, 0, 0 }, frozen: bool = false, glow: f32 = 0, hue: [3]f32 = style.gold, crack: f32 = 0, lod: u8 = 1, fade: f32 = 0 };

    pub fn draw(b: Builder, a: Asset, bones: []const Mat4, o: Look) void {
        const base = b.s.bones.items.len;
        b.s.bones.appendSlice(b.gpa, bones) catch return;
        b.s.skinned[@as(usize, @backingInt(a)) * 2 + o.lod].append(b.gpa, .{
            .inst = .{ @floatFromInt(base), o.flash, if (o.frozen) 1 else 0, o.glow },
            .team = .{ o.team[0], o.team[1], o.team[2], assets.seamFreq(a) },
            .hue = .{ o.hue[0], o.hue[1], o.hue[2], o.crack },
            .hit = o.hit,
            .fade = @max(o.fade, b.fade),
        }) catch {};
    }

    /// Static one-bone asset.
    pub fn prop(b: Builder, a: Asset, m: Mat4, tint: [3]f32) void {
        b.draw(a, &.{m}, .{ .team = tint });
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
