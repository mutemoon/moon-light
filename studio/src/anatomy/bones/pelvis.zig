const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../../core/spec.zig");
const ansur = @import("../../core/ansur2.zig");
const qm = @import("../../core/quadmesh.zig");
const sys = @import("../system.zig");
const bs = @import("sculpt.zig");
const ba = @import("../anchors.zig");

const Vec3 = math.Vec3;
const LandmarkAtlas = ansur.LandmarkAtlas;
const QuadMesh = qm.QuadMesh;
const AnatomyScene = sys.AnatomyScene;
const lerp = bs.lerp;
const lerpV = bs.lerpV;

const WING_COLS: usize = 21;
const WING_ROWS: usize = 7;
const CREST_PTS: usize = 25;
const IP_PTS: usize = 11;
const SR_PTS: usize = 9;
const WING_GROUPS: usize = 5;

const Lm = enum { asis, aiis, tub, apex, post_bend, psis, piis, isch_tub, isch_tub_post, isch_mid, post_acet, isch_ram_join, isch_spine_tip, sym_c, pub_top, pub_bot, pub_tub, pecten_med, pecten_lat, acet_ant, ip_med, ip_lat };
const OsCoxaCtx = struct { k: f32, sex: f32, st: f32, wing_pts: [WING_ROWS][WING_COLS]Vec3, wing_grp_bmin: [WING_GROUPS]Vec3, wing_grp_bmax: [WING_GROUPS]Vec3, crest_pts: [CREST_PTS]Vec3, crest_r: [CREST_PTS]f32, wing_bmin: Vec3, wing_bmax: Vec3, fossa_center: Vec3, si_center: Vec3, ant_notch_c: Vec3, wing_ops: bs.OpBuf(12), body_ops: bs.OpBuf(84), acet_c: Vec3, acet_r_outer: f32, lms: [@typeInfo(Lm).@"enum".field_names.len]Vec3, arch_c: Vec3, arch_rad: Vec3, obt_c: Vec3, obt_u: Vec3, obt_v: Vec3, obt_n: Vec3, obt_ru: f32, obt_rv: f32, obt_tri: f32, sym_cut_x: f32 };

fn oxPt(ctx: *const OsCoxaCtx, id: Lm) Vec3 {
    return ctx.lms[@backingInt(id)];
}

const SymphysisDiscCtx = struct { c: Vec3, ux: Vec3, uy: Vec3, uz: Vec3, rad: Vec3, arch_c: Vec3, arch_rad: Vec3, k: f32 };
const PelvisXform = struct {
    atlas: *const LandmarkAtlas,
    side: f32,
    fn map(ctx: PelvisXform, lp: Vec3) Vec3 {
        return ctx.atlas.pt(.pelvis, if (ctx.side == 0.0) lp else Vec3.init(ctx.side * lp.x, lp.y, lp.z));
    }
};

inline fn segSq(ab: Vec3, pa: Vec3) f32 {
    const e = ab.mul(std.math.clamp(ab.dot(pa) / @max(ab.dot(ab), 1e-10), 0.0, 1.0)).sub(pa);
    return e.dot(e);
}

inline fn sdTriSq(p: Vec3, a: Vec3, b: Vec3, c: Vec3) f32 {
    const ab = b.sub(a);
    const bc = c.sub(b);
    const ca = a.sub(c);
    const nor = ab.cross(c.sub(a));
    const nor2 = nor.dot(nor);
    const pa = p.sub(a);
    if (nor2 < 1e-12) return segSq(ab, pa);
    const pb = p.sub(b);
    const pc = p.sub(c);
    if (nor.cross(ab).dot(pa) >= 0.0 and nor.cross(bc).dot(pb) >= 0.0 and nor.cross(ca).dot(pc) >= 0.0) {
        const dn = nor.dot(pa);
        return (dn * dn) / nor2;
    }
    return @min(segSq(ab, pa), @min(segSq(bc, pb), segSq(ca, pc)));
}

fn ArchPts(comptime N: usize) type {
    return struct { pts: [N]Vec3, rw: [N]f32, rt: [N]f32 };
}

fn sampleArch(comptime N: usize, ctrl: []const Vec3, rw0: f32, rw1: f32, rt0: f32, rt1: f32, pw: f32, pt: f32, s: f32) ArchPts(N) {
    var r: ArchPts(N) = undefined;
    for (0..N) |i| {
        const u = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(N - 1));
        const sin_u = @sin(u * std.math.pi);
        r.pts[i] = bs.evalCatmullRom(ctrl, u);
        r.rw[i] = (lerp(rw0, rw1, u) - pw * sin_u) * s;
        r.rt[i] = (lerp(rt0, rt1, u) - pt * sin_u) * s;
    }
    return r;
}

fn buildOsCoxaCtx(atlas: *const LandmarkAtlas) OsCoxaCtx {
    var out: OsCoxaCtx = undefined;
    const sp = atlas.sp;
    const k = sp.height / 1.629;
    const sex = bs.clamp01(sp.sex);
    const st = bs.clamp01(sp.stylize_anime);
    out.k = k;
    out.sex = sex;
    out.st = st;
    const bulk = (1.0 + 0.12 * sex) * (1.0 - 0.06 * st) * std.math.clamp(sp.bone_params.robustness, 0.65, 1.50);
    const bulk_eval = (1.0 + 0.11 * sex) * (1.0 - 0.06 * st);
    const acet_c = Vec3.init(sp.hip_x, sp.y_hip_joint, 0.0);
    const acet_dir = Vec3.init(0.735, -0.630, 0.250).norm();
    const acet_f = bs.makeFrame(acet_dir, Vec3.init(0, 1, 0));
    const acet_r_inner = (0.0222 + 0.0016 * sex) * k * (1.0 - 0.14 * st);
    const acet_r_outer = acet_r_inner + (0.0074 + 0.0012 * sex) * k * (1.0 - 0.08 * st);
    out.acet_c = acet_c;
    out.acet_r_outer = acet_r_outer;
    const sac_top = sp.y_iliac - 0.0155 * k;
    const sac_apex = sp.y_crotch + lerp(0.024, 0.018, sex) * k;
    const y_crest_top = sp.y_iliac + (0.049 + 0.017 * sex) * k * (1.0 - 0.22 * st);
    const flare_x = sp.hip_rx * (0.795 - 0.075 * sex - 0.040 * st);
    const asis_x = sp.hip_rx * (0.640 - 0.060 * sex - 0.030 * st);
    const psis_x = (0.0475 - 0.0055 * sex) * k;
    const piis_x = (0.0465 - 0.0055 * sex) * k;
    const p_asis = Vec3.init(asis_x, sp.y_iliac - (0.014 - 0.004 * sex) * k, sp.hip_rz_front * (0.78 - 0.02 * sex));
    const p_tub = Vec3.init(flare_x, y_crest_top - (0.0175 - 0.0010 * sex) * k, sp.hip_rz_front * 0.36);
    const p_apex = Vec3.init(flare_x * (0.815 - 0.018 * sex), y_crest_top, -0.015 * k);
    const p_psis = Vec3.init(psis_x, lerp(sac_top, sac_apex, 0.07 - 0.02 * sex), -sp.hip_rz_back * 0.75);
    const p_post_bend = Vec3.init(lerp(psis_x, flare_x, 0.48 - 0.04 * sex), lerp(p_apex.y, p_psis.y, 0.14), -sp.hip_rz_back * 0.48);
    const p_piis = Vec3.init(piis_x, lerp(sac_top, sac_apex, 0.34), -sp.hip_rz_back * 0.67);
    const p_aiis = Vec3.init(sp.hip_rx * (0.520 - 0.042 * sex - 0.020 * st), sp.y_hip_joint + (0.029 + 0.004 * sex) * k, sp.hip_rz_front * (0.57 - 0.02 * sex));
    const brim_x = acet_c.x - acet_r_inner * 0.72 - (0.0060 + 0.0040 * sex) * k;
    const p_si_root = Vec3.init((0.0490 - 0.0050 * sex) * k, lerp(sac_top, sac_apex, 0.20), -sp.hip_rz_back * 0.37);
    const p_si_sup = Vec3.init((0.0490 - 0.0050 * sex) * k, lerp(sac_top, sac_apex, 0.09), -sp.hip_rz_back * 0.49);
    const p_si_inf = Vec3.init((0.0445 - 0.0055 * sex) * k, lerp(sac_top, sac_apex, 0.44), -sp.hip_rz_back * 0.50);
    const p_arc_mid = Vec3.init(brim_x + 0.002 * k, sp.y_hip_joint + (0.019 + 0.002 * sex) * k, -0.002 * k);
    const p_iliopubic = Vec3.init(lerp(brim_x + 0.005 * k, acet_c.x - 0.007 * k, 0.48), sp.y_hip_joint + 0.005 * k, sp.hip_rz_front * 0.36);
    const crest_ctrl = [_]Vec3{ p_asis, Vec3.init(lerp(asis_x, flare_x, 0.75), lerp(p_asis.y, p_tub.y, 0.66), sp.hip_rz_front * 0.58), p_tub, Vec3.init(lerp(flare_x, p_apex.x, 0.44), y_crest_top - 0.0038 * k, 0.010 * k), p_apex, p_post_bend, Vec3.init(lerp(p_post_bend.x, psis_x, 0.62), lerp(p_post_bend.y, p_psis.y, 0.44), -sp.hip_rz_back * 0.65), p_psis };
    const base_ctrl = [_]Vec3{ p_aiis, Vec3.init(acet_c.x - 0.007 * k, acet_c.y + 0.020 * k, 0.018 * k), Vec3.init(acet_c.x - 0.015 * k, acet_c.y + 0.022 * k, -0.008 * k), Vec3.init(lerp(brim_x + 0.004 * k, p_si_root.x + 0.005 * k, 0.52), lerp(acet_c.y + 0.025 * k, p_si_root.y, 0.55), -0.030 * k), Vec3.init(p_si_root.x + 0.002 * k, lerp(p_si_root.y, p_piis.y, 0.45), -sp.hip_rz_back * 0.49), p_piis };
    var wing_pts: [WING_ROWS][WING_COLS]Vec3 = undefined;
    for (0..WING_COLS) |ci| {
        const u = @as(f32, @floatFromInt(ci)) / @as(f32, @floatFromInt(WING_COLS - 1));
        const p_bot = bs.evalCatmullRom(&base_ctrl, u);
        const p_top = bs.evalCatmullRom(&crest_ctrl, u);
        wing_pts[0][ci] = p_bot;
        wing_pts[WING_ROWS - 1][ci] = p_top;
        const fossa_bell = @exp(-std.math.pow(f32, (u - 0.36) / 0.29, 2.0));
        const post_s = @exp(-std.math.pow(f32, (u - 0.80) / 0.16, 2.0));
        const ant_notch = @exp(-std.math.pow(f32, u / 0.075, 2.0));
        const post_notch = @exp(-std.math.pow(f32, (1.0 - u) / 0.085, 2.0));
        const fossa_scale = (1.0 - 0.24 * sex) * (1.0 - 0.14 * st);
        for (1..WING_ROWS - 1) |ri| {
            const vt = @as(f32, @floatFromInt(ri)) / @as(f32, @floatFromInt(WING_ROWS - 1));
            const arch = @sin(vt * std.math.pi);
            var q = lerpV(p_bot, p_top, vt);
            q.x += (0.0140 * fossa_bell * fossa_scale - 0.0045 * post_s) * arch * k;
            q.z += (-0.0088 * fossa_bell + 0.0038 * post_s - 0.0092 * ant_notch + 0.0044 * post_notch) * arch * k;
            q.y += 0.0032 * fossa_bell * arch * k;
            wing_pts[ri][ci] = q;
        }
    }
    var crest_pts: [CREST_PTS]Vec3 = undefined;
    var crest_r: [CREST_PTS]f32 = undefined;
    for (0..CREST_PTS) |ci| {
        const u = @as(f32, @floatFromInt(ci)) / @as(f32, @floatFromInt(CREST_PTS - 1));
        crest_pts[ci] = bs.evalCatmullRom(&crest_ctrl, u);
        const tub_bump = @exp(-std.math.pow(f32, (u - 0.28) / 0.18, 2.0)) * 0.0020;
        const psis_bump = @exp(-std.math.pow(f32, (u - 1.00) / 0.15, 2.0)) * 0.0014;
        const asis_bump = @exp(-std.math.pow(f32, u / 0.10, 2.0)) * 0.0007;
        crest_r[ci] = (0.0064 + tub_bump + psis_bump + asis_bump) * k * bulk;
    }
    var wbmin = Vec3.init(1e6, 1e6, 1e6);
    var wbmax = Vec3.init(-1e6, -1e6, -1e6);
    var wing_grp_bmin: [WING_GROUPS]Vec3 = undefined;
    var wing_grp_bmax: [WING_GROUPS]Vec3 = undefined;
    const cols_per_grp: usize = (WING_COLS - 1) / WING_GROUPS;
    const pad_w = 0.022 * k;
    for (0..WING_GROUPS) |gi| {
        const c0 = gi * cols_per_grp;
        const c1 = if (gi + 1 == WING_GROUPS) WING_COLS - 1 else (gi + 1) * cols_per_grp;
        var gmin = Vec3.init(1e6, 1e6, 1e6);
        var gmax = Vec3.init(-1e6, -1e6, -1e6);
        for (0..WING_ROWS) |ri| {
            for (c0..c1 + 1) |ci| {
                gmin = sys.vecMin(gmin, wing_pts[ri][ci]);
                gmax = sys.vecMax(gmax, wing_pts[ri][ci]);
            }
        }
        wing_grp_bmin[gi] = gmin.sub(Vec3.init(pad_w, pad_w, pad_w));
        wing_grp_bmax[gi] = gmax.add(Vec3.init(pad_w, pad_w, pad_w));
        wbmin = sys.vecMin(wbmin, wing_grp_bmin[gi]);
        wbmax = sys.vecMax(wbmax, wing_grp_bmax[gi]);
    }
    const p_post_acet = Vec3.init(acet_c.x - 0.016 * k, acet_c.y - 0.011 * k, -0.021 * k);
    const p_isch_tub = Vec3.init(sp.hip_x * (0.650 - 0.088 * sex), @max(sp.y_crotch + (0.025 - 0.008 * sex) * k, sp.y_crotch + 0.018), -0.021 * k);
    const p_isch_tub_post = Vec3.init(p_isch_tub.x + (0.004 - 0.001 * sex) * k, p_isch_tub.y + 0.011 * k, p_isch_tub.z - 0.009 * k);
    const p_isch_mid = lerpV(p_post_acet, p_isch_tub_post, 0.48).add(Vec3.init(-0.002 * k, 0.002 * k, 0.002 * k));
    const p_isch_spine_base = Vec3.init(p_isch_mid.x - 0.003 * k, sp.y_hip_joint - (0.022 + 0.001 * sex) * k, p_isch_mid.z - 0.004 * k);
    const p_isch_spine_tip = Vec3.init((0.048 - 0.009 * sex) * k * (1.0 - 0.06 * st), p_isch_spine_base.y - 0.002 * k, p_isch_spine_base.z - (0.014 + 0.004 * sex) * k);
    const p_isch_ram_join = Vec3.init(p_isch_tub.x - (0.007 + 0.001 * sex) * k, p_isch_tub.y + 0.001 * k, p_isch_tub.z + 0.017 * k);
    const gsn_y_top = p_piis.y - 0.0025 * k;
    const gsn_y_bot = p_isch_spine_base.y + 0.0035 * k;
    const gsn_span_y = @max(gsn_y_top - gsn_y_bot, 0.022 * k);
    const gsn_frame = bs.makeFrame(Vec3.init(0.08, 0.96, 0.24), Vec3.init(0, 0, 1));
    const lsn_y = lerp(p_isch_tub_post.y, p_isch_spine_tip.y, 0.54);
    const lsn_z = lerp(p_isch_tub_post.z, p_isch_spine_tip.z, 0.46) - 0.009 * k;
    const z_sym = sp.hip_rz_front * (0.72 - 0.02 * sex);
    const sym_half_h = (0.0088 + 0.0028 * sex) * k * (1.0 - 0.06 * st);
    const y_sym_c = @min(p_isch_tub.y + (0.0205 + 0.0060 * sex) * k + sym_half_h, sp.y_hip_joint - (0.025 - 0.006 * sex) * k);
    const p_sym_c = Vec3.init(0.0, y_sym_c, z_sym);
    const p_pub_top = Vec3.init(0.009 * k, y_sym_c + sym_half_h, z_sym + 0.0068 * k);
    const p_pub_bot = Vec3.init(0.006 * k, y_sym_c - sym_half_h, z_sym - 0.0085 * k);
    const p_pub_tub = Vec3.init(0.021 * k, y_sym_c + sym_half_h + 0.0018 * k, z_sym + 0.0084 * k);
    const p_pub_lat_top = Vec3.init(0.026 * k, y_sym_c + sym_half_h + 0.0005 * k, z_sym + 0.0040 * k);
    const p_acet_ant = Vec3.init(acet_c.x - 0.011 * k, acet_c.y + 0.002 * k, 0.017 * k);
    const inlet_round = 1.0 - 0.48 * sex;
    const p_pecten_med = Vec3.init(lerp(p_pub_lat_top.x, p_acet_ant.x, 0.34), lerp(p_pub_lat_top.y, p_acet_ant.y, 0.36), lerp(p_pub_lat_top.z, p_acet_ant.z, 0.16) + 0.0105 * k * inlet_round);
    const p_pecten_lat = Vec3.init(lerp(p_pub_lat_top.x, p_acet_ant.x, 0.70) + 0.004 * k * inlet_round, lerp(p_pub_lat_top.y, p_acet_ant.y, 0.72), lerp(p_pub_lat_top.z, p_acet_ant.z, 0.56) + 0.0095 * k * inlet_round);
    const sr = sampleArch(SR_PTS, &.{ p_acet_ant, p_pecten_lat, p_pecten_med, p_pub_lat_top, p_pub_top }, 0.0112, 0.0078, 0.0080, 0.0058, 0.0010, 0.0006, k * bulk);
    const arch_bow = 1.0 - sex;
    const p_ip_med = Vec3.init(lerp(p_pub_bot.x, p_isch_ram_join.x, 0.36) + 0.0025 * arch_bow * k, lerp(p_pub_bot.y, p_isch_ram_join.y, 0.30 + 0.06 * sex) + 0.0020 * arch_bow * k, lerp(p_pub_bot.z, p_isch_ram_join.z, 0.35) + 0.003 * k);
    const p_ip_lat = Vec3.init(lerp(p_pub_bot.x, p_isch_ram_join.x, 0.72) + 0.0015 * arch_bow * k, lerp(p_pub_bot.y, p_isch_ram_join.y, 0.72 + 0.04 * sex) + 0.0010 * arch_bow * k, lerp(p_pub_bot.z, p_isch_ram_join.z, 0.68) + 0.003 * k);
    const ip = sampleArch(IP_PTS, &.{ p_pub_bot, p_ip_med, p_ip_lat, p_isch_ram_join, p_isch_tub }, 0.0085, 0.0114, 0.0068, 0.0092, 0.0011, 0.0009, k * bulk);
    const p_pub_lat_bot = lerpV(p_pub_bot, p_ip_med, 0.56).add(Vec3.init(0.0, 0.003 * k, 0.0));
    const arch_ry = (0.013 + 0.003 * sex) * k;
    const arch_c = Vec3.init(0.0, p_pub_bot.y - arch_ry - 0.0018 * k, p_pub_bot.z - 0.005 * k);
    const arch_rad = Vec3.init((0.0125 - 0.0030 * sex) * k * (1.0 - 0.08 * st), arch_ry, 0.022 * k);
    const p_obt_med = lerpV(p_pub_lat_top, p_pub_lat_bot, 0.50);
    const p_obt_lat = lerpV(p_acet_ant, p_isch_ram_join, 0.52).add(Vec3.init(-0.005 * k, -0.002 * k, 0.002 * k));
    const obt_c = sr.pts[SR_PTS / 2].add(ip.pts[4]).add(p_obt_med).add(p_obt_lat).mul(0.25);
    const obt_u_raw = p_obt_lat.sub(p_obt_med);
    const obt_u = obt_u_raw.norm();
    const obt_v_raw = sr.pts[SR_PTS / 2].sub(ip.pts[4]);
    var obt_n = obt_u.cross(obt_v_raw);
    if (obt_n.x < 0.0) obt_n = obt_n.mul(-1.0);
    obt_n = obt_n.norm();
    const obt_v = obt_n.cross(obt_u).norm();
    const wall_u = (0.0072 + 0.0002 * sex) * k * bulk;
    const wall_v = wall_u;
    const half_u = bs.vecLen(obt_u_raw) * 0.5;
    const half_v = bs.vecLen(obt_v_raw) * 0.5;

    const kb = k * bulk_eval;
    var wo: bs.OpBuf(12) = .{};
    const p_post_mid = lerpV(p_psis, p_piis, 0.50).add(Vec3.init(0.0, 0.0, 0.0028 * k));
    wo.coneGroup(.smin, 0.0036 * k, 0, &.{ p_psis, p_post_mid, p_piis }, &.{ 0.0072 * kb, 0.0056 * kb, 0.0064 * kb });
    wo.fcap(.smin, 0.0045 * k, p_aiis, wing_pts[0][2], Vec3.init(1.0, 0.0, 0.0), 0.0062 * kb, 0.0080 * kb, 0.0044 * kb, 0.0062 * kb);
    const pillar_base = acet_c.add(Vec3.init(0.001 * k, 0.022 * k, 0.006 * k));
    const pillar_mid = wing_pts[WING_ROWS / 2][5].add(Vec3.init(0.0018 * k, 0.0, 0.001 * k));
    wo.coneGroup(.smin, 0.0080 * k, 0, &.{ pillar_base, pillar_mid, wing_pts[WING_ROWS - 1][5] }, &.{ 0.0068 * kb, 0.0048 * kb, 0.0062 * kb });
    var bo: bs.OpBuf(84) = .{};
    bo.push();
    bo.cone(.set, 0, p_si_root, p_si_sup, 0.0092 * kb, 0.0080 * kb);
    bo.cone(.min, 0, p_si_sup, p_psis, 0.0082 * kb, 0.0072 * kb);
    bo.cone(.min, 0, p_si_root, p_si_inf, 0.0092 * kb, 0.0080 * kb);
    bo.cone(.min, 0, p_si_inf, p_piis, 0.0078 * kb, 0.0068 * kb);
    bo.cone(.min, 0, p_si_sup, wing_pts[WING_ROWS - 1][WING_COLS - 4], 0.0078 * kb, 0.0070 * kb);
    bo.push();
    bo.tri(.set, 0, p_si_root, p_si_sup, p_psis, 0.0072 * kb);
    bo.tri(.min, 0, p_si_root, p_psis, p_piis, 0.0072 * kb);
    bo.tri(.min, 0, p_si_root, p_piis, p_si_inf, 0.0074 * kb);
    bo.pop(.smin, 0.0045 * k);
    bo.pop(.smin, 0.0065 * k);
    bo.push();
    bo.ellF(.set, 0, acet_c.sub(acet_dir.mul(0.0056 * k)), acet_f.ux, acet_f.uy, acet_f.uz, Vec3.init(acet_r_outer * 0.96, acet_r_outer * 1.02, acet_r_outer * 0.96));
    bo.torus(.smin, 0.0036 * k, acet_c.add(acet_dir.mul(acet_r_inner * 0.28)), acet_dir, acet_r_inner + 0.0034 * k, 0.0046 * kb);
    bo.push();
    bo.cone(.set, 0, acet_c.add(Vec3.init(-0.004 * k, 0.019 * k, 0.003 * k)), p_arc_mid, 0.0132 * kb, 0.0098 * kb);
    bo.coneGroup(.min, 0, 0, &.{ p_si_root, p_arc_mid, p_iliopubic }, &.{ 0.0094 * kb, 0.0092 * kb, 0.0090 * kb });
    bo.pop(.smin, 0.0068 * k);
    bo.push();
    bo.tri(.set, 0, p_arc_mid, p_post_acet, p_isch_mid, 0.0080 * kb);
    bo.tri(.min, 0, p_arc_mid, p_iliopubic, p_isch_mid, 0.0076 * kb);
    bo.pop(.smin, 0.0065 * k);
    bo.pop(.smin, 0.0095 * k);
    bo.push();
    bo.cone(.set, 0, p_post_acet, p_isch_mid, 0.0124 * kb, 0.0112 * kb);
    bo.cone(.min, 0, p_isch_mid, p_isch_tub_post, 0.0112 * kb, 0.0108 * kb);
    bo.cone(.min, 0, p_isch_tub_post, p_isch_tub, 0.0108 * kb, 0.0102 * kb);
    bo.fcap(.min, 0, p_isch_tub, p_isch_ram_join, Vec3.init(0.55, 0.35, 0.75).norm(), 0.0106 * kb, 0.0094 * kb, 0.0086 * kb, 0.0074 * kb);
    const tub_f = bs.makeFrame(p_isch_tub_post.sub(p_isch_ram_join), Vec3.init(0, 1, 0));
    bo.ellF(.smin, 0.0045 * k, lerpV(p_isch_tub, p_isch_tub_post, 0.50).add(Vec3.init(0.001 * k, 0.002 * k, -0.001 * k)), tub_f.ux, tub_f.uy, tub_f.uz, Vec3.init(0.0108 * kb, 0.0116 * kb, 0.0086 * kb));
    bo.push();
    bo.cone(.set, 0, p_isch_spine_base, p_isch_spine_tip, 0.0068 * kb, 0.0032 * k);
    bo.tri(.smin, 0.0025 * k, p_isch_spine_base.add(Vec3.init(0, 0.008 * k, 0.004 * k)), p_isch_spine_base.add(Vec3.init(0, -0.006 * k, 0.004 * k)), p_isch_spine_tip, 0.0030 * k);
    bo.pop(.smin, 0.0045 * k);
    bo.pop(.smin, 0.0085 * k);
    bo.push();
    const ram_flat_ax = Vec3.init(0.12, 0.68, 0.72).norm();
    for (0..SR_PTS - 1) |si| bo.fcap(if (si == 0) .set else .min, 0, sr.pts[si], sr.pts[si + 1], ram_flat_ax, sr.rw[si], sr.rw[si + 1], sr.rt[si], sr.rt[si + 1]);
    bo.cone(.smin, 0.006 * k, p_iliopubic, p_acet_ant, 0.0092 * kb, 0.0110 * kb);
    bo.push();
    const pub_med_top = Vec3.init(-0.003 * k, p_pub_top.y, p_pub_top.z);
    const pub_med_bot = Vec3.init(-0.003 * k, p_pub_bot.y, p_pub_bot.z);
    bo.tri(.set, 0, pub_med_top, p_pub_lat_top, p_pub_lat_bot, 0.0060 * kb);
    bo.tri(.min, 0, pub_med_top, p_pub_lat_bot, pub_med_bot, 0.0060 * kb);
    bo.push();
    bo.cone(.set, 0, pub_med_top, p_pub_tub, 0.0064 * kb, 0.0056 * kb);
    bo.pop(.smin, 0.0035 * k);
    bo.pop(.smin, 0.0050 * k);
    bo.fcapGroup(.smin, 0.0055 * k, 0, &ip.pts, obt_n, &ip.rw, &ip.rt);
    bo.pop(.smin, 0.0075 * k);
    const sock_c = acet_c.add(acet_dir.mul(0.0020 * k));
    bo.push();
    bo.sph(.set, 0, sock_c, acet_r_inner * 1.00);
    bo.sph(.smin, 0.0038 * k, acet_c.add(acet_dir.mul(acet_r_inner * 0.68)), acet_r_inner * 1.10);
    bo.sph(.smin, 0.0026 * k, sock_c.sub(acet_dir.mul(acet_r_inner * 0.44)).add(Vec3.init(0, -0.003 * k, 0.002 * k)), acet_r_inner * 0.52);
    bo.cone(.smin, 0.0022 * k, acet_c.add(Vec3.init(0.002 * k, -acet_r_inner * 0.72, 0.007 * k)), acet_c.add(Vec3.init(0.013 * k, -acet_r_outer * 1.00, 0.010 * k)), 0.0044 * k, 0.0052 * k);
    bo.pop(.sub, 0.0018 * k);
    bo.ellF(.sub, 0.0038 * k, Vec3.init((0.063 - 0.006 * sex) * k, lerp(gsn_y_bot, gsn_y_top, 0.48), @min(-sp.hip_rz_back * 0.56, p_isch_spine_base.z - 0.025 * k)), gsn_frame.ux, gsn_frame.uy, gsn_frame.uz, Vec3.init(0.025 * k, @min((0.0248 - 0.0052 * sex) * k, gsn_span_y * 0.58), (0.0258 - 0.0035 * sex) * k));
    bo.cap(.sub, 0.0025 * k, Vec3.init(0.024 * k, lsn_y, lsn_z), Vec3.init(0.086 * k, lsn_y, lsn_z), (0.0090 - 0.0008 * sex) * k);
    out.wing_pts = wing_pts;
    out.wing_grp_bmin = wing_grp_bmin;
    out.wing_grp_bmax = wing_grp_bmax;
    out.crest_pts = crest_pts;
    out.crest_r = crest_r;
    out.wing_bmin = wbmin;
    out.wing_bmax = wbmax;
    out.fossa_center = wing_pts[WING_ROWS / 2][WING_COLS * 38 / 100];
    out.si_center = lerpV(p_si_root, lerpV(p_psis, p_piis, 0.5), 0.5);
    out.ant_notch_c = lerpV(p_asis, p_aiis, 0.50).add(Vec3.init(-0.002 * k, 0.001 * k, 0.0095 * k));
    out.wing_ops = wo;
    out.body_ops = bo;
    out.lms = .{ p_asis, p_aiis, p_tub, p_apex, p_post_bend, p_psis, p_piis, p_isch_tub, p_isch_tub_post, p_isch_mid, p_post_acet, p_isch_ram_join, p_isch_spine_tip, p_sym_c, p_pub_top, p_pub_bot, p_pub_tub, p_pecten_med, p_pecten_lat, p_acet_ant, p_ip_med, p_ip_lat };
    out.arch_c = arch_c;
    out.arch_rad = arch_rad;
    out.obt_c = obt_c;
    out.obt_u = obt_u;
    out.obt_v = obt_v.norm();
    out.obt_n = obt_n;
    out.obt_ru = std.math.clamp(half_u - wall_u, 0.0090 * k, half_u * 0.72);
    out.obt_rv = std.math.clamp(half_v - wall_v, 0.0088 * k, half_v * 0.72);
    out.obt_tri = (1.0 - sex) * 0.20 + sex * 0.04;
    out.sym_cut_x = 0.0028 * k;
    return out;
}

fn evalOsCoxa(ctx: *const OsCoxaCtx, p: Vec3) f32 {
    const k = ctx.k;
    const bulk = (1.0 + 0.11 * ctx.sex) * (1.0 - 0.06 * ctx.st);
    var d: f32 = 1e6;
    if (sys.aabbDist2(ctx.wing_bmin, ctx.wing_bmax, p) == 0.0) {
        var min_d2: f32 = 1e12;
        const cols_per_grp: usize = (WING_COLS - 1) / WING_GROUPS;
        for (0..WING_GROUPS) |gi| {
            if (sys.aabbDist2(ctx.wing_grp_bmin[gi], ctx.wing_grp_bmax[gi], p) > 0.0) continue;
            const c0 = gi * cols_per_grp;
            const c1 = if (gi + 1 == WING_GROUPS) WING_COLS - 1 else (gi + 1) * cols_per_grp;
            for (0..WING_ROWS - 1) |ri| {
                for (c0..c1) |ci| {
                    const p00 = ctx.wing_pts[ri][ci];
                    const p11 = ctx.wing_pts[ri + 1][ci + 1];
                    min_d2 = @min(min_d2, @min(sdTriSq(p, p00, ctx.wing_pts[ri][ci + 1], p11), sdTriSq(p, p00, p11, ctx.wing_pts[ri + 1][ci])));
                }
            }
        }
        const df = p.sub(ctx.fossa_center);
        const dsi = p.sub(ctx.si_center);
        const base_w = 1.0 - bs.smoothstep(ctx.acet_c.y + 0.015 * k, ctx.acet_c.y + 0.052 * k, p.y);
        const smooth_ht = @max((0.0050 + 0.0036 * base_w + 0.0038 * @exp(-dsi.dot(dsi) / (0.0014 * k * k)) - 0.0005 * @exp(-df.dot(df) / (0.0026 * k * k))) * k * bulk, 0.0046 * k);
        d = @sqrt(min_d2) - smooth_ht;
        const d_crest = bs.evalSdfOps(ctx.wing_ops.slice(), bs.sdRoundConeChain(p, &ctx.crest_pts, &ctx.crest_r, 0.0), p);
        d = bs.sdSub(bs.smin(d, d_crest, 0.0064 * k), bs.sdSphere(p, ctx.ant_notch_c, 0.0124 * k), 0.0036 * k);
    }
    d = bs.evalSdfOps(ctx.body_ops.slice(), d, p);
    const rel_obt = p.sub(ctx.obt_c);
    const vn = std.math.clamp(rel_obt.dot(ctx.obt_v) / @max(ctx.obt_rv, 0.005), -1.0, 1.0);
    const eff_ru = std.math.clamp(ctx.obt_ru * (1.0 + ctx.obt_tri * vn), 0.0075 * k, ctx.obt_ru * 1.12);
    const d_obt = bs.sdEllipsoid(Vec3.init(rel_obt.dot(ctx.obt_u), rel_obt.dot(ctx.obt_v), rel_obt.dot(ctx.obt_n)), Vec3{}, Vec3.init(eff_ru, ctx.obt_rv, 0.038 * k));
    d = bs.sdSub(d, d_obt, 0.0022 * k);
    d = bs.sdSub(d, bs.sdEllipsoid(p, ctx.arch_c, ctx.arch_rad), 0.0025 * k);
    return bs.smax(d, ctx.sym_cut_x - p.x, 0.0024 * k);
}

fn evalSymphysisDisc(ctx: *const SymphysisDiscCtx, p: Vec3) f32 {
    return bs.sdSub(bs.sdEllipsoidFrame(p, ctx.c, ctx.ux, ctx.uy, ctx.uz, ctx.rad), bs.sdEllipsoid(p, ctx.arch_c, ctx.arch_rad), 0.0025 * ctx.k);
}

pub fn build(mesh: *QuadMesh, scene: *AnatomyScene, atlas: *const LandmarkAtlas, anchors: ?*ba.OsteoAnchors) !void {
    const k = atlas.sp.height / 1.629;
    const ctx = buildOsCoxaCtx(atlas);
    if (anchors) |anc| {
        anc.pubic_symphysis = atlas.pt(.pelvis, oxPt(&ctx, .sym_c));
        for ([2]f32{ 1.0, -1.0 }) |side| {
            const si = ba.sideIdx(side);
            const xf: PelvisXform = .{ .atlas = atlas, .side = side };
            for (0..9) |ci| {
                const src_f = @as(f32, @floatFromInt(ci)) * @as(f32, @floatFromInt(WING_COLS - 1)) / 8.0;
                const idx_lo: usize = @min(@as(usize, @intFromFloat(@floor(src_f))), WING_COLS - 2);
                anc.iliac_crest[si][ci] = xf.map(lerpV(ctx.wing_pts[WING_ROWS - 1][idx_lo], ctx.wing_pts[WING_ROWS - 1][idx_lo + 1], src_f - @as(f32, @floatFromInt(idx_lo))));
            }
            anc.asis[si] = xf.map(oxPt(&ctx, .asis));
            anc.psis[si] = xf.map(oxPt(&ctx, .psis));
            anc.aiis[si] = xf.map(oxPt(&ctx, .aiis));
            anc.ischial_tub[si] = xf.map(oxPt(&ctx, .isch_tub_post));
            anc.pubic_crest[si] = xf.map(oxPt(&ctx, .pub_tub));
            anc.pubic_ramus_inf[si] = xf.map(oxPt(&ctx, .ip_med));
            anc.acetabulum_sup[si] = xf.map(ctx.acet_c.add(Vec3.init(0, ctx.acet_r_outer * 0.95, 0.004 * k)));
            for (0..5) |gi| anc.gluteal_ilium_arc[si][gi] = xf.map(ctx.wing_pts[WING_ROWS / 2][1 + (gi * (WING_COLS - 3)) / 4]);
        }
    }
    const bmin = Vec3.init(-0.008 * k, @min(oxPt(&ctx, .isch_tub).y, oxPt(&ctx, .pub_bot).y) - 0.022 * k, @min(@min(oxPt(&ctx, .psis).z, oxPt(&ctx, .isch_spine_tip).z) - 0.024 * k, ctx.wing_bmin.z));
    const bmax = Vec3.init(@max(@max(oxPt(&ctx, .tub).x, ctx.acet_c.x + ctx.acet_r_outer) + 0.022 * k, ctx.wing_bmax.x), @max(oxPt(&ctx, .apex).y + 0.022 * k, ctx.wing_bmax.y), @max(@max(oxPt(&ctx, .asis).z, oxPt(&ctx, .pub_tub).z) + 0.024 * k, ctx.wing_bmax.z));
    try bs.extractSdfBatch(mesh.gpa, mesh, &[_]bs.SdfBoxSpec(*const OsCoxaCtx, PelvisXform){
        .{ .bmin = bmin, .bmax = bmax, .nx = 60, .ny = 66, .nz = 60, .ctx = &ctx, .xform_ctx = .{ .atlas = atlas, .side = 1.0 }, .smooth_iters = 3, .flip_winding = false },
        .{ .bmin = bmin, .bmax = bmax, .nx = 60, .ny = 66, .nz = 60, .ctx = &ctx, .xform_ctx = .{ .atlas = atlas, .side = -1.0 }, .smooth_iters = 3, .flip_winding = true },
    }, evalOsCoxa, PelvisXform.map);
    {
        const sym_f = bs.makeFrame(oxPt(&ctx, .pub_top).sub(oxPt(&ctx, .pub_bot)).norm(), Vec3.init(0, 0, 1));
        const disc_h = bs.vecLen(oxPt(&ctx, .pub_top).sub(oxPt(&ctx, .pub_bot))) * 0.66;
        const sym_mid = lerpV(oxPt(&ctx, .pub_top), oxPt(&ctx, .pub_bot), 0.50);
        const disc_ctx: SymphysisDiscCtx = .{ .c = Vec3.init(0.0, sym_mid.y, sym_mid.z - 0.0005 * k), .ux = Vec3.init(1, 0, 0), .uy = sym_f.uy, .uz = Vec3.init(1, 0, 0).cross(sym_f.uy).norm(), .rad = Vec3.init(0.0048 * k, disc_h, 0.0064 * k), .arch_c = ctx.arch_c, .arch_rad = ctx.arch_rad, .k = k };
        const pad = 0.008 * k;
        const span = Vec3.init(disc_ctx.rad.x + pad, disc_ctx.rad.y + pad, disc_ctx.rad.y + pad);
        try bs.extractSdfMesh(mesh.gpa, mesh, disc_ctx.c.sub(span), disc_ctx.c.add(span), 10, 18, 14, &disc_ctx, evalSymphysisDisc, PelvisXform{ .atlas = atlas, .side = 0.0 }, PelvisXform.map, 2, false, .bone);
    }
    const up = Vec3.init(0, 1, 0);
    const fwd = Vec3.init(0, 0, 1);
    for ([2]f32{ 1.0, -1.0 }) |side| {
        const xf: PelvisXform = .{ .atlas = atlas, .side = side };
        try bs.addBoneProxies(scene, &.{ bs.proxy("b_ilium_crest", .{ xf.map(oxPt(&ctx, .psis)), xf.map(oxPt(&ctx, .post_bend)), xf.map(oxPt(&ctx, .apex)), xf.map(oxPt(&ctx, .tub)), xf.map(oxPt(&ctx, .asis)) }, .{ 0.011 * k, 0.012 * k, 0.012 * k, 0.012 * k, 0.010 * k }, .{ 0.009 * k, 0.010 * k, 0.010 * k, 0.010 * k, 0.009 * k }, up), bs.proxy("b_ilium_wing", .{ xf.map(oxPt(&ctx, .piis)), xf.map(ctx.wing_pts[WING_ROWS / 2][16]), xf.map(ctx.wing_pts[WING_ROWS / 2][10]), xf.map(ctx.wing_pts[WING_ROWS / 2][5]), xf.map(oxPt(&ctx, .aiis)) }, .{ 0.012 * k, 0.014 * k, 0.015 * k, 0.014 * k, 0.012 * k }, .{ 0.009 * k, 0.010 * k, 0.010 * k, 0.010 * k, 0.009 * k }, up), bs.proxy("b_pubis", .{ xf.map(ctx.acet_c), xf.map(oxPt(&ctx, .acet_ant)), xf.map(oxPt(&ctx, .pecten_lat)), xf.map(oxPt(&ctx, .pecten_med)), xf.map(oxPt(&ctx, .pub_top)), xf.map(Vec3.init(0.0, oxPt(&ctx, .sym_c).y, oxPt(&ctx, .sym_c).z)) }, .{ 0.018 * k, 0.013 * k, 0.010 * k, 0.010 * k, 0.010 * k, 0.011 * k }, .{ 0.018 * k, 0.011 * k, 0.008 * k, 0.008 * k, 0.009 * k, 0.010 * k }, up), bs.proxy("b_ischium", .{ xf.map(ctx.acet_c), xf.map(oxPt(&ctx, .post_acet)), xf.map(oxPt(&ctx, .isch_mid)), xf.map(oxPt(&ctx, .isch_tub)) }, .{ 0.018 * k, 0.014 * k, 0.012 * k, 0.013 * k }, .{ 0.018 * k, 0.013 * k, 0.011 * k, 0.012 * k }, fwd), bs.proxy("b_ischiopubic", .{ xf.map(oxPt(&ctx, .pub_bot)), xf.map(oxPt(&ctx, .ip_med)), xf.map(oxPt(&ctx, .ip_lat)), xf.map(oxPt(&ctx, .isch_ram_join)), xf.map(oxPt(&ctx, .isch_tub)) }, .{ 0.009 * k, 0.008 * k, 0.008 * k, 0.009 * k, 0.011 * k }, .{ 0.007 * k, 0.006 * k, 0.006 * k, 0.007 * k, 0.010 * k }, up) });
    }
}
