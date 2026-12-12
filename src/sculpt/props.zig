const std = @import("std");
const s = @import("sdf.zig");
const style = @import("../style.zig");
const H = @import("anatomy.zig");
const flora = @import("flora.zig");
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
const sph = s.sph;
const c = H.c;
const bone = H.bone;
const rad = H.rxz;

fn fold(p: V, n: f32) V {
    const sec = std.math.tau / n;
    const a = @mod(std.math.atan2(p.z, p.x) + sec * 0.5, sec) - sec * 0.5;
    const r = rad(p);
    return v(r * @cos(a), p.y, r * @sin(a));
}

fn tPlinth(p: V) S {
    const d = @min(box(p, v(0, 0.17, 0), v(0.62, 0.17, 0.62), 0.008), box(p, v(0, 0.355, 0), v(0.55, 0.035, 0.55), 0.006));
    return u(m(smax(d, -p.y, 0.008), c(.blade)), m(box(p, v(0, 0.415, 0), v(0.455, 0.040, 0.455), 0.005), c(.lacquer)));
}
fn tPillar(p: V) S {
    const w: f32 = 0.48;
    var d = smax(box(p, v(0, 1.875, 0), v(w, 1.445, w), 0.007), -@min(box(p, v(-w, 1.875, w), v(0.022, 1.43, 0.022), 0.004), box(p, v(w, 1.875, -w), v(0.022, 1.43, 0.022), 0.004)), 0.004);
    d = smax(d, -box(p, v(0, 3.295, 0), v(w + 0.05, 0.016, w + 0.05), 0.003), 0.004);
    return m(d, c(.bough));
}
fn tCubeFrame(p: V) S {
    const w: f32 = 0.48;
    const h: f32 = 0.405;
    const yc: f32 = 3.73;
    const ax = @abs(p.x);
    const az = @abs(p.z);
    const ay = @abs(p.y - yc);
    var frame = @min(box(v(ax, p.y, az), v(w, yc, w), v(0.016, h, 0.016), 0.003), @min(box(v(p.x, ay, az), v(0, h, w), v(w, 0.015, 0.015), 0.003), box(v(ax, ay, p.z), v(w, h, 0), v(0.015, 0.015, w), 0.003)));
    frame = @min(frame, @min(box(v(p.x, p.y, az), v(0, 3.74, w), v(w, 0.011, 0.011), 0.003), box(v(ax, p.y, p.z), v(w, 3.74, 0), v(0.011, 0.011, w), 0.003)));
    frame = @min(frame, @min(box(p, v(0, yc + h, 0), v(w, 0.012, 0.012), 0.003), box(p, v(0, yc + h, 0), v(0.012, 0.012, w), 0.003)));
    return u(m(frame, c(.hemp)), m(box(p, v(0, yc, 0), v(w - 0.015, h - 0.012, w - 0.015), 0.005), c(.celadon)));
}
fn tCore(p: V) S {
    return m(s.crystal(v(p.x, @abs(p.y), p.z), 0.08, 0.15), c(.team_glow));
}
fn tBeacon(p: V) S {
    return m(@min(box(p, v(0, 0, 0), v(0.36, 0.016, 0.018), 0.004), box(v(@abs(p.x), p.y, @abs(p.z)), v(0, 0, 0), v(0.018, 0.016, 0.36), 0.004)), c(.hemp));
}
const tower = [_]Part{
    .{ .name = "plinth", .f = tPlinth, .lo = v(-0.70, -0.04, -0.70), .hi = v(0.70, 0.48, 0.70), .cell = 0.020, .chain = bone(0) },
    .{ .name = "pillar", .f = tPillar, .lo = v(-0.54, 0.40, -0.54), .hi = v(0.54, 3.36, 0.54), .cell = 0.016, .chain = bone(0) },
    .{ .name = "cube", .f = tCubeFrame, .lo = v(-0.53, 3.30, -0.53), .hi = v(0.53, 4.18, 0.53), .cell = 0.015, .chain = bone(0) },
    .{ .name = "core", .f = tCore, .lo = v(-0.11, -0.18, -0.11), .hi = v(0.11, 0.18, 0.11), .cell = 0.020, .chain = bone(1), .loose = true },
    .{ .name = "beacon", .f = tBeacon, .lo = v(-0.42, -0.04, -0.42), .hi = v(0.42, 0.04, 0.42), .cell = 0.015, .chain = bone(2), .loose = true },
};

fn cBase(p: V) S {
    return m(cyl(p, v(0, -0.04, 0), 0.68, 0.58, 0.08, 0.02), c(.lacquer));
}
fn cObelisk(p: V) S {
    const t = s.clamp(p.y / 4.45, 0, 1);
    const r_prof = if (t < 0.24) 0.58 + (t / 0.24) * 0.26 else 0.84 * (1.0 - (t - 0.24) / 0.76 * 0.96);
    const sec = std.math.tau / 6.0;
    const th = @mod(std.math.atan2(p.z, p.x) + sec * 0.5, sec) - sec * 0.5;
    const hex_r = rad(p) * @cos(th);
    var body = smax(@max(@max(hex_r - r_prof, -p.y - 0.08), p.y - 4.45), -box(p, v(0, 2.28, 0), v(0.96, 1.48, 0.27), 0.012), 0.012);
    body = smax(body, -box(p, v(0, 2.28, 0), v(0.27, 1.48, 0.96), 0.012), 0.012);
    const glass = @max(@max(hex_r - r_prof * 0.84, 0.78 - p.y), p.y - 3.74);
    return u(m(body, c(.lacquer)), m(smax(glass, -box(p, v(0, 2.24, 0), v(0.14, 1.08, 0.14), 0.008), 0.008), c(.porcelain)));
}
fn cHeart(p: V) S {
    return u(m(box(p, v(0, 2.24, 0), v(0.072, 0.96, 0.072), 0.012), c(.lumen)), m(box(p, v(0, 2.24, 0), v(0.095, 0.44, 0.095), 0.012), c(.team_glow)));
}
fn cSubtle(p: V) S {
    return m(s.torus(p, v(0, 0.02, 0), 0.62, 0.016), c(.lacquer));
}
const core = [_]Part{
    .{ .name = "base", .f = cBase, .lo = v(-0.74, -0.15, -0.74), .hi = v(0.74, 0.08, 0.74), .cell = 0.050, .chain = bone(0) },
    .{ .name = "obelisk", .f = cObelisk, .lo = v(-0.92, -0.10, -0.92), .hi = v(0.92, 4.52, 0.92), .cell = 0.036, .chain = bone(1), .loose = true },
    .{ .name = "heart", .f = cHeart, .lo = v(-0.18, 1.15, -0.18), .hi = v(0.18, 3.30, 0.18), .cell = 0.028, .chain = bone(1), .loose = true },
    .{ .name = "collar", .f = cSubtle, .lo = v(-0.68, -0.02, -0.68), .hi = v(0.68, 0.06, 0.68), .cell = 0.032, .chain = bone(2), .loose = true },
};

fn kRelay(p: V) S {
    const d = @min(@min(box(p, v(0, 0.08, 0), v(1.10, 0.09, 1.72), 0.015), box(s.mirrorZ(p), v(-0.46, 0.80, 1.38), v(0.28, 0.78, 0.22), 0.015)), box(p, v(-0.08, 1.66, 0), v(0.62, 0.11, 1.94), 0.014));
    var r = u(m(smax(d, -p.y - 0.04, 0.01), c(.blade)), m(box(p, v(0.16, 0.18, 0), v(0.54, 0.05, 0.76), 0.010), c(.lacquer)));
    r = u(u(r, m(box(p, v(0.16, 0.24, 0), v(0.40, 0.035, 0.56), 0.008), c(.porcelain))), m(box(p, v(0.48, 1.54, 0), v(0.022, 0.018, 1.88), 0.005), c(.lamp)));
    return u(r, m(box(p, v(0.68, 0.20, 0), v(0.030, 0.020, 0.96), 0.005), c(.team_glow)));
}
const barracks = [_]Part{.{ .name = "relay", .f = kRelay, .lo = v(-1.20, -0.06, -2.04), .hi = v(1.20, 1.88, 2.04), .cell = 0.040, .chain = bone(0) }};

fn legP(p: V) S {
    return u(m(cap(p, v(0, 0.26, 0.12), v(0, 0.08, 0.12), 0.045, 0.035), c(.lacquer)), m(box(p, v(0.02, 0.04, 0.12), v(0.09, 0.04, 0.055), 0.015), c(.soot)));
}
fn mBody(p: V) S {
    const r = u(m(box(p, v(0, 0.44, 0), v(0.24, 0.16, 0.20), 0.04), c(.silk_pale)), m(box(p, v(0, 0.28, 0), v(0.20, 0.06, 0.18), 0.02), c(.lacquer)));
    return u(u(r, m(box(p, v(0.12, 0.46, 0), v(0.14, 0.08, 0.22), 0.02), c(.dye))), m(box(p, v(0.24, 0.46, 0), v(0.018, 0.025, 0.12), 0.006), c(.team_glow)));
}
fn rBody(p: V) S {
    const r = u(m(box(p, v(0, 0.56, 0), v(0.20, 0.14, 0.18), 0.045), c(.silk_pale)), m(box(p, v(0, 0.40, 0), v(0.14, 0.05, 0.13), 0.02), c(.lacquer)));
    return u(u(r, m(box(p, v(-0.04, 0.58, 0), v(0.16, 0.06, 0.20), 0.018), c(.dye))), m(box(p, v(0.20, 0.56, 0), v(0.018, 0.024, 0.10), 0.006), c(.team_glow)));
}
fn mHead(p: V) S {
    return u(m(box(p, v(0.02, 0.68, 0), v(0.14, 0.10, 0.14), 0.03), c(.lacquer)), m(box(p, v(0.15, 0.69, 0), v(0.020, 0.020, 0.095), 0.006), c(.team_glow)));
}
fn rHead(p: V) S {
    return u(u(m(cyl(p, v(0, 0.76, 0), 0.11, 0.09, 0.07, 0.02), c(.lacquer)), m(cap(p, v(-0.04, 0.80, 0.04), v(-0.06, 1.04, 0.04), 0.014, 0.008), c(.hemp))), m(box(p, v(0.10, 0.76, 0), v(0.022, 0.020, 0.07), 0.006), c(.team_glow)));
}
fn droneArm(p: V, sd: f32) S {
    return u(m(box(p, v(0, 0.48, 0.24 * sd), v(0.07, 0.06, 0.06), 0.018), c(.lacquer)), m(cap(p, v(0, 0.46, 0.26 * sd), v(0.04, 0.36, 0.28 * sd), 0.038, 0.032), c(.soot)));
}
fn mArmR(p: V) S {
    const q = p.sub(v(0.04, 0.36, 0.28));
    return u(u(droneArm(p, 1), m(box(q, v(0.24, 0.01, 0), v(0.22, 0.038, 0.018), 0.008), c(.lacquer))), m(box(q, v(0.28, 0.04, 0), v(0.18, 0.012, 0.010), 0.004), c(.team_glow)));
}
fn mArmL(p: V) S {
    const q = p.sub(v(0.12, 0.38, -0.30));
    return u(u(droneArm(p, -1), m(box(q, v(0, 0, 0), v(0.035, 0.19, 0.16), 0.014), c(.silk_pale))), m(box(q, v(0.025, 0, 0), v(0.018, 0.13, 0.11), 0.008), c(.lacquer)));
}
fn rArmR(p: V) S {
    const q = p.sub(v(0.04, 0.36, 0.28));
    return u(u(droneArm(p, 1), m(cap(q, v(0, -0.14, 0), v(0.18, 0.32, 0), 0.018, 0.014), c(.lacquer))), m(sph(q, v(0.19, 0.34, 0), 0.045), c(.team_glow)));
}
fn rArmL(p: V) S {
    return droneArm(p, -1);
}
fn sBody(p: V) S {
    var r = u(m(box(s.mirrorZ(p), v(0, 0.26, 0.28), v(0.56, 0.06, 0.06), 0.018), c(.lacquer)), m(box(p, v(-0.02, 0.42, 0), v(0.48, 0.15, 0.30), 0.035), c(.silk_pale)));
    r = u(u(r, m(box(p, v(0.44, 0.43, 0), v(0.03, 0.06, 0.22), 0.01), c(.lacquer))), m(box(p, v(-0.34, 0.56, 0), v(0.12, 0.06, 0.24), 0.018), c(.dye)));
    return u(r, m(box(p, v(0.47, 0.44, 0), v(0.016, 0.018, 0.16), 0.005), c(.lamp)));
}
fn sRail(p: V) S {
    return u(u(m(box(p, v(0, -0.08, 0), v(0.18, 0.18, 0.18), 0.025), c(.lacquer)), m(box(s.mirrorZ(p), v(0, 0.26, 0.09), v(0.07, 0.32, 0.038), 0.012), c(.soot))), m(box(p, v(0, 0.28, 0), v(0.032, 0.30, 0.032), 0.008), c(.team_glow)));
}
fn sWheel(p: V) S {
    const q = s.rx(p, v(0, 0, 0), std.math.pi / 2.0);
    const f = fold(q, 5);
    return u(u(m(@max(@abs(rad(q) - 0.19) - 0.055, @abs(q.y) - 0.062), c(.lacquer)), m(@max(@abs(f.z) - 0.020, @max(f.x - 0.18, @abs(q.y) - 0.032)), c(.hemp))), m(cyl(q, v(0, 0, 0), 0.065, 0.065, 0.045, 0.012), c(.silk_pale)));
}
const melee = [_]Part{
    .{ .name = "leg", .f = legP, .lo = v(-0.10, -0.02, 0.03), .hi = v(0.16, 0.32, 0.22), .cell = 0.022, .chain = bone(4), .mirror = true, .mbone = 5 },
    .{ .name = "body", .f = mBody, .lo = v(-0.32, 0.18, -0.28), .hi = v(0.32, 0.66, 0.28), .cell = 0.020, .chain = bone(0) },
    .{ .name = "head", .f = mHead, .lo = v(-0.20, 0.54, -0.20), .hi = v(0.24, 0.84, 0.20), .cell = 0.018, .chain = bone(1) },
    .{ .name = "arm_r", .f = mArmR, .lo = v(-0.10, 0.24, 0.14), .hi = v(0.56, 0.60, 0.40), .cell = 0.018, .chain = bone(2), .loose = true },
    .{ .name = "arm_l", .f = mArmL, .lo = v(-0.10, 0.14, -0.52), .hi = v(0.22, 0.62, -0.10), .cell = 0.019, .chain = bone(3), .loose = true },
};
const ranged = [_]Part{
    .{ .name = "body", .f = rBody, .lo = v(-0.28, 0.32, -0.26), .hi = v(0.28, 0.76, 0.26), .cell = 0.019, .chain = bone(0) },
    .{ .name = "head", .f = rHead, .lo = v(-0.18, 0.66, -0.18), .hi = v(0.18, 1.10, 0.18), .cell = 0.018, .chain = bone(1) },
    .{ .name = "arm_r", .f = rArmR, .lo = v(-0.08, 0.16, 0.14), .hi = v(0.32, 0.80, 0.42), .cell = 0.018, .chain = bone(2), .loose = true },
    .{ .name = "arm_l", .f = rArmL, .lo = v(-0.10, 0.26, -0.40), .hi = v(0.12, 0.58, -0.14), .cell = 0.019, .chain = bone(3), .loose = true },
};
const w_part = struct {
    fn at(comptime n: []const u8, comptime b: u8) Part {
        return .{ .name = n, .f = sWheel, .lo = v(-0.28, -0.28, -0.10), .hi = v(0.28, 0.28, 0.10), .cell = 0.020, .chain = bone(b), .loose = true };
    }
};
const siege = [_]Part{
    .{ .name = "body", .f = sBody, .lo = v(-0.64, 0.16, -0.40), .hi = v(0.64, 0.68, 0.40), .cell = 0.024, .chain = bone(0) },
    .{ .name = "rail", .f = sRail, .lo = v(-0.26, -0.32, -0.26), .hi = v(0.26, 0.66, 0.26), .cell = 0.022, .chain = bone(1), .loose = true },
    w_part.at("wheel_f", 2),
    w_part.at("wheel_b", 3),
    w_part.at("wheel_f2", 4),
    w_part.at("wheel_b2", 5),
};

fn rockA(p: V) S {
    var d = @min(box(s.rz(s.ry(p, v(0, 0.52, 0), 0.42), v(0, 0, 0), -0.14), v(0, 0, 0), v(0.52, 0.60, 0.44), 0.04), box(s.rz(s.ry(p, v(0.38, 0.28, 0.18), 1.2), v(0, 0, 0), 0.22), v(0, 0, 0), v(0.32, 0.34, 0.28), 0.035));
    d = smax(d, (p.x * 0.5 + p.y * 0.72 - p.z * 0.25) - 0.68, 0.025);
    return m(smax(d, -p.y - 0.05, 0.015), c(.stone));
}
fn rockB(p: V) S {
    const d = @min(box(s.ry(p, v(0, 0.14, 0), 0.4), v(0, 0, 0), v(0.64, 0.16, 0.52), 0.02), box(s.rz(s.ry(p, v(0.32, 0.28, 0.20), 1.2), v(0, 0, 0), 0.40), v(0, 0, 0), v(0.32, 0.10, 0.26), 0.02));
    const r = u(m(smax(d, -p.y - 0.04, 0.015), c(.clay)), m(smin(cap(p, v(-0.18, 0.24, 0.08), v(0.24, 0.38, 0.36), 0.034, 0.030), cap(p, v(0.24, 0.38, 0.36), v(0.72, 0.06, 0.54), 0.030, 0.026), 0.04), c(.soot)));
    return u(r, m(cap(p, v(0.04, 0.22, -0.12), v(-0.48, 0.05, -0.56), 0.028, 0.024), c(.lacquer)));
}
fn lantern(p: V) S {
    const r = u(m(box(p, v(0, 0.06, 0), v(0.20, 0.06, 0.20), 0.012), c(.clay)), m(box(p, v(0, 0.66, 0), v(0.08, 0.62, 0.08), 0.010), c(.soot)));
    return u(r, m(@min(box(p, v(0, 0.84, 0), v(0.088, 0.36, 0.018), 0.004), box(p, v(0, 0.84, 0), v(0.018, 0.36, 0.088), 0.004)), c(.lamp)));
}
fn pedestal(p: V) S {
    const d = @min(cyl(p, v(0, -0.15, 0), 1.46, 1.38, 0.16, 0.020), cyl(p, v(0, -0.26, 0), 1.60, 1.54, 0.08, 0.016));
    return u(u(m(d, c(.clay)), m(s.torus(p, v(0, 0.00, 0), 1.24, 0.014), c(.lamp))), m(s.torus(p, v(0, -0.17, 0), 1.52, 0.012), c(.lacquer)));
}
fn shard(p: V) S {
    const pts = [_][2]f32{ .{ -0.48, -0.32 }, .{ 0.22, -0.50 }, .{ 0.56, 0.06 }, .{ 0.12, 0.48 }, .{ -0.44, 0.28 } };
    return m(@max(@abs(p.y) - 0.040, s.poly(p.x, p.z, &pts)) * 0.9, c(.tint));
}
fn rubble(p: V) S {
    return m(smax(box(s.ry(p, v(0, 0, 0), 0.5), v(0, 0, 0), v(0.42, 0.32, 0.38), 0.03), (p.x * 0.6 + p.y * 0.7 - p.z * 0.3) - 0.28, 0.02), c(.stone));
}
fn reed(p: V) S {
    var r = m(box(p, v(0.0, 0.035, 0.0), v(0.44, 0.035, 0.09), 0.008), c(.lacquer));
    var g: f32 = 9;
    for ([_][4]f32{ .{ -0.26, 0.03, 0.42, 0.13 }, .{ 0.02, -0.04, 0.48, 0.14 }, .{ 0.28, 0.02, 0.34, 0.12 } }) |k| {
        g = @min(g, box(p, v(k[0], k[2] + 0.04, k[1]), v(k[3], k[2], 0.014), 0.005));
        r = u(r, m(box(p, v(k[0] - k[3], k[2] + 0.04, k[1]), v(0.012, k[2] + 0.01, 0.018), 0.004), c(.lacquer)));
    }
    return u(r, m(g, if (p.y > 0.60) c(.reed) else c(.leaf_hi)));
}
fn saggar(p: V) S {
    const r = u(m(box(p, v(0, 0.28, 0), v(0.42, 0.30, 0.38), 0.02), c(.clay)), m(box(s.ry(p, v(0.04, 0.76, -0.04), 0.24), v(0, 0, 0), v(0.32, 0.20, 0.30), 0.018), c(.soot)));
    return u(r, m(cyl(s.rz(p, v(0.62, 0.22, 0.30), 1.35), v(0, 0, 0), 0.22, 0.22, 0.16, 0.015), c(.wood)));
}
fn jar(p: V) S {
    const q = s.rz(p, v(0, 0.44, 0), -0.36);
    var d = smax(cyl(q, v(0, 0.18, 0), 0.72, 0.70, 0.66, 0.03), -cyl(q, v(0, 0.32, 0), 0.56, 0.56, 0.66, 0.015), 0.015);
    d = smax(d, -(sph(q, v(0.62, 0.58, 0.24), 0.50) + s.noise(p, 3) * 0.16), 0.015);
    return u(m(smax(d * 0.85, -p.y - 0.05, 0.015), c(.clay)), m(cap(p, v(0.10, 0.38, 0.0), v(0.84, 0.06, 0.34), 0.042, 0.036), c(.soot)));
}
fn mouth(p: V) S {
    const d = smax(box(p, v(0, 0.68, 0), v(0.54, 0.72, 0.90), 0.025), -box(p, v(0.30, 0.54, 0), v(0.46, 0.44, 0.56), 0.015), 0.015);
    var r = u(m(smax(d, -p.y - 0.04, 0.015), if (p.x > 0.15) c(.soot) else c(.clay)), m(box(p, v(-0.08, 0.78, 0), v(0.04, 0.03, 0.46), 0.008), c(.lamp)));
    for ([_]f32{ -0.45, -0.15, 0.15, 0.45 }) |z| r = u(r, m(cap(p, v(0.15, 1.30, z), v(0.32, 1.65, z), 0.014, 0.012), c(.hemp)));
    r = u(r, m(cap(p, v(0.24, 1.48, -0.52), v(0.24, 1.48, 0.52), 0.012, 0.012), c(.hemp)));
    r = u(r, m(smin(cap(p, v(0.06, 0.42, -0.26), v(0.48, 0.22, -0.34), 0.042, 0.038), cap(p, v(0.48, 0.22, -0.34), v(0.82, 0.04, -0.46), 0.038, 0.034), 0.04), c(.soot)));
    return u(r, m(cap(p, v(0.08, 0.36, 0.24), v(0.70, 0.05, 0.42), 0.038, 0.034), c(.lacquer)));
}
fn flue(p: V) S {
    var d = smax(box(p, v(0, 0.96, 0), v(0.36, 1.02, 0.34), 0.02), -box(p, v(0, 1.52, 0), v(0.20, 0.78, 0.18), 0.015), 0.015);
    d = smax(d, p.y - 1.82 - 0.40 * p.x, 0.015);
    const r = u(m(smax(d, -p.y - 0.06, 0.015), c(.clay)), m(cap(p, v(0.16, 1.72, -0.14), v(0.26, 2.24, -0.18), 0.016, 0.013), c(.hemp)));
    return u(r, m(cap(p, v(-0.14, 1.56, 0.12), v(-0.08, 2.02, 0.18), 0.015, 0.012), c(.hemp)));
}
fn merchant(p: V) S {
    var r = u(m(box(p, v(0.26, 0.44, 0), v(0.24, 0.05, 0.68), 0.015), c(.clay)), m(s.minBoxes(p, &.{ .{ 0.26, 0.20, -0.50, 0.16, 0.20, 0.08, 0.015 }, .{ 0.26, 0.20, 0.48, 0.16, 0.20, 0.08, 0.015 } }), c(.soot)));
    r = u(u(r, m(box(s.rz(p, v(0.30, 0.70, -0.22), -0.22), v(0, 0, 0), v(0.025, 0.20, 0.28), 0.008), c(.porcelain))), m(box(p, v(0.24, 0.92, 0.54), v(0.035, 0.48, 0.035), 0.008), c(.soot)));
    r = u(u(r, m(box(p, v(0.34, 1.34, 0.48), v(0.12, 0.028, 0.032), 0.008), c(.lamp))), m(box(p, v(-0.40, 0.42, 0), v(0.24, 0.40, 0.28), 0.04), c(.silk_pale)));
    return u(u(r, m(box(p, v(-0.36, 0.96, 0), v(0.15, 0.15, 0.15), 0.04), c(.lacquer))), m(box(p, v(-0.21, 0.97, 0), v(0.025, 0.025, 0.10), 0.006), c(.lamp)));
}

const g1 = H.singles(&.{
    .{ .name = "rock", .f = rockA, .lo = .{ -0.74, -0.06, -0.64 }, .hi = .{ 0.84, 1.32, 0.66 }, .cell = 0.044 },
    .{ .name = "debris", .f = rockB, .lo = .{ -0.80, -0.06, -0.74 }, .hi = .{ 0.88, 0.58, 0.74 }, .cell = 0.036 },
    .{ .name = "bollard", .f = lantern, .lo = .{ -0.26, -0.04, -0.26 }, .hi = .{ 0.26, 1.38, 0.26 }, .cell = 0.022 },
    .{ .name = "pedestal", .f = pedestal, .lo = .{ -1.7, -0.38, -1.7 }, .hi = .{ 1.7, 0.06, 1.7 }, .cell = 0.032 },
    .{ .name = "shard", .f = shard, .lo = .{ -0.6, -0.08, -0.60 }, .hi = .{ 0.65, 0.08, 0.60 }, .cell = 0.042 },
    .{ .name = "rubble", .f = rubble, .lo = .{ -0.52, -0.44, -0.48 }, .hi = .{ 0.52, 0.44, 0.48 }, .cell = 0.065 },
});
const g2 = H.singles(&.{
    .{ .name = "baffle", .f = reed, .lo = .{ -0.52, -0.04, -0.22 }, .hi = .{ 0.52, 1.15, 0.22 }, .cell = 0.028 },
    .{ .name = "crates", .f = saggar, .lo = .{ -0.62, -0.06, -0.56 }, .hi = .{ 0.95, 1.10, 0.62 }, .cell = 0.042 },
    .{ .name = "casing", .f = jar, .lo = .{ -1.05, -0.08, -0.95 }, .hi = .{ 1.15, 1.35, 0.95 }, .cell = 0.048 },
    .{ .name = "bulkhead", .f = mouth, .lo = .{ -0.65, -0.06, -1.00 }, .hi = .{ 0.95, 1.78, 1.00 }, .cell = 0.042 },
    .{ .name = "flue", .f = flue, .lo = .{ -0.56, -0.10, -0.54 }, .hi = .{ 0.56, 2.38, 0.54 }, .cell = 0.044 },
    .{ .name = "merchant", .f = merchant, .lo = .{ -0.80, -0.05, -0.80 }, .hi = .{ 0.64, 1.55, 0.80 }, .cell = 0.038 },
});
pub const all = [_][]const Part{ &melee, &ranged, &siege, &tower, &core, &barracks, &flora.pine_a, &flora.pine_b } ++ g1 ++ [_][]const Part{&flora.bush_} ++ g2;
