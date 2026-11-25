//! Silhouette stage for 磐 (chosen: A). For a new hero, put three rival proposals in `all`. Big masses only; `m` is a value block: 0 base, 1 dark, 2 light, 3 spark, 4 team.
const std = @import("std");
const s = @import("sdf.zig");
const V = s.V;
const S = s.S;
const v = s.v;
const m = s.m;
const u = s.u;
const smin = s.smin;
const smax = s.smax;
const cap = s.cap;
const ell = s.ell;
const cyl = s.cyl;
const sph = s.sph;
fn rxz(p: V) f32 {
    return @sqrt(p.x * p.x + p.z * p.z);
}
fn lathe(q: V, pts: []const [2]f32) f32 {
    return s.poly(rxz(q), q.y, pts);
}
/// Mill on a long straight haft, planted: the one long vertical of the figure.
fn mill(p: V, x: f32, z: f32, top: f32, k: f32) S {
    var r = m(cap(p, v(x, 0.30, z), v(x, top, z), 0.030, 0.026), 1);
    const q = s.rz(p, v(x, 0.22, z), std.math.pi / 2.0);
    const pts = comptime s.spline(&.{ .{ 0, -0.30 }, .{ 0.17, -0.30 }, .{ 0.22, -0.20 }, .{ 0.20, 0.0 }, .{ 0.22, 0.20 }, .{ 0.17, 0.30 }, .{ 0, 0.30 } });
    r = u(r, m(lathe(q.mul(1 / k), &pts) * k, 1));
    return r;
}
fn hat(p: V, at: V, r: f32, rz_: f32, rx_: f32) S {
    const q = s.rx(s.rz(p, at, rz_), v(0, 0, 0), rx_);
    var d = @max(rxz(q) * 0.46 + q.y - 0.20 * r / 0.4, -q.y - 0.015) * 0.9;
    d = @max(d, rxz(q) - r);
    // a bite out of the brim
    d = smax(d, -sph(q, v(0.10, 0, r * 1.02), r * 0.42), 0.01);
    return m(d, 1);
}
fn legs(p: V, gap: f32, h: f32, th: f32, lean: f32) S {
    var r = m(cap(p, v(lean, h, gap), v(-0.10, 0.14, gap + 0.06), th, th * 0.62), 1);
    r = u(r, m(cap(p, v(lean, h, -gap), v(0.20, 0.14, -gap - 0.10), th, th * 0.62), 1));
    for ([_][2]f32{ .{ -0.10, gap + 0.06 }, .{ 0.20, -gap - 0.10 } }) |f| r = u(r, m(smax(ell(p, v(f[0] + 0.06, 0.06, f[1]), v(0.15, 0.085, 0.085)), -p.y, 0.01), 1));
    return r;
}

/// Ragged cloth: a wedge of straight cuts, the counterpoint to all the round ware.
fn rag(p: V, at: V, w: f32, y0: f32, y1: f32, skew: f32) S {
    const t = s.clamp((y0 - p.y) / (y0 - y1), 0, 1);
    const z = p.z - at.z - skew * t;
    const hem = y1 + 0.10 * @abs(@mod(z * 5.3 + 0.2, 1) - 0.5);
    return m(@max(@max(@abs(p.x - at.x + 0.10 * t) - 0.022, @abs(z) - w * (1 + 0.35 * t)), @max(p.y - y0, hem - p.y)) * 0.8, 4);
}

/// A 驼缸: the body is one vat that has slumped to his left and up; everything else is small. One curve, one post.
pub fn a(p: V) S {
    const q = s.rz(s.rx(p, v(-0.04, 1.00, -0.02), -0.50), v(0, 0, 0), 0.12);
    const pts = comptime s.spline(&.{ .{ 0, -0.56 }, .{ 0.20, -0.56 }, .{ 0.34, -0.34 }, .{ 0.46, 0.00 }, .{ 0.56, 0.36 }, .{ 0.50, 0.66 }, .{ 0.30, 0.84 }, .{ 0, 0.86 } });
    const vat = lathe(v(q.x * 1.12, q.y, q.z), &pts);
    var r = m(vat, 0);
    // Head: small, low, pushed out to his right
    r = u(r, m(ell(p, v(0.44, 1.38, 0.26), v(0.105, 0.135, 0.098)), 2));
    r = u(r, hat(p, v(0.38, 1.50, 0.27), 0.34, -0.34, -0.42));
    // The post: one tall flue, dead straight, slightly out of plumb with the vat
    r = u(r, m(cyl(p, v(-0.30, 1.66, 0.34), 0.105, 0.085, 0.72, 0.02), 1));
    r = u(r, m(cyl(p, v(-0.30, 2.34, 0.34), 0.125, 0.125, 0.05, 0.02), 1));
    // Broken stump, cut on the slant
    const st = s.rx(p, v(-0.42, 1.78, -0.34), -0.35);
    r = u(r, m(smax(cyl(st, v(0, 0, 0), 0.17, 0.15, 0.24, 0.02), st.y - 0.08 - 0.8 * st.z, 0.01), 1));
    // The single jewel: porcelain shoulder
    r = u(r, m(smax(ell(p, v(0.10, 1.50, -0.72), v(0.28, 0.28, 0.22)), -(p.y - 1.34 + 0.4 * (p.z + 0.74)), 0.02), 2));
    r = u(r, m(ell(p, v(0.38, 1.00, 0.02), v(0.07, 0.12, 0.10)), 3));
    // Thin arms, unequal
    r = u(r, m(cap(p, v(0.06, 1.24, 0.44), v(0.06, 0.98, 0.58), 0.085, 0.055), 0));
    r = u(r, m(cap(p, v(0.06, 0.98, 0.58), v(0.34, 0.92, 0.56), 0.055, 0.055), 1));
    r = u(r, m(cap(p, v(0.16, 1.26, -0.70), v(0.22, 0.92, -0.80), 0.075, 0.05), 0));
    r = u(r, m(cap(p, v(0.22, 0.92, -0.80), v(0.44, 0.78, -0.62), 0.05, 0.05), 1));
    r = u(r, legs(p, 0.15, 0.60, 0.115, 0.0));
    r = u(r, mill(p, 0.36, 0.57, 1.58, 1.0));
    r = u(r, rag(p, v(0.22, 0, 0.12), 0.15, 0.70, 0.22, 0.10));
    r = u(r, rag(p, v(-0.30, 0, 0.06), 0.20, 0.80, 0.14, 0.14));
    return r;
}

pub const all = [_]*const fn (V) S{&a};
