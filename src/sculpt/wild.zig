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
const sph = s.sph;
fn c(x: style.Mat) u8 {
    return @backingInt(x);
}
fn bone(comptime i: u8) []const H.Link {
    return &.{.{ .b = @fromBackingInt(@intCast(i)) }};
}

fn wBody(p: V) S {
    var d = box(p, v(0.16, 0.60, 0), v(0.32, 0.20, 0.17), 0.05);
    d = smin(d, box(p, v(-0.28, 0.60, 0), v(0.24, 0.15, 0.14), 0.04), 0.08);
    d = smin(d, cap(p, v(0.34, 0.66, 0), v(0.50, 0.78, 0), 0.10, 0.08), 0.05);
    var r = m(d, if (p.y > 0.64) c(.silk_pale) else c(.lacquer_soft));
    r = u(r, m(box(p, v(0.12, 0.84, 0), v(0.22, 0.05, 0.03), 0.01), c(.soot)));
    r = u(r, m(box(p, v(0.14, 0.86, 0), v(0.16, 0.018, 0.016), 0.005), c(.team_glow)));
    return u(r, m(cap(p, v(-0.48, 0.64, 0), v(-0.86, 0.56, 0), 0.035, 0.016), c(.soot)));
}
fn wHead(p: V) S {
    var d = box(s.rz(p, v(0.68, 0.81, 0), -0.14), v(0, 0, 0), v(0.22, 0.10, 0.10), 0.03);
    const q = s.mirrorZ(p);
    d = @min(d, box(s.rz(q, v(0.52, 0.96, 0.075), 0.35), v(0, 0, 0), v(0.035, 0.10, 0.022), 0.008));
    const r = m(d, c(.lacquer));
    return u(r, m(box(p, v(0.86, 0.82, 0), v(0.035, 0.020, 0.085), 0.006), c(.team_glow)));
}
fn wFore(p: V) S {
    var d = cap(p, v(0.26, 0.56, 0.12), v(0.29, 0.26, 0.13), 0.062, 0.042);
    d = smin(d, cap(p, v(0.29, 0.26, 0.13), v(0.32, 0.04, 0.13), 0.040, 0.034), 0.02);
    return m(d, c(.soot));
}
fn wHind(p: V) S {
    var d = cap(p, v(-0.30, 0.52, 0.12), v(-0.38, 0.24, 0.13), 0.068, 0.042);
    d = smin(d, cap(p, v(-0.38, 0.24, 0.13), v(-0.31, 0.04, 0.13), 0.040, 0.034), 0.02);
    return m(d, c(.soot));
}
const wolf = [_]Part{
    .{ .name = "body", .f = wBody, .lo = v(-0.92, 0.34, -0.24), .hi = v(0.60, 0.96, 0.24), .cell = 0.020, .chain = bone(0) },
    .{ .name = "head", .f = wHead, .lo = v(0.42, 0.66, -0.16), .hi = v(0.96, 1.10, 0.16), .cell = 0.016, .chain = bone(1) },
    .{ .name = "fore", .f = wFore, .lo = v(0.16, -0.02, 0.04), .hi = v(0.42, 0.66, 0.22), .cell = 0.017, .chain = bone(2), .mirror = true, .mbone = 3 },
    .{ .name = "hind", .f = wHind, .lo = v(-0.48, -0.02, 0.04), .hi = v(-0.18, 0.66, 0.22), .cell = 0.017, .chain = bone(4), .mirror = true, .mbone = 5 },
};

fn tShell(p: V) S {
    var d = box(p, v(0, 0.64, 0), v(0.72, 0.32, 0.62), 0.12);
    d = @min(d, box(p, v(-0.04, 0.88, 0), v(0.50, 0.18, 0.44), 0.08));
    d = smax(d, -(p.y - 0.34), 0.03);
    d += 0.010 * @sin(p.x * 24.0) * s.smooth(0.76, 0.96, p.y);
    var r = m(d, if (p.y > 0.72) c(.clay) else c(.lacquer_soft));
    r = u(r, m(box(p, v(0, 0.34, 0), v(0.64, 0.14, 0.54), 0.05), c(.soot)));
    return u(r, m(box(p, v(0.0, 0.72, 0), v(0.74, 0.026, 0.48), 0.008), c(.team_glow)));
}
fn tHead(p: V) S {
    const r = m(box(p, v(0.84, 0.42, 0), v(0.20, 0.12, 0.14), 0.04), c(.lacquer));
    return u(r, m(box(p, v(1.02, 0.44, 0), v(0.03, 0.025, 0.10), 0.008), c(.team_glow)));
}
fn tLeg(p: V) S {
    return m(box(s.rz(p, v(0.46, 0.18, 0.48), -0.22), v(0, 0, 0), v(0.14, 0.18, 0.11), 0.03), c(.soot));
}
fn tLegB(p: V) S {
    return m(box(s.rz(p, v(-0.48, 0.18, 0.46), 0.22), v(0, 0, 0), v(0.13, 0.18, 0.10), 0.03), c(.soot));
}
const turtle = [_]Part{
    .{ .name = "shell", .f = tShell, .lo = v(-0.86, 0.14, -0.76), .hi = v(0.86, 1.14, 0.76), .cell = 0.026, .chain = bone(0) },
    .{ .name = "head", .f = tHead, .lo = v(0.56, 0.24, -0.20), .hi = v(1.12, 0.60, 0.20), .cell = 0.020, .chain = bone(1) },
    .{ .name = "front", .f = tLeg, .lo = v(0.26, -0.04, 0.30), .hi = v(0.68, 0.42, 0.66), .cell = 0.022, .chain = bone(2), .mirror = true, .mbone = 3 },
    .{ .name = "hind", .f = tLegB, .lo = v(-0.68, -0.04, 0.28), .hi = v(-0.28, 0.42, 0.64), .cell = 0.022, .chain = bone(4), .mirror = true, .mbone = 5 },
};

fn hBody(p: V) S {
    const d = box(s.rz(p, v(0, 0.54, 0), -0.18), v(0, 0, 0), v(0.28, 0.22, 0.20), 0.06);
    var r = m(d, c(.silk_pale));
    const q = s.mirrorZ(p);
    r = u(r, m(box(s.rz(p, v(-0.28, 0.78, 0), 0.48), v(0, 0, 0), v(0.06, 0.24, 0.14), 0.015), c(.lacquer)));
    return u(r, m(box(s.rz(q, v(-0.02, 0.54, 0.22), -0.20), v(0, 0, 0), v(0.22, 0.11, 0.04), 0.015), c(.soot)));
}
fn hHead(p: V) S {
    var r = m(box(p, v(0.24, 0.88, 0), v(0.14, 0.11, 0.11), 0.035), c(.lacquer));
    r = u(r, m(box(p, v(0.20, 1.02, 0), v(0.12, 0.045, 0.022), 0.008), c(.hemp)));
    return u(r, m(box(p, v(0.37, 0.89, 0), v(0.028, 0.022, 0.085), 0.006), c(.team_glow)));
}
fn hLeg(p: V) S {
    const d = cap(p, v(0.02, 0.32, 0.10), v(0.04, 0.03, 0.11), 0.028, 0.022);
    return m(smin(d, box(p, v(0.08, 0.02, 0.11), v(0.08, 0.02, 0.045), 0.01), 0.015), c(.soot));
}
const hen = [_]Part{
    .{ .name = "body", .f = hBody, .lo = v(-0.52, 0.22, -0.30), .hi = v(0.36, 1.12, 0.30), .cell = 0.018, .chain = bone(0) },
    .{ .name = "head", .f = hHead, .lo = v(0.06, 0.72, -0.16), .hi = v(0.46, 1.12, 0.16), .cell = 0.013, .chain = bone(1) },
    .{ .name = "leg", .f = hLeg, .lo = v(-0.06, -0.03, 0.04), .hi = v(0.20, 0.38, 0.18), .cell = 0.014, .chain = bone(2), .mirror = true, .mbone = 3 },
};
fn kBody(p: V) S {
    const r = m(box(p, v(0, 0.30, 0), v(0.20, 0.18, 0.17), 0.05), c(.silk_pale));
    return u(r, m(box(s.rz(p, v(-0.20, 0.42, 0), 0.5), v(0, 0, 0), v(0.04, 0.10, 0.08), 0.01), c(.lacquer)));
}
fn kHead(p: V) S {
    const r = m(box(p, v(0.14, 0.56, 0), v(0.13, 0.11, 0.11), 0.035), c(.lacquer));
    return u(r, m(box(p, v(0.26, 0.57, 0), v(0.025, 0.020, 0.08), 0.006), c(.team_glow)));
}
fn kLeg(p: V) S {
    return m(smin(cap(p, v(0.02, 0.14, 0.08), v(0.03, 0.02, 0.08), 0.024, 0.018), box(p, v(0.06, 0.015, 0.08), v(0.055, 0.016, 0.036), 0.008), 0.015), c(.soot));
}
const chick = [_]Part{
    .{ .name = "body", .f = kBody, .lo = v(-0.30, 0.06, -0.22), .hi = v(0.26, 0.56, 0.22), .cell = 0.014, .chain = bone(0) },
    .{ .name = "head", .f = kHead, .lo = v(-0.02, 0.42, -0.15), .hi = v(0.32, 0.72, 0.15), .cell = 0.012, .chain = bone(1) },
    .{ .name = "leg", .f = kLeg, .lo = v(-0.04, -0.02, 0.03), .hi = v(0.14, 0.20, 0.13), .cell = 0.012, .chain = bone(2), .mirror = true, .mbone = 3 },
};

fn plates(p: V, from: usize, to: usize) S {
    var r: S = m(1e9, c(.clay));
    const k = [_][4]f32{ .{ 0.42, 0.34, 0.38, 0.16 }, .{ 0.20, 0.42, 0.46, 0.17 }, .{ -0.02, 0.46, 0.50, 0.17 }, .{ -0.24, 0.40, 0.44, 0.16 }, .{ -0.44, 0.32, 0.36, 0.15 }, .{ -0.60, 0.24, 0.28, 0.13 } };
    for (k[from..to], from..) |q, idx| {
        const d = box(p, v(q[0], 0.12 + q[1] * 0.5, 0), v(q[3] * 0.85, q[1] * 0.52, q[2]), 0.05);
        r = u(r, m(d, if (idx % 2 == 0) c(.clay) else c(.lacquer_soft)));
    }
    return r;
}
fn bFront(p: V) S {
    var r = plates(p, 0, 3);
    const q = s.mirrorZ(p);
    for ([_]f32{ 0.40, 0.20, 0.00 }) |x| r = u(r, m(cap(q, v(x, 0.16, 0.34), v(x + 0.04, 0.02, 0.44), 0.036, 0.026), c(.soot)));
    return r;
}
fn bRear(p: V) S {
    var r = plates(p, 3, 6);
    const q = s.mirrorZ(p);
    for ([_]f32{ -0.22, -0.44 }) |x| r = u(r, m(cap(q, v(x, 0.14, 0.30), v(x - 0.03, 0.02, 0.38), 0.032, 0.024), c(.soot)));
    return r;
}
fn bHead(p: V) S {
    var r = m(box(p, v(0.62, 0.24, 0), v(0.14, 0.12, 0.20), 0.035), c(.lacquer));
    const q = s.mirrorZ(p);
    r = u(r, m(cap(q, v(0.72, 0.28, 0.10), v(0.88, 0.36, 0.16), 0.020, 0.010), c(.hemp)));
    return u(r, m(box(p, v(0.75, 0.26, 0), v(0.025, 0.024, 0.14), 0.008), c(.team_glow)));
}
const beetle = [_]Part{
    .{ .name = "front", .f = bFront, .lo = v(-0.18, -0.03, -0.56), .hi = v(0.64, 0.72, 0.56), .cell = 0.022, .chain = bone(0) },
    .{ .name = "rear", .f = bRear, .lo = v(-0.78, -0.03, -0.52), .hi = v(-0.04, 0.62, 0.52), .cell = 0.022, .chain = bone(2) },
    .{ .name = "head", .f = bHead, .lo = v(0.46, 0.08, -0.24), .hi = v(0.92, 0.44, 0.24), .cell = 0.016, .chain = bone(1) },
};

fn gBody(p: V) S {
    var d = box(p, v(0.04, 1.32, 0), v(0.56, 0.56, 0.66), 0.08);
    d = smin(d, box(p, v(-0.22, 0.90, 0), v(0.40, 0.36, 0.44), 0.06), 0.12);
    d = smax(d, -box(p, v(0.52, 1.30, 0), v(0.18, 0.36, 0.20), 0.02), 0.02);
    var r = m(d, if (p.y > 1.48) c(.clay) else c(.lacquer_soft));
    r = u(r, m(s.crystal(v(p.x - 0.48, @abs(p.y - 1.30), p.z), 0.14, 0.32), c(.team_glow)));
    return u(r, m(box(p, v(0.48, 1.30, 0), v(0.06, 0.34, 0.16), 0.01), c(.porcelain)));
}
fn gHead(p: V) S {
    const r = m(box(p, v(0.60, 1.62, 0), v(0.20, 0.18, 0.22), 0.04), c(.lacquer));
    return u(r, m(box(p, v(0.79, 1.64, 0), v(0.03, 0.032, 0.16), 0.008), c(.team_glow)));
}
fn arm(p: V, z: f32, k: f32) S {
    var d = box(p, v(0.10, 1.56, z * 1.05), v(0.20 * k, 0.22 * k, 0.18 * k), 0.04);
    d = smin(d, cap(p, v(0.12, 1.44, z * 1.14), v(0.18, 0.96, z * 1.18), 0.15 * k, 0.13 * k), 0.05);
    d = smin(d, box(s.rz(p, v(0.44, 0.42, z * 1.10), -0.35), v(0, 0, 0), v(0.22 * k, 0.36 * k, 0.20 * k), 0.05), 0.05);
    return m(smax(d, -(p.y - 0.02), 0.02), if (p.y > 0.72) c(.clay) else c(.soot));
}
fn gArmR(p: V) S {
    return arm(p, 0.66, 1.24);
}
fn gArmL(p: V) S {
    return arm(p, -0.60, 0.86);
}
fn gLeg(p: V) S {
    const d = box(p, v(-0.22, 0.42, 0.36), v(0.18, 0.34, 0.18), 0.04);
    return m(@min(d, box(p, v(-0.14, 0.08, 0.36), v(0.24, 0.09, 0.20), 0.03)), c(.soot));
}
const golem = [_]Part{
    .{ .name = "body", .f = gBody, .lo = v(-0.74, 0.44, -0.78), .hi = v(0.74, 1.98, 0.78), .cell = 0.034, .chain = bone(0) },
    .{ .name = "head", .f = gHead, .lo = v(0.36, 1.38, -0.28), .hi = v(0.88, 1.88, 0.28), .cell = 0.024, .chain = bone(1) },
    .{ .name = "arm_r", .f = gArmR, .lo = v(-0.22, -0.06, 0.32), .hi = v(0.92, 1.90, 1.12), .cell = 0.030, .chain = bone(2), .loose = true },
    .{ .name = "arm_l", .f = gArmL, .lo = v(-0.14, 0.0, -0.96), .hi = v(0.82, 1.84, -0.32), .cell = 0.028, .chain = bone(3), .loose = true },
    .{ .name = "leg", .f = gLeg, .lo = v(-0.46, -0.04, 0.12), .hi = v(0.18, 0.88, 0.62), .cell = 0.030, .chain = bone(4), .mirror = true, .mbone = 5 },
};

fn fBody(p: V) S {
    var r = m(box(p, v(0, 0.68, 0), v(0.76, 0.32, 0.56), 0.06), c(.lacquer_soft));
    var blk = box(p, v(-0.10, 1.24, 0), v(0.56, 0.34, 0.48), 0.05);
    blk += 0.012 * @sin(p.x * 28.0) * s.smooth(0.95, 1.08, p.y);
    r = u(r, m(blk, c(.clay)));
    r = u(r, m(box(p, v(-0.42, 1.56, -0.26), v(0.14, 0.28, 0.12), 0.02), c(.soot)));
    const q = s.mirrorZ(p);
    for ([_]f32{ -0.32, -0.08, 0.16 }) |x| {
        r = u(r, m(box(q, v(x, 1.26, 0.48), v(0.030, 0.22, 0.030), 0.008), c(.team_glow)));
    }
    return r;
}
fn fHead(p: V) S {
    var r = m(box(p, v(0.82, 0.84, 0), v(0.24, 0.22, 0.26), 0.05), c(.lacquer));
    r = u(r, m(box(p, v(1.04, 0.86, 0), v(0.035, 0.065, 0.19), 0.01), c(.team_glow)));
    r = u(r, m(box(s.rz(p, v(0.76, 1.12, 0.18), 0.25), v(0, 0, 0), v(0.05, 0.16, 0.04), 0.01), c(.hemp)));
    return u(r, m(box(s.rz(p, v(0.78, 1.06, -0.16), 0.18), v(0, 0, 0), v(0.04, 0.10, 0.035), 0.01), c(.hemp)));
}
fn fFore(p: V) S {
    return m(@min(box(p, v(0.50, 0.36, 0.42), v(0.14, 0.32, 0.14), 0.03), box(p, v(0.56, 0.07, 0.44), v(0.18, 0.07, 0.16), 0.025)), c(.soot));
}
fn fHind(p: V) S {
    return m(@min(box(p, v(-0.52, 0.36, 0.40), v(0.14, 0.32, 0.14), 0.03), box(p, v(-0.50, 0.07, 0.42), v(0.18, 0.07, 0.16), 0.025)), c(.soot));
}
const furnace = [_]Part{
    .{ .name = "body", .f = fBody, .lo = v(-0.84, 0.30, -0.64), .hi = v(0.84, 1.90, 0.64), .cell = 0.030, .chain = bone(0) },
    .{ .name = "head", .f = fHead, .lo = v(0.54, 0.58, -0.32), .hi = v(1.14, 1.34, 0.32), .cell = 0.022, .chain = bone(1) },
    .{ .name = "fore", .f = fFore, .lo = v(0.28, -0.04, 0.22), .hi = v(0.80, 0.78, 0.64), .cell = 0.026, .chain = bone(2), .mirror = true, .mbone = 3 },
    .{ .name = "hind", .f = fHind, .lo = v(-0.74, -0.04, 0.20), .hi = v(-0.28, 0.78, 0.62), .cell = 0.026, .chain = bone(4), .mirror = true, .mbone = 5 },
};

fn dBody(p: V) S {
    var d = box(p, v(0.02, 0.78, 0), v(0.62, 0.24, 0.32), 0.08);
    d = smin(d, cap(p, v(0.42, 0.86, 0), v(0.68, 1.00, 0), 0.18, 0.13), 0.05);
    var r = m(d, c(.lacquer));
    r = u(r, m(box(p, v(0.16, 0.64, 0), v(0.28, 0.10, 0.18), 0.03), c(.lamp)));
    r = u(r, m(box(p, v(0.04, 1.04, 0), v(0.32, 0.045, 0.04), 0.012), c(.team_glow)));
    for ([_]f32{ 0.32, -0.32 }) |z| {
        r = u(r, m(@min(cap(p, v(0.36, 0.62, z * 0.85), v(0.44, 0.12, z), 0.10, 0.07), cap(p, v(-0.40, 0.62, z * 0.85), v(-0.46, 0.12, z), 0.11, 0.07)), c(.soot)));
    }
    return r;
}
fn dHead(p: V) S {
    const mz = s.mirrorZ(p);
    var r = m(box(p, v(0.90, 1.00, 0), v(0.28, 0.15, 0.16), 0.05), c(.lacquer));
    r = u(r, m(cap(mz, v(0.68, 1.12, 0.10), v(0.38, 1.34, 0.24), 0.048, 0.016), c(.hemp)));
    return u(r, m(box(p, v(1.16, 1.01, 0), v(0.04, 0.035, 0.12), 0.01), c(.team_glow)));
}
fn dWing(p: V) S {
    const spar = smin(cap(p, v(0.14, 0.95, 0.22), v(0.34, 1.36, 0.96), 0.075, 0.055), cap(p, v(0.34, 1.36, 0.96), v(0.18, 1.24, 1.66), 0.055, 0.032), 0.03);
    var r = m(spar, c(.lacquer_soft));
    const vane1 = box(s.rx(p, v(-0.04, 1.04, 0.86), -0.26), v(0, 0, 0), v(0.42, 0.036, 0.62), 0.015);
    const vane2 = box(s.rx(p, v(-0.18, 0.94, 1.20), -0.30), v(0, 0, 0), v(0.32, 0.032, 0.36), 0.012);
    r = u(r, m(@min(vane1, vane2), c(.porcelain)));
    return u(r, m(cap(p, v(0.18, 1.24, 1.66), v(-0.40, 0.84, 1.38), 0.038, 0.026), c(.team_glow)));
}
fn dTail(p: V) S {
    const r = m(cap(p, v(-0.60, 0.70, 0), v(-1.54, 0.64, 0), 0.12, 0.035), c(.lacquer));
    return u(r, m(box(p, v(-1.36, 0.72, 0), v(0.22, 0.08, 0.025), 0.008), c(.porcelain)));
}
const dragon = [_]Part{
    .{ .name = "body", .f = dBody, .lo = v(-0.74, 0.02, -0.44), .hi = v(0.74, 1.18, 0.44), .cell = 0.034, .chain = bone(0) },
    .{ .name = "head", .f = dHead, .lo = v(0.32, 0.80, -0.32), .hi = v(1.24, 1.42, 0.32), .cell = 0.026, .chain = bone(1) },
    .{ .name = "wing", .f = dWing, .lo = v(-0.58, 0.64, 0.14), .hi = v(0.54, 1.54, 1.74), .cell = 0.032, .chain = bone(2), .mirror = true, .mbone = 3 },
    .{ .name = "tail", .f = dTail, .lo = v(-1.66, 0.46, -0.20), .hi = v(-0.56, 0.88, 0.20), .cell = 0.028, .chain = bone(4) },
};

pub const all = [_][]const Part{ &wolf, &turtle, &hen, &chick, &beetle, &golem, &furnace, &dragon };
