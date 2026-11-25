//! What grows and rots: undergrowth, trees, dead wood, water plants. Short things only on open ground (docs/art.md 地图).
const std = @import("std");
const s = @import("sdf.zig");
const style = @import("../style.zig");
const H = @import("anatomy.zig");
const Part = H.Part;
const V = s.V;
const S = s.S;
const v = s.v;
const m = s.m;
const u = s.u;
const smin = s.smin;
const smax = s.smax;
const cap = s.cap;
const ell = s.ell;
fn c(x: style.Mat) u8 {
    return @intFromEnum(x);
}
fn fi(i: usize) f32 {
    return @floatFromInt(i);
}
const root: []const H.Link = &.{.{ .b = @enumFromInt(0) }};

/// Broadleaf crown: many small tilted leaf clumps on a lopsided shell, gaps between them showing the dark inside.
fn crown(p: V, at: V, r: V, f: f32, salt: f32) S {
    const q = p.sub(at);
    const w = p.add(v(salt, salt * 0.7, -salt));
    const body = ell(q, v(0, 0, 0), r) - s.noise(w, 1.5) * 0.34 * r.x;
    const clump = s.chisel(w.add(v(0, p.y * 0.25, 0)), f);
    const d = smax(body + s.smooth(0.42, 0.0, clump) * 0.17 - 0.04, -q.y - r.y * 0.45, 0.10);
    const lit_ = q.y + s.noise(w, 3.1) * 0.5 > r.y * 0.30;
    return m(d * 0.7, if (lit_) c(.leaf_hi) else c(.leaf));
}
/// Old broadleaf: the trunk leans out, forks once, one big crown and two that got the leftovers.
fn oak(p: V) S {
    var t = cap(p, v(0, -0.1, 0), v(-0.22, 0.75, 0.10), 0.30, 0.19);
    t = smin(t, cap(p, v(-0.22, 0.75, 0.10), v(0.34, 1.75, -0.02), 0.18, 0.11), 0.10);
    t = smin(t, cap(p, v(-0.20, 0.8, 0.10), v(-0.95, 1.40, 0.30), 0.12, 0.06), 0.08);
    for ([_][3]f32{ .{ 0.3, 0.62, 0.11 }, .{ 2.1, 0.48, 0.09 }, .{ 4.4, 0.74, 0.12 } }) |k| t = smin(t, cap(p, v(0, 0.16, 0), v(@cos(k[0]) * k[1], -0.06, @sin(k[0]) * k[1]), k[2], 0.04), 0.10);
    var r = m(t + 0.03 * s.noise(p, 6), c(.bough));
    r = u(r, crown(p, v(0.36, 2.10, -0.05), v(1.10, 0.74, 0.98), 2.5, 1));
    r = u(r, crown(p, v(-1.02, 1.58, 0.36), v(0.60, 0.40, 0.54), 2.9, 6));
    return u(r, crown(p, v(0.50, 1.45, 0.92), v(0.42, 0.28, 0.40), 3.2, 11));
}
/// Slender young tree: three storeys that shrink fast, each slipped off the axis.
fn sapling(p: V) S {
    var t = cap(p, v(0, -0.1, 0), v(0.10, 1.1, 0.04), 0.10, 0.07);
    t = smin(t, cap(p, v(0.10, 1.1, 0.04), v(-0.04, 2.5, 0.0), 0.07, 0.03), 0.05);
    var r = m(t, c(.bough));
    r = u(r, crown(p, v(0.14, 1.15, 0.05), v(0.66, 0.44, 0.60), 3.0, 3));
    r = u(r, crown(p, v(-0.10, 1.85, -0.06), v(0.46, 0.44, 0.42), 3.3, 8));
    return u(r, crown(p, v(0.02, 2.42, 0.03), v(0.24, 0.34, 0.24), 3.6, 14));
}
/// Dead pine, struck once: bare spar, broken top, all the branches on the lee side.
fn snag(p: V) S {
    var t = cap(p, v(0, -0.1, 0), v(0.16, 1.2, -0.05), 0.24, 0.17);
    t = smin(t, cap(p, v(0.16, 1.2, -0.05), v(0.02, 2.5, 0.05), 0.17, 0.10), 0.06);
    t = smax(t, p.y - 2.3 - 0.9 * p.x - 0.5 * s.noise(p, 4), 0.02);
    t = smin(t, cap(p, v(0.14, 1.1, 0), v(0.85, 1.62, 0.22), 0.09, 0.03), 0.04);
    t = smin(t, cap(p, v(0.62, 1.44, 0.15), v(0.72, 1.95, 0.45), 0.045, 0.03), 0.03);
    t = smin(t, cap(p, v(0.08, 1.7, 0), v(0.52, 2.0, -0.42), 0.07, 0.03), 0.04);
    t = smin(t, cap(p, v(0, 0.12, 0), v(-0.55, -0.06, 0.35), 0.12, 0.04), 0.08);
    const bark = m(t + 0.03 * s.noise(v(p.x, p.y * 0.3, p.z), 9), if (s.noise(p, 1.6) > 0.12) c(.hemp) else c(.bough));
    return u(bark, m(ell(p, v(0.04, 0.3, 0.16), v(0.20, 0.34, 0.14)) + s.noise(p, 5) * 0.1, c(.sward)));
}
/// Fallen trunk, hollow at the thick end, moss along the top.
fn log(p: V) S {
    const a = v(-1.15, 0.20, 0.12);
    const b = v(1.10, 0.13, -0.10);
    var t = cap(p, a, b, 0.29, 0.17) + 0.025 * @sin(std.math.atan2(p.y - 0.18, p.z) * 9 + p.x) + s.noise(p, 4) * 0.05;
    t = smax(t, -1.12 - p.x + 0.25 * s.noise(p, 4), 0.02);
    t = smax(t, -cap(p, v(-1.4, 0.20, 0.12), v(-0.55, 0.19, 0.08), 0.20, 0.10), 0.02);
    t = smin(t, cap(p, v(0.35, 0.2, 0), v(0.62, 0.62, 0.30), 0.075, 0.04), 0.03);
    const mossy = p.y > 0.28 + 0.4 * s.noise(p, 2.4);
    var r = m(t, if (mossy) c(.sward) else c(.bough));
    for ([_][4]f32{ .{ -0.4, 0.36, 0.22, 0.13 }, .{ -0.22, 0.32, 0.27, 0.08 }, .{ 0.75, 0.26, 0.12, 0.06 } }) |k| r = u(r, m(smax(ell(p, v(k[0], k[1], k[2]), v(k[3], k[3] * 0.55, k[3])), k[1] - 0.02 - p.y, 0.02), c(.fungus)));
    return m(smax(r.d, -p.y - 0.08, 0.02), r.m);
}
/// A stump split on one side, roots unequal.
fn stump(p: V) S {
    var t = cap(p, v(0, -0.1, 0), v(0.05, 0.52, 0.02), 0.40, 0.32);
    for ([_][3]f32{ .{ 0.2, 0.95, 0.16 }, .{ 1.9, 0.60, 0.11 }, .{ 3.1, 0.72, 0.13 }, .{ 4.9, 0.55, 0.09 } }) |k| t = smin(t, cap(p, v(0, 0.14, 0), v(@cos(k[0]) * k[1], -0.08, @sin(k[0]) * k[1]), k[2], 0.05), 0.12);
    t = smax(t, p.y - 0.46 - 0.35 * p.x - 0.2 * s.noise(p, 3), 0.02);
    t = smax(t, -ell(p, v(0.12, 0.62, 0), v(0.20, 0.34, 0.16)), 0.03);
    const top = p.y > 0.36 + 0.35 * p.x + 0.1 * s.noise(p, 5) and @abs(p.x) + @abs(p.z) < 0.42;
    var r = m(t + 0.02 * @sin(std.math.atan2(p.z, p.x) * 11), if (top) c(.hemp) else if (s.noise(p, 2.0) > 0.08) c(.sward) else c(.bough));
    for ([_][4]f32{ .{ 0.46, 0.14, 0.34, 0.11 }, .{ 0.60, 0.10, 0.18, 0.07 }, .{ 0.38, 0.09, 0.52, 0.05 } }) |k| {
        r = u(r, m(cap(p, v(k[0], -0.05, k[2]), v(k[0], k[1], k[2]), 0.035, 0.035), c(.silk_pale)));
        r = u(r, m(smax(ell(p, v(k[0], k[1], k[2]), v(k[3], k[3] * 0.8, k[3])), k[1] - p.y, 0.02), c(.fungus)));
    }
    return m(smax(r.d, -p.y - 0.08, 0.02), r.m);
}
/// Low sward: short splayed blades in two uneven tufts. Never tall enough to pass for brush.
fn grass(p: V) S {
    var d: f32 = 9;
    for (0..10) |i| {
        const k = s.hash(fi(i), 5, 2);
        const a = fi(i) * 2.4 + k;
        const far = i >= 7;
        const o = if (far) v(0.30 + 0.07 * @cos(a), 0, 0.18 + 0.07 * @sin(a)) else v(@cos(a) * 0.14 * k, 0, @sin(a) * 0.14 * k);
        const h = (0.14 + 0.22 * s.hash(fi(i), 8, 6)) * @as(f32, if (far) 0.6 else 1);
        const bend = v(@cos(a) * h * 0.30, h * 0.7, @sin(a) * h * 0.30);
        d = @min(d, cap(p, o, o.add(bend), 0.045, 0.040));
        d = @min(d, cap(p, o.add(bend), o.add(v(@cos(a) * h * 0.95 + 0.04, h, @sin(a) * h * 0.95)), 0.040, 0.018));
    }
    return m(d, if (p.y > 0.14 + 0.1 * s.noise(p, 5)) c(.blade) else c(.sward));
}
/// Fern: arching fronds of unequal reach, one side missing.
fn fern(p: V) S {
    var d: f32 = 9;
    var tip: f32 = 0;
    for ([_][3]f32{ .{ 0.1, 0.92, 0.46 }, .{ 0.95, 0.66, 0.40 }, .{ 1.75, 0.80, 0.34 }, .{ 2.7, 0.52, 0.44 }, .{ 3.5, 0.74, 0.30 }, .{ 5.4, 0.60, 0.48 }, .{ 4.5, 0.34, 0.36 } }) |k| {
        const x = p.x * @cos(k[0]) + p.z * @sin(k[0]);
        const z = -p.x * @sin(k[0]) + p.z * @cos(k[0]);
        const t = s.clamp(x / k[1], 0, 1);
        const y = k[2] * (1 - (t * 1.35 - 0.8) * (t * 1.35 - 0.8) / 0.64);
        const wide = 0.17 * (1 - t * 0.85) * s.smooth(0.02, 0.22, t);
        const teeth = 0.5 + 0.5 * @sin(x * 46 - @abs(z) * 16);
        const blade = @max(@max(@abs(z) - wide * (0.70 + 0.30 * teeth) - 0.026, @abs(p.y - y + @abs(z) * 0.5) - 0.036), @max(x - k[1], -x));
        if (blade < d) tip = t;
        d = @min(d, blade);
    }
    return m(d * 0.6, if (tip > 0.45) c(.blade) else c(.leaf_hi));
}
/// Moon-bells: a low cushion, stems all leaning to one side, one flower much larger.
fn bloom(p: V) S {
    var r = m(smax(ell(p, v(-0.04, 0.02, 0), v(0.36, 0.16, 0.28)) + s.smooth(0.4, 0, s.chisel(p, 7)) * 0.04 - s.noise(p, 6) * 0.06, -p.y - 0.03, 0.02) * 0.7, c(.sward));
    for ([_][4]f32{ .{ 0.16, 0.40, 0.05, 0.095 }, .{ -0.10, 0.31, 0.16, 0.06 }, .{ 0.02, 0.27, -0.18, 0.055 }, .{ 0.31, 0.24, -0.08, 0.04 }, .{ -0.26, 0.20, -0.05, 0.035 } }) |k| {
        const o = v(k[0], k[1], k[2]);
        r = u(r, m(cap(p, v(k[0] * 0.5 - 0.05, 0, k[2] * 0.6), o, 0.022, 0.018), c(.sward)));
        const q = p.sub(o);
        r = u(r, m(smax(ell(q, v(0, -0.01, 0), v(k[3], k[3] * 0.9, k[3])), q.y - 0.5 * k[3], 0.01), c(.petal)));
    }
    return r;
}
/// Ivy curtain: hangs from the origin down a wall facing +x; ragged hem, thick on one side.
fn vine(p: V) S {
    const z = p.z + 0.10 * s.noise(v(0, p.y, 3), 2.2);
    const hem = -0.55 - 0.95 * s.smooth(0.55, -0.1, @abs(z + 0.22)) - 0.25 * @sin(z * 9.0 + 1.0);
    const clump = s.smooth(0.45, 0.0, s.chisel(p, 5.2)) * 0.10;
    var d = ell(p, v(-0.05, -0.02, 0), v(0.36, 0.17, 0.75)) + clump;
    const sheet = @max(@max(@abs(p.x - 0.10 + 0.10 * p.y) - 0.10 + clump, @abs(z) - 0.62 - 0.12 * p.y), @max(p.y - 0.02, hem - p.y));
    const holes = s.noise(p.add(v(4, 2, 9)), 2.6) - 0.16 + 0.12 * p.y;
    d = smin(d, smax(sheet, holes, 0.05), 0.06);
    return m(d * 0.65, if (s.noise(p, 2.2) > 0.02) c(.leaf_hi) else c(.leaf));
}
/// Water pads: one wide, the rest crowd its lee side; a single closed bud.
fn lily(p: V) S {
    var r = m(9, c(.sward));
    for ([_][4]f32{ .{ 0, 0, 0.42, 0.6 }, .{ 0.62, 0.22, 0.25, 2.8 }, .{ 0.44, -0.40, 0.17, 4.0 }, .{ -0.30, 0.62, 0.20, 5.2 }, .{ 0.92, -0.18, 0.10, 1.0 } }, 0..) |k, i| {
        const q = p.sub(v(k[0], 0.02, k[1]));
        const rr = @sqrt(q.x * q.x + q.z * q.z);
        const da = @abs(@mod(std.math.atan2(q.z, q.x) - k[3] + std.math.pi, std.math.tau) - std.math.pi);
        var d = @max(rr - k[2], @abs(q.y - s.smooth(k[2] * 0.6, k[2], rr) * 0.03) - 0.052);
        d = @max(d, (0.26 - da) * rr);
        r = u(r, m(d * 0.8, if (i == 0 or i == 3) c(.leaf_hi) else c(.sward)));
    }
    r = u(r, m(ell(p, v(0.28, 0.12, 0.10), v(0.085, 0.13, 0.085)), c(.petal)));
    return r;
}
/// Water-edge rush: thin, few, kinked; seed heads on two.
fn rush(p: V) S {
    var r = m(9, c(.reed));
    for ([_][4]f32{ .{ 0, 0, 0.78, 0.3 }, .{ 0.12, 0.06, 0.58, 1.1 }, .{ -0.10, 0.10, 0.44, 2.6 }, .{ 0.06, -0.14, 0.66, 5.0 }, .{ -0.16, -0.06, 0.30, 3.8 }, .{ 0.24, -0.04, 0.26, 0.0 } }, 0..) |k, i| {
        const o = v(k[0], -0.1, k[1]);
        const t = v(k[0] + 0.16 * k[2] * @cos(k[3]) + 0.06, k[2], k[1] + 0.16 * k[2] * @sin(k[3]));
        r = u(r, m(cap(p, o, t, 0.030, 0.020), c(.blade)));
        if (i == 0 or i == 3) r = u(r, m(cap(p, t.add(v(0, -0.02, 0)), t.add(v(0.01, 0.15, 0)), 0.045, 0.036), c(.bough)));
    }
    return r;
}
/// River stones: one big, worn, the rest huddle.
fn pebbles(p: V) S {
    var d: f32 = 9;
    for ([_][5]f32{ .{ 0, 0, 0.34, 0.17, 0.4 }, .{ 0.42, 0.16, 0.20, 0.10, 1.4 }, .{ 0.26, -0.34, 0.15, 0.09, 2.2 }, .{ -0.40, 0.22, 0.12, 0.06, 0.1 }, .{ 0.62, -0.08, 0.08, 0.05, 0.9 }, .{ -0.28, -0.30, 0.07, 0.05, 2.9 } }) |k| {
        const q = s.ry(p, v(k[0], k[3] * 0.4, k[1]), k[4]);
        d = @min(d, ell(q, v(0, 0, 0), v(k[2], k[3], k[2] * 0.72)) + s.noise(p, 5) * 0.04);
    }
    return m(smax(d * 0.85, -p.y - 0.05, 0.02), if (p.y > 0.11 + 0.2 * s.noise(p, 3)) c(.stone) else c(.grit));
}
/// Roots that came down the wall looking for soil: origin at the foot, wall behind -x.
fn roots(p: V) S {
    var t: f32 = 9;
    for ([_][5]f32{ .{ -0.1, 0.95, 0.75, 0.10, 0.12 }, .{ 0.30, 0.60, 0.40, 0.42, 0.08 }, .{ -0.42, 0.80, 0.48, -0.55, 0.09 }, .{ 0.10, 0.50, 1.05, -0.12, 0.06 } }) |k| {
        const a = v(-0.35, k[1], k[0]);
        const b = v(0.10, 0.18, k[0] * 0.8 + k[3] * 0.3);
        t = smin(t, cap(p, a, b, k[4] * 0.8, k[4]), 0.06);
        t = smin(t, cap(p, b, v(k[2], -0.05, k[0] * 0.6 + k[3]), k[4], k[4] * 0.4), 0.06);
    }
    return m(smax(t + 0.02 * s.noise(p, 8), -p.y - 0.1, 0.02), if (s.noise(p, 2.4) > 0.1) c(.sward) else c(.bough));
}

fn one(comptime name: []const u8, comptime f: fn (V) S, lo: V, hi: V, cell: f32) [1]Part {
    return .{.{ .name = name, .f = f, .lo = lo, .hi = hi, .cell = cell, .chain = root }};
}
const oak_ = one("oak", oak, v(-1.9, -0.15, -1.4), v(1.8, 3.2, 1.6), 0.070);
const sapling_ = one("sapling", sapling, v(-0.9, -0.15, -0.9), v(1.1, 3.0, 0.9), 0.058);
const snag_ = one("snag", snag, v(-0.8, -0.15, -0.7), v(1.1, 2.9, 0.7), 0.048);
const log_ = one("log", log, v(-1.5, -0.12, -0.5), v(1.4, 0.8, 0.6), 0.046);
const stump_ = one("stump", stump, v(-0.95, -0.12, -0.8), v(1.15, 0.95, 0.9), 0.042);
const grass_ = one("grass", grass, v(-0.5, -0.05, -0.5), v(0.75, 0.4, 0.6), 0.030);
const fern_ = one("fern", fern, v(-0.9, -0.05, -0.9), v(1.0, 0.6, 1.0), 0.038);
const bloom_ = one("bloom", bloom, v(-0.45, -0.05, -0.38), v(0.45, 0.55, 0.38), 0.032);
const vine_ = one("vine", vine, v(-0.5, -1.9, -0.9), v(0.6, 0.3, 0.9), 0.055);
const lily_ = one("lily", lily, v(-0.6, -0.06, -0.7), v(1.1, 0.3, 0.9), 0.040);
const rush_ = one("rush", rush, v(-0.4, -0.1, -0.4), v(0.5, 1.0, 0.4), 0.026);
const pebbles_ = one("pebbles", pebbles, v(-0.6, -0.06, -0.6), v(0.8, 0.3, 0.5), 0.036);
const roots_ = one("roots", roots, v(-0.5, -0.12, -0.9), v(1.2, 1.1, 0.9), 0.040);

/// In assets.zig order, after props.
pub const all = [_][]const Part{ &oak_, &sapling_, &snag_, &log_, &stump_, &grass_, &fern_, &bloom_, &vine_, &lily_, &rush_, &pebbles_, &roots_ };
