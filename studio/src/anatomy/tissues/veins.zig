const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../../core/spec.zig");
const ansur = @import("../../core/ansur2.zig");
const sys = @import("../system.zig");
const ba = @import("../anchors.zig");

const Vec3 = math.Vec3;
const Bone = spec.Bone;
const LandmarkAtlas = ansur.LandmarkAtlas;
const AnatomyScene = sys.AnatomyScene;
const clamp01 = sys.clamp01;
const lerp = sys.lerp;
const lerpV = sys.lerpV;
const vecLen = sys.vecLen;
const safeNorm = sys.safeNorm;

inline fn clampMedial(p: Vec3, side: f32, min_abs_x: f32) Vec3 {
    return if (side * p.x < min_abs_x) Vec3.init(side * min_abs_x, p.y, p.z) else p;
}

fn evalCentripetalCatmull(pts: []const Vec3, u_in: f32) Vec3 {
    const n = pts.len;
    if (n == 0) return .{};
    if (n == 1) return pts[0];
    if (n == 2) return lerpV(pts[0], pts[1], clamp01(u_in));
    var cum: [32]f32 = undefined;
    const m = @min(n, cum.len);
    cum[0] = 0.0;
    for (1..m) |i| cum[i] = cum[i - 1] + @max(vecLen(pts[i].sub(pts[i - 1])), 1e-5);
    const target = clamp01(u_in) * @max(cum[m - 1], 1e-5);
    var seg: usize = 0;
    while (seg + 1 < m - 1 and cum[seg + 1] < target) : (seg += 1) {}
    const local_t = clamp01((target - cum[seg]) / @max(cum[seg + 1] - cum[seg], 1e-5));
    const p1 = pts[seg];
    const p2 = pts[seg + 1];
    const p0 = if (seg > 0) pts[seg - 1] else p1.mul(2.0).sub(p2);
    const p3 = if (seg + 2 < m) pts[seg + 2] else p2.mul(2.0).sub(p1);
    const t1 = @max(@sqrt(vecLen(p1.sub(p0))), 1e-4);
    const t2 = t1 + @max(@sqrt(vecLen(p2.sub(p1))), 1e-4);
    const t3 = t2 + @max(@sqrt(vecLen(p3.sub(p2))), 1e-4);
    const t = lerp(t1, t2, local_t);
    const a1 = p0.mul((t1 - t) / t1).add(p1.mul(t / t1));
    const a2 = p1.mul((t2 - t) / (t2 - t1)).add(p2.mul((t - t1) / (t2 - t1)));
    const a3 = p2.mul((t3 - t) / (t3 - t2)).add(p3.mul((t - t2) / (t3 - t2)));
    const b1 = a1.mul((t2 - t) / t2).add(a2.mul(t / t2));
    const b2 = a2.mul((t3 - t) / (t3 - t1)).add(a3.mul((t - t1) / (t3 - t1)));
    return b1.mul((t2 - t) / (t2 - t1)).add(b2.mul((t - t1) / (t2 - t1)));
}

fn evalNormalPolyline(nrms: []const Vec3, u_in: f32) Vec3 {
    const n = nrms.len;
    if (n == 0) return Vec3.init(0, 0, 1);
    if (n == 1) return safeNorm(nrms[0], Vec3.init(0, 0, 1));
    const f = clamp01(u_in) * @as(f32, @floatFromInt(n - 1));
    const i: usize = @min(@as(usize, @intFromFloat(@floor(f))), n - 2);
    return safeNorm(lerpV(nrms[i], nrms[i + 1], f - @as(f32, @floatFromInt(i))), Vec3.init(0, 0, 1));
}

fn meanderOffset(tan: Vec3, sn: Vec3, u: f32, amp: f32, freq: f32, phase: f32) Vec3 {
    const binorm = safeNorm(tan.cross(sn), Vec3.init(1, 0, 0));
    const env = @sin(u * std.math.pi);
    const w1 = @sin(u * freq * std.math.tau + phase);
    const w2 = @sin(u * (freq * 1.71) * std.math.tau + phase * 1.618 + 0.75);
    return binorm.mul(amp * env * (0.45 + 0.55 * env) * (0.70 * w1 + 0.30 * w2));
}

const TrunkRef = struct { ctrl: []const Vec3, normals: []const Vec3, amp: f32, freq: f32, phase: f32 };

fn trunkPt(self: TrunkRef, u_in: f32) Vec3 {
    const u = clamp01(u_in);
    const p = evalCentripetalCatmull(self.ctrl, u);
    if (@abs(self.amp) <= 1e-6 or u <= 0.001 or u >= 0.999) return p;
    const tan = safeNorm(evalCentripetalCatmull(self.ctrl, @min(1.0, u + 0.01)).sub(evalCentripetalCatmull(self.ctrl, @max(0.0, u - 0.01))), Vec3.init(0, 1, 0));
    return p.add(meanderOffset(tan, evalNormalPolyline(self.normals, u), u, self.amp, self.freq, self.phase));
}

const VeinSpec = struct { name: []const u8, ctrl: []const Vec3, normals: []const Vec3, r0: f32, r1: f32, n_samples: usize = 20, amp: f32 = 0.0, freq: f32 = 2.2, phase: f32 = 0.0, start_taper: f32 = 1.0, end_taper: f32 = 1.0, part_mask: u16, snap_lift_mm: f32 = 1.05 };

const VeinEmitter = struct {
    scene: *AnatomyScene,
    surface: ?*const ba.TissueSurfaceSnapper,
    vr: f32,
    fn emitTrunk(self: VeinEmitter, name: []const u8, t: TrunkRef, r0: f32, r1: f32, n_samples: usize, part_mask: u16, snap_lift_mm: f32) !void {
        try self.emit(.{ .name = name, .ctrl = t.ctrl, .normals = t.normals, .r0 = r0, .r1 = r1, .n_samples = n_samples, .amp = t.amp, .freq = t.freq, .phase = t.phase, .part_mask = part_mask, .snap_lift_mm = snap_lift_mm });
    }

    fn emit(self: VeinEmitter, vs: VeinSpec) !void {
        if (vs.ctrl.len < 2) return;
        const max_pts: usize = 45;
        const n = std.math.clamp(vs.n_samples, 6, max_pts);
        var pts: [max_pts]Vec3 = undefined;
        var nrms: [max_pts]Vec3 = undefined;
        var rads: [max_pts]f32 = undefined;
        for (0..n) |i| {
            const u = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n - 1));
            pts[i] = evalCentripetalCatmull(vs.ctrl, u);
            nrms[i] = evalNormalPolyline(vs.normals, u);
            var r = self.vr * lerp(vs.r0, vs.r1, u);
            if (vs.start_taper < 0.999 and u < 0.14) {
                const st = u / 0.14;
                r *= lerp(vs.start_taper, 1.0, st * st * (3.0 - 2.0 * st));
            }
            if (vs.end_taper < 0.999 and u > 0.86) {
                const et = (1.0 - u) / 0.14;
                r *= lerp(vs.end_taper, 1.0, et * et * (3.0 - 2.0 * et));
            }
            rads[i] = @max(r, 0.00052);
        }
        if (@abs(vs.amp) > 1e-6) {
            var orig: [max_pts]Vec3 = undefined;
            @memcpy(orig[0..n], pts[0..n]);
            for (1..n - 1) |i| {
                const u = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n - 1));
                const tan = safeNorm(orig[i + 1].sub(orig[i - 1]), Vec3.init(0, 1, 0));
                pts[i] = orig[i].add(meanderOffset(tan, nrms[i], u, vs.amp, vs.freq, vs.phase));
            }
        }
        if (self.surface) |snapper| {
            for (0..n) |i| {
                const res = snapper.snapToOuterSurface(pts[i], vs.part_mask, vs.snap_lift_mm + rads[i] * 520.0, nrms[i]);
                if (res.found and res.shift_mm < 26.0) {
                    pts[i] = res.lifted_pos;
                    nrms[i] = res.normal;
                }
            }
            var prev = pts[0];
            for (1..n - 1) |i| {
                const cur = pts[i];
                pts[i] = cur.mul(0.74).add(prev.add(pts[i + 1]).mul(0.13));
                prev = cur;
            }
        }
        const max_st = sys.MAX_STATIONS;
        var start: usize = 0;
        while (start + 1 < n) {
            const end_idx = @min(start + max_st - 1, n - 1);
            const count = end_idx - start + 1;
            var st: sys.AnatStrand = .{ .name = vs.name, .layer = .vessel, .n_pts = count, .pts = undefined, .ru = undefined, .rv = undefined, .up_hint = nrms[start + count / 2], .radial_segs = 8, .skin_blend = 0.0018, .supports_skin = false, .visible = true, .part_mask = vs.part_mask };
            for (0..count) |j| {
                st.pts[j] = pts[start + j];
                const r = rads[start + j];
                st.ru[j] = r * 1.05;
                st.rv[j] = r * 0.88;
            }
            try self.scene.addStrand(st);
            if (end_idx == n - 1) break;
            start = end_idx;
        }
    }
};

const HandVeinRig = struct { h_dors: Vec3, h_rad: Vec3, h_uln: Vec3, h_dist: Vec3, hw: f32, comp1: Vec3, comp4: Vec3, ulna_head_dors: Vec3, carpal_dors_arch: Vec3, th_base: Vec3, th_mc_mid: Vec3, th_mcp: Vec3, th_dors: Vec3, mc_base: [4]Vec3, mc_mid: [4]Vec3, mc_head: [4]Vec3, mc_dors: [4]Vec3, r_mc: [4]f32 };

fn limbBasis(a: Vec3, b: Vec3, z_hint: Vec3, side: f32) struct { len: f32, ux: Vec3, uy: Vec3, uz: Vec3 } {
    const v = b.sub(a);
    const len = @max(vecLen(v), 0.12);
    const uy = v.mul(1.0 / len);
    const uz = safeNorm(z_hint.sub(uy.mul(z_hint.dot(uy))), Vec3.init(0, 0, 1));
    return .{ .len = len, .ux = safeNorm(uz.cross(uy).mul(side), Vec3.init(side, 0, 0)), .uy = uy, .uz = uz };
}

fn worldDir(at: *const LandmarkAtlas, bone: Bone, orig: Vec3, d: Vec3) Vec3 {
    return safeNorm(at.pt(bone, orig.add(d.mul(0.01))).sub(at.pt(bone, orig)), d);
}

fn handPt(orig: Vec3, ar: Vec3, ad: Vec3, al: Vec3, cr: f32, cd: f32, cl: f32) Vec3 {
    return orig.add(ar.mul(cr)).add(ad.mul(cd)).add(al.mul(cl));
}

fn buildHandVeinRig(atlas: *const LandmarkAtlas, side: f32) HandVeinRig {
    const sp = atlas.sp;
    const k = sp.height / 1.629;
    const br = k * (1.0 + 0.12 * sp.sex) * (1.0 - 0.10 * sp.stylize_anime) * std.math.clamp(sp.bone_params.robustness, 0.65, 1.50);
    const b_ua: Bone = if (side > 0) .upper_arm_l else .upper_arm_r;
    const b_fa: Bone = if (side > 0) .forearm_l else .forearm_r;
    const b_hd: Bone = if (side > 0) .hand_l else .hand_r;
    const sh = atlas.bind_joints[@backingInt(b_ua)];
    const el = atlas.bind_joints[@backingInt(b_fa)];
    const wr = atlas.bind_joints[@backingInt(b_hd)];
    const hum = limbBasis(sh.add(Vec3.init(-side * (0.002 + 0.005 * sp.stylize_anime) * k, (-0.012 + 0.008 * sp.stylize_anime) * k, -0.002 * k)), el, Vec3.init(0, 0, 1), side);
    const fa = limbBasis(el, wr, Vec3.init(0, 0, 1), side);
    const rad_p = el.add(hum.ux.mul(0.0115 * br)).add(hum.uy.mul(0.0116 * k)).add(hum.uz.mul(0.0056 * br));
    const rad = limbBasis(rad_p, wr.add(fa.ux.mul(0.0004 * br)).add(fa.uy.mul(-0.0018 * k)).add(fa.uz.mul(0.0068 * br)), Vec3.init(0, 0, 1), side);
    const uln_p = el.add(hum.ux.mul(-0.0062 * br)).add(hum.uy.mul(0.0025 * k)).add(hum.uz.mul(0.0038 * br));
    const uln = limbBasis(uln_p, wr.add(fa.ux.mul(0.0012 * br)).add(fa.uy.mul(-0.0048 * k)).add(fa.uz.mul(-0.0114 * br)), hum.uz, side);
    const h_dist_b = safeNorm(fa.uy.add(Vec3.init(side * 0.14, -0.05, 0.08)), fa.uy);
    const h_dors_b = safeNorm(Vec3.init(0, 0, 1).cross(h_dist_b).mul(side), Vec3.init(side, 0, 0));
    const h_rad_b = safeNorm(h_dist_b.cross(h_dors_b).mul(side), Vec3.init(0, 0, 1));
    const hsl = (sp.hand_len * (0.82 - 0.20 * sp.stylize_anime)) / 0.177;
    const hw = hsl * (0.82 - 0.18 * sp.stylize_anime + 0.08 * sp.sex);
    const hrob = 1.0 + 0.12 * (1.0 - sp.stylize_anime);
    const curl_k = 1.0 - 0.84 * sp.stylize_anime;
    const h_dors_w = worldDir(atlas, b_hd, wr, h_dors_b);
    const h_rad_w = worldDir(atlas, b_hd, wr, h_rad_b);
    const h_dist_w = worldDir(atlas, b_hd, wr, h_dist_b);
    const th_base_b = handPt(wr, h_rad_b, h_dors_b, h_dist_b, 0.0190 * hw, (-0.0044 + 0.0035 * sp.stylize_anime) * hw, (0.0228 + 0.012 * sp.stylize_anime) * hsl);
    const th_dir_b = safeNorm(h_rad_b.mul(0.50).add(h_dors_b.mul(-0.34 * curl_k)).add(h_dist_b.mul(0.796)), h_dist_b);
    const th_dors_b = safeNorm(sys.projectPerp(h_dors_b.mul(0.72).add(h_rad_b.mul(0.69)), th_dir_b), h_dors_b);
    const th_mcp_b = th_base_b.add(th_dir_b.mul(0.042 * hsl * (1.0 - 0.18 * sp.stylize_anime)));
    const FSpec = struct { mc_base: [3]f32, mc_head: [3]f32, r_mc: f32 };
    const fspecs = [4]FSpec{ .{ .mc_base = .{ 0.0092, 0.0006, 0.0258 }, .mc_head = .{ 0.0182, 0.0004, 0.0865 }, .r_mc = 0.0036 }, .{ .mc_base = .{ -0.0002, 0.0020, 0.0262 }, .mc_head = .{ 0.0042, 0.0024, 0.0888 }, .r_mc = 0.0037 }, .{ .mc_base = .{ -0.0082, 0.0008, 0.0260 }, .mc_head = .{ -0.0090, 0.0004, 0.0820 }, .r_mc = 0.0034 }, .{ .mc_base = .{ -0.0150, -0.0014, 0.0252 }, .mc_head = .{ -0.0208, -0.0026, 0.0758 }, .r_mc = 0.0032 } };
    var mc_base: [4]Vec3 = undefined;
    var mc_mid: [4]Vec3 = undefined;
    var mc_head: [4]Vec3 = undefined;
    var mc_dors: [4]Vec3 = undefined;
    var r_mc: [4]f32 = undefined;
    for (fspecs, 0..) |fs, fi| {
        const mc0_b = handPt(wr, h_rad_b, h_dors_b, h_dist_b, fs.mc_base[0] * hw, fs.mc_base[1] * hw, fs.mc_base[2] * hsl);
        const mc1_b = handPt(wr, h_rad_b, h_dors_b, h_dist_b, fs.mc_head[0] * hw, fs.mc_head[1] * hw, fs.mc_head[2] * hsl);
        const mc_dir_b = safeNorm(mc1_b.sub(mc0_b), h_dist_b);
        const mc_dors_b = safeNorm(sys.projectPerp(h_dors_b, mc_dir_b), h_dors_b);
        mc_base[fi] = atlas.pt(b_hd, mc0_b.add(mc_dir_b.mul(0.0055 * hw)));
        mc_mid[fi] = atlas.pt(b_hd, lerpV(mc0_b, mc1_b, 0.50).add(mc_dors_b.mul(0.0020 * hsl)));
        mc_head[fi] = atlas.pt(b_hd, mc1_b);
        mc_dors[fi] = worldDir(atlas, b_hd, mc0_b, mc_dors_b);
        r_mc[fi] = fs.r_mc * hw * hrob;
    }
    return .{ .h_dors = h_dors_w, .h_rad = h_rad_w, .h_uln = h_rad_w.mul(-1.0), .h_dist = h_dist_w, .hw = hw, .comp1 = atlas.pt(b_fa, rad_p.add(rad.ux.mul(0.0030 * br)).add(rad.uy.mul(rad.len - 0.0020 * k)).add(rad.uz.mul(0.0162 * br))), .comp4 = atlas.pt(b_fa, rad_p.add(rad.ux.mul(0.0098 * br)).add(rad.uy.mul(rad.len - 0.0015 * k)).add(rad.uz.mul(-0.0062 * br))), .ulna_head_dors = atlas.pt(b_fa, uln_p.add(uln.ux.mul(0.0068 * br)).add(uln.uy.mul(uln.len - 0.0032 * k)).add(uln.uz.mul(0.0005 * br))), .carpal_dors_arch = atlas.pt(b_hd, handPt(wr, h_rad_b, h_dors_b, h_dist_b, 0.0015 * hw, 0.0078 * hw, 0.0095 * hsl)), .th_base = atlas.pt(b_hd, th_base_b.add(th_dir_b.mul(0.005 * hw))), .th_mc_mid = atlas.pt(b_hd, lerpV(th_base_b, th_mcp_b, 0.50)), .th_mcp = atlas.pt(b_hd, th_mcp_b), .th_dors = worldDir(atlas, b_hd, th_base_b, th_dors_b), .mc_base = mc_base, .mc_mid = mc_mid, .mc_head = mc_head, .mc_dors = mc_dors, .r_mc = r_mc };
}

fn muscleOutScale(sp: spec.CharSpec, pcsa_gain: f32, sex_gain: f32, anime_soften: f32) f32 {
    const eff_mass = sp.muscle_mass * (1.0 + sex_gain * sp.sex) * (1.0 - anime_soften * sp.stylize_anime);
    const delta = (eff_mass - 1.0) * pcsa_gain;
    return (if (delta >= 0.0) 1.0 + 0.95 * delta else @max(0.26, 1.0 + 1.15 * delta)) * std.math.clamp(sp.muscle_params.belly_bulge, 0.50, 1.65);
}

pub fn build(scene: *AnatomyScene, atlas: *const LandmarkAtlas, anc: *const ba.OsteoAnchors) !void {
    try buildAttached(scene, atlas, anc, null);
}

pub fn buildAttached(scene: *AnatomyScene, atlas: *const LandmarkAtlas, anc: *const ba.OsteoAnchors, surface: ?*const ba.TissueSurfaceSnapper) !void {
    const sp = atlas.sp;
    const k = sp.height / 1.629;
    const sex = clamp01(sp.sex);
    const st = clamp01(sp.stylize_anime);
    const lean = clamp01((0.26 - sp.body_fat_pct) / 0.16);
    const vr = (0.00158 + 0.00046 * sex + 0.00022 * lean) * k * (1.0 - 0.16 * st);
    const em: VeinEmitter = .{ .scene = scene, .surface = surface, .vr = vr };
    const m_neck = (0.88 + 0.12 * sex) * (1.0 - 0.44 * st) * muscleOutScale(sp, 0.42, 0.16, 0.26);
    const m_uarm = muscleOutScale(sp, 1.15, 0.18, 0.12);
    const m_farm = muscleOutScale(sp, 0.85, 0.14, 0.14);
    const m_thigh = muscleOutScale(sp, 1.10, 0.16, 0.12);
    const m_calf = muscleOutScale(sp, 1.10, 0.15, 0.16);
    const s_arm = (0.82 + 0.18 * sex) * (1.0 - 0.14 * st) * (0.55 + 0.45 * m_uarm);
    const s_farm = (0.83 + 0.17 * sex) * (1.0 - 0.14 * st) * (0.58 + 0.42 * m_farm);
    const s_leg = (0.86 + 0.14 * sex) * (1.0 - 0.12 * st) * (0.58 + 0.42 * m_thigh);
    const s_calf = (0.86 + 0.14 * sex) * (1.0 - 0.12 * st) * (0.56 + 0.44 * m_calf);
    const head_m = spec.partBit(.head_neck);
    const torso_m = spec.partBit(.torso);
    const neck_m = head_m | torso_m;
    const up = Vec3.init(0, 1, 0);
    const down = Vec3.init(0, -1, 0);
    const ant = Vec3.init(0, 0, 1);
    const post = Vec3.init(0, 0, -1);
    for ([2]f32{ 1.0, -1.0 }) |side| {
        const si = ba.sideIdx(side);
        const lat = Vec3.init(side, 0, 0);
        const med = Vec3.init(-side, 0, 0);
        const asym_p: f32 = if (side > 0.0) 0.25 else 1.85;
        const asym_u: f32 = if (side > 0.0) 0.0 else 0.032;
        const arm_m = ba.armMask(side);
        const hand_m = ba.handMask(side);
        const leg_m = ba.legMask(side);
        const foot_m = ba.footMask(side);
        {
            const mast = anc.mastoid[si];
            const gon = anc.gonial_angle[si];
            const mbody = anc.mandible_body_lat[si];
            const cl0 = anc.clavicle_curve[si][0];
            const cl1 = anc.clavicle_curve[si][1];
            const cl2 = anc.clavicle_curve[si][2];
            const z0 = anc.zygomatic_arch[si][0];
            const z2 = anc.zygomatic_arch[si][2];
            const z3 = anc.zygomatic_arch[si][3];
            const scm_in = (0.76 + 0.16 * sex) * (1.0 - 0.72 * st);
            const scm_s_orig = anc.sternum_line[0].add(Vec3.init(side * 0.0074 * k, -0.0034 * k, 0.0034 * k));
            const scm_s_ins = lerpV(mast, anc.superior_nuchal_line[si][4], 0.14).add(Vec3.init(side * 0.0016 * k, 0.0016 * k, -0.0006 * k));
            const scm_c_orig = lerpV(cl0, cl1, 0.76 - 0.18 * st).add(Vec3.init(0, 0.0092 * k, -0.0048 * k));
            const scm_thick = (0.0046 * m_neck + 0.0012) * k;
            const out_scm_hi = safeNorm(Vec3.init(side * 0.86, 0.05, 0.50), lat);
            const out_scm_mid = safeNorm(Vec3.init(side * 0.78, 0.08, 0.62), lat);
            const out_scm_lo = safeNorm(Vec3.init(side * 0.52, 0.38, 0.76), ant);
            const ejv_p0 = lerpV(gon, mast, 0.36).add(Vec3.init(side * 0.0090 * k, 0.0072 * k, -0.0018 * k));
            const ejv_p2 = lerpV(scm_s_orig, scm_s_ins, 0.78).add(Vec3.init(side * 0.0062 * k * scm_in, 0.001 * k, 0.0045 * k * scm_in)).add(out_scm_hi.mul(scm_thick * 1.32)).add(Vec3.init(side * 0.0024 * k, -0.005 * k, 0.0022 * k));
            const ejv_ctrl = [_]Vec3{ ejv_p0, lerpV(gon, mast, 0.22).add(Vec3.init(side * 0.0092 * k, -0.0090 * k, 0.0014 * k)), ejv_p2, lerpV(scm_s_orig, scm_s_ins, 0.48).add(Vec3.init(side * 0.0064 * k * scm_in, 0, 0.0064 * k * scm_in)).add(out_scm_mid.mul(scm_thick * 1.38)).add(Vec3.init(side * 0.0046 * k, -0.006 * k, -0.0014 * k)), lerpV(scm_c_orig, mast, 0.28).add(Vec3.init(side * 0.0048 * k * scm_in, 0, 0.0018 * k * scm_in)).add(out_scm_mid.mul(scm_thick * 1.10)).add(Vec3.init(side * 0.0054 * k, -0.003 * k, -0.0018 * k)), lerpV(cl1, cl2, 0.58).add(Vec3.init(side * 0.0015 * k, 0.0145 * k, -0.0082 * k)), lerpV(cl1, cl2, 0.42).add(Vec3.init(0, 0.0028 * k, -0.0142 * k)) };
            const ejv_nrms = [_]Vec3{ out_scm_hi, out_scm_hi, out_scm_hi, out_scm_mid, out_scm_mid, out_scm_lo, out_scm_lo };
            const ejv_t: TrunkRef = .{ .ctrl = &ejv_ctrl, .normals = &ejv_nrms, .amp = 0.0012 * k, .freq = 1.6, .phase = asym_p };
            try em.emitTrunk("v_external_jugular", ejv_t, 0.78, 1.06, 22, neck_m, 1.0);
            const pa_join = trunkPt(ejv_t, 0.22 + asym_u * 0.5);
            try em.emit(.{ .name = "v_posterior_auricular", .ctrl = &.{ mast.add(Vec3.init(side * 0.0072 * k, 0.022 * k, -0.0075 * k)), mast.add(Vec3.init(side * 0.0076 * k, 0.006 * k, -0.0045 * k)), lerpV(mast, pa_join, 0.56).add(Vec3.init(side * 0.0032 * k, -0.001 * k, -0.002 * k)), pa_join }, .normals = &.{out_scm_hi}, .r0 = 0.42, .r1 = 0.64, .n_samples = 11, .amp = 0.0009 * k, .freq = 1.5, .phase = asym_p + 1.1, .start_taper = 0.72, .part_mask = head_m, .snap_lift_mm = 0.95 });
            const larynx_prom = (0.0014 + 0.0034 * sex) * (1.0 - 0.65 * st) * k;
            const sh_orig = anc.sternum_line[0].add(Vec3.init(side * 0.0062 * k, -0.0024 * k, -0.0010 * k));
            const sh_ins = anc.hyoid.add(Vec3.init(side * 0.0058 * k, 0.0060 * k, 0.0048 * k));
            const sh_mid = lerpV(sh_orig, sh_ins, 0.56).add(Vec3.init(side * 0.0005 * k, 0, 0.0032 * k + larynx_prom * 0.70));
            const out_ant_neck = safeNorm(Vec3.init(side * 0.30, 0.04, 0.95), ant);
            try em.emit(.{ .name = "v_anterior_jugular", .ctrl = &.{ sh_ins.add(Vec3.init(side * 0.0038 * k, 0.0110 * k, 0.0042 * k)), sh_ins.add(Vec3.init(side * 0.0048 * k, -0.0010 * k, 0.0046 * k)), sh_mid.add(Vec3.init(side * 0.0056 * k, 0, 0.0042 * k)), lerpV(sh_orig, sh_mid, 0.36).add(Vec3.init(side * 0.0068 * k, 0, 0.0044 * k)), lerpV(cl0, cl1, 0.34).add(Vec3.init(0, 0.0055 * k, -0.0040 * k)) }, .normals = &.{ out_ant_neck, out_ant_neck, out_ant_neck, out_ant_neck, out_scm_lo }, .r0 = 0.40, .r1 = 0.58, .n_samples = 14, .amp = 0.0009 * k, .freq = 1.8, .phase = asym_p + 2.4, .start_taper = 0.72, .part_mask = neck_m, .snap_lift_mm = 0.95 });
            const out_temp = safeNorm(Vec3.init(side * 0.94, 0.24, 0.14), lat);
            const out_front = safeNorm(Vec3.init(side * 0.62, 0.34, 0.71), ant);
            const out_par = safeNorm(Vec3.init(side * 0.86, 0.46, -0.20), lat);
            const tl = anc.temporal_line[si];
            const stv_fork = lerpV(z2, tl[2], 0.48).add(Vec3.init(side * 0.0094 * k, 0.004 * k, 0.002 * k));
            try em.emit(.{ .name = "v_superficial_temporal", .ctrl = &.{ ejv_p0.add(Vec3.init(side * 0.0026 * k, 0.015 * k, 0.0025 * k)), z3.add(Vec3.init(side * 0.0084 * k, 0.0010 * k, -0.0015 * k)), lerpV(z2, z3, 0.62).add(Vec3.init(side * 0.0096 * k, 0.019 * k, 0.0015 * k)), stv_fork }, .normals = &.{out_temp}, .r0 = 0.62, .r1 = 0.56, .n_samples = 12, .amp = 0.0011 * k, .freq = 1.6, .phase = asym_p + 0.5, .part_mask = head_m, .snap_lift_mm = 0.95 });
            try em.emit(.{ .name = "v_temporal_frontal", .ctrl = &.{ stv_fork, lerpV(tl[1], tl[2], 0.25).add(out_temp.mul(0.0080 * k)).add(Vec3.init(0, -0.005 * k, 0.007 * k)), tl[0].add(out_front.mul(0.0050 * k)).add(Vec3.init(-side * 0.002 * k, 0.008 * k, 0.006 * k)), tl[0].add(Vec3.init(-side * 0.018 * k, 0.024 * k, 0.0135 * k)) }, .normals = &.{ out_temp, out_temp, out_front, out_front }, .r0 = 0.52, .r1 = 0.28, .n_samples = 14, .amp = 0.0020 * k, .freq = 2.5, .phase = asym_p + 1.3, .end_taper = 0.68, .part_mask = head_m, .snap_lift_mm = 0.95 });
            try em.emit(.{ .name = "v_temporal_parietal", .ctrl = &.{ stv_fork, lerpV(tl[2], tl[3], 0.35).add(out_temp.mul(0.0078 * k)).add(Vec3.init(0, 0.006 * k, -0.006 * k)), tl[3].add(out_par.mul(0.0058 * k)).add(Vec3.init(-side * 0.002 * k, 0.020 * k, -0.005 * k)), tl[3].add(Vec3.init(-side * 0.014 * k, 0.038 * k, -0.005 * k)) }, .normals = &.{ out_temp, out_temp, out_par, out_par }, .r0 = 0.48, .r1 = 0.28, .n_samples = 12, .amp = 0.0019 * k, .freq = 2.3, .phase = asym_p + 2.8, .end_taper = 0.68, .part_mask = head_m, .snap_lift_mm = 0.95 });
            const out_face = safeNorm(Vec3.init(side * 0.58, 0.04, 0.81), ant);
            try em.emit(.{ .name = "v_facial", .ctrl = &.{ atlas.pt(.head, Vec3.init(side * sp.eye_x * 0.56, sp.yEye() - 0.015 * k, sp.head_d * 0.420)), z0.add(Vec3.init(-side * 0.013 * k, -0.015 * k, 0.0158 * k)), lerpV(z0, mbody, 0.54).add(Vec3.init(side * 0.0092 * k, -0.002 * k, 0.0148 * k)), mbody.add(Vec3.init(side * 0.0102 * k, -0.006 * k, 0.0080 * k)), lerpV(mbody, ejv_p2, 0.68).add(Vec3.init(side * 0.0032 * k, -0.007 * k, 0.0042 * k)) }, .normals = &.{ out_face, out_face, out_face, out_face, out_scm_hi }, .r0 = 0.34, .r1 = 0.58, .n_samples = 14, .amp = 0.0013 * k, .freq = 1.9, .phase = asym_p + 0.8, .start_taper = 0.70, .part_mask = head_m, .snap_lift_mm = 0.95 });
        }
        {
            const hr = buildHandVeinRig(atlas, side);
            const hw = hr.hw;
            const elbow_mid = lerpV(anc.hum_med_epi[si], anc.hum_lat_epi[si], 0.5);
            const wrist_mid = lerpV(anc.radial_styloid[si], anc.ulnar_styloid[si], 0.5);
            const ua_down = safeNorm(elbow_mid.sub(anc.hum_head[si]), down);
            const ua_lat = safeNorm(sys.projectPerp(anc.hum_lat_epi[si].sub(anc.hum_med_epi[si]), ua_down), lat);
            const ua_med = ua_lat.mul(-1.0);
            const ua_ant = safeNorm(ua_down.cross(ua_lat).mul(side), ant);
            const fa_down = safeNorm(wrist_mid.sub(elbow_mid), ua_down);
            const hand_dors = safeNorm(sys.projectPerp(anc.carpal_dorsal[si].sub(anc.carpal_volar[si]), fa_down), lat);
            const hand_palm = hand_dors.mul(-1.0);
            const hand_rad = safeNorm(sys.projectPerp(anc.radial_styloid[si].sub(anc.ulnar_styloid[si]), fa_down), ant);
            const hand_uln = hand_rad.mul(-1.0);
            const fa_mid_rad = safeNorm(ua_lat.mul(0.55).add(ua_ant.mul(0.45)).add(hand_rad.mul(0.50)), hand_rad);
            const fa_mid_flex = safeNorm(ua_ant.mul(0.50).add(ua_med.mul(0.50)).add(hand_palm.mul(0.45)), hand_palm);
            const fa_mid_ext = safeNorm(ua_ant.mul(-0.45).add(ua_lat.mul(0.55)).add(hand_dors.mul(0.50)), hand_dors);
            const hs = anc.hum_shaft[si];
            const rs = anc.radius_shaft[si];
            const us = anc.ulna_shaft[si];
            const arch_rad_wrist = hr.comp1.add(hr.h_dors.mul(0.0032 * hw)).add(hr.h_rad.mul(0.0014 * hw));
            const arch_uln_wrist = hr.ulna_head_dors.add(hr.h_dors.mul(0.0022 * hw)).add(hr.h_uln.mul(0.0018 * hw));
            const darch_ctrl = [_]Vec3{ arch_rad_wrist, lerpV(hr.th_base, hr.mc_base[0], 0.48).add(hr.h_dors.mul(0.0066 * hw)).add(hr.h_rad.mul(0.0020 * hw)), lerpV(hr.mc_mid[0], hr.mc_head[0], 0.30).add(hr.mc_dors[0].mul(hr.r_mc[0] + 0.0034 * hw)), lerpV(lerpV(hr.mc_mid[0], hr.mc_head[0], 0.56), lerpV(hr.mc_mid[1], hr.mc_head[1], 0.60), 0.50).add(hr.h_dors.mul((hr.r_mc[1] + 0.0035 * hw) * 1.03)), lerpV(lerpV(hr.mc_mid[1], hr.mc_head[1], 0.44), lerpV(hr.mc_mid[2], hr.mc_head[2], 0.52), 0.52).add(hr.h_dors.mul((hr.r_mc[2] + 0.0033 * hw) * 1.02)), lerpV(lerpV(hr.mc_mid[2], hr.mc_head[2], 0.40), lerpV(hr.mc_mid[3], hr.mc_head[3], 0.46), 0.55).add(hr.h_dors.mul((hr.r_mc[3] + 0.0031 * hw) * 1.02)), lerpV(hr.mc_base[3], hr.mc_mid[3], 0.36).add(hr.mc_dors[3].mul((hr.r_mc[3] + 0.0031 * hw) * 0.96)).add(hr.h_uln.mul(0.0012 * hw)), arch_uln_wrist };
            const darch_nrm = [_]Vec3{ hr.h_dors, hr.h_dors, hr.mc_dors[0], hr.h_dors, hr.h_dors, hr.h_dors, hr.mc_dors[3], hr.h_dors };
            const darch_t: TrunkRef = .{ .ctrl = &darch_ctrl, .normals = &darch_nrm, .amp = 0.0012 * hw, .freq = 2.6, .phase = asym_p + 0.4 };
            try em.emitTrunk("v_dorsal_hand_arch", darch_t, 0.62, 0.54, 24, hand_m, 0.80);
            const th_join = trunkPt(darch_t, 0.16);
            try em.emit(.{ .name = "v_hand_dorsal_thumb", .ctrl = &.{ hr.th_mcp.add(hr.th_dors.mul(0.0056 * hw)), hr.th_mc_mid.add(hr.th_dors.mul(0.0062 * hw)), lerpV(hr.th_base, th_join, 0.55).add(hr.h_dors.mul(0.0058 * hw)), th_join }, .normals = &.{ hr.th_dors, hr.th_dors, hr.h_dors, hr.h_dors }, .r0 = 0.30, .r1 = 0.48, .n_samples = 11, .amp = 0.0008 * hw, .freq = 1.6, .phase = asym_p + 1.5, .start_taper = 0.70, .part_mask = hand_m, .snap_lift_mm = 0.78 });
            const d5_join = trunkPt(darch_t, 0.82);
            try em.emit(.{ .name = "v_hand_dorsal_pinky", .ctrl = &.{ hr.mc_head[3].add(hr.mc_dors[3].mul(hr.r_mc[3] + 0.0022 * hw)).add(hr.h_uln.mul(0.0018 * hw)), hr.mc_mid[3].add(hr.mc_dors[3].mul(hr.r_mc[3] + 0.0031 * hw)).add(hr.h_uln.mul(0.0020 * hw)), d5_join }, .normals = &.{ hr.mc_dors[3], hr.mc_dors[3], hr.h_dors }, .r0 = 0.24, .r1 = 0.42, .n_samples = 10, .amp = 0.0007 * hw, .freq = 1.5, .phase = asym_p + 2.7, .start_taper = 0.68, .part_mask = hand_m, .snap_lift_mm = 0.78 });
            for ([3]f32{ 0.41, 0.56, 0.70 }, 0..) |wu, wi| {
                const wh = lerpV(hr.mc_head[wi], hr.mc_head[wi + 1], 0.50).add(hr.h_dors.mul(hr.r_mc[wi] + 0.0024 * hw));
                const wm = lerpV(lerpV(hr.mc_mid[wi], hr.mc_head[wi], 0.72), lerpV(hr.mc_mid[wi + 1], hr.mc_head[wi + 1], 0.72), 0.50).add(hr.h_dors.mul(hr.r_mc[wi] + 0.0030 * hw));
                try em.emit(.{ .name = "v_hand_dorsal_metacarpal", .ctrl = &.{ wh.add(hr.h_dist.mul(0.0065 * hw)), wh, wm, trunkPt(darch_t, wu) }, .normals = &.{hr.h_dors}, .r0 = 0.26, .r1 = 0.44, .n_samples = 10, .amp = 0.0008 * hw, .freq = 1.8, .phase = asym_p + @as(f32, @floatFromInt(wi)) * 1.35, .start_taper = 0.68, .part_mask = hand_m, .snap_lift_mm = 0.78 });
            }
            const dprox_end = hr.comp4.add(hr.h_dors.mul(0.0036 * hw)).add(hr.h_rad.mul(0.0018 * hw));
            const dprox_mid = lerpV(hr.mc_base[1], hr.mc_mid[1], 0.48).add(hr.h_dors.mul((hr.r_mc[1] + 0.0035 * hw) * 1.12));
            const dprox_carpal = hr.carpal_dors_arch.add(hr.h_dors.mul(0.0045 * hw));
            try em.emit(.{ .name = "v_hand_dorsal_proximal", .ctrl = &.{ trunkPt(darch_t, 0.52), dprox_mid, dprox_carpal, dprox_end }, .normals = &.{hr.h_dors}, .r0 = 0.48, .r1 = 0.54, .n_samples = 12, .amp = 0.0011 * hw, .freq = 1.6, .phase = asym_p + 2.1, .part_mask = hand_m, .snap_lift_mm = 0.80 });
            try em.emit(.{ .name = "v_hand_dorsal_oblique", .ctrl = &.{ trunkPt(darch_t, 0.30), lerpV(hr.mc_base[0], hr.mc_mid[1], 0.52).add(hr.h_dors.mul((hr.r_mc[0] + 0.0034 * hw) * 1.10)), lerpV(dprox_mid, dprox_carpal, 0.52) }, .normals = &.{hr.h_dors}, .r0 = 0.42, .r1 = 0.48, .n_samples = 10, .amp = 0.0008 * hw, .freq = 1.4, .phase = asym_p + 0.9, .part_mask = hand_m, .snap_lift_mm = 0.80 });
            const pec_clav_lat = lerpV(anc.clavicle_curve[si][2], anc.clavicle_curve[si][3], 0.74).add(Vec3.init(0, -0.004 * k, 0.004 * k));
            const ceph_n0 = safeNorm(hr.h_dors.mul(0.55).add(hr.h_rad.mul(0.84)), hr.h_rad);
            const ceph_n1 = safeNorm(hand_rad.mul(0.78).add(hand_dors.mul(0.42)), hand_rad);
            const ceph_n2 = safeNorm(fa_mid_rad.mul(0.72).add(ua_ant.mul(0.68)), fa_mid_rad);
            const ceph_n3 = safeNorm(ua_ant.mul(0.78).add(ua_lat.mul(0.62)), ua_ant);
            const ceph_n4 = safeNorm(ua_ant.mul(0.88).add(ua_lat.mul(0.46)), ua_ant);
            const ceph_ctrl = [_]Vec3{ arch_rad_wrist, rs[4].add(hand_rad.mul(0.0088 * s_farm * k)).add(hand_dors.mul(0.0032 * k)), rs[3].add(hand_rad.mul(0.0128 * s_farm * k)).add(hand_palm.mul(0.0018 * k)), rs[2].add(fa_mid_rad.mul(0.0200 * s_farm * k)).add(hand_palm.mul(0.0038 * k)), rs[1].add(fa_mid_rad.mul(0.0236 * s_farm * k)).add(ua_ant.mul(0.0056 * k)), elbow_mid.add(ua_lat.mul(0.0210 * s_farm * k)).add(ua_ant.mul(0.0218 * s_arm * k)), hs[3].add(ua_lat.mul(0.0262 * s_arm * k)).add(ua_ant.mul(0.0264 * s_arm * k)), hs[2].add(ua_lat.mul(0.0268 * s_arm * k)).add(ua_ant.mul(0.0285 * s_arm * k)), anc.deltoid_tub[si].add(ua_down.mul(-0.044 * k)).add(ua_ant.mul(0.0265 * s_arm * k)).add(ua_med.mul(0.0135 * k)), lerpV(anc.bicipital_groove[si], pec_clav_lat, 0.52).add(ant.mul(0.0235 * s_arm * k)).add(up.mul(0.004 * k)), pec_clav_lat.add(Vec3.init(-side * 0.008 * k, -0.013 * k, 0.010 * k)) };
            const ceph_nrms = [_]Vec3{ ceph_n0, ceph_n1, ceph_n1, ceph_n2, ceph_n2, ceph_n3, ceph_n3, ceph_n4, ceph_n4, ant, ant };
            const ceph_t: TrunkRef = .{ .ctrl = &ceph_ctrl, .normals = &ceph_nrms, .amp = 0.0018 * k, .freq = 3.2, .phase = asym_p };
            try em.emitTrunk("v_cephalic", ceph_t, 0.62, 1.10, 32, arm_m | torso_m, 1.05);
            const acc_join = trunkPt(ceph_t, 0.44 + asym_u * 0.5);
            try em.emit(.{ .name = "v_accessory_cephalic", .ctrl = &.{ dprox_end, lerpV(rs[4], us[4], 0.34).add(hand_dors.mul(0.0082 * s_farm * k)).add(hand_rad.mul(0.0012 * k)), lerpV(rs[3], us[3], 0.24).add(hand_dors.mul(0.0132 * s_farm * k)).add(hand_rad.mul(0.0038 * k)), rs[2].add(fa_mid_ext.mul(0.0168 * s_farm * k)).add(hand_rad.mul(0.0080 * k)), rs[1].add(fa_mid_rad.mul(0.0218 * s_farm * k)).add(hand_dors.mul(0.0056 * k)), acc_join }, .normals = &.{ hr.h_dors, hand_dors, hand_dors, fa_mid_ext, ceph_n2, ceph_n3 }, .r0 = 0.46, .r1 = 0.66, .n_samples = 18, .amp = 0.0015 * k, .freq = 2.3, .phase = asym_p + 1.9, .part_mask = arm_m | hand_m, .snap_lift_mm = 1.0 });
            const bas_n0 = safeNorm(hr.h_dors.mul(0.45).add(hr.h_uln.mul(0.89)), hr.h_uln);
            const bas_n1 = safeNorm(hand_uln.mul(0.74).add(hand_palm.mul(0.67)), hand_uln);
            const bas_n2 = safeNorm(fa_mid_flex.mul(0.75).add(ua_med.mul(0.66)), fa_mid_flex);
            const bas_n3 = safeNorm(ua_med.mul(0.74).add(ua_ant.mul(0.67)), ua_med);
            const bas_u3 = us[3].add(hand_uln.mul(0.0080 * s_farm * k)).add(hand_palm.mul(0.0046 * k));
            const bas_ctrl = [_]Vec3{ arch_uln_wrist, lerpV(arch_uln_wrist, bas_u3, 0.42).add(hand_uln.mul(0.0020 * k)).add(hr.h_dors.mul(0.0008 * k)), bas_u3, us[2].add(hand_uln.mul(0.0118 * s_farm * k)).add(hand_palm.mul(0.0128 * s_farm * k)), us[1].add(fa_mid_flex.mul(0.0205 * s_farm * k)).add(hand_uln.mul(0.0068 * k)), elbow_mid.add(ua_med.mul(0.0185 * s_farm * k)).add(ua_ant.mul(0.0190 * s_arm * k)), hs[3].add(ua_med.mul(0.0210 * s_arm * k)).add(ua_ant.mul(0.0218 * s_arm * k)), hs[2].add(ua_med.mul(0.0218 * s_arm * k)).add(ua_ant.mul(0.0180 * s_arm * k)), lerpV(hs[1], hs[2], 0.36).add(ua_med.mul(0.0155 * s_arm * k)).add(ua_ant.mul(0.0100 * k)) };
            const bas_nrms = [_]Vec3{ bas_n0, bas_n0, bas_n1, bas_n1, bas_n2, bas_n3, bas_n3, bas_n3, bas_n3 };
            const bas_t: TrunkRef = .{ .ctrl = &bas_ctrl, .normals = &bas_nrms, .amp = 0.0017 * k, .freq = 2.9, .phase = asym_p + 0.9 };
            try em.emitTrunk("v_basilic", bas_t, 0.54, 1.02, 28, arm_m, 1.05);
            const cub_a = trunkPt(ceph_t, 0.36 - asym_u * 0.3);
            const cub_b = trunkPt(bas_t, 0.69 + asym_u * 0.4);
            const cub_ctrl = [_]Vec3{ cub_a, lerpV(cub_a, cub_b, 0.35).add(ua_ant.mul(0.0056 * s_farm * k)), lerpV(cub_a, cub_b, 0.68).add(ua_ant.mul(0.0052 * s_farm * k)), cub_b };
            const cub_nrms = [_]Vec3{ ceph_n3, ua_ant, ua_ant, bas_n3 };
            const cub_t: TrunkRef = .{ .ctrl = &cub_ctrl, .normals = &cub_nrms, .amp = 0.0010 * k, .freq = 1.4, .phase = asym_p + 2.2 };
            try em.emitTrunk("v_median_cubital", cub_t, 0.70, 0.84, 14, arm_m, 1.0);
            const mab_ctrl = [_]Vec3{ anc.carpal_volar[si].add(hand_palm.mul(0.0048 * s_farm * k)).add(hand_rad.mul(0.0015 * k)), lerpV(rs[4], us[4], 0.48).add(hand_palm.mul(0.0085 * s_farm * k)), lerpV(rs[3], us[3], 0.50).add(hand_palm.mul(0.0120 * s_farm * k)), lerpV(rs[2], us[2], 0.48).add(hand_palm.mul(0.0168 * s_farm * k)), lerpV(rs[1], us[1], 0.46).add(fa_mid_flex.mul(0.0195 * s_farm * k)).add(ua_ant.mul(0.0036 * k)), trunkPt(cub_t, 0.46) };
            const mab_nrms = [_]Vec3{ hand_palm, hand_palm, hand_palm, hand_palm, fa_mid_flex, ua_ant };
            const mab_t: TrunkRef = .{ .ctrl = &mab_ctrl, .normals = &mab_nrms, .amp = 0.0018 * k, .freq = 2.5, .phase = asym_p + 3.1 };
            try em.emit(.{ .name = "v_median_antebrachial", .ctrl = mab_t.ctrl, .normals = mab_t.normals, .r0 = 0.40, .r1 = 0.64, .n_samples = 18, .amp = mab_t.amp, .freq = mab_t.freq, .phase = mab_t.phase, .start_taper = 0.70, .part_mask = arm_m | hand_m, .snap_lift_mm = 1.0 });
            const fc_start = trunkPt(mab_t, 0.38);
            const fc_end = trunkPt(ceph_t, 0.28);
            try em.emit(.{ .name = "v_forearm_communicating", .ctrl = &.{ fc_start, lerpV(fc_start, fc_end, 0.50).add(safeNorm(hand_palm.add(hand_rad), hand_palm).mul(0.0024 * s_farm * k)), fc_end }, .normals = &.{ hand_palm, fa_mid_rad, ceph_n2 }, .r0 = 0.34, .r1 = 0.46, .n_samples = 10, .amp = 0.0010 * k, .freq = 1.4, .phase = asym_p + 0.6, .part_mask = arm_m, .snap_lift_mm = 0.95 });
        }
        {
            const med_mal = anc.med_malleolus[si];
            const lat_mal = anc.lat_malleolus[si];
            const calc = anc.calcaneal_tub[si];
            const kn_mid = lerpV(anc.fem_med_condyle[si], anc.fem_lat_condyle[si], 0.5);
            const fs = anc.fem_shaft[si];
            const tc = anc.tibia_crest[si];
            const f_mt0 = lerpV(anc.mt_base_dorsal[si][0], anc.mt_head_dorsal[si][0], 0.42).add(up.mul(0.0064 * k)).add(med.mul(0.0028 * k));
            const f_mt1 = lerpV(anc.mt_base_dorsal[si][1], anc.mt_head_dorsal[si][1], 0.58).add(up.mul(0.0074 * k));
            const f_med_marg = anc.navicular_arch[si].add(up.mul(0.0052 * k)).add(med.mul(0.0040 * k)).add(ant.mul(0.003 * k));
            const f_lat_marg = anc.metatarsal5_base[si].add(up.mul(0.0048 * k)).add(lat.mul(0.0046 * k));
            const farch_ctrl = [_]Vec3{ f_med_marg, f_mt0, f_mt1, lerpV(anc.mt_base_dorsal[si][2], anc.mt_head_dorsal[si][2], 0.62).add(up.mul(0.0070 * k)), lerpV(anc.mt_base_dorsal[si][3], anc.mt_head_dorsal[si][3], 0.54).add(up.mul(0.0064 * k)), lerpV(anc.mt_base_dorsal[si][4], anc.mt_head_dorsal[si][4], 0.36).add(up.mul(0.0054 * k)).add(lat.mul(0.0028 * k)), f_lat_marg };
            const farch_nrm = [_]Vec3{ safeNorm(med.mul(0.55).add(up.mul(0.84)), up), up, up, up, up, up, safeNorm(lat.mul(0.55).add(up.mul(0.84)), up) };
            const farch_t: TrunkRef = .{ .ctrl = &farch_ctrl, .normals = &farch_nrm, .amp = 0.0012 * k, .freq = 2.4, .phase = asym_p + 0.7 };
            try em.emitTrunk("v_dorsal_foot_arch", farch_t, 0.62, 0.52, 22, foot_m, 0.85);
            for ([3]f32{ 0.28, 0.48, 0.68 }, 0..) |fu, wi| {
                const hm = lerpV(anc.mt_head_dorsal[si][wi], anc.mt_head_dorsal[si][wi + 1], 0.50).add(up.mul(0.0038 * k));
                const join = trunkPt(farch_t, fu);
                try em.emit(.{ .name = "v_foot_dorsal_metatarsal", .ctrl = &.{ hm.add(ant.mul(0.007 * k)).add(down.mul(0.001 * k)), hm, lerpV(hm, join, 0.52).add(up.mul(0.0018 * k)), join }, .normals = &.{up}, .r0 = 0.28, .r1 = 0.42, .n_samples = 10, .amp = 0.0009 * k, .freq = 1.6, .phase = asym_p + @as(f32, @floatFromInt(wi)) * 1.4, .start_taper = 0.68, .part_mask = foot_m, .snap_lift_mm = 0.82 });
            }
            const n_med_ant = safeNorm(med.mul(0.76).add(ant.mul(0.65)), med);
            const n_med_shin = safeNorm(med.mul(0.92).add(ant.mul(0.39)), med);
            const n_med_post = safeNorm(med.mul(0.86).add(post.mul(0.51)), med);
            const n_thigh_am = safeNorm(med.mul(0.64).add(ant.mul(0.77)), ant);
            const pes = anc.pes_anserinus[si];
            const gsv_ctrl = [_]Vec3{ f_med_marg, med_mal.add(ant.mul(0.0095 * k)).add(med.mul(0.0032 * k)).add(up.mul(0.001 * k)), lerpV(med_mal, pes, 0.28).add(med.mul(0.0046 * s_calf * k)).add(ant.mul(0.0015 * k)), lerpV(med_mal, pes, 0.60).add(med.mul(0.0094 * s_calf * k)).add(post.mul(0.0045 * k)), lerpV(med_mal, pes, 0.88).add(med.mul(0.0102 * s_calf * k)).add(post.mul(0.0080 * k)), clampMedial(anc.fem_med_epi[si].add(med.mul(0.0078 * s_leg * k)).add(post.mul(0.0115 * k)), side, 0.022 * k), clampMedial(fs[4].add(med.mul(0.0380 * s_leg * k)).add(ant.mul(0.0052 * k)), side, 0.026 * k), clampMedial(fs[2].add(med.mul(0.0392 * s_leg * k)).add(ant.mul(0.0205 * s_leg * k)), side, 0.028 * k), clampMedial(lerpV(fs[1], anc.pubic_crest[si], 0.44).add(ant.mul(0.0252 * s_leg * k)), side, 0.036 * k), anc.pubic_crest[si].add(lat.mul(0.034 * k)).add(down.mul(0.026 * k)).add(ant.mul(0.0145 * k)) };
            const gsv_nrm = [_]Vec3{ n_med_ant, n_med_ant, n_med_shin, n_med_shin, n_med_post, n_med_post, n_med_shin, n_thigh_am, n_thigh_am, ant };
            const gsv_t: TrunkRef = .{ .ctrl = &gsv_ctrl, .normals = &gsv_nrm, .amp = 0.0020 * k, .freq = 3.4, .phase = asym_p + 0.3 };
            try em.emitTrunk("v_great_saphenous", gsv_t, 0.64, 1.16, 34, leg_m | torso_m, 1.10);
            try em.emit(.{ .name = "v_anterior_arch_leg", .ctrl = &.{ lerpV(f_mt0, f_mt1, 0.52).add(up.mul(0.0012 * k)), anc.ankle_ant[si].add(ant.mul(0.0045 * k)).add(med.mul(0.0040 * k)), tc[3].add(ant.mul(0.0042 * k)).add(med.mul(0.0038 * k)), tc[2].add(ant.mul(0.0045 * k)).add(med.mul(0.0095 * k)), trunkPt(gsv_t, 0.38 + asym_u * 0.4) }, .normals = &.{ up, ant, n_med_ant, n_med_ant, n_med_shin }, .r0 = 0.40, .r1 = 0.64, .n_samples = 18, .amp = 0.0016 * k, .freq = 2.4, .phase = asym_p + 1.7, .part_mask = leg_m | foot_m, .snap_lift_mm = 1.0 });
            try em.emit(.{ .name = "v_anterior_accessory_saphenous", .ctrl = &.{ anc.patella_med[si].add(up.mul(0.036 * k)).add(lat.mul(0.012 * k)).add(ant.mul(0.0120 * k)), fs[4].add(ant.mul(0.0338 * s_leg * k)).add(med.mul(0.004 * k)), fs[2].add(ant.mul(0.0432 * s_leg * k)).add(med.mul(0.013 * k)), fs[1].add(ant.mul(0.0385 * s_leg * k)).add(med.mul(0.020 * k)), trunkPt(gsv_t, 0.87 - asym_u * 0.4) }, .normals = &.{ ant, ant, ant, n_thigh_am, ant }, .r0 = 0.42, .r1 = 0.76, .n_samples = 18, .amp = 0.0020 * k, .freq = 2.2, .phase = asym_p + 2.5, .start_taper = 0.70, .part_mask = leg_m | torso_m });
            const ank_mid = lerpV(med_mal, lat_mal, 0.48);
            const ach_high = Vec3.init(lerp(ank_mid.x, calc.x, 0.56), ank_mid.y + 0.125 * k, lerp(ank_mid.z, calc.z, 0.72));
            const n_lat_post = safeNorm(lat.mul(0.68).add(post.mul(0.73)), post);
            const ssv_ctrl = [_]Vec3{ f_lat_marg, lat_mal.add(down.mul(0.0145 * k)).add(lat.mul(0.0062 * k)).add(ant.mul(0.0035 * k)), lat_mal.add(post.mul(0.0102 * k)).add(lat.mul(0.0038 * k)).add(down.mul(0.004 * k)), Vec3.init(lerp(ank_mid.x, calc.x, 0.76), ank_mid.y + 0.032 * k, lerp(ank_mid.z, calc.z, 0.46)).add(lat.mul(0.0068 * s_calf * k)).add(post.mul(0.0032 * k)), Vec3.init(lerp(ank_mid.x, calc.x, 0.68), ank_mid.y + 0.072 * k, lerp(ank_mid.z, calc.z, 0.55)).add(lat.mul(0.0044 * s_calf * k)).add(post.mul(0.0048 * k)), ach_high.add(lat.mul(0.0018 * k)).add(post.mul((0.0080 + 0.0044 * s_calf) * k)), lerpV(kn_mid, ach_high, 0.70).add(post.mul((0.0098 + 0.0132 * s_calf) * k)).add(lat.mul(0.0008 * k)), lerpV(kn_mid, ach_high, 0.44).add(post.mul((0.0124 + 0.0182 * s_calf) * k)), lerpV(kn_mid, ach_high, 0.22).add(post.mul((0.0098 + 0.0118 * s_calf) * k)), kn_mid.add(down.mul(0.012 * k)).add(post.mul(0.0165 * k)) };
            const ssv_nrm = [_]Vec3{ n_lat_post, lat, n_lat_post, n_lat_post, n_lat_post, post, post, post, post, post };
            const ssv_t: TrunkRef = .{ .ctrl = &ssv_ctrl, .normals = &ssv_nrm, .amp = 0.0016 * k, .freq = 2.6, .phase = asym_p + 1.2 };
            try em.emitTrunk("v_small_saphenous", ssv_t, 0.52, 0.86, 28, leg_m | foot_m, 1.10);
            const n_pm_thigh = safeNorm(med.mul(0.68).add(post.mul(0.73)), post);
            try em.emit(.{ .name = "v_giacomini_communicating", .ctrl = &.{ trunkPt(ssv_t, 0.86), kn_mid.add(up.mul(0.032 * k)).add(post.mul(0.0245 * s_leg * k)).add(med.mul(0.016 * k)), clampMedial(fs[4].add(post.mul(0.0285 * s_leg * k)).add(med.mul(0.026 * k)), side, 0.026 * k), clampMedial(fs[3].add(post.mul(0.0195 * s_leg * k)).add(med.mul(0.039 * s_leg * k)), side, 0.028 * k), trunkPt(gsv_t, 0.72) }, .normals = &.{ post, n_pm_thigh, n_pm_thigh, n_med_post, n_med_shin }, .r0 = 0.42, .r1 = 0.52, .n_samples = 16, .amp = 0.0018 * k, .freq = 2.0, .phase = asym_p + 2.9, .part_mask = leg_m, .snap_lift_mm = 1.0 });
        }
    }
}
