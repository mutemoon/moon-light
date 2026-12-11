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
const box = s.box;
const cyl = s.cyl;
const ell = s.ell;
fn c(x: style.Mat) u8 {
    return @intFromEnum(x);
}
const root: []const H.Link = &.{.{ .b = @enumFromInt(0) }};

fn pineA(p: V) S {
    var d = box(p, v(0, 1.45, 0), v(0.42, 1.55, 0.36), 0.04);
    d = @min(d, box(p, v(0.28, 0.85, 0.16), v(0.28, 0.90, 0.24), 0.03));
    d = smax(d, p.y - 2.68 - 0.58 * p.x + 0.16 * s.noise(p, 3.5), 0.02);
    d += 0.012 * @sin(p.z * 26.0) * s.smooth(0.1, 0.4, p.y);
    var r = m(smax(d, -p.y - 0.12, 0.02), if (p.y < 0.72) c(.clay) else c(.wood));
    r = u(r, m(cap(p, v(0.14, 2.52, -0.10), v(0.32, 3.35, -0.16), 0.022, 0.018), c(.hemp)));
    r = u(r, m(cap(p, v(-0.18, 2.38, 0.14), v(-0.08, 3.05, 0.28), 0.020, 0.016), c(.hemp)));
    r = u(r, m(cap(p, v(0.02, 2.48, 0.06), v(0.22, 2.92, 0.18), 0.018, 0.014), c(.hemp)));
    var cb = cap(p, v(0.36, 1.85, 0.05), v(0.74, 1.15, 0.22), 0.042, 0.038);
    cb = smin(cb, cap(p, v(0.74, 1.15, 0.22), v(0.82, 0.18, 0.36), 0.038, 0.036), 0.06);
    cb = smin(cb, cap(p, v(0.82, 0.18, 0.36), v(1.12, 0.04, 0.52), 0.036, 0.032), 0.05);
    return u(r, m(cb, c(.soot)));
}

fn pineB(p: V) S {
    const t = s.clamp(p.y / 3.8, 0, 1);
    const w = 0.34 - 0.14 * t;
    var d = box(p, v(0, 1.82, 0), v(w, 1.86, w * 0.72), 0.03);
    d = @min(d, box(p, v(-0.14, 1.15, 0.12), v(0.24, 1.18, 0.18), 0.025));
    d = smax(d, p.y - 3.68 + 0.25 * p.x, 0.02);
    var r = m(smax(d, -p.y - 0.12, 0.02), c(.lacquer_soft));
    const slit = box(p, v(w * 0.92, 1.95, 0.0), v(0.022, 1.32, 0.022), 0.008);
    r = u(r, m(slit, c(.lamp)));
    return u(r, m(cap(p, v(0.06, 3.35, -0.04), v(0.06, 3.92, -0.04), 0.018, 0.010), c(.hemp)));
}

fn oak(p: V) S {
    var d = box(p, v(0, 1.25, 0), v(0.88, 1.32, 0.44), 0.04);
    d = @min(d, box(p, v(-0.56, 0.78, 0.28), v(0.44, 0.82, 0.32), 0.035));
    d = smax(d, -box(p, v(0.12, 1.56, 0), v(0.46, 0.24, 0.65), 0.02), 0.02);
    d = smax(d, p.y - 2.38 - 0.35 * p.x + 0.14 * s.noise(p, 2.8), 0.02);
    var r = m(smax(d, -p.y - 0.12, 0.02), if (p.y > 1.75) c(.wood) else c(.clay));
    r = u(r, m(cap(p, v(-0.34, 1.40, 0.34), v(0.62, 1.36, 0.34), 0.032, 0.032), c(.hemp)));
    return u(r, m(cap(p, v(0.46, 1.36, 0.34), v(0.72, 0.16, 0.56), 0.038, 0.034), c(.soot)));
}

fn sapling(p: V) S {
    var r = m(box(p, v(0, 0.22, 0), v(0.28, 0.24, 0.26), 0.03), c(.stone));
    r = u(r, m(cap(p, v(0, 0.18, 0), v(0.03, 2.75, -0.02), 0.085, 0.032), c(.soot)));
    r = u(r, m(box(p, v(0.14, 1.98, 0.02), v(0.16, 0.42, 0.035), 0.012), c(.clay)));
    return u(r, m(box(p, v(0.26, 2.02, 0.02), v(0.016, 0.28, 0.018), 0.006), c(.lumen)));
}

fn bush(p: V) S {
    var d = box(s.ry(p, v(-0.04, 0.32, 0), 0.14), v(0, 0, 0), v(0.56, 0.34, 0.32), 0.035);
    d = smax(d, p.y - 0.58 - 0.22 * p.x, 0.02);
    var r = m(smax(d, -p.y - 0.08, 0.02), c(.clay));
    r = u(r, m(box(s.ry(p, v(0.46, 0.18, 0.24), -0.35), v(0, 0, 0), v(0.26, 0.19, 0.20), 0.03), c(.wood)));
    return u(r, m(cap(p, v(-0.32, 0.48, 0.18), v(-0.18, 0.66, 0.24), 0.018, 0.014), c(.hemp)));
}

fn snag(p: V) S {
    var t = box(s.rz(p, v(0.06, 1.05, 0), -0.14), v(0, 0, 0), v(0.14, 1.18, 0.12), 0.02);
    t = @min(t, box(s.rz(p, v(0.46, 1.48, 0.12), -1.18), v(0, 0, 0), v(0.08, 0.56, 0.08), 0.018));
    var r = m(smax(t, -p.y - 0.10, 0.02), c(.soot));
    r = u(r, m(box(p, v(0, 0.14, 0), v(0.32, 0.16, 0.30), 0.03), c(.stone)));
    var cb = cap(p, v(0.76, 1.56, 0.20), v(0.84, 0.72, 0.28), 0.032, 0.028);
    cb = smin(cb, cap(p, v(0.84, 0.72, 0.28), v(0.54, 0.12, 0.16), 0.028, 0.026), 0.05);
    return u(r, m(cb, c(.lacquer)));
}

fn log(p: V) S {
    const a = v(-1.05, 0.24, 0.08);
    const b = v(1.00, 0.18, -0.06);
    var t = cap(p, a, b, 0.26, 0.22);
    t = smax(t, -1.02 - p.x + 0.14 * s.noise(p, 5), 0.02);
    t = smax(t, -cap(p, v(-1.35, 0.24, 0.08), v(-0.45, 0.22, 0.04), 0.16, 0.14), 0.02);
    var r = m(smax(t, -p.y - 0.06, 0.02), c(.clay));
    r = u(r, m(smin(cap(p, v(-0.68, 0.22, 0.04), v(-1.18, 0.14, 0.22), 0.042, 0.038), cap(p, v(-1.18, 0.14, 0.22), v(-1.38, 0.05, 0.34), 0.038, 0.034), 0.04), c(.soot)));
    r = u(r, m(cap(p, v(-0.72, 0.20, 0.02), v(-1.26, 0.06, -0.18), 0.034, 0.030), c(.lacquer)));
    return r;
}

fn stump(p: V) S {
    var d = box(p, v(0, 0.26, 0), v(0.46, 0.28, 0.44), 0.035);
    d = @min(d, box(p, v(0.02, 0.54, -0.02), v(0.32, 0.24, 0.30), 0.03));
    d = smax(d, p.y - 0.56 - 0.32 * p.x + 0.08 * s.noise(p, 5), 0.02);
    var r = m(smax(d, -p.y - 0.08, 0.02), c(.clay));
    for ([_][4]f32{ .{ 0.12, 0.12, 0.26, 0.86 }, .{ -0.14, 0.10, -0.06, 0.78 }, .{ 0.08, -0.14, 0.18, 0.72 }, .{ -0.12, -0.12, -0.22, 0.68 } }) |k| {
        r = u(r, m(cap(p, v(k[0], 0.42, k[1]), v(k[2], k[3], k[1] * 1.1), 0.020, 0.016), c(.hemp)));
    }
    return r;
}

fn grass(p: V) S {
    var d: f32 = 9;
    for ([_][5]f32{ .{ 0.0, 0.0, 0.11, 0.06, 0.3 }, .{ 0.22, 0.12, 0.08, 0.05, 1.4 }, .{ -0.18, 0.15, 0.07, 0.04, 2.3 }, .{ 0.10, -0.20, 0.06, 0.04, 0.8 }, .{ -0.16, -0.14, 0.05, 0.035, 2.9 } }) |k| {
        const q = s.ry(p, v(k[0], k[3] * 0.45, k[1]), k[4]);
        d = @min(d, box(q, v(0, 0, 0), v(k[2], k[3], k[2] * 0.75), 0.015));
    }
    return m(smax(d, -p.y - 0.03, 0.015), c(.stone));
}

fn fern(p: V) S {
    var d = box(s.ry(p, v(0.04, 0.04, 0.02), 0.3), v(0, 0, 0), v(0.42, 0.045, 0.30), 0.015);
    d = @min(d, box(s.ry(p, v(-0.28, 0.035, 0.34), 1.1), v(0, 0, 0), v(0.24, 0.04, 0.20), 0.015));
    d = @min(d, box(s.ry(p, v(0.36, 0.03, -0.26), -0.5), v(0, 0, 0), v(0.22, 0.035, 0.16), 0.012));
    return m(smax(d, -p.y - 0.03, 0.015), c(.clay));
}

fn bloom(p: V) S {
    const r = m(cyl(p, v(0, 0.035, 0), 0.16, 0.14, 0.04, 0.012), c(.lacquer_soft));
    return u(r, m(cyl(p, v(0, 0.075, 0), 0.05, 0.05, 0.015, 0.005), c(.lumen)));
}

fn vine(p: V) S {
    var d: f32 = 9;
    const cables = [_][5]f32{
        .{ -0.46, -0.16, -1.38, 0.048, 0.24 },
        .{ -0.20, 0.08, -1.66, 0.054, 0.30 },
        .{ 0.04, 0.26, -1.48, 0.046, 0.26 },
        .{ 0.26, 0.14, -1.12, 0.040, 0.22 },
        .{ 0.48, 0.36, -0.88, 0.036, 0.16 },
    };
    for (cables) |k| {
        const top = v(-0.08, 0.04, k[0]);
        const mid = v(k[4], k[2] * 0.46, (k[0] + k[1]) * 0.5);
        const bot = v(0.10, k[2], k[1]);
        d = @min(d, smin(cap(p, top, mid, k[3], k[3] * 0.92), cap(p, mid, bot, k[3] * 0.92, k[3] * 0.86), 0.05));
    }
    var r = m(d, c(.soot));
    var rb: f32 = 9;
    for ([_]f32{ -0.46, -0.22, 0.02, 0.26, 0.48 }) |z| rb = @min(rb, cap(p, v(-0.08, -0.04, z), v(0.08, 0.46, z), 0.017, 0.014));
    for ([_]f32{ 0.14, 0.30 }) |yy| rb = @min(rb, cap(p, v(0.01, yy, -0.50), v(0.01, yy, 0.52), 0.014, 0.013));
    r = u(r, m(rb, c(.hemp)));
    return u(r, m(box(p, v(-0.08, -0.02, 0.02), v(0.15, 0.09, 0.56), 0.016), c(.clay)));
}

fn lily(p: V) S {
    var d = box(s.ry(p, v(0, 0.015, 0), 0.25), v(0, 0, 0), v(0.46, 0.022, 0.34), 0.012);
    d = @min(d, box(s.ry(p, v(0.54, 0.012, 0.26), 0.25), v(0, 0, 0), v(0.24, 0.018, 0.20), 0.010));
    return m(d, c(.lacquer_soft));
}

fn rush(p: V) S {
    var r = m(box(p, v(0, 0.28, 0), v(0.06, 0.30, 0.06), 0.012), c(.lacquer_soft));
    r = u(r, m(box(p, v(0.22, 0.18, 0.12), v(0.05, 0.20, 0.05), 0.010), c(.soot)));
    return u(r, m(box(p, v(0, 0.52, 0.045), v(0.018, 0.05, 0.015), 0.004), c(.lamp)));
}

fn caps(p: V) S {
    var r = m(cyl(p, v(0, 0.06, 0), 0.12, 0.10, 0.06, 0.015), c(.lacquer_soft));
    r = u(r, m(cyl(p, v(0.22, 0.04, 0.12), 0.08, 0.07, 0.045, 0.012), c(.soot)));
    r = u(r, m(cyl(p, v(0, 0.125, 0), 0.045, 0.045, 0.012, 0.004), c(.lumen)));
    return u(r, m(cyl(p, v(0.22, 0.09, 0.12), 0.032, 0.032, 0.010, 0.004), c(.lumen)));
}

fn pebbles(p: V) S {
    var d: f32 = 9;
    for ([_][5]f32{ .{ 0, 0, 0.30, 0.15, 0.4 }, .{ 0.40, 0.15, 0.18, 0.09, 1.4 }, .{ 0.24, -0.32, 0.14, 0.08, 2.2 }, .{ -0.38, 0.20, 0.12, 0.06, 0.1 }, .{ 0.58, -0.08, 0.08, 0.05, 0.9 } }) |k| {
        const q = s.ry(p, v(k[0], k[3] * 0.42, k[1]), k[4]);
        d = @min(d, box(q, v(0, 0, 0), v(k[2], k[3], k[2] * 0.72), 0.03));
    }
    return m(smax(d * 0.88, -p.y - 0.05, 0.02), if (p.y > 0.10) c(.stone) else c(.grit));
}

fn roots(p: V) S {
    var t: f32 = 9;
    for ([_][5]f32{ .{ -0.14, 0.78, 0.82, 0.10, 0.062 }, .{ 0.26, 0.52, 0.56, 0.34, 0.048 }, .{ -0.38, 0.62, 0.60, -0.42, 0.052 }, .{ 0.08, 0.36, 1.02, -0.10, 0.040 } }) |k| {
        const a = v(-0.34, k[1], k[0]);
        const b = v(0.14, 0.12, k[0] * 0.85 + k[3] * 0.25);
        t = smin(t, cap(p, a, b, k[4], k[4]), 0.05);
        t = smin(t, cap(p, b, v(k[2], 0.02, k[0] * 0.65 + k[3]), k[4], k[4] * 0.88), 0.05);
    }
    return m(smax(t, -p.y - 0.06, 0.02), c(.soot));
}

fn trunk(p: V) S {
    var d = box(s.rz(p, v(0, 0.34, 0), 0.03), v(0, 0, 0), v(2.05, 0.36, 0.38), 0.04);
    d = smax(d, p.x - 1.92 - 0.28 * s.noise(p, 4.0) - 0.10 * @sin(p.y * 12.0), 0.02);
    d = smax(d, -box(p, v(0.2, 0.34, 0.34), v(1.4, 0.12, 0.14), 0.02), 0.02);
    var r = m(smax(d, -p.y - 0.12, 0.02), if (p.y > 0.54) c(.clay) else c(.wood));
    r = u(r, m(cap(p, v(1.75, 0.44, -0.14), v(2.36, 0.50, -0.18), 0.024, 0.020), c(.hemp)));
    r = u(r, m(cap(p, v(1.72, 0.26, 0.12), v(2.28, 0.20, 0.24), 0.022, 0.018), c(.hemp)));
    var cb = cap(p, v(-1.10, 0.34, 0.28), v(0.35, 0.32, 0.34), 0.048, 0.044);
    cb = smin(cb, cap(p, v(0.35, 0.32, 0.34), v(1.15, 0.12, 0.68), 0.044, 0.040), 0.06);
    cb = smin(cb, cap(p, v(1.15, 0.12, 0.68), v(1.85, 0.06, 0.52), 0.040, 0.036), 0.05);
    return u(r, m(cb, c(.soot)));
}

fn one(comptime name: []const u8, comptime f: fn (V) S, lo: V, hi: V, cell: f32) [1]Part {
    return .{.{ .name = name, .f = f, .lo = lo, .hi = hi, .cell = cell, .chain = root }};
}
pub const pine_a = one("pylon", pineA, v(-0.7, -0.15, -0.6), v(1.25, 3.45, 0.7), 0.065);
pub const pine_b = one("spire", pineB, v(-0.55, -0.15, -0.5), v(0.55, 4.0, 0.5), 0.065);
pub const bush_ = one("barrier", bush, v(-0.7, -0.1, -0.5), v(0.85, 0.75, 0.55), 0.048);
const oak_ = one("bulkhead", oak, v(-1.1, -0.15, -0.6), v(1.05, 2.6, 0.75), 0.068);
const sapling_ = one("mast", sapling, v(-0.4, -0.15, -0.4), v(0.45, 2.9, 0.4), 0.052);
const snag_ = one("girder", snag, v(-0.5, -0.15, -0.45), v(1.0, 2.3, 0.5), 0.046);
const log_ = one("conduit", log, v(-1.5, -0.10, -0.45), v(1.2, 0.6, 0.5), 0.042);
const stump_ = one("footing", stump, v(-0.6, -0.10, -0.6), v(0.6, 0.95, 0.6), 0.040);
const grass_ = one("grit", grass, v(-0.35, -0.05, -0.35), v(0.38, 0.22, 0.35), 0.024);
const fern_ = one("tiles", fern, v(-0.6, -0.05, -0.55), v(0.65, 0.16, 0.60), 0.032);
const bloom_ = one("beacon", bloom, v(-0.22, -0.05, -0.22), v(0.22, 0.14, 0.22), 0.022);
const vine_ = one("cables", vine, v(-0.28, -1.78, -0.68), v(0.50, 0.55, 0.68), 0.032);
const lily_ = one("step", lily, v(-0.55, -0.04, -0.45), v(0.85, 0.08, 0.55), 0.036);
const rush_ = one("bollard", rush, v(-0.18, -0.06, -0.18), v(0.36, 0.65, 0.28), 0.024);
const caps_ = one("diodes", caps, v(-0.20, -0.04, -0.20), v(0.38, 0.20, 0.30), 0.020);
const pebbles_ = one("basalt", pebbles, v(-0.55, -0.06, -0.55), v(0.75, 0.26, 0.45), 0.032);
const roots_ = one("piping", roots, v(-0.45, -0.08, -0.75), v(1.15, 0.90, 0.75), 0.036);
const trunk_ = one("beam", trunk, v(-2.2, -0.15, -0.6), v(2.45, 0.85, 0.85), 0.048);

pub const all = [_][]const Part{ &oak_, &sapling_, &snag_, &log_, &stump_, &grass_, &fern_, &bloom_, &vine_, &lily_, &rush_, &pebbles_, &roots_, &caps_, &trunk_ };
