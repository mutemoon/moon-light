//! World sculpts: structures, minions, scenery, debris. Same five materials as the heroes (docs/art.md).
const std = @import("std");
const s = @import("sdf.zig");
const sk = @import("../skeleton.zig");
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
const box = s.box;
const cyl = s.cyl;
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
/// Fold into one sector of an n-fold rotation; +x is the sector centre.
fn fold(p: V, n: f32) V {
    const sec = std.math.tau / n;
    const a = @mod(std.math.atan2(p.z, p.x) + sec * 0.5, sec) - sec * 0.5;
    const r = rad(p);
    return v(r * @cos(a), p.y, r * @sin(a));
}
/// Solid of revolution from (radius, y) profile points.
fn lathe(p: V, pts: []const [2]f32) f32 {
    return s.poly(rad(p), p.y, pts);
}
/// Gold-mended seams: raised gold where a voronoi wall surfaces.
fn mended(d: f32, base: style.Mat, p: V, f: f32) S {
    const w = s.chisel(p.add(v(s.noise(p, f) * 0.1, s.noise(p.add(v(5, 0, 0)), f) * 0.1, 0)), f);
    // Only some breaks exist: a vessel is mended in places, never all over.
    return if (w < 0.05 and s.noise(p.add(v(11, 4, 2)), f * 0.55) > 0.10) m(d - 0.006, c(.gold)) else m(d, c(base));
}
/// Tri-lobed gold band around a vessel at height y.
fn band(p: V, y: f32, r: f32, t: f32) S {
    return m(s.torus(p, v(0, y, 0), r, t), c(.gold));
}

// ------------------------------------------------------------------- tower
// A moon-lamp: slate plinth, porcelain vase dipped in team glaze, lacquer cradle, crescent and orb.

fn tPlinth(p: V) S {
    const q = fold(p, 8);
    var d = @max(q.x - 1.72 + @max(0, p.y - 0.12) * 0.5, p.y - 0.26);
    d = @min(d, @max(q.x - 1.38, p.y - 0.46));
    d = @max(d, -p.y);
    var r = m(d + 0.010 * s.smooth(0.10, 0.0, s.chisel(p, 3.0)), c(.stone));

    const post = fold(s.ry(p, v(0, 0, 0), pi / 8.0), 4);
    r = u(r, m(box(post, v(1.42, 0.45, 0), v(0.13, 0.45, 0.13), 0.05), c(.wood)));
    r = u(r, m(sph(post, v(1.42, 0.96, 0), 0.10), c(.soot)));
    return r;
}
const vase = [_][2]f32{ .{ 0, 0.4 }, .{ 0.92, 0.4 }, .{ 0.84, 0.62 }, .{ 0.98, 1.1 }, .{ 1.05, 1.6 }, .{ 0.96, 2.1 }, .{ 0.70, 2.6 }, .{ 0.50, 3.0 }, .{ 0.47, 3.35 }, .{ 0.62, 3.6 }, .{ 0.74, 3.68 }, .{ 0, 3.68 } };
fn tVase(p: V) S {
    const d = lathe(p, &vase) - 0.03;
    var r = m(d + 0.02 * s.noise(p, 2.0) + 0.006 * @sin(p.y * 30), if (p.y < 0.9 + 0.15 * s.noise(p, 2.5)) c(.soot) else c(.clay));
    // Glaze dip: runs down from the shoulder in drips
    const a = std.math.atan2(p.z, p.x);
    const drip = 2.72 - 0.42 * s.smooth(0.2, 1.0, @sin(a * 2 + 0.6)) - 0.16 * @sin(a * 5) * @sin(a * 3 + 1);
    if (p.y > drip) r = m(d - 0.012, c(.glaze));
    // Carved wave panels on the belly
    const q = fold(p, 8);
    const wv = @abs(@sqrt(q.z * q.z * 1.0 + (p.y - 1.15) * (p.y - 1.15)) - 0.22);
    if (false) r.d += 0.014 * s.smooth(0.035, 0.0, @min(wv, @abs(wv - 0.09)));
    r = u(r, m(s.torus(p, v(0, 3.02, 0), 0.52, 0.05), c(.hemp)));
    r = u(r, band(p, 3.67, 0.72, 0.05));
    return r;
}
fn tCradle(p: V) S {
    const q = fold(p, 4);
    var d = cap(q, v(0.45, 3.62, 0), v(0.86, 4.1, 0), 0.10, 0.075);
    d = smin(d, cap(q, v(0.86, 4.1, 0), v(0.74, 4.72, 0), 0.075, 0.03), 0.04);
    var r = m(d, c(.wood));
    r = u(r, m(sph(q, v(0.86, 4.1, 0), 0.085), c(.soot)));
    return r;
}
fn tOrb(p: V) S {
    return m(sph(p, v(0, 0, 0), 0.42), c(.team_glow));
}
fn tCrescent(p: V) S {
    const d = smax(@sqrt(p.x * p.x + p.y * p.y) - 0.80, -(@sqrt(p.x * p.x + (p.y - 0.20) * (p.y - 0.20)) - 0.66), 0.02);
    return m(@max(d, (@abs(p.z) - 0.06 + 0.04 * @max(0, p.y))), c(.gold));
}
const tower = [_]Part{
    .{ .name = "plinth", .f = tPlinth, .lo = v(-1.8, -0.05, -1.8), .hi = v(1.8, 1.15, 1.8), .cell = 0.055, .chain = bone(0) },
    .{ .name = "vase", .f = tVase, .lo = v(-1.2, 0.35, -1.2), .hi = v(1.2, 3.8, 1.2), .cell = 0.040, .chain = bone(0) },
    .{ .name = "cradle", .f = tCradle, .lo = v(-1.0, 3.5, -1.0), .hi = v(1.0, 4.85, 1.0), .cell = 0.032, .chain = bone(0) },
    .{ .name = "orb", .f = tOrb, .lo = v(-0.5, -0.5, -0.5), .hi = v(0.5, 0.5, 0.5), .cell = 0.05, .chain = bone(1), .loose = true },
    .{ .name = "crescent", .f = tCrescent, .lo = v(-0.9, -0.9, -0.12), .hi = v(0.9, 0.9, 0.12), .cell = 0.032, .chain = bone(2), .loose = true },
};

// -------------------------------------------------------------------- core
// The moon-heart: a broken moon held together by gold, floating in a lacquer cradle.

fn cBase(p: V) S {
    const q = fold(p, 12);
    var d = @max(q.x - 3.0 + @max(0, p.y - 0.15) * 0.6, p.y - 0.30);
    d = @min(d, @max(q.x - 2.45, p.y - 0.55));
    d = @max(d, -p.y);
    var r = m(d + 0.012 * s.smooth(0.10, 0.0, s.chisel(p, 2.2)), c(.stone));
    r = u(r, band(p, 0.56, 2.15, 0.06));
    r = u(r, m(@max(rad(p) - 2.1, @abs(p.y - 0.55) - 0.03), c(.lacquer)));
    r = u(r, m(@max(@abs(rad(p) - 1.75) - 0.06, @abs(p.y - 0.57) - 0.04), c(.team_glow)));
    const h = fold(p, 6);
    var k = cap(h, v(2.15, 0.4, 0), v(2.55, 1.5, 0), 0.28, 0.17);
    k = smin(k, cap(h, v(2.55, 1.5, 0), v(2.1, 2.7, 0), 0.17, 0.05), 0.08);
    r = u(r, m(k, c(.lacquer)));
    r = u(r, m(sph(h, v(2.1, 2.74, 0), 0.10), c(.gold)));
    r = u(r, m(s.torus(s.rz(h, v(2.50, 1.36, 0), 0.0), v(0, 0, 0), 0.20, 0.05), c(.gold)));
    return r;
}
fn cMoon(p: V) S {
    const w = s.chisel(p.add(v(7, 3, 1)), 1.05);
    var d = sph(p, v(0, 0, 0), 1.45);
    // Craters
    for ([_][4]f32{ .{ 0.9, 0.5, 0.9, 0.42 }, .{ -0.8, 0.9, 0.7, 0.30 }, .{ 0.3, -0.6, 1.2, 0.34 }, .{ -1.1, -0.3, -0.8, 0.45 }, .{ 0.7, 0.6, -1.1, 0.38 }, .{ 0.1, 1.35, 0.2, 0.30 } }) |q| d = smax(d, -sph(p, v(q[0], q[1], q[2]).norm().mul(1.62), q[3]), 0.05);
    d = @max(d, -sph(p, v(0, 0, 0), 1.22));
    // One missing wedge exposes the heart
    d = smax(d, -box(s.ry(p, v(0.9, 0.35, 0.9), 0.8), v(0, 0, 0), v(0.75, 0.62, 0.62), 0.1) - 0.10 * s.noise(p, 3), 0.03);
    return if (w < 0.06 and s.noise(p.add(v(2, 9, 4)), 0.9) > 0.02) m(d - 0.012, c(.gold)) else m(d, c(.porcelain));
}
fn cHeart(p: V) S {
    return m(sph(p, v(0, 0, 0), 0.95) + 0.05 * s.smooth(0.2, 0, s.chisel(p, 2.5)), c(.team_glow));
}
fn cRing(p: V) S {
    var r = m(s.torus(p, v(0, 0, 0), 2.0, 0.045), c(.gold));
    const q = fold(p, 8);
    r = u(r, m(ell(q, v(2.0, 0, 0), v(0.10, 0.10, 0.16)), c(.porcelain)));
    return r;
}
const core = [_]Part{
    .{ .name = "base", .f = cBase, .lo = v(-3.1, -0.05, -3.1), .hi = v(3.1, 2.95, 3.1), .cell = 0.07, .chain = bone(0) },
    .{ .name = "moon", .f = cMoon, .lo = v(-1.6, -1.6, -1.6), .hi = v(1.6, 1.6, 1.6), .cell = 0.048, .chain = bone(1), .loose = true },
    .{ .name = "heart", .f = cHeart, .lo = v(-1.1, -1.1, -1.1), .hi = v(1.1, 1.1, 1.1), .cell = 0.08, .chain = bone(1), .loose = true },
    .{ .name = "ring", .f = cRing, .lo = v(-2.2, -0.2, -2.2), .hi = v(2.2, 0.2, 2.2), .cell = 0.045, .chain = bone(2), .loose = true },
};

// ---------------------------------------------------------------- barracks
// The doll kiln: a slumped brick dome, one wide mouth, a chimney off to one side, unfired wares by the door.
fn kDome(p: V) S {
    const q = s.rz(p, v(0, 0, 0), 0.07);
    const pts = [_][2]f32{ .{ 0, -0.1 }, .{ 1.62, -0.1 }, .{ 1.70, 0.5 }, .{ 1.50, 1.35 }, .{ 1.02, 2.05 }, .{ 0.5, 2.36 }, .{ 0, 2.42 } };
    var d = lathe(v(q.x * 0.94, q.y, q.z), &pts) - 0.05;
    d += 0.016 * s.smooth(0.07, 0.02, @abs(@mod(q.y + 0.04 * s.noise(p, 1.5), 0.30) - 0.15)) + s.noise(p, 4) * 0.05;
    const arch = @sqrt(p.z * p.z * 0.8 + @max(p.y - 0.42, 0) * @max(p.y - 0.42, 0));
    const lip = @max(@max(arch - 0.92, @abs(p.x - 1.5) - 0.34), -p.y);
    d = smax(smin(d, lip, 0.08), -@max(arch - 0.58, 0.9 - p.x), 0.04);
    // Chimney on the cold side, its lip bitten off.
    var ch = cap(p, v(-0.85, 1.2, -0.55), v(-1.05, 3.25, -0.72), 0.46, 0.33);
    ch = smax(ch, p.y - 3.1 - 0.4 * p.z - 0.2 * s.noise(p, 3), 0.03);
    d = smin(d, smax(ch, -cap(p, v(-1.0, 2.4, -0.7), v(-1.08, 3.8, -0.74), 0.2, 0.2), 0.03), 0.12);
    var r = m(smax(d, -p.y - 0.05, 0.02), if (arch < 0.74 and p.x > 0.9 or p.y > 2.75 + 0.3 * s.noise(p, 2)) c(.soot) else if (s.noise(p, 1.3) > 0.2) c(.clay) else c(.grit));
    // Team glaze poured over the crown, running furthest down one flank.
    const run = 1.75 - 0.75 * s.smooth(0.1, 1.0, @sin(std.math.atan2(p.z, p.x) + 2.2)) - 0.3 * s.noise(p, 1.6);
    if (p.y > run and p.x > -0.72) r = m(r.d - 0.015, c(.glaze));
    r = u(r, m(ell(p, v(1.0, 0.25, 0.04), v(0.34, 0.26, 0.48)) + s.noise(p, 5) * 0.08, c(.team_glow)));
    r = u(r, m(cyl(p, v(1.55, 0.28, 1.25), 0.34, 0.30, 0.28, 0.04), c(.clay)));
    return u(r, m(sph(p, v(1.58, 0.74, 1.23), 0.22), c(.porcelain)));
}
const barracks = [_]Part{.{ .name = "kiln", .f = kDome, .lo = v(-2.0, -0.1, -2.0), .hi = v(2.1, 3.7, 2.0), .cell = 0.055, .chain = bone(0) }};

// ----------------------------------------------------------------- minions
// Kiln dolls: unglazed-bright bodies, team-glazed lids. Bones: 0 body 1 head 2/3 arms 4/5 legs. One unit tall.

fn legP(p: V) S {
    var r = m(cap(p, v(0, 0.30, 0.13), v(0, 0.10, 0.13), 0.075, 0.085), c(.soot));
    r = u(r, m(ell(p, v(0.04, 0.055, 0.13), v(0.13, 0.06, 0.085)), c(.soot)));
    return r;
}
fn mBody(p: V) S {
    const pts = [_][2]f32{ .{ 0, 0.26 }, .{ 0.20, 0.26 }, .{ 0.33, 0.42 }, .{ 0.34, 0.56 }, .{ 0.24, 0.72 }, .{ 0.16, 0.78 }, .{ 0, 0.78 } };
    const d = lathe(p, &pts) - 0.02;
    var r = m(d, if (p.y < 0.40 + 0.03 * @sin(std.math.atan2(p.z, p.x) * 6)) c(.soot) else c(.clay));
    r = u(r, m(s.torus(p, v(0, 0.50, 0), 0.365, 0.026), c(.hemp)));

    // Sash knot
    r = u(r, m(@max(@abs(p.x - 0.36) - 0.02, @max(@abs(p.z) - 0.10, @max(p.y - 0.50, 0.26 - p.y + @abs(p.z) * 0.6))), c(.dye)));
    return r;
}
fn rBody(p: V) S {
    const pts = [_][2]f32{ .{ 0, 0.20 }, .{ 0.30, 0.18 }, .{ 0.27, 0.30 }, .{ 0.17, 0.52 }, .{ 0.22, 0.66 }, .{ 0.15, 0.78 }, .{ 0, 0.80 } };
    const d = lathe(p, &pts) - 0.02;
    const a = std.math.atan2(p.z, p.x);
    var r = m(d + 0.008 * @sin(a * 12) * s.smooth(0.5, 0.25, p.y), if (p.y < 0.46) c(.dye) else c(.clay));
    r = u(r, m(s.torus(p, v(0, 0.50, 0), 0.185, 0.024), c(.hemp)));
    r = u(r, m(s.torus(p, v(0, 0.20, 0), 0.305, 0.022), c(.hemp)));
    return r;
}
fn faceDoll(p: V, r_: S) S {
    var r = r_;
    const q = s.mirrorZ(p);
    if (p.x > 0.08 and @abs(q.z - 0.085) < 0.035 and @abs(p.y - 0.965 + 0.2 * (q.z - 0.085)) < 0.020) r.m = c(.team_glow);
    return r;
}
fn mHead(p: V) S {
    var r = faceDoll(p, m(ell(p, v(0, 0.95, 0), v(0.215, 0.20, 0.215)), c(.clay)));
    // Pot-lid helmet
    const pts = [_][2]f32{ .{ 0, 1.02 }, .{ 0.30, 1.02 }, .{ 0.31, 1.05 }, .{ 0.22, 1.13 }, .{ 0.08, 1.19 }, .{ 0, 1.19 } };
    r = u(r, m(lathe(p, &pts) - 0.015, c(.dye)));
    r = u(r, m(s.torus(p, v(0, 1.035, 0), 0.315, 0.024), c(.wood)));
    r = u(r, m(sph(p, v(0, 1.23, 0), 0.055), c(.wood)));
    return r;
}
fn rHead(p: V) S {
    var r = faceDoll(p, m(ell(p, v(0, 0.95, 0), v(0.19, 0.20, 0.19)), c(.clay)));
    // Tall reed hat
    const pts = [_][2]f32{ .{ 0, 1.0 }, .{ 0.36, 0.99 }, .{ 0.37, 1.02 }, .{ 0.16, 1.18 }, .{ 0.05, 1.42 }, .{ 0, 1.44 } };
    r = u(r, m(lathe(p, &pts) - 0.012, c(.dye)));

    r = u(r, m(sph(p, v(0, 1.45, 0), 0.04), c(.wood)));
    return r;
}
fn doll(p: V, sd: f32) S {
    var r = m(sph(p, v(0, 0.66, 0.30 * sd), 0.085), c(.wood));
    r = u(r, m(cap(p, v(0, 0.64, 0.32 * sd), v(0.02, 0.44, 0.36 * sd), 0.065, 0.055), c(.clay)));
    r = u(r, m(sph(p, v(0.02, 0.40, 0.36 * sd), 0.07), c(.soot)));
    return r;
}
fn mArmR(p: V) S {
    var r = doll(p, 1);
    // Cleaver along +x from the fist
    const q = p.sub(v(0.02, 0.40, 0.36));
    const pts = [_][2]f32{ .{ 0.10, -0.03 }, .{ 0.62, -0.10 }, .{ 0.72, 0.06 }, .{ 0.52, 0.09 }, .{ 0.10, 0.05 } };
    r = u(r, m(s.bevel(s.poly(q.x, q.y, &pts), q.z, 0.03, 0.5), c(.clay)));
    r = u(r, m(box(q, v(0.09, 0.01, 0), v(0.03, 0.09, 0.06), 0.02), c(.wood)));
    r = u(r, m(cap(q, v(-0.10, 0, 0), v(0.08, 0, 0), 0.028, 0.028), c(.soot)));
    return r;
}
fn mArmL(p: V) S {
    var r = doll(p, -1);
    const q = s.rz(p, v(0.16, 0.44, -0.38), -pi / 2.0);
    const sh = smax(ell(q, v(0, -0.16, 0), v(0.36, 0.26, 0.36)), -(q.y + 0.02), 0.02);
    r = u(r, m(sh, if (rad(q) > 0.24) c(.soot) else c(.dye)));
    r = u(r, m(s.torus(q, v(0, 0.0, 0), 0.29, 0.026), c(.wood)));
    r = u(r, m(sph(q, v(0, 0.10, 0), 0.05), c(.wood)));
    return r;
}
fn rArmR(p: V) S {
    var r = doll(p, 1);
    const q = p.sub(v(0.02, 0.40, 0.36));
    r = u(r, m(cap(q, v(0, -0.36, 0), v(0, 0.62, 0), 0.026, 0.026), c(.soot)));
    r = u(r, m(cap(q, v(0, 0.62, 0), v(0.16, 0.74, 0), 0.026, 0.02), c(.soot)));
    r = u(r, m(sph(q, v(0.16, 0.60, 0), 0.095), c(.team_glow)));
    r = u(r, m(s.torus(q, v(0.16, 0.69, 0), 0.05, 0.02), c(.wood)));
    r = u(r, m(s.torus(q, v(0.16, 0.51, 0), 0.05, 0.02), c(.wood)));
    return r;
}
fn rArmL(p: V) S {
    return doll(p, -1);
}
fn sBody(p: V) S {
    // A kiln mortar on a lacquer sled
    const q = s.mirrorZ(p);
    var r = m(box(q, v(0, 0.36, 0.34), v(0.72, 0.09, 0.09), 0.04), c(.soot));
    r = u(r, m(box(p, v(0, 0.40, 0), v(0.50, 0.07, 0.36), 0.03), c(.soot)));
    r = u(r, m(cyl(s.rx(q, v(0.0, 0.0, 0), 0), v(0, 0.40, 0), 0.46, 0.42, 0.10, 0.03), c(.wood)));
    r = u(r, m(sph(q, v(0.72, 0.38, 0.34), 0.10), c(.wood)));
    r = u(r, m(sph(q, v(-0.72, 0.38, 0.34), 0.10), c(.wood)));
    r = u(r, m(@max(@abs(p.x + 0.46) - 0.02, @max(@abs(p.z) - 0.30, @max(p.y - 0.86, 0.40 - p.y + 0.1 * @abs(@sin(p.z * 14))))), c(.dye)));
    return r;
}
fn sPot(p: V) S {
    // Barrel along +y of bone 1, pivot at origin
    const pts = [_][2]f32{ .{ 0, -0.34 }, .{ 0.22, -0.32 }, .{ 0.38, -0.10 }, .{ 0.38, 0.14 }, .{ 0.27, 0.40 }, .{ 0.24, 0.56 }, .{ 0.34, 0.66 }, .{ 0.22, 0.68 }, .{ 0.16, 0.50 }, .{ 0.0, 0.46 } };
    const d = lathe(p, &pts) - 0.02;
    const a = std.math.atan2(p.z, p.x);
    var r = m(d, c(.clay));
    if (p.y > 0.26 - 0.10 * @sin(a * 4) * @sin(a * 3 + 1)) r = m(d - 0.008, c(.dye));
    if (rad(p) < 0.2 and p.y > 0.40) r = m(d, c(.team_glow));
    r = u(r, m(s.torus(p, v(0, 0.66, 0), 0.335, 0.032), c(.soot)));
    r = u(r, m(s.torus(p, v(0, -0.02, 0), 0.405, 0.028), c(.hemp)));
    return r;
}
fn sWheel(p: V) S {
    const q = s.rx(p, v(0, 0, 0), pi / 2.0);
    var r = m(@max(@abs(rad(q) - 0.25) - 0.05, @abs(q.y) - 0.055), c(.soot));
    const f = fold(q, 6);
    r = u(r, m(@max(@abs(f.z) - 0.028, @max(f.x - 0.25, @abs(q.y) - 0.035)), c(.soot)));
    r = u(r, m(sph(q, v(0, 0, 0), 0.085), c(.wood)));
    r = u(r, m(s.torus(q, v(0, 0, 0), 0.30, 0.018), c(.wood)));
    return r;
}
const leg_part: Part = .{ .name = "leg", .f = legP, .lo = v(-0.12, -0.02, 0.02), .hi = v(0.20, 0.42, 0.26), .cell = 0.024, .chain = bone(4), .mirror = true, .mbone = 5 };
const melee = [_]Part{
    leg_part,
    .{ .name = "body", .f = mBody, .lo = v(-0.42, 0.22, -0.42), .hi = v(0.42, 0.84, 0.42), .cell = 0.022, .chain = bone(0) },
    .{ .name = "head", .f = mHead, .lo = v(-0.36, 0.70, -0.36), .hi = v(0.36, 1.32, 0.36), .cell = 0.020, .chain = bone(1) },
    .{ .name = "arm_r", .f = mArmR, .lo = v(-0.14, 0.26, 0.16), .hi = v(0.80, 0.80, 0.50), .cell = 0.019, .chain = bone(2), .loose = true },
    .{ .name = "arm_l", .f = mArmL, .lo = v(-0.14, 0.06, -0.80), .hi = v(0.34, 0.86, -0.02), .cell = 0.021, .chain = bone(3), .loose = true },
};
const ranged = [_]Part{
    leg_part,
    .{ .name = "body", .f = rBody, .lo = v(-0.38, 0.12, -0.38), .hi = v(0.38, 0.86, 0.38), .cell = 0.021, .chain = bone(0) },
    .{ .name = "head", .f = rHead, .lo = v(-0.42, 0.72, -0.42), .hi = v(0.42, 1.54, 0.42), .cell = 0.021, .chain = bone(1) },
    .{ .name = "arm_r", .f = rArmR, .lo = v(-0.12, 0.0, 0.16), .hi = v(0.34, 1.22, 0.50), .cell = 0.019, .chain = bone(2), .loose = true },
    .{ .name = "arm_l", .f = rArmL, .lo = v(-0.14, 0.30, -0.50), .hi = v(0.14, 0.80, -0.16), .cell = 0.021, .chain = bone(3), .loose = true },
};
const siege = [_]Part{
    .{ .name = "body", .f = sBody, .lo = v(-0.86, 0.22, -0.55), .hi = v(0.86, 0.92, 0.55), .cell = 0.026, .chain = bone(0) },
    .{ .name = "pot", .f = sPot, .lo = v(-0.46, -0.40, -0.46), .hi = v(0.46, 0.76, 0.46), .cell = 0.024, .chain = bone(1), .loose = true },
    .{ .name = "wheel_f", .f = sWheel, .lo = v(-0.34, -0.34, -0.12), .hi = v(0.34, 0.34, 0.12), .cell = 0.022, .chain = bone(2), .loose = true },
    .{ .name = "wheel_b", .f = sWheel, .lo = v(-0.34, -0.34, -0.12), .hi = v(0.34, 0.34, 0.12), .cell = 0.022, .chain = bone(3), .loose = true },
    .{ .name = "wheel_f2", .f = sWheel, .lo = v(-0.34, -0.34, -0.12), .hi = v(0.34, 0.34, 0.12), .cell = 0.022, .chain = bone(4), .loose = true },
    .{ .name = "wheel_b2", .f = sWheel, .lo = v(-0.34, -0.34, -0.12), .hi = v(0.34, 0.34, 0.12), .cell = 0.022, .chain = bone(5), .loose = true },
};

// ----------------------------------------------------------------- scenery

/// Cloud-pine pad: flattened mound, flat underside, painted highlight on top.
fn pad(p: V, at: V, r: f32, h: f32) S {
    const q = p.sub(at);
    const n = s.noise(p, 2.6) * 0.20 + s.noise(p, 6.0) * 0.10;
    // Needle tufts: small scalloped cells over a flattened pad
    const tuft = s.smooth(0.6, 0.0, s.chisel(p, 4.2)) * 0.07;
    const d = smax(ell(q, v(0, 0, 0), v(r, h * 0.8, r)) - n * r * 0.6 + tuft, -q.y - h * 0.12, 0.06);
    return m(d * 0.75, if (q.y + n * 0.5 > h * 0.42) c(.leaf_hi) else c(.leaf));
}
fn pineA(p: V) S {
    var t = cap(p, v(0, 0, 0), v(0.18, 0.9, 0.05), 0.20, 0.14);
    t = smin(t, cap(p, v(0.18, 0.9, 0.05), v(-0.10, 1.8, -0.05), 0.14, 0.09), 0.08);
    t = smin(t, cap(p, v(0.1, 1.0, 0.0), v(0.75, 1.35, 0.35), 0.09, 0.05), 0.06);
    t = smin(t, cap(p, v(-0.02, 1.4, 0.0), v(-0.65, 1.65, -0.30), 0.08, 0.04), 0.06);
    var r = m(t + 0.02 * s.noise(p, 7), c(.lacquer_soft));
    r = u(r, pad(p, v(-0.05, 2.05, -0.05), 0.95, 0.50));
    r = u(r, pad(p, v(0.80, 1.42, 0.35), 0.72, 0.36));
    r = u(r, pad(p, v(-0.75, 1.62, -0.35), 0.66, 0.34));
    r = u(r, pad(p, v(0.10, 1.30, -0.78), 0.55, 0.28));
    return r;
}
fn pineB(p: V) S {
    var t = cap(p, v(0, 0, 0), v(-0.22, 0.7, 0.10), 0.18, 0.12);
    t = smin(t, cap(p, v(-0.22, 0.7, 0.10), v(0.10, 1.25, 0.0), 0.12, 0.07), 0.08);
    t = smin(t, cap(p, v(-0.22, 0.7, 0.1), v(-0.70, 0.95, 0.30), 0.07, 0.04), 0.06);
    var r = m(t + 0.02 * s.noise(p, 7), c(.lacquer_soft));
    r = u(r, pad(p, v(0.15, 1.45, 0.0), 0.85, 0.42));
    r = u(r, pad(p, v(-0.75, 1.05, 0.32), 0.60, 0.30));
    r = u(r, pad(p, v(0.45, 0.95, -0.50), 0.50, 0.25));
    return r;
}
/// Scholar's rock: upright, waisted, pierced.
fn rockA(p: V) S {
    var d = ell(p, v(0, 0.35, 0), v(0.75, 0.55, 0.60));
    d = smin(d, ell(p, v(0.12, 1.0, 0.05), v(0.50, 0.62, 0.42)), 0.2);
    d = smin(d, ell(p, v(-0.22, 1.45, -0.05), v(0.42, 0.40, 0.36)), 0.15);
    d = smax(d, -cap(p, v(0.15, 0.95, -0.8), v(0.22, 1.05, 0.8), 0.17, 0.13), 0.08);
    d = smax(d, -cap(p, v(-0.9, 0.55, 0.1), v(0.0, 0.75, 0.25), 0.14, 0.10), 0.08);
    d += s.noise(p, 2.4) * 0.16 + 0.05 * s.smooth(0.25, 0.0, s.chisel(p, 2.1));
    return m(smax(d * 0.8, -p.y - 0.05, 0.02), c(.stone));
}
/// A heap of broken ware half sunk in the moss.
fn rockB(p: V) S {
    var d = ell(p, v(0, 0.10, 0), v(0.80, 0.42, 0.70)) + s.noise(p, 2.8) * 0.16 + 0.05 * s.smooth(0.25, 0.0, s.chisel(p, 2.4));
    d = smax(d * 0.85, -p.y - 0.05, 0.02);
    var r = m(d, c(.stone));
    const A = struct { o: V, a: f32, b: f32, r: f32 };
    for ([_]A{ .{ .o = v(0.35, 0.30, 0.30), .a = 0.7, .b = 0.5, .r = 0.46 }, .{ .o = v(-0.40, 0.28, 0.05), .a = -0.8, .b = 2.3, .r = 0.40 }, .{ .o = v(0.05, 0.34, -0.45), .a = 0.4, .b = 4.0, .r = 0.36 } }) |q| {
        const t = s.rz(s.ry(p, q.o, q.b), v(0, 0, 0), q.a);
        const bowl = @max(@abs(sph(t, v(0, q.r * 0.6, 0), q.r)) - 0.028, t.y - q.r * 0.35 + 0.12 * @sin(std.math.atan2(t.z, t.x) * 4 + q.b));
        r = u(r, m(bowl * 0.85, if (t.y > q.r * 0.24) c(.rust) else c(.celadon)));
    }
    return r;
}
fn lantern(p: V) S {
    const q = fold(p, 6);
    var r = m(@max(q.x - 0.34, @abs(p.y - 0.07) - 0.09), c(.stone));
    r = u(r, m(cyl(p, v(0, 0.50, 0), 0.10, 0.085, 0.42, 0.02), c(.lacquer)));
    r = u(r, m(@max(q.x - 0.27, @abs(p.y - 0.94) - 0.045), c(.lacquer)));
    r = u(r, m(@max(q.x - 0.19, @abs(p.y - 1.14) - 0.17), c(.lamp)));
    const post = fold(s.ry(p, v(0, 0, 0), pi / 6.0), 6);
    r = u(r, m(box(post, v(0.215, 1.14, 0), v(0.024, 0.18, 0.024), 0.008), c(.gold)));
    const pts = [_][2]f32{ .{ 0, 1.31 }, .{ 0.42, 1.28 }, .{ 0.40, 1.34 }, .{ 0.20, 1.45 }, .{ 0.06, 1.62 }, .{ 0, 1.62 } };
    r = u(r, m(lathe(p, &pts) - 0.01, c(.lacquer)));
    r = u(r, m(s.torus(p, v(0, 1.30, 0), 0.405, 0.020), c(.gold)));
    r = u(r, m(sph(p, v(0, 1.66, 0), 0.055), c(.team_glow)));
    return r;
}
fn pedestal(p: V) S {
    const q = fold(p, 8);
    var d = @max(q.x - 1.42 + @max(0, p.y + 0.18) * 0.35, @max(p.y, -0.34 - p.y));
    d = @min(d, @max(q.x - 1.55, @max(p.y + 0.20, -0.36 - p.y)));
    var r = m(d, c(.lacquer));
    r = u(r, m(s.torus(p, v(0, 0.0, 0), 1.18, 0.016), c(.gold)));
    r = u(r, m(@max(@abs(q.x - 1.46) - 0.02, @abs(p.y + 0.20) - 0.02), c(.gold)));
    return r;
}
fn shard(p: V) S {
    // Curved chip of glazed ware with a gold break line
    const d = @abs(sph(p, v(0, -1.2, 0), 1.2)) - 0.06;
    const pts = [_][2]f32{ .{ -0.5, -0.35 }, .{ 0.2, -0.55 }, .{ 0.6, 0.05 }, .{ 0.15, 0.55 }, .{ -0.45, 0.3 } };
    const o = s.poly(p.x, p.z, &pts);
    return m(@max(d, o) * 0.9, c(.tint));
}
fn rubble(p: V) S {
    const d = ell(p, v(0, 0, 0), v(0.5, 0.42, 0.46)) + 0.22 * s.smooth(0.5, 0.0, s.chisel(p.add(v(3, 1, 2)), 1.4)) - 0.05;
    return m(d * 0.8, c(.stone));
}
/// Low scrub: two lopsided mounds, one far larger.
fn bush(p: V) S {
    var r = pad(p, v(-0.08, 0.26, 0.02), 0.62, 0.46);
    r = u(r, pad(p, v(0.46, 0.16, 0.24), 0.30, 0.24));
    return m(@max(r.d, -p.y - 0.05), r.m);
}
/// A tuft of moon-bleached grass: blades of unequal length leaning one way.
fn reed(p: V) S {
    var d: f32 = 9;
    for (0..11) |i| {
        const a = @as(f32, @floatFromInt(i)) * 2.4;
        const k = s.hash(@floatFromInt(i), 3, 1);
        const r0 = 0.05 + 0.16 * @sqrt(k);
        const o = v(@cos(a) * r0, 0, @sin(a) * r0);
        const h = 0.55 + 0.65 * s.hash(@floatFromInt(i), 9, 4);
        const mid_ = o.add(v(@cos(a) * 0.05 + 0.05, h * 0.6, @sin(a) * 0.05));
        const tip = o.add(v(@cos(a) * 0.16 + 0.22 * h, h, @sin(a) * 0.16 + 0.04));
        d = @min(d, cap(p, o, mid_, 0.040, 0.036));
        d = @min(d, cap(p, mid_, tip, 0.036, 0.012));
    }
    return m(d, if (p.y > 0.62 + 0.2 * s.noise(p, 5)) c(.reed) else c(.leaf_hi));
}
/// Saggars (the clay boxes ware is fired in): a stack that has begun to go.
fn saggar(p: V) S {
    var r: S = m(9, c(.clay));
    const B = struct { o: V, r: f32, h: f32, t: f32 };
    for ([_]B{ .{ .o = v(0, 0.26, 0), .r = 0.50, .h = 0.27, .t = 0 }, .{ .o = v(0.06, 0.78, -0.03), .r = 0.47, .h = 0.24, .t = 0.05 }, .{ .o = v(-0.02, 1.20, 0.06), .r = 0.49, .h = 0.17, .t = -0.12 }, .{ .o = v(0.10, 1.56, 0.0), .r = 0.36, .h = 0.15, .t = 0.16 }, .{ .o = v(0.78, 0.18, 0.40), .r = 0.34, .h = 0.20, .t = 1.2 }, .{ .o = v(-0.62, 0.13, -0.52), .r = 0.40, .h = 0.14, .t = 0.2 } }, 0..) |b, i| {
        const q = s.rz(p, b.o, b.t);
        var d = cyl(q, v(0, 0, 0), b.r, b.r * 0.96, b.h, 0.04);
        d = smax(d, -cyl(q, v(0, b.h, 0), b.r - 0.08, b.r - 0.08, b.h * 0.7, 0.02), 0.02);
        d += s.noise(p, 5) * 0.03;
        r = u(r, m(d, if (i % 3 == 1) c(.soot) else c(.clay)));
    }
    return m(smax(r.d, -p.y - 0.05, 0.02), r.m);
}
/// A great storage vat, half buried, its mouth broken toward the path.
fn jar(p: V) S {
    const q = s.rz(p, v(0, 0.55, 0), -0.32);
    const pts = [_][2]f32{ .{ 0, -0.9 }, .{ 0.55, -0.9 }, .{ 0.98, -0.2 }, .{ 1.06, 0.35 }, .{ 0.86, 0.85 }, .{ 0.58, 1.02 }, .{ 0.66, 1.14 }, .{ 0, 1.14 } };
    var d = lathe(q, &pts) + 0.012 * @sin(q.y * 30);
    d = @abs(d + 0.07) - 0.07;
    d = smax(d, -cyl(q, v(0, 1.1, 0), 0.50, 0.50, 0.3, 0.02), 0.03);
    // The bite out of the rim.
    d = smax(d, -(sph(q, v(0.95, 0.85, 0.35), 0.62) + s.noise(p, 3) * 0.3), 0.02);
    return m(smax(d * 0.8, -p.y - 0.08, 0.02), if (q.y > 0.98 + 0.2 * s.noise(p, 2)) c(.celadon) else if (s.noise(p, 1.6) > 0.16) c(.soot) else c(.clay));
}
/// A kiln's stoking mouth: a thick arch of brick with embers far inside.
fn mouth(p: V) S {
    const q = v(p.x, p.y, p.z);
    const a = @sqrt(q.z * q.z + @max(q.y - 0.5, 0) * @max(q.y - 0.5, 0) + (if (q.y < 0.5) @as(f32, 0) else 0));
    var d = @max(@max(a - 0.98, @abs(q.x) - 0.62), q.y - 1.55);
    d = @max(d, -@max(a - 0.52, 0.10 - q.y));
    d += 0.012 * @sin(std.math.atan2(q.z, q.y - 0.5) * 18) + s.noise(p, 4) * 0.05;
    var r = m(smax(d, -q.y - 0.05, 0.03), if (a < 0.66) c(.soot) else c(.grit));
    r = u(r, m(box(p, v(-0.35, 0.30, 0), v(0.12, 0.26, 0.5), 0.03), c(.soot)));
    r = u(r, m(ell(p, v(-0.05, 0.12, 0.05), v(0.26, 0.12, 0.36)) + s.noise(p, 6) * 0.08, c(.ms_amber)));
    r = u(r, m(box(p, v(0.56, 0.10, 0.1), v(0.22, 0.10, 0.75), 0.03) + s.noise(p, 4) * 0.04, c(.clay)));
    return r;
}
/// A kiln's flue: straight, square-shouldered, its lip broken on one side.
fn flue(p: V) S {
    const k = 1 - 0.10 * p.y;
    var d = box(v(p.x / k, p.y, p.z / k), v(0, 1.1, 0), v(0.40, 1.15, 0.36), 0.04) * 0.85;
    d = @min(d, box(p, v(0, 0.12, 0), v(0.58, 0.16, 0.52), 0.04));
    d = @min(d, box(p, v(0.02, 1.72, 0), v(0.42, 0.07, 0.38), 0.02));
    d = smax(d, -box(p, v(0, 2.2, 0), v(0.20, 0.9, 0.18), 0.02), 0.02);
    d = smax(d, -(p.y - 2.02 - 0.5 * p.x - 0.25 * s.noise(p, 3)) * -1, 0.02);
    d += 0.014 * s.smooth(0.10, 0.03, @abs(@mod(p.y, 0.26) - 0.13)) + s.noise(p, 5) * 0.03;
    return m(smax(d, -p.y - 0.1, 0.02), if (p.y > 1.5 + 0.3 * s.noise(p, 2)) c(.soot) else c(.grit));
}
const flue_ = [_]Part{.{ .name = "flue", .f = flue, .lo = v(-0.75, -0.15, -0.7), .hi = v(0.75, 2.5, 0.7), .cell = 0.052, .chain = bone(0) }};
const bush_ = [_]Part{.{ .name = "bush", .f = bush, .lo = v(-1.0, -0.1, -0.9), .hi = v(1.0, 0.95, 0.9), .cell = 0.060, .chain = bone(0) }};
const reed_ = [_]Part{.{ .name = "reed", .f = reed, .lo = v(-0.5, -0.06, -0.5), .hi = v(0.9, 1.3, 0.6), .cell = 0.034, .chain = bone(0) }};
const saggar_ = [_]Part{.{ .name = "saggar", .f = saggar, .lo = v(-1.2, -0.1, -1.1), .hi = v(1.3, 1.9, 1.0), .cell = 0.055, .chain = bone(0) }};
const jar_ = [_]Part{.{ .name = "jar", .f = jar, .lo = v(-1.3, -0.15, -1.25), .hi = v(1.6, 1.9, 1.25), .cell = 0.055, .chain = bone(0) }};
const mouth_ = [_]Part{.{ .name = "mouth", .f = mouth, .lo = v(-0.8, -0.1, -1.15), .hi = v(0.9, 1.7, 1.15), .cell = 0.052, .chain = bone(0) }};
const pine_a = [_]Part{.{ .name = "pine", .f = pineA, .lo = v(-1.7, -0.05, -1.5), .hi = v(1.8, 2.75, 1.4), .cell = 0.070, .chain = bone(0) }};
const pine_b = [_]Part{.{ .name = "pine", .f = pineB, .lo = v(-1.5, -0.05, -1.2), .hi = v(1.2, 2.1, 1.1), .cell = 0.062, .chain = bone(0) }};
const rock_a = [_]Part{.{ .name = "rock", .f = rockA, .lo = v(-1.0, -0.08, -0.9), .hi = v(1.0, 2.1, 0.9), .cell = 0.055, .chain = bone(0) }};
const rock_b = [_]Part{.{ .name = "rock", .f = rockB, .lo = v(-1.0, -0.08, -0.95), .hi = v(1.0, 0.95, 0.95), .cell = 0.042, .chain = bone(0) }};
const lantern_ = [_]Part{.{ .name = "lantern", .f = lantern, .lo = v(-0.48, -0.04, -0.48), .hi = v(0.48, 1.75, 0.48), .cell = 0.026, .chain = bone(0) }};
const pedestal_ = [_]Part{.{ .name = "pedestal", .f = pedestal, .lo = v(-1.7, -0.40, -1.7), .hi = v(1.7, 0.06, 1.7), .cell = 0.032, .chain = bone(0) }};
const shard_ = [_]Part{.{ .name = "shard", .f = shard, .lo = v(-0.6, -0.4, -0.65), .hi = v(0.7, 0.12, 0.65), .cell = 0.055, .chain = bone(0) }};
const rubble_ = [_]Part{.{ .name = "rubble", .f = rubble, .lo = v(-0.7, -0.6, -0.65), .hi = v(0.7, 0.6, 0.65), .cell = 0.09, .chain = bone(0) }};

/// Assets after the heroes, in assets.zig order.
pub const all = [_][]const Part{ &melee, &ranged, &siege, &tower, &core, &barracks, &pine_a, &pine_b, &rock_a, &rock_b, &lantern_, &pedestal_, &shard_, &rubble_, &bush_, &reed_, &saggar_, &jar_, &mouth_, &flue_ };
