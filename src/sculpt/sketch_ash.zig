//! Silhouette stage for 隙 (chosen: A 前倾, 2026-11-27). Big masses only; `m` is a value block: 0 base, 1 dark, 2 light, 3 spark, 4 team.
//! Fixed across all three: a thin 梅瓶 torso (small mouth, full shoulder, narrow foot), one long single-edged blade, a half-burnt stick on the back, one trailing sash.
const std = @import("std");
const s = @import("sdf.zig");
const V = s.V;
const S = s.S;
const v = s.v;
const m = s.m;
const u = s.u;
const cap = s.cap;
const ell = s.ell;
const cyl = s.cyl;
const smax = s.smax;
fn rxz(p: V) f32 {
    return @sqrt(p.x * p.x + p.z * p.z);
}
fn lathe(q: V, pts: []const [2]f32) f32 {
    return s.poly(rxz(q), q.y, pts);
}
/// The vase body in its own frame (foot at y=0, mouth at y=0.78): a fat shoulder high up, a pinched foot.
const vase = s.spline(&.{ .{ 0, 0 }, .{ 0.10, 0 }, .{ 0.13, 0.12 }, .{ 0.21, 0.42 }, .{ 0.27, 0.62 }, .{ 0.20, 0.72 }, .{ 0.075, 0.76 }, .{ 0.08, 0.80 }, .{ 0, 0.80 } });
fn body(p: V, foot: V, pitch: f32, twist: f32, k: f32) S {
    const q = s.ry(s.rz(p, foot, -pitch), v(0, 0, 0), twist);
    return m(lathe(v(q.x * 1.18, q.y, q.z).mul(1 / k), &vase) * k * 0.85, 0);
}
/// Flat single-edged blade from `a` to `b`, the edge on the side of `up`.
fn blade(p: V, a: V, b: V, w: f32) S {
    const d = cap(p, a, b, w, w * 0.25);
    // squash across: a blade, not a rod
    const t = b.sub(a).norm();
    const side = t.cross(v(0, 1, 0)).norm();
    const across = @abs(p.sub(a).dot(side));
    return m(@max(d, across - 0.012), 2);
}
fn stick(p: V, a: V, b: V) S {
    var r = m(cap(p, a, b, 0.035, 0.028), 1);
    r = u(r, m(s.sph(p, b, 0.045), 3)); // the charred end still glows
    return r;
}
/// Bird-leg pair: thin shins, long splayed toes; `crouch` folds the knees forward.
fn legs(p: V, hip: f32, crouch: f32, gap_l: f32, gap_r: f32, stride: f32) S {
    const knee_l = v(0.16 * crouch + stride, hip * (0.52 - 0.12 * crouch), -gap_l);
    const knee_r = v(0.20 * crouch - stride * 0.6, hip * (0.55 - 0.14 * crouch), gap_r);
    var r = m(cap(p, v(0, hip, -0.08), knee_l, 0.075, 0.05), 0);
    r = u(r, m(cap(p, knee_l, v(stride - 0.05, 0.05, -gap_l - 0.04), 0.05, 0.03), 0));
    r = u(r, m(cap(p, v(0, hip, 0.08), knee_r, 0.07, 0.048), 0));
    r = u(r, m(cap(p, knee_r, v(-stride * 0.6 + 0.02, 0.05, gap_r + 0.02), 0.048, 0.03), 0));
    // toes: three long, one back
    for ([_]V{ v(stride - 0.05, 0.03, -gap_l - 0.04), v(-stride * 0.6 + 0.02, 0.03, gap_r + 0.02) }) |f| {
        r = u(r, m(cap(p, f, f.add(v(0.17, -0.01, 0.05)), 0.024, 0.014), 1));
        r = u(r, m(cap(p, f, f.add(v(0.15, -0.01, -0.06)), 0.022, 0.012), 1));
        r = u(r, m(cap(p, f, f.add(v(-0.09, -0.01, 0.0)), 0.02, 0.012), 1));
    }
    return r;
}
/// A sash from `a` streaming back and down, widening and fraying as it goes.
fn sash(p: V, a: V, len: f32, drop: f32, w: f32, sway: f32) S {
    const t = s.clamp((a.x - p.x) / len, 0, 1);
    const c = a.add(v(-len * t, -drop * t * t, sway * @sin(t * 3.2)));
    const q = p.sub(c);
    const ww = w * (0.6 + 0.8 * t);
    const d = @max(@max(@abs(q.y) - 0.012, @abs(q.z) - ww), @max(p.x - a.x, a.x - len - p.x));
    return m(d * 0.8, 4);
}
fn head(p: V, c: V, r: f32, tilt: f32) S {
    const q = s.rz(p, c, tilt);
    var h = m(ell(q, v(0, 0, 0), v(r * 0.95, r * 1.15, r * 0.85)), 0);
    // half mask on his left only (-z), its edge a broken line
    const mask = smax(ell(q, v(0.02, 0, -0.01), v(r * 1.02, r * 1.2, r * 0.92)), q.z + 0.01 + 0.012 * @sin(q.y * 60), 0.004);
    h = u(h, m(mask, 2));
    h = u(h, m(ell(q, v(r * 0.92, r * 0.18, -r * 0.35), v(0.012, 0.01, 0.03)), 3)); // the one eye slit
    return h;
}

/// A: 前倾 — the vase pitched hard forward like a sprinter off the blocks; blade reversed along the right forearm, tip back past the hip.
pub fn lean(p: V) S {
    var r = body(p, v(-0.02, 0.70, 0), 0.62, 0.15, 1.0);
    r = u(r, head(p, v(0.62, 1.38, 0.04), 0.13, -0.35));
    r = u(r, legs(p, 0.74, 1.0, 0.12, 0.12, 0.18));
    // right arm forward, hand low; blade lies back along the forearm
    r = u(r, m(cap(p, v(0.36, 1.22, 0.24), v(0.48, 0.98, 0.34), 0.05, 0.04), 0));
    r = u(r, blade(p, v(0.52, 0.96, 0.36), v(-0.42, 1.02, 0.40), 0.05));
    // left arm flung back for balance
    r = u(r, m(cap(p, v(0.30, 1.26, -0.22), v(-0.06, 1.08, -0.42), 0.045, 0.035), 0));
    r = u(r, stick(p, v(-0.20, 0.95, -0.06), v(0.30, 1.62, -0.14)));
    r = u(r, sash(p, v(0.0, 0.86, 0.04), 1.05, 0.30, 0.06, 0.10));
    return r;
}

/// B: 蹲伏 — low and coiled, the full shoulder swollen to the one exaggeration; the blade drags its tip on the ground ahead; the stick stands bolt upright.
pub fn coil(p: V) S {
    var r = body(p, v(-0.08, 0.48, 0), 0.38, -0.2, 1.12);
    r = u(r, head(p, v(0.38, 1.30, -0.06), 0.12, -0.15));
    r = u(r, legs(p, 0.50, 1.6, 0.20, 0.14, 0.22));
    r = u(r, m(cap(p, v(0.26, 1.06, 0.30), v(0.42, 0.70, 0.40), 0.05, 0.04), 0));
    r = u(r, blade(p, v(0.44, 0.68, 0.42), v(1.10, 0.04, 0.50), 0.045));
    r = u(r, m(cap(p, v(0.20, 1.10, -0.26), v(0.40, 0.50, -0.30), 0.045, 0.035), 0));
    r = u(r, stick(p, v(-0.26, 0.72, 0.02), v(-0.30, 1.92, 0.06)));
    r = u(r, sash(p, v(-0.12, 0.70, -0.04), 0.70, 0.10, 0.11, -0.08));
    return r;
}

/// C: 高挑 — tall and upright, the long neck cocked to one side; the blade rides high over the right shoulder; the sash streams from the throat like a scarf; the stick hangs at the hip like a scabbard.
pub fn tall(p: V) S {
    var r = body(p, v(0.0, 0.86, 0), 0.18, 0.4, 1.0);
    r = u(r, m(cap(p, v(0.10, 1.58, 0.0), v(0.18, 1.76, -0.08), 0.05, 0.045), 0)); // long neck
    r = u(r, head(p, v(0.24, 1.86, -0.10), 0.12, 0.25));
    r = u(r, legs(p, 0.88, 0.3, 0.10, 0.10, 0.10));
    r = u(r, m(cap(p, v(0.10, 1.40, 0.24), v(0.10, 1.66, 0.36), 0.045, 0.04), 0));
    r = u(r, blade(p, v(0.12, 1.70, 0.36), v(-0.70, 2.30, 0.30), 0.05));
    r = u(r, m(cap(p, v(0.10, 1.40, -0.22), v(0.24, 1.04, -0.34), 0.045, 0.035), 0));
    r = u(r, stick(p, v(0.18, 0.80, -0.24), v(-0.46, 0.56, -0.30)));
    r = u(r, sash(p, v(0.12, 1.62, 0.06), 1.10, 0.70, 0.07, 0.16));
    return r;
}

pub const all = [_]*const fn (V) S{ &lean, &coil, &tall };
