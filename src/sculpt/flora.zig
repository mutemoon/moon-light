//! What grows and rots: undergrowth, trees, dead wood, water plants. Short things only on open ground (docs/art.md 地图).
const std = @import("std");
const s = @import("sdf.zig");
const style = @import("../style.zig");
const H = @import("anatomy.zig");
const Part = H.Part;
const Spray = @import("foliage.zig").Spray;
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

/// Dark hearts under the blades, so gaps read as depth and not as sky.
fn heart(p: V, r_: S, comptime sprays: []const Spray) S {
    var r = r_;
    inline for (sprays) |sp| {
        const at = sp.at.sub(v(0, sp.h * (if (sp.cone > 0.5) 0.55 else 0.50), 0));
        r = u(r, m(ell(p, at, v(sp.r * 0.58, sp.h * 0.44, sp.r * 0.58)), c(.leaf)));
    }
    return r;
}
/// Cloud pine: three steep pads, the largest low on the windward side; the bent trunk only shows between them.
const pine_leaves = [_]Spray{
    .{ .at = v(0.30, 1.42, 0.12), .r = 0.72, .h = 1.02, .n = 12, .rows = 3, .turn = 0.4, .cone = 0.85 },
    .{ .at = v(-0.22, 2.40, -0.08), .r = 0.52, .h = 0.96, .n = 9, .rows = 3, .turn = 2.0, .cone = 0.85 },
    .{ .at = v(0.02, 3.50, 0.02), .r = 0.30, .h = 1.05, .n = 7, .turn = 1.2 },
};
fn pineA(p: V) S {
    var t = cap(p, v(0, -0.1, 0), v(0.16, 1.0, 0.05), 0.20, 0.13);
    t = smin(t, cap(p, v(0.16, 1.0, 0.05), v(-0.10, 2.30, -0.05), 0.13, 0.07), 0.10);
    t = smin(t, cap(p, v(-0.10, 2.30, -0.05), v(0.02, 3.20, 0.0), 0.07, 0.04), 0.06);
    return heart(p, m(t, c(.bough)), &pine_leaves);
}
/// Tiered cedar: seven tall narrow skirts in a rhythm, three crowded low, a gap, two, a wider gap, a spire.
const cedar_leaves = [_]Spray{
    .{ .at = v(0.04, 1.28, 0.04), .r = 0.66, .h = 0.92, .n = 12, .rows = 3, .turn = 0.3 },
    .{ .at = v(-0.05, 1.62, -0.04), .r = 0.70, .h = 0.90, .n = 12, .rows = 3, .turn = 1.9 },
    .{ .at = v(0.05, 1.94, 0.03), .r = 0.58, .h = 0.86, .n = 11, .rows = 3, .turn = 3.6 },
    .{ .at = v(-0.03, 2.56, -0.02), .r = 0.48, .h = 0.86, .n = 9, .turn = 5.0 },
    .{ .at = v(0.04, 2.86, 0.02), .r = 0.40, .h = 0.80, .n = 8, .turn = 0.8 },
    .{ .at = v(0.06, 3.48, 0.03), .r = 0.26, .h = 0.82, .n = 6, .turn = 2.2 },
    .{ .at = v(0.07, 3.88, 0.03), .r = 0.13, .h = 0.62, .n = 4, .rows = 1, .turn = 4.4 },
};
fn pineB(p: V) S {
    return heart(p, m(cap(p, v(0, -0.1, 0), v(0.06, 3.2, 0), 0.16, 0.05), c(.bough)), &cedar_leaves);
}
/// Broadleaf: one tall egg of a head, a half-size one leaning on it, a knot of clumps low on the lee side.
const oak_leaves = [_]Spray{
    .{ .at = v(0.16, 3.30, -0.04), .r = 0.76, .h = 1.75, .n = 12, .rows = 5, .turn = 0.2, .cone = 0.3, .wide = 1.05 },
    .{ .at = v(-0.52, 2.30, 0.24), .r = 0.48, .h = 1.10, .n = 9, .rows = 3, .turn = 5.0, .cone = 0.3, .wide = 1.10 },
    .{ .at = v(0.42, 1.52, 0.50), .r = 0.38, .h = 0.90, .n = 8, .rows = 3, .turn = 1.0, .cone = 0.3, .wide = 1.10 },
};
fn oak(p: V) S {
    var t = cap(p, v(0, -0.1, 0), v(-0.10, 0.9, 0.06), 0.28, 0.18);
    t = smin(t, cap(p, v(-0.10, 0.9, 0.06), v(0.14, 2.3, 0), 0.18, 0.10), 0.12);
    t = smin(t, cap(p, v(-0.10, 1.0, 0.06), v(-0.50, 1.7, 0.22), 0.10, 0.06), 0.10);
    for ([_][3]f32{ .{ 0.3, 0.56, 0.11 }, .{ 2.1, 0.40, 0.08 }, .{ 4.4, 0.64, 0.12 } }) |k| t = smin(t, cap(p, v(0, 0.18, 0), v(@cos(k[0]) * k[1], -0.06, @sin(k[0]) * k[1]), k[2], 0.05), 0.12);
    return heart(p, m(t, c(.bough)), &oak_leaves);
}
/// Young tree: very narrow, four steep skirts with the gaps opening upward, a leader that outgrew them.
const sapling_leaves = [_]Spray{
    .{ .at = v(0.05, 1.12, 0.03), .r = 0.42, .h = 0.80, .n = 9, .rows = 3, .turn = 0.9 },
    .{ .at = v(-0.02, 1.52, 0.0), .r = 0.36, .h = 0.78, .n = 8, .turn = 3.2 },
    .{ .at = v(-0.05, 2.12, 0.02), .r = 0.26, .h = 0.80, .n = 6, .turn = 5.1 },
    .{ .at = v(-0.07, 2.92, 0.03), .r = 0.15, .h = 0.82, .n = 5, .rows = 1, .turn = 2.0 },
};
fn sapling(p: V) S {
    var t = cap(p, v(0, -0.1, 0), v(0.06, 1.0, 0.03), 0.09, 0.06);
    t = smin(t, cap(p, v(0.06, 1.0, 0.03), v(-0.06, 2.6, 0.0), 0.06, 0.03), 0.05);
    return heart(p, m(t, c(.bough)), &sapling_leaves);
}
/// Scrub: a fountain of blades and a much smaller one at its knee.
const bush_leaves = [_]Spray{
    .{ .at = v(-0.06, 0.76, 0.02), .r = 0.64, .h = 0.74, .n = 10, .rows = 3, .turn = 0.5, .cone = 0.35, .wide = 0.95 },
    .{ .at = v(0.52, 0.42, 0.26), .r = 0.32, .h = 0.40, .n = 7, .rows = 2, .turn = 2.2, .cone = 0.35, .wide = 0.95 },
};
fn bush(p: V) S {
    return heart(p, m(cap(p, v(-0.06, -0.1, 0), v(-0.06, 0.3, 0), 0.06, 0.04), c(.bough)), &bush_leaves);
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
        const teeth = 0.5 + 0.5 * @sin(x * 26 - @abs(z) * 12);
        const blade = @max(@max(@abs(z) - wide * (0.78 + 0.22 * teeth) - 0.034, @abs(p.y - y + @abs(z) * 0.5) - 0.048), @max(x - k[1], -x));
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
/// Moon caps: one fat cap and a crowd of small ones leaning away from it; the caps glow.
fn caps(p: V) S {
    var r = m(9, c(.silk_pale));
    for ([_][5]f32{ .{ 0, 0, 0.30, 0.20, 0.10 }, .{ 0.26, 0.14, 0.18, 0.13, -0.3 }, .{ -0.20, 0.18, 0.15, 0.10, 0.25 }, .{ 0.10, -0.24, 0.12, 0.08, 0.4 }, .{ -0.30, -0.12, 0.09, 0.06, -0.2 }, .{ 0.38, -0.10, 0.07, 0.05, 0.3 } }) |k| {
        const o = v(k[0], 0, k[1]);
        const top = o.add(v(k[4] * k[2], k[2], 0));
        r = u(r, m(cap(p, o.sub(v(0, 0.05, 0)), top, k[3] * 0.32, k[3] * 0.26), c(.silk_pale)));
        const q = p.sub(top);
        r = u(r, m(smax(ell(q, v(0, 0, 0), v(k[3], k[3] * 0.62, k[3])), -q.y - k[3] * 0.12, 0.02), c(.lumen)));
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

/// A great trunk that fell along a wall and became part of it: thick, gently bent, a torn root plate at the butt,
/// two broken limbs, moss down its back. Lies along x; meant to sink a third of its girth into the wall.
fn trunk(p: V) S {
    const bend = 0.10 * @sin(p.x * 0.7 + 0.6);
    const q = v(p.x, p.y, p.z - bend);
    const t = s.clamp((q.x + 2.1) / 4.3, 0, 1); // 0 butt .. 1 broken top
    const r = 0.46 - 0.20 * t + 0.03 * @sin(q.x * 3.1);
    var d = cap(q, v(-2.1, 0.40, 0), v(2.2, 0.30, 0), 0.46, 0.26) + (0.46 - 0.20 * t - r) * 0.5;
    // Bark: long furrows, a jagged break at the top end.
    d += 0.022 * @sin(std.math.atan2(q.y - 0.36, q.z) * 9 + q.x * 0.8) + s.noise(p, 3) * 0.04;
    d = smax(d, q.x - 2.05 - 0.25 * s.noise(p, 5) - 0.12 * @sin(q.y * 14 + q.z * 9), 0.02);
    // Root ball at the butt: a lumpy knot of earth with thick roots clawing out of it, unequal.
    const rq = v(q.x + 2.10, q.y - 0.45, q.z);
    const ball = ell(rq, v(0.04, 0, 0), v(0.30, 0.48, 0.54)) + s.noise(p, 4) * 0.10;
    d = smin(d, ball, 0.16);
    // angle round the butt, reach, lean back along -x, girth; each root kinks once and thins to a point.
    for ([_][4]f32{ .{ 0.3, 1.25, 0.35, 0.14 }, .{ 1.1, 0.95, 0.10, 0.10 }, .{ 1.9, 1.40, 0.45, 0.13 }, .{ 2.8, 0.85, 0.20, 0.09 }, .{ 3.6, 1.20, 0.30, 0.12 }, .{ 4.5, 0.75, 0.05, 0.08 }, .{ 5.4, 1.10, 0.40, 0.11 } }) |k| {
        const mid = v(-k[2] * 0.4, @sin(k[0]) * k[1] * 0.55, @cos(k[0]) * k[1] * 0.55);
        const tip = v(-k[2], @sin(k[0]) * k[1] - 0.15, @cos(k[0]) * k[1]);
        d = smin(d, cap(rq, v(0, 0, 0), mid, k[3], k[3] * 0.7), 0.08);
        d = smin(d, cap(rq, mid, tip, k[3] * 0.7, 0.025), 0.05);
    }
    const back = q.y > 0.66 - 0.12 * t and s.noise(p.mul(1.0), 1.6) > 0.18 and @abs(rq.x) > 0.25;
    const earth = rq.x < -0.12 and @sqrt(rq.y * rq.y + rq.z * rq.z) < 0.50 + 0.2 * s.noise(p, 3);
    return m(smax(d, -p.y - 0.15, 0.02), if (back) c(.sward) else if (earth) c(.grit) else c(.bough));
}
fn leafy(comptime name: []const u8, comptime f: fn (V) S, lo: V, hi: V, cell: f32, comptime sprays: []const Spray) [1]Part {
    var r = one(name, f, lo, hi, cell);
    r[0].leaves = sprays;
    return r;
}
fn one(comptime name: []const u8, comptime f: fn (V) S, lo: V, hi: V, cell: f32) [1]Part {
    return .{.{ .name = name, .f = f, .lo = lo, .hi = hi, .cell = cell, .chain = root }};
}
pub const pine_a = leafy("pine", pineA, v(-1.0, -0.15, -0.8), v(1.3, 3.6, 0.9), 0.085, &pine_leaves);
pub const pine_b = leafy("cedar", pineB, v(-0.7, -0.15, -0.7), v(0.7, 3.8, 0.7), 0.085, &cedar_leaves);
pub const bush_ = leafy("bush", bush, v(-0.6, -0.1, -0.6), v(0.9, 0.8, 0.7), 0.070, &bush_leaves);
const oak_ = leafy("oak", oak, v(-1.3, -0.15, -0.9), v(1.1, 3.0, 1.2), 0.085, &oak_leaves);
const sapling_ = leafy("sapling", sapling, v(-0.5, -0.15, -0.5), v(0.5, 3.2, 0.5), 0.070, &sapling_leaves);
const snag_ = one("snag", snag, v(-0.8, -0.15, -0.7), v(1.1, 2.9, 0.7), 0.048);
const log_ = one("log", log, v(-1.5, -0.12, -0.5), v(1.4, 0.8, 0.6), 0.046);
const stump_ = one("stump", stump, v(-0.95, -0.12, -0.8), v(1.15, 0.95, 0.9), 0.042);
const grass_ = one("grass", grass, v(-0.5, -0.05, -0.5), v(0.75, 0.4, 0.6), 0.030);
const fern_ = one("fern", fern, v(-0.9, -0.05, -0.9), v(1.0, 0.6, 1.0), 0.038);
const bloom_ = one("bloom", bloom, v(-0.45, -0.05, -0.38), v(0.45, 0.55, 0.38), 0.032);
const vine_ = one("vine", vine, v(-0.5, -1.9, -0.9), v(0.6, 0.3, 0.9), 0.055);
const lily_ = one("lily", lily, v(-0.6, -0.06, -0.7), v(1.1, 0.3, 0.9), 0.040);
const rush_ = one("rush", rush, v(-0.4, -0.1, -0.4), v(0.5, 1.0, 0.4), 0.026);
const caps_ = one("caps", caps, v(-0.5, -0.06, -0.5), v(0.6, 0.55, 0.5), 0.022);
const pebbles_ = one("pebbles", pebbles, v(-0.6, -0.06, -0.6), v(0.8, 0.3, 0.5), 0.036);
const roots_ = one("roots", roots, v(-0.5, -0.12, -0.9), v(1.2, 1.1, 0.9), 0.040);
const trunk_ = one("trunk", trunk, v(-2.5, -0.15, -1.3), v(2.4, 1.5, 1.3), 0.050);

/// In assets.zig order, after props.
pub const all = [_][]const Part{ &oak_, &sapling_, &snag_, &log_, &stump_, &grass_, &fern_, &bloom_, &vine_, &lily_, &rush_, &pebbles_, &roots_, &caps_, &trunk_ };
