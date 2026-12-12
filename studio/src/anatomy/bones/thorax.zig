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
const lerp = bs.lerp;
const clamp01 = bs.clamp01;
const hermite = bs.hermite;

const VertRegCfg = struct { waist: f32, ped_off: f32, ped_r: f32, lam_t: f32, lam_h: f32, art_sup: f32, art_inf: f32, art_r: f32, art_sup_x: f32, art_inf_x: f32, nx: usize, ny: usize };
const VERT_REG_CFG = [3]VertRegCfg{
    .{ .waist = 0.08, .ped_off = 0.0030, .ped_r = 0.0032, .lam_t = 0.0030, .lam_h = 0.0052, .art_sup = 1.02, .art_inf = 1.02, .art_r = 0.0034, .art_sup_x = 0.98, .art_inf_x = 0.86, .nx = 19, .ny = 13 },
    .{ .waist = 0.12, .ped_off = 0.0030, .ped_r = 0.0038, .lam_t = 0.0034, .lam_h = 0.0076, .art_sup = 1.24, .art_inf = 1.22, .art_r = 0.0037, .art_sup_x = 0.98, .art_inf_x = 0.86, .nx = 20, .ny = 16 },
    .{ .waist = 0.16, .ped_off = 0.0040, .ped_r = 0.0048, .lam_t = 0.0040, .lam_h = 0.0094, .art_sup = 1.38, .art_inf = 1.34, .art_r = 0.0046, .art_sup_x = 1.08, .art_inf_x = 0.78, .nx = 23, .ny = 16 },
};

inline fn sdSpanBox(ax: f32, w: f32, y: f32, y0: f32, y1: f32, dz: f32, th: f32, r: f32) f32 {
    const dx = ax - w;
    const dy = @max(y - y1, y0 - y);
    const dz2 = @abs(dz) - th;
    const ox = @max(dx, 0.0);
    const oy = @max(dy, 0.0);
    const oz = @max(dz2, 0.0);
    return @sqrt(ox * ox + oy * oy + oz * oz) + @min(@max(dx, @max(dy, dz2)), 0.0) - r;
}

const VertLevel = struct { idx: usize, frame: bs.BoneFrame, body_rx: f32 = 0, body_hy: f32 = 0, body_rz: f32 = 0, body_wedge: f32 = 0, canal_rx: f32 = 0, canal_rz: f32 = 0, tp_x: f32 = 0, tp_y: f32 = 0, tp_z: f32 = 0, tp_rad: f32 = 0, sp_len_z: f32 = 0, sp_drop_y: f32 = 0, sp_w: f32 = 0, sp_h: f32 = 0, k: f32, male_bone: f32 };

fn evalVertebraSdf(v: *const VertLevel, p: Vec3) f32 {
    const k = v.k;
    const ps = Vec3.init(@abs(p.x), p.y, p.z);
    if (v.idx == 0) {
        const lm_x = 0.0140 * k * v.male_bone;
        const ant_z = 0.0115 * k;
        const post_z = -0.0175 * k;
        const arch_r = 0.0034 * k * v.male_bone;
        const post_mid = Vec3.init(lm_x * 0.85, 0.0, -0.0095 * k);
        var d = bs.sdSub(bs.sdEllipsoid(ps, Vec3.init(lm_x, 0.0, 0.001 * k), Vec3.init(0.0058 * k, 0.0060 * k, 0.0076 * k)), bs.sdEllipsoid(ps, Vec3.init(lm_x, 0.0076 * k, 0.0015 * k), Vec3.init(0.0046 * k, 0.0032 * k, 0.0068 * k)), 0.0012 * k);
        const c1_caps = [3]struct { a: Vec3, b: Vec3, r: f32, sm: f32 }{ .{ .a = Vec3.init(0.0, 0.0, ant_z), .b = Vec3.init(lm_x * 0.92, 0.0, 0.0045 * k), .r = arch_r, .sm = 0.0022 * k }, .{ .a = Vec3.init(lm_x * 0.94, 0.0, -0.002 * k), .b = post_mid, .r = arch_r * 0.95, .sm = 0.0020 * k }, .{ .a = post_mid, .b = Vec3.init(0.0, 0.0, post_z), .r = arch_r * 0.92, .sm = 0.0020 * k } };
        d = bs.smin(d, bs.sdCapsule(ps, c1_caps[0].a, c1_caps[0].b, c1_caps[0].r), c1_caps[0].sm);
        d = bs.smin(d, bs.sdSphere(p, Vec3.init(0.0, 0.0, ant_z + 0.0022 * k), 0.0036 * k), 0.0018 * k);
        for (c1_caps[1..]) |c| d = bs.smin(d, bs.sdCapsule(ps, c.a, c.b, c.r), c.sm);
        d = bs.smin(d, bs.sdSphere(p, Vec3.init(0.0, -0.0005 * k, post_z - 0.0025 * k), 0.0034 * k), 0.0016 * k);
        d = bs.smin(d, bs.sdRoundCone(ps, Vec3.init(lm_x + 0.002 * k, 0.0, 0.0), Vec3.init(v.tp_x, -0.001 * k, -0.001 * k), 0.0046 * k, 0.0034 * k), 0.0020 * k);
        return bs.sdSub(d, bs.sdEllipsoid(p, Vec3.init(0.0, 0.0, -0.0025 * k), Vec3.init(0.0112 * k, 0.040 * k, 0.0122 * k)), 0.0010 * k);
    }
    const reg: usize = if (v.idx >= 19) 2 else if (v.idx >= 7) 1 else 0;
    const rc = VERT_REG_CFG[reg];
    const hy = v.body_hy;
    const hy_local = @max(hy * (1.0 + v.body_wedge * std.math.clamp(p.z / @max(v.body_rz, 0.004), -1.0, 1.0)), 0.002 * k);
    const y_norm = std.math.clamp(p.y / hy_local, -1.0, 1.0);
    const waist_in = (1.0 - y_norm * y_norm) * rc.waist * v.body_rx;
    const brx = @max(v.body_rx - waist_in, 0.004 * k);
    const brz = @max(v.body_rz - waist_in * 0.82, 0.004 * k);
    var body = bs.smax(bs.sdEllipsoid(Vec3.init(p.x, 0.0, p.z), Vec3{}, Vec3.init(brx, 0.10, brz)), @abs(p.y) - hy_local, 0.0014 * k);
    if (reg == 1) body = bs.smin(body, bs.sdEllipsoid(p, Vec3.init(0.0, 0.0, v.body_rz * 0.42), Vec3.init(brx * 0.66, hy_local * 0.96, brz * 0.68)), 0.0026 * k) else body = bs.sdSub(body, bs.sdEllipsoid(p, Vec3.init(0.0, 0.0, -v.body_rz * 1.15), Vec3.init(v.canal_rx * 0.82, hy_local * 1.5, v.body_rz * 0.42)), 0.0018 * k);
    var d = body;
    for ([2]f32{ 1, -1 }) |s| d = bs.sdSub(d, bs.sdEllipsoid(p, Vec3.init(0.0, s * (hy_local + 0.0024 * k), 0.0), Vec3.init(v.body_rx * 0.60, 0.0028 * k, v.body_rz * 0.58)), 0.0012 * k);
    if (v.idx == 1) d = bs.smin(d, bs.sdRoundCone(p, Vec3.init(0.0, hy * 0.4, 0.0015 * k), Vec3.init(0.0, hy + 0.0125 * k, 0.0020 * k), 0.0044 * k * v.male_bone, 0.0030 * k * v.male_bone), 0.0022 * k);
    const canal_z = -v.body_rz - v.canal_rz * 0.90;
    const ped_x = v.canal_rx + rc.ped_off * k;
    const ped_y = hy * 0.24;
    const ped_r = rc.ped_r * k * v.male_bone;
    d = bs.smin(d, bs.sdRoundCone(ps, Vec3.init(v.body_rx * 0.64, ped_y, -v.body_rz * 0.55), Vec3.init(ped_x, ped_y * 0.65, canal_z - v.canal_rz * 0.14), ped_r * 1.06, ped_r * 0.96), 0.0022 * k);
    const lam_junc = Vec3.init(0.0, -hy * 0.16, canal_z - v.canal_rz * 1.15);
    const lam_thick = rc.lam_t * k * v.male_bone;
    const lam_tall = rc.lam_h * k;
    d = bs.smin(d, bs.sdFlatCapsule(ps, Vec3.init(ped_x, ped_y * 0.18, canal_z - v.canal_rz * 0.20), lam_junc, Vec3.init(0.0, 0.0, 1.0), lam_tall, lam_tall * 0.92, lam_thick, lam_thick), 0.0022 * k);
    const art_x = ped_x * 0.95;
    const art_z = canal_z - v.canal_rz * 0.24;
    const art_h_sup = hy * rc.art_sup;
    const art_h_inf = hy * rc.art_inf;
    const art_r = rc.art_r * k * v.male_bone;
    d = bs.smin(d, bs.sdRoundCone(ps, Vec3.init(art_x, ped_y * 0.85, art_z), Vec3.init(art_x * rc.art_sup_x, art_h_sup, art_z - 0.0018 * k), art_r, art_r * 0.80), 0.0018 * k);
    d = bs.smin(d, bs.sdRoundCone(ps, Vec3.init(art_x * 0.84, -hy * 0.16, art_z - 0.0026 * k), Vec3.init(art_x * rc.art_inf_x, -art_h_inf, art_z - 0.0036 * k), art_r * 0.94, art_r * 0.76), 0.0018 * k);
    if (reg == 2) d = bs.smin(d, bs.sdSphere(ps, Vec3.init(art_x * 1.16, art_h_sup * 0.78, art_z - 0.0042 * k), 0.0032 * k * v.male_bone), 0.0016 * k);
    const tp_root = Vec3.init(ped_x * 0.92, ped_y * 0.5, art_z + (if (reg == 0) @as(f32, 0.004) * k else 0.0));
    const tp_tip = Vec3.init(v.tp_x, v.tp_y, v.tp_z);
    if (reg == 2) {
        d = bs.smin(d, bs.sdFlatCapsule(ps, tp_root, tp_tip, Vec3.init(0.0, 0.0, 1.0), v.tp_rad * 1.45, v.tp_rad * 1.10, v.tp_rad * 0.65, v.tp_rad * 0.52), 0.0024 * k);
    } else if (reg == 1) {
        d = bs.smin(d, bs.smin(bs.sdRoundCone(ps, tp_root, tp_tip, v.tp_rad * 1.05, v.tp_rad * 0.92), bs.sdSphere(ps, tp_tip, v.tp_rad * 1.15), 0.0018 * k), 0.0022 * k);
    } else {
        d = bs.smin(d, bs.sdRoundCone(ps, Vec3.init(v.body_rx * 0.78, 0.0, -0.001 * k), tp_tip, v.tp_rad * 1.1, v.tp_rad * 0.82), 0.0020 * k);
        d = bs.sdSub(d, bs.sdEllipsoid(ps, Vec3.init(v.body_rx * 0.96, 0.0, -0.002 * k), Vec3.init(0.0026 * k, 0.020 * k, 0.0026 * k)), 0.0008 * k);
    }
    const sp_base = lam_junc;
    const sp_tip = Vec3.init(0.0, lam_junc.y - v.sp_drop_y, lam_junc.z - v.sp_len_z);
    if (v.idx >= 1 and v.idx <= 5) {
        d = bs.smin(d, bs.sdRoundCone(ps, sp_base, Vec3.init(if (v.idx == 1) 0.0038 * k else 0.0030 * k, sp_tip.y, sp_tip.z), v.sp_w * 1.05, v.sp_w * 0.68), 0.0020 * k);
    } else if (v.idx == 6) {
        d = bs.smin(d, bs.smin(bs.sdRoundCone(p, sp_base, sp_tip, v.sp_w * 1.15, v.sp_w * 0.92), bs.sdSphere(p, sp_tip, v.sp_w * 1.18), 0.0016 * k), 0.0022 * k);
    } else if (reg == 1) {
        const sp_blade = bs.sdFlatCapsule(p, sp_base, sp_tip, Vec3.init(1.0, 0.0, 0.0), v.sp_h * 1.10, v.sp_h * 0.62, v.sp_w * 1.05, v.sp_w * 0.72);
        d = bs.smin(d, bs.smin(sp_blade, bs.sdEllipsoid(p, sp_tip, Vec3.init(v.sp_w * 0.95, v.sp_h * 0.72, v.sp_h * 0.72)), 0.0018 * k), 0.0024 * k);
    } else {
        const mid_sp = sp_base.add(sp_tip).mul(0.5);
        const blade = bs.sdFlatCapsule(p, Vec3.init(0.0, sp_base.y - 0.0005 * k, sp_base.z), Vec3.init(0.0, sp_tip.y - 0.0010 * k, sp_tip.z + 0.002 * k), Vec3.init(1.0, 0.0, 0.0), v.sp_h * 0.96, v.sp_h * 1.08, v.sp_w * 0.72, v.sp_w * 0.78);
        const post_rim = bs.sdRoundCone(p, Vec3.init(0.0, sp_tip.y + v.sp_h * 0.58, sp_tip.z + 0.0015 * k), Vec3.init(0.0, sp_tip.y - v.sp_h * 0.68, sp_tip.z - 0.0008 * k), v.sp_w * 0.85, v.sp_w * 1.10);
        const core_fill = bs.sdEllipsoid(p, Vec3.init(0.0, mid_sp.y - 0.001 * k, mid_sp.z), Vec3.init(v.sp_w * 0.74, v.sp_h * 0.95, bs.vecLen(sp_base.sub(sp_tip)) * 0.52));
        d = bs.smin(d, bs.smin(bs.smin(blade, core_fill, 0.0020 * k), post_rim, 0.0022 * k), 0.0026 * k);
    }
    return bs.sdSub(d, bs.sdEllipsoid(p, Vec3.init(0.0, 0.0, canal_z), Vec3.init(v.canal_rx, 0.060 * k, v.canal_rz)), 0.0012 * k);
}

fn addIntervertebralDisc(mesh: *QuadMesh, atlas: *const LandmarkAtlas, bot_bone: Bone, bot_b: Vec3, bot_ux: Vec3, bot_uz: Vec3, bot_rx: f32, bot_rz: f32, top_bone: Bone, top_b: Vec3, top_ux: Vec3, top_uz: Vec3, top_rx: f32, top_rz: f32, kidney_depth: f32, part_id: u8) !void {
    const p_bot = atlas.pt(bot_bone, bot_b);
    const p_top = atlas.pt(top_bone, top_b);
    const ux0 = worldAxisDir(atlas, bot_bone, bot_b, p_bot, bot_ux);
    const uz0 = worldAxisDir(atlas, bot_bone, bot_b, p_bot, bot_uz);
    const ux1 = worldAxisDir(atlas, top_bone, top_b, p_top, top_ux);
    const uz1 = worldAxisDir(atlas, top_bone, top_b, p_top, top_uz);
    const N_RINGS: usize = 5;
    const NR: usize = 16;
    var rings: [N_RINGS][NR]u32 = undefined;
    for (0..N_RINGS) |ri| {
        const t = @as(f32, @floatFromInt(ri)) / @as(f32, @floatFromInt(N_RINGS - 1));
        const c = bs.lerpV(p_bot, p_top, t);
        const ux = bs.lerpV(ux0, ux1, t).norm();
        const uz = bs.lerpV(uz0, uz1, t).norm();
        const s_mid = @sin(t * std.math.pi);
        const inset = 0.855 + 0.038 * s_mid;
        const rx = lerp(bot_rx, top_rx, t) * inset;
        const rz = lerp(bot_rz, top_rz, t) * inset;
        const ao = 0.34 + 0.28 * s_mid;
        for (0..NR) |ki| {
            const theta = @as(f32, @floatFromInt(ki)) * (std.math.tau / @as(f32, @floatFromInt(NR)));
            const ct = @cos(theta);
            const z_off = ct * rz + (if (ct < 0.0 and kidney_depth > 0.0) (-ct) * (-ct) * kidney_depth * rz else 0.0);
            rings[ri][ki] = try mesh.addVert(.{ .pos = c.add(ux.mul(@sin(theta) * rx)).add(uz.mul(z_off)), .uv = .{ @as(f32, @floatFromInt(ki)) / @as(f32, @floatFromInt(NR)), t }, .bones = .{ part_id, part_id, 0, 0 }, .outline_w = 0.0007, .spec = 0.22, .extra = ao });
        }
    }
    for (0..N_RINGS - 1) |ri| try mesh.bridgeClosed(rings[ri][0..NR], rings[ri + 1][0..NR], .bone);
    const c_bot = try mesh.addVert(.{ .pos = p_bot, .uv = .{ 0.5, 0.0 }, .bones = .{ part_id, part_id, 0, 0 }, .extra = 0.45 });
    const c_top = try mesh.addVert(.{ .pos = p_top, .uv = .{ 0.5, 1.0 }, .bones = .{ part_id, part_id, 0, 0 }, .extra = 0.45 });
    var k: usize = 0;
    while (k + 1 < NR) : (k += 2) {
        const k2 = (k + 2) % NR;
        _ = try mesh.addQuad(.{ .v = .{ c_bot, rings[0][k2], rings[0][k + 1], rings[0][k] }, .region = .bone });
        _ = try mesh.addQuad(.{ .v = .{ c_top, rings[N_RINGS - 1][k], rings[N_RINGS - 1][k + 1], rings[N_RINGS - 1][k2] }, .region = .bone });
    }
}

const SacrumCtx = struct { y_top: f32, y_apex: f32, z_top: f32, z_mid: f32, z_apex: f32, w_top: f32, prom_tilt: f32, sex: f32, k: f32, male_bone: f32 };

fn sacrumZ(self: SacrumCtx, u: f32) f32 {
    if (u <= 1.0) {
        const ue = lerp(std.math.pow(f32, u, 1.18), u, self.sex);
        const om = 1.0 - ue;
        return om * om * self.z_top + 2.0 * om * ue * self.z_mid + ue * ue * self.z_apex;
    }
    const cu = u - 1.0;
    return self.z_apex + 2.0 * (self.z_apex - self.z_mid) * cu + 0.014 * self.k * cu * cu;
}
fn sacrumY(self: SacrumCtx, u: f32) f32 {
    return self.y_top + (self.y_apex - self.y_top) * u;
}
fn sacrumHalfW(self: SacrumCtx, u: f32) f32 {
    const uc = clamp01(u);
    const top_round = 1.0 - 0.075 * @exp(-std.math.pow(f32, uc / 0.075, 2.0));
    const wing_bulge = (0.055 + 0.018 * (1.0 - self.sex)) * @exp(-std.math.pow(f32, (uc - 0.24) / 0.20, 2.0));
    return self.w_top * @max((1.0 - 0.215 * bs.smoothstep(0.16, 0.56, uc) - 0.605 * bs.smoothstep(0.51, 0.93, uc)) * top_round + wing_bulge, 0.172);
}

fn evalSacrumSdf(c: *const SacrumCtx, p: Vec3) f32 {
    const k = c.k;
    const ax = @abs(p.x);
    const ps = Vec3.init(ax, p.y, p.z);
    const u = clamp01((c.y_top - p.y) / @max(c.y_top - c.y_apex, 0.04));
    const w_cur = sacrumHalfW(c.*, u);
    const lat_frac = clamp01(ax / @max(w_cur, 0.004));
    const aur_zone = 1.0 - bs.smoothstep(0.46, 0.64, u);
    const base_th = lerp(0.0144 * k, 0.0048 * k, std.math.pow(f32, u, 0.86)) * c.male_bone;
    const half_th = base_th * (1.0 - lerp(0.22, 0.04, aur_zone) * lat_frac * lat_frac) + 0.0026 * k * aur_zone * lat_frac * lat_frac;
    const dz_bowl = (p.z - sacrumZ(c.*, u)) - 0.0052 * k * (1.0 - u * 0.52) * lat_frac * lat_frac;
    const y_top_local = c.y_top - 0.0068 * k * std.math.pow(f32, clamp01(ax / @max(c.w_top, 0.01)), 1.75);
    var d = sdSpanBox(ax, w_cur, p.y, c.y_apex, y_top_local, dz_bowl, half_th, 0.0024 * k);
    const ct_p = @cos(c.prom_tilt);
    const st_p = @sin(c.prom_tilt);
    const p_uy = Vec3.init(0.0, ct_p, st_p);
    const p_uz = Vec3.init(0.0, -st_p, ct_p);
    const prom_c = Vec3.init(0.0, c.y_top - 0.0032 * k, c.z_top + 0.0048 * k);
    d = bs.smin(d, bs.smax(bs.sdEllipsoidFrame(p, prom_c, Vec3.init(1, 0, 0), p_uy, p_uz, Vec3.init(0.0255 * k * c.male_bone, 0.0086 * k, 0.0158 * k * c.male_bone)), bs.sdPlane(p, prom_c.add(p_uy.mul(0.0062 * k)), p_uy), 0.0016 * k), 0.0034 * k);
    d = bs.smin(d, bs.sdEllipsoid(ps, Vec3.init(c.w_top * 0.64, c.y_top - 0.0110 * k, sacrumZ(c.*, 0.11) + 0.0020 * k), Vec3.init(c.w_top * 0.44, 0.0135 * k, 0.0160 * k)), 0.0034 * k);
    d = bs.smin(d, bs.sdRoundCone(ps, Vec3.init(0.018 * k, c.y_top - 0.004 * k, c.z_top + 0.0120 * k), Vec3.init(c.w_top * 0.90, c.y_top - 0.0155 * k, sacrumZ(c.*, 0.16) + 0.0092 * k), 0.0050 * k, 0.0046 * k), 0.0030 * k);
    const aur_0 = Vec3.init(sacrumHalfW(c.*, 0.09) - 0.0012 * k, sacrumY(c.*, 0.09), sacrumZ(c.*, 0.09) + 0.0018 * k);
    const aur_1 = Vec3.init(sacrumHalfW(c.*, 0.30) - 0.0010 * k, sacrumY(c.*, 0.30), sacrumZ(c.*, 0.30) - 0.0008 * k);
    const aur_2 = Vec3.init(sacrumHalfW(c.*, 0.54) - 0.0012 * k, sacrumY(c.*, 0.54), sacrumZ(c.*, 0.54) - 0.0015 * k);
    const sac_tub = bs.sdEllipsoid(ps, Vec3.init(sacrumHalfW(c.*, 0.26) - 0.0045 * k, sacrumY(c.*, 0.26), sacrumZ(c.*, 0.26) - 0.0068 * k), Vec3.init(0.0125 * k, 0.0195 * k, 0.0115 * k));
    d = bs.smin(d, bs.smin(bs.smin(bs.sdRoundCone(ps, aur_0, aur_1, 0.0112 * k, 0.0102 * k), bs.sdRoundCone(ps, aur_1, aur_2, 0.0102 * k, 0.0080 * k), 0.0034 * k), sac_tub, 0.0036 * k), 0.0030 * k);
    d = bs.smin(d, bs.sdRoundCone(ps, Vec3.init(0.0175 * k, c.y_top - 0.004 * k, c.z_top - 0.0115 * k), Vec3.init(0.0210 * k, c.y_top + 0.0155 * k, c.z_top - 0.0135 * k), 0.0056 * k * c.male_bone, 0.0042 * k * c.male_bone), 0.0024 * k);
    var prev_cp = Vec3.init(0.0, sacrumY(c.*, 0.09), sacrumZ(c.*, 0.09) - 0.0148 * k);
    for ([4]f32{ 0.14, 0.32, 0.50, 0.68 }, 0..) |cu, ci| {
        const cp = Vec3.init(0.0, sacrumY(c.*, cu), sacrumZ(c.*, cu) - lerp(0.0168 * k, 0.0108 * k, cu));
        const cr = lerp(0.0058 * k, 0.0040 * k, @as(f32, @floatFromInt(ci)) / 3.0) * c.male_bone;
        d = bs.smin(d, bs.smin(bs.sdFlatCapsule(p, prev_cp, cp, Vec3.init(1, 0, 0), cr * 0.92, cr * 0.86, cr * 0.54, cr * 0.48), bs.sdEllipsoid(p, cp, Vec3.init(cr * 0.70, cr * 1.42, cr * 1.38)), 0.0016 * k), 0.0022 * k);
        prev_cp = cp;
    }
    const sac_crests = [3]struct { x0: f32, u0: f32, z0: f32, x1: f32, u1: f32, z1: f32, r0: f32, r1: f32, sm: f32 }{ .{ .x0 = 0.0128, .u0 = 0.16, .z0 = 0.0132, .x1 = 0.0086, .u1 = 0.74, .z1 = 0.0088, .r0 = 0.0036, .r1 = 0.0028, .sm = 0.0020 }, .{ .x0 = 0.0310, .u0 = 0.18, .z0 = 0.0108, .x1 = 0.0195, .u1 = 0.74, .z1 = 0.0068, .r0 = 0.0038, .r1 = 0.0028, .sm = 0.0022 }, .{ .x0 = 0.0084, .u0 = 0.74, .z0 = 0.0084, .x1 = 0.0064, .u1 = 0.98, .z1 = 0.0066, .r0 = 0.0036, .r1 = 0.0030, .sm = 0.0018 } };
    for (sac_crests) |sc| d = bs.smin(d, bs.sdRoundCone(ps, Vec3.init(sc.x0 * k, sacrumY(c.*, sc.u0), sacrumZ(c.*, sc.u0) - sc.z0 * k), Vec3.init(sc.x1 * k, sacrumY(c.*, sc.u1), sacrumZ(c.*, sc.u1) - sc.z1 * k), sc.r0 * k, sc.r1 * k), sc.sm * k);
    const f_rows = [4][3]f32{ .{ 0.21, 0.0220, 0.0056 }, .{ 0.40, 0.0190, 0.0049 }, .{ 0.58, 0.0156, 0.0041 }, .{ 0.75, 0.0122, 0.0034 } };
    for (f_rows) |fr| {
        const fu = fr[0];
        const fy = sacrumY(c.*, fu);
        const fz = sacrumZ(c.*, fu);
        const tw = sacrumHalfW(c.*, fu) * 0.44;
        const tz = fz + lerp(0.0132 * k, 0.0064 * k, fu);
        d = bs.smin(d, bs.sdCapsule(p, Vec3.init(-tw, fy, tz), Vec3.init(tw, fy, tz), 0.0026 * k), 0.0015 * k);
        const fx = fr[1] * k;
        const pr = fr[2] * k;
        d = bs.sdSub(d, bs.sdEllipsoid(ps, Vec3.init(fx, fy, fz), Vec3.init(pr * 1.06, pr * 0.90, 0.028 * k)), 0.0012 * k);
        const ant_z = fz + lerp(0.0124 * k, 0.0056 * k, fu) + 0.0022 * k;
        d = bs.sdSub(d, bs.sdRoundCone(ps, Vec3.init(fx, fy, ant_z), Vec3.init(fx + pr * 2.25, fy - pr * 0.25, ant_z + 0.0026 * k), pr * 0.92, pr * 0.44), 0.0015 * k);
    }
    d = bs.sdSub(d, bs.sdEllipsoid(p, Vec3.init(0.0, c.y_top + 0.002 * k, c.z_top - 0.0115 * k), Vec3.init(0.0104 * k, 0.0135 * k, 0.0072 * k)), 0.0014 * k);
    d = bs.sdSub(d, bs.sdEllipsoid(p, Vec3.init(0.0, sacrumY(c.*, 0.89), sacrumZ(c.*, 0.89) - 0.0092 * k), Vec3.init(0.0060 * k, 0.0150 * k, 0.0074 * k)), 0.0012 * k);
    const coc_a = Vec3.init(0.0, sacrumY(c.*, 0.95), sacrumZ(c.*, 0.95));
    const coc_m = Vec3.init(0.0, sacrumY(c.*, 1.12), sacrumZ(c.*, 1.12));
    const coc_b = Vec3.init(0.0, sacrumY(c.*, 1.27), sacrumZ(c.*, 1.27));
    d = bs.smin(d, bs.smin(bs.sdFlatCapsule(p, coc_a, coc_m, Vec3.init(0, 0, 1), 0.0085 * k, 0.0052 * k, 0.0038 * k, 0.0029 * k), bs.sdFlatCapsule(p, coc_m, coc_b, Vec3.init(0, 0, 1), 0.0052 * k, 0.0024 * k, 0.0029 * k, 0.0018 * k), 0.0018 * k), 0.0018 * k);
    for ([4]f32{ 1.04, 1.11, 1.18, 1.25 }, [4]f32{ 0.0118, 0.0080, 0.0054, 0.0032 }, [4]f32{ 0.0044, 0.0037, 0.0032, 0.0027 }, [4]f32{ 0.0044, 0.0036, 0.0030, 0.0023 }) |cu, cw, ch, cz| d = bs.smin(d, bs.sdEllipsoid(p, Vec3.init(0.0, sacrumY(c.*, cu), sacrumZ(c.*, cu)), Vec3.init(cw * k, ch * k, cz * k)), 0.0014 * k);
    return bs.smin(d, bs.sdCapsule(ps, Vec3.init(0.0062 * k, sacrumY(c.*, 1.04), sacrumZ(c.*, 1.04) - 0.0032 * k), Vec3.init(0.0060 * k, sacrumY(c.*, 0.96), sacrumZ(c.*, 0.96) - 0.0048 * k), 0.0023 * k), 0.0014 * k);
}

const SternumCtx = struct { y_top: f32, y_louis: f32, y_xiph_base: f32, y_xiph_tip: f32, z_top: f32, z_louis: f32, z_mid: f32, z_xiph_base: f32, z_xiph_tip: f32, notch: [7]Vec3, sex: f32, k: f32, male_bone: f32 };

fn sternumWScale(self: SternumCtx) f32 {
    return self.k * self.male_bone * (0.88 + 0.14 * self.sex);
}
fn sternumZ(self: SternumCtx, y: f32) f32 {
    if (y >= self.y_louis) return lerp(self.z_top, self.z_louis, clamp01((self.y_top - y) / @max(self.y_top - self.y_louis, 0.01)));
    if (y >= self.y_xiph_base) {
        const t = clamp01((self.y_louis - y) / @max(self.y_louis - self.y_xiph_base, 0.02));
        const om = 1.0 - t;
        return om * om * self.z_louis + 2.0 * om * t * (self.z_mid + 0.0014 * self.k) + t * t * self.z_xiph_base;
    }
    return lerp(self.z_xiph_base - 0.0024 * self.k, self.z_xiph_tip, clamp01((self.y_xiph_base - y) / @max(self.y_xiph_base - self.y_xiph_tip, 0.01)));
}
fn sternumHalfW(self: SternumCtx, y: f32) f32 {
    const s = sternumWScale(self);
    if (y >= self.y_louis) {
        const t = clamp01((self.y_top - y) / @max(self.y_top - self.y_louis, 0.01));
        return if (t < 0.28) lerp(0.0256 * s, 0.0326 * s, t / 0.28) else lerp(0.0326 * s, 0.0160 * s, std.math.pow(f32, (t - 0.28) / 0.72, 0.90));
    }
    if (y >= self.y_xiph_base) {
        const t = clamp01((self.y_louis - y) / @max(self.y_louis - self.y_xiph_base, 0.02));
        return lerp(0.0160 * s, 0.0118 * s, t) + (0.0052 + 0.0022 * self.sex) * s * @sin(std.math.pow(f32, t, 1.16) * std.math.pi);
    }
    const t = clamp01((self.y_xiph_base - y) / @max(self.y_xiph_base - self.y_xiph_tip, 0.01));
    const neck_pinch = 1.0 - 0.14 * @exp(-std.math.pow(f32, (t - 0.12) / 0.14, 2.0));
    const leaf = 1.0 + 0.12 * @exp(-std.math.pow(f32, (t - 0.40) / 0.22, 2.0));
    return lerp(0.0080 * s, 0.0019 * s, std.math.pow(f32, t, 0.88)) * neck_pinch * leaf;
}

fn evalSternumSdf(c: *const SternumCtx, p: Vec3) f32 {
    const k = c.k;
    const s = sternumWScale(c.*);
    const ax = @abs(p.x);
    const ps = Vec3.init(ax, p.y, p.z);
    const y_m = std.math.clamp(p.y, c.y_louis, c.y_top);
    const wm = sternumHalfW(c.*, y_m);
    const lat_m = clamp01(ax / @max(wm, 0.004));
    const tm = (0.0046 + 0.0005 * c.sex) * k * (0.94 + 0.12 * lat_m * lat_m - 0.18 * std.math.pow(f32, lat_m, 4.0));
    var d_man = sdSpanBox(ax, wm, p.y, c.y_louis, c.y_top, p.z - sternumZ(c.*, y_m), tm, 0.0009 * k);
    d_man = bs.sdSub(d_man, bs.sdEllipsoid(p, Vec3.init(0.0, c.y_top + 0.0040 * k, c.z_top), Vec3.init(0.0112 * s, 0.0120 * k, 0.028 * k)), 0.0014 * k);
    const clav_ang: f32 = 0.56;
    d_man = bs.sdSub(d_man, bs.sdEllipsoidFrame(ps, Vec3.init(0.0226 * s, c.y_top + 0.0022 * k, c.z_top + 0.0004 * k), Vec3.init(@cos(clav_ang), @sin(clav_ang), 0.0), Vec3.init(-@sin(clav_ang), @cos(clav_ang), 0.0), Vec3.init(0, 0, 1), Vec3.init(0.0086 * s, 0.0062 * k, 0.022 * k)), 0.0014 * k);
    const man_mid_y = lerp(c.y_top, c.y_louis, 0.56);
    d_man = bs.sdSub(d_man, bs.sdEllipsoid(p, Vec3.init(0.0, man_mid_y, sternumZ(c.*, man_mid_y) + tm + 0.0065 * k), Vec3.init(0.0135 * s, (c.y_top - c.y_louis) * 0.34, 0.0074 * k)), 0.0012 * k);
    const y_b = std.math.clamp(p.y, c.y_xiph_base, c.y_louis);
    const wb = sternumHalfW(c.*, y_b);
    const lat_b = clamp01(ax / @max(wb, 0.004));
    const tb = (0.0036 + 0.0004 * c.sex) * k * (0.90 + 0.16 * lat_b * lat_b - 0.16 * std.math.pow(f32, lat_b, 4.0));
    var d_body = sdSpanBox(ax, wb, p.y, c.y_xiph_base, c.y_louis, p.z - sternumZ(c.*, y_b), tb, 0.0008 * k);
    for (2..5) |ri| {
        const ry = c.notch[ri].y;
        const rz = sternumZ(c.*, ry) + tb + 0.0007 * k;
        const rw = sternumHalfW(c.*, ry) * 0.86;
        d_body = bs.smin(d_body, bs.sdCapsule(p, Vec3.init(-rw, ry, rz), Vec3.init(rw, ry, rz), 0.0015 * k), 0.0008 * k);
        d_body = bs.sdSub(d_body, bs.sdCapsule(p, Vec3.init(-rw * 0.94, ry + 0.0021 * k, rz + 0.0011 * k), Vec3.init(rw * 0.94, ry + 0.0021 * k, rz + 0.0011 * k), 0.0014 * k), 0.0006 * k);
    }
    var d = bs.smin(d_man, d_body, 0.0008 * k);
    const louis_hw = sternumHalfW(c.*, c.y_louis) * 0.98;
    d = bs.smin(d, bs.sdCapsule(p, Vec3.init(-louis_hw, c.y_louis - 0.0006 * k, c.z_louis + 0.0046 * k), Vec3.init(louis_hw, c.y_louis - 0.0006 * k, c.z_louis + 0.0046 * k), 0.0022 * k), 0.0009 * k);
    d = bs.sdSub(d, bs.sdCapsule(p, Vec3.init(-(louis_hw + 0.002 * k), c.y_louis + 0.0023 * k, c.z_louis + 0.0056 * k), Vec3.init(louis_hw + 0.002 * k, c.y_louis + 0.0023 * k, c.z_louis + 0.0056 * k), 0.0018 * k), 0.0006 * k);
    const y_x = std.math.clamp(p.y, c.y_xiph_tip, c.y_xiph_base);
    d = bs.smin(d, sdSpanBox(ax, sternumHalfW(c.*, y_x), p.y, c.y_xiph_tip, c.y_xiph_base + 0.0015 * k, p.z - sternumZ(c.*, y_x), 0.0018 * k, 0.0007 * k), 0.0007 * k);
    const xiph_hw = sternumHalfW(c.*, c.y_xiph_base) * 1.02;
    d = bs.sdSub(d, bs.sdCapsule(p, Vec3.init(-xiph_hw, c.y_xiph_base + 0.0005 * k, c.z_xiph_base + 0.0042 * k), Vec3.init(xiph_hw, c.y_xiph_base + 0.0005 * k, c.z_xiph_base + 0.0042 * k), 0.0017 * k), 0.0006 * k);
    for (0..7) |ri| {
        const nr = @as(f32, if (ri == 0) 0.0054 else if (ri == 6) 0.0044 else 0.0049) * k;
        d = bs.sdSub(d, bs.sdEllipsoid(ps, c.notch[ri].add(Vec3.init(0.0010 * k, 0, 0)), Vec3.init(nr * 1.05, nr * 0.94, 0.018 * k)), 0.0006 * k);
    }
    return d;
}

const RibProfCtx = struct { rib_idx: usize, side: f32, sex: f32, k: f32, male_bone: f32, ccj_t: f32 };

fn ribProfile(self: RibProfCtx, t: f32, theta: f32) [2]f32 {
    const k = self.k * (0.92 + 0.13 * self.sex) * (0.96 + 0.08 * (self.male_bone - 1.0) * 5.0);
    const c = @cos(theta);
    const s = @sin(theta);
    const is_floating = self.rib_idx >= 10;
    const t_ccj = std.math.clamp(self.ccj_t, 0.58, 0.85);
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
    var r_tall = @as(f32, if (is_floating) 0.0055 else if (self.rib_idx == 1) 0.0066 else 0.0079) * k;
    if (self.rib_idx >= 3 and self.rib_idx <= 7) r_tall *= 1.12 else if (self.rib_idx == 11) r_tall *= 0.88;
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
    if (t > 0.20 and t < t_ccj and c * self.side < 0.0 and s < 0.0) {
        const shaft_w = bs.smoothstep(0.20, 0.30, t) * (1.0 - bs.smoothstep(t_ccj - 0.08, t_ccj, t));
        ru += self.side * (0.0018 * k * (-c * self.side) * (-s) * shaft_w);
    }
    if (s < -0.3) ru *= 0.76;
    const twist_rad: f32 = if (self.rib_idx == 1) -self.side * 0.58 else -self.side * (0.18 + 0.02 * @as(f32, @floatFromInt(self.rib_idx)));
    const ct_w = @cos(twist_rad);
    const st_w = @sin(twist_rad);
    return .{ ru * ct_w - rv * st_w + u_shift, ru * st_w + rv * ct_w };
}

fn worldAxisDir(atlas: *const LandmarkAtlas, bone: Bone, bind_pos: Vec3, p_w: Vec3, dir: Vec3) Vec3 {
    return atlas.pt(bone, bind_pos.add(dir.mul(0.01))).sub(p_w).norm();
}

pub fn build(mesh: *QuadMesh, scene: *AnatomyScene, atlas: *const LandmarkAtlas, anchors: ?*ba.OsteoAnchors) !void {
    const sp = atlas.sp;
    const k = sp.height / 1.629;
    const male_bone = (1.0 + 0.14 * sp.sex) * std.math.clamp(sp.bone_params.robustness, 0.65, 1.50);
    const y_c1 = @import("skull.zig").basionY(sp) - 0.005 * sp.head_h;
    const y_t1 = sp.y_clavicle + (0.032 - 0.012 * sp.stylize_anime) * k;
    const y_t12 = sp.y_waist + 0.048 * k;
    const y_l5 = sp.y_iliac + 0.005 * k;
    var ys: [24]f32 = undefined;
    for (0..24) |i| {
        const y_spec: [5]f32 = if (i < 7) .{ @as(f32, @floatFromInt(i)) / 7.0, y_c1, y_t1, 0.88, 0.12 } else if (i < 19) .{ @as(f32, @floatFromInt(i - 7)) / 11.0, y_t1, y_t12, 0.80, 0.20 } else .{ @as(f32, @floatFromInt(i - 18)) / 5.0, y_t12, y_l5, 0.94, 0.06 };
        const t = y_spec[0];
        ys[i] = lerp(y_spec[1], y_spec[2], y_spec[3] * t + y_spec[4] * t * t);
    }
    const lord_amp = std.math.clamp(sp.lumbar_curve / 0.018, 0.35, 1.85);
    const lord_sex = 1.0 + 0.18 * (1.0 - sp.sex);
    const s_l5: f32 = -(0.38 + 0.06 * (1.0 - sp.sex));
    const SpineKnot = struct { idx: usize, z: f32, s: f32 };
    const knots = [7]SpineKnot{ .{ .idx = 0, .z = (-0.022 + 0.008 * sp.stylize_anime) * k, .s = 0.30 }, .{ .idx = 3, .z = (-0.011 + 0.005 * sp.stylize_anime) * k, .s = 0.0 }, .{ .idx = 7, .z = (-0.027 + 0.007 * sp.stylize_anime) * k, .s = -0.34 }, .{ .idx = 13, .z = -sp.chest_rz * 0.42, .s = 0.0 }, .{ .idx = 18, .z = -sp.waist_rz * 0.14 + 0.0025 * k * lord_amp, .s = 0.32 }, .{ .idx = 21, .z = (0.0115 * lord_amp * lord_sex) * k + sp.waist_rz * 0.022, .s = 0.0 }, .{ .idx = 23, .z = -sp.hip_rz_back * lerp(0.130, 0.110, sp.sex), .s = s_l5 } };
    var vert_pos: [24]Vec3 = undefined;
    var k_seg: usize = 0;
    for (0..24) |i| {
        while (k_seg + 1 < 6 and i > knots[k_seg + 1].idx) : (k_seg += 1) {}
        const ka = knots[k_seg];
        const kb = knots[k_seg + 1];
        const dy = @max(ys[ka.idx] - ys[kb.idx], 1e-4);
        vert_pos[i] = Vec3.init(0.0, ys[i], hermite(ka.z, ka.s * dy, kb.z, kb.s * dy, clamp01((ys[ka.idx] - ys[i]) / dy)));
    }
    var verts: [24]VertLevel = undefined;
    var thor_tp_tip_l: [12]Vec3 = undefined;
    const ux = Vec3.init(1.0, 0.0, 0.0);
    for (0..24) |i| {
        const up_raw = if (i == 0) vert_pos[0].sub(vert_pos[1]) else if (i == 23) Vec3.init(0.0, 1.0, -s_l5 * 0.88) else vert_pos[i - 1].sub(vert_pos[i + 1]);
        const uy = up_raw.norm();
        const uz = ux.cross(uy).norm();
        const pitch = if (i == 0) bs.vecLen(vert_pos[0].sub(vert_pos[1])) else if (i == 23) bs.vecLen(vert_pos[22].sub(vert_pos[23])) else 0.5 * (bs.vecLen(vert_pos[i - 1].sub(vert_pos[i])) + bs.vecLen(vert_pos[i].sub(vert_pos[i + 1])));
        const bone: Bone = if (i < 7) .neck else if (i < 14) .chest else if (i < 19) .spine_mid else .spine_low;
        var v: VertLevel = .{ .idx = i, .frame = bs.BoneFrame.fromAxes(atlas, bone, vert_pos[i], ux, uy, uz), .k = k, .male_bone = male_bone };
        if (i < 7) {
            const ct = @as(f32, @floatFromInt(i)) / 6.0;
            const neck_lat_k = std.math.clamp(sp.neck_rx / (0.0405 * k), 0.72, 1.18);
            const neck_ap_k = std.math.clamp(sp.neck_rz / (0.0435 * k), 0.74, 1.18);
            v.body_rx = lerp(0.0104, 0.0146, ct) * k * neck_lat_k;
            v.body_rz = lerp(0.0084, 0.0112, ct) * k * neck_ap_k;
            v.body_hy = @min(pitch * 0.392, 0.0068 * k);
            v.canal_rx = lerp(0.0100, 0.0092, ct) * k * (0.85 + 0.15 * neck_lat_k);
            v.canal_rz = lerp(0.0082, 0.0074, ct) * k * (0.85 + 0.15 * neck_ap_k);
            v.tp_x = (if (i == 0) @as(f32, 0.0258) else if (i == 6) 0.0256 else lerp(0.0196, 0.0228, ct)) * k * neck_lat_k;
            v.tp_y = -0.001 * k;
            v.tp_z = (if (i == 6) @as(f32, -0.0055) else -0.0020) * k * neck_ap_k;
            v.tp_rad = 0.0032 * k * neck_lat_k;
            v.sp_len_z = (if (i == 6) @as(f32, 0.0246) else if (i == 5) 0.0178 else if (i == 1) 0.0158 else lerp(0.0114, 0.0148, ct)) * k * neck_ap_k;
            v.sp_drop_y = (if (i == 6) @as(f32, 0.0064) else if (i == 1) 0.0074 else lerp(0.0058, 0.0068, ct)) * k;
            v.sp_w = (if (i == 6) @as(f32, 0.0036) else 0.0030) * k * neck_lat_k;
            v.sp_h = (if (i == 1) @as(f32, 0.0044) else 0.0037) * k;
        } else if (i < 19) {
            const ti = i - 7;
            const tt = @as(f32, @floatFromInt(ti)) / 11.0;
            v.body_rx = lerp(0.0150, 0.0222, tt) * k * male_bone;
            v.body_rz = lerp(0.0116, 0.0170, tt) * k * male_bone;
            v.body_hy = pitch * 0.395;
            v.canal_rx = 0.0084 * k;
            v.canal_rz = 0.0078 * k;
            const t_tp_scale: f32 = if (ti == 11) 0.58 else if (ti == 10) 0.76 else 1.0 + 0.14 * @sin(tt * std.math.pi);
            v.tp_x = 0.0298 * t_tp_scale * k * male_bone;
            v.tp_y = lerp(0.0035, 0.0015, tt) * k;
            v.tp_z = -(v.body_rz + v.canal_rz * 1.32 + 0.0042 * (1.0 - 0.35 * tt) * k);
            v.tp_rad = (if (ti >= 10) @as(f32, 0.0036) else 0.0043) * k * male_bone;
            const shingle = @exp(-std.math.pow(f32, (tt - 0.46) / 0.31, 2.0));
            v.sp_len_z = (0.0168 + 0.0072 * shingle) * @min(k, sp.chest_rz / 0.098) * male_bone * @as(f32, if (ti == 10) 0.94 else if (ti == 11) 0.90 else 1.0);
            v.sp_drop_y = (0.009 + 0.0235 * shingle) * k * @as(f32, if (ti == 10) 0.56 else if (ti == 11) 0.34 else 1.0);
            v.sp_w = lerp(0.0029, 0.0036, tt) * k * male_bone;
            v.sp_h = lerp(0.0042, 0.0066, tt) * k;
            thor_tp_tip_l[ti] = v.frame.toBind(Vec3.init(v.tp_x, v.tp_y, v.tp_z));
        } else {
            const li = i - 19;
            const lt = @as(f32, @floatFromInt(li)) / 4.0;
            v.body_rx = lerp(0.0230, 0.0274, lt) * k * male_bone;
            v.body_rz = lerp(0.0174, 0.0200, lt) * k * male_bone;
            v.body_hy = pitch * 0.402;
            v.body_wedge = if (li == 4) 0.16 else if (li == 3) 0.08 else 0.03;
            v.canal_rx = lerp(0.0094, 0.0108, lt) * k;
            v.canal_rz = 0.0082 * k;
            v.tp_x = ([5]f32{ 0.034, 0.038, 0.043, 0.039, 0.037 })[li] * k * male_bone;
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
        const rc = VERT_REG_CFG[@as(usize, if (i >= 19) 2 else if (i >= 7) 1 else 0)];
        const v_vert_start = mesh.verts.items.len;
        try bs.extractSdfMesh(mesh.gpa, mesh, Vec3.init(-max_x, -@max(v.body_hy * 1.55, v.sp_drop_y + v.sp_h + 0.004 * k) - pad, -(v.body_rz + v.canal_rz * 2.2 + v.sp_len_z + 0.006 * k) - pad), Vec3.init(max_x, (if (i == 1) v.body_hy + 0.016 * k else v.body_hy * 1.55) + pad, v.body_rz + pad), rc.nx, rc.ny, rc.nx, &v, evalVertebraSdf, v.frame, bs.BoneFrame.map, 2, false, .bone);
        bs.stampPart(mesh, v_vert_start, if (i < 7) .head_neck else .torso);
        if (anchors) |anc| {
            anc.vert_body[i] = atlas.pt(bone, v.frame.origin);
            const sp_local = if (i == 0) Vec3.init(0.0, -0.0005 * k, -0.020 * k) else Vec3.init(0.0, -v.sp_drop_y, -(v.body_rz + v.canal_rz * 2.0 + v.sp_len_z));
            anc.spinous[i] = v.frame.toWorld(Vec3.init(0.0, sp_local.y, sp_local.z));
            for ([2]f32{ 1.0, -1.0 }) |side| anc.transverse[ba.sideIdx(side)][i] = v.frame.toWorld(Vec3.init(side * v.tp_x, v.tp_y, v.tp_z));
        }
    }
    for (1..23) |i| {
        const vs = verts[i];
        const vi = verts[i + 1];
        const embed = 0.0018 * k;
        try addIntervertebralDisc(mesh, atlas, vi.frame.bone, vi.frame.origin.add(vi.frame.uy.mul(@max(vi.body_hy - embed, 0.001 * k))), vi.frame.ux, vi.frame.uz, vi.body_rx, vi.body_rz, vs.frame.bone, vs.frame.origin.sub(vs.frame.uy.mul(@max(vs.body_hy - embed, 0.001 * k))), vs.frame.ux, vs.frame.uz, vs.body_rx, vs.body_rz, if (i >= 18) 0.22 else if (i < 6) 0.14 else 0.04, @backingInt(if (i < 6) spec.AnatPart.head_neck else spec.AnatPart.torso));
    }
    const v_l5 = verts[23];
    const l5_bot_bind = v_l5.frame.origin.sub(v_l5.frame.uy.mul(v_l5.body_hy));
    const sac_gap = 0.0068 * k;
    const sac_y_top = l5_bot_bind.y - sac_gap;
    const sac_z_top = l5_bot_bind.z + s_l5 * sac_gap - 0.0042 * k;
    const prom_tilt = std.math.atan(-s_l5) + 0.14 + (sp.pelvis_tilt_deg - 6.0) * (std.math.pi / 180.0) * 0.45;
    const sac_ctx = SacrumCtx{ .y_top = sac_y_top, .y_apex = sp.y_crotch + lerp(0.024, 0.018, sp.sex) * k, .z_top = sac_z_top, .z_mid = -sp.hip_rz_back * 0.62, .z_apex = -sp.hip_rz_back * 0.43, .w_top = (0.0585 - 0.0060 * sp.sex) * k, .prom_tilt = prom_tilt, .sex = sp.sex, .k = k, .male_bone = male_bone };
    const sac_pad = 0.016 * k;
    try bs.extractSdfMesh(mesh.gpa, mesh, Vec3.init(-(sac_ctx.w_top * 1.08 + sac_pad), sacrumY(sac_ctx, 1.40) - sac_pad, sac_ctx.z_mid - 0.032 * k), Vec3.init(sac_ctx.w_top * 1.08 + sac_pad, sac_ctx.y_top + 0.022 * k, @max(sac_ctx.z_top, sacrumZ(sac_ctx, 1.34)) + 0.028 * k), 42, 50, 28, &sac_ctx, evalSacrumSdf, bs.AtlasXform{ .atlas = atlas, .bone = .pelvis }, bs.AtlasXform.map, 2, false, .bone);
    try addIntervertebralDisc(mesh, atlas, .pelvis, Vec3.init(0.0, sac_y_top - 0.0012 * k, sac_z_top + 0.0028 * k), Vec3.init(1, 0, 0), Vec3.init(0.0, -@sin(prom_tilt), @cos(prom_tilt)), 0.0245 * k * male_bone, 0.0165 * k * male_bone, .spine_low, v_l5.frame.origin.sub(v_l5.frame.uy.mul(@max(v_l5.body_hy - 0.0020 * k, 0.001 * k))), v_l5.frame.ux, v_l5.frame.uz, v_l5.body_rx, v_l5.body_rz, 0.18, @backingInt(spec.AnatPart.torso));
    const torso_h = @max(sp.y_clavicle - sp.y_underbust, 0.14);
    const st_y_top = sp.y_clavicle - 0.001 * k;
    const st_y_louis = st_y_top - torso_h * lerp(0.240, 0.216, sp.sex);
    const st_y_xiph_base = st_y_top - torso_h * lerp(0.752, 0.788, sp.sex);
    const st_y_xiph_tip = st_y_xiph_base - torso_h * lerp(0.132, 0.148, sp.sex);
    const st_z_top = sp.sternumTopZ();
    const st_z_louis = sp.chest_rz * 0.83;
    const st_z_mid = sp.chest_rz * 0.93;
    var st_ctx = SternumCtx{ .y_top = st_y_top, .y_louis = st_y_louis, .y_xiph_base = st_y_xiph_base, .y_xiph_tip = st_y_xiph_tip, .z_top = st_z_top, .z_louis = st_z_louis, .z_mid = st_z_mid, .z_xiph_base = sp.chest_rz * 0.91, .z_xiph_tip = sp.chest_rz * 0.855, .notch = undefined, .sex = sp.sex, .k = k, .male_bone = male_bone };
    const body_h = st_y_louis - st_y_xiph_base;
    for ([7]f32{ lerp(st_y_top, st_y_louis, 0.28), st_y_louis, st_y_louis - body_h * 0.24, st_y_louis - body_h * 0.48, st_y_louis - body_h * 0.70, st_y_louis - body_h * 0.86, st_y_xiph_base + 0.002 * k }, 0..) |ny_v, ri| {
        st_ctx.notch[ri] = Vec3.init(sternumHalfW(st_ctx, ny_v), ny_v, sternumZ(st_ctx, ny_v));
    }
    const st_pad = 0.007 * k;
    const st_max_x = 0.036 * sternumWScale(st_ctx) + st_pad;
    try bs.extractSdfMesh(mesh.gpa, mesh, Vec3.init(-st_max_x, st_y_xiph_tip - st_pad, st_z_top - 0.015 * k), Vec3.init(st_max_x, st_y_top + 0.010 * k, st_z_mid + 0.017 * k), 38, 74, 26, &st_ctx, evalSternumSdf, bs.AtlasXform{ .atlas = atlas, .bone = .chest }, bs.AtlasXform.map, 2, false, .bone);
    const N_FULL: usize = 26;
    const N_FLOAT: usize = 18;
    var left_rib_bind: [10][N_FULL]Vec3 = undefined;
    const rib_w_k = (1.0 - 0.14 * sp.stylize_anime) * lerp(0.965, 1.020, sp.sex);
    const lower_taper = lerp(0.945, 1.035, sp.sex);
    const rib_rx = [12]f32{ sp.chest_rx * 0.530 * rib_w_k, sp.chest_rx * 0.720 * rib_w_k, sp.chest_rx * 0.830 * rib_w_k, sp.chest_rx * 0.890 * rib_w_k, sp.chest_rx * 0.920 * rib_w_k, sp.chest_rx * 0.925 * rib_w_k, lerp(sp.chest_rx * 0.905, sp.waist_rx * 0.92, 0.24) * rib_w_k * lerp(1.0, lower_taper, 0.40), lerp(sp.chest_rx * 0.865, sp.waist_rx * 0.90, 0.46) * rib_w_k * lerp(1.0, lower_taper, 0.70), lerp(sp.chest_rx * 0.805, sp.waist_rx * 0.87, 0.66) * rib_w_k * lerp(1.0, lower_taper, 0.90), lerp(sp.chest_rx * 0.730, sp.waist_rx * 0.83, 0.82) * rib_w_k * lower_taper, sp.waist_rx * lerp(0.75, 0.80, sp.sex) * rib_w_k, sp.waist_rx * lerp(0.48, 0.52, sp.sex) * rib_w_k };
    const ap_sex = lerp(0.975, 1.015, sp.sex);
    const rib_ant_z = [12]f32{ st_z_top * 1.01, st_z_louis * 1.00, sp.chest_rz * 0.935 * ap_sex, sp.chest_rz * 0.968 * ap_sex, sp.chest_rz * 0.980 * ap_sex, sp.chest_rz * 0.978 * ap_sex, sp.chest_rz * 0.960 * ap_sex, lerp(sp.chest_rz * 0.925, sp.waist_rz * 0.94, 0.26) * ap_sex, lerp(sp.chest_rz * 0.870, sp.waist_rz * 0.90, 0.48) * ap_sex, lerp(sp.chest_rz * 0.800, sp.waist_rz * 0.84, 0.70) * ap_sex, sp.waist_rz * 0.24, -sp.waist_rz * 0.22 };
    const rib_post_extra = [12]f32{ 0.003, 0.007, 0.010, 0.012, 0.013, 0.013, 0.012, 0.011, 0.010, 0.008, 0.006, 0.004 };
    const rib_lat_drop = [12]f32{ 0.023, 0.036, 0.050, 0.062, 0.072, 0.080, 0.086, 0.088, 0.084, 0.074, 0.054, 0.032 };
    const cage_h_k = std.math.clamp(torso_h / (0.215 * k), 0.72, 1.15);
    const obl_sex = lerp(1.045, 0.985, sp.sex) * cage_h_k;
    const arch_p0 = Vec3.init(st_ctx.notch[6].x - 0.0016 * k, st_ctx.notch[6].y, st_ctx.notch[6].z);
    const iliac_clearance_y = sp.y_iliac + (0.074 + 0.018 * sp.sex) * k * (1.0 - 0.22 * sp.stylize_anime);
    const arch_p1 = Vec3.init(rib_rx[9] * lerp(0.74, 0.87, sp.sex), @max(st_ctx.notch[6].y - lerp(0.136, 0.128, sp.sex) * cage_h_k * k, @max(lerp(ys[19], ys[20], 0.45), iliac_clearance_y)), lerp(rib_ant_z[9] * 0.90, arch_p0.z * 0.60, 0.30));
    const arch_x_pow = lerp(1.16, 0.82, sp.sex);
    const evalArch = struct {
        fn run(p0: Vec3, p1: Vec3, xp: f32, s_in: f32) Vec3 {
            const s = clamp01(s_in);
            return Vec3.init(lerp(p0.x, p1.x, std.math.pow(f32, s, xp)), lerp(p0.y, p1.y, std.math.pow(f32, s, 0.92)), lerp(p0.z, p1.z, std.math.pow(f32, s, 1.85)));
        }
    }.run;
    for (0..12) |r| {
        const v = verts[7 + r];
        const tp_l = thor_tp_tip_l[r];
        const is_floating = r >= 10;
        const n_st: usize = if (is_floating) N_FLOAT else N_FULL;
        var bind_pts_l: [N_FULL]Vec3 = undefined;
        var rib_ccj_t: f32 = 0.72;
        const p_head = Vec3.init(v.body_rx * 0.84, v.frame.origin.y - 0.001 * k, v.frame.origin.z - v.body_rz * 0.12);
        if (!is_floating) {
            const p_end: Vec3 = if (r < 7) Vec3.init(st_ctx.notch[r].x - 0.0018 * k, st_ctx.notch[r].y, st_ctx.notch[r].z) else left_rib_bind[r - 1][27 - r].add(Vec3.init(0.0005 * k, (-0.0018 + @as(f32, @floatFromInt(r - 7)) * 0.0001) * k, -0.0003 * k));
            const p_tub = if (r == 0) Vec3.init(tp_l.x + 0.001 * k, lerp(p_head.y, p_end.y, 0.12), tp_l.z + 0.004 * k) else Vec3.init(tp_l.x + 0.0015 * k, tp_l.y, tp_l.z + 0.0032 * k);
            const p_angle = Vec3.init(@max(p_tub.x + 0.011 * k, rib_rx[r] * 0.58), if (r == 0) lerp(p_head.y, p_end.y, 0.28) else v.frame.origin.y - rib_lat_drop[r] * 0.24 * obl_sex * k, tp_l.z - rib_post_extra[r] * k);
            var p_ccj: Vec3 = undefined;
            var y_lat_dome: f32 = undefined;
            if (r >= 6) {
                p_ccj = evalArch(arch_p0, arch_p1, arch_x_pow, ([4]f32{ 0.32, 0.56, 0.78, 1.00 })[r - 6]);
                y_lat_dome = lerp(p_angle.y, p_ccj.y, 0.60);
            } else {
                const y_nadir = if (r == 0) lerp(p_head.y, p_end.y, 0.87) else if (r == 1) lerp(p_head.y, p_end.y, 0.88) else @min(p_head.y - rib_lat_drop[r] * obl_sex * k, p_end.y - @as(f32, if (r < 4) 0.010 else if (r == 4) 0.022 else 0.036) * cage_h_k * k);
                const x_ccj = lerp(rib_rx[r] * @as(f32, if (r == 0) 0.80 else if (r == 5) 0.78 else 0.73), p_end.x, @as(f32, if (r == 0) 0.42 else if (r == 5) 0.32 else 0.30));
                p_ccj = Vec3.init(x_ccj, y_nadir, lerp(rib_ant_z[r] * 0.97, p_end.z, 0.34));
                y_lat_dome = if (r == 0) lerp(p_head.y, p_end.y, 0.60) else if (r == 1) lerp(p_head.y, p_end.y, 0.54) else lerp(p_angle.y, y_nadir, 0.66);
            }
            const ctrl = [6]Vec3{ p_head, p_tub, p_angle, Vec3.init(rib_rx[r], y_lat_dome, lerp(p_angle.z, rib_ant_z[r], 0.53)), p_ccj, p_end };
            var kt: [6]f32 = undefined;
            var tang: [6]Vec3 = undefined;
            bs.computeChordHermiteTangents(&ctrl, 0.004 * k, &kt, &tang);
            rib_ccj_t = kt[4];
            if (r == 6) {
                const arch_t0 = evalArch(arch_p0, arch_p1, arch_x_pow, 0.0).sub(evalArch(arch_p0, arch_p1, arch_x_pow, 0.14)).norm();
                const arch_t4 = evalArch(arch_p0, arch_p1, arch_x_pow, 0.30).sub(evalArch(arch_p0, arch_p1, arch_x_pow, 0.48)).norm();
                tang[4] = tang[4].mul(0.45).add(arch_t4.mul(bs.vecLen(tang[4]) * 0.55));
                tang[5] = tang[5].mul(0.22).add(arch_t0.mul(bs.vecLen(tang[5]) * 0.78));
            } else if (r >= 7) {
                const ref_idx: usize = 27 - r;
                const parent_dir = left_rib_bind[r - 1][ref_idx + 1].sub(left_rib_bind[r - 1][ref_idx - 1]).norm();
                tang[5] = tang[5].mul(0.12).add(parent_dir.mul(bs.vecLen(tang[5]) * 0.88));
                tang[4] = tang[4].mul(0.42).add(ctrl[5].sub(ctrl[4]).norm().mul(bs.vecLen(tang[4]) * 0.58));
            } else if (r == 5) {
                tang[5] = tang[5].mul(0.90);
            }
            bs.sampleHermiteChain(&ctrl, &kt, &tang, bind_pts_l[0..N_FULL]);
            left_rib_bind[r] = bind_pts_l;
        } else {
            const arc_end_z = rib_ant_z[r] + (if (r == 10) @as(f32, 0.006) else 0.004) * k;
            const drop_eff = (if (r == 11) rib_lat_drop[r] + 0.004 else rib_lat_drop[r]) * obl_sex * k;
            const ctrl_f = [4]Vec3{ p_head, Vec3.init(rib_rx[r] * 0.46, v.frame.origin.y - drop_eff * 0.24, p_head.z - (if (r == 10) @as(f32, 0.020) else 0.015) * k), Vec3.init(rib_rx[r] * 0.90, v.frame.origin.y - drop_eff * 0.68, lerp(p_head.z - 0.016 * k, arc_end_z, 0.52)), Vec3.init(if (r == 10) rib_rx[r] * 0.84 else rib_rx[r] * 0.88, v.frame.origin.y - drop_eff, arc_end_z) };
            var ktf: [4]f32 = undefined;
            var tang_f: [4]Vec3 = undefined;
            bs.computeChordHermiteTangents(&ctrl_f, 0.004 * k, &ktf, &tang_f);
            bs.sampleHermiteChain(&ctrl_f, &ktf, &tang_f, bind_pts_l[0..N_FLOAT]);
        }
        for ([2]f32{ 1.0, -1.0 }) |side| {
            var posed_pts: [N_FULL]Vec3 = undefined;
            for (0..n_st) |si| {
                const t = @as(f32, @floatFromInt(si)) / @as(f32, @floatFromInt(n_st - 1));
                const bp = Vec3.init(bind_pts_l[si].x * side, bind_pts_l[si].y, bind_pts_l[si].z);
                posed_pts[si] = if (v.frame.bone == .chest or is_floating) atlas.pt(v.frame.bone, bp) else atlas.pt2(v.frame.bone, 1.0 - t, .chest, t, bp);
            }
            try bs.addSculptedTube(mesh, posed_pts[0..n_st], Vec3.init(0, 1, 0), if (is_floating) 10 else 12, RibProfCtx{ .rib_idx = r, .side = side, .sex = sp.sex, .k = k, .male_bone = male_bone, .ccj_t = rib_ccj_t }, ribProfile, .bone);
            var prx_pts: [8]Vec3 = undefined;
            for (0..8) |pi| prx_pts[pi] = posed_pts[(pi * (n_st - 1)) / 7];
            const r_u = (if (r == 0) @as(f32, 0.0052) else 0.0032) * k;
            const r_v = (if (r == 0) @as(f32, 0.0032) else 0.0064) * k;
            try bs.addBoneProxy(scene, "b_rib", &prx_pts, &@as([8]f32, @splat(r_u)), &@as([8]f32, @splat(r_v)), Vec3.init(0, 1, 0));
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
    var col_pts: [12]Vec3 = undefined;
    var col_ru: [12]f32 = undefined;
    var col_rv: [12]f32 = undefined;
    var spn_pts: [12]Vec3 = undefined;
    for (0..12) |pi| {
        const v = verts[23 - (pi * 23) / 11];
        col_pts[pi] = atlas.pt(v.frame.bone, v.frame.origin);
        col_ru[pi] = v.body_rx;
        col_rv[pi] = v.body_rz;
        spn_pts[pi] = v.frame.toWorld(Vec3.init(0.0, -v.sp_drop_y, -(v.body_rz + v.canal_rz * 2.0 + v.sp_len_z)));
    }
    var sac_pts: [6]Vec3 = undefined;
    var sac_ru: [6]f32 = undefined;
    var sac_rv: [6]f32 = undefined;
    var st_pts: [6]Vec3 = undefined;
    var st_ru: [6]f32 = undefined;
    var st_rv: [6]f32 = undefined;
    for (0..6) |si| {
        const t = @as(f32, @floatFromInt(si)) / 5.0;
        const u = t * 1.25;
        sac_pts[si] = atlas.pt(.pelvis, Vec3.init(0.0, sacrumY(sac_ctx, u), sacrumZ(sac_ctx, u)));
        sac_ru[si] = if (u <= 1.0) sacrumHalfW(sac_ctx, u) else 0.006 * k;
        sac_rv[si] = lerp(0.013 * k, 0.004 * k, clamp01(u));
        const y = lerp(st_y_top, st_y_xiph_tip, t);
        st_pts[si] = atlas.pt(.chest, Vec3.init(0.0, y, sternumZ(st_ctx, y)));
        st_ru[si] = sternumHalfW(st_ctx, y);
        st_rv[si] = lerp(0.006 * k, 0.003 * k, t);
        if (anchors) |anc| {
            const sz = sternumZ(st_ctx, y) + 0.005 * k;
            const hw = sternumHalfW(st_ctx, y) * 0.85;
            anc.sternum_line[si] = atlas.pt(.chest, Vec3.init(0.0, y, sz));
            anc.sternum_edge[0][si] = atlas.pt(.chest, Vec3.init(hw, y, sz));
            anc.sternum_edge[1][si] = atlas.pt(.chest, Vec3.init(-hw, y, sz));
        }
    }
    const fwd = Vec3.init(0, 0, 1);
    try bs.addBoneProxies(scene, &.{ bs.proxy("b_vertebral_column", col_pts, col_ru, col_rv, fwd), bs.proxy("b_spinous_processes", spn_pts, @as([12]f32, @splat(0.0065 * k * male_bone)), @as([12]f32, @splat(0.0090 * k * male_bone)), fwd), bs.proxy("b_sacrum", sac_pts, sac_ru, sac_rv, fwd), bs.proxy("b_sternum", st_pts, st_ru, st_rv, fwd) });
    if (anchors) |anc| {
        for (0..4) |si| {
            const u = @as(f32, @floatFromInt(si)) / 3.0 * 0.92;
            const sy = sacrumY(sac_ctx, u);
            const sz = sacrumZ(sac_ctx, u) - 0.008 * k;
            anc.sacrum_crest[si] = atlas.pt(.pelvis, Vec3.init(0.0, sy, sz));
            const sw = sacrumHalfW(sac_ctx, u) * 0.85;
            anc.sacrum_lat[0][si] = atlas.pt(.pelvis, Vec3.init(sw, sy, sz + 0.004 * k));
            anc.sacrum_lat[1][si] = atlas.pt(.pelvis, Vec3.init(-sw, sy, sz + 0.004 * k));
        }
    }
}
