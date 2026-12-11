const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../../core/spec.zig");
const ansur = @import("../../core/ansur2.zig");
const qm = @import("../../core/quadmesh.zig");
const sys = @import("../system.zig");
const bs = @import("sculpt.zig");
const ba = @import("../anchors.zig");

const Vec3 = math.Vec3;
const Bone = spec.Bone;
const LandmarkAtlas = ansur.LandmarkAtlas;
const QuadMesh = qm.QuadMesh;
const AnatomyScene = sys.AnatomyScene;

inline fn lerp(a: f32, b: f32, t: f32) f32 {
    return a + (b - a) * t;
}

inline fn clamp01(x: f32) f32 {
    return std.math.clamp(x, 0.0, 1.0);
}

inline fn vecLen(v: Vec3) f32 {
    return @sqrt(v.dot(v));
}

inline fn hermite(p0: f32, m0: f32, p1: f32, m1: f32, t: f32) f32 {
    const t2 = t * t;
    const t3 = t2 * t;
    return (2.0 * t3 - 3.0 * t2 + 1.0) * p0 +
        (t3 - 2.0 * t2 + t) * m0 +
        (-2.0 * t3 + 3.0 * t2) * p1 +
        (t3 - t2) * m1;
}

const VertLevel = struct {
    idx: usize,
    pos: Vec3,
    ux: Vec3,
    uy: Vec3,
    uz: Vec3,
    bone: Bone,
    body_rx: f32,
    body_hy: f32,
    body_rz: f32,
    body_wedge: f32,
    canal_rx: f32,
    canal_rz: f32,
    tp_x: f32,
    tp_y: f32,
    tp_z: f32,
    tp_rad: f32,
    sp_len_z: f32,
    sp_drop_y: f32,
    sp_w: f32,
    sp_h: f32,
    k: f32,
    male_bone: f32,
};

const VertXform = struct {
    atlas: *const LandmarkAtlas,
    v: VertLevel,

    fn map(self: VertXform, lp: Vec3) Vec3 {
        const bp = self.v.pos
            .add(self.v.ux.mul(lp.x))
            .add(self.v.uy.mul(lp.y))
            .add(self.v.uz.mul(lp.z));
        return self.atlas.pt(self.v.bone, bp);
    }
};

fn evalVertebraSdf(v: VertLevel, p: Vec3) f32 {
    const k = v.k;
    const ax = @abs(p.x);
    const ps = Vec3.init(ax, p.y, p.z);

    if (v.idx == 0) {
        const lm_x = 0.0140 * k * v.male_bone;
        const ant_z = 0.0115 * k;
        const post_z = -0.0175 * k;
        const arch_r = 0.0034 * k * v.male_bone;

        var d = bs.sdEllipsoid(ps, Vec3.init(lm_x, 0.0, 0.001 * k), Vec3.init(0.0058 * k, 0.0060 * k, 0.0076 * k));
        const occ_cut = bs.sdEllipsoid(ps, Vec3.init(lm_x, 0.0076 * k, 0.0015 * k), Vec3.init(0.0046 * k, 0.0032 * k, 0.0068 * k));
        d = bs.sdSub(d, occ_cut, 0.0012 * k);

        const ant_arch = bs.sdCapsule(ps, Vec3.init(0.0, 0.0, ant_z), Vec3.init(lm_x * 0.92, 0.0, 0.0045 * k), arch_r);
        const ant_tub = bs.sdSphere(p, Vec3.init(0.0, 0.0, ant_z + 0.0022 * k), 0.0036 * k);
        d = bs.smin(d, ant_arch, 0.0022 * k);
        d = bs.smin(d, ant_tub, 0.0018 * k);

        const post_mid = Vec3.init(lm_x * 0.85, 0.0, -0.0095 * k);
        const post_a = bs.sdCapsule(ps, Vec3.init(lm_x * 0.94, 0.0, -0.002 * k), post_mid, arch_r * 0.95);
        const post_b = bs.sdCapsule(ps, post_mid, Vec3.init(0.0, 0.0, post_z), arch_r * 0.92);
        const post_tub = bs.sdSphere(p, Vec3.init(0.0, -0.0005 * k, post_z - 0.0025 * k), 0.0034 * k);
        d = bs.smin(d, post_a, 0.0020 * k);
        d = bs.smin(d, post_b, 0.0020 * k);
        d = bs.smin(d, post_tub, 0.0016 * k);

        const tp = bs.sdRoundCone(ps, Vec3.init(lm_x + 0.002 * k, 0.0, 0.0), Vec3.init(v.tp_x, -0.001 * k, -0.001 * k), 0.0046 * k, 0.0034 * k);
        d = bs.smin(d, tp, 0.0020 * k);

        const canal = bs.sdEllipsoid(p, Vec3.init(0.0, 0.0, -0.0025 * k), Vec3.init(0.0112 * k, 0.040 * k, 0.0122 * k));
        d = bs.sdSub(d, canal, 0.0010 * k);
        return d;
    }

    const is_cerv = v.idx < 7;
    const is_thor = v.idx >= 7 and v.idx < 19;
    const is_lumb = v.idx >= 19;

    const hy = v.body_hy;
    const z_frac = std.math.clamp(p.z / @max(v.body_rz, 0.004), -1.0, 1.0);
    const hy_local = @max(hy * (1.0 + v.body_wedge * z_frac), 0.002 * k);
    const y_norm = std.math.clamp(p.y / hy_local, -1.0, 1.0);
    const waist_fac: f32 = if (is_lumb) 0.16 else if (is_thor) 0.12 else 0.08;
    const waist_in = (1.0 - y_norm * y_norm) * waist_fac * v.body_rx;

    const brx = @max(v.body_rx - waist_in, 0.004 * k);
    const brz = @max(v.body_rz - waist_in * 0.82, 0.004 * k);

    const cyl_rad = bs.sdEllipsoid(Vec3.init(p.x, 0.0, p.z), Vec3{}, Vec3.init(brx, 0.10, brz));
    const endplates = @abs(p.y) - hy_local;
    var body = bs.smax(cyl_rad, endplates, 0.0014 * k);

    if (is_thor) {
        const ant_keel = bs.sdEllipsoid(
            p,
            Vec3.init(0.0, 0.0, v.body_rz * 0.42),
            Vec3.init(brx * 0.66, hy_local * 0.96, brz * 0.68),
        );
        body = bs.smin(body, ant_keel, 0.0026 * k);
    }
    if (is_lumb or is_cerv) {
        const kid_cut = bs.sdEllipsoid(
            p,
            Vec3.init(0.0, 0.0, -v.body_rz * 1.15),
            Vec3.init(v.canal_rx * 0.82, hy_local * 1.5, v.body_rz * 0.42),
        );
        body = bs.sdSub(body, kid_cut, 0.0018 * k);
    }

    const end_dimple_r = v.body_rx * 0.60;
    const top_dimp = bs.sdEllipsoid(p, Vec3.init(0.0, hy_local + 0.0024 * k, 0.0), Vec3.init(end_dimple_r, 0.0028 * k, v.body_rz * 0.58));
    const bot_dimp = bs.sdEllipsoid(p, Vec3.init(0.0, -hy_local - 0.0024 * k, 0.0), Vec3.init(end_dimple_r, 0.0028 * k, v.body_rz * 0.58));
    body = bs.sdSub(body, @min(top_dimp, bot_dimp), 0.0012 * k);

    var d = body;

    if (v.idx == 1) {
        const dens = bs.sdRoundCone(
            p,
            Vec3.init(0.0, hy * 0.4, 0.0015 * k),
            Vec3.init(0.0, hy + 0.0125 * k, 0.0020 * k),
            0.0044 * k * v.male_bone,
            0.0030 * k * v.male_bone,
        );
        d = bs.smin(d, dens, 0.0022 * k);
    }

    const canal_z = -v.body_rz - v.canal_rz * 0.90;
    const ped_x = v.canal_rx + (if (is_lumb) @as(f32, 0.0040) else 0.0030) * k;
    const ped_y = hy * 0.24;
    const ped_r = (if (is_lumb) @as(f32, 0.0048) else if (is_thor) @as(f32, 0.0038) else 0.0032) * k * v.male_bone;

    const ped_start = Vec3.init(v.body_rx * 0.64, ped_y, -v.body_rz * 0.55);
    const ped_end = Vec3.init(ped_x, ped_y * 0.65, canal_z - v.canal_rz * 0.14);
    const pedicle = bs.sdRoundCone(ps, ped_start, ped_end, ped_r * 1.06, ped_r * 0.96);
    d = bs.smin(d, pedicle, 0.0022 * k);

    const lam_junc = Vec3.init(0.0, -hy * 0.16, canal_z - v.canal_rz * 1.15);
    const lam_thick = (if (is_lumb) @as(f32, 0.0040) else if (is_thor) @as(f32, 0.0034) else 0.0030) * k * v.male_bone;
    const lam_tall = (if (is_lumb) @as(f32, 0.0094) else if (is_thor) @as(f32, 0.0076) else 0.0052) * k;
    const lamina = bs.sdFlatCapsule(
        ps,
        Vec3.init(ped_x, ped_y * 0.18, canal_z - v.canal_rz * 0.20),
        lam_junc,
        Vec3.init(0.0, 0.0, 1.0),
        lam_tall,
        lam_tall * 0.92,
        lam_thick,
        lam_thick,
    );
    d = bs.smin(d, lamina, 0.0022 * k);

    const art_x = ped_x * 0.95;
    const art_z = canal_z - v.canal_rz * 0.24;
    const art_h_sup = (if (is_lumb) hy * 1.38 else if (is_thor) hy * 1.24 else hy * 1.02);
    const art_h_inf = (if (is_lumb) hy * 1.34 else if (is_thor) hy * 1.22 else hy * 1.02);
    const art_r = (if (is_lumb) @as(f32, 0.0046) else if (is_thor) @as(f32, 0.0037) else 0.0034) * k * v.male_bone;
    const sup_art = bs.sdRoundCone(
        ps,
        Vec3.init(art_x, ped_y * 0.85, art_z),
        Vec3.init(art_x * (if (is_lumb) @as(f32, 1.08) else 0.98), art_h_sup, art_z - 0.0018 * k),
        art_r,
        art_r * 0.80,
    );
    const inf_art = bs.sdRoundCone(
        ps,
        Vec3.init(art_x * 0.84, -hy * 0.16, art_z - 0.0026 * k),
        Vec3.init(art_x * (if (is_lumb) @as(f32, 0.78) else 0.86), -art_h_inf, art_z - 0.0036 * k),
        art_r * 0.94,
        art_r * 0.76,
    );
    d = bs.smin(d, sup_art, 0.0018 * k);
    d = bs.smin(d, inf_art, 0.0018 * k);
    if (is_lumb) {
        const mam = bs.sdSphere(ps, Vec3.init(art_x * 1.16, art_h_sup * 0.78, art_z - 0.0042 * k), 0.0032 * k * v.male_bone);
        d = bs.smin(d, mam, 0.0016 * k);
    }

    const tp_root = Vec3.init(ped_x * 0.92, ped_y * 0.5, art_z + (if (is_cerv) @as(f32, 0.004) * k else 0.0));
    const tp_tip = Vec3.init(v.tp_x, v.tp_y, v.tp_z);
    if (is_lumb) {
        const tp_wing = bs.sdFlatCapsule(
            ps,
            tp_root,
            tp_tip,
            Vec3.init(0.0, 0.0, 1.0),
            v.tp_rad * 1.45,
            v.tp_rad * 1.10,
            v.tp_rad * 0.65,
            v.tp_rad * 0.52,
        );
        d = bs.smin(d, tp_wing, 0.0024 * k);
    } else if (is_thor) {
        const tp_bar = bs.sdRoundCone(ps, tp_root, tp_tip, v.tp_rad * 1.05, v.tp_rad * 0.92);
        const tp_club = bs.sdSphere(ps, tp_tip, v.tp_rad * 1.15);
        d = bs.smin(d, bs.smin(tp_bar, tp_club, 0.0018 * k), 0.0022 * k);
    } else {
        const tp_c = bs.sdRoundCone(ps, Vec3.init(v.body_rx * 0.78, 0.0, -0.001 * k), tp_tip, v.tp_rad * 1.1, v.tp_rad * 0.82);
        d = bs.smin(d, tp_c, 0.0020 * k);
        const ft_cut = bs.sdEllipsoid(ps, Vec3.init(v.body_rx * 0.96, 0.0, -0.002 * k), Vec3.init(0.0026 * k, 0.020 * k, 0.0026 * k));
        d = bs.sdSub(d, ft_cut, 0.0008 * k);
    }

    const sp_base = lam_junc;
    const sp_tip = Vec3.init(0.0, lam_junc.y - v.sp_drop_y, lam_junc.z - v.sp_len_z);

    if (v.idx >= 1 and v.idx <= 5) {
        const fork_x = if (v.idx == 1) 0.0038 * k else 0.0030 * k;
        const sp_prong = bs.sdRoundCone(
            ps,
            sp_base,
            Vec3.init(fork_x, sp_tip.y, sp_tip.z),
            v.sp_w * 1.05,
            v.sp_w * 0.68,
        );
        d = bs.smin(d, sp_prong, 0.0020 * k);
    } else if (v.idx == 6) {
        const sp_c7 = bs.sdRoundCone(p, sp_base, sp_tip, v.sp_w * 1.15, v.sp_w * 0.92);
        const sp_knob = bs.sdSphere(p, sp_tip, v.sp_w * 1.18);
        d = bs.smin(d, bs.smin(sp_c7, sp_knob, 0.0016 * k), 0.0022 * k);
    } else if (is_thor) {
        const sp_blade = bs.sdFlatCapsule(
            p,
            sp_base,
            sp_tip,
            Vec3.init(1.0, 0.0, 0.0),
            v.sp_h * 1.10,
            v.sp_h * 0.62,
            v.sp_w * 1.05,
            v.sp_w * 0.72,
        );
        const sp_knob = bs.sdEllipsoid(p, sp_tip, Vec3.init(v.sp_w * 0.95, v.sp_h * 0.72, v.sp_h * 0.72));
        d = bs.smin(d, bs.smin(sp_blade, sp_knob, 0.0018 * k), 0.0024 * k);
    } else {
        const mid_sp = sp_base.add(sp_tip).mul(0.5);
        const sp_len = vecLen(sp_base.sub(sp_tip));
        const blade = bs.sdFlatCapsule(
            p,
            Vec3.init(0.0, sp_base.y - 0.0005 * k, sp_base.z),
            Vec3.init(0.0, sp_tip.y - 0.0010 * k, sp_tip.z + 0.002 * k),
            Vec3.init(1.0, 0.0, 0.0),
            v.sp_h * 0.96,
            v.sp_h * 1.08,
            v.sp_w * 0.72,
            v.sp_w * 0.78,
        );
        const post_rim = bs.sdRoundCone(
            p,
            Vec3.init(0.0, sp_tip.y + v.sp_h * 0.58, sp_tip.z + 0.0015 * k),
            Vec3.init(0.0, sp_tip.y - v.sp_h * 0.68, sp_tip.z - 0.0008 * k),
            v.sp_w * 0.85,
            v.sp_w * 1.10,
        );
        const core_fill = bs.sdEllipsoid(
            p,
            Vec3.init(0.0, mid_sp.y - 0.001 * k, mid_sp.z),
            Vec3.init(v.sp_w * 0.74, v.sp_h * 0.95, sp_len * 0.52),
        );
        d = bs.smin(d, bs.smin(bs.smin(blade, core_fill, 0.0020 * k), post_rim, 0.0022 * k), 0.0026 * k);
    }

    const canal_cut = bs.sdEllipsoid(
        p,
        Vec3.init(0.0, 0.0, canal_z),
        Vec3.init(v.canal_rx, 0.060 * k, v.canal_rz),
    );
    d = bs.sdSub(d, canal_cut, 0.0012 * k);

    return d;
}

fn addIntervertebralDisc(
    mesh: *QuadMesh,
    bot_c: Vec3,
    bot_ux: Vec3,
    bot_uz: Vec3,
    bot_rx: f32,
    bot_rz: f32,
    top_c: Vec3,
    top_ux: Vec3,
    top_uz: Vec3,
    top_rx: f32,
    top_rz: f32,
    kidney_depth: f32,
    part_id: u8,
) !void {
    const N_RINGS: usize = 5;
    const NR: usize = 16;
    var rings: [N_RINGS][NR]u32 = undefined;

    for (0..N_RINGS) |ri| {
        const t = @as(f32, @floatFromInt(ri)) / @as(f32, @floatFromInt(N_RINGS - 1));
        const c = bot_c.mul(1.0 - t).add(top_c.mul(t));
        const ux = bot_ux.mul(1.0 - t).add(top_ux.mul(t)).norm();
        const uz = bot_uz.mul(1.0 - t).add(top_uz.mul(t)).norm();

        const s_mid = @sin(t * std.math.pi);
        const inset = 0.855 + 0.038 * s_mid;
        const rx = lerp(bot_rx, top_rx, t) * inset;
        const rz = lerp(bot_rz, top_rz, t) * inset;
        const ao = 0.34 + 0.28 * s_mid;

        for (0..NR) |ki| {
            const theta = @as(f32, @floatFromInt(ki)) * (std.math.tau / @as(f32, @floatFromInt(NR)));
            const ct = @cos(theta);
            const st = @sin(theta);
            var z_off = ct * rz;
            if (ct < 0.0 and kidney_depth > 0.0) {
                z_off += (-ct) * (-ct) * kidney_depth * rz;
            }
            const x_off = st * rx;
            const pos = c.add(ux.mul(x_off)).add(uz.mul(z_off));
            rings[ri][ki] = try mesh.addVert(.{
                .pos = pos,
                .uv = .{ @as(f32, @floatFromInt(ki)) / @as(f32, @floatFromInt(NR)), t },
                .bones = .{ part_id, part_id, 0, 0 },
                .outline_w = 0.0007,
                .spec = 0.22,
                .extra = ao,
            });
        }
    }

    for (0..N_RINGS - 1) |ri| {
        try mesh.bridgeClosed(rings[ri][0..NR], rings[ri + 1][0..NR], .bone);
    }

    const c_bot = try mesh.addVert(.{ .pos = bot_c, .uv = .{ 0.5, 0.0 }, .bones = .{ part_id, part_id, 0, 0 }, .extra = 0.45 });
    const c_top = try mesh.addVert(.{ .pos = top_c, .uv = .{ 0.5, 1.0 }, .bones = .{ part_id, part_id, 0, 0 }, .extra = 0.45 });
    var k: usize = 0;
    while (k + 1 < NR) : (k += 2) {
        const k2 = (k + 2) % NR;
        _ = try mesh.addQuad(.{ .v = .{ c_bot, rings[0][k2], rings[0][k + 1], rings[0][k] }, .region = .bone });
        _ = try mesh.addQuad(.{ .v = .{ c_top, rings[N_RINGS - 1][k], rings[N_RINGS - 1][k + 1], rings[N_RINGS - 1][k2] }, .region = .bone });
    }
}

const SacrumCtx = struct {
    y_top: f32,
    y_apex: f32,
    z_top: f32,
    z_mid: f32,
    z_apex: f32,
    w_top: f32,
    prom_tilt: f32,
    sex: f32,
    k: f32,
    male_bone: f32,

    fn curveZ(self: SacrumCtx, u: f32) f32 {
        if (u <= 1.0) {
            const u_eff = lerp(std.math.pow(f32, u, 1.18), u, self.sex);
            const om = 1.0 - u_eff;
            return om * om * self.z_top + 2.0 * om * u_eff * self.z_mid + u_eff * u_eff * self.z_apex;
        } else {
            const cu = u - 1.0;
            const dz_end = 2.0 * (self.z_apex - self.z_mid);
            return self.z_apex + dz_end * cu + 0.014 * self.k * cu * cu;
        }
    }

    fn curveY(self: SacrumCtx, u: f32) f32 {
        return self.y_top + (self.y_apex - self.y_top) * u;
    }

    fn halfWidth(self: SacrumCtx, u: f32) f32 {
        const uc = clamp01(u);
        const top_round = 1.0 - 0.075 * @exp(-std.math.pow(f32, uc / 0.075, 2.0));
        const s_aur = bs.smoothstep(0.16, 0.56, uc);
        const s_tail = bs.smoothstep(0.51, 0.93, uc);
        const wing_bulge = (0.055 + 0.018 * (1.0 - self.sex)) * @exp(-std.math.pow(f32, (uc - 0.24) / 0.20, 2.0));
        const base = (1.0 - 0.215 * s_aur - 0.605 * s_tail) * top_round + wing_bulge;
        return self.w_top * @max(base, 0.172);
    }

    fn topYAtX(self: SacrumCtx, ax: f32) f32 {
        const xf = clamp01(ax / @max(self.w_top, 0.01));
        return self.y_top - 0.0068 * self.k * std.math.pow(f32, xf, 1.75);
    }
};

const PelvisXform = struct {
    atlas: *const LandmarkAtlas,
    fn map(self: PelvisXform, lp: Vec3) Vec3 {
        return self.atlas.pt(.pelvis, lp);
    }
};

fn evalSacrumSdf(c: SacrumCtx, p: Vec3) f32 {
    const k = c.k;
    const ax = @abs(p.x);
    const h = @max(c.y_top - c.y_apex, 0.04);
    const u_raw = (c.y_top - p.y) / h;
    const u = clamp01(u_raw);

    const z_cur = c.curveZ(u);
    const w_cur = c.halfWidth(u);
    const dz = p.z - z_cur;

    const lat_frac = clamp01(ax / @max(w_cur, 0.004));
    const aur_zone = 1.0 - bs.smoothstep(0.46, 0.64, u);
    const base_th = lerp(0.0144 * k, 0.0048 * k, std.math.pow(f32, u, 0.86)) * c.male_bone;
    const lat_thin = lerp(0.22, 0.04, aur_zone);
    const half_th = base_th * (1.0 - lat_thin * lat_frac * lat_frac) + 0.0026 * k * aur_zone * lat_frac * lat_frac;

    const bowl_z = 0.0052 * k * (1.0 - u * 0.52) * lat_frac * lat_frac;
    const dz_bowl = dz - bowl_z;

    const y_top_local = c.topYAtX(ax);
    const d_x = ax - w_cur;
    const d_y = @max(p.y - y_top_local, c.y_apex - p.y);
    const d_z = @abs(dz_bowl) - half_th;
    const qx = @max(d_x, 0.0);
    const qy = @max(d_y, 0.0);
    const qz = @max(d_z, 0.0);
    var d = @sqrt(qx * qx + qy * qy + qz * qz) + @min(@max(d_x, @max(d_y, d_z)), 0.0) - 0.0024 * k;

    const ct_p = @cos(c.prom_tilt);
    const st_p = @sin(c.prom_tilt);
    const p_ux = Vec3.init(1.0, 0.0, 0.0);
    const p_uy = Vec3.init(0.0, ct_p, st_p);
    const p_uz = Vec3.init(0.0, -st_p, ct_p);
    const prom_c = Vec3.init(0.0, c.y_top - 0.0032 * k, c.z_top + 0.0048 * k);
    const prom = bs.sdEllipsoidFrame(
        p,
        prom_c,
        p_ux,
        p_uy,
        p_uz,
        Vec3.init(0.0255 * k * c.male_bone, 0.0086 * k, 0.0158 * k * c.male_bone),
    );
    const prom_top_cut = bs.sdPlane(p, prom_c.add(p_uy.mul(0.0062 * k)), p_uy);
    const prom_flat = bs.smax(prom, prom_top_cut, 0.0016 * k);
    d = bs.smin(d, prom_flat, 0.0034 * k);

    const ps = Vec3.init(ax, p.y, p.z);
    const ala = bs.sdEllipsoid(
        ps,
        Vec3.init(c.w_top * 0.64, c.y_top - 0.0110 * k, c.curveZ(0.11) + 0.0020 * k),
        Vec3.init(c.w_top * 0.44, 0.0135 * k, 0.0160 * k),
    );
    d = bs.smin(d, ala, 0.0034 * k);

    const ala_brim = bs.sdRoundCone(
        ps,
        Vec3.init(0.018 * k, c.y_top - 0.004 * k, c.z_top + 0.0120 * k),
        Vec3.init(c.w_top * 0.90, c.y_top - 0.0155 * k, c.curveZ(0.16) + 0.0092 * k),
        0.0050 * k,
        0.0046 * k,
    );
    d = bs.smin(d, ala_brim, 0.0030 * k);

    const aur_0 = Vec3.init(c.halfWidth(0.09) - 0.0012 * k, c.curveY(0.09), c.curveZ(0.09) + 0.0018 * k);
    const aur_1 = Vec3.init(c.halfWidth(0.30) - 0.0010 * k, c.curveY(0.30), c.curveZ(0.30) - 0.0008 * k);
    const aur_2 = Vec3.init(c.halfWidth(0.54) - 0.0012 * k, c.curveY(0.54), c.curveZ(0.54) - 0.0015 * k);
    const aur_hi = bs.sdRoundCone(ps, aur_0, aur_1, 0.0112 * k, 0.0102 * k);
    const aur_lo = bs.sdRoundCone(ps, aur_1, aur_2, 0.0102 * k, 0.0080 * k);
    const sac_tub = bs.sdEllipsoid(
        ps,
        Vec3.init(c.halfWidth(0.26) - 0.0045 * k, c.curveY(0.26), c.curveZ(0.26) - 0.0068 * k),
        Vec3.init(0.0125 * k, 0.0195 * k, 0.0115 * k),
    );
    d = bs.smin(d, bs.smin(bs.smin(aur_hi, aur_lo, 0.0034 * k), sac_tub, 0.0036 * k), 0.0030 * k);

    const s1_art = bs.sdRoundCone(
        ps,
        Vec3.init(0.0175 * k, c.y_top - 0.004 * k, c.z_top - 0.0115 * k),
        Vec3.init(0.0210 * k, c.y_top + 0.0155 * k, c.z_top - 0.0135 * k),
        0.0056 * k * c.male_bone,
        0.0042 * k * c.male_bone,
    );
    d = bs.smin(d, s1_art, 0.0024 * k);

    const crest_us = [4]f32{ 0.14, 0.32, 0.50, 0.68 };
    var prev_cp = Vec3.init(0.0, c.curveY(0.09), c.curveZ(0.09) - 0.0148 * k);
    for (crest_us, 0..) |cu, ci| {
        const cy = c.curveY(cu);
        const cz = c.curveZ(cu) - lerp(0.0168 * k, 0.0108 * k, cu);
        const cp = Vec3.init(0.0, cy, cz);
        const cr = lerp(0.0058 * k, 0.0040 * k, @as(f32, @floatFromInt(ci)) / 3.0) * c.male_bone;
        const link = bs.sdFlatCapsule(p, prev_cp, cp, Vec3.init(1.0, 0.0, 0.0), cr * 0.92, cr * 0.86, cr * 0.54, cr * 0.48);
        const knob = bs.sdEllipsoid(p, cp, Vec3.init(cr * 0.70, cr * 1.42, cr * 1.38));
        d = bs.smin(d, bs.smin(link, knob, 0.0016 * k), 0.0022 * k);
        prev_cp = cp;
    }

    const inter_crest = bs.sdRoundCone(
        ps,
        Vec3.init(0.0128 * k, c.curveY(0.16), c.curveZ(0.16) - 0.0132 * k),
        Vec3.init(0.0086 * k, c.curveY(0.74), c.curveZ(0.74) - 0.0088 * k),
        0.0036 * k,
        0.0028 * k,
    );
    const lat_crest = bs.sdRoundCone(
        ps,
        Vec3.init(0.0310 * k, c.curveY(0.18), c.curveZ(0.18) - 0.0108 * k),
        Vec3.init(0.0195 * k, c.curveY(0.74), c.curveZ(0.74) - 0.0068 * k),
        0.0038 * k,
        0.0028 * k,
    );
    const cornu = bs.sdRoundCone(
        ps,
        Vec3.init(0.0084 * k, c.curveY(0.74), c.curveZ(0.74) - 0.0084 * k),
        Vec3.init(0.0064 * k, c.curveY(0.98), c.curveZ(0.98) - 0.0066 * k),
        0.0036 * k,
        0.0030 * k,
    );
    d = bs.smin(d, inter_crest, 0.0020 * k);
    d = bs.smin(d, lat_crest, 0.0022 * k);
    d = bs.smin(d, cornu, 0.0018 * k);

    const tr_us = [4]f32{ 0.21, 0.40, 0.58, 0.75 };
    for (tr_us) |tu| {
        const ty = c.curveY(tu);
        const tz = c.curveZ(tu) + lerp(0.0132 * k, 0.0064 * k, tu);
        const tw = c.halfWidth(tu) * 0.44;
        const band = bs.sdCapsule(p, Vec3.init(-tw, ty, tz), Vec3.init(tw, ty, tz), 0.0026 * k);
        d = bs.smin(d, band, 0.0015 * k);
    }

    const f_us = [4]f32{ 0.21, 0.40, 0.58, 0.75 };
    const f_xs = [4]f32{ 0.0220, 0.0190, 0.0156, 0.0122 };
    const f_rs = [4]f32{ 0.0056, 0.0049, 0.0041, 0.0034 };
    for (0..4) |fi| {
        const fu = f_us[fi];
        const fy = c.curveY(fu);
        const fz = c.curveZ(fu);
        const fx = f_xs[fi] * k;
        const fr = f_rs[fi] * k;
        const hole = bs.sdEllipsoid(
            ps,
            Vec3.init(fx, fy, fz),
            Vec3.init(fr * 1.06, fr * 0.90, 0.028 * k),
        );
        d = bs.sdSub(d, hole, 0.0012 * k);
        const ant_z = fz + lerp(0.0124 * k, 0.0056 * k, fu) + 0.0022 * k;
        const groove = bs.sdRoundCone(
            ps,
            Vec3.init(fx, fy, ant_z),
            Vec3.init(fx + fr * 2.25, fy - fr * 0.25, ant_z + 0.0026 * k),
            fr * 0.92,
            fr * 0.44,
        );
        d = bs.sdSub(d, groove, 0.0015 * k);
    }

    const top_canal = bs.sdEllipsoid(
        p,
        Vec3.init(0.0, c.y_top + 0.002 * k, c.z_top - 0.0115 * k),
        Vec3.init(0.0104 * k, 0.0135 * k, 0.0072 * k),
    );
    d = bs.sdSub(d, top_canal, 0.0014 * k);

    const hiatus = bs.sdEllipsoid(
        p,
        Vec3.init(0.0, c.curveY(0.89), c.curveZ(0.89) - 0.0092 * k),
        Vec3.init(0.0060 * k, 0.0150 * k, 0.0074 * k),
    );
    d = bs.sdSub(d, hiatus, 0.0012 * k);

    const coc_a = Vec3.init(0.0, c.curveY(0.95), c.curveZ(0.95));
    const coc_m = Vec3.init(0.0, c.curveY(1.12), c.curveZ(1.12));
    const coc_b = Vec3.init(0.0, c.curveY(1.27), c.curveZ(1.27));
    const coc_core1 = bs.sdFlatCapsule(p, coc_a, coc_m, Vec3.init(0.0, 0.0, 1.0), 0.0085 * k, 0.0052 * k, 0.0038 * k, 0.0029 * k);
    const coc_core2 = bs.sdFlatCapsule(p, coc_m, coc_b, Vec3.init(0.0, 0.0, 1.0), 0.0052 * k, 0.0024 * k, 0.0029 * k, 0.0018 * k);
    d = bs.smin(d, bs.smin(coc_core1, coc_core2, 0.0018 * k), 0.0018 * k);

    const coc_us = [4]f32{ 1.04, 1.11, 1.18, 1.25 };
    const coc_ws = [4]f32{ 0.0118, 0.0080, 0.0054, 0.0032 };
    const coc_hs = [4]f32{ 0.0044, 0.0037, 0.0032, 0.0027 };
    const coc_zs = [4]f32{ 0.0044, 0.0036, 0.0030, 0.0023 };
    for (0..4) |ci| {
        const cu = coc_us[ci];
        const seg = bs.sdEllipsoid(
            p,
            Vec3.init(0.0, c.curveY(cu), c.curveZ(cu)),
            Vec3.init(coc_ws[ci] * k, coc_hs[ci] * k, coc_zs[ci] * k),
        );
        d = bs.smin(d, seg, 0.0014 * k);
    }
    const c_cornu = bs.sdCapsule(
        ps,
        Vec3.init(0.0062 * k, c.curveY(1.04), c.curveZ(1.04) - 0.0032 * k),
        Vec3.init(0.0060 * k, c.curveY(0.96), c.curveZ(0.96) - 0.0048 * k),
        0.0023 * k,
    );
    d = bs.smin(d, c_cornu, 0.0014 * k);

    return d;
}

const SternumCtx = struct {
    y_top: f32,
    y_louis: f32,
    y_xiph_base: f32,
    y_xiph_tip: f32,
    z_top: f32,
    z_louis: f32,
    z_mid: f32,
    z_xiph_base: f32,
    z_xiph_tip: f32,
    notch_y: [7]f32,
    notch_x: [7]f32,
    notch_z: [7]f32,
    sex: f32,
    k: f32,
    male_bone: f32,

    fn widthScale(self: SternumCtx) f32 {
        return self.k * self.male_bone * (0.88 + 0.14 * self.sex);
    }

    fn evalZ(self: SternumCtx, y: f32) f32 {
        if (y >= self.y_louis) {
            const t = clamp01((self.y_top - y) / @max(self.y_top - self.y_louis, 0.01));
            return lerp(self.z_top, self.z_louis, t);
        } else if (y >= self.y_xiph_base) {
            const t = clamp01((self.y_louis - y) / @max(self.y_louis - self.y_xiph_base, 0.02));
            const om = 1.0 - t;
            return om * om * self.z_louis + 2.0 * om * t * (self.z_mid + 0.0014 * self.k) + t * t * self.z_xiph_base;
        } else {
            const t = clamp01((self.y_xiph_base - y) / @max(self.y_xiph_base - self.y_xiph_tip, 0.01));
            return lerp(self.z_xiph_base - 0.0024 * self.k, self.z_xiph_tip, t);
        }
    }

    fn halfWidth(self: SternumCtx, y: f32) f32 {
        const s = self.widthScale();
        if (y >= self.y_louis) {
            const t = clamp01((self.y_top - y) / @max(self.y_top - self.y_louis, 0.01));
            if (t < 0.28) {
                return lerp(0.0256 * s, 0.0326 * s, t / 0.28);
            } else {
                const t2 = (t - 0.28) / 0.72;
                return lerp(0.0326 * s, 0.0160 * s, std.math.pow(f32, t2, 0.90));
            }
        } else if (y >= self.y_xiph_base) {
            const t = clamp01((self.y_louis - y) / @max(self.y_louis - self.y_xiph_base, 0.02));
            const lower_flare = (0.0052 + 0.0022 * self.sex) * s * @sin(std.math.pow(f32, t, 1.16) * std.math.pi);
            const base = lerp(0.0160 * s, 0.0118 * s, t);
            return base + lower_flare;
        } else {
            const t = clamp01((self.y_xiph_base - y) / @max(self.y_xiph_base - self.y_xiph_tip, 0.01));
            const neck_pinch = 1.0 - 0.14 * @exp(-std.math.pow(f32, (t - 0.12) / 0.14, 2.0));
            const leaf = 1.0 + 0.12 * @exp(-std.math.pow(f32, (t - 0.40) / 0.22, 2.0));
            return lerp(0.0080 * s, 0.0019 * s, std.math.pow(f32, t, 0.88)) * neck_pinch * leaf;
        }
    }
};

const ChestXform = struct {
    atlas: *const LandmarkAtlas,
    fn map(self: ChestXform, lp: Vec3) Vec3 {
        return self.atlas.pt(.chest, lp);
    }
};

fn evalSternumSdf(c: SternumCtx, p: Vec3) f32 {
    const k = c.k;
    const s = c.widthScale();
    const ax = @abs(p.x);
    const ps = Vec3.init(ax, p.y, p.z);

    const y_m = std.math.clamp(p.y, c.y_louis, c.y_top);
    const zm = c.evalZ(y_m);
    const wm = c.halfWidth(y_m);
    const lat_m = clamp01(ax / @max(wm, 0.004));
    const tm = (0.0046 + 0.0005 * c.sex) * k * (0.94 + 0.12 * lat_m * lat_m - 0.18 * std.math.pow(f32, lat_m, 4.0));
    var d_man = blk: {
        const dx = ax - wm;
        const dy = @max(p.y - c.y_top, c.y_louis - p.y);
        const dz = @abs(p.z - zm) - tm;
        const ox = @max(dx, 0.0);
        const oy = @max(dy, 0.0);
        const oz = @max(dz, 0.0);
        break :blk @sqrt(ox * ox + oy * oy + oz * oz) + @min(@max(dx, @max(dy, dz)), 0.0) - 0.0009 * k;
    };

    const jug_cut = bs.sdEllipsoid(
        p,
        Vec3.init(0.0, c.y_top + 0.0040 * k, c.z_top),
        Vec3.init(0.0112 * s, 0.0120 * k, 0.028 * k),
    );
    d_man = bs.sdSub(d_man, jug_cut, 0.0014 * k);

    const clav_ang: f32 = 0.56;
    const c_ux = Vec3.init(@cos(clav_ang), @sin(clav_ang), 0.0);
    const c_uy = Vec3.init(-@sin(clav_ang), @cos(clav_ang), 0.0);
    const c_uz = Vec3.init(0.0, 0.0, 1.0);
    const clav_x_notch = 0.0226 * s;
    const clav_cut = bs.sdEllipsoidFrame(
        ps,
        Vec3.init(clav_x_notch, c.y_top + 0.0022 * k, c.z_top + 0.0004 * k),
        c_ux,
        c_uy,
        c_uz,
        Vec3.init(0.0086 * s, 0.0062 * k, 0.022 * k),
    );
    d_man = bs.sdSub(d_man, clav_cut, 0.0014 * k);

    const man_mid_y = lerp(c.y_top, c.y_louis, 0.56);
    const man_hollow = bs.sdEllipsoid(
        p,
        Vec3.init(0.0, man_mid_y, c.evalZ(man_mid_y) + tm + 0.0065 * k),
        Vec3.init(0.0135 * s, (c.y_top - c.y_louis) * 0.34, 0.0074 * k),
    );
    d_man = bs.sdSub(d_man, man_hollow, 0.0012 * k);

    const y_b = std.math.clamp(p.y, c.y_xiph_base, c.y_louis);
    const zb = c.evalZ(y_b);
    const wb = c.halfWidth(y_b);
    const lat_b = clamp01(ax / @max(wb, 0.004));
    const tb = (0.0036 + 0.0004 * c.sex) * k * (0.90 + 0.16 * lat_b * lat_b - 0.16 * std.math.pow(f32, lat_b, 4.0));
    var d_body = blk: {
        const dx = ax - wb;
        const dy = @max(p.y - c.y_louis, c.y_xiph_base - p.y);
        const dz = @abs(p.z - zb) - tb;
        const ox = @max(dx, 0.0);
        const oy = @max(dy, 0.0);
        const oz = @max(dz, 0.0);
        break :blk @sqrt(ox * ox + oy * oy + oz * oz) + @min(@max(dx, @max(dy, dz)), 0.0) - 0.0008 * k;
    };

    for (2..5) |ri| {
        const ry = c.notch_y[ri];
        const rz = c.evalZ(ry) + tb + 0.0007 * k;
        const rw = c.halfWidth(ry) * 0.86;
        const ridge = bs.sdCapsule(p, Vec3.init(-rw, ry, rz), Vec3.init(rw, ry, rz), 0.0015 * k);
        d_body = bs.smin(d_body, ridge, 0.0008 * k);
        const groove = bs.sdCapsule(p, Vec3.init(-rw * 0.94, ry + 0.0021 * k, rz + 0.0011 * k), Vec3.init(rw * 0.94, ry + 0.0021 * k, rz + 0.0011 * k), 0.0014 * k);
        d_body = bs.sdSub(d_body, groove, 0.0006 * k);
    }

    var d = bs.smin(d_man, d_body, 0.0008 * k);
    const louis_hw = c.halfWidth(c.y_louis) * 0.98;
    const louis_ridge = bs.sdCapsule(
        p,
        Vec3.init(-louis_hw, c.y_louis - 0.0006 * k, c.z_louis + 0.0046 * k),
        Vec3.init(louis_hw, c.y_louis - 0.0006 * k, c.z_louis + 0.0046 * k),
        0.0022 * k,
    );
    d = bs.smin(d, louis_ridge, 0.0009 * k);
    const louis_seam = bs.sdCapsule(
        p,
        Vec3.init(-(louis_hw + 0.002 * k), c.y_louis + 0.0023 * k, c.z_louis + 0.0056 * k),
        Vec3.init(louis_hw + 0.002 * k, c.y_louis + 0.0023 * k, c.z_louis + 0.0056 * k),
        0.0018 * k,
    );
    d = bs.sdSub(d, louis_seam, 0.0006 * k);

    const y_x = std.math.clamp(p.y, c.y_xiph_tip, c.y_xiph_base);
    const zx = c.evalZ(y_x);
    const wx = c.halfWidth(y_x);
    const tx = 0.0018 * k;
    const d_xiph = blk: {
        const dx = ax - wx;
        const dy = @max(p.y - (c.y_xiph_base + 0.0015 * k), c.y_xiph_tip - p.y);
        const dz = @abs(p.z - zx) - tx;
        const ox = @max(dx, 0.0);
        const oy = @max(dy, 0.0);
        const oz = @max(dz, 0.0);
        break :blk @sqrt(ox * ox + oy * oy + oz * oz) + @min(@max(dx, @max(dy, dz)), 0.0) - 0.0007 * k;
    };
    d = bs.smin(d, d_xiph, 0.0007 * k);
    const xiph_hw = c.halfWidth(c.y_xiph_base) * 1.02;
    const xiph_seam = bs.sdCapsule(
        p,
        Vec3.init(-xiph_hw, c.y_xiph_base + 0.0005 * k, c.z_xiph_base + 0.0042 * k),
        Vec3.init(xiph_hw, c.y_xiph_base + 0.0005 * k, c.z_xiph_base + 0.0042 * k),
        0.0017 * k,
    );
    d = bs.sdSub(d, xiph_seam, 0.0006 * k);

    for (0..7) |ri| {
        const ny = c.notch_y[ri];
        const nx_edge = c.notch_x[ri] + 0.0010 * k;
        const nz = c.notch_z[ri];
        const nr = (if (ri == 0) @as(f32, 0.0054) else if (ri == 6) @as(f32, 0.0044) else 0.0049) * k;
        const notch = bs.sdEllipsoid(ps, Vec3.init(nx_edge, ny, nz), Vec3.init(nr * 1.05, nr * 0.94, 0.018 * k));
        d = bs.sdSub(d, notch, 0.0006 * k);
    }

    return d;
}

const RibProfCtx = struct {
    rib_idx: usize,
    side: f32,
    sex: f32,
    k: f32,
    male_bone: f32,
    ccj_t: f32,

    fn profile(self: RibProfCtx, t: f32, theta: f32) [2]f32 {
        const sex_rib = 0.92 + 0.13 * self.sex;
        const k = self.k * sex_rib * (0.96 + 0.08 * (self.male_bone - 1.0) * 5.0);
        const c = @cos(theta);
        const s = @sin(theta);
        const is_floating = self.rib_idx >= 10;
        const t_ccj = std.math.clamp(self.ccj_t, 0.58, 0.85);

        const out_c = c * self.side;

        if (self.rib_idx == 0) {
            var r_horiz = 0.0072 * k;
            var r_vert = 0.0029 * k;
            if (t < 0.09) {
                const f = 1.0 - t / 0.09;
                r_horiz = lerp(0.0054 * k, 0.0058 * k, f);
                r_vert = lerp(0.0032 * k, 0.0044 * k, f);
            } else if (t < 0.24) {
                const tub = @exp(-std.math.pow(f32, (t - 0.16) / 0.045, 2.0));
                r_horiz += 0.0016 * k * tub;
                r_vert += 0.0008 * k * tub;
            } else if (t > t_ccj) {
                const ct = clamp01((t - t_ccj) / @max(1.0 - t_ccj, 0.05));
                r_horiz = lerp(r_horiz, 0.0050 * k, ct);
                r_vert = lerp(r_vert, 0.0046 * k, ct);
            }
            return .{ c * r_horiz, s * r_vert };
        }

        var r_thin = (if (is_floating) @as(f32, 0.0023) else 0.0029) * k;
        var r_tall = (if (is_floating) @as(f32, 0.0055) else if (self.rib_idx == 1) @as(f32, 0.0066) else 0.0079) * k;

        if (self.rib_idx >= 3 and self.rib_idx <= 7) {
            r_tall *= 1.12;
        } else if (self.rib_idx == 11) {
            r_tall *= 0.88;
        }

        var u_shift: f32 = 0.0;
        if (t < 0.07) {
            const hf = 1.0 - t / 0.07;
            r_thin = lerp(r_thin * 1.15, 0.0046 * k, hf);
            r_tall = lerp(r_tall * 0.76, 0.0054 * k, hf);
        } else if (t < 0.14) {
            const nf = @sin(((t - 0.07) / 0.07) * std.math.pi);
            r_thin = lerp(r_thin * 1.10, 0.0030 * k, nf);
            r_tall = lerp(r_tall * 0.78, r_tall * 0.70, nf);
        } else if (!is_floating and t < 0.23) {
            const tub = @exp(-std.math.pow(f32, (t - 0.165) / 0.032, 2.0));
            r_thin += 0.0016 * k * tub;
            r_tall += 0.0010 * k * tub;
            u_shift = self.side * 0.0014 * k * tub;
        } else if (!is_floating and t > t_ccj - 0.06) {
            const ccj = @exp(-std.math.pow(f32, (t - t_ccj) / 0.028, 2.0));
            const ct = clamp01((t - t_ccj) / @max(1.0 - t_ccj, 0.05));
            r_thin = lerp(r_thin, 0.0035 * k, ct) + 0.00060 * k * ccj;
            r_tall = lerp(r_tall, 0.0056 * k, ct) + 0.00060 * k * ccj;
            if (self.rib_idx >= 7) {
                const fuse_t = bs.smoothstep(0.42, 1.0, ct);
                r_thin *= lerp(1.0, 0.76, fuse_t);
                r_tall *= lerp(1.0, 0.74, fuse_t);
            }
        } else if (is_floating and t > 0.58) {
            const ft = clamp01((t - 0.58) / 0.42);
            r_thin *= lerp(1.0, 0.68, ft);
            r_tall *= lerp(1.0, 0.62, ft);
        }

        const squircle = 1.0 + 0.11 * (c * c) * (s * s);
        var ru = c * r_thin * squircle;
        const rv = s * r_tall * squircle;

        if (t > 0.20 and t < t_ccj and out_c < 0.0 and s < 0.0) {
            const shaft_w = bs.smoothstep(0.20, 0.30, t) * (1.0 - bs.smoothstep(t_ccj - 0.08, t_ccj, t));
            const groove = (-out_c) * (-s) * shaft_w;
            ru += self.side * (0.0018 * k * groove);
        }
        if (s < -0.3) {
            ru *= 0.76;
        }

        const twist_rad: f32 = if (self.rib_idx == 1)
            -self.side * 0.58
        else
            -self.side * (0.18 + 0.02 * @as(f32, @floatFromInt(self.rib_idx)));
        const ct_w = @cos(twist_rad);
        const st_w = @sin(twist_rad);
        const u_rot = ru * ct_w - rv * st_w + u_shift;
        const v_rot = ru * st_w + rv * ct_w;

        return .{ u_rot, v_rot };
    }
};

pub fn build(mesh: *QuadMesh, scene: *AnatomyScene, atlas: *const LandmarkAtlas, anchors: ?*ba.OsteoAnchors) !void {
    const sp = atlas.sp;
    const k = sp.height / 1.629;
    const male_bone = (1.0 + 0.14 * sp.sex) * std.math.clamp(sp.bone_params.robustness, 0.65, 1.50);

    const y_c1 = @import("skull.zig").basionY(sp) - 0.005 * sp.head_h;
    const y_t1 = sp.y_clavicle + (0.032 - 0.012 * sp.stylize_anime) * k;
    const y_t12 = sp.y_waist + 0.048 * k;
    const y_l5 = sp.y_iliac + 0.005 * k;

    var vert_pos: [24]Vec3 = undefined;
    var verts: [24]VertLevel = undefined;

    var ys: [24]f32 = undefined;
    for (0..24) |i| {
        if (i < 7) {
            const t = @as(f32, @floatFromInt(i)) / 7.0;
            const t_y = 0.88 * t + 0.12 * t * t;
            ys[i] = lerp(y_c1, y_t1, t_y);
        } else if (i < 19) {
            const ti = i - 7;
            const t = @as(f32, @floatFromInt(ti)) / 11.0;
            const t_y = 0.80 * t + 0.20 * t * t;
            ys[i] = lerp(y_t1, y_t12, t_y);
        } else {
            const li = i - 19;
            const t = @as(f32, @floatFromInt(li + 1)) / 5.0;
            const t_y = 0.94 * t + 0.06 * t * t;
            ys[i] = lerp(y_t12, y_l5, t_y);
        }
    }

    const lord_amp = std.math.clamp(sp.lumbar_curve / 0.018, 0.35, 1.85);
    const lord_sex = 1.0 + 0.18 * (1.0 - sp.sex);
    const z_c1: f32 = (-0.022 + 0.008 * sp.stylize_anime) * k;
    const z_c4: f32 = (-0.011 + 0.005 * sp.stylize_anime) * k;
    const z_t1: f32 = (-0.027 + 0.007 * sp.stylize_anime) * k;
    const z_t7: f32 = -sp.chest_rz * 0.42;
    const z_t12: f32 = -sp.waist_rz * 0.14 + 0.0025 * k * lord_amp;
    const z_l3: f32 = (0.0115 * lord_amp * lord_sex) * k + sp.waist_rz * 0.022;
    const z_l5: f32 = -sp.hip_rz_back * lerp(0.130, 0.110, sp.sex);

    const s_c1: f32 = 0.30;
    const s_c4: f32 = 0.0;
    const s_t1: f32 = -0.34;
    const s_t7: f32 = 0.0;
    const s_t12: f32 = 0.32;
    const s_l3: f32 = 0.0;
    const s_l5: f32 = -(0.38 + 0.06 * (1.0 - sp.sex));

    for (0..24) |i| {
        const y = ys[i];
        var z: f32 = 0.0;
        if (i <= 3) {
            const dy = @max(ys[0] - ys[3], 1e-4);
            const u = clamp01((ys[0] - y) / dy);
            z = hermite(z_c1, s_c1 * dy, z_c4, s_c4 * dy, u);
        } else if (i <= 7) {
            const dy = @max(ys[3] - ys[7], 1e-4);
            const u = clamp01((ys[3] - y) / dy);
            z = hermite(z_c4, s_c4 * dy, z_t1, s_t1 * dy, u);
        } else if (i <= 13) {
            const dy = @max(ys[7] - ys[13], 1e-4);
            const u = clamp01((ys[7] - y) / dy);
            z = hermite(z_t1, s_t1 * dy, z_t7, s_t7 * dy, u);
        } else if (i <= 18) {
            const dy = @max(ys[13] - ys[18], 1e-4);
            const u = clamp01((ys[13] - y) / dy);
            z = hermite(z_t7, s_t7 * dy, z_t12, s_t12 * dy, u);
        } else if (i <= 21) {
            const dy = @max(ys[18] - ys[21], 1e-4);
            const u = clamp01((ys[18] - y) / dy);
            z = hermite(z_t12, s_t12 * dy, z_l3, s_l3 * dy, u);
        } else {
            const dy = @max(ys[21] - ys[23], 1e-4);
            const u = clamp01((ys[21] - y) / dy);
            z = hermite(z_l3, s_l3 * dy, z_l5, s_l5 * dy, u);
        }
        vert_pos[i] = Vec3.init(0.0, y, z);
    }

    var thor_tp_tip_l: [12]Vec3 = undefined;

    for (0..24) |i| {
        const up_raw = if (i == 0)
            vert_pos[0].sub(vert_pos[1])
        else if (i == 23)
            Vec3.init(0.0, 1.0, -s_l5 * 0.88)
        else
            vert_pos[i - 1].sub(vert_pos[i + 1]);

        const uy = up_raw.norm();
        const ux = Vec3.init(1.0, 0.0, 0.0);
        const uz = ux.cross(uy).norm();

        const pitch = if (i == 0)
            vecLen(vert_pos[0].sub(vert_pos[1]))
        else if (i == 23)
            vecLen(vert_pos[22].sub(vert_pos[23]))
        else
            0.5 * (vecLen(vert_pos[i - 1].sub(vert_pos[i])) + vecLen(vert_pos[i].sub(vert_pos[i + 1])));

        const bone: Bone = if (i < 7)
            .neck
        else if (i < 14)
            .chest
        else if (i < 19)
            .spine_mid
        else
            .spine_low;

        var v: VertLevel = .{
            .idx = i,
            .pos = vert_pos[i],
            .ux = ux,
            .uy = uy,
            .uz = uz,
            .bone = bone,
            .body_rx = 0,
            .body_hy = 0,
            .body_rz = 0,
            .body_wedge = 0,
            .canal_rx = 0,
            .canal_rz = 0,
            .tp_x = 0,
            .tp_y = 0,
            .tp_z = 0,
            .tp_rad = 0,
            .sp_len_z = 0,
            .sp_drop_y = 0,
            .sp_w = 0,
            .sp_h = 0,
            .k = k,
            .male_bone = male_bone,
        };

        if (i < 7) {
            const ct = @as(f32, @floatFromInt(i)) / 6.0;
            const neck_lat_k = std.math.clamp(sp.neck_rx / (0.0405 * k), 0.72, 1.18);
            const neck_ap_k = std.math.clamp(sp.neck_rz / (0.0435 * k), 0.74, 1.18);
            v.body_rx = lerp(0.0104, 0.0146, ct) * k * neck_lat_k;
            v.body_rz = lerp(0.0084, 0.0112, ct) * k * neck_ap_k;
            v.body_hy = @min(pitch * 0.392, 0.0068 * k);
            v.canal_rx = lerp(0.0100, 0.0092, ct) * k * (0.85 + 0.15 * neck_lat_k);
            v.canal_rz = lerp(0.0082, 0.0074, ct) * k * (0.85 + 0.15 * neck_ap_k);
            v.tp_x = (if (i == 0) @as(f32, 0.0258) else if (i == 6) @as(f32, 0.0256) else lerp(0.0196, 0.0228, ct)) * k * neck_lat_k;
            v.tp_y = -0.001 * k;
            v.tp_z = (if (i == 6) @as(f32, -0.0055) else -0.0020) * k * neck_ap_k;
            v.tp_rad = 0.0032 * k * neck_lat_k;
            v.sp_len_z = (if (i == 6) @as(f32, 0.0246) else if (i == 5) @as(f32, 0.0178) else if (i == 1) @as(f32, 0.0158) else lerp(0.0114, 0.0148, ct)) * k * neck_ap_k;
            v.sp_drop_y = (if (i == 6) @as(f32, 0.0064) else if (i == 1) @as(f32, 0.0074) else lerp(0.0058, 0.0068, ct)) * k;
            v.sp_w = (if (i == 6) @as(f32, 0.0036) else 0.0030) * k * neck_lat_k;
            v.sp_h = (if (i == 1) @as(f32, 0.0044) else 0.0037) * k;
        } else if (i < 19) {
            const tt = @as(f32, @floatFromInt(i - 7)) / 11.0;
            const ti = i - 7;
            v.body_rx = lerp(0.0150, 0.0222, tt) * k * male_bone;
            v.body_rz = lerp(0.0116, 0.0170, tt) * k * male_bone;
            v.body_hy = pitch * 0.395;
            v.canal_rx = 0.0084 * k;
            v.canal_rz = 0.0078 * k;

            const arch_bulge = @sin(tt * std.math.pi);
            const t_tp_scale: f32 = if (ti == 11) 0.58 else if (ti == 10) 0.76 else (1.0 + 0.14 * arch_bulge);
            v.tp_x = 0.0298 * t_tp_scale * k * male_bone;
            v.tp_y = lerp(0.0035, 0.0015, tt) * k;
            v.tp_z = -(v.body_rz + v.canal_rz * 1.32 + 0.0042 * (1.0 - 0.35 * tt) * k);
            v.tp_rad = (if (ti >= 10) @as(f32, 0.0036) else 0.0043) * k * male_bone;

            const ap_k = @min(k, sp.chest_rz / 0.098);
            const shingle = @exp(-std.math.pow(f32, (tt - 0.46) / 0.31, 2.0));
            v.sp_len_z = (0.0168 + 0.0072 * shingle) * ap_k * male_bone;
            v.sp_drop_y = (0.009 + 0.0235 * shingle) * k;
            if (ti == 10) {
                v.sp_drop_y *= 0.56;
                v.sp_len_z *= 0.94;
            } else if (ti == 11) {
                v.sp_drop_y *= 0.34;
                v.sp_len_z *= 0.90;
            }
            v.sp_w = lerp(0.0029, 0.0036, tt) * k * male_bone;
            v.sp_h = lerp(0.0042, 0.0066, tt) * k;

            const tp_local = Vec3.init(v.tp_x, v.tp_y, v.tp_z);
            thor_tp_tip_l[ti] = v.pos.add(ux.mul(tp_local.x)).add(uy.mul(tp_local.y)).add(uz.mul(tp_local.z));
        } else {
            const lt = @as(f32, @floatFromInt(i - 19)) / 4.0;
            const li = i - 19;
            v.body_rx = lerp(0.0230, 0.0274, lt) * k * male_bone;
            v.body_rz = lerp(0.0174, 0.0200, lt) * k * male_bone;
            v.body_hy = pitch * 0.402;
            v.body_wedge = if (li == 4) 0.16 else if (li == 3) 0.08 else 0.03;
            v.canal_rx = lerp(0.0094, 0.0108, lt) * k;
            v.canal_rz = 0.0082 * k;
            const wing_w = [5]f32{ 0.034, 0.038, 0.043, 0.039, 0.037 };
            v.tp_x = wing_w[li] * k * male_bone;
            v.tp_y = 0.0015 * k;
            v.tp_z = -(v.body_rz + v.canal_rz * 0.95);
            v.tp_rad = (if (li == 4) @as(f32, 0.0052) else 0.0042) * k * male_bone;
            v.sp_len_z = (if (li == 4) @as(f32, 0.0168) else lerp(0.0226, 0.0205, lt)) * k * male_bone;
            v.sp_drop_y = (if (li == 4) @as(f32, 0.0046) else lerp(0.0032, 0.0024, lt)) * k;
            v.sp_w = 0.0036 * k * male_bone;
            v.sp_h = (if (li == 4) @as(f32, 0.0062) else lerp(0.0078, 0.0072, lt)) * k;
        }

        verts[i] = v;

        const pad = 0.0065 * k;
        const max_x = @max(v.tp_x, v.body_rx) + pad;
        const max_y = (if (i == 1) v.body_hy + 0.016 * k else v.body_hy * 1.55) + pad;
        const min_y = -@max(v.body_hy * 1.55, v.sp_drop_y + v.sp_h + 0.004 * k) - pad;
        const max_z = v.body_rz + pad;
        const min_z = -(v.body_rz + v.canal_rz * 2.2 + v.sp_len_z + 0.006 * k) - pad;

        const nx: usize = if (i < 7) 19 else if (i < 19) 20 else 23;
        const ny: usize = if (i < 7) 13 else if (i < 19) 16 else 16;
        const nz: usize = if (i < 7) 19 else if (i < 19) 20 else 23;

        const v_vert_start = mesh.verts.items.len;
        try bs.extractSdfMesh(
            mesh.gpa,
            mesh,
            Vec3.init(-max_x, min_y, min_z),
            Vec3.init(max_x, max_y, max_z),
            nx,
            ny,
            nz,
            v,
            evalVertebraSdf,
            VertXform{ .atlas = atlas, .v = v },
            VertXform.map,
            2,
            false,
            .bone,
        );
        const v_pid: u8 = @intFromEnum(if (i < 7) spec.AnatPart.head_neck else spec.AnatPart.torso);
        for (mesh.verts.items[v_vert_start..]) |*mv| {
            mv.bones[0] = v_pid;
            mv.bones[1] = v_pid;
        }

        if (anchors) |anc| {
            anc.vert_body[i] = atlas.pt(v.bone, v.pos);
            const sp_local = if (i == 0)
                Vec3.init(0.0, -0.0005 * k, -0.020 * k)
            else
                Vec3.init(0.0, -v.sp_drop_y, -(v.body_rz + v.canal_rz * 2.0 + v.sp_len_z));
            const sp_bind = v.pos.add(v.uy.mul(sp_local.y)).add(v.uz.mul(sp_local.z));
            anc.spinous[i] = atlas.pt(v.bone, sp_bind);
            for ([2]f32{ 1.0, -1.0 }) |side| {
                const si = ba.sideIdx(side);
                const tp_bind = v.pos.add(v.ux.mul(side * v.tp_x)).add(v.uy.mul(v.tp_y)).add(v.uz.mul(v.tp_z));
                anc.transverse[si][i] = atlas.pt(v.bone, tp_bind);
            }
        }
    }

    for (1..23) |i| {
        const v_sup = verts[i];
        const v_inf = verts[i + 1];
        const embed = 0.0018 * k;
        const p_top_bind = v_sup.pos.sub(v_sup.uy.mul(@max(v_sup.body_hy - embed, 0.001 * k)));
        const p_bot_bind = v_inf.pos.add(v_inf.uy.mul(@max(v_inf.body_hy - embed, 0.001 * k)));
        const p_top = atlas.pt(v_sup.bone, p_top_bind);
        const p_bot = atlas.pt(v_inf.bone, p_bot_bind);
        const top_ux = atlas.pt(v_sup.bone, p_top_bind.add(v_sup.ux.mul(0.01))).sub(p_top).norm();
        const top_uz = atlas.pt(v_sup.bone, p_top_bind.add(v_sup.uz.mul(0.01))).sub(p_top).norm();
        const bot_ux = atlas.pt(v_inf.bone, p_bot_bind.add(v_inf.ux.mul(0.01))).sub(p_bot).norm();
        const bot_uz = atlas.pt(v_inf.bone, p_bot_bind.add(v_inf.uz.mul(0.01))).sub(p_bot).norm();
        const kidney: f32 = if (i >= 18) 0.22 else if (i < 6) 0.14 else 0.04;
        const pid: u8 = @intFromEnum(if (i < 6) spec.AnatPart.head_neck else spec.AnatPart.torso);
        try addIntervertebralDisc(
            mesh,
            p_bot,
            bot_ux,
            bot_uz,
            v_inf.body_rx,
            v_inf.body_rz,
            p_top,
            top_ux,
            top_uz,
            v_sup.body_rx,
            v_sup.body_rz,
            kidney,
            pid,
        );
    }

    const v_l5 = verts[23];
    const l5_bot_bind = v_l5.pos.sub(v_l5.uy.mul(v_l5.body_hy));
    const sac_gap = 0.0068 * k;
    const sac_y_top = l5_bot_bind.y - sac_gap;
    const sac_z_top = l5_bot_bind.z + s_l5 * sac_gap - 0.0042 * k;
    const sac_y_apex = sp.y_crotch + lerp(0.024, 0.018, sp.sex) * k;
    const tilt_bias = (sp.pelvis_tilt_deg - 6.0) * (std.math.pi / 180.0) * 0.45;
    const prom_tilt = std.math.atan(-s_l5) + 0.14 + tilt_bias;

    const sac_ctx = SacrumCtx{
        .y_top = sac_y_top,
        .y_apex = sac_y_apex,
        .z_top = sac_z_top,
        .z_mid = -sp.hip_rz_back * 0.62,
        .z_apex = -sp.hip_rz_back * 0.43,
        .w_top = (0.0585 - 0.0060 * sp.sex) * k,
        .prom_tilt = prom_tilt,
        .sex = sp.sex,
        .k = k,
        .male_bone = male_bone,
    };

    const sac_pad = 0.016 * k;
    const sac_bmin = Vec3.init(
        -(sac_ctx.w_top * 1.08 + sac_pad),
        sac_ctx.curveY(1.40) - sac_pad,
        sac_ctx.z_mid - 0.032 * k,
    );
    const sac_bmax = Vec3.init(
        sac_ctx.w_top * 1.08 + sac_pad,
        sac_ctx.y_top + 0.022 * k,
        @max(sac_ctx.z_top, sac_ctx.curveZ(1.34)) + 0.028 * k,
    );

    try bs.extractSdfMesh(
        mesh.gpa,
        mesh,
        sac_bmin,
        sac_bmax,
        42,
        50,
        28,
        sac_ctx,
        evalSacrumSdf,
        PelvisXform{ .atlas = atlas },
        PelvisXform.map,
        2,
        false,
        .bone,
    );

    {
        const p_top_bind = v_l5.pos.sub(v_l5.uy.mul(@max(v_l5.body_hy - 0.0020 * k, 0.001 * k)));
        const p_top = atlas.pt(.spine_low, p_top_bind);
        const top_ux = atlas.pt(.spine_low, p_top_bind.add(v_l5.ux.mul(0.01))).sub(p_top).norm();
        const top_uz = atlas.pt(.spine_low, p_top_bind.add(v_l5.uz.mul(0.01))).sub(p_top).norm();

        const ct_p = @cos(prom_tilt);
        const st_p = @sin(prom_tilt);
        const s1_uz_b = Vec3.init(0.0, -st_p, ct_p);
        const s1_ux_b = Vec3.init(1.0, 0.0, 0.0);
        const p_bot_bind = Vec3.init(0.0, sac_y_top - 0.0012 * k, sac_z_top + 0.0028 * k);
        const p_bot = atlas.pt(.pelvis, p_bot_bind);
        const bot_ux = atlas.pt(.pelvis, p_bot_bind.add(s1_ux_b.mul(0.01))).sub(p_bot).norm();
        const bot_uz = atlas.pt(.pelvis, p_bot_bind.add(s1_uz_b.mul(0.01))).sub(p_bot).norm();

        try addIntervertebralDisc(
            mesh,
            p_bot,
            bot_ux,
            bot_uz,
            0.0245 * k * male_bone,
            0.0165 * k * male_bone,
            p_top,
            top_ux,
            top_uz,
            v_l5.body_rx,
            v_l5.body_rz,
            0.18,
            @intFromEnum(spec.AnatPart.torso),
        );
    }

    const torso_h = @max(sp.y_clavicle - sp.y_underbust, 0.14);
    const st_y_top = sp.y_clavicle - 0.001 * k;
    const st_y_louis = st_y_top - torso_h * lerp(0.240, 0.216, sp.sex);
    const st_y_xiph_base = st_y_top - torso_h * lerp(0.752, 0.788, sp.sex);
    const st_y_xiph_tip = st_y_xiph_base - torso_h * lerp(0.132, 0.148, sp.sex);

    const st_z_top = sp.sternumTopZ();
    const st_z_louis = sp.chest_rz * 0.83;
    const st_z_mid = sp.chest_rz * 0.93;
    const st_z_xiph_base = sp.chest_rz * 0.91;
    const st_z_xiph_tip = sp.chest_rz * 0.855;

    var st_ctx = SternumCtx{
        .y_top = st_y_top,
        .y_louis = st_y_louis,
        .y_xiph_base = st_y_xiph_base,
        .y_xiph_tip = st_y_xiph_tip,
        .z_top = st_z_top,
        .z_louis = st_z_louis,
        .z_mid = st_z_mid,
        .z_xiph_base = st_z_xiph_base,
        .z_xiph_tip = st_z_xiph_tip,
        .notch_y = undefined,
        .notch_x = undefined,
        .notch_z = undefined,
        .sex = sp.sex,
        .k = k,
        .male_bone = male_bone,
    };

    const body_h = st_y_louis - st_y_xiph_base;
    const notch_ys = [7]f32{
        lerp(st_y_top, st_y_louis, 0.28),
        st_y_louis,
        st_y_louis - body_h * 0.24,
        st_y_louis - body_h * 0.48,
        st_y_louis - body_h * 0.70,
        st_y_louis - body_h * 0.86,
        st_y_xiph_base + 0.002 * k,
    };
    for (0..7) |ri| {
        st_ctx.notch_y[ri] = notch_ys[ri];
        st_ctx.notch_x[ri] = st_ctx.halfWidth(notch_ys[ri]);
        st_ctx.notch_z[ri] = st_ctx.evalZ(notch_ys[ri]);
    }

    const st_pad = 0.007 * k;
    const st_max_x = 0.036 * st_ctx.widthScale() + st_pad;
    const st_bmin = Vec3.init(-st_max_x, st_y_xiph_tip - st_pad, st_z_top - 0.015 * k);
    const st_bmax = Vec3.init(st_max_x, st_y_top + 0.010 * k, st_z_mid + 0.017 * k);

    try bs.extractSdfMesh(
        mesh.gpa,
        mesh,
        st_bmin,
        st_bmax,
        38,
        74,
        26,
        st_ctx,
        evalSternumSdf,
        ChestXform{ .atlas = atlas },
        ChestXform.map,
        2,
        false,
        .bone,
    );

    const N_FULL: usize = 26;
    const N_FLOAT: usize = 18;
    var left_rib_bind: [10][N_FULL]Vec3 = undefined;

    const rib_w_k = (1.0 - 0.14 * sp.stylize_anime) * lerp(0.965, 1.020, sp.sex);
    const lower_taper = lerp(0.945, 1.035, sp.sex);
    const rib_rx = [12]f32{
        sp.chest_rx * 0.530 * rib_w_k,
        sp.chest_rx * 0.720 * rib_w_k,
        sp.chest_rx * 0.830 * rib_w_k,
        sp.chest_rx * 0.890 * rib_w_k,
        sp.chest_rx * 0.920 * rib_w_k,
        sp.chest_rx * 0.925 * rib_w_k,
        lerp(sp.chest_rx * 0.905, sp.waist_rx * 0.92, 0.24) * rib_w_k * lerp(1.0, lower_taper, 0.40),
        lerp(sp.chest_rx * 0.865, sp.waist_rx * 0.90, 0.46) * rib_w_k * lerp(1.0, lower_taper, 0.70),
        lerp(sp.chest_rx * 0.805, sp.waist_rx * 0.87, 0.66) * rib_w_k * lerp(1.0, lower_taper, 0.90),
        lerp(sp.chest_rx * 0.730, sp.waist_rx * 0.83, 0.82) * rib_w_k * lower_taper,
        sp.waist_rx * lerp(0.75, 0.80, sp.sex) * rib_w_k,
        sp.waist_rx * lerp(0.48, 0.52, sp.sex) * rib_w_k,
    };

    const ap_sex = lerp(0.975, 1.015, sp.sex);
    const rib_ant_z = [12]f32{
        st_z_top * 1.01,
        st_z_louis * 1.00,
        sp.chest_rz * 0.935 * ap_sex,
        sp.chest_rz * 0.968 * ap_sex,
        sp.chest_rz * 0.980 * ap_sex,
        sp.chest_rz * 0.978 * ap_sex,
        sp.chest_rz * 0.960 * ap_sex,
        lerp(sp.chest_rz * 0.925, sp.waist_rz * 0.94, 0.26) * ap_sex,
        lerp(sp.chest_rz * 0.870, sp.waist_rz * 0.90, 0.48) * ap_sex,
        lerp(sp.chest_rz * 0.800, sp.waist_rz * 0.84, 0.70) * ap_sex,
        sp.waist_rz * 0.24,
        -sp.waist_rz * 0.22,
    };

    const rib_post_extra = [12]f32{
        0.003, 0.007, 0.010, 0.012, 0.013, 0.013,
        0.012, 0.011, 0.010, 0.008, 0.006, 0.004,
    };

    const cage_h_k = std.math.clamp(torso_h / (0.215 * k), 0.72, 1.15);

    const obl_sex = lerp(1.045, 0.985, sp.sex) * cage_h_k;
    const rib_lat_drop = [12]f32{
        0.023, 0.036, 0.050, 0.062, 0.072, 0.080,
        0.086, 0.088, 0.084, 0.074, 0.054, 0.032,
    };

    const arch_p0 = Vec3.init(st_ctx.notch_x[6] - 0.0016 * k, st_ctx.notch_y[6], st_ctx.notch_z[6]);
    const iliac_clearance_y = sp.y_iliac + (0.074 + 0.018 * sp.sex) * k * (1.0 - 0.22 * sp.stylize_anime);
    const arch_p1_y_raw = st_ctx.notch_y[6] - lerp(0.136, 0.128, sp.sex) * cage_h_k * k;
    const arch_p1 = Vec3.init(
        rib_rx[9] * lerp(0.74, 0.87, sp.sex),
        @max(arch_p1_y_raw, @max(lerp(ys[19], ys[20], 0.45), iliac_clearance_y)),
        lerp(rib_ant_z[9] * 0.90, arch_p0.z * 0.60, 0.30),
    );
    const arch_x_pow = lerp(1.16, 0.82, sp.sex);
    const evalArch = struct {
        fn run(p0: Vec3, p1: Vec3, x_pow: f32, s_in: f32) Vec3 {
            const s = clamp01(s_in);
            return Vec3.init(
                lerp(p0.x, p1.x, std.math.pow(f32, s, x_pow)),
                lerp(p0.y, p1.y, std.math.pow(f32, s, 0.92)),
                lerp(p0.z, p1.z, std.math.pow(f32, s, 1.85)),
            );
        }
    }.run;

    for (0..12) |r| {
        const v_idx = 7 + r;
        const v = verts[v_idx];
        const tp_l = thor_tp_tip_l[r];
        const is_floating = r >= 10;
        const n_st: usize = if (is_floating) N_FLOAT else N_FULL;

        var bind_pts_l: [N_FULL]Vec3 = undefined;
        var rib_ccj_t: f32 = 0.72;
        const p_head = Vec3.init(v.body_rx * 0.84, v.pos.y - 0.001 * k, v.pos.z - v.body_rz * 0.12);

        if (!is_floating) {
            const p_end: Vec3 = if (r < 7)
                Vec3.init(st_ctx.notch_x[r] - 0.0018 * k, st_ctx.notch_y[r], st_ctx.notch_z[r])
            else if (r == 7)
                left_rib_bind[6][20].add(Vec3.init(0.0005 * k, -0.0018 * k, -0.0003 * k))
            else if (r == 8)
                left_rib_bind[7][19].add(Vec3.init(0.0005 * k, -0.0017 * k, -0.0003 * k))
            else
                left_rib_bind[8][18].add(Vec3.init(0.0005 * k, -0.0016 * k, -0.0003 * k));

            const p_tub = if (r == 0)
                Vec3.init(tp_l.x + 0.001 * k, lerp(p_head.y, p_end.y, 0.12), tp_l.z + 0.004 * k)
            else
                Vec3.init(tp_l.x + 0.0015 * k, tp_l.y, tp_l.z + 0.0032 * k);

            const p_angle = Vec3.init(
                @max(p_tub.x + 0.011 * k, rib_rx[r] * 0.58),
                if (r == 0) lerp(p_head.y, p_end.y, 0.28) else v.pos.y - rib_lat_drop[r] * 0.24 * obl_sex * k,
                tp_l.z - rib_post_extra[r] * k,
            );

            const z_mid_lat = lerp(p_angle.z, rib_ant_z[r], 0.53);

            var p_ccj: Vec3 = undefined;
            var y_lat_dome: f32 = undefined;

            if (r >= 6) {
                const arch_s = [4]f32{ 0.32, 0.56, 0.78, 1.00 };
                p_ccj = evalArch(arch_p0, arch_p1, arch_x_pow, arch_s[r - 6]);
                y_lat_dome = lerp(p_angle.y, p_ccj.y, 0.60);
            } else {
                const y_nadir = if (r == 0)
                    lerp(p_head.y, p_end.y, 0.87)
                else if (r == 1)
                    lerp(p_head.y, p_end.y, 0.88)
                else if (r < 4)
                    @min(p_head.y - rib_lat_drop[r] * obl_sex * k, p_end.y - 0.010 * cage_h_k * k)
                else if (r == 4)
                    @min(p_head.y - rib_lat_drop[r] * obl_sex * k, p_end.y - 0.022 * cage_h_k * k)
                else
                    @min(p_head.y - rib_lat_drop[r] * obl_sex * k, p_end.y - 0.036 * cage_h_k * k);

                const x_ccj = if (r == 0)
                    lerp(rib_rx[r] * 0.80, p_end.x, 0.42)
                else if (r == 5)
                    lerp(rib_rx[r] * 0.78, p_end.x, 0.32)
                else
                    lerp(rib_rx[r] * 0.73, p_end.x, 0.30);
                const z_ccj = lerp(rib_ant_z[r] * 0.97, p_end.z, 0.34);
                p_ccj = Vec3.init(x_ccj, y_nadir, z_ccj);
                y_lat_dome = if (r == 0)
                    lerp(p_head.y, p_end.y, 0.60)
                else if (r == 1)
                    lerp(p_head.y, p_end.y, 0.54)
                else
                    lerp(p_angle.y, y_nadir, 0.66);
            }

            const ctrl = [6]Vec3{
                p_head,
                p_tub,
                p_angle,
                Vec3.init(rib_rx[r], y_lat_dome, z_mid_lat),
                p_ccj,
                p_end,
            };

            var kt: [6]f32 = undefined;
            kt[0] = 0.0;
            var total_chord: f32 = 0.0;
            for (0..5) |ci| {
                total_chord += @max(vecLen(ctrl[ci + 1].sub(ctrl[ci])), 0.004 * k);
                kt[ci + 1] = total_chord;
            }
            for (1..6) |ci| kt[ci] /= total_chord;
            rib_ccj_t = kt[4];

            var tang: [6]Vec3 = undefined;
            for (0..6) |ci| {
                if (ci == 0) {
                    tang[ci] = ctrl[1].sub(ctrl[0]).mul(1.0 / @max(kt[1] - kt[0], 1e-4));
                } else if (ci == 5) {
                    tang[ci] = ctrl[5].sub(ctrl[4]).mul(1.0 / @max(kt[5] - kt[4], 1e-4));
                } else {
                    tang[ci] = ctrl[ci + 1].sub(ctrl[ci - 1]).mul(1.0 / @max(kt[ci + 1] - kt[ci - 1], 1e-4));
                }
            }

            if (r == 6) {
                const arch_t0 = evalArch(arch_p0, arch_p1, arch_x_pow, 0.0).sub(evalArch(arch_p0, arch_p1, arch_x_pow, 0.14)).norm();
                const arch_t4 = evalArch(arch_p0, arch_p1, arch_x_pow, 0.30).sub(evalArch(arch_p0, arch_p1, arch_x_pow, 0.48)).norm();
                tang[4] = tang[4].mul(0.45).add(arch_t4.mul(vecLen(tang[4]) * 0.55));
                tang[5] = tang[5].mul(0.22).add(arch_t0.mul(vecLen(tang[5]) * 0.78));
            } else if (r >= 7) {
                const ref_idx: usize = if (r == 7) 20 else if (r == 8) 19 else 18;
                const parent_dir = left_rib_bind[r - 1][ref_idx + 1].sub(left_rib_bind[r - 1][ref_idx - 1]).norm();
                const end_spd = vecLen(tang[5]);
                tang[5] = tang[5].mul(0.12).add(parent_dir.mul(end_spd * 0.88));
                const to_end = ctrl[5].sub(ctrl[4]).norm();
                tang[4] = tang[4].mul(0.42).add(to_end.mul(vecLen(tang[4]) * 0.58));
            } else if (r == 5) {
                tang[5] = tang[5].mul(0.90);
            }

            for (0..N_FULL) |si| {
                const t = @as(f32, @floatFromInt(si)) / @as(f32, @floatFromInt(N_FULL - 1));
                var seg: usize = 0;
                while (seg < 4 and t > kt[seg + 1]) : (seg += 1) {}
                const h_seg = @max(kt[seg + 1] - kt[seg], 1e-4);
                const u = clamp01((t - kt[seg]) / h_seg);
                const pa = ctrl[seg];
                const pb = ctrl[seg + 1];
                const ma = tang[seg].mul(h_seg);
                const mb = tang[seg + 1].mul(h_seg);
                bind_pts_l[si] = Vec3.init(
                    hermite(pa.x, ma.x, pb.x, mb.x, u),
                    hermite(pa.y, ma.y, pb.y, mb.y, u),
                    hermite(pa.z, ma.z, pb.z, mb.z, u),
                );
            }
            left_rib_bind[r] = bind_pts_l;
        } else {
            const arc_end_z = rib_ant_z[r] + (if (r == 10) @as(f32, 0.006) else 0.004) * k;
            const tip_x = if (r == 10) rib_rx[r] * 0.84 else rib_rx[r] * 0.88;
            const drop_eff = (if (r == 11) rib_lat_drop[r] + 0.004 else rib_lat_drop[r]) * obl_sex * k;
            const ctrl_f = [4]Vec3{
                p_head,
                Vec3.init(rib_rx[r] * 0.46, v.pos.y - drop_eff * 0.24, p_head.z - (if (r == 10) @as(f32, 0.020) else 0.015) * k),
                Vec3.init(rib_rx[r] * 0.90, v.pos.y - drop_eff * 0.68, lerp(p_head.z - 0.016 * k, arc_end_z, 0.52)),
                Vec3.init(tip_x, v.pos.y - drop_eff * 1.00, arc_end_z),
            };
            var ktf: [4]f32 = undefined;
            ktf[0] = 0.0;
            var f_chord: f32 = 0.0;
            for (0..3) |ci| {
                f_chord += @max(vecLen(ctrl_f[ci + 1].sub(ctrl_f[ci])), 0.004 * k);
                ktf[ci + 1] = f_chord;
            }
            for (1..4) |ci| ktf[ci] /= f_chord;
            var tang_f: [4]Vec3 = undefined;
            for (0..4) |ci| {
                if (ci == 0) {
                    tang_f[ci] = ctrl_f[1].sub(ctrl_f[0]).mul(1.0 / @max(ktf[1] - ktf[0], 1e-4));
                } else if (ci == 3) {
                    tang_f[ci] = ctrl_f[3].sub(ctrl_f[2]).mul(1.0 / @max(ktf[3] - ktf[2], 1e-4));
                } else {
                    tang_f[ci] = ctrl_f[ci + 1].sub(ctrl_f[ci - 1]).mul(1.0 / @max(ktf[ci + 1] - ktf[ci - 1], 1e-4));
                }
            }
            for (0..N_FLOAT) |si| {
                const t = @as(f32, @floatFromInt(si)) / @as(f32, @floatFromInt(N_FLOAT - 1));
                var seg: usize = 0;
                while (seg < 2 and t > ktf[seg + 1]) : (seg += 1) {}
                const h_seg = @max(ktf[seg + 1] - ktf[seg], 1e-4);
                const u = clamp01((t - ktf[seg]) / h_seg);
                const pa = ctrl_f[seg];
                const pb = ctrl_f[seg + 1];
                const ma = tang_f[seg].mul(h_seg);
                const mb = tang_f[seg + 1].mul(h_seg);
                bind_pts_l[si] = Vec3.init(
                    hermite(pa.x, ma.x, pb.x, mb.x, u),
                    hermite(pa.y, ma.y, pb.y, mb.y, u),
                    hermite(pa.z, ma.z, pb.z, mb.z, u),
                );
            }
        }

        const r_segs: usize = if (is_floating) 10 else 12;
        for ([2]f32{ 1.0, -1.0 }) |side| {
            var posed_pts: [N_FULL]Vec3 = undefined;
            for (0..n_st) |si| {
                const t = @as(f32, @floatFromInt(si)) / @as(f32, @floatFromInt(n_st - 1));
                const bp = Vec3.init(bind_pts_l[si].x * side, bind_pts_l[si].y, bind_pts_l[si].z);
                posed_pts[si] = if (v.bone == .chest or is_floating)
                    atlas.pt(v.bone, bp)
                else
                    atlas.pt2(v.bone, 1.0 - t, .chest, t, bp);
            }

            const prof_ctx = RibProfCtx{
                .rib_idx = r,
                .side = side,
                .sex = sp.sex,
                .k = k,
                .male_bone = male_bone,
                .ccj_t = rib_ccj_t,
            };
            try bs.addSculptedTube(
                mesh,
                posed_pts[0..n_st],
                Vec3.init(0.0, 1.0, 0.0),
                r_segs,
                prof_ctx,
                RibProfCtx.profile,
                .bone,
            );

            const N_PRX: usize = 8;
            var prx_pts: [N_PRX]Vec3 = undefined;
            var prx_ru: [N_PRX]f32 = undefined;
            var prx_rv: [N_PRX]f32 = undefined;
            for (0..N_PRX) |pi| {
                const src_i = (pi * (n_st - 1)) / (N_PRX - 1);
                prx_pts[pi] = posed_pts[src_i];
                prx_ru[pi] = (if (r == 0) @as(f32, 0.0052) else 0.0032) * k;
                prx_rv[pi] = (if (r == 0) @as(f32, 0.0032) else 0.0064) * k;
            }
            try bs.addBoneProxy(scene, "b_rib", &prx_pts, &prx_ru, &prx_rv, Vec3.init(0.0, 1.0, 0.0));

            if (anchors) |anc| {
                const si = ba.sideIdx(side);
                if (!is_floating) {
                    anc.rib_post_angle[si][r] = posed_pts[7];
                    if (r >= 1 and r <= 8) anc.rib_lat[si][r - 1] = posed_pts[13];
                    if (r < 6) anc.rib_ant_mid[si][r] = posed_pts[21];
                    if (r >= 4 and r <= 8) anc.costal_arch[si][r - 4] = posed_pts[20];
                    if (r == 9) anc.rib_10_12_tip[si][0] = posed_pts[16];
                } else {
                    anc.rib_post_angle[si][r] = posed_pts[5];
                    anc.rib_10_12_tip[si][r - 9] = posed_pts[n_st - 1];
                }
            }
        }
    }

    {
        const N_SP: usize = 12;
        var col_pts: [N_SP]Vec3 = undefined;
        var col_ru: [N_SP]f32 = undefined;
        var col_rv: [N_SP]f32 = undefined;
        var spn_pts: [N_SP]Vec3 = undefined;
        var spn_ru: [N_SP]f32 = undefined;
        var spn_rv: [N_SP]f32 = undefined;

        for (0..N_SP) |pi| {
            const vi: usize = 23 - (pi * 23) / (N_SP - 1);
            const v = verts[vi];
            col_pts[pi] = atlas.pt(v.bone, v.pos);
            col_ru[pi] = v.body_rx;
            col_rv[pi] = v.body_rz;

            const sp_local = Vec3.init(0.0, -v.sp_drop_y, -(v.body_rz + v.canal_rz * 2.0 + v.sp_len_z));
            const sp_bind = v.pos.add(v.uy.mul(sp_local.y)).add(v.uz.mul(sp_local.z));
            spn_pts[pi] = atlas.pt(v.bone, sp_bind);
            spn_ru[pi] = 0.0065 * k * male_bone;
            spn_rv[pi] = 0.0090 * k * male_bone;
        }
        try bs.addBoneProxy(scene, "b_vertebral_column", &col_pts, &col_ru, &col_rv, Vec3.init(0, 0, 1));
        try bs.addBoneProxy(scene, "b_spinous_processes", &spn_pts, &spn_ru, &spn_rv, Vec3.init(0, 0, 1));
    }

    {
        const N_SAC: usize = 6;
        var sac_pts: [N_SAC]Vec3 = undefined;
        var sac_ru: [N_SAC]f32 = undefined;
        var sac_rv: [N_SAC]f32 = undefined;
        for (0..N_SAC) |si| {
            const u = @as(f32, @floatFromInt(si)) / @as(f32, @floatFromInt(N_SAC - 1)) * 1.25;
            sac_pts[si] = atlas.pt(.pelvis, Vec3.init(0.0, sac_ctx.curveY(u), sac_ctx.curveZ(u)));
            sac_ru[si] = if (u <= 1.0) sac_ctx.halfWidth(u) else 0.006 * k;
            sac_rv[si] = lerp(0.013 * k, 0.004 * k, clamp01(u));
        }
        try bs.addBoneProxy(scene, "b_sacrum", &sac_pts, &sac_ru, &sac_rv, Vec3.init(0, 0, 1));
    }

    {
        const N_ST: usize = 6;
        var st_pts: [N_ST]Vec3 = undefined;
        var st_ru: [N_ST]f32 = undefined;
        var st_rv: [N_ST]f32 = undefined;
        for (0..N_ST) |si| {
            const t = @as(f32, @floatFromInt(si)) / @as(f32, @floatFromInt(N_ST - 1));
            const y = lerp(st_y_top, st_y_xiph_tip, t);
            st_pts[si] = atlas.pt(.chest, Vec3.init(0.0, y, st_ctx.evalZ(y)));
            st_ru[si] = st_ctx.halfWidth(y);
            st_rv[si] = lerp(0.006 * k, 0.003 * k, t);
        }
        try bs.addBoneProxy(scene, "b_sternum", &st_pts, &st_ru, &st_rv, Vec3.init(0, 0, 1));

        if (anchors) |anc| {
            for (0..4) |si| {
                const u = @as(f32, @floatFromInt(si)) / 3.0 * 0.92;
                const sy = sac_ctx.curveY(u);
                const sz = sac_ctx.curveZ(u) - 0.008 * k;
                anc.sacrum_crest[si] = atlas.pt(.pelvis, Vec3.init(0.0, sy, sz));
                const sw = sac_ctx.halfWidth(u) * 0.85;
                anc.sacrum_lat[0][si] = atlas.pt(.pelvis, Vec3.init(sw, sy, sz + 0.004 * k));
                anc.sacrum_lat[1][si] = atlas.pt(.pelvis, Vec3.init(-sw, sy, sz + 0.004 * k));
            }
            for (0..6) |si| {
                const t = @as(f32, @floatFromInt(si)) / 5.0;
                const y = lerp(st_y_top, st_y_xiph_tip, t);
                const sz = st_ctx.evalZ(y) + 0.005 * k;
                const hw = st_ctx.halfWidth(y) * 0.85;
                anc.sternum_line[si] = atlas.pt(.chest, Vec3.init(0.0, y, sz));
                anc.sternum_edge[0][si] = atlas.pt(.chest, Vec3.init(hw, y, sz));
                anc.sternum_edge[1][si] = atlas.pt(.chest, Vec3.init(-hw, y, sz));
            }
        }
    }
}
