pub const std = @import("std");
pub const s = @import("sdf.zig");
pub const sk = @import("../skeleton.zig");
pub const V = s.V;
pub const S = s.S;
pub const v = s.v;
pub const m = s.m;
pub const u = s.u;
pub const su = s.su;
pub const smin = s.smin;
pub const smax = s.smax;
pub const cap = s.cap;
pub const ell = s.ell;
pub const box = s.box;
pub const cyl = s.cyl;
pub const sph = s.sph;
pub const B = sk.Bone;
pub const pi = std.math.pi;

pub const Link = struct { b: B, y: f32 = 99 };
pub const Part = struct {
    mbone: ?u8 = null,
    name: []const u8,
    f: *const fn (V) S,
    lo: V,
    hi: V,
    cell: f32 = 0.014,
    chain: []const Link,
    band: f32 = 0.06,
    fixed_blend: f32 = 0,
    mirror: bool = false,
    loose: bool = false,
    leaves: []const @import("foliage.zig").Spray = &.{},
};

pub const style = @import("../style.zig");
pub const M = style.Mat;
pub fn c(x: M) u8 {
    return @backingInt(x);
}
pub fn bone(comptime i: u8) []const Link {
    return &.{.{ .b = @fromBackingInt(@intCast(i)) }};
}
pub fn one(comptime name: []const u8, comptime f: fn (V) S, lo: V, hi: V, cell: f32) [1]Part {
    return .{.{ .name = name, .f = f, .lo = lo, .hi = hi, .cell = cell, .chain = bone(0) }};
}
pub const OneSpec = struct { name: []const u8, f: *const fn (V) S, lo: [3]f32, hi: [3]f32, cell: f32 };
pub fn singles(comptime list: []const OneSpec) [list.len][]const Part {
    var out: [list.len][]const Part = undefined;
    for (list, 0..) |it, i| out[i] = &[_]Part{.{ .name = it.name, .f = it.f, .lo = v(it.lo[0], it.lo[1], it.lo[2]), .hi = v(it.hi[0], it.hi[1], it.hi[2]), .cell = it.cell, .chain = bone(0) }};
    return out;
}
pub fn ground(r: S, p: V) S {
    return m(smax(r.d, -p.y - 0.02, 0.01), r.m);
}
pub const sat = s.sat;
pub const rxz = s.rxz;
pub fn yb(p: V, lo: f32, hi: f32) f32 {
    return @max(lo - p.y, p.y - hi);
}
pub fn radial(p: V, cx: f32, cz: f32) f32 {
    return @sqrt((p.x - cx) * (p.x - cx) + (p.z - cz) * (p.z - cz));
}

pub const Body = struct { sz: f32, hz: f32, bulk: f32 };

pub fn hand(b: Body, p: V) f32 {
    const k: f32 = b.bulk;
    const q = v(p.x / k, (p.y - 0.89) / k, (p.z - b.sz) / k);
    var d = box(q, v(0, 0.045, 0.012), v(0.058, 0.055, 0.030), 0.024);
    for (0..4) |i| {
        const x = -0.045 + @as(f32, @floatFromInt(i)) * 0.030;
        for ([_][6]f32{ .{ 0.035, 0.042, -0.030, 0.040, 0.0165, 0.016 }, .{ -0.030, 0.040, -0.042, -0.008, 0.016, 0.015 }, .{ -0.042, -0.008, -0.010, -0.032, 0.015, 0.013 } }) |sg| {
            d = smin(d, cap(q, v(x, sg[0], sg[1]), v(x, sg[2], sg[3]), sg[4], sg[5]), 0.008);
        }
    }
    d = smin(d, cap(q, v(0.055, 0.05, -0.005), v(0.075, 0.00, -0.030), 0.021, 0.016), 0.015);
    d = smin(d, cap(q, v(0.075, 0.00, -0.030), v(0.045, -0.025, -0.045), 0.016, 0.014), 0.01);
    d = smin(d, cap(q, v(0, 0.11, 0), v(0, 0.07, 0.005), 0.040, 0.040), 0.03);
    return d * k;
}
pub const Face = struct { male: bool, glow: M, mark: enum { none, seam } };
pub fn mask(fc: Face, p: V) S {
    const q = s.mirrorZ(p);
    var d = ell(p, v(-0.012, 1.875, 0), v(0.126, 0.140, 0.106));
    if (fc.male) {
        d = smin(d, box(p, v(0.050, 1.785, 0), v(0.052, 0.045, 0.060), 0.032), 0.06);
    } else {
        d = smin(d, ell(p, v(0.055, 1.785, 0), v(0.052, 0.052, 0.042)), 0.07);
    }
    d = smin(d, cap(p, v(0.112, 1.910, 0), v(0.136, 1.832, 0), 0.006, 0.012), 0.022);
    const ty: f32 = if (fc.male) -0.10 else 0.16;
    d = smin(d, cap(q, v(0.112, 1.893, 0.014), v(0.080, 1.897 + ty * 0.07, 0.080), 0.012, 0.005), 0.016);
    const z = q.z - 0.044;
    const slit = @abs(p.y - (1.866 + ty * z)) - 0.0085 * @max(0, 1 - z * z / 0.00085);
    const eye = p.x > 0.03 and @abs(z) < 0.029;
    if (eye) d += 0.010 * s.smooth(0.004, -0.004, slit);
    var r = m(d, c(.porcelain));
    if (eye and slit < 0.004) r.m = if (slit < -0.0005) c(fc.glow) else c(.lacquer);
    if (p.x > 0.06 and @abs(p.y - 1.792 + 12 * q.z * q.z) < 0.0032 and q.z < 0.017) r.m = c(.lacquer);
    switch (fc.mark) {
        .seam => {
            const zz = p.z + 0.030 + 0.012 * @sin(p.y * 90) + (p.y - 1.87) * 0.35;
            if (p.x > 0.0 and @abs(zz) < 0.0042 and p.y > 1.80) r = m(d - 0.003, c(.gold));
        },
        .none => {},
    }
    return r;
}
pub fn capeShape(p: V, w0: f32, w1: f32, y0: f32, y1: f32, x0: f32) S {
    const t = sat((y0 - p.y) / (y0 - y1));
    const half = w0 + (w1 - w0) * t;
    const a = p.z / @max(half, 0.05);
    const fold = @sin(p.z * 26 + @sin(p.y * 4) * 0.8) * 0.030 * t + @sin(p.z * 61 + 1) * 0.008 * t;
    const x = x0 - 0.10 * t + 0.10 * a * a * (1 - t * 0.5) + fold;
    const rag = 0.030 * @sin(p.z * 37) + 0.022 * @sin(p.z * 83 + 2);
    const reg = @max(@max(p.y - y0, y1 + rag - p.y), @abs(p.z) - half);
    const d = @max(@abs(p.x - x) - 0.015, reg) * 0.75;
    const border = reg > -0.032;
    const outside = p.x < x;
    return m(d, if (border) c(.gold) else if (outside) c(.silk_team) else c(.silk_ink));
}
