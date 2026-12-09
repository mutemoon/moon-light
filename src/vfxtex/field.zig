//! Scalar fields for texture painting: hashes, value/periodic noise, cellular noise, SDFs. Pure math, no allocation.
const std = @import("std");

pub const tau: f32 = std.math.tau;
pub const pi: f32 = std.math.pi;

/// FNV-1a of a texture name: its stable noise seed.
pub fn seedOf(name: []const u8) u32 {
    var h: u32 = 2166136261;
    for (name) |ch| h = (h ^ ch) *% 16777619;
    return h;
}
pub fn clamp01(x: f32) f32 {
    return std.math.clamp(x, 0, 1);
}
pub fn mix(a: f32, b: f32, t: f32) f32 {
    return a + (b - a) * t;
}
pub fn sstep(e0: f32, e1: f32, x: f32) f32 {
    const t = clamp01((x - e0) / (e1 - e0));
    return t * t * (3 - 2 * t);
}
/// 1 inside a band of half-width `w` around `c`, soft edge `s`.
pub fn band(x: f32, c: f32, w: f32, s: f32) f32 {
    return sstep(w + s, w, @abs(x - c));
}
pub fn fract(x: f32) f32 {
    return x - @floor(x);
}
pub fn len(x: f32, y: f32) f32 {
    return @sqrt(x * x + y * y);
}

pub fn hashu(a: u32, b: u32, c: u32) u32 {
    var v = a *% 0x9E3779B1 +% b *% 0x85EBCA77 +% c *% 0xC2B2AE3D;
    v ^= v >> 15;
    v *%= 0x2C1B3C6D;
    v ^= v >> 12;
    v *%= 0x297A2D39;
    v ^= v >> 15;
    return v;
}
pub fn hash(ix: i32, iy: i32, seed: u32) f32 {
    return @as(f32, @floatFromInt(hashu(@bitCast(ix), @bitCast(iy), seed) >> 8)) * (1.0 / 16777216.0);
}
/// Deterministic random in [0,1) from an index, for per-feature variation.
pub fn rnd(i: u32, seed: u32) f32 {
    return hash(@intCast(i & 0x7fffffff), 7, seed);
}

fn wrap(i: i32, period: i32) i32 {
    return if (period <= 0) i else @mod(i, period);
}
fn noiseP(x: f32, y: f32, seed: u32, px: i32, py: i32) f32 {
    const fx = @floor(x);
    const fy = @floor(y);
    const ix: i32 = @intFromFloat(fx);
    const iy: i32 = @intFromFloat(fy);
    var tx = x - fx;
    var ty = y - fy;
    tx = tx * tx * tx * (tx * (tx * 6 - 15) + 10);
    ty = ty * ty * ty * (ty * (ty * 6 - 15) + 10);
    const x0 = wrap(ix, px);
    const x1 = wrap(ix + 1, px);
    const y0 = wrap(iy, py);
    const y1 = wrap(iy + 1, py);
    const a = mix(hash(x0, y0, seed), hash(x1, y0, seed), tx);
    const b = mix(hash(x0, y1, seed), hash(x1, y1, seed), tx);
    return mix(a, b, ty);
}
/// Value noise in [0,1].
pub fn noise(x: f32, y: f32, seed: u32) f32 {
    return noiseP(x, y, seed, 0, 0);
}
/// Fractal value noise in ~[0,1].
pub fn fbm(x: f32, y: f32, seed: u32, oct: u32) f32 {
    var s: f32 = 0;
    var a: f32 = 0.5;
    var f: f32 = 1;
    var norm: f32 = 0;
    for (0..oct) |o| {
        s += a * noise(x * f + @as(f32, @floatFromInt(o)) * 5.3, y * f - @as(f32, @floatFromInt(o)) * 3.1, seed +% @as(u32, @intCast(o)) *% 101);
        norm += a;
        a *= 0.5;
        f *= 2.03;
    }
    return s / norm;
}
/// Ridged fractal: sharp creases at value 1, for veins and fibres.
pub fn ridge(x: f32, y: f32, seed: u32, oct: u32) f32 {
    var s: f32 = 0;
    var a: f32 = 0.5;
    var f: f32 = 1;
    var norm: f32 = 0;
    for (0..oct) |o| {
        const n = 1 - @abs(noise(x * f, y * f, seed +% @as(u32, @intCast(o)) *% 131) * 2 - 1);
        s += a * n * n;
        norm += a;
        a *= 0.5;
        f *= 2.1;
    }
    return s / norm;
}
/// Fractal noise that tiles over [0,1)^2 with `cells` lattice cells per side.
pub fn fbmTile(u: f32, v: f32, ncell: i32, seed: u32, oct: u32) f32 {
    var s: f32 = 0;
    var a: f32 = 0.5;
    var norm: f32 = 0;
    var c = ncell;
    for (0..oct) |o| {
        const cf: f32 = @floatFromInt(c);
        s += a * noiseP(u * cf, v * cf, seed +% @as(u32, @intCast(o)) *% 977, c, c);
        norm += a;
        a *= 0.5;
        c *= 2;
    }
    return s / norm;
}

pub const Cell = struct { f1: f32, f2: f32, id: u32, cx: f32, cy: f32 };
/// Cellular noise: distance to nearest and second-nearest jittered points; `jit` 0..1.
pub fn cells(x: f32, y: f32, seed: u32, jit: f32) Cell {
    return cellsP(x, y, seed, jit, 0);
}
/// `cells` that repeats every `px` cells along x (0 = no wrap), for textures that wrap around a shell.
pub fn cellsP(x: f32, y: f32, seed: u32, jit: f32, px: i32) Cell {
    return cellsPP(x, y, seed, jit, px, 0);
}
/// `cells` that repeats every `px` cells along x and `py` along y (0 = no wrap).
pub fn cellsPP(x: f32, y: f32, seed: u32, jit: f32, px: i32, py: i32) Cell {
    const ix: i32 = @intFromFloat(@floor(x));
    const iy: i32 = @intFromFloat(@floor(y));
    var r: Cell = .{ .f1 = 9, .f2 = 9, .id = 0, .cx = 0, .cy = 0 };
    var dy: i32 = -1;
    while (dy <= 1) : (dy += 1) {
        var dx: i32 = -1;
        while (dx <= 1) : (dx += 1) {
            const cx = ix + dx;
            const cy = iy + dy;
            const hx = if (px > 0) @mod(cx, px) else cx;
            const hy = if (py > 0) @mod(cy, py) else cy;
            const fpx = @as(f32, @floatFromInt(cx)) + 0.5 + (hash(hx, hy, seed) - 0.5) * jit;
            const fpy = @as(f32, @floatFromInt(cy)) + 0.5 + (hash(hx, hy, seed +% 17) - 0.5) * jit;
            const d = len(x - fpx, y - fpy);
            if (d < r.f1) {
                r.f2 = r.f1;
                r.f1 = d;
                r.id = hashu(@bitCast(hx), @bitCast(hy), seed);
                r.cx = fpx;
                r.cy = fpy;
            } else if (d < r.f2) r.f2 = d;
        }
    }
    return r;
}

pub fn rot(x: f32, y: f32, a: f32) [2]f32 {
    const c = @cos(a);
    const s = @sin(a);
    return .{ x * c - y * s, x * s + y * c };
}
/// Distance from p to segment ab, and the parameter along it.
pub fn seg(px: f32, py: f32, ax: f32, ay: f32, bx: f32, by: f32) [2]f32 {
    const ex = bx - ax;
    const ey = by - ay;
    const t = clamp01(((px - ax) * ex + (py - ay) * ey) / @max(ex * ex + ey * ey, 1e-8));
    return .{ len(px - ax - ex * t, py - ay - ey * t), t };
}
/// Pointed lens (leaf/feather/blade) from a to b with half-width w; negative inside. `bulge` shifts the widest point.
pub fn lens(px: f32, py: f32, ax: f32, ay: f32, bx: f32, by: f32, w: f32, bulge: f32) f32 {
    const s = seg(px, py, ax, ay, bx, by);
    const t = s[1];
    const prof = @max(std.math.sin(pi * std.math.pow(f32, clamp01(t), bulge)), 0);
    return s[0] - w * prof;
}
pub fn angle(x: f32, y: f32) f32 {
    return std.math.atan2(y, x);
}
