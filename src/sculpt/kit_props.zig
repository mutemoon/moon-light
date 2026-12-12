const s = @import("sdf.zig");
const H = @import("anatomy.zig");
const V = s.V;
const S = s.S;
const v = s.v;
const m = s.m;
const u = s.u;
const su = s.su;
const smax = s.smax;
const c = H.c;
const ground = H.ground;

fn banner(p: V) S {
    var r = u(m(s.cyl(p, v(0, 1.12, 0), 0.042, 0.036, 1.12, 0.01), c(.lacquer)), m(s.cyl(p, v(0, 0.06, 0), 0.14, 0.07, 0.06, 0.02), c(.gold)));
    r = u(r, m(@min(@min(s.cap(p, v(0, 2.15, 0), v(0, 2.48, 0), 0.065, 0.012), s.box(p, v(0, 1.98, 0), v(0.045, 0.045, 0.28), 0.02)), s.torus(s.rx(p, v(0, 2.12, 0), 1.57), v(0, 0, 0), 0.09, 0.025)), c(.gold)));
    r = u(r, m(s.sph(p, v(0, 2.12, 0), 0.055), c(.lamp)));
    return ground(u(r, m(s.box(p, v(-0.05 - (1.95 - p.y) * 0.10 + 0.035 * @sin((1.95 - p.y) * 5.0), 1.25, 0), v(0.025, 0.70, 0.22 * (0.45 + 0.55 * s.clamp((p.y - 0.55) / 1.40, 0, 1))), 0.015), c(.silk_team))), p);
}

fn barrel(p: V) S {
    const bulge = 0.34 + 0.09 * @sin(s.clamp(p.y / 0.92, 0, 1) * 3.14159);
    const side = H.rxz(p) - bulge;
    const cap_y = @abs(p.y - 0.46) - 0.46;
    var r = m(@min(@max(side, cap_y), 0) + @sqrt(@max(side, 0) * @max(side, 0) + @max(cap_y, 0) * @max(cap_y, 0)) - 0.025, c(.wood));
    r = u(r, m(@min(@min(s.torus(p, v(0, 0.20, 0), 0.39, 0.032), s.torus(p, v(0, 0.72, 0), 0.39, 0.032)), s.torus(p, v(0, 0.90, 0), 0.33, 0.028)), c(.lacquer)));
    r = u(u(r, m(s.cap(p, v(0, 0.88, 0), v(0.06, 1.06, 0.02), 0.022, 0.014), c(.soot))), m(s.sph(p, v(0.06, 1.07, 0.02), 0.042), c(.lamp)));
    return ground(r, p);
}

fn turret(p: V) S {
    const mz = s.mirrorZ(p);
    var r = su(m(@min(s.cap(p, v(0, 0.34, 0), v(0.32, 0.03, 0), 0.075, 0.055), s.cap(mz, v(0, 0.34, 0), v(-0.24, 0.03, 0.28), 0.075, 0.055)), c(.lacquer)), m(s.cyl(p, v(0, 0.48, 0), 0.14, 0.17, 0.22, 0.02), c(.stone)), 0.03);
    r = u(u(r, m(s.ell(p, v(0, 0.74, 0), v(0.30, 0.22, 0.26)), c(.stone))), m(s.box(p, v(-0.04, 0.92, 0), v(0.16, 0.04, 0.12), 0.02), c(.gold)));
    r = u(u(r, m(s.cap(mz, v(0.18, 0.72, 0.10), v(0.56, 0.72, 0.10), 0.058, 0.048), c(.lacquer))), m(s.sph(p, v(0.24, 0.78, 0), 0.085), c(.team_glow)));
    return ground(r, p);
}

fn apexTurret(p: V) S {
    const mz = s.mirrorZ(p);
    var r = u(m(s.minCaps(mz, &.{ .{ 0, 0.46, 0, 0.46, 0.04, 0.32, 0.10, 0.07 }, .{ 0, 0.46, 0, -0.40, 0.04, 0.36, 0.10, 0.07 } }), c(.lacquer)), m(s.cyl(p, v(0, 0.62, 0), 0.24, 0.28, 0.32, 0.02), c(.stone)));
    r = u(u(r, m(s.ell(p, v(0, 1.08, 0), v(0.46, 0.34, 0.40)), c(.stone))), m(@min(s.box(mz, v(-0.08, 1.12, 0.34), v(0.28, 0.18, 0.10), 0.04), s.box(p, v(-0.06, 1.38, 0), v(0.30, 0.08, 0.22), 0.03)), c(.gold)));
    r = u(r, m(s.minCaps(mz, &.{ .{ 0.28, 1.06, 0.15, 0.86, 1.06, 0.15, 0.095, 0.078 }, .{ 0.05, 1.24, 0.28, 0.42, 1.28, 0.28, 0.06, 0.05 } }), c(.lacquer)));
    return ground(u(r, m(s.sph(p, v(0.40, 1.10, 0), 0.13), c(.team_glow))), p);
}

fn jackBox(p: V) S {
    const mz = s.mirrorZ(p);
    var r = u(m(s.box(p, v(0, 0.22, 0), v(0.24, 0.22, 0.24), 0.03), c(.lacquer)), m(s.box(p, v(0, 0.42, 0), v(0.26, 0.035, 0.26), 0.015), c(.gold)));
    r = u(u(r, m(s.cyl(p, v(0, 0.58, 0), 0.075, 0.075, 0.14, 0.01), c(.gold))), m(s.sph(p, v(0, 0.80, 0), 0.14), c(.porcelain)));
    r = u(u(r, m(s.cap(mz, v(0, 0.90, 0.03), v(-0.08, 1.10, 0.22), 0.06, 0.022), c(.silk_team))), m(s.sph(mz, v(-0.08, 1.11, 0.23), 0.035), c(.gold)));
    return ground(u(r, m(s.sph(mz, v(0.11, 0.82, 0.055), 0.025), c(.lamp))), p);
}

fn shark(p: V) S {
    const mz = s.mirrorZ(p);
    const upper = s.cap(s.rz(p, v(0.22, 1.15, 0), -0.45), v(0, 0, 0), v(0.65, 0.75, 0), 0.60, 0.22);
    const lower = s.cap(s.rz(p, v(-0.22, 1.10, 0), 0.42), v(0, 0, 0), v(-0.52, 0.65, 0), 0.52, 0.20);
    var r = su(m(s.cap(p, v(0, -0.35, 0), v(0, 1.10, 0), 0.85, 0.72), c(.stone)), m(@min(upper, lower), c(.silk_team)), 0.08);
    r = u(r, m(s.box(mz, v(0, 0.62, 0.86), v(0.28, 0.14, 0.42), 0.04), c(.stone)));
    return u(r, m(s.minSphs(mz, &.{ .{ 0.32, 1.48, 0.24, 0.08 }, .{ -0.24, 1.42, 0.22, 0.08 } }), c(.porcelain)));
}

fn sharkFin(p: V) S {
    const d = s.box(s.rz(p, v(-0.08, 0.45, 0), -0.24), v(0, 0, 0), v(0.34 * (1.0 - s.clamp(p.y / 1.0, 0, 0.8)), 0.48, 0.055), 0.025);
    return m(smax(d, -p.y - 0.02, 0.01), c(.team_glow));
}

fn trident(p: V) S {
    const mz = s.mirrorZ(p);
    const r = u(m(s.cyl(p, v(0, 0.90, 0), 0.036, 0.032, 0.90, 0.01), c(.lacquer)), m(s.box(p, v(0, 1.78, 0), v(0.05, 0.045, 0.26), 0.02), c(.gold)));
    return ground(u(r, m(@min(s.cap(p, v(0, 1.78, 0), v(0, 2.34, 0), 0.045, 0.012), s.cap(mz, v(0, 1.78, 0.22), v(0, 2.18, 0.22), 0.036, 0.010)), c(.team_glow))), p);
}

fn scythe(p: V) S {
    const mz = s.mirrorZ(p);
    var r = u(m(s.minCaps(p, &.{ .{ -0.08, 0.0, 0, 0.06, 1.15, 0, 0.052, 0.045 }, .{ 0.06, 1.15, 0, -0.04, 2.25, 0, 0.048, 0.062 } }), c(.lacquer)), m(s.box(s.rz(p, v(0.0, 2.08, 0), 0.22), v(0, 0, 0), v(0.22, 0.14, 0.11), 0.04), c(.gold)));
    const arc = s.minCaps(p, &.{ .{ -0.02, 2.12, 0, 0.62, 2.28, 0, 0.14, 0.09 }, .{ 0.62, 2.28, 0, 1.16, 1.94, 0, 0.10, 0.05 }, .{ 1.16, 1.94, 0, 1.36, 1.38, 0, 0.055, 0.012 } });
    r = u(u(r, m(smax(arc, -s.cyl(p, v(0.55, 1.62, 0), 0.44, 0.44, 0.30, 0.02), 0.04), c(.silk_team))), m(s.cap(p, v(0.06, 2.24, 0), v(1.06, 2.10, 0), 0.042, 0.025), c(.lacquer)));
    return ground(u(u(r, m(s.sph(mz, v(0.02, 2.08, 0.095), 0.065), c(.team_glow))), m(s.sph(mz, v(0.02, 2.08, 0.135), 0.030), c(.lamp))), p);
}

fn critter(p: V) S {
    const mz = s.mirrorZ(p);
    var r = su(m(s.ell(p, v(-0.02, 0.24, 0), v(0.24, 0.18, 0.16)), c(.silk_team)), m(s.sph(p, v(0.20, 0.42, 0), 0.145), c(.silk_team)), 0.04);
    r = u(u(r, m(s.cap(mz, v(0.16, 0.54, 0.08), v(0.13, 0.69, 0.12), 0.042, 0.012), c(.silk_team))), m(s.sph(mz, v(0.29, 0.44, 0.07), 0.035), c(.lamp)));
    r = su(u(r, m(s.sph(p, v(0.35, 0.40, 0), 0.032), c(.porcelain))), m(s.minCaps(p, &.{ .{ -0.22, 0.26, 0, -0.40, 0.56, 0, 0.095, 0.14 }, .{ -0.40, 0.56, 0, -0.26, 0.84, 0, 0.14, 0.085 } }), c(.silk_team)), 0.04);
    return ground(u(r, m(s.sph(mz, v(0.10, 0.06, 0.11), 0.065), c(.porcelain))), p);
}

fn hourglass(p: V) S {
    var r = m(@min(s.cyl(p, v(0, 0.08, 0), 0.26, 0.28, 0.06, 0.02), s.cyl(p, v(0, 1.12, 0), 0.28, 0.26, 0.06, 0.02)), c(.gold));
    for ([_]f32{ 0, 2.094, 4.189 }) |ang| r = u(r, m(s.cap(p, v(@cos(ang) * 0.23, 0.08, @sin(ang) * 0.23), v(@cos(ang) * 0.23, 1.12, @sin(ang) * 0.23), 0.028, 0.028), c(.lacquer)));
    r = u(r, m(@min(s.cyl(p, v(0, 0.36, 0), 0.20, 0.055, 0.24, 0.015), s.cyl(p, v(0, 0.84, 0), 0.055, 0.20, 0.24, 0.015)), c(.team_glow)));
    return ground(u(r, m(s.sph(p, v(0, 0.60, 0), 0.07), c(.lamp))), p);
}

fn spearProp(p: V) S {
    const r = u(m(@min(s.cap(p, v(-0.10, 0, 0), v(1.42, 0, 0), 0.036, 0.022), s.sph(p, v(0.42, 0, 0), 0.065)), c(.lacquer)), m(s.minCaps(p, &.{ .{ 0.16, 0, 0, 0.50, 0.11, 0, 0.024, 0.012 }, .{ 0.16, 0, 0, 0.50, -0.11, 0, 0.024, 0.012 }, .{ 0.20, 0, 0, 0.52, 0, 0.11, 0.022, 0.011 }, .{ 0.20, 0, 0, 0.52, 0, -0.11, 0.022, 0.011 } }), c(.team_glow)));
    return u(r, m(s.minCaps(p, &.{ .{ 1.12, 0, 0, 1.44, 0.10, 0, 0.030, 0.012 }, .{ 1.12, 0, 0, 1.44, -0.10, 0, 0.030, 0.012 } }), c(.lamp)));
}

fn greatswordProp(p: V) S {
    const t = s.clamp(p.y / 3.10, 0, 1);
    const r = m(@min(@min(s.box(p, v(0, 1.58, 0), v(0.06 + 0.30 * @sqrt(t), 1.56, 0.05 + 0.08 * t), 0.02), s.cap(p, v(0, 0.02, 0), v(0, 0.48, 0), 0.03, 0.14)), @min(@min(s.cyl(p, v(0, 3.64, 0), 0.065, 0.055, 0.42, 0.015), s.box(p, v(0, 3.18, 0), v(0.72, 0.10, 0.14), 0.025)), s.minCaps(p, &.{ .{ 0.46, 3.16, 0, 0.86, 3.50, 0, 0.085, 0.035 }, .{ -0.46, 3.16, 0, -0.86, 3.50, 0, 0.085, 0.035 } }))), c(.team_glow));
    return u(r, m(@min(s.cap(p, v(0, 0.25, 0), v(0, 3.12, 0), 0.085, 0.085), s.minSphs(p, &.{ .{ 0, 4.08, 0, 0.13 }, .{ 0, 3.18, 0, 0.16 } })), c(.lamp)));
}

fn axeProp(p: V) S {
    const r = m(@min(@min(s.cap(p, v(0, -0.58, 0), v(0, 0.62, 0), 0.036, 0.032), s.box(p, v(0.06, 0.36, 0), v(0.10, 0.14, 0.055), 0.02)), s.cap(p, v(-0.04, 0.36, 0), v(-0.22, 0.38, 0), 0.035, 0.012)), c(.lacquer));
    return u(r, m(@min(s.box(p, v(0.24, 0.36, 0), v(0.16, 0.20, 0.026), 0.018), s.minCaps(p, &.{ .{ 0.32, 0.36, 0, 0.46, 0.58, 0, 0.045, 0.014 }, .{ 0.32, 0.36, 0, 0.44, 0.12, 0, 0.045, 0.014 } })), c(.team_glow)));
}

fn spectralRiderProp(p: V) S {
    const r = m(@min(s.minCaps(p, &.{ .{ -0.62, 1.04, 0, 0.46, 1.16, 0, 0.24, 0.22 }, .{ 0.36, 1.00, 0.16, 0.68, 0.28, 0.16, 0.075, 0.045 }, .{ 0.36, 1.00, -0.16, 0.72, 0.38, -0.16, 0.075, 0.045 }, .{ -0.56, 0.96, 0.16, -0.84, 0.22, 0.16, 0.08, 0.045 }, .{ -0.56, 0.96, -0.16, -0.78, 0.32, -0.16, 0.08, 0.045 }, .{ 0.18, 1.24, 0, 0.28, 1.88, 0, 0.20, 0.17 } }), s.sph(p, v(0.32, 2.04, 0), 0.14)), c(.team_glow));
    return u(r, m(s.minCaps(p, &.{ .{ 0.32, 2.10, 0.10, 0.18, 2.32, 0.22, 0.032, 0.012 }, .{ 0.32, 2.10, -0.10, 0.18, 2.32, -0.22, 0.032, 0.012 }, .{ -0.10, 1.52, -0.24, 1.36, 1.58, -0.24, 0.04, 0.014 }, .{ 0.08, 1.76, 0, -0.88, 1.48, 0, 0.16, 0.06 } }), c(.lamp)));
}

fn tentacleProp(p: V) S {
    return u(m(s.minCaps(p, &.{ .{ 0, 0.0, 0, -0.18, 0.72, 0, 0.24, 0.18 }, .{ -0.18, 0.72, 0, 0.24, 1.55, 0, 0.18, 0.13 }, .{ 0.24, 1.55, 0, -0.08, 2.28, 0, 0.13, 0.075 }, .{ -0.08, 2.28, 0, 0.22, 2.52, 0.06, 0.075, 0.035 } }), c(.team_glow)), m(s.minSphs(p, &.{ .{ 0.08, 0.55, 0, 0.07 }, .{ 0.22, 1.12, 0, 0.065 }, .{ 0.34, 1.58, 0, 0.055 }, .{ 0.10, 2.02, 0, 0.045 } }), c(.lamp)));
}

fn forgeRamProp(p: V) S {
    const mz = s.mirrorZ(p);
    var r = su(m(s.ell(p, v(-0.08, 0.42, 0), v(0.46, 0.28, 0.30)), c(.lacquer)), m(s.ell(p, v(0.28, 0.48, 0), v(0.28, 0.22, 0.22)), c(.stone)), 0.04);
    r = u(u(r, m(s.box(p, v(0.08, 0.72, 0), v(0.26, 0.08, 0.09), 0.03), c(.gold))), m(s.minCaps(mz, &.{ .{ 0.14, 0.62, 0.16, -0.18, 0.86, 0.42, 0.10, 0.065 }, .{ -0.18, 0.86, 0.42, 0.10, 0.94, 0.56, 0.065, 0.030 } }), c(.lamp)));
    return ground(u(u(r, m(s.sph(mz, v(0.38, 0.52, 0.14), 0.055), c(.team_glow))), m(s.sph(p, v(0.48, 0.42, 0), 0.11), c(.lamp))), p);
}

fn gauntletProp(p: V) S {
    const mz = s.mirrorZ(p);
    var r = u(u(m(s.box(p, v(-0.14, 0.22, 0), v(0.24, 0.16, 0.18), 0.05), c(.lacquer)), m(s.box(p, v(0.14, 0.24, 0), v(0.22, 0.19, 0.23), 0.06), c(.gold))), m(s.box(p, v(0.34, 0.24, 0), v(0.08, 0.17, 0.21), 0.04), c(.stone)));
    r = u(u(r, m(s.cap(p, v(0.06, 0.22, 0.22), v(0.24, 0.30, 0.32), 0.075, 0.055), c(.gold))), m(s.sph(mz, v(0.36, 0.24, 0.12), 0.048), c(.team_glow)));
    return ground(u(r, m(s.cap(p, v(-0.22, 0.38, 0), v(0.04, 0.40, 0), 0.045, 0.045), c(.lamp))), p);
}

fn mushroomProp(p: V) S {
    const r = u(m(s.cap(p, v(0, 0.02, 0), v(0.03, 0.44, 0), 0.13, 0.095), c(.porcelain)), m(smax(s.ell(p, v(0, 0.46, 0), v(0.42, 0.26, 0.42)), 0.36 - p.y, 0.02), c(.silk_team)));
    return ground(u(r, m(s.minSphs(p, &.{ .{ 0.18, 0.62, 0.16, 0.075 }, .{ -0.22, 0.58, 0.14, 0.070 }, .{ 0.04, 0.68, -0.20, 0.075 }, .{ -0.14, 0.55, -0.22, 0.060 }, .{ 0.24, 0.54, -0.10, 0.060 } }), c(.lamp))), p);
}

fn roosterHeadProp(p: V) S {
    const mz = s.mirrorZ(p);
    var r = m(s.smin(s.sph(p, v(0, 0.32, 0), 0.22), s.cap(p, v(0, 0.06, 0), v(0, 0.28, 0), 0.18, 0.14), 0.05), c(.porcelain));
    r = u(r, m(@min(s.minSphs(p, &.{ .{ -0.08, 0.56, 0, 0.09 }, .{ 0.04, 0.60, 0, 0.10 }, .{ 0.16, 0.54, 0, 0.08 } }), s.cap(mz, v(0.16, 0.18, 0.06), v(0.18, 0.06, 0.07), 0.06, 0.045)), c(.silk_team)));
    r = u(r, m(s.minCaps(p, &.{ .{ 0.18, 0.34, 0, 0.40, 0.38, 0, 0.075, 0.022 }, .{ 0.18, 0.28, 0, 0.36, 0.20, 0, 0.065, 0.020 } }), c(.gold)));
    return ground(u(r, m(s.sph(mz, v(0.12, 0.38, 0.15), 0.045), c(.lacquer))), p);
}

pub const all = H.singles(&.{
    .{ .name = "banner", .f = banner, .lo = .{ -0.55, -0.05, -0.45 }, .hi = .{ 0.35, 2.58, 0.45 }, .cell = 0.044 },
    .{ .name = "barrel", .f = barrel, .lo = .{ -0.52, -0.05, -0.52 }, .hi = .{ 0.52, 1.20, 0.52 }, .cell = 0.042 },
    .{ .name = "turret", .f = turret, .lo = .{ -0.45, -0.05, -0.45 }, .hi = .{ 0.68, 1.10, 0.45 }, .cell = 0.044 },
    .{ .name = "apex_turret", .f = apexTurret, .lo = .{ -0.60, -0.05, -0.60 }, .hi = .{ 0.98, 1.56, 0.60 }, .cell = 0.050 },
    .{ .name = "jack_box", .f = jackBox, .lo = .{ -0.36, -0.05, -0.36 }, .hi = .{ 0.36, 1.22, 0.36 }, .cell = 0.044 },
    .{ .name = "shark", .f = shark, .lo = .{ -1.10, -0.45, -1.35 }, .hi = .{ 1.10, 2.25, 1.35 }, .cell = 0.056 },
    .{ .name = "shark_fin", .f = sharkFin, .lo = .{ -0.55, -0.05, -0.14 }, .hi = .{ 0.45, 1.05, 0.14 }, .cell = 0.042 },
    .{ .name = "trident", .f = trident, .lo = .{ -0.14, -0.05, -0.34 }, .hi = .{ 0.14, 2.42, 0.34 }, .cell = 0.042 },
    .{ .name = "scythe", .f = scythe, .lo = .{ -0.35, -0.05, -0.25 }, .hi = .{ 1.48, 2.48, 0.25 }, .cell = 0.046 },
    .{ .name = "critter", .f = critter, .lo = .{ -0.62, -0.05, -0.26 }, .hi = .{ 0.42, 1.02, 0.26 }, .cell = 0.040 },
    .{ .name = "hourglass", .f = hourglass, .lo = .{ -0.34, -0.05, -0.34 }, .hi = .{ 0.34, 1.24, 0.34 }, .cell = 0.040 },
    .{ .name = "spear", .f = spearProp, .lo = .{ -0.18, -0.22, -0.22 }, .hi = .{ 1.52, 0.22, 0.22 }, .cell = 0.036 },
    .{ .name = "greatsword", .f = greatswordProp, .lo = .{ -0.92, -0.06, -0.24 }, .hi = .{ 0.92, 4.24, 0.24 }, .cell = 0.048 },
    .{ .name = "axe", .f = axeProp, .lo = .{ -0.28, -0.62, -0.14 }, .hi = .{ 0.54, 0.68, 0.14 }, .cell = 0.036 },
    .{ .name = "spectral_rider", .f = spectralRiderProp, .lo = .{ -0.98, 0.0, -0.45 }, .hi = .{ 1.42, 2.38, 0.45 }, .cell = 0.054 },
    .{ .name = "tentacle", .f = tentacleProp, .lo = .{ -0.46, -0.05, -0.34 }, .hi = .{ 0.56, 2.66, 0.34 }, .cell = 0.044 },
    .{ .name = "gauntlet", .f = gauntletProp, .lo = .{ -0.44, -0.05, -0.38 }, .hi = .{ 0.46, 0.50, 0.38 }, .cell = 0.036 },
    .{ .name = "forge_ram", .f = forgeRamProp, .lo = .{ -0.58, -0.05, -0.64 }, .hi = .{ 0.64, 1.04, 0.64 }, .cell = 0.044 },
    .{ .name = "mushroom", .f = mushroomProp, .lo = .{ -0.48, -0.05, -0.48 }, .hi = .{ 0.48, 0.78, 0.48 }, .cell = 0.034 },
    .{ .name = "rooster_head", .f = roosterHeadProp, .lo = .{ -0.30, -0.05, -0.28 }, .hi = .{ 0.46, 0.74, 0.28 }, .cell = 0.032 },
});
