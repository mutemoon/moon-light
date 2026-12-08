//! Jungle monsters (docs/jungle.md): wild kiln spirits of clay, stone and moss. A few big masses each, at most three materials.
//! Model space: +x forward, +y up, +z right, about one unit to the shoulder; anim.wild scales them per kind.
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
const su = s.su;
const smin = s.smin;
const smax = s.smax;
const cap = s.cap;
const ell = s.ell;
const sph = s.sph;
const pi = std.math.pi;
fn c(x: style.Mat) u8 {
    return @backingInt(x);
}
fn bone(comptime i: u8) []const H.Link {
    return &.{.{ .b = @fromBackingInt(@intCast(i)) }};
}
fn rad(p: V) f32 {
    return @sqrt(p.x * p.x + p.z * p.z);
}
fn lathe(p: V, pts: []const [2]f32) f32 {
    return s.poly(rad(p), p.y, pts);
}
/// Moss settles on whatever faces up above `y`, edge broken by a slow noise: one whole patch, not flecks.
fn mossy(p: V, y: f32) bool {
    return p.y > y + 0.10 * s.noise(p, 3.1) + 0.04 * s.noise(p, 9.0);
}
/// Faint eye slit: a short glowing cut on each side of the head.
fn eyes(p: V, r: S, at: V, len: f32) S {
    const q = s.mirrorZ(p);
    var o = r;
    if (@abs(q.x - at.x) < len and @abs(q.y - at.y + 0.25 * (q.x - at.x)) < 0.016 and q.z > at.z - 0.02) o.m = c(.team_glow);
    return o;
}

// -------------------------------------------------------------------- wolf
// Smoke-black clay, lean and low-headed; a ragged ridge of shards down the spine, one gold mend across it.
// Bones: 0 body 1 head 2/3 front legs 4/5 hind legs.

fn wBody(p: V) S {
    var d = ell(p, v(0.20, 0.60, 0), v(0.33, 0.25, 0.19));
    d = smin(d, ell(p, v(-0.30, 0.60, 0), v(0.27, 0.19, 0.16)), 0.14);
    d = smin(d, cap(p, v(0.34, 0.66, 0), v(0.50, 0.80, 0), 0.13, 0.09), 0.08);
    d = smax(d, -(p.y - 0.36 - 0.10 * s.smooth(-0.1, -0.45, p.x)), 0.06); // tucked belly
    // Tail droops then lifts at the tip.
    d = smin(d, cap(p, v(-0.52, 0.66, 0), v(-0.78, 0.50, 0.04), 0.06, 0.045), 0.05);
    d = smin(d, cap(p, v(-0.78, 0.50, 0.04), v(-0.92, 0.58, 0.07), 0.045, 0.02), 0.03);
    var r = m(d + 0.012 * s.noise(p, 7), c(.soot));
    if (p.y < 0.44 and p.x > -0.2) r.m = c(.clay); // pale underside of the chest
    // Shards along the spine: long at the shoulder, shrinking and leaning back, gaps uneven.
    const ridge = [_][3]f32{ .{ 0.30, 0.15, 0.06 }, .{ 0.14, 0.11, 0.05 }, .{ 0.03, 0.07, 0.04 }, .{ -0.16, 0.05, 0.035 }, .{ -0.34, 0.035, 0.03 } };
    for (ridge) |k| {
        const top = 0.86 - 0.12 * (0.3 - k[0]);
        r = u(r, m(cap(p, v(k[0], top - 0.04, 0), v(k[0] - 0.09, top + k[1], 0), k[2], 0.006), c(.soot)));
    }
    // The one gold mend across the shoulders.
    if (@abs(p.x - 0.18 - 0.05 * @sin(p.z * 18)) < 0.012 and p.y > 0.66 and r.m == c(.soot) and r.d < 0.004) r.m = c(.gold);
    return r;
}
fn wHead(p: V) S {
    var d = ell(p, v(0.58, 0.83, 0), v(0.15, 0.12, 0.11));
    d = smin(d, cap(p, v(0.64, 0.81, 0), v(0.90, 0.74, 0), 0.075, 0.042), 0.06);
    const q = s.mirrorZ(p);
    // Ears: tall, swept back, one notched.
    d = smin(d, cap(q, v(0.55, 0.90, 0.065), v(0.47, 1.07, 0.085), 0.045, 0.006), 0.03);
    if (p.z > 0) d = smax(d, -sph(p, v(0.50, 1.02, 0.11), 0.03), 0.01);
    var r = m(d + 0.01 * s.noise(p, 9), c(.soot));
    if (p.y < 0.75 and p.x > 0.66) r.m = c(.clay); // lower jaw
    return eyes(p, r, v(0.68, 0.86, 0.07), 0.035);
}
fn wFore(p: V) S {
    var d = cap(p, v(0.26, 0.56, 0.12), v(0.29, 0.26, 0.13), 0.075, 0.05);
    d = smin(d, cap(p, v(0.29, 0.26, 0.13), v(0.31, 0.04, 0.13), 0.045, 0.04), 0.03);
    d = smin(d, ell(p, v(0.35, 0.03, 0.13), v(0.07, 0.035, 0.05)), 0.03);
    return m(d, c(.soot));
}
fn wHind(p: V) S {
    var d = ell(p, v(-0.30, 0.52, 0.12), v(0.15, 0.17, 0.07));
    d = smin(d, cap(p, v(-0.30, 0.42, 0.13), v(-0.40, 0.22, 0.13), 0.07, 0.045), 0.05);
    d = smin(d, cap(p, v(-0.40, 0.22, 0.13), v(-0.33, 0.04, 0.13), 0.045, 0.038), 0.03);
    d = smin(d, ell(p, v(-0.29, 0.03, 0.13), v(0.07, 0.035, 0.05)), 0.03);
    return m(d, c(.soot));
}
const wolf = [_]Part{
    .{ .name = "body", .f = wBody, .lo = v(-1.0, 0.25, -0.26), .hi = v(0.62, 1.06, 0.26), .cell = 0.020, .chain = bone(0) },
    .{ .name = "head", .f = wHead, .lo = v(0.40, 0.64, -0.17), .hi = v(0.98, 1.12, 0.17), .cell = 0.016, .chain = bone(1) },
    .{ .name = "fore", .f = wFore, .lo = v(0.16, -0.03, 0.04), .hi = v(0.45, 0.66, 0.22), .cell = 0.017, .chain = bone(2), .mirror = true, .mbone = 3 },
    .{ .name = "hind", .f = wHind, .lo = v(-0.50, -0.03, 0.03), .hi = v(-0.16, 0.71, 0.22), .cell = 0.017, .chain = bone(4), .mirror = true, .mbone = 5 },
};

// ------------------------------------------------------------------ turtle
// An overturned great jar is the shell: its rim is the shell's edge, its foot is mossed over. Bones: 0 shell 1 head 2/3 front 4/5 hind.

const jar = [_][2]f32{ .{ 0, 0.30 }, .{ 0.66, 0.30 }, .{ 0.72, 0.36 }, .{ 0.70, 0.46 }, .{ 0.78, 0.62 }, .{ 0.75, 0.80 }, .{ 0.62, 0.98 }, .{ 0.42, 1.10 }, .{ 0.22, 1.15 }, .{ 0, 1.16 } };
fn tShell(p: V) S {
    const q = v(p.x / 1.12, p.y, p.z); // a little longer than wide
    const d = lathe(q, &jar) * 0.95 - 0.02;
    var r = m(d + 0.008 * s.noise(p, 6), c(.clay));
    if (p.y < 0.40) r.m = c(.soot); // the rim, darker where it drags
    // A drift of moss over the back and down one side, not a cap.
    if (mossy(p, 0.90 - 0.25 * s.smooth(0.2, -0.6, p.z + 0.4 * p.x)) and s.noise(p, 1.6) > -0.12) r = m(d - 0.012, c(.moss));
    // One old chip out of the rim, on the left front.
    r.d = smax(r.d, -sph(p, v(0.55, 0.30, -0.55), 0.11), 0.02);
    // Squat body under the jar.
    r = u(r, m(ell(p, v(0, 0.34, 0), v(0.70, 0.18, 0.58)), c(.soot)));
    return r;
}
fn tHead(p: V) S {
    var d = cap(p, v(0.62, 0.36, 0), v(0.86, 0.44, 0), 0.13, 0.11);
    d = smin(d, ell(p, v(0.94, 0.45, 0), v(0.15, 0.12, 0.13)), 0.06);
    // Beaked mouth: a hard upper lip overhanging.
    d = smin(d, ell(p, v(1.05, 0.43, 0), v(0.07, 0.06, 0.07)), 0.03);
    return eyes(p, m(d + 0.008 * s.noise(p, 10), c(.soot)), v(1.00, 0.51, 0.10), 0.03);
}
fn tLeg(p: V) S {
    var d = cap(p, v(0.42, 0.30, 0.42), v(0.50, 0.06, 0.52), 0.12, 0.10);
    d = smin(d, ell(p, v(0.53, 0.04, 0.54), v(0.13, 0.05, 0.11)), 0.04);
    return m(d, c(.soot));
}
fn tLegB(p: V) S {
    var d = cap(p, v(-0.44, 0.30, 0.40), v(-0.54, 0.06, 0.48), 0.11, 0.09);
    d = smin(d, ell(p, v(-0.57, 0.04, 0.50), v(0.11, 0.05, 0.10)), 0.04);
    return m(d, c(.soot));
}
const turtle = [_]Part{
    .{ .name = "shell", .f = tShell, .lo = v(-0.92, 0.12, -0.84), .hi = v(0.92, 1.22, 0.84), .cell = 0.026, .chain = bone(0) },
    .{ .name = "head", .f = tHead, .lo = v(0.46, 0.20, -0.20), .hi = v(1.16, 0.62, 0.20), .cell = 0.02, .chain = bone(1) },
    .{ .name = "front", .f = tLeg, .lo = v(0.26, -0.04, 0.26), .hi = v(0.70, 0.46, 0.68), .cell = 0.022, .chain = bone(2), .mirror = true, .mbone = 3 },
    .{ .name = "hind", .f = tLegB, .lo = v(-0.72, -0.04, 0.26), .hi = v(-0.30, 0.44, 0.64), .cell = 0.022, .chain = bone(4), .mirror = true, .mbone = 5 },
};

// --------------------------------------------------------------------- hen
// A plump clay whistle-bird: soot wings, a tall rust comb, a fan of tail standing up behind. Bones: 0 body 1 head 2/3 legs.

fn hBody(p: V) S {
    var d = ell(p, v(0, 0.52, 0), v(0.33, 0.28, 0.25));
    d = smin(d, ell(p, v(0.16, 0.66, 0), v(0.16, 0.20, 0.15)), 0.10); // breast up into the neck
    // Tail fan: a thick blade rising back, flared at the top.
    const t = s.rz(p, v(-0.28, 0.62, 0), 0.55);
    d = smin(d, smax(ell(t, v(-0.28, 0.86, 0), v(0.13, 0.30, 0.20)), @abs(p.z) - 0.05 - 0.04 * s.smooth(0.6, 1.0, p.y), 0.03), 0.06);
    var r = m(d + 0.008 * s.noise(p, 8), c(.clay));
    if (p.y > 0.70 and p.x < -0.22) r.m = c(.soot); // tail tip dipped dark
    // Wings folded on each side.
    const q = s.mirrorZ(p);
    r = u(r, m(ell(s.rz(q, v(-0.02, 0.54, 0.22), -0.25), v(-0.02, 0.54, 0.22), v(0.24, 0.14, 0.06)), c(.soot)));
    return r;
}
fn hHead(p: V) S {
    var d = sph(p, v(0.24, 0.90, 0), 0.12);
    var r = m(d, c(.clay));
    // Beak and comb: one rust colour; the comb lumpy, tallest at the front.
    r = u(r, m(cap(p, v(0.33, 0.89, 0), v(0.44, 0.86, 0), 0.045, 0.012), c(.rust)));
    d = smax(ell(p, v(0.22, 1.04, 0), v(0.12, 0.08, 0.025)) - 0.02 * @sin(p.x * 48), 1.0 - p.y - 0.02, 0.01);
    r = u(r, m(d, c(.rust)));
    r = u(r, m(ell(p, v(0.31, 0.78, 0), v(0.035, 0.06, 0.03)), c(.rust)));
    return eyes(p, r, v(0.29, 0.93, 0.07), 0.022);
}
fn hLeg(p: V) S {
    var d = cap(p, v(0.02, 0.32, 0.10), v(0.04, 0.03, 0.11), 0.03, 0.022);
    d = smin(d, ell(p, v(0.09, 0.02, 0.11), v(0.08, 0.02, 0.05)), 0.02);
    return m(d, c(.soot));
}
const hen = [_]Part{
    .{ .name = "body", .f = hBody, .lo = v(-0.58, 0.20, -0.30), .hi = v(0.40, 1.22, 0.30), .cell = 0.018, .chain = bone(0) },
    .{ .name = "head", .f = hHead, .lo = v(0.08, 0.68, -0.15), .hi = v(0.48, 1.16, 0.15), .cell = 0.012, .chain = bone(1) },
    .{ .name = "leg", .f = hLeg, .lo = v(-0.06, -0.03, 0.04), .hi = v(0.20, 0.38, 0.18), .cell = 0.014, .chain = bone(2), .mirror = true, .mbone = 3 },
};

// ------------------------------------------------------------------- chick
// A clay ball with a smaller ball for a head and a rust dot of beak. Bones: 0 body 1 head 2/3 legs.

fn kBody(p: V) S {
    var d = ell(p, v(0, 0.30, 0), v(0.24, 0.22, 0.21));
    d = smin(d, cap(p, v(-0.18, 0.36, 0), v(-0.28, 0.44, 0), 0.06, 0.02), 0.05); // stub tail
    return m(d + 0.006 * s.noise(p, 9), c(.clay));
}
fn kHead(p: V) S {
    const r = u(m(sph(p, v(0.13, 0.56, 0), 0.14), c(.clay)), m(cap(p, v(0.24, 0.56, 0), v(0.33, 0.54, 0), 0.04, 0.012), c(.rust)));
    return eyes(p, r, v(0.20, 0.60, 0.08), 0.02);
}
fn kLeg(p: V) S {
    return m(smin(cap(p, v(0.02, 0.14, 0.08), v(0.03, 0.02, 0.08), 0.025, 0.02), ell(p, v(0.07, 0.015, 0.08), v(0.06, 0.016, 0.04)), 0.02), c(.soot));
}
const chick = [_]Part{
    .{ .name = "body", .f = kBody, .lo = v(-0.34, 0.04, -0.25), .hi = v(0.27, 0.56, 0.25), .cell = 0.014, .chain = bone(0) },
    .{ .name = "head", .f = kHead, .lo = v(-0.04, 0.40, -0.17), .hi = v(0.36, 0.73, 0.17), .cell = 0.012, .chain = bone(1) },
    .{ .name = "leg", .f = kLeg, .lo = v(-0.04, -0.02, 0.03), .hi = v(0.15, 0.20, 0.13), .cell = 0.012, .chain = bone(2), .mirror = true, .mbone = 3 },
};

// ------------------------------------------------------------------ beetle
// A stone pill-bug: slabs stacked like the ledge stones, each smaller toward the tail; moss on the front plates only.
// Bones: 0 body (front half) 1 head 2 rear half.

fn plates(p: V, from: usize, to: usize) S {
    var r: S = m(1e9, c(.grit));
    // Lengths, heights and gaps all different; the third plate is the big one.
    const k = [_][4]f32{ .{ 0.42, 0.42, 0.40, 0.34 }, .{ 0.22, 0.50, 0.48, 0.40 }, .{ 0.00, 0.56, 0.54, 0.46 }, .{ -0.24, 0.48, 0.47, 0.38 }, .{ -0.44, 0.38, 0.39, 0.30 }, .{ -0.60, 0.26, 0.29, 0.22 } };
    for (k[from..to]) |q| {
        var d = ell(p, v(q[0], 0.12 + q[1] * 0.45, 0), v(0.17, q[1], q[2]));
        d = smax(d, -(p.y - 0.10), 0.04);
        d += 0.012 * s.noise(p, 5);
        var mm = c(.grit);
        if (q[0] > 0.1 and q[0] < 0.3 and mossy(p, 0.62)) mm = c(.moss);
        r = u(r, m(d, mm));
    }
    return r;
}
fn bFront(p: V) S {
    var r = plates(p, 0, 3);
    // Little soot legs under the edge, at uneven spacing.
    const q = s.mirrorZ(p);
    for ([_]f32{ 0.40, 0.22, 0.05 }) |x| r = u(r, m(cap(q, v(x, 0.16, 0.30), v(x + 0.04, 0.02, 0.40), 0.035, 0.025), c(.soot)));
    return r;
}
fn bRear(p: V) S {
    var r = plates(p, 3, 6);
    const q = s.mirrorZ(p);
    for ([_]f32{ -0.20, -0.42 }) |x| r = u(r, m(cap(q, v(x, 0.14, 0.26), v(x - 0.03, 0.02, 0.35), 0.03, 0.022), c(.soot)));
    return r;
}
fn bHead(p: V) S {
    var r = m(ell(p, v(0.62, 0.24, 0), v(0.13, 0.13, 0.20)), c(.soot));
    const q = s.mirrorZ(p);
    r = u(r, m(cap(q, v(0.70, 0.30, 0.08), v(0.86, 0.40, 0.17), 0.018, 0.008), c(.soot)));
    return eyes(p, r, v(0.70, 0.28, 0.11), 0.025);
}
const beetle = [_]Part{
    .{ .name = "front", .f = bFront, .lo = v(-0.15, -0.03, -0.60), .hi = v(0.65, 0.92, 0.60), .cell = 0.022, .chain = bone(0) },
    .{ .name = "rear", .f = bRear, .lo = v(-0.80, -0.03, -0.56), .hi = v(-0.03, 0.78, 0.56), .cell = 0.022, .chain = bone(2) },
    .{ .name = "head", .f = bHead, .lo = v(0.46, 0.08, -0.24), .hi = v(0.92, 0.46, 0.24), .cell = 0.016, .chain = bone(1) },
};

// ------------------------------------------------------------------- golem
// Blue buff: a hunched stone giant mantled in moss, knuckles on the ground; a blue moonstone in the crack of its chest.
// The right arm is the one exaggeration: half again the left. Bones: 0 body 1 head 2 right arm 3 left arm 4/5 legs.

fn gBody(p: V) S {
    var d = ell(p, v(0.05, 1.32, 0), v(0.62, 0.66, 0.72));
    d = smin(d, ell(p, v(-0.25, 0.92, 0), v(0.45, 0.42, 0.50)), 0.25); // hips
    d += 0.03 * s.noise(p, 2.2) + 0.03 * s.smooth(0.12, 0.0, s.chisel(p, 2.4));
    // The chest crack: a wedge cut deep, the stone glowing inside it.
    const crack = @abs(p.z - 0.10 + 0.25 * (p.y - 1.25)) - 0.035 - 0.05 * s.smooth(1.0, 1.4, p.y) * s.smooth(1.6, 1.4, p.y);
    d = smax(d, -smax(crack, 0.42 - p.x, 0.02), 0.02);
    var r = m(d, c(.grit));
    if (p.x < 0.25 and mossy(p, 1.72 + 0.3 * p.x)) r = m(d - 0.025, c(.moss));
    r = u(r, m(s.crystal(s.rz(p.sub(v(0.50, 1.24, 0.08)), v(0, 0, 0), -0.4), 0.10, 0.20), c(.team_glow)));
    return r;
}
fn gHead(p: V) S {
    var d = ell(p, v(0.62, 1.58, 0), v(0.24, 0.21, 0.25)) + 0.02 * s.noise(p, 4);
    d = smin(d, ell(p, v(0.78, 1.50, 0.02), v(0.10, 0.08, 0.14)), 0.06); // heavy brow-jaw
    const r = m(d, c(.grit));
    return eyes(p, r, v(0.80, 1.61, 0.10), 0.04);
}
fn arm(p: V, z: f32, k: f32) S {
    // Elbow out and back, forearm swelling into a fist that rests on its knuckles.
    var d = cap(p, v(0.10, 1.62, z), v(0.12, 1.05, z * 1.22), 0.21 * k, 0.14 * k);
    d = smin(d, cap(p, v(0.12, 1.05, z * 1.22), v(0.48, 0.36, z * 1.10), 0.15 * k, 0.21 * k), 0.08);
    d = smin(d, ell(p, v(0.52, 0.22, z * 1.08), v(0.27 * k, 0.21 * k, 0.25 * k)), 0.1); // fist
    d = smax(d, -(p.y - 0.02), 0.04); // knuckles flat on the ground
    d += 0.025 * s.noise(p, 3);
    var r = m(d, c(.grit));
    if (p.x < 0.2 and mossy(p, 1.62)) r = m(d - 0.02, c(.moss));
    return r;
}
fn gArmR(p: V) S {
    return arm(p, 0.66, 1.25);
}
fn gArmL(p: V) S {
    return arm(p, -0.60, 0.85);
}
fn gLeg(p: V) S {
    const d = cap(p, v(-0.25, 0.70, 0.34), v(-0.18, 0.12, 0.38), 0.21, 0.19) + 0.02 * s.noise(p, 4);
    return m(smin(d, ell(p, v(-0.10, 0.08, 0.38), v(0.26, 0.10, 0.20)), 0.08), c(.grit));
}
const golem = [_]Part{
    .{ .name = "body", .f = gBody, .lo = v(-0.80, 0.42, -0.86), .hi = v(0.78, 2.06, 0.86), .cell = 0.034, .chain = bone(0) },
    .{ .name = "head", .f = gHead, .lo = v(0.32, 1.30, -0.32), .hi = v(0.94, 1.86, 0.32), .cell = 0.024, .chain = bone(1) },
    .{ .name = "arm_r", .f = gArmR, .lo = v(-0.20, -0.08, 0.30), .hi = v(0.96, 1.92, 1.12), .cell = 0.03, .chain = bone(2), .loose = true },
    .{ .name = "arm_l", .f = gArmL, .lo = v(-0.12, 0.0, -0.98), .hi = v(0.86, 1.86, -0.32), .cell = 0.028, .chain = bone(3), .loose = true },
    .{ .name = "leg", .f = gLeg, .lo = v(-0.50, -0.04, 0.10), .hi = v(0.20, 0.94, 0.62), .cell = 0.03, .chain = bone(4), .mirror = true, .mbone = 5 },
};

// ----------------------------------------------------------------- furnace
// Red buff: a squat beast carrying a little kiln on its back; fire shows through the kiln's vents and its door-like mouth.
// Bones: 0 body 1 head 2/3 front legs 4/5 hind legs.

const dome = [_][2]f32{ .{ 0, 0.86 }, .{ 0.62, 0.86 }, .{ 0.64, 1.10 }, .{ 0.56, 1.34 }, .{ 0.38, 1.52 }, .{ 0.14, 1.60 }, .{ 0, 1.61 } };
fn fBody(p: V) S {
    var d = ell(p, v(0, 0.72, 0), v(0.82, 0.40, 0.62));
    var r = m(d + 0.01 * s.noise(p, 6), c(.soot));
    // The kiln: brick-red clay dome set back of centre, its chimney off to the left and leaning.
    const k = p.sub(v(-0.12, 0, 0));
    d = lathe(v(k.x / 1.08, k.y, k.z), &dome) + 0.008 * s.noise(p, 9);
    d = smin(d, cap(p, v(-0.40, 1.30, -0.24), v(-0.52, 1.82, -0.30), 0.12, 0.10), 0.06);
    d = smax(d, -cap(p, v(-0.52, 1.78, -0.30), v(-0.53, 1.90, -0.31), 0.07, 0.07), 0.01);
    var kr = m(d, c(.clay));
    // Vents: three slots of unequal length on the dome's right shoulder.
    const a = std.math.atan2(k.z, k.x);
    for ([_][3]f32{ .{ 0.9, 0.08, 1.24 }, .{ 1.35, 0.05, 1.12 }, .{ 1.75, 0.035, 1.30 } }) |vt| {
        if (@abs(a - vt[0]) < vt[1] and @abs(p.y - vt[2]) < 0.07 and d > -0.03) kr = m(d + 0.02, c(.team_glow));
    }
    if (p.y < 0.92) kr.m = c(.soot);
    r = u(r, kr);
    return r;
}
fn fHead(p: V) S {
    var d = ell(p, v(0.84, 0.86, 0), v(0.30, 0.28, 0.32)) + 0.012 * s.noise(p, 6);
    // Mouth like a kiln door: an arched opening glowing inside.
    const door = smax(@abs(p.z) - 0.15 + 0.05 * (p.y - 0.80), p.y - 0.94 - 0.06 * (1 - p.z * p.z * 30), 0.03);
    const cut = smax(door, 1.0 - p.x, 0.02);
    d = smax(d, -cut, 0.02);
    var r = m(d, c(.soot));
    r = u(r, m(smax(sph(p, v(0.94, 0.84, 0), 0.20), -door + 0.02, 0.01), c(.team_glow)));
    // Two broken saggar horns, one bigger.
    r = u(r, m(cap(p, v(0.78, 1.06, 0.18), v(0.66, 1.34, 0.32), 0.07, 0.02), c(.clay)));
    r = u(r, m(cap(p, v(0.80, 1.04, -0.16), v(0.74, 1.20, -0.25), 0.055, 0.02), c(.clay)));
    return r;
}
fn fFore(p: V) S {
    return m(smin(cap(p, v(0.48, 0.66, 0.40), v(0.56, 0.08, 0.46), 0.16, 0.14), ell(p, v(0.60, 0.06, 0.46), v(0.18, 0.07, 0.15)), 0.05), c(.soot));
}
fn fHind(p: V) S {
    return m(smin(cap(p, v(-0.50, 0.66, 0.38), v(-0.56, 0.08, 0.42), 0.17, 0.14), ell(p, v(-0.52, 0.06, 0.42), v(0.18, 0.07, 0.15)), 0.05), c(.soot));
}
const furnace = [_]Part{
    .{ .name = "body", .f = fBody, .lo = v(-0.90, 0.28, -0.70), .hi = v(0.90, 1.96, 0.70), .cell = 0.030, .chain = bone(0) },
    .{ .name = "head", .f = fHead, .lo = v(0.50, 0.54, -0.36), .hi = v(1.18, 1.40, 0.40), .cell = 0.022, .chain = bone(1) },
    .{ .name = "fore", .f = fFore, .lo = v(0.26, -0.04, 0.20), .hi = v(0.82, 0.86, 0.66), .cell = 0.026, .chain = bone(2), .mirror = true, .mbone = 3 },
    .{ .name = "hind", .f = fHind, .lo = v(-0.76, -0.04, 0.18), .hi = v(-0.28, 0.86, 0.62), .cell = 0.026, .chain = bone(4), .mirror = true, .mbone = 5 },
};

// ------------------------------------------------------------------ dragon
fn dBody(p: V) S {
    var d = smin(ell(p, v(0.02, 0.78, 0), v(0.68, 0.34, 0.38)), ell(p, v(-0.46, 0.72, 0), v(0.32, 0.24, 0.28)), 0.08);
    d = smin(d, cap(p, v(0.42, 0.88, 0), v(0.68, 1.02, 0), 0.22, 0.16), 0.06);
    var r = m(d + 0.008 * s.noise(p, 7), c(.lacquer));
    r = u(r, m(ell(p, v(0.18, 0.64, 0), v(0.32, 0.18, 0.22)), c(.lamp)));
    r = u(r, m(smin(cap(p, v(-0.20, 1.06, 0), v(0.34, 1.06, 0), 0.06, 0.05), cap(p, v(0.05, 1.12, 0), v(0.28, 1.12, 0), 0.05, 0.04), 0.02), c(.team_glow)));
    for ([_]f32{ 0.34, -0.34 }) |z| {
        const leg = cap(p, v(0.36, 0.62, z * 0.85), v(0.46, 0.10, z), 0.13, 0.09);
        const hleg = cap(p, v(-0.42, 0.62, z * 0.85), v(-0.48, 0.10, z), 0.14, 0.09);
        r = u(r, m(@min(leg, hleg), c(.lacquer)));
    }
    return r;
}
fn dHead(p: V) S {
    const mz = s.mirrorZ(p);
    const d = smin(ell(p, v(0.76, 1.04, 0), v(0.28, 0.22, 0.20)), cap(p, v(0.84, 1.00, 0), v(1.14, 0.96, 0), 0.16, 0.08), 0.05);
    var r = m(d + 0.006 * s.noise(p, 8), c(.lacquer));
    r = u(r, m(cap(mz, v(0.68, 1.16, 0.10), v(0.36, 1.38, 0.26), 0.065, 0.02), c(.gold)));
    r = u(r, m(sph(mz, v(0.92, 1.08, 0.11), 0.042), c(.lamp)));
    r = u(r, m(cap(p, v(0.92, 0.94, 0), v(1.12, 0.94, 0), 0.075, 0.05), c(.team_glow)));
    return r;
}
fn dWing(p: V) S {
    const spar = smin(cap(p, v(0.14, 0.95, 0.22), v(0.34, 1.38, 0.96), 0.095, 0.068), cap(p, v(0.34, 1.38, 0.96), v(0.18, 1.24, 1.66), 0.068, 0.038), 0.03);
    const r2 = cap(p, v(0.34, 1.38, 0.96), v(-0.34, 0.98, 1.44), 0.052, 0.032);
    const r3 = cap(p, v(0.34, 1.38, 0.96), v(-0.44, 0.84, 0.96), 0.052, 0.032);
    var r = m(@min(spar, @min(r2, r3)), c(.gold));
    const web1 = ell(s.rx(p, v(-0.04, 1.04, 0.86), -0.26), v(-0.04, 1.04, 0.86), v(0.46, 0.090, 0.64));
    const web2 = ell(s.rz(p, v(-0.22, 0.94, 0.56), 0.20), v(-0.22, 0.94, 0.56), v(0.36, 0.085, 0.44));
    const web3 = ell(s.rx(p, v(-0.18, 0.92, 1.18), -0.30), v(-0.18, 0.92, 1.18), v(0.34, 0.085, 0.36));
    r = u(r, m(@min(web1, @min(web2, web3)), c(.silk_team)));
    r = u(r, m(cap(p, v(0.18, 1.24, 1.66), v(-0.42, 0.84, 1.38), 0.048, 0.034), c(.team_glow)));
    return r;
}
fn dTail(p: V) S {
    const t0 = cap(p, v(-0.62, 0.70, 0), v(-1.12, 0.56, 0), 0.14, 0.09);
    const t1 = cap(p, v(-1.12, 0.56, 0), v(-1.58, 0.64, 0), 0.09, 0.032);
    var r = m(smin(t0, t1, 0.04), c(.lacquer));
    r = u(r, m(cap(p, v(-1.18, 0.64, 0), v(-1.54, 0.76, 0), 0.04, 0.018), c(.gold)));
    return r;
}
const dragon = [_]Part{
    .{ .name = "body", .f = dBody, .lo = v(-0.76, 0.02, -0.46), .hi = v(0.76, 1.24, 0.46), .cell = 0.034, .chain = bone(0) },
    .{ .name = "head", .f = dHead, .lo = v(0.30, 0.80, -0.34), .hi = v(1.24, 1.46, 0.34), .cell = 0.026, .chain = bone(1) },
    .{ .name = "wing", .f = dWing, .lo = v(-0.62, 0.64, 0.14), .hi = v(0.54, 1.56, 1.76), .cell = 0.032, .chain = bone(2), .mirror = true, .mbone = 3 },
    .{ .name = "tail", .f = dTail, .lo = v(-1.68, 0.42, -0.22), .hi = v(-0.56, 0.88, 0.22), .cell = 0.028, .chain = bone(4) },
};

/// Same order as the tail of `assets.Asset`.
pub const all = [_][]const Part{ &wolf, &turtle, &hen, &chick, &beetle, &golem, &furnace, &dragon };
