//! 磐 — spec: docs/heroes.md. Coarse stoneware slumped to his left, patched with a few found pieces of fine ware.
//! Rules at work: one exaggeration (the vat), one straight (flue + haft), one jewel (left shoulder), one gold seam.
//! No part is mirrored; nothing repeats at the same size or spacing.
const std = @import("std");
const A = @import("anatomy.zig");
const sk = @import("../skeleton.zig");
const s = A.s;
const V = A.V;
const S = A.S;
const v = A.v;
const m = A.m;
const u = A.u;
const smin = A.smin;
const smax = A.smax;
const cap = A.cap;
const ell = A.ell;
const cyl = A.cyl;
const sph = A.sph;
const pi = A.pi;
const Part = A.Part;
const c = A.c;
const sat = A.sat;

fn rxz(p: V) f32 {
    return @sqrt(p.x * p.x + p.z * p.z);
}
fn arr(a: [3]f32) V {
    return v(a[0], a[1], a[2]);
}
fn wrap(a: f32) f32 {
    return a - std.math.tau * @round(a / std.math.tau);
}

// ------------------------------------------------------------------- vat

fn axis(p: V) V {
    return s.rz(s.rx(p, arr(sk.vat.centre), sk.vat.tilt_x), v(0, 0, 0), sk.vat.tilt_z);
}
const vat_pts = s.spline(&.{ .{ 0, -0.56 }, .{ 0.20, -0.56 }, .{ 0.34, -0.34 }, .{ 0.46, 0.00 }, .{ 0.56, 0.36 }, .{ 0.50, 0.66 }, .{ 0.30, 0.84 }, .{ 0, 0.86 } });
/// Thrown by hand: rings that wander, a dent, a swelling. `q` is vat space.
fn vatD(q: V) f32 {
    const w = s.noise(q, 1.7) * 0.035 + s.noise(q, 4.1) * 0.012;
    const ring = 0.0035 * @sin(q.y * 62 + 3 * s.noise(q, 2.2)) * s.smooth(-0.45, 0.0, q.y);
    return s.poly(rxz(v(q.x * 1.12, 0, q.z)), q.y, &vat_pts) - 0.012 + w + ring;
}
/// The vat slumped; he rebuilt the door level. Body space.
const mouth_o = v(0.40, 0.98, 0.02);
fn mouthD(p: V) f32 {
    if (p.x < 0.05) return 1;
    const z = p.z - mouth_o.z;
    const y = p.y - mouth_o.y;
    return smin(@max(@abs(z) - 0.095, @abs(y + 0.04) - 0.10), @sqrt(z * z + (y - 0.06) * (y - 0.06)) - 0.098, 0.01);
}
/// Distance to the one mended break, as (angle, height) on the wall: left shoulder, down the belly, into the door.
fn seamD(q: V) f32 {
    const path = [_][2]f32{ .{ -1.16, 0.66 }, .{ -0.98, 0.52 }, .{ -0.90, 0.54 }, .{ -0.66, 0.36 }, .{ -0.58, 0.39 }, .{ -0.36, 0.22 }, .{ -0.20, 0.20 }, .{ -0.10, 0.10 } };
    const r = @max(rxz(q), 0.1);
    const x = std.math.atan2(q.z, q.x) * r;
    var d: f32 = 9;
    for (1..path.len) |i| {
        const k = 1 - @as(f32, @floatFromInt(i)) / 11.0;
        d = @min(d, seg(x, q.y, path[i - 1][0] * r, path[i - 1][1], path[i][0] * r, path[i][1]) - 0.017 * k);
    }
    return @min(d, seg(x, q.y, -0.58 * r, 0.39, -0.50 * r, 0.16) - 0.006); // one thin fork
}
fn seg(x: f32, y: f32, ax: f32, ay: f32, bx: f32, by: f32) f32 {
    const dx = bx - ax;
    const dy = by - ay;
    const t = sat(((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy));
    return @sqrt((x - ax - dx * t) * (x - ax - dx * t) + (y - ay - dy * t) * (y - ay - dy * t));
}
/// Found sherds let into the wall. Areas fall off roughly 5 : 1.
fn patchD(q: V, i: usize) f32 {
    const P = struct { o: [2]f32, pts: []const [2]f32 };
    const list = [_]P{
        .{ .o = .{ 0.31, -0.36 }, .pts = &.{ .{ -0.13, -0.08 }, .{ 0.04, -0.15 }, .{ 0.15, -0.03 }, .{ 0.09, 0.13 }, .{ -0.10, 0.11 } } },
        .{ .o = .{ 0.10, 0.22 }, .pts = &.{ .{ -0.05, -0.04 }, .{ 0.05, -0.05 }, .{ 0.03, 0.06 } } },
    };
    if (q.x < 0.12) return 1;
    return s.poly(q.z - list[i].o[1], q.y - list[i].o[0], list[i].pts);
}
fn edgeAngle(j: usize, y: f32) f32 {
    const f: f32 = @floatFromInt(j);
    const zig = @abs(@mod(y * (2.6 + 0.7 * f) + f * 0.37, 1) - 0.5) - 0.25;
    return sk.vat.edges[j] * pi / 180.0 + zig * (0.22 + 0.05 * f);
}
fn sherd(p: V, i: usize) S {
    const q = axis(p);
    const d = vatD(q);
    var body = smax(d, -(d + 0.060), 0.004);
    const a = std.math.atan2(q.z, q.x);
    const mid = sk.vat.mid(i);
    const r = @max(rxz(q), 0.05);
    const hi = wrap(a - mid) - (edgeAngle(i + 1, q.y) - mid);
    const lo = (edgeAngle(i, q.y) - mid) - wrap(a - mid);
    const wedge = @max(hi, lo) * r * 0.85;
    if (i == 0) body = smax(body, -mouthD(p), 0.01);
    body = @max(body, @max(q.y - 0.95, -0.47 - q.y));
    const solid = @max(body, wedge + 0.0015);
    if (wedge > -0.005) return m(solid, c(.soot)); // broken clay is dark inside; no gilding here
    var out = m(solid, if (q.y < -0.30 + 0.05 * s.noise(q, 5)) c(.soot) else c(.clay));
    if (i == 0 or i == 5) {
        const p0 = patchD(q, 0);
        const p1 = patchD(q, 1);
        if (p0 < 0.012) out = m(solid + (if (p0 > 0) @as(f32, 0.010) else -0.004), if (p0 > 0) c(.soot) else c(.celadon));
        if (p1 < 0.008) out = m(solid + (if (p1 > 0) @as(f32, 0.008) else -0.003), if (p1 > 0) c(.soot) else c(.porcelain));
    }
    return out;
}
fn sherdFn(comptime i: usize) *const fn (V) S {
    return struct {
        fn f(p: V) S {
            return sherd(p, i);
        }
    }.f;
}
fn pSeam(p: V) S { // its own mesh: a bead of gold, razor edged
    const q = axis(p);
    return m(@max(seamD(q), @abs(vatD(q) - 0.002) - 0.014), c(.gold));
}
/// Kiln mouth: hand-set bricks, no two alike, and two bars where there were three.
fn pDoor(p: V) S {
    const d = vatD(axis(p));
    const mo = mouthD(p);
    const z = p.z - mouth_o.z;
    const y = p.y - mouth_o.y;
    const a = std.math.atan2(y, z);
    const cuts = [_]f32{ -2.35, -0.80, -0.15, 0.62, 1.05, 1.95, 2.75, 3.6 };
    var gap: f32 = 1;
    var lift: f32 = 0;
    for (cuts, 0..) |k, i| {
        gap = @min(gap, @abs(a - k) * 0.13);
        if (a > k) lift = s.hash(@floatFromInt(i), 3, 7) * 0.030;
    }
    var r = m(@max(@max(@abs(mo - 0.028) - 0.029, @abs(d) - 0.032 - lift), 0.007 - gap), c(.soot));
    r = u(r, m(@max(@max(@abs(z + 0.012 - 0.12 * y) - 0.012, @abs(d + 0.012) - 0.013), mo - 0.015), c(.wood)));
    r = u(r, m(@max(@max(@abs(z - 0.058 + 0.05 * y) - 0.015, @abs(d + 0.012) - 0.014), mo - 0.015), c(.wood)));
    r = u(r, m(@max(@max(@max(@abs(z + 0.068) - 0.011, @abs(d + 0.012) - 0.012), mo - 0.015), y + 0.05), c(.wood))); // snapped
    return r;
}
fn pCore(p: V) S {
    const q = axis(p);
    const d = ell(q, v(-0.02, 0.18, 0), v(0.34, 0.52, 0.40));
    const w = s.chisel(p, 4.6);
    const in_mouth = mouthD(p) < 0.04;
    if (w < 0.13 or in_mouth) return m(d + 0.012, c(.ms_amber));
    return m(d - 0.010 * s.smooth(0.13, 0.3, w), c(.soot));
}
/// Two ropes of different weight, crossing once; they hold the flue on. They stay when the vat flies.
fn pRope(p: V) S {
    const q = axis(p);
    const d = vatD(q);
    const a = std.math.atan2(q.z, q.x);
    const t1 = q.y - 0.50 - 0.16 * @sin(a + 0.6);
    const tw = 0.004 * @sin(a * 46 + q.y * 30);
    var r = m(@sqrt(t1 * t1 + (d - 0.014) * (d - 0.014)) - 0.024 + tw, c(.hemp));
    const t2 = q.y - 0.44 + 0.30 * @sin(a * 1.0 + 2.2);
    r = u(r, m(@sqrt(t2 * t2 + (d - 0.010) * (d - 0.010)) - 0.014 + tw * 0.5, c(.hemp)));
    // Knot on the right flank, with a loose tail
    const k = arr(sk.vat.place(.{ 0.10, 0.56, 0.50 }));
    r = u(r, m(ell(p, k, v(0.055, 0.045, 0.05)) + tw, c(.hemp)));
    r = u(r, m(cap(p, k, k.add(v(0.05, -0.24, 0.06)), 0.018, 0.010), c(.hemp)));
    return r;
}
/// The foot of the vat and the yoke: what is left standing when everything else is in the air.
fn pFrame(p: V) S {
    const q = axis(p);
    const d = vatD(q);
    var r = m(@max(@abs(d + 0.03) - 0.034, @abs(q.y + 0.50) - 0.05), c(.soot));
    r = u(r, m(cap(p, v(-0.22, 0.90, 0.14), v(-0.30, 1.40, 0.32), 0.055, 0.05), c(.wood)));
    r = u(r, m(cap(p, v(-0.30, 1.30, 0.32), v(0.10, 1.24, 0.40), 0.045, 0.06), c(.wood)));
    r = u(r, m(cap(p, v(0.0, 1.10, 0.10), v(0.14, 1.22, -0.58), 0.06, 0.055), c(.wood)));
    r = u(r, m(cap(p, v(0.0, 0.80, 0.0), v(0.02, 1.20, 0.20), 0.10, 0.07), c(.wood)));
    r = u(r, m(cap(p, v(0.05, 1.18, 0.24), v(0.36, 1.26, 0.26), 0.07, 0.06), c(.wood)));
    return r;
}

/// Plain cloth bound round the belly: the quiet that everything else is heard against.
fn pWrap(p: V) S {
    const q = axis(p);
    const d = vatD(q);
    const a = std.math.atan2(q.z, q.x);
    // Hitched up high on his right, slipping under the door at the front
    const top = 0.80 + 0.13 * sat(@sin(a - 0.35)) - 0.06 * sat(@cos(a)) + 0.05 * sat(-@cos(a)) + 0.02 * @sin(a * 3.0 + 1.0);
    const reg = @max(p.y - top, 0.46 + 0.05 * @abs(@mod(a * 1.3, 1) - 0.5) - p.y);
    const fold = 0.016 * @sin(p.y * 38 + 2.2 * @sin(a * 2 + 1)) * s.smooth(0.5, 0.0, @abs(p.y - top) * 2) + 0.012 * s.noise(q, 4);
    const roll = 0.020 * s.smooth(0.05, 0.0, @abs(p.y - top + 0.02));
    return m(@max(@abs(d - 0.030 - fold - roll * 0.5) - 0.022 - roll * 0.5, reg) * 0.8, c(.linen));
}

// ---------------------------------------------------------------- flues

fn pFlue(p: V) S { // tall and dead straight: the counter to every curve
    const q = p.sub(v(-0.30, 1.66, 0.34));
    const bow = q.x;
    _ = bow;
    var d = cyl(q, v(0, 0, 0), 0.108, 0.086, 0.72, 0.015);
    const joint = @abs(q.y - 0.16);
    d -= 0.016 * s.smooth(0.05, 0.035, joint) + 0.010 * s.smooth(0.03, 0.02, @abs(q.y + 0.44));
    var r = m(d + s.noise(p, 6) * 0.010, c(.soot));
    // Lip, bitten on one side
    const lip = smax(cyl(q, v(0, 0.70, 0), 0.125, 0.130, 0.055, 0.015), -sph(q, v(0.10, 0.78, -0.09), 0.10), 0.01);
    r = u(r, m(lip, c(.soot)));
    r.d = smax(r.d, -cyl(q, v(0, 0.74, 0), 0.075, 0.08, 0.10, 0.005), 0.008);
    r = u(r, m(cyl(q, v(0, 0.655, 0), 0.08, 0.08, 0.02, 0.004), c(.ms_amber)));
    return r;
}
fn pStump(p: V) S { // the other one, long gone
    const q = s.rx(p, v(-0.42, 1.78, -0.34), -0.35);
    const cut = q.y - 0.05 - 0.38 * q.z - 0.2 * q.x + 0.07 * s.noise(p, 9);
    const d = smax(cyl(q, v(0, 0, 0), 0.172, 0.150, 0.26, 0.015), cut, 0.008);
    const hollow = smax(d, -cyl(q, v(0, 0.2, 0), 0.100, 0.100, 0.3, 0.01), 0.008);
    return m(hollow + s.noise(p, 5) * 0.015, if (cut > -0.018) c(.soot) else c(.clay));
}

// ------------------------------------------------------------------ head

const head_c = v(0.44, 1.38, 0.27);
fn headSpace(p: V) V { // the old mask sculpt, shrunk and moved off centre
    const k: f32 = 1.06;
    return v((p.x - head_c.x) / k + 0.03, (p.y - head_c.y) / k + 1.865, (p.z - head_c.z) / k);
}
fn pMask(p: V) S {
    const q = headSpace(p);
    var r = A.mask(.{ .male = true, .glow = .ms_amber, .mark = .none }, q);
    const z = s.mirrorZ(q);
    // One brow heavier than the other; a whisker on the left only
    const w: f32 = if (q.z > 0) 0.013 else 0.019;
    r = A.su(r, m(cap(z, v(0.128, 1.898, 0.018), v(0.086, 1.882 - (w - 0.013), 0.098), w, 0.006), c(.porcelain)), 0.012);
    r = u(r, m(cap(q, v(0.126, 1.802, -0.012), v(0.112, 1.690, -0.060), 0.013, 0.005), c(.hemp)));
    r = u(r, m(cap(q, v(0.122, 1.765, 0), v(0.146, 1.600, -0.02), 0.022, 0.004), c(.hemp)));
    r = u(r, m(ell(q, v(-0.06, 1.87, 0), v(0.10, 0.13, 0.105)), c(.linen)));
    r.d *= 1.0;
    return r;
}
fn hatSpace(p: V) V { // scaled down: the hat is a note, not a second body
    return s.rx(s.rz(p, v(0.395, 1.515, 0.275), -0.30), v(0, 0, 0), -0.36).mul(1.0 / 0.84);
}
fn pHat(p: V) S {
    const q = hatSpace(p);
    const rr = rxz(q);
    const a = std.math.atan2(q.z, q.x);
    const wav = 0.016 * @sin(a * 2 + 0.8) * rr / 0.34; // warped brim
    const top = 0.21 - rr * 0.60 + 0.030 * @sin(sat(rr / 0.34) * pi);
    var d = @max(q.y - top - wav, top + wav - 0.048 - q.y) * 0.82;
    d = @max(d, rr - 0.350 - 0.010 * @sin(a * 7));
    // Bite out of the right brim, and a split running in from it
    d = smax(d, -sph(q, v(0.06, 0.02, 0.385), 0.145), 0.006);
    d = smax(d, -(@max(@abs(q.x - 0.07 - 0.3 * (q.z - 0.22)) - 0.008, 0.13 - q.z)), 0.004);
    // Weave: spiral strands
    d -= 0.0035 * @sin(rr * 118 + a * 2.0);
    return m(d * 0.84, c(.bamboo));
}
fn pHatTrim(p: V) S {
    const q = hatSpace(p);
    var r = m(1, 0);
    // Ribs at uneven angles; one has slipped
    for ([_]f32{ -2.9, -1.75, -1.2, 0.25, 1.95, 2.3 }, 0..) |a, i| {
        const t: f32 = if (i == 3) 0.30 else 0.345;
        const e = v(@cos(a) * t, 0.21 - t * 0.60 + 0.016 + 0.016 * @sin(a * 2 + 0.8), @sin(a) * t);
        r = u(r, m(cap(q, v(0, 0.215, 0), e, 0.011, 0.008), c(.wood)));
    }
    r.d *= 0.84;
    return r;
}

// ------------------------------------------------------------------ arms

/// Right: sleeve rolled hard, bare clay forearm, one turn of rope.
fn pArmR(p: V) S {
    const q = p.sub(v(0.06, 0, 0.46));
    var r = m(cap(q, v(0, 1.24, 0), v(0, 1.02, 0), 0.105, 0.088) + 0.008 * @sin(p.y * 40 + p.x * 14) + s.noise(p, 6) * 0.016, c(.linen));
    r = u(r, m(s.torus(q, v(0, 1.02, 0), 0.086, 0.030) + 0.006 * @sin(std.math.atan2(q.z, q.x) * 5), c(.linen)));
    r = u(r, m(sph(q, v(0, 0.95, 0), 0.064), c(.wood)));
    return r;
}
fn pForeR(p: V) S {
    const q = p.sub(v(0.06, 0, 0.46));
    var r = m(cap(q, v(0, 0.92, 0), v(0, 0.70, 0), 0.058, 0.046) + s.noise(p, 9) * 0.006, c(.clay));
    r = u(r, m(smax(s.torus(q, v(0.0, 0.80, 0), 0.052, 0.014), 0.004 * @sin(p.x * 160), 0.002), c(.hemp)));
    r = u(r, fist(q.sub(v(0, 0.59, 0)), 0.92));
    return r;
}
/// Left: long torn sleeve over a thinner arm, open hand.
fn pArmL(p: V) S {
    const q = p.sub(v(0.14, 0, -0.70));
    return m(cap(q, v(0, 1.26, 0), v(0.0, 0.98, 0), 0.085, 0.080) + 0.008 * @sin(p.y * 40 + p.z * 20), c(.linen));
}
fn pForeL(p: V) S {
    const q = p.sub(v(0.14, 0, -0.70));
    const t = sat((0.98 - p.y) / 0.26);
    const hem = 0.76 + 0.05 * @abs(@mod(std.math.atan2(q.z, q.x) * 0.8, 1) - 0.5);
    var r = m(smax(cap(q, v(0, 0.98, 0), v(0.01, 0.74, 0), 0.080, 0.105) + 0.008 * @sin(p.y * 36), hem - p.y, 0.006), c(.linen));
    _ = t;
    r = u(r, m(cap(q, v(0, 0.80, 0), v(0, 0.70, 0), 0.040, 0.036), c(.clay)));
    // Open palm: the mending hand
    const h = q.sub(v(0.01, 0.645, 0));
    r = u(r, m(ell(h, v(0, 0, 0), v(0.050, 0.058, 0.026)), c(.clay)));
    for ([_][3]f32{ .{ 0.040, -0.095, 0.0 }, .{ 0.014, -0.115, 0.004 }, .{ -0.014, -0.108, 0.0 }, .{ -0.040, -0.078, -0.006 } }) |f| r = u(r, m(cap(h, v(f[0] * 0.8, -0.03, 0), v(f[0], f[1], f[2]), 0.015, 0.012), c(.clay)));
    r = u(r, m(cap(h, v(0.040, 0.01, 0.01), v(0.085, -0.035, 0.025), 0.016, 0.013), c(.clay)));
    return r;
}
fn fist(q0: V, k: f32) S {
    const q = q0.mul(1 / k);
    var d = s.box(q, v(0, 0.02, 0.0), v(0.060, 0.056, 0.050), 0.032);
    for (0..4) |i| {
        const x = -0.045 + @as(f32, @floatFromInt(i)) * 0.030;
        d = smin(d, cap(q, v(x, 0.03, 0.052), v(x, -0.03, 0.050), 0.017, 0.016), 0.008);
    }
    d = smin(d, cap(q, v(0.055, 0.03, -0.01), v(0.065, -0.02, 0.03), 0.020, 0.016), 0.012);
    return m(d * k, c(.clay));
}
/// The jewel: a piece of somebody else's vase, worn like a trophy. Bare white, one rust brushstroke, a broken rim.
fn pJewel(p: V) S {
    const q = s.rx(s.rz(p, v(0.10, 1.42, -0.67), -0.12), v(0, 0, 0), -0.42);
    const sh = @abs(ell(q, v(0, 0, 0), v(0.24, 0.22, 0.215))) - 0.028;
    const a = std.math.atan2(q.z, q.x);
    const rim = -0.03 + 0.05 * @sin(a * 2 + 0.4) + 0.045 * (@abs(@mod(a * 0.9 + 0.3, 1) - 0.5));
    const d = smax(sh, rim - q.y, 0.008);
    var r = m(d, c(.porcelain));
    if (q.y - rim < 0.016) r = m(d + 0.002, c(.clay)); // raw biscuit at the break
    // One painted grass stroke and a ring, nothing more
    const t = q.y - 0.02;
    const st = @abs(q.x - 0.05 + 0.9 * t * t - 0.10 * t) - 0.020 * sat(1 - t / 0.22);
    const st2 = @abs(q.x - 0.02 - 1.1 * t) - 0.013 * sat(1 - t / 0.16);
    if (q.z < -0.02 and t > 0 and (st < 0 or st2 < 0)) r.m = c(.rust);
    if (@abs(q.y - 0.172) < 0.005) r.m = c(.rust);
    return r;
}

// ------------------------------------------------------------------ legs

fn pLegR(p: V) S { // trouser rolled above the knee
    const q = p.sub(v(0, 0, 0.15));
    var r = m(cap(q, v(0, 0.70, 0), v(0.01, 0.44, 0), 0.135, 0.105) + 0.010 * @sin(p.y * 46 + p.x * 12), c(.linen));
    r = u(r, m(s.torus(q, v(0.01, 0.42, 0), 0.088, 0.028), c(.linen)));
    return r;
}
fn pShinR(p: V) S {
    const q = p.sub(v(0, 0, 0.15));
    return m(cap(q, v(0.01, 0.40, 0), v(0, 0.12, 0), 0.066, 0.050) + s.noise(p, 8) * 0.008, c(.clay));
}
fn pLegL(p: V) S {
    const q = p.sub(v(0, 0, -0.15));
    return m(cap(q, v(0, 0.70, 0), v(0.01, 0.38, 0), 0.130, 0.108) + 0.012 * @sin(p.y * 38 + p.z * 18), c(.linen));
}
fn pShinL(p: V) S { // bound from ankle to knee, the wraps uneven
    const q = p.sub(v(0, 0, -0.15));
    const w = @mod(p.y * 15 + std.math.atan2(q.z, q.x) * 0.5 + 0.6 * s.noise(p, 3), 1);
    return m(cap(q, v(0.01, 0.40, 0), v(0, 0.12, 0), 0.092, 0.064) - 0.010 * s.smooth(0.0, 0.5, w), c(.hemp));
}
fn foot(p: V, z: f32, x: f32) f32 {
    const q = p.sub(v(x, 0, z));
    var d = ell(q, v(0.07, 0.045, 0), v(0.155, 0.062, 0.088));
    d = smin(d, cap(q, v(0, 0.12, 0), v(0, 0.06, 0), 0.055, 0.066), 0.04);
    return smax(d, 0.004 - p.y, 0.01);
}
fn pFootR(p: V) S { // bare
    const d = foot(p, 0.15, 0);
    var r = m(d, c(.clay));
    if (p.x > 0.14 and @abs(@mod((p.z - 0.15) * 22, 1) - 0.5) > 0.42) r.d += 0.006;
    return r;
}
fn pFootL(p: V) S { // straw sandal
    const d = foot(p, -0.15, 0);
    var r = m(d, c(.hemp));
    r.d -= 0.005 * @sin(p.x * 70);
    r = u(r, m(@max(d - 0.012, @abs(p.x - 0.10 - (p.y - 0.05) * 0.6) - 0.020), c(.wood)));
    return r;
}

// ----------------------------------------------------------------- cloth

fn sheet(p: V, x: f32, w0: f32, w1: f32, z0: f32, skew: f32, y0: f32, y1: f32, amp: f32) f32 {
    const t = sat((y0 - p.y) / (y0 - y1));
    const z = p.z - z0 - skew * t;
    const half = w0 + (w1 - w0) * t;
    const torn = 0.07 * @abs(@mod(z * 4.1 + 0.13, 1) - 0.5) + 0.05 * @abs(@mod(z * 9.7, 1) - 0.5) + 0.25 * z;
    const reg = @max(@max(p.y - y0, y1 + torn - p.y), @abs(z) - half);
    const bow = x + amp * @sin(z * 17 + p.y * 5) * t + 0.9 * z * z * (if (x > 0) @as(f32, -1) else 1);
    return @max(@abs(p.x - bow) - 0.020, reg) * 0.8;
}
fn pApron(p: V) S { // plain work apron, off centre
    return m(sheet(p, 0.22, 0.12, 0.17, 0.08, 0.08, 0.80, 0.24, 0.018), c(.linen));
}
/// The only team colour on the body: one cloth thrown over the hump, falling down the back.
fn pShawl(p: V) S {
    const q = axis(p);
    const d = vatD(q);
    const a = std.math.atan2(q.z, q.x);
    const da = wrap(a - 2.75);
    const edge = @abs(da) - 0.78 - 0.16 * @sin(q.y * 9) - 0.25 * (q.y - 0.4);
    const reg = @max(@max(edge * 0.4, 0.20 + 0.10 * @abs(@mod(a * 2.2, 1) - 0.5) - q.y), q.y - 0.83);
    const fold = 0.010 * @sin(a * 13 + q.y * 5);
    return m(@max(@abs(d - 0.036 - fold) - 0.023, reg) * 0.85, c(.dye));
}
fn pTail(p: V) S {
    return m(sheet(p, -0.40, 0.15, 0.21, 0.04, 0.12, 1.04, 0.22, 0.030), c(.dye));
}
fn pBelt(p: V) S {
    const b = ell(p, v(0, 0.74, 0), v(0.215, 0.16, 0.235));
    var r = m(b, c(.linen));
    r = u(r, m(@max(@abs(b) - 0.022, @abs(p.y - 0.75 - 0.10 * p.z) - 0.028) + 0.005 * @sin(std.math.atan2(p.z, p.x) * 40), c(.hemp)));
    // The one cup he could not finish
    const q = s.rz(p, v(0.17, 0.60, -0.21), 0.35);
    r = u(r, m(cap(p, v(0.18, 0.74, -0.18), v(0.172, 0.63, -0.21), 0.008, 0.008), c(.hemp)));
    r = u(r, m(smax(@abs(ell(q, v(0, 0.015, 0), v(0.056, 0.060, 0.056))) - 0.009, q.y - 0.026 + 0.03 * @sin(std.math.atan2(q.z, q.x) * 2), 0.004), c(.porcelain)));
    return r;
}

// --------------------------------------------------------------- hammer

/// A field mill on a haft cut from a branch: rough stone, one end worn smaller.
fn pMill(pin: V) S {
    const p = v(pin.x - 0.06, pin.y - 0.59, pin.z - 0.46);
    const bend = 0.016 * @sin(p.y * 3.4 + 0.6);
    var r = m(cap(v(p.x - bend, p.y, p.z), v(0, -0.64, 0), v(0, 0.84, 0), 0.026, 0.036) + s.noise(p, 9) * 0.008, c(.wood));
    r = u(r, m(sph(p, v(0.024, -0.26, 0.018), 0.034), c(.wood))); // knot in the branch
    r = u(r, m(@max(cap(p, v(0, -0.07, 0), v(0, 0.09, 0), 0.043, 0.043), @sin(p.y * 150 + std.math.atan2(p.z, p.x)) * 0.004), c(.hemp)));
    const q = s.rz(p, v(0, 0.76, 0), pi / 2.0);
    const pts = comptime s.spline(&.{ .{ 0, -0.27 }, .{ 0.13, -0.27 }, .{ 0.165, -0.19 }, .{ 0.180, 0.02 }, .{ 0.222, 0.23 }, .{ 0.19, 0.31 }, .{ 0, 0.31 } });
    const a = std.math.atan2(q.z, q.x);
    const chip = 0.030 * s.smooth(0.20, 0.0, s.chisel(q, 3.1)) * s.smooth(0.0, 0.25, @abs(q.y));
    const dress = 0.006 * s.smooth(0.25, 0.0, @abs(@mod(a * 1.9 + 0.3, 1) - 0.5)) * s.smooth(0.22, 0.1, @abs(q.y));
    r = u(r, m(s.poly(rxz(q), q.y, &pts) - 0.014 + chip + dress + s.noise(q, 5) * 0.012, c(.grit)));
    r = u(r, m(@max(@abs(rxz(q) - 0.190) - 0.018, @abs(q.y - 0.07) - 0.022), c(.hemp)));
    // One sealing slip
    const t = s.rx(p, v(0.0, 0.46, 0.05), 0.16);
    r = u(r, m(@max(@max(@max(t.y, -0.22 - t.y), @abs(t.x) - 0.030), @abs(t.z - 0.010 * @sin(t.y * 22)) - 0.011) * 0.85, c(.hemp)));
    return r;
}

const whole = [_]A.Link{.{ .b = .chest }};
fn one(comptime b: A.B) []const A.Link {
    return &.{.{ .b = b }};
}
fn sherdPart(comptime i: usize) Part {
    const bones = [_]A.B{ .shell0, .shell1, .shell2, .shell3, .shell4, .shell5 };
    return .{ .name = "sherd", .f = sherdFn(i), .lo = v(-0.66, 0.40, -0.92), .hi = v(0.62, 1.86, 0.62), .cell = 0.0135, .chain = one(bones[i]) };
}
pub const parts = [_]Part{
    sherdPart(0),
    sherdPart(1),
    sherdPart(2),
    sherdPart(3),
    sherdPart(4),
    sherdPart(5),
    .{ .name = "seam", .f = pSeam, .lo = v(0.02, 0.86, -0.92), .hi = v(0.62, 1.70, 0.12), .cell = 0.0085, .chain = one(.shell0) },
    .{ .name = "door", .f = pDoor, .lo = v(0.16, 0.74, -0.20), .hi = v(0.62, 1.24, 0.24), .cell = 0.0090, .chain = one(.shell0) },
    .{ .name = "core", .f = pCore, .lo = v(-0.50, 0.60, -0.70), .hi = v(0.46, 1.72, 0.50), .cell = 0.020, .chain = &whole, .loose = true },
    .{ .name = "rope", .f = pRope, .lo = v(-0.70, 0.80, -0.95), .hi = v(0.66, 1.84, 0.70), .cell = 0.0125, .chain = &whole, .loose = true },
    .{ .name = "frame", .f = pFrame, .lo = v(-0.50, 0.46, -0.70), .hi = v(0.50, 1.52, 0.52), .cell = 0.018, .chain = &whole, .loose = true },
    .{ .name = "wrap", .f = pWrap, .lo = v(-0.62, 0.36, -0.62), .hi = v(0.62, 1.06, 0.66), .cell = 0.0140, .chain = &whole, .loose = true },
    .{ .name = "flue", .f = pFlue, .lo = v(-0.46, 0.90, 0.18), .hi = v(-0.14, 2.48, 0.50), .cell = 0.0130, .chain = &whole },
    .{ .name = "stump", .f = pStump, .lo = v(-0.64, 1.44, -0.62), .hi = v(-0.20, 2.16, -0.08), .cell = 0.0130, .chain = one(.shell_r) },
    .{ .name = "mask", .f = pMask, .lo = v(0.22, 1.06, 0.12), .hi = v(0.64, 1.58, 0.42), .cell = 0.0066, .chain = one(.head) },
    .{ .name = "hat", .f = pHat, .lo = v(-0.02, 1.28, -0.12), .hi = v(0.78, 1.82, 0.68), .cell = 0.0100, .chain = one(.head) },
    .{ .name = "hat_trim", .f = pHatTrim, .lo = v(-0.06, 1.28, -0.16), .hi = v(0.78, 1.84, 0.68), .cell = 0.0095, .chain = one(.head) },
    .{ .name = "arm_r", .f = pArmR, .lo = v(-0.10, 0.86, 0.30), .hi = v(0.22, 1.38, 0.62), .cell = 0.0125, .chain = one(.arm_r) },
    .{ .name = "fore_r", .f = pForeR, .lo = v(-0.06, 0.48, 0.34), .hi = v(0.18, 1.00, 0.58), .cell = 0.0090, .chain = one(.fore_r) },
    .{ .name = "arm_l", .f = pArmL, .lo = v(0.02, 0.86, -0.82), .hi = v(0.26, 1.38, -0.58), .cell = 0.0125, .chain = one(.arm_l) },
    .{ .name = "fore_l", .f = pForeL, .lo = v(0.0, 0.50, -0.84), .hi = v(0.28, 1.08, -0.56), .cell = 0.0090, .chain = one(.fore_l) },
    .{ .name = "jewel", .f = pJewel, .lo = v(-0.28, 1.14, -1.04), .hi = v(0.48, 1.80, -0.34), .cell = 0.0105, .chain = one(.shell_l) },
    .{ .name = "leg_r", .f = pLegR, .lo = v(-0.18, 0.34, -0.02), .hi = v(0.18, 0.86, 0.32), .cell = 0.0145, .chain = one(.thigh_r) },
    .{ .name = "shin_r", .f = pShinR, .lo = v(-0.10, 0.06, 0.05), .hi = v(0.12, 0.50, 0.25), .cell = 0.0120, .chain = one(.shin_r) },
    .{ .name = "leg_l", .f = pLegL, .lo = v(-0.18, 0.24, -0.32), .hi = v(0.18, 0.86, 0.02), .cell = 0.0145, .chain = one(.thigh_l) },
    .{ .name = "shin_l", .f = pShinL, .lo = v(-0.13, 0.04, -0.28), .hi = v(0.14, 0.52, -0.02), .cell = 0.0115, .chain = one(.shin_l) },
    .{ .name = "foot_r", .f = pFootR, .lo = v(-0.12, -0.02, 0.04), .hi = v(0.26, 0.20, 0.26), .cell = 0.0105, .chain = one(.foot_r) },
    .{ .name = "foot_l", .f = pFootL, .lo = v(-0.12, -0.02, -0.27), .hi = v(0.27, 0.21, -0.03), .cell = 0.0105, .chain = one(.foot_l) },
    .{ .name = "apron", .f = pApron, .lo = v(0.06, 0.16, -0.22), .hi = v(0.36, 0.84, 0.46), .cell = 0.0115, .chain = one(.skirt_f), .loose = true },
    .{ .name = "shawl", .f = pShawl, .lo = v(-0.72, 0.90, -0.80), .hi = v(0.50, 1.90, 0.60), .cell = 0.0130, .chain = &whole, .loose = true },
    .{ .name = "tail", .f = pTail, .lo = v(-0.52, 0.14, -0.34), .hi = v(-0.20, 1.08, 0.56), .cell = 0.0130, .chain = &.{ .{ .b = .cape0 }, .{ .b = .cape1, .y = 0.81 }, .{ .b = .cape2, .y = 0.64 }, .{ .b = .cape3, .y = 0.47 }, .{ .b = .cape4, .y = 0.30 } }, .band = 0.10, .loose = true },
    .{ .name = "belt", .f = pBelt, .lo = v(-0.28, 0.48, -0.32), .hi = v(0.32, 0.94, 0.30), .cell = 0.0115, .chain = one(.hips) },
    .{ .name = "mill", .f = pMill, .lo = v(-0.36, -0.10, 0.16), .hi = v(0.48, 1.66, 0.76), .cell = 0.0125, .chain = one(.weapon), .loose = true },
};
