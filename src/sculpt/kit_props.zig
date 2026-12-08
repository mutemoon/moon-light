//! Sculpted 3D ability props: banner standard, powder keg barrel, hextech turret, and Apex siege turret.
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
const smax = s.smax;
fn c(x: style.Mat) u8 {
    return @intFromEnum(x);
}

/// Tall spear-standard: dark metal shaft, golden crossguard & crown finial, draped team pennant.
fn banner(p: V) S {
    var r = m(s.cyl(p, v(0, 1.12, 0), 0.042, 0.036, 1.12, 0.01), c(.lacquer));
    r = u(r, m(s.cyl(p, v(0, 0.06, 0), 0.14, 0.07, 0.06, 0.02), c(.gold)));
    const spear = s.cap(p, v(0, 2.15, 0), v(0, 2.48, 0), 0.065, 0.012);
    const guard = s.box(p, v(0, 1.98, 0), v(0.045, 0.045, 0.28), 0.02);
    const ring = s.torus(s.rx(p, v(0, 2.12, 0), 1.57), v(0, 0, 0), 0.09, 0.025);
    r = u(r, m(@min(@min(spear, guard), ring), c(.gold)));
    r = u(r, m(s.sph(p, v(0, 2.12, 0), 0.055), c(.lamp)));
    const cloth_x = -0.05 - (1.95 - p.y) * 0.10 + 0.035 * @sin((1.95 - p.y) * 5.0);
    const w_cloth = 0.22 * (0.45 + 0.55 * s.clamp((p.y - 0.55) / 1.40, 0, 1));
    const cloth_box = s.box(p, v(cloth_x, 1.25, 0), v(0.025, 0.70, w_cloth), 0.015);
    r = u(r, m(cloth_box, c(.silk_team)));
    return m(smax(r.d, -p.y - 0.02, 0.01), r.m);
}

/// Wooden powder keg with iron hoops and top lit fuse wick.
fn barrel(p: V) S {
    const r2 = @sqrt(p.x * p.x + p.z * p.z);
    const bulge = 0.34 + 0.09 * @sin(s.clamp(p.y / 0.92, 0, 1) * 3.14159);
    const side = r2 - bulge;
    const cap_y = @abs(p.y - 0.46) - 0.46;
    const keg = @min(@max(side, cap_y), 0) + @sqrt(@max(side, 0) * @max(side, 0) + @max(cap_y, 0) * @max(cap_y, 0)) - 0.025;
    var r = m(keg, c(.wood));
    const band1 = s.torus(p, v(0, 0.20, 0), 0.39, 0.032);
    const band2 = s.torus(p, v(0, 0.72, 0), 0.39, 0.032);
    const rim = s.torus(p, v(0, 0.90, 0), 0.33, 0.028);
    r = u(r, m(@min(@min(band1, band2), rim), c(.lacquer)));
    const fuse = s.cap(p, v(0, 0.88, 0), v(0.06, 1.06, 0.02), 0.022, 0.014);
    r = u(r, m(fuse, c(.soot)));
    r = u(r, m(s.sph(p, v(0.06, 1.07, 0.02), 0.042), c(.lamp)));
    return m(smax(r.d, -p.y - 0.02, 0.01), r.m);
}

/// Compact hextech tripod turret with twin forward (+x) cannon barrels and glowing core.
fn turret(p: V) S {
    const mz = s.mirrorZ(p);
    const leg_f = s.cap(p, v(0, 0.34, 0), v(0.32, 0.03, 0), 0.075, 0.055);
    const leg_b = s.cap(mz, v(0, 0.34, 0), v(-0.24, 0.03, 0.28), 0.075, 0.055);
    var r = m(@min(leg_f, leg_b), c(.lacquer));
    const stem = s.cyl(p, v(0, 0.48, 0), 0.14, 0.17, 0.22, 0.02);
    const dome = s.ell(p, v(0, 0.74, 0), v(0.30, 0.22, 0.26));
    r = su(r, m(stem, c(.stone)), 0.03);
    r = u(r, m(dome, c(.stone)));
    const crest = s.box(p, v(-0.04, 0.92, 0), v(0.16, 0.04, 0.12), 0.02);
    r = u(r, m(crest, c(.gold)));
    const barrel_d = s.cap(mz, v(0.18, 0.72, 0.10), v(0.56, 0.72, 0.10), 0.058, 0.048);
    r = u(r, m(barrel_d, c(.lacquer)));
    r = u(r, m(s.sph(p, v(0.24, 0.78, 0), 0.085), c(.team_glow)));
    return m(smax(r.d, -p.y - 0.02, 0.01), r.m);
}

/// Heavy armored Apex siege turret with quad-brace base, twin heavy cannons, and wing vents.
fn apexTurret(p: V) S {
    const mz = s.mirrorZ(p);
    const leg_a = s.cap(mz, v(0, 0.46, 0), v(0.46, 0.04, 0.32), 0.10, 0.07);
    const leg_b = s.cap(mz, v(0, 0.46, 0), v(-0.40, 0.04, 0.36), 0.10, 0.07);
    var r = m(@min(leg_a, leg_b), c(.lacquer));
    r = u(r, m(s.cyl(p, v(0, 0.62, 0), 0.24, 0.28, 0.32, 0.02), c(.stone)));
    r = u(r, m(s.ell(p, v(0, 1.08, 0), v(0.46, 0.34, 0.40)), c(.stone)));
    const armor_wing = s.box(mz, v(-0.08, 1.12, 0.34), v(0.28, 0.18, 0.10), 0.04);
    const top_plate = s.box(p, v(-0.06, 1.38, 0), v(0.30, 0.08, 0.22), 0.03);
    r = u(r, m(@min(armor_wing, top_plate), c(.gold)));
    const main_gun = s.cap(mz, v(0.28, 1.06, 0.15), v(0.86, 1.06, 0.15), 0.095, 0.078);
    const side_pod = s.cap(mz, v(0.05, 1.24, 0.28), v(0.42, 1.28, 0.28), 0.06, 0.05);
    r = u(r, m(@min(main_gun, side_pod), c(.lacquer)));
    r = u(r, m(s.sph(p, v(0.40, 1.10, 0), 0.13), c(.team_glow)));
    return m(smax(r.d, -p.y - 0.02, 0.01), r.m);
}

/// Jester Jack-in-the-Box with spring neck, grinning head, and dual-pronged jester cap.
fn jackBox(p: V) S {
    var r = m(s.box(p, v(0, 0.22, 0), v(0.24, 0.22, 0.24), 0.03), c(.lacquer));
    r = u(r, m(s.box(p, v(0, 0.42, 0), v(0.26, 0.035, 0.26), 0.015), c(.gold)));
    const spring = s.cyl(p, v(0, 0.58, 0), 0.075, 0.075, 0.14, 0.01);
    r = u(r, m(spring, c(.gold)));
    r = u(r, m(s.sph(p, v(0, 0.80, 0), 0.14), c(.porcelain)));
    const mz = s.mirrorZ(p);
    const prong = s.cap(mz, v(0, 0.90, 0.03), v(-0.08, 1.10, 0.22), 0.06, 0.022);
    r = u(r, m(prong, c(.silk_team)));
    r = u(r, m(s.sph(mz, v(-0.08, 1.11, 0.23), 0.035), c(.gold)));
    r = u(r, m(s.sph(mz, v(0.11, 0.82, 0.055), 0.025), c(.lamp)));
    return m(smax(r.d, -p.y - 0.02, 0.01), r.m);
}

/// Erupting Great White Shark head with wide-open upper/lower jaws and white teeth.
fn shark(p: V) S {
    const body = s.cap(p, v(0, -0.35, 0), v(0, 1.10, 0), 0.85, 0.72);
    var r = m(body, c(.stone));
    const upper = s.cap(s.rz(p, v(0.22, 1.15, 0), -0.45), v(0, 0, 0), v(0.65, 0.75, 0), 0.60, 0.22);
    const lower = s.cap(s.rz(p, v(-0.22, 1.10, 0), 0.42), v(0, 0, 0), v(-0.52, 0.65, 0), 0.52, 0.20);
    r = su(r, m(@min(upper, lower), c(.silk_team)), 0.08);
    const fin = s.box(s.mirrorZ(p), v(0, 0.62, 0.86), v(0.28, 0.14, 0.42), 0.04);
    r = u(r, m(fin, c(.stone)));
    const tooth_u = s.sph(s.mirrorZ(p), v(0.32, 1.48, 0.24), 0.08);
    const tooth_l = s.sph(s.mirrorZ(p), v(-0.24, 1.42, 0.22), 0.08);
    r = u(r, m(@min(tooth_u, tooth_l), c(.porcelain)));
    return m(r.d, r.m);
}

/// Curved vertical dorsal shark fin slicing along +x.
fn sharkFin(p: V) S {
    const q = s.rz(p, v(-0.08, 0.45, 0), -0.24);
    const d = s.box(q, v(0, 0, 0), v(0.34 * (1.0 - s.clamp(p.y / 1.0, 0, 0.8)), 0.48, 0.055), 0.025);
    return m(smax(d, -p.y - 0.02, 0.01), c(.team_glow));
}

/// Upright 3-pronged sea trident standing along +y.
fn trident(p: V) S {
    var r = m(s.cyl(p, v(0, 0.90, 0), 0.036, 0.032, 0.90, 0.01), c(.lacquer));
    r = u(r, m(s.box(p, v(0, 1.78, 0), v(0.05, 0.045, 0.26), 0.02), c(.gold)));
    const mid_p = s.cap(p, v(0, 1.78, 0), v(0, 2.34, 0), 0.045, 0.012);
    const mz = s.mirrorZ(p);
    const side_p = s.cap(mz, v(0, 1.78, 0.22), v(0, 2.18, 0.22), 0.036, 0.010);
    r = u(r, m(@min(mid_p, side_p), c(.team_glow)));
    return m(smax(r.d, -p.y - 0.02, 0.01), r.m);
}

/// Colossal Darkin scythe upright along +y with sweeping crimson crescent blade and glowing eye hub.
fn scythe(p: V) S {
    const shaft_a = s.cap(p, v(-0.08, 0.0, 0), v(0.06, 1.15, 0), 0.052, 0.045);
    const shaft_b = s.cap(p, v(0.06, 1.15, 0), v(-0.04, 2.25, 0), 0.048, 0.062);
    var r = m(@min(shaft_a, shaft_b), c(.lacquer));
    r = u(r, m(s.box(s.rz(p, v(0.0, 2.08, 0), 0.22), v(0, 0, 0), v(0.22, 0.14, 0.11), 0.04), c(.gold)));
    const blade_a = s.cap(p, v(-0.02, 2.12, 0), v(0.62, 2.28, 0), 0.14, 0.09);
    const blade_b = s.cap(p, v(0.62, 2.28, 0), v(1.16, 1.94, 0), 0.10, 0.05);
    const blade_tip = s.cap(p, v(1.16, 1.94, 0), v(1.36, 1.38, 0), 0.055, 0.012);
    const edge_cut = s.cyl(p, v(0.55, 1.62, 0), 0.44, 0.44, 0.30, 0.02);
    const blade = smax(@min(@min(blade_a, blade_b), blade_tip), -edge_cut, 0.04);
    r = u(r, m(blade, c(.silk_team)));
    const spine = s.cap(p, v(0.06, 2.24, 0), v(1.06, 2.10, 0), 0.042, 0.025);
    r = u(r, m(spine, c(.lacquer)));
    const mz = s.mirrorZ(p);
    r = u(r, m(s.sph(mz, v(0.02, 2.08, 0.095), 0.065), c(.team_glow)));
    r = u(r, m(s.sph(mz, v(0.02, 2.08, 0.135), 0.030), c(.lamp)));
    return m(smax(r.d, -p.y - 0.02, 0.01), r.m);
}

/// Cute woodland squirrel/critter facing +x with arched bushy tail and pointed ears.
fn critter(p: V) S {
    var r = m(s.ell(p, v(-0.02, 0.24, 0), v(0.24, 0.18, 0.16)), c(.silk_team));
    const head = s.sph(p, v(0.20, 0.42, 0), 0.145);
    r = su(r, m(head, c(.silk_team)), 0.04);
    const mz = s.mirrorZ(p);
    const ear = s.cap(mz, v(0.16, 0.54, 0.08), v(0.13, 0.69, 0.12), 0.042, 0.012);
    const cheek = s.sph(mz, v(0.29, 0.44, 0.07), 0.035);
    r = u(r, m(ear, c(.silk_team)));
    r = u(r, m(cheek, c(.lamp)));
    r = u(r, m(s.sph(p, v(0.35, 0.40, 0), 0.032), c(.porcelain)));
    const tail_a = s.cap(p, v(-0.22, 0.26, 0), v(-0.40, 0.56, 0), 0.095, 0.14);
    const tail_b = s.cap(p, v(-0.40, 0.56, 0), v(-0.26, 0.84, 0), 0.14, 0.085);
    r = su(r, m(@min(tail_a, tail_b), c(.silk_team)), 0.04);
    const paw = s.sph(mz, v(0.10, 0.06, 0.11), 0.065);
    r = u(r, m(paw, c(.porcelain)));
    return m(smax(r.d, -p.y - 0.02, 0.01), r.m);
}

/// Golden Chronoshift hourglass upright along +y with twin pinched vessels and glowing sand core.
fn hourglass(p: V) S {
    const cap_bot = s.cyl(p, v(0, 0.08, 0), 0.26, 0.28, 0.06, 0.02);
    const cap_top = s.cyl(p, v(0, 1.12, 0), 0.28, 0.26, 0.06, 0.02);
    var r = m(@min(cap_bot, cap_top), c(.gold));
    for ([_]f32{ 0, 2.094, 4.189 }) |ang| {
        const px = @cos(ang) * 0.23;
        const pz = @sin(ang) * 0.23;
        r = u(r, m(s.cap(p, v(px, 0.08, pz), v(px, 1.12, pz), 0.028, 0.028), c(.lacquer)));
    }
    const cone_b = s.cyl(p, v(0, 0.36, 0), 0.20, 0.055, 0.24, 0.015);
    const cone_t = s.cyl(p, v(0, 0.84, 0), 0.055, 0.20, 0.24, 0.015);
    r = u(r, m(@min(cone_b, cone_t), c(.team_glow)));
    r = u(r, m(s.sph(p, v(0, 0.60, 0), 0.07), c(.lamp)));
    return m(smax(r.d, -p.y - 0.02, 0.01), r.m);
}

/// Jagged Kalista Rend spear along +x with barbed collar and glowing spectral fletching tail.
fn spearProp(p: V) S {
    const shaft = s.cap(p, v(-0.10, 0, 0), v(1.42, 0, 0), 0.036, 0.022);
    const collar = s.sph(p, v(0.42, 0, 0), 0.065);
    var r = m(@min(shaft, collar), c(.lacquer));
    const barb_u = s.cap(p, v(0.16, 0, 0), v(0.50, 0.11, 0), 0.024, 0.012);
    const barb_d = s.cap(p, v(0.16, 0, 0), v(0.50, -0.11, 0), 0.024, 0.012);
    const barb_l = s.cap(p, v(0.20, 0, 0), v(0.52, 0, 0.11), 0.022, 0.011);
    const barb_r = s.cap(p, v(0.20, 0, 0), v(0.52, 0, -0.11), 0.022, 0.011);
    r = u(r, m(@min(@min(barb_u, barb_d), @min(barb_l, barb_r)), c(.team_glow)));
    const fletch_u = s.cap(p, v(1.12, 0, 0), v(1.44, 0.10, 0), 0.030, 0.012);
    const fletch_d = s.cap(p, v(1.12, 0, 0), v(1.44, -0.10, 0), 0.030, 0.012);
    return u(r, m(@min(fletch_u, fletch_d), c(.lamp)));
}

/// Colossal downward-pointing celestial greatsword with sharp tip at y=0, broad glowing blade, and winged crossguard.
fn greatswordProp(p: V) S {
    const t = s.clamp(p.y / 3.10, 0, 1);
    const blade_w = 0.06 + 0.30 * @sqrt(t);
    const blade_z = 0.05 + 0.08 * t;
    const blade = s.box(p, v(0, 1.58, 0), v(blade_w, 1.56, blade_z), 0.02);
    const tip = s.cap(p, v(0, 0.02, 0), v(0, 0.48, 0), 0.03, 0.14);
    const hilt = s.cyl(p, v(0, 3.64, 0), 0.065, 0.055, 0.42, 0.015);
    const guard = s.box(p, v(0, 3.18, 0), v(0.72, 0.10, 0.14), 0.025);
    const wg_l = s.cap(p, v(0.46, 3.16, 0), v(0.86, 3.50, 0), 0.085, 0.035);
    const wg_r = s.cap(p, v(-0.46, 3.16, 0), v(-0.86, 3.50, 0), 0.085, 0.035);
    const r = m(@min(@min(@min(blade, tip), @min(hilt, guard)), @min(wg_l, wg_r)), c(.team_glow));
    const fuller = s.cap(p, v(0, 0.25, 0), v(0, 3.12, 0), 0.085, 0.085);
    const gem = s.sph(p, v(0, 4.08, 0), 0.13);
    const crest = s.sph(p, v(0, 3.18, 0), 0.16);
    return u(r, m(@min(@min(fuller, gem), crest), c(.lamp)));
}

/// Sculpted Norse battle-axe with dark haft and glowing frosted-cyan crescent blade along +x.
fn axeProp(p: V) S {
    const haft = s.cap(p, v(0, -0.58, 0), v(0, 0.62, 0), 0.036, 0.032);
    const socket = s.box(p, v(0.06, 0.36, 0), v(0.10, 0.14, 0.055), 0.02);
    const back_pk = s.cap(p, v(-0.04, 0.36, 0), v(-0.22, 0.38, 0), 0.035, 0.012);
    const head = s.box(p, v(0.24, 0.36, 0), v(0.16, 0.20, 0.026), 0.018);
    const edge_t = s.cap(p, v(0.32, 0.36, 0), v(0.46, 0.58, 0), 0.045, 0.014);
    const edge_b = s.cap(p, v(0.32, 0.36, 0), v(0.44, 0.12, 0), 0.045, 0.014);
    const r = m(@min(@min(haft, socket), back_pk), c(.lacquer));
    return u(r, m(@min(@min(head, edge_t), edge_b), c(.team_glow)));
}

/// Charging spectral cavalry centaur/rider facing +x with lance and streaming spectral cloak.
fn spectralRiderProp(p: V) S {
    const eq = s.cap(p, v(-0.62, 1.04, 0), v(0.46, 1.16, 0), 0.24, 0.22);
    const fl = s.cap(p, v(0.36, 1.00, 0.16), v(0.68, 0.28, 0.16), 0.075, 0.045);
    const fr = s.cap(p, v(0.36, 1.00, -0.16), v(0.72, 0.38, -0.16), 0.075, 0.045);
    const hl = s.cap(p, v(-0.56, 0.96, 0.16), v(-0.84, 0.22, 0.16), 0.08, 0.045);
    const hr = s.cap(p, v(-0.56, 0.96, -0.16), v(-0.78, 0.32, -0.16), 0.08, 0.045);
    const torso = s.cap(p, v(0.18, 1.24, 0), v(0.28, 1.88, 0), 0.20, 0.17);
    const helm = s.sph(p, v(0.32, 2.04, 0), 0.14);
    const r = m(@min(@min(@min(eq, fl), @min(fr, hl)), @min(@min(hr, torso), helm)), c(.team_glow));
    const horn_l = s.cap(p, v(0.32, 2.10, 0.10), v(0.18, 2.32, 0.22), 0.032, 0.012);
    const horn_r = s.cap(p, v(0.32, 2.10, -0.10), v(0.18, 2.32, -0.22), 0.032, 0.012);
    const lance = s.cap(p, v(-0.10, 1.52, -0.24), v(1.36, 1.58, -0.24), 0.04, 0.014);
    const cloak = s.cap(p, v(0.08, 1.76, 0), v(-0.88, 1.48, 0), 0.16, 0.06);
    return u(r, m(@min(@min(horn_l, horn_r), @min(lance, cloak)), c(.lamp)));
}

/// Coiled S-curve 3D Nagakabouros tentacle anchored at y=0, striking belly toward +x with glowing suction bulbs.
fn tentacleProp(p: V) S {
    const s0 = s.cap(p, v(0, 0.0, 0), v(-0.18, 0.72, 0), 0.24, 0.18);
    const s1 = s.cap(p, v(-0.18, 0.72, 0), v(0.24, 1.55, 0), 0.18, 0.13);
    const s2 = s.cap(p, v(0.24, 1.55, 0), v(-0.08, 2.28, 0), 0.13, 0.075);
    const tip = s.cap(p, v(-0.08, 2.28, 0), v(0.22, 2.52, 0.06), 0.075, 0.035);
    const r = m(@min(@min(s0, s1), @min(s2, tip)), c(.team_glow));
    const suc0 = s.sph(p, v(0.08, 0.55, 0), 0.07);
    const suc1 = s.sph(p, v(0.22, 1.12, 0), 0.065);
    const suc2 = s.sph(p, v(0.34, 1.58, 0), 0.055);
    const suc3 = s.sph(p, v(0.10, 2.02, 0), 0.045);
    return u(r, m(@min(@min(suc0, suc1), @min(suc2, suc3)), c(.lamp)));
}

fn one(comptime name: []const u8, comptime f: fn (V) S, lo: V, hi: V, cell: f32) [1]Part {
    return .{.{ .name = name, .f = f, .lo = lo, .hi = hi, .cell = cell, .chain = &.{.{ .b = @enumFromInt(0) }} }};
}

pub const banner_ = one("banner", banner, v(-0.55, -0.05, -0.45), v(0.35, 2.58, 0.45), 0.044);
pub const barrel_ = one("barrel", barrel, v(-0.52, -0.05, -0.52), v(0.52, 1.20, 0.52), 0.042);
pub const turret_ = one("turret", turret, v(-0.45, -0.05, -0.45), v(0.68, 1.10, 0.45), 0.044);
pub const apex_turret_ = one("apex_turret", apexTurret, v(-0.60, -0.05, -0.60), v(0.98, 1.56, 0.60), 0.050);
pub const jack_box_ = one("jack_box", jackBox, v(-0.36, -0.05, -0.36), v(0.36, 1.22, 0.36), 0.044);
pub const shark_ = one("shark", shark, v(-1.10, -0.45, -1.35), v(1.10, 2.25, 1.35), 0.056);
pub const shark_fin_ = one("shark_fin", sharkFin, v(-0.55, -0.05, -0.14), v(0.45, 1.05, 0.14), 0.042);
pub const trident_ = one("trident", trident, v(-0.14, -0.05, -0.34), v(0.14, 2.42, 0.34), 0.042);
pub const scythe_ = one("scythe", scythe, v(-0.35, -0.05, -0.25), v(1.48, 2.48, 0.25), 0.046);
pub const critter_ = one("critter", critter, v(-0.62, -0.05, -0.26), v(0.42, 1.02, 0.26), 0.040);
pub const hourglass_ = one("hourglass", hourglass, v(-0.34, -0.05, -0.34), v(0.34, 1.24, 0.34), 0.040);
pub const spear_ = one("spear", spearProp, v(-0.18, -0.22, -0.22), v(1.52, 0.22, 0.22), 0.036);
pub const greatsword_ = one("greatsword", greatswordProp, v(-0.92, -0.06, -0.24), v(0.92, 4.24, 0.24), 0.048);
pub const axe_ = one("axe", axeProp, v(-0.28, -0.62, -0.14), v(0.54, 0.68, 0.14), 0.036);
pub const spectral_rider_ = one("spectral_rider", spectralRiderProp, v(-0.98, 0.0, -0.45), v(1.42, 2.38, 0.45), 0.054);
/// Twin-ribbed molten forge ram crest facing +x with sweeping curved horns and glowing furnace snout.
fn forgeRamProp(p: V) S {
    const mz = s.mirrorZ(p);
    var r = m(s.ell(p, v(-0.08, 0.42, 0), v(0.46, 0.28, 0.30)), c(.lacquer));
    r = su(r, m(s.ell(p, v(0.28, 0.48, 0), v(0.28, 0.22, 0.22)), c(.stone)), 0.04);
    const crest = s.box(p, v(0.08, 0.72, 0), v(0.26, 0.08, 0.09), 0.03);
    r = u(r, m(crest, c(.gold)));
    const horn_a = s.cap(mz, v(0.14, 0.62, 0.16), v(-0.18, 0.86, 0.42), 0.10, 0.065);
    const horn_b = s.cap(mz, v(-0.18, 0.86, 0.42), v(0.10, 0.94, 0.56), 0.065, 0.030);
    r = u(r, m(@min(horn_a, horn_b), c(.lamp)));
    r = u(r, m(s.sph(mz, v(0.38, 0.52, 0.14), 0.055), c(.team_glow)));
    r = u(r, m(s.sph(p, v(0.48, 0.42, 0), 0.11), c(.lamp)));
    return m(smax(r.d, -p.y - 0.02, 0.01), r.m);
}

/// Heavy armored hextech gauntlet facing +x with broad knuckle plate, piston thumb, and glowing vents.
fn gauntletProp(p: V) S {
    const mz = s.mirrorZ(p);
    var r = m(s.box(p, v(-0.14, 0.22, 0), v(0.24, 0.16, 0.18), 0.05), c(.lacquer));
    r = u(r, m(s.box(p, v(0.14, 0.24, 0), v(0.22, 0.19, 0.23), 0.06), c(.gold)));
    const knuckle = s.box(p, v(0.34, 0.24, 0), v(0.08, 0.17, 0.21), 0.04);
    r = u(r, m(knuckle, c(.stone)));
    const thumb = s.cap(p, v(0.06, 0.22, 0.22), v(0.24, 0.30, 0.32), 0.075, 0.055);
    r = u(r, m(thumb, c(.gold)));
    r = u(r, m(s.sph(mz, v(0.36, 0.24, 0.12), 0.048), c(.team_glow)));
    r = u(r, m(s.cap(p, v(-0.22, 0.38, 0), v(0.04, 0.40, 0), 0.045, 0.045), c(.lamp)));
    return m(smax(r.d, -p.y - 0.02, 0.01), r.m);
}

/// Round-capped spotted mushroom grounded at y=0 (stem porcelain, domed cap silk_team, glowing lamp spots).
fn mushroomProp(p: V) S {
    const stem = s.cap(p, v(0, 0.02, 0), v(0.03, 0.44, 0), 0.13, 0.095);
    var r = m(stem, c(.porcelain));
    const cap_outer = s.ell(p, v(0, 0.46, 0), v(0.42, 0.26, 0.42));
    const cap_cut = smax(cap_outer, 0.36 - p.y, 0.02);
    r = u(r, m(cap_cut, c(.silk_team)));
    const sp0 = s.sph(p, v(0.18, 0.62, 0.16), 0.075);
    const sp1 = s.sph(p, v(-0.22, 0.58, 0.14), 0.070);
    const sp2 = s.sph(p, v(0.04, 0.68, -0.20), 0.075);
    const sp3 = s.sph(p, v(-0.14, 0.55, -0.22), 0.060);
    const sp4 = s.sph(p, v(0.24, 0.54, -0.10), 0.060);
    r = u(r, m(@min(@min(sp0, sp1), @min(sp2, @min(sp3, sp4))), c(.lamp)));
    return m(smax(r.d, -p.y - 0.02, 0.01), r.m);
}

/// Iconic crowing chicken/rooster head facing +x (porcelain plumage, silk_team scalloped comb & wattle, gold beak).
fn roosterHeadProp(p: V) S {
    const mz = s.mirrorZ(p);
    var r = m(s.smin(s.sph(p, v(0, 0.32, 0), 0.22), s.cap(p, v(0, 0.06, 0), v(0, 0.28, 0), 0.18, 0.14), 0.05), c(.porcelain));
    const comb = @min(s.sph(p, v(-0.08, 0.56, 0), 0.09), @min(s.sph(p, v(0.04, 0.60, 0), 0.10), s.sph(p, v(0.16, 0.54, 0), 0.08)));
    const wattle = s.cap(mz, v(0.16, 0.18, 0.06), v(0.18, 0.06, 0.07), 0.06, 0.045);
    r = u(r, m(@min(comb, wattle), c(.silk_team)));
    const beak_u = s.cap(p, v(0.18, 0.34, 0), v(0.40, 0.38, 0), 0.075, 0.022);
    const beak_l = s.cap(p, v(0.18, 0.28, 0), v(0.36, 0.20, 0), 0.065, 0.020);
    r = u(r, m(@min(beak_u, beak_l), c(.gold)));
    r = u(r, m(s.sph(mz, v(0.12, 0.38, 0.15), 0.045), c(.lacquer)));
    return m(smax(r.d, -p.y - 0.02, 0.01), r.m);
}

pub const tentacle_ = one("tentacle", tentacleProp, v(-0.46, -0.05, -0.34), v(0.56, 2.66, 0.34), 0.044);
pub const gauntlet_ = one("gauntlet", gauntletProp, v(-0.44, -0.05, -0.38), v(0.46, 0.50, 0.38), 0.036);
pub const forge_ram_ = one("forge_ram", forgeRamProp, v(-0.58, -0.05, -0.64), v(0.64, 1.04, 0.64), 0.044);
pub const mushroom_ = one("mushroom", mushroomProp, v(-0.48, -0.05, -0.48), v(0.48, 0.78, 0.48), 0.034);
pub const rooster_head_ = one("rooster_head", roosterHeadProp, v(-0.30, -0.05, -0.28), v(0.46, 0.74, 0.28), 0.032);

pub const all = [_][]const Part{ &banner_, &barrel_, &turret_, &apex_turret_, &jack_box_, &shark_, &shark_fin_, &trident_, &scythe_, &critter_, &hourglass_, &spear_, &greatsword_, &axe_, &spectral_rider_, &tentacle_, &gauntlet_, &forge_ram_, &mushroom_, &rooster_head_ };
