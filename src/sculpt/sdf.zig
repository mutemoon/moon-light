//! Signed-distance toolkit for sculpting. `S` carries distance and a material index.
const std = @import("std");
pub const V = @import("../math.zig").Vec3;

pub const S = struct { d: f32, m: u8 };

pub fn v(x: f32, y: f32, z: f32) V {
    return .init(x, y, z);
}
pub fn len(a: V) f32 {
    return @sqrt(a.dot(a));
}
pub fn clamp(x: f32, a: f32, b: f32) f32 {
    return @min(@max(x, a), b);
}
pub fn smooth(a: f32, b: f32, x: f32) f32 {
    const t = clamp((x - a) / (b - a), 0, 1);
    return t * t * (3 - 2 * t);
}
pub fn mirrorZ(p: V) V {
    return v(p.x, p.y, @abs(p.z));
}
/// Rotate `p` into the frame of something centred at `c` (inverse rotations).
pub fn rz(p: V, c: V, a: f32) V {
    const q = p.sub(c);
    const s = @sin(-a);
    const k = @cos(-a);
    return v(q.x * k - q.y * s, q.x * s + q.y * k, q.z);
}
pub fn rx(p: V, c: V, a: f32) V {
    const q = p.sub(c);
    const s = @sin(-a);
    const k = @cos(-a);
    return v(q.x, q.y * k - q.z * s, q.y * s + q.z * k);
}
pub fn ry(p: V, c: V, a: f32) V {
    const q = p.sub(c);
    const s = @sin(-a);
    const k = @cos(-a);
    return v(q.x * k + q.z * s, q.y, -q.x * s + q.z * k);
}
const O = v(0, 0, 0);

pub fn sph(p: V, c: V, r: f32) f32 {
    return len(p.sub(c)) - r;
}
pub fn ell(p: V, c: V, r: V) f32 {
    const q = p.sub(c);
    const k0 = len(v(q.x / r.x, q.y / r.y, q.z / r.z));
    const k1 = len(v(q.x / (r.x * r.x), q.y / (r.y * r.y), q.z / (r.z * r.z)));
    if (k1 < 1e-6) return -@min(r.x, @min(r.y, r.z));
    return k0 * (k0 - 1) / k1;
}
/// Capsule with linearly varying radius.
pub fn cap(p: V, a: V, b: V, ra: f32, rb: f32) f32 {
    const pa = p.sub(a);
    const ba = b.sub(a);
    const t = clamp(pa.dot(ba) / @max(ba.dot(ba), 1e-9), 0, 1);
    return len(pa.sub(ba.mul(t))) - (ra + (rb - ra) * t);
}
pub fn box(p: V, c: V, h: V, r: f32) f32 {
    const q = p.sub(c);
    const x = @abs(q.x) - h.x + r;
    const y = @abs(q.y) - h.y + r;
    const z = @abs(q.z) - h.z + r;
    return len(v(@max(x, 0), @max(y, 0), @max(z, 0))) + @min(@max(x, @max(y, z)), 0) - r;
}
/// Y-axis cylinder, optional taper (radius at bottom/top).
pub fn cyl(p: V, c: V, r0: f32, r1: f32, h: f32, rd: f32) f32 {
    const q = p.sub(c);
    const t = clamp(q.y / (2 * h) + 0.5, 0, 1);
    const x = @sqrt(q.x * q.x + q.z * q.z) - (r0 + (r1 - r0) * t) + rd;
    const y = @abs(q.y) - h + rd;
    return @min(@max(x, y), 0) + @sqrt(@max(x, 0) * @max(x, 0) + @max(y, 0) * @max(y, 0)) - rd;
}
pub fn torus(p: V, c: V, R: f32, r: f32) f32 {
    const q = p.sub(c);
    const x = @sqrt(q.x * q.x + q.z * q.z) - R;
    return @sqrt(x * x + q.y * q.y) - r;
}
/// Faceted crystal: hexagonal prism tapering to a point along +y of the local frame.
pub fn crystal(p: V, r: f32, h: f32) f32 {
    const a = std.math.atan2(p.z, p.x);
    const sec = std.math.tau / 6.0;
    const th = @mod(a, sec) - sec * 0.5;
    const rr = @sqrt(p.x * p.x + p.z * p.z) * @cos(th);
    const side = rr - r;
    const tip = (rr * h * 0.5 / r + p.y - h) * 0.85 * r / @sqrt(r * r + h * h * 0.25);
    return @max(@max(side, tip), -p.y - h * 0.2);
}
/// Distance to a closed polygon in 2D.
pub fn poly(px: f32, py: f32, pts: []const [2]f32) f32 {
    var d: f32 = 1e9;
    var s: f32 = 1;
    var j = pts.len - 1;
    for (pts, 0..) |a, i| {
        const b = pts[j];
        const ex = b[0] - a[0];
        const ey = b[1] - a[1];
        const wx = px - a[0];
        const wy = py - a[1];
        const t = clamp((wx * ex + wy * ey) / (ex * ex + ey * ey), 0, 1);
        const bx = wx - ex * t;
        const by = wy - ey * t;
        d = @min(d, bx * bx + by * by);
        const c0 = py >= a[1];
        const c1 = py < b[1];
        const c2 = ex * wy > ey * wx;
        if ((c0 and c1 and c2) or (!c0 and !c1 and !c2)) s = -s;
        j = i;
    }
    return s * @sqrt(d);
}
/// Smooth profile for solids of revolution: the first and last points sit on the axis, everything between is a Catmull-Rom curve.
pub fn spline(comptime pts: []const [2]f32) [(pts.len - 3) * 6 + 3][2]f32 {
    @setEvalBranchQuota(20000);
    const n = pts.len - 2; // interior points
    var out: [(pts.len - 3) * 6 + 3][2]f32 = undefined;
    out[0] = pts[0];
    var k: usize = 1;
    for (0..n - 1) |i| {
        const p1 = pts[i + 1];
        const p2 = pts[i + 2];
        const p0 = if (i == 0) p1 else pts[i];
        const p3 = if (i + 2 == n) p2 else pts[i + 3];
        for (0..6) |j| {
            const t = @as(f32, @floatFromInt(j)) / 6.0;
            for (0..2) |c| out[k][c] = 0.5 * (2 * p1[c] + (p2[c] - p0[c]) * t + (2 * p0[c] - 5 * p1[c] + 4 * p2[c] - p3[c]) * t * t + (3 * p1[c] - p0[c] - 3 * p2[c] + p3[c]) * t * t * t);
            k += 1;
        }
    }
    out[k] = pts[n];
    out[k + 1] = pts[pts.len - 1];
    return out;
}
/// Extrude a 2D distance to half-thickness `h`, bevelled like a blade: thins toward the outline.
pub fn bevel(d2: f32, z: f32, h: f32, slope: f32) f32 {
    const thick = @min(h, -d2 * slope);
    return @max(d2, (@abs(z) - thick) / @sqrt(1 + slope * slope));
}
pub fn smin(a: f32, b: f32, k: f32) f32 {
    const h = @max(k - @abs(a - b), 0) / k;
    return @min(a, b) - h * h * k * 0.25;
}
pub fn smax(a: f32, b: f32, k: f32) f32 {
    return -smin(-a, -b, k);
}
pub fn u(a: S, b: S) S {
    return if (a.d < b.d) a else b;
}
pub fn su(a: S, b: S, k: f32) S {
    return .{ .d = smin(a.d, b.d, k), .m = if (a.d < b.d) a.m else b.m };
}
pub fn m(d: f32, mat: u8) S {
    return .{ .d = d, .m = mat };
}

pub const PlateOpt = struct { off: f32, base: u8, trim: u8, w: f32 = 0.02, raise: f32 = 0.010, inlay: f32 = 0.018 };
/// Armour fitted over `body`, cut by `region` (<0 inside), with a raised trim and an engraved line.
pub fn plate(body: f32, region: f32, o: PlateOpt) S {
    const tr = smooth(-o.w - 0.007, -o.w + 0.007, region);
    const line = @max(0, 1 - @abs(region + o.w + o.inlay) / 0.010);
    const off = o.off + o.raise * tr - 0.006 * line;
    return .{ .d = smax(body - off, region, 0.012), .m = if (tr > 0.5) o.trim else o.base };
}
/// Layered noise for stone/cloth displacement.
pub fn hash(x: f32, y: f32, z: f32) f32 {
    const s = @sin(x * 127.1 + y * 311.7 + z * 74.7) * 43758.547;
    return s - @floor(s);
}
pub fn noise(p: V, f: f32) f32 {
    const q = p.mul(f);
    const i = v(@floor(q.x), @floor(q.y), @floor(q.z));
    const t = v(smooth(0, 1, q.x - i.x), smooth(0, 1, q.y - i.y), smooth(0, 1, q.z - i.z));
    var r: f32 = 0;
    for (0..8) |k| {
        const a: f32 = @floatFromInt(k & 1);
        const b: f32 = @floatFromInt(k >> 1 & 1);
        const c: f32 = @floatFromInt(k >> 2 & 1);
        r += hash(i.x + a, i.y + b, i.z + c) * (if (a > 0) t.x else 1 - t.x) * (if (b > 0) t.y else 1 - t.y) * (if (c > 0) t.z else 1 - t.z);
    }
    return r - 0.5;
}
/// Flat-faceted chiselled rock displacement.
pub fn chisel(p: V, f: f32) f32 {
    const q = p.mul(f);
    var best: f32 = 9;
    const bx = @floor(q.x);
    const by = @floor(q.y);
    const bz = @floor(q.z);
    var second: f32 = 9;
    for (0..27) |k| {
        const cx = bx + @as(f32, @floatFromInt(k % 3)) - 1;
        const cy = by + @as(f32, @floatFromInt(k / 3 % 3)) - 1;
        const cz = bz + @as(f32, @floatFromInt(k / 9)) - 1;
        const o = v(cx + hash(cx, cy, cz), cy + hash(cy, cz, cx), cz + hash(cz, cx, cy));
        const d = len(q.sub(o));
        if (d < best) {
            second = best;
            best = d;
        } else second = @min(second, d);
    }
    return second - best; // 0 on cracks
}
