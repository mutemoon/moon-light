//! 隙 — spec: docs/heroes.md#ash (silhouette A 前倾). A thin 梅瓶 of wood-fired stoneware, pitched forward.
//! Rules at work: one exaggeration (the full shoulder high on a thin body), one straight (the blade), one jewel (the half mask),
//! one gold seam (the kiln crack in the blade). The ash glaze runs down the right side only: that side faced the fire.
const std = @import("std");
const A = @import("anatomy.zig");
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
const sph = A.sph;
const Part = A.Part;
const c = A.c;
const sat = A.sat;

fn rxz(p: V) f32 {
    return @sqrt(p.x * p.x + p.z * p.z);
}

// ------------------------------------------------------------------ vase

const foot = v(0.0, 0.80, 0.0);
const pitch: f32 = 0.30;
/// Body space -> vase space (foot at the origin, axis up).
fn vs(p: V) V {
    return s.rz(p, foot, -pitch);
}
/// Thin foot, slow swell, the shoulder high and full, then a sudden small neck.
const vase_pts = s.spline(&.{ .{ 0, -0.02 }, .{ 0.10, -0.02 }, .{ 0.125, 0.10 }, .{ 0.17, 0.30 }, .{ 0.27, 0.50 }, .{ 0.285, 0.57 }, .{ 0.19, 0.665 }, .{ 0.074, 0.70 }, .{ 0.066, 0.74 }, .{ 0.084, 0.765 }, .{ 0, 0.77 } });
fn vaseD(q: V) f32 {
    // Thrown fast: the rings wander, one dent where the thrower's thumb slipped.
    const w = s.noise(q, 2.3) * 0.016 + s.noise(q, 7.1) * 0.005;
    const ring = 0.0028 * @sin(q.y * 70 + 2.5 * s.noise(q, 3.0)) * s.smooth(0.05, 0.40, q.y);
    const neck = 0.004 * @sin(q.y * 260) * s.smooth(0.63, 0.67, q.y); // finger rings where he pulled the neck up
    const dent = 0.018 * @exp(-(q.x - 0.20) * (q.x - 0.20) * 90 - (q.y - 0.36) * (q.y - 0.36) * 60 - (q.z + 0.08) * (q.z + 0.08) * 90);
    return s.poly(rxz(v(q.x * 1.16, 0, q.z)), q.y, &vase_pts) + w + ring + dent + neck;
}
/// Where the ash fell and ran: right side, from the shoulder down, drips of unequal length.
fn glazeD(q: V) f32 {
    const a = std.math.atan2(q.z, q.x); // 0 front, +pi/2 right
    const side = @abs(a - 1.35) - 0.54 - 0.10 * s.noise(q, 4.0);
    const run = 0.52 - 0.13 * @max(0, @sin(a * 7.3 + 0.6)) - 0.09 * @max(0, @sin(a * 13.1 + 2.0)) - 0.05 * s.noise(q, 6);
    return @max(side, run - q.y);
}
fn pVase(p: V) S {
    const q = vs(p);
    const d = vaseD(q);
    if (glazeD(q) < 0) return m(d - 0.0035, c(.celadon));
    // the burnt-dark belly where the flame licked
    return m(d, if (q.y < 0.18 or (q.x < -0.12 and q.y < 0.40)) c(.soot) else c(.clay));
}

// ------------------------------------------------------------------ head

const head_o = v(0.37, 1.62, 0.01);
fn pHead(p: V) S {
    const q = s.rz(p, head_o, -0.25);
    var r = m(ell(q, v(0, 0, 0), v(0.105, 0.118, 0.092)) + s.noise(p, 9) * 0.004, c(.soot));
    // Half mask on his left only (-z); the edge where the other half melted is a ragged line.
    const edge = q.z + 0.006 + 0.010 * @sin(q.y * 70) + 0.006 * @sin(q.y * 150 + 1);
    const shell = smax(smax(ell(q, v(0.012, 0.002, -0.004), v(0.110, 0.124, 0.098)), edge, 0.003), -0.01 - q.x, 0.01);
    r = u(r, m(shell, c(.porcelain)));
    // the one eye slit, tilted
    const e = q.sub(v(0.098, 0.016, -0.040));
    if (@abs(e.y + 0.18 * e.z) < 0.006 and @abs(e.z) < 0.026 and e.x > -0.02) r = m(shell + 0.004, c(.ms_wisteria));
    // hairline crazing on the mask, one long, two short
    if (shell < 0.002 and q.x > 0.02) {
        const k1 = @abs(q.y - 0.03 - 0.4 * (q.z + 0.03) - 0.01 * @sin(q.z * 90));
        const k2 = @abs(q.z + 0.07 - 0.3 * q.y) + @max(0, q.y - 0.05);
        if (k1 < 0.0018 or k2 < 0.0015) r = m(shell + 0.001, c(.lacquer));
    }
    // a small knot of hemp behind, pulled to the right
    r = u(r, m(sph(q, v(-0.10, 0.06, 0.04), 0.040) + 0.004 * @sin(q.y * 120) + 0.003 * @sin(q.z * 170 + q.x * 60), c(.hemp)));
    return r;
}

// ------------------------------------------------------------------ arms

fn pArmR(p: V) S {
    const q = p.sub(v(0.16, 0, 0.26));
    return m(cap(q, v(0, 1.36, 0), v(0, 1.07, 0), 0.052, 0.040) + s.noise(p, 8) * 0.004, c(.clay));
}
fn pForeR(p: V) S {
    const q = p.sub(v(0.16, 0, 0.26)).add(v(0, 0.02, 0));
    var r = m(cap(q, v(0, 1.09, 0), v(0, 0.86, 0), 0.040, 0.034), c(.clay));
    // wrap: three turns, never evenly spaced
    for ([_][2]f32{ .{ 1.02, 0.020 }, .{ 0.96, 0.013 }, .{ 0.905, 0.024 } }) |w| r = u(r, m(s.torus(q, v(0, w[0], 0), 0.037, w[1] * 0.55), c(.linen)));
    // fist round the grip (grip runs along y here)
    r = u(r, m(s.box(q, v(0.005, 0.77, 0), v(0.034, 0.045, 0.030), 0.022), c(.clay)));
    return r;
}
fn pArmL(p: V) S {
    const q = p.sub(v(0.13, 0, -0.23));
    return m(cap(q, v(0, 1.34, 0), v(0, 1.06, 0), 0.046, 0.038) + s.noise(p, 8) * 0.004, c(.clay));
}
fn pForeL(p: V) S {
    const q = p.sub(v(0.13, 0, -0.23)).add(v(0, 0.02, 0));
    var r = m(cap(q, v(0, 1.08, 0), v(0, 0.86, 0), 0.036, 0.031), c(.clay));
    r = u(r, m(cap(q, v(0, 1.05, 0), v(0, 0.98, 0), 0.042, 0.040) + 0.003 * @sin(q.y * 200), c(.linen)));
    // open hand, long fingers
    const h = q.sub(v(0.0, 0.80, 0));
    r = u(r, m(ell(h, v(0, 0, 0), v(0.034, 0.045, 0.020)), c(.clay)));
    for ([_][3]f32{ .{ 0.028, -0.090, 0.004 }, .{ 0.008, -0.105, 0.0 }, .{ -0.014, -0.096, -0.003 }, .{ -0.030, -0.070, -0.004 } }) |f| r = u(r, m(cap(h, v(f[0] * 0.7, -0.03, 0), v(f[0], f[1], f[2]), 0.011, 0.008), c(.clay)));
    return r;
}

// ------------------------------------------------------------------ legs

fn pThighR(p: V) S {
    const q = p.sub(v(0, 0, 0.10));
    return m(cap(q, v(0, 0.84, 0), v(0.01, 0.47, 0), 0.056, 0.042) + 0.004 * @sin(p.y * 30 + p.x * 10), c(.linen));
}
fn pThighL(p: V) S {
    const q = p.sub(v(0, 0, -0.09));
    return m(cap(q, v(0, 0.84, 0), v(0.01, 0.48, 0), 0.052, 0.042) + 0.004 * @sin(p.y * 26 - p.x * 12), c(.linen));
}
/// Shin bound in hemp: the binding spirals, right pitched steep, left loose.
fn shin(p: V, z: f32, top: f32, turns: f32, phase: f32) S {
    const q = p.sub(v(0.01, 0, z));
    const d = cap(q, v(0, top, 0), v(0, 0.12, 0), 0.046, 0.032);
    const a = std.math.atan2(q.z, q.x);
    const band = @abs(@mod(q.y * turns + a / std.math.tau + phase, 1) - 0.5) - 0.18;
    return m(d - 0.006 * s.smooth(0.05, -0.05, band), if (band < 0 and q.y > 0.18) c(.hemp) else c(.clay));
}
fn pShinR(p: V) S {
    return shin(p, 0.10, 0.47, 11, 0.1);
}
fn pShinL(p: V) S {
    return shin(p, -0.09, 0.48, 7, 0.6);
}
/// Bird foot: three long toes forward, one back; the right foot splays wider.
fn birdFoot(p: V, z: f32, splay: f32, long: f32) S {
    const q = p.sub(v(0, 0, z));
    var d = ell(q, v(0.01, 0.07, 0), v(0.050, 0.050, 0.040));
    const toes = [_][3]f32{ .{ 0.19 * long, 0.012, splay }, .{ 0.17, 0.010, 0.0 }, .{ 0.15, 0.012, -splay * 0.8 }, .{ -0.09, 0.016, 0.01 } };
    for (toes) |t| d = smin(d, cap(q, v(0, 0.05, 0), v(t[0], t[1], t[2]), 0.022, 0.011), 0.014);
    return m(d, c(.clay));
}
fn pFootR(p: V) S {
    return birdFoot(p, 0.10, 0.075, 1.1);
}
fn pFootL(p: V) S {
    return birdFoot(p, -0.09, 0.05, 1.0);
}

// ------------------------------------------------------------------ gear

/// Hemp cord round the hips, knotted off-centre at the front left; a linen wrap under it.
fn pBelt(p: V) S {
    const q = vs(p);
    const r0 = s.poly(rxz(v(q.x * 1.16, 0, q.z)), q.y, &vase_pts);
    var r = m(@max(@abs(r0 + 0.004) - 0.010, @abs(q.y - 0.075 - 0.02 * q.z) - 0.040), c(.linen));
    r = u(r, m(@max(@abs(r0 - 0.004) - 0.008, @abs(q.y - 0.105 - 0.03 * q.z) - 0.011), c(.hemp)));
    r = u(r, m(sph(q, v(0.10, 0.10, -0.07), 0.024), c(.hemp)));
    return r;
}
/// The one trailing sash, from the belt at the back: narrow at the knot, widening, frayed; his only team colour.
fn pSash(p: V) S {
    const t = sat((0.94 - p.y) / 0.74);
    const z = p.z - 0.03 - 0.05 * @sin(t * 2.4);
    const half = 0.055 + 0.085 * t;
    const x = -0.17 - 0.03 * t - 0.012 * @sin(p.z * 30);
    const fray = 0.20 + 0.035 * @abs(@sin(p.z * 47)) + 0.02 * @abs(@sin(p.z * 113 + 1));
    const reg = @max(@max(p.y - 0.94, fray - p.y), @abs(z) - half);
    const d = @max(@abs(p.x - x) - 0.012, reg) * 0.8;
    return m(d, if (reg > -0.018 and p.y < fray + 0.03) c(.silk_ink) else c(.silk_team));
}
/// The half-burnt stick on his back: charred wood, the burnt end glowing his colour.
const stick_a = v(-0.24, 0.94, -0.20);
const stick_b = v(-0.04, 1.64, 0.24);
fn pStick(p: V) S {
    const ab = stick_b.sub(stick_a);
    const t = sat(p.sub(stick_a).dot(ab) / ab.dot(ab));
    var d = cap(p, stick_a, stick_b, 0.036, 0.026) + 0.0015 * @sin(t * 37) + s.noise(p, 14) * 0.004;
    // a knot halfway, a split near the bottom
    d = smin(d, sph(p, stick_a.add(ab.mul(0.46)).add(v(0.02, 0, 0.022)), 0.022), 0.01);
    var r = m(d, if (t > 0.78) c(.soot) else c(.wood));
    if (t > 0.965) r = m(d, c(.ms_wisteria));
    // two turns of hemp where it rests on the shoulder blade
    r = u(r, m(s.torus(s.rx(p.sub(stick_a.add(ab.mul(0.30))), v(0, 0, 0), 0.30), v(0, 0, 0), 0.038, 0.008), c(.hemp)));
    return r;
}
/// The blade, in the weapon frame (grip at the pivot, tip up): one shard of fired porcelain, single-edged, the edge forward.
/// A kiln crack runs along it, mended once in gold. The spine carries the ash of everything it has cut.
const grip = v(0.16, 0.72, 0.26);
fn pBlade(pin: V) S {
    const q = pin.sub(grip);
    // grip: bamboo, wrapped in hemp at uneven spacing
    var r = m(cap(q, v(0, -0.10, 0), v(0, 0.07, 0), 0.020, 0.018), c(.bamboo));
    for ([_][2]f32{ .{ -0.06, 0.006 }, .{ 0.0, 0.010 }, .{ 0.05, 0.007 } }) |w| r = u(r, m(s.torus(q, v(0, w[0], 0), 0.020, w[1] * 0.5), c(.hemp)));
    // blade outline in the x-y plane: long, gently curved back, the tip cut on the slant
    const y = q.y - 0.07;
    const bow = 0.012 * y * y * 4;
    const back = -0.020 - bow;
    const edge = 0.030 - 0.008 * y - bow;
    const tipcut = y - 0.76 + 0.9 * (q.x - back);
    const out = @max(@max(back - q.x, q.x - edge), @max(-y, tipcut));
    const d = s.bevel(out, q.z, 0.012, 0.6);
    var b = m(d, c(.porcelain));
    if (q.x - back < 0.007 and y > 0.04) b.m = c(.soot); // the ash on the spine
    // the kiln crack: one wandering line, gilded
    const crack = @abs(q.x - (back + 0.020 + 0.006 * @sin(y * 21))) - 0.0022;
    if (crack < 0 and y > 0.12 and y < 0.58) b = m(d - 0.0015, c(.gold));
    r = u(r, b);
    return r;
}

const whole = [_]A.Link{ .{ .b = .spine }, .{ .b = .chest, .y = 1.12 } };
fn one(comptime b: A.B) []const A.Link {
    return &.{.{ .b = b }};
}

pub const parts = [_]Part{
    .{ .name = "vase", .f = pVase, .lo = v(-0.36, 0.74, -0.36), .hi = v(0.62, 1.62, 0.36), .cell = 0.0110, .chain = &whole, .band = 0.10 },
    .{ .name = "belt", .f = pBelt, .lo = v(-0.22, 0.78, -0.22), .hi = v(0.24, 0.98, 0.22), .cell = 0.0070, .chain = one(.hips) },
    .{ .name = "head", .f = pHead, .lo = v(0.20, 1.46, -0.14), .hi = v(0.52, 1.80, 0.16), .cell = 0.0060, .chain = one(.head) },
    .{ .name = "arm_r", .f = pArmR, .lo = v(0.08, 1.00, 0.18), .hi = v(0.24, 1.44, 0.34), .cell = 0.0090, .chain = one(.arm_r) },
    .{ .name = "fore_r", .f = pForeR, .lo = v(0.08, 0.66, 0.18), .hi = v(0.24, 1.12, 0.34), .cell = 0.0070, .chain = one(.fore_r) },
    .{ .name = "arm_l", .f = pArmL, .lo = v(0.05, 0.99, -0.31), .hi = v(0.21, 1.42, -0.15), .cell = 0.0090, .chain = one(.arm_l) },
    .{ .name = "fore_l", .f = pForeL, .lo = v(0.03, 0.62, -0.32), .hi = v(0.23, 1.10, -0.14), .cell = 0.0060, .chain = one(.fore_l) },
    .{ .name = "thigh_r", .f = pThighR, .lo = v(-0.10, 0.38, 0.0), .hi = v(0.12, 0.94, 0.20), .cell = 0.0100, .chain = one(.thigh_r) },
    .{ .name = "thigh_l", .f = pThighL, .lo = v(-0.10, 0.39, -0.19), .hi = v(0.12, 0.94, 0.01), .cell = 0.0100, .chain = one(.thigh_l) },
    .{ .name = "shin_r", .f = pShinR, .lo = v(-0.07, 0.06, 0.03), .hi = v(0.09, 0.54, 0.17), .cell = 0.0070, .chain = one(.shin_r) },
    .{ .name = "shin_l", .f = pShinL, .lo = v(-0.07, 0.06, -0.16), .hi = v(0.09, 0.55, -0.02), .cell = 0.0070, .chain = one(.shin_l) },
    .{ .name = "foot_r", .f = pFootR, .lo = v(-0.14, -0.02, -0.02), .hi = v(0.26, 0.14, 0.22), .cell = 0.0060, .chain = one(.foot_r) },
    .{ .name = "foot_l", .f = pFootL, .lo = v(-0.14, -0.02, -0.18), .hi = v(0.24, 0.14, 0.01), .cell = 0.0060, .chain = one(.foot_l) },
    .{ .name = "sash", .f = pSash, .lo = v(-0.26, 0.14, -0.18), .hi = v(-0.10, 0.98, 0.26), .cell = 0.0065, .chain = &.{ .{ .b = .cape0 }, .{ .b = .cape1, .y = 0.79 }, .{ .b = .cape2, .y = 0.64 }, .{ .b = .cape3, .y = 0.49 }, .{ .b = .cape4, .y = 0.34 } }, .band = 0.10, .loose = true },
    .{ .name = "stick", .f = pStick, .lo = v(-0.40, 0.86, -0.32), .hi = v(0.26, 1.72, 0.32), .cell = 0.0065, .chain = one(.chest), .loose = true },
    .{ .name = "blade", .f = pBlade, .lo = v(0.11, 0.60, 0.22), .hi = v(0.23, 1.56, 0.30), .cell = 0.0045, .chain = one(.weapon), .loose = true },
};
