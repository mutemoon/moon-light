const s = @import("sdf.zig");
const V = s.V;
const S = s.S;
const v = s.v;
const m = s.m;
const u = s.u;
const cap = s.cap;
const ell = s.ell;

fn lathe(q: V, pts: []const [2]f32) f32 {
    return s.poly(s.rxz(q), q.y, pts);
}
const vase = s.spline(&.{ .{ 0, 0 }, .{ 0.10, 0 }, .{ 0.13, 0.12 }, .{ 0.21, 0.42 }, .{ 0.27, 0.62 }, .{ 0.20, 0.72 }, .{ 0.075, 0.76 }, .{ 0.08, 0.80 }, .{ 0, 0.80 } });
fn body(p: V, foot: V, pitch: f32, twist: f32, k: f32) S {
    const q = s.ry(s.rz(p, foot, -pitch), v(0, 0, 0), twist);
    return m(lathe(v(q.x * 1.18, q.y, q.z).mul(1 / k), &vase) * k * 0.85, 0);
}
fn blade(p: V, a: V, b: V, w: f32) S {
    const side = b.sub(a).norm().cross(v(0, 1, 0)).norm();
    return m(@max(cap(p, a, b, w, w * 0.25), @abs(p.sub(a).dot(side)) - 0.012), 2);
}
fn stick(p: V, a: V, b: V) S {
    return u(m(cap(p, a, b, 0.035, 0.028), 1), m(s.sph(p, b, 0.045), 3));
}
fn legs(p: V, hip: f32, crouch: f32, gap_l: f32, gap_r: f32, stride: f32) S {
    const kl = v(0.16 * crouch + stride, hip * (0.52 - 0.12 * crouch), -gap_l);
    const kr = v(0.20 * crouch - stride * 0.6, hip * (0.55 - 0.14 * crouch), gap_r);
    const fl = v(stride - 0.05, 0.05, -gap_l - 0.04);
    const fr = v(-stride * 0.6 + 0.02, 0.05, gap_r + 0.02);
    var r = m(s.minCaps(p, &.{ .{ 0, hip, -0.08, kl.x, kl.y, kl.z, 0.075, 0.05 }, .{ kl.x, kl.y, kl.z, fl.x, fl.y, fl.z, 0.05, 0.03 }, .{ 0, hip, 0.08, kr.x, kr.y, kr.z, 0.07, 0.048 }, .{ kr.x, kr.y, kr.z, fr.x, fr.y, fr.z, 0.048, 0.03 } }), 0);
    for ([_]V{ v(fl.x, 0.03, fl.z), v(fr.x, 0.03, fr.z) }) |f| {
        r = u(r, m(s.minCaps(p, &.{ .{ f.x, f.y, f.z, f.x + 0.17, f.y - 0.01, f.z + 0.05, 0.024, 0.014 }, .{ f.x, f.y, f.z, f.x + 0.15, f.y - 0.01, f.z - 0.06, 0.022, 0.012 }, .{ f.x, f.y, f.z, f.x - 0.09, f.y - 0.01, f.z, 0.02, 0.012 } }), 1));
    }
    return r;
}
fn sash(p: V, a: V, len: f32, drop: f32, w: f32, sway: f32) S {
    const t = s.clamp((a.x - p.x) / len, 0, 1);
    const q = p.sub(a.add(v(-len * t, -drop * t * t, sway * @sin(t * 3.2))));
    return m(@max(@max(@abs(q.y) - 0.012, @abs(q.z) - w * (0.6 + 0.8 * t)), @max(p.x - a.x, a.x - len - p.x)) * 0.8, 4);
}
fn head(p: V, c: V, r: f32, tilt: f32) S {
    const q = s.rz(p, c, tilt);
    const mask = s.smax(ell(q, v(0.02, 0, -0.01), v(r * 1.02, r * 1.2, r * 0.92)), q.z + 0.01 + 0.012 * @sin(q.y * 60), 0.004);
    return u(u(m(ell(q, v(0, 0, 0), v(r * 0.95, r * 1.15, r * 0.85)), 0), m(mask, 2)), m(ell(q, v(r * 0.92, r * 0.18, -r * 0.35), v(0.012, 0.01, 0.03)), 3));
}
fn pose(p: V, foot: V, pitch: f32, twist: f32, bk: f32, hc: V, hr: f32, ht: f32, hip: f32, cr: f32, gl: f32, gr: f32, st: f32, sa: V, sl: f32, sd: f32, sw: f32, sy: f32, ex: [4]V, ba: V, bb: V, bw: f32, sta: V, stb: V) S {
    var r = u(u(body(p, foot, pitch, twist, bk), head(p, hc, hr, ht)), legs(p, hip, cr, gl, gr, st));
    r = u(u(u(r, m(cap(p, ex[0], ex[1], 0.05, 0.04), 0)), blade(p, ba, bb, bw)), m(cap(p, ex[2], ex[3], 0.045, 0.035), 0));
    return u(u(r, stick(p, sta, stb)), sash(p, sa, sl, sd, sw, sy));
}

pub fn lean(p: V) S {
    return pose(p, v(-0.02, 0.70, 0), 0.62, 0.15, 1.0, v(0.62, 1.38, 0.04), 0.13, -0.35, 0.74, 1.0, 0.12, 0.12, 0.18, v(0.0, 0.86, 0.04), 1.05, 0.30, 0.06, 0.10, .{ v(0.36, 1.22, 0.24), v(0.48, 0.98, 0.34), v(0.30, 1.26, -0.22), v(-0.06, 1.08, -0.42) }, v(0.52, 0.96, 0.36), v(-0.42, 1.02, 0.40), 0.05, v(-0.20, 0.95, -0.06), v(0.30, 1.62, -0.14));
}
pub fn coil(p: V) S {
    return pose(p, v(-0.08, 0.48, 0), 0.38, -0.2, 1.12, v(0.38, 1.30, -0.06), 0.12, -0.15, 0.50, 1.6, 0.20, 0.14, 0.22, v(-0.12, 0.70, -0.04), 0.70, 0.10, 0.11, -0.08, .{ v(0.26, 1.06, 0.30), v(0.42, 0.70, 0.40), v(0.20, 1.10, -0.26), v(0.40, 0.50, -0.30) }, v(0.44, 0.68, 0.42), v(1.10, 0.04, 0.50), 0.045, v(-0.26, 0.72, 0.02), v(-0.30, 1.92, 0.06));
}
pub fn tall(p: V) S {
    var r = u(body(p, v(0.0, 0.86, 0), 0.18, 0.4, 1.0), m(cap(p, v(0.10, 1.58, 0.0), v(0.18, 1.76, -0.08), 0.05, 0.045), 0));
    r = u(u(r, head(p, v(0.24, 1.86, -0.10), 0.12, 0.25)), legs(p, 0.88, 0.3, 0.10, 0.10, 0.10));
    r = u(u(u(r, m(cap(p, v(0.10, 1.40, 0.24), v(0.10, 1.66, 0.36), 0.045, 0.04), 0)), blade(p, v(0.12, 1.70, 0.36), v(-0.70, 2.30, 0.30), 0.05)), m(cap(p, v(0.10, 1.40, -0.22), v(0.24, 1.04, -0.34), 0.045, 0.035), 0));
    return u(u(r, stick(p, v(0.18, 0.80, -0.24), v(-0.46, 0.56, -0.30))), sash(p, v(0.12, 1.62, 0.06), 1.10, 0.70, 0.07, 0.16));
}

pub const all = [_]*const fn (V) S{ &lean, &coil, &tall };
