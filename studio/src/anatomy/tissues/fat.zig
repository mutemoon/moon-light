const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../../core/spec.zig");
const ansur = @import("../../core/ansur2.zig");
const sys = @import("../system.zig");
const ba = @import("../anchors.zig");
const trace_mod = @import("../trace.zig");

const Vec3 = math.Vec3;
const LandmarkAtlas = ansur.LandmarkAtlas;
const AnatomyScene = sys.AnatomyScene;
const MAX_ST = sys.MAX_STATIONS;
const clamp01 = sys.clamp01;
const lerp = sys.lerp;
const lerpV = sys.lerpV;
const safeNorm = sys.safeNorm;

fn asymProfile(t: f32, peak_t: f32, exp0: f32, exp1: f32, end0: f32, end1: f32) f32 {
    const pt = std.math.clamp(peak_t, 0.12, 0.88);
    if (t <= pt) return lerp(end0, 1.0, std.math.pow(f32, @sin(clamp01(t / pt) * (std.math.pi * 0.5)), exp0));
    return lerp(end1, 1.0, std.math.pow(f32, @sin(clamp01((1.0 - t) / (1.0 - pt)) * (std.math.pi * 0.5)), exp1));
}

const SheetSpec = struct {
    name: []const u8,
    n_pts: usize = 9,
    raw_pts: [MAX_ST]Vec3 = undefined,
    ru: [MAX_ST]f32 = undefined,
    rv: [MAX_ST]f32 = undefined,
    out_hints: [MAX_ST]Vec3 = undefined,
    extra_lift_m: [MAX_ST]f32 = @splat(0.0),
    snap_mask: u16,
    part_mask: u16,
    embed_mid: f32 = 0.48,
    embed_end: f32 = 0.14,
    offset_scale: f32 = 0.45,
    fair_iters: u8 = 2,
    bridge_valleys: bool = false,
    radial_segs: u8 = 10,
    skin_blend: f32 = 0.018,
    normal_blend: f32 = 0.60,
    snap_to_muscle: bool = true,
    surface_offset_mm: f32 = 2.0,
};

fn emitSurfaceFatSheet(scene: *AnatomyScene, surface: ?*const ba.TissueSurfaceSnapper, trace: ?*trace_mod.SculptTrace, cfg: SheetSpec) !void {
    const n = std.math.clamp(cfg.n_pts, 3, MAX_ST);
    var max_ru: f32 = 0;
    var max_rv: f32 = 0;
    for (0..n) |i| {
        max_ru = @max(max_ru, cfg.ru[i]);
        max_rv = @max(max_rv, cfg.rv[i]);
    }
    if (max_ru < 0.0022 or max_rv < 0.0010) return;
    var surf_pts: [MAX_ST]Vec3 = undefined;
    var surf_nrms: [MAX_ST]Vec3 = undefined;
    var base_final: [MAX_ST]Vec3 = undefined;
    var final_pts: [MAX_ST]Vec3 = undefined;
    var kinds: [MAX_ST]u8 = @splat(1);
    var shift_sum: f32 = 0.0;
    var gap_sum: f32 = 0.0;
    const snap = if (cfg.snap_to_muscle) surface else null;
    for (0..n) |i| {
        const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n - 1));
        const end_w = @sin(t * std.math.pi);
        const hint = safeNorm(cfg.out_hints[i], Vec3.init(0, 0, 1));
        const lift_mm = cfg.surface_offset_mm * cfg.offset_scale * (0.25 + 0.75 * end_w) + cfg.rv[i] * 1000.0 * lerp(cfg.embed_end, cfg.embed_mid, end_w) + cfg.extra_lift_m[i] * 1000.0;
        if (snap) |snapper| {
            const res = snapper.snapToOuterSurface(cfg.raw_pts[i], cfg.snap_mask, lift_mm, hint);
            const nb = clamp01(cfg.normal_blend);
            const bn = safeNorm(res.normal.mul(nb).add(hint.mul(1.0 - nb)), hint);
            surf_pts[i] = res.surface_pos;
            surf_nrms[i] = bn;
            base_final[i] = res.surface_pos.add(bn.mul(lift_mm * 0.001));
            kinds[i] = res.kind;
            shift_sum += res.shift_mm;
            gap_sum += res.gap_mm;
        } else {
            surf_pts[i] = cfg.raw_pts[i];
            surf_nrms[i] = hint;
            base_final[i] = cfg.raw_pts[i].add(hint.mul(lift_mm * 0.001));
            kinds[i] = 1;
            gap_sum += @abs(lift_mm);
        }
        final_pts[i] = base_final[i];
    }
    if (cfg.bridge_valleys) {
        for (0..2) |_| {
            var tmp_p = final_pts;
            for (1..n - 1) |i| {
                const diff = final_pts[i - 1].add(final_pts[i + 1]).mul(0.5).sub(final_pts[i]).dot(surf_nrms[i]);
                if (diff > 0.0) tmp_p[i] = final_pts[i].add(surf_nrms[i].mul(@min(diff * 0.80, 0.0045)));
            }
            for ([2][2]usize{ .{ 0, 1 }, .{ n - 1, n - 2 } }) |ep| {
                const d = final_pts[ep[1]].sub(final_pts[ep[0]]).dot(surf_nrms[ep[0]]);
                if (d > 0.0012) tmp_p[ep[0]] = final_pts[ep[0]].add(surf_nrms[ep[0]].mul(@min((d - 0.0012) * 0.65, 0.0035)));
            }
            final_pts = tmp_p;
        }
        base_final = final_pts;
    }
    for (0..cfg.fair_iters) |_| {
        var tmp_p = final_pts;
        var tmp_n = surf_nrms;
        for (1..n - 1) |i| {
            var np = final_pts[i].mul(0.65).add(final_pts[i - 1].add(final_pts[i + 1]).mul(0.175));
            const sink = np.sub(base_final[i]).dot(surf_nrms[i]);
            if (sink < 0.0) np = np.add(surf_nrms[i].mul(-sink));
            tmp_p[i] = np;
            tmp_n[i] = safeNorm(surf_nrms[i - 1].mul(0.22).add(surf_nrms[i].mul(0.56)).add(surf_nrms[i + 1].mul(0.22)), surf_nrms[i]);
        }
        final_pts = tmp_p;
        surf_nrms = tmp_n;
    }
    var n_acc = Vec3{};
    for (0..n) |i| {
        const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n - 1));
        n_acc = n_acc.add(surf_nrms[i].mul(0.6 + 1.2 * @sin(t * std.math.pi)));
    }
    const mid_fb = safeNorm(cfg.out_hints[n / 2], Vec3.init(0, 0, 1));
    var up_hint = safeNorm(n_acc, mid_fb);
    const tan0 = safeNorm(final_pts[1].sub(final_pts[0]), Vec3.init(0, -1, 0));
    if (@abs(up_hint.dot(tan0)) > 0.80) up_hint = safeNorm(up_hint.sub(tan0.mul(up_hint.dot(tan0))), mid_fb);
    var st: sys.AnatStrand = .{ .name = cfg.name, .layer = .fat, .n_pts = n, .pts = undefined, .ru = undefined, .rv = undefined, .up_hint = up_hint, .radial_segs = cfg.radial_segs, .skin_blend = cfg.skin_blend, .supports_skin = true, .visible = true, .part_mask = cfg.part_mask };
    for (0..n) |i| {
        st.pts[i] = final_pts[i];
        st.ru[i] = @max(cfg.ru[i], 0.0020);
        st.rv[i] = @max(cfg.rv[i], 0.0012);
    }
    try scene.addStrand(st);
    if (trace) |tr| {
        const m = n / 2;
        const l = n - 1;
        try tr.fats.append(tr.gpa, .{ .name = cfg.name, .raw_pts = .{ cfg.raw_pts[0], cfg.raw_pts[m], cfg.raw_pts[l] }, .surface_pts = .{ surf_pts[0], surf_pts[m], surf_pts[l] }, .surface_normals = .{ surf_nrms[0], surf_nrms[m], surf_nrms[l] }, .final_pts = .{ final_pts[0], final_pts[m], final_pts[l] }, .support_kind = .{ kinds[0], kinds[m], kinds[l] }, .attach_shift_mm = shift_sum / @as(f32, @floatFromInt(n)), .surface_gap_mm = gap_sum / @as(f32, @floatFromInt(n)) });
    }
}

const QuadOpt = struct {
    peak_t: f32 = 0.50,
    peak_d: ?f32 = null,
    exp_w0: f32 = 0.72,
    exp_w1: f32 = 0.72,
    exp_d0: f32 = 0.85,
    exp_d1: f32 = 0.85,
    end_w: f32 = 0.22,
    end_w1: ?f32 = null,
    end_d: f32 = 0.16,
    end_d1: ?f32 = null,
    embed_mid: f32 = 0.48,
    embed_end: f32 = 0.14,
    offset_scale: f32 = 0.45,
    extra_mid_m: f32 = 0.0,
    extra_peak: ?f32 = null,
    extra_exp0: f32 = 1.15,
    extra_exp1: f32 = 0.90,
    extra_end0: f32 = 0.0,
    n_pts: usize = 9,
    radial_segs: u8 = 10,
    fair_iters: u8 = 2,
    bridge_valleys: bool = false,
    normal_blend: f32 = 0.60,
    skin_blend: f32 = 0.018,
};

const QuadSheetDef = struct { name: []const u8, p0: Vec3, pmid: Vec3, p1: Vec3, ru: f32, rv: f32, h0: Vec3, h1: Vec3, snap: u16, part: u16, opt: QuadOpt = .{} };

const FatEmitter = struct {
    scene: *AnatomyScene,
    surface: ?*const ba.TissueSurfaceSnapper,
    trace: ?*trace_mod.SculptTrace,
    snap_on: bool,
    off_mm: f32,

    fn emit(self: FatEmitter, d: QuadSheetDef) !void {
        if (d.ru < 0.0022 or d.rv < 0.0010) return;
        const opt = d.opt;
        const n = std.math.clamp(opt.n_pts, 5, MAX_ST);
        var cfg: SheetSpec = .{ .name = d.name, .n_pts = n, .snap_mask = d.snap, .part_mask = d.part, .embed_mid = opt.embed_mid, .embed_end = opt.embed_end, .offset_scale = opt.offset_scale, .fair_iters = opt.fair_iters, .bridge_valleys = opt.bridge_valleys, .radial_segs = opt.radial_segs, .skin_blend = opt.skin_blend, .normal_blend = opt.normal_blend, .snap_to_muscle = self.snap_on, .surface_offset_mm = self.off_mm };
        const h0 = safeNorm(d.h0, Vec3.init(0, 0, 1));
        const h1 = safeNorm(d.h1, h0);
        for (0..n) |i| {
            const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n - 1));
            cfg.raw_pts[i] = sys.evalQuad(d.p0, d.pmid, d.p1, t);
            cfg.ru[i] = d.ru * asymProfile(t, opt.peak_t, opt.exp_w0, opt.exp_w1, opt.end_w, opt.end_w1 orelse opt.end_w);
            cfg.rv[i] = d.rv * asymProfile(t, opt.peak_d orelse opt.peak_t, opt.exp_d0, opt.exp_d1, opt.end_d, opt.end_d1 orelse opt.end_d);
            cfg.out_hints[i] = safeNorm(lerpV(h0, h1, t), h0);
            cfg.extra_lift_m[i] = opt.extra_mid_m * asymProfile(t, opt.extra_peak orelse opt.peak_t, opt.extra_exp0, opt.extra_exp1, opt.extra_end0, 0.0);
        }
        try emitSurfaceFatSheet(self.scene, self.surface, self.trace, cfg);
    }
};

pub fn build(scene: *AnatomyScene, atlas: *const LandmarkAtlas, anc: *const ba.OsteoAnchors, surface: ?*const ba.TissueSurfaceSnapper, trace: ?*trace_mod.SculptTrace) !void {
    const sp = atlas.sp;
    const fp = sp.fat_params;
    const k = sp.height / 1.629;
    const fat_k = std.math.clamp(sp.body_fat_pct / 0.21, 0.30, 1.85);
    const lean_floor = 0.62 + 0.38 * fat_k;
    const soft = std.math.clamp(fp.pad_softness, 0.50, 1.65);
    const fem = clamp01(fp.gynoid_bias);
    const male_w = 1.0 - fem;
    const lax = clamp01(sp.skin_laxity);
    const e: FatEmitter = .{ .scene = scene, .surface = surface, .trace = trace, .snap_on = fp.snap_to_muscle, .off_mm = std.math.clamp(fp.surface_offset_mm, 0.0, 12.0) };
    const torso_m: u16 = spec.partBit(.torso);
    const hn_m: u16 = spec.partBit(.head_neck);
    if (fp.buccal > 0.02) {
        const g_b = std.math.clamp(fp.buccal, 0.0, 2.0);
        const f_scale = (0.64 + 0.36 * fem) * (0.54 + 0.46 * fat_k) * g_b;
        const chin = anc.chin_menton;
        const sm0 = chin.add(Vec3.init(0, -0.002 * k, 0.003 * k));
        const sm1 = anc.hyoid.add(Vec3.init(0, 0.005 * k, 0.010 * k));
        try e.emit(.{ .name = "f_face_mental", .p0 = chin.add(Vec3.init(-0.015 * k, 0.008 * k, 0.005 * k)), .pmid = chin.add(Vec3.init(0, 0.006 * k, 0.012 * k)), .p1 = chin.add(Vec3.init(0.015 * k, 0.008 * k, 0.005 * k)), .ru = 0.0090 * k * soft * (0.78 + 0.22 * f_scale), .rv = 0.0028 * k * f_scale, .h0 = Vec3.init(-0.22, -0.16, 0.96), .h1 = Vec3.init(0.22, -0.16, 0.96), .snap = hn_m, .part = hn_m, .opt = .{ .embed_mid = 0.85, .embed_end = 0.38, .offset_scale = 0.35, .n_pts = 7, .fair_iters = 1, .bridge_valleys = true, .normal_blend = 0.42 } });
        try e.emit(.{ .name = "f_face_submental", .p0 = sm0, .pmid = lerpV(sm0, sm1, 0.48).add(Vec3.init(0, -0.004 * k, 0.003 * k)), .p1 = sm1, .ru = 0.0160 * k * soft * (0.78 + 0.22 * f_scale), .rv = 0.0028 * k * (f_scale + 0.42 * lax), .h0 = Vec3.init(0, -0.82, 0.57), .h1 = Vec3.init(0, -0.88, 0.47), .snap = hn_m, .part = hn_m, .opt = .{ .peak_t = 0.46, .embed_mid = 0.82, .embed_end = 0.36, .offset_scale = 0.35, .n_pts = 7, .fair_iters = 1, .bridge_valleys = true, .normal_blend = 0.40 } });
    }
    if (fp.abdominal > 0.02) {
        const g_a = std.math.clamp(fp.abdominal, 0.0, 2.0);
        const xiph = anc.sternum_line[5];
        const sym = anc.pubic_symphysis;
        const jug = anc.sternum_line[0];
        try e.emit(.{ .name = "f_cervicodorsal", .p0 = anc.spinous[5].add(Vec3.init(0, 0.002 * k, -0.007 * k)), .pmid = anc.spinous[7].add(Vec3.init(0, 0, -0.009 * k)), .p1 = anc.spinous[9].add(Vec3.init(0, -0.002 * k, -0.007 * k)), .ru = (0.014 + 0.004 * fem) * k * lean_floor * soft * (0.65 + 0.35 * g_a), .rv = (0.0024 + 0.0014 * fem) * k * lean_floor * (0.65 + 0.35 * g_a), .h0 = Vec3.init(0, 0.16, -0.98), .h1 = Vec3.init(0, -0.08, -0.99), .snap = torso_m | hn_m, .part = torso_m, .opt = .{ .peak_t = 0.48, .embed_mid = 0.46, .embed_end = 0.14, .offset_scale = 0.30, .n_pts = 7 } });
        try e.emit(.{ .name = "f_suprasternal_notch", .p0 = jug.add(Vec3.init(0, 0.010 * k, 0.004 * k)), .pmid = jug.add(Vec3.init(0, 0, 0.006 * k)), .p1 = jug.add(Vec3.init(0, -0.012 * k, 0.006 * k)), .ru = (0.0080 + 0.0022 * fem) * k * lean_floor * soft, .rv = (0.0018 + 0.0008 * fem) * k * lean_floor, .h0 = Vec3.init(0, 0.08, 0.99), .h1 = Vec3.init(0, 0, 1), .snap = torso_m | hn_m, .part = torso_m, .opt = .{ .embed_mid = 0.46, .embed_end = 0.14, .offset_scale = 0.22, .n_pts = 5, .fair_iters = 1 } });
        const ab_presence = clamp01((fem * 0.85 + (fat_k - 0.55) * 1.10) * g_a);
        if (ab_presence > 0.12) {
            const z_top = lerp(xiph.z, sym.z, 0.54) + 0.010 * k;
            const z_bot = sym.z + 0.010 * k;
            const ab0 = Vec3.init(0, lerp(xiph.y, sym.y, 0.56) + 0.014 * k, z_top);
            const ab1 = Vec3.init(0, sym.y + 0.024 * k, z_bot + 0.003 * k);
            const shield_ru = @min(sp.waist_rx * (0.64 + 0.10 * fem), (0.052 + 0.012 * fem) * k) * soft * (0.76 + 0.24 * fat_k) * (0.60 + 0.40 * ab_presence);
            try e.emit(.{ .name = "f_abdominal_infraumbilical", .p0 = ab0, .pmid = Vec3.init(0, lerp(ab0.y, ab1.y, 0.52), lerp(z_top, z_bot, 0.50) + 0.006 * k), .p1 = ab1, .ru = shield_ru, .rv = (0.0055 + 0.0040 * fem) * k * fat_k * g_a * ab_presence, .h0 = Vec3.init(0, 0.06, 0.99), .h1 = Vec3.init(0, -0.10, 0.99), .snap = torso_m, .part = torso_m, .opt = .{ .peak_t = 0.54, .exp_w0 = 0.64, .exp_w1 = 0.70, .exp_d0 = 0.84, .exp_d1 = 0.80, .end_w = 0.24, .end_d = 0.18, .embed_mid = 0.44, .embed_end = 0.12, .offset_scale = 0.35, .extra_mid_m = 0.0014 * k * fem * fat_k * g_a, .n_pts = 11, .radial_segs = 12 } });
        }
        try e.emit(.{ .name = "f_pubic_mons", .p0 = sym.add(Vec3.init(0, 0.022 * k, 0.010 * k)), .pmid = sym.add(Vec3.init(0, 0.004 * k, 0.014 * k)), .p1 = sym.add(Vec3.init(0, -0.022 * k, 0.002 * k)), .ru = (0.024 + 0.012 * fem) * k * lean_floor * soft * (0.70 + 0.30 * g_a), .rv = (0.0050 + 0.0038 * fem) * k * lean_floor * (0.70 + 0.30 * g_a), .h0 = Vec3.init(0, 0.04, 0.99), .h1 = Vec3.init(0, -0.45, 0.89), .snap = torso_m, .part = torso_m, .opt = .{ .peak_t = 0.34, .exp_w0 = 0.62, .exp_w1 = 0.92, .end_w = 0.26, .end_d = 0.18, .embed_mid = 0.58, .embed_end = 0.18, .offset_scale = 0.35, .extra_mid_m = 0.0010 * k * fem * fat_k, .n_pts = 9, .radial_segs = 10 } });
    }
    for ([2]f32{ 1.0, -1.0 }) |side| {
        const si = ba.sideIdx(side);
        const leg_m = ba.legMask(side);
        const foot_m = ba.footMask(side);
        const arm_m = ba.armMask(side);
        if (fp.buccal > 0.02) {
            const g_b = std.math.clamp(fp.buccal, 0.0, 2.0);
            const f_scale = (0.62 + 0.38 * fem) * (0.52 + 0.48 * fat_k) * g_b;
            const zyg0 = anc.zygomatic_arch[si][0];
            const zyg1 = anc.zygomatic_arch[si][1];
            const gon = anc.gonial_angle[si];
            const mand = anc.mandible_body_lat[si];
            const chin = anc.chin_menton;
            const nl0 = Vec3.init(side * 0.018 * k, zyg0.y - 0.013 * k, zyg0.z + 0.027 * k);
            const nl1 = Vec3.init(side * 0.029 * k, lerp(zyg0.y, chin.y, 0.62), lerp(zyg0.z, chin.z, 0.46) + 0.016 * k);
            const bc0 = lerpV(zyg0, zyg1, 0.62).add(Vec3.init(side * 0.006 * k, -0.014 * k, 0.010 * k));
            const bc1 = lerpV(mand, gon, 0.44).add(Vec3.init(side * 0.007 * k, 0.009 * k, 0.010 * k));
            const jw0 = lerpV(nl1, bc1, 0.45).add(Vec3.init(side * 0.004 * k, -0.002 * k, 0.008 * k));
            const jw1 = lerpV(mand, chin, 0.48).add(Vec3.init(side * 0.005 * k, 0.004 * k, 0.009 * k));
            try e.emit(.{ .name = "f_face_malar_cheek", .p0 = Vec3.init(side * 0.024 * k, zyg0.y - 0.008 * k, zyg0.z + 0.020 * k), .pmid = lerpV(zyg0, zyg1, 0.30).add(Vec3.init(side * 0.004 * k, -0.008 * k, 0.017 * k)), .p1 = anc.zygomatic_arch[si][2].add(Vec3.init(side * 0.006 * k, -0.006 * k, 0.008 * k)), .ru = 0.0128 * k * soft * (0.78 + 0.22 * f_scale), .rv = 0.0032 * k * f_scale, .h0 = Vec3.init(side * 0.34, 0.02, 0.94), .h1 = Vec3.init(side * 0.84, 0.02, 0.54), .snap = hn_m, .part = hn_m, .opt = .{ .peak_t = 0.45, .end_w = 0.28, .end_d = 0.26, .embed_mid = 0.96, .embed_end = 0.48, .offset_scale = 0.42, .extra_mid_m = 0.0012 * k * f_scale, .n_pts = 8, .fair_iters = 2, .bridge_valleys = true, .normal_blend = 0.38 } });
            try e.emit(.{ .name = "f_face_nasolabial", .p0 = nl0, .pmid = lerpV(nl0, nl1, 0.48).add(Vec3.init(side * 0.004 * k, 0, 0.008 * k)), .p1 = nl1, .ru = 0.0094 * k * soft * (0.76 + 0.24 * f_scale), .rv = 0.0029 * k * f_scale, .h0 = Vec3.init(side * 0.34, 0.04, 0.94), .h1 = Vec3.init(side * 0.50, -0.04, 0.86), .snap = hn_m, .part = hn_m, .opt = .{ .peak_t = 0.46, .end_w = 0.28, .end_d = 0.26, .embed_mid = 0.98, .embed_end = 0.48, .offset_scale = 0.42, .extra_mid_m = 0.0013 * k * f_scale, .n_pts = 8, .fair_iters = 2, .bridge_valleys = true, .normal_blend = 0.36 } });
            try e.emit(.{ .name = "f_face_buccal", .p0 = bc0, .pmid = lerpV(bc0, bc1, 0.50).add(Vec3.init(side * 0.008 * k, 0, 0.009 * k)), .p1 = bc1, .ru = 0.0142 * k * soft * (0.78 + 0.22 * f_scale), .rv = 0.0033 * k * f_scale, .h0 = Vec3.init(side * 0.74, 0, 0.67), .h1 = Vec3.init(side * 0.72, -0.08, 0.69), .snap = hn_m, .part = hn_m, .opt = .{ .peak_t = 0.50, .end_w = 0.28, .end_d = 0.26, .embed_mid = 0.95, .embed_end = 0.46, .offset_scale = 0.42, .extra_mid_m = 0.0010 * k * f_scale, .n_pts = 8, .fair_iters = 2, .bridge_valleys = true, .normal_blend = 0.40 } });
            try e.emit(.{ .name = "f_face_jowl", .p0 = jw0, .pmid = lerpV(jw0, jw1, 0.50).add(Vec3.init(side * 0.006 * k, -0.001 * k, 0.008 * k)), .p1 = jw1, .ru = 0.0102 * k * soft * (0.76 + 0.24 * f_scale), .rv = 0.0026 * k * (f_scale + 0.35 * lax), .h0 = Vec3.init(side * 0.56, -0.14, 0.82), .h1 = Vec3.init(side * 0.36, -0.22, 0.91), .snap = hn_m, .part = hn_m, .opt = .{ .peak_t = 0.50, .end_w = 0.28, .end_d = 0.24, .embed_mid = 0.94, .embed_end = 0.44, .offset_scale = 0.40, .extra_mid_m = 0.0009 * k * f_scale, .n_pts = 7, .fair_iters = 2, .bridge_valleys = true, .normal_blend = 0.40 } });
        }
        if (fem > 0.12 and fp.mammary > 0.02) {
            const g_m = std.math.clamp(fp.mammary, 0.0, 2.0);
            const b_scale = fem * (0.55 + 0.45 * g_m) * (0.80 + 0.20 * fat_k);
            const drop = sp.bust_drop * (0.72 + 0.55 * lax);
            const proj = std.math.clamp(sp.bust_protrusion * (0.52 + 0.14 * fat_k) * g_m * fem, 0.006 * k, 0.030 * k);
            const b_cx = side * @max(@abs(anc.rib_ant_mid[si][3].x) + 0.017 * k, sp.bust_sep_x * 0.98);
            const b_top_y = lerp(anc.rib_ant_mid[si][1].y, anc.rib_ant_mid[si][2].y, 0.62);
            const b_inf_y = lerp(anc.rib_ant_mid[si][4].y, anc.rib_ant_mid[si][5].y, 0.60) - drop * 0.30;
            const b_mid_y = lerp(b_top_y, b_inf_y, 0.57) - drop * 0.38;
            const b_z = lerp(anc.rib_ant_mid[si][2].z, anc.rib_ant_mid[si][4].z, 0.50) + 0.010 * k;
            const ru_dome = (0.049 + 0.008 * fat_k) * k * b_scale * soft;
            try e.emit(.{ .name = "f_mammary_teardrop", .p0 = Vec3.init(b_cx - side * 0.005 * k, b_top_y, b_z - 0.001 * k), .pmid = Vec3.init(b_cx + side * 0.004 * k, b_mid_y, b_z + 0.006 * k), .p1 = Vec3.init(b_cx + side * 0.006 * k, b_inf_y, b_z - 0.003 * k), .ru = ru_dome, .rv = (0.0148 + 0.0035 * fat_k) * k * b_scale, .h0 = Vec3.init(side * 0.15, 0.16, 0.97), .h1 = Vec3.init(side * 0.24, -0.24, 0.94), .snap = torso_m, .part = torso_m, .opt = .{ .peak_t = 0.58, .peak_d = 0.65, .exp_w0 = 0.64, .exp_w1 = 0.54, .exp_d0 = 1.18, .exp_d1 = 0.56, .end_w = 0.24, .end_w1 = 0.26, .end_d = 0.24, .end_d1 = 0.22, .embed_mid = 0.46, .embed_end = 0.22, .offset_scale = 0.40, .extra_mid_m = proj, .extra_peak = 0.66, .extra_exp0 = 1.42, .extra_exp1 = 0.54, .extra_end0 = 0.04, .n_pts = 11, .radial_segs = 12, .fair_iters = 2, .bridge_valleys = true, .normal_blend = 0.44, .skin_blend = 0.022 } });
            const ax0 = Vec3.init(b_cx + side * ru_dome * 0.36, lerp(b_top_y, b_mid_y, 0.58), b_z - 0.004 * k);
            const ax1 = lerpV(lerpV(anc.rib_lat[si][1], anc.rib_lat[si][3], 0.48), anc.coracoid[si], 0.38).add(Vec3.init(side * 0.002 * k, -0.024 * k, 0.012 * k));
            try e.emit(.{ .name = "f_mammary_axillary_tail", .p0 = ax0, .pmid = lerpV(ax0, ax1, 0.52).add(Vec3.init(side * 0.004 * k, -0.004 * k, 0.006 * k)), .p1 = ax1, .ru = (0.019 + 0.003 * fat_k) * k * b_scale * soft, .rv = (0.0034 + 0.0010 * fat_k) * k * b_scale, .h0 = Vec3.init(side * 0.38, 0.04, 0.92), .h1 = Vec3.init(side * 0.62, 0.02, 0.78), .snap = torso_m, .part = torso_m, .opt = .{ .peak_t = 0.28, .embed_mid = 0.42, .embed_end = 0.10, .offset_scale = 0.28, .n_pts = 7 } });
        } else if (fp.mammary > 0.02 or male_w > 0.4) {
            const g_m = @max(std.math.clamp(fp.mammary, 0.0, 2.0), 0.85 * male_w);
            try e.emit(.{ .name = "f_male_pectoral_pad", .p0 = atlas.pt(.chest, Vec3.init(side * sp.chest_rx * 0.70, sp.y_underbust + 0.014 * k, sp.chest_rz * 0.72)), .pmid = atlas.pt(.chest, Vec3.init(side * sp.chest_rx * 0.88, lerp(sp.y_underbust, sp.y_axilla, 0.42), sp.chest_rz * 0.56)), .p1 = atlas.pt(.chest, Vec3.init(side * sp.chest_rx * 0.98, sp.y_axilla - 0.016 * k, sp.chest_rz * 0.32)), .ru = 0.0145 * k * lean_floor * soft * (0.70 + 0.30 * g_m), .rv = 0.0046 * k * lean_floor * (0.70 + 0.30 * g_m), .h0 = Vec3.init(side * 0.48, -0.16, 0.86), .h1 = Vec3.init(side * 0.78, -0.06, 0.62), .snap = torso_m, .part = torso_m, .opt = .{ .peak_t = 0.46, .end_w = 0.24, .end_d = 0.22, .embed_mid = 0.90, .embed_end = 0.36, .offset_scale = 0.46, .extra_mid_m = 0.0016 * k * lean_floor, .n_pts = 8, .fair_iters = 1, .bridge_valleys = true, .normal_blend = 0.45 } });
        }
        if (fp.abdominal > 0.02) {
            const g_a = std.math.clamp(fp.abdominal, 0.0, 2.0);
            try e.emit(.{ .name = "f_flank_iliac_crest", .p0 = lerpV(anc.psis[si], anc.iliac_crest[si][6], 0.48).add(Vec3.init(side * 0.016 * k, 0.024 * k, -0.010 * k)), .pmid = anc.iliac_crest[si][3].add(Vec3.init(side * 0.018 * k, 0.016 * k, 0.004 * k)), .p1 = lerpV(anc.iliac_crest[si][1], anc.asis[si], 0.74).add(Vec3.init(side * 0.014 * k, 0.012 * k, 0.012 * k)), .ru = (0.018 + 0.008 * fem) * k * lean_floor * g_a * soft, .rv = (0.0054 + 0.0026 * fem) * k * lean_floor * g_a, .h0 = Vec3.init(side * 0.56, 0.14, -0.82), .h1 = Vec3.init(side * 0.88, 0.04, 0.47), .snap = torso_m, .part = torso_m, .opt = .{ .peak_t = 0.36, .end_w = 0.24, .end_d = 0.22, .embed_mid = 0.82, .embed_end = 0.30, .offset_scale = 0.44, .extra_mid_m = 0.0012 * k * lean_floor, .n_pts = 9, .fair_iters = 1, .bridge_valleys = true, .normal_blend = 0.50 } });
        }
        if (fp.gluteal > 0.02) {
            const g_g = std.math.clamp(fp.gluteal, 0.0, 2.0);
            const psis = anc.psis[si];
            const isch = anc.ischial_tub[si];
            const troch = anc.greater_troch[si];
            const il_post = anc.iliac_crest[si][7];
            const g_drop = 0.009 * k * lax;
            const g_y_fold = isch.y - (0.010 + 0.005 * fem) * k - g_drop;
            const gl_m = torso_m | leg_m;
            if (fem > 0.22) {
                const lg0 = lerpV(il_post, anc.iliac_crest[si][4], 0.46).add(Vec3.init(side * 0.010 * k, -0.010 * k, -0.012 * k));
                const lg1 = troch.add(Vec3.init(side * 0.008 * k, 0.006 * k, -0.002 * k));
                const gp0 = Vec3.init(side * lerp(@abs(anc.sacrum_lat[si][2].x) + 0.018 * k, @abs(il_post.x) + 0.012 * k, 0.50), psis.y + 0.002 * k, psis.z - 0.010 * k);
                const gp1 = Vec3.init(side * lerp(@abs(isch.x) + 0.010 * k, @abs(troch.x) - 0.022 * k, 0.44), g_y_fold, isch.z - 0.018 * k);
                const gpm = Vec3.init(side * lerp(@abs(isch.x) + 0.014 * k, @abs(troch.x) - 0.014 * k, 0.52), lerp(gp0.y, gp1.y, 0.56) - g_drop * 0.4, lerp(gp0.z, gp1.z, 0.52) - (0.011 + 0.005 * fem) * k);
                try e.emit(.{ .name = "f_gluteal_lateral", .p0 = lg0, .pmid = lerpV(lg0, lg1, 0.50).add(Vec3.init(side * 0.012 * k, -0.002 * k, -0.008 * k)), .p1 = lg1, .ru = (0.032 + 0.014 * fem) * k * fat_k * g_g * soft, .rv = (0.0044 + 0.0042 * fem) * k * fat_k * g_g, .h0 = Vec3.init(side * 0.78, 0.06, -0.62), .h1 = Vec3.init(side * 0.94, -0.02, -0.34), .snap = gl_m, .part = gl_m, .opt = .{ .peak_t = 0.48, .exp_w0 = 0.58, .exp_w1 = 0.62, .embed_mid = 0.44, .embed_end = 0.14, .offset_scale = 0.34, .n_pts = 9, .radial_segs = 12 } });
                try e.emit(.{ .name = "f_gluteal_posterior_dome", .p0 = gp0, .pmid = gpm, .p1 = gp1, .ru = (0.050 + 0.018 * fem) * k * (0.62 + 0.38 * fat_k) * g_g * soft, .rv = (0.0085 + 0.0078 * fem) * k * (0.60 + 0.40 * fat_k) * g_g, .h0 = Vec3.init(side * 0.22, 0.14, -0.96), .h1 = Vec3.init(side * 0.22, -0.24, -0.94), .snap = gl_m, .part = gl_m, .opt = .{ .peak_t = 0.56, .exp_w0 = 0.54, .exp_w1 = 0.58, .exp_d0 = 0.88, .exp_d1 = 0.64, .end_w = 0.28, .end_d = 0.18, .embed_mid = 0.32, .embed_end = 0.08, .offset_scale = 0.30, .extra_mid_m = 0.0022 * k * fem * fat_k * g_g, .n_pts = 11, .radial_segs = 12, .skin_blend = 0.022, .normal_blend = 0.52 } });
            } else {
                const mg0 = lerpV(il_post, troch, 0.56).add(Vec3.init(side * 0.012 * k, 0.014 * k, -0.022 * k));
                const mg1 = Vec3.init(side * lerp(@abs(isch.x), @abs(troch.x), 0.38), g_y_fold + 0.004 * k, isch.z - 0.026 * k);
                try e.emit(.{ .name = "f_gluteal_male_lateral", .p0 = mg0, .pmid = lerpV(mg0, mg1, 0.50).add(Vec3.init(side * 0.008 * k, -0.008 * k, -0.016 * k)), .p1 = mg1, .ru = 0.027 * k * lean_floor * g_g * soft, .rv = 0.0070 * k * lean_floor * g_g, .h0 = Vec3.init(side * 0.56, -0.08, -0.82), .h1 = Vec3.init(side * 0.26, -0.22, -0.94), .snap = gl_m, .part = gl_m, .opt = .{ .peak_t = 0.48, .embed_mid = 0.62, .embed_end = 0.18, .offset_scale = 0.36, .n_pts = 9 } });
            }
            const ig0 = Vec3.init(side * (@abs(isch.x) + 0.004 * k), g_y_fold - 0.006 * k, isch.z - 0.018 * k);
            const ig1 = Vec3.init(side * lerp(@abs(isch.x), @abs(troch.x), 0.78), g_y_fold + 0.004 * k, troch.z - 0.018 * k);
            try e.emit(.{ .name = "f_gluteal_inf_extension", .p0 = ig0, .pmid = lerpV(ig0, ig1, 0.48).add(Vec3.init(side * 0.002 * k, -0.006 * k, -0.010 * k)), .p1 = ig1, .ru = (0.013 + 0.006 * fem) * k * lean_floor * g_g * soft, .rv = (0.0048 + 0.0024 * fem) * k * lean_floor * g_g, .h0 = Vec3.init(side * 0.12, -0.34, -0.93), .h1 = Vec3.init(side * 0.48, -0.22, -0.85), .snap = gl_m, .part = gl_m, .opt = .{ .peak_t = 0.46, .embed_mid = 0.52, .embed_end = 0.16, .offset_scale = 0.32, .n_pts = 8 } });
        }
        if (fp.limb > 0.02) {
            const g_l = std.math.clamp(fp.limb, 0.0, 2.0);
            const hip = anc.fem_head[si];
            const troch = anc.greater_troch[si];
            const lat_c = anc.fem_lat_condyle[si];
            const med_c = anc.fem_med_condyle[si];
            const kn_c = lerpV(med_c, lat_c, 0.5);
            const pat_sup = anc.patella_sup[si];
            const pat_inf = anc.patella_inf[si];
            const tib_tub = anc.tibial_tub[si];
            const calc = anc.calcaneal_tub[si];
            if ((0.20 + 0.80 * fem) * fat_k * g_l > 0.16) {
                const ot0 = troch.add(Vec3.init(side * 0.008 * k, 0.012 * k, -0.010 * k));
                const ot1 = lerpV(troch, lat_c, 0.64).add(Vec3.init(side * 0.010 * k, 0, -0.002 * k));
                try e.emit(.{ .name = "f_thigh_trochanteric_outer", .p0 = ot0, .pmid = lerpV(ot0, ot1, 0.42).add(Vec3.init(side * (0.008 + 0.005 * fem) * k, 0, -0.006 * k)), .p1 = ot1, .ru = (0.024 + 0.012 * fem) * k * (0.60 + 0.40 * fat_k) * g_l * soft, .rv = (0.0038 + 0.0052 * fem) * k * (0.58 + 0.42 * fat_k) * g_l, .h0 = Vec3.init(side * 0.90, 0, -0.42), .h1 = Vec3.init(side * 0.97, 0, -0.22), .snap = torso_m | leg_m, .part = leg_m, .opt = .{ .peak_t = 0.40, .embed_mid = 0.38, .embed_end = 0.12, .offset_scale = 0.32, .extra_mid_m = 0.0010 * k * fem * fat_k * g_l, .n_pts = 10 } });
                if (fem > 0.32) {
                    const al0 = troch.add(Vec3.init(side * 0.004 * k, -0.052 * k, 0.018 * k));
                    const al1 = lerpV(troch, lat_c, 0.74).add(Vec3.init(side * 0.008 * k, 0, 0.018 * k));
                    try e.emit(.{ .name = "f_thigh_anterolateral", .p0 = al0, .pmid = lerpV(al0, al1, 0.48).add(Vec3.init(side * 0.006 * k, 0, 0.010 * k)), .p1 = al1, .ru = (0.020 * fem) * k * fat_k * g_l * soft, .rv = (0.0042 * fem) * k * fat_k * g_l, .h0 = Vec3.init(side * 0.78, 0, 0.62), .h1 = Vec3.init(side * 0.72, 0, 0.69), .snap = leg_m, .part = leg_m, .opt = .{ .peak_t = 0.46, .embed_mid = 0.42, .embed_end = 0.12, .offset_scale = 0.30, .n_pts = 8 } });
                }
            }
            if ((0.22 + 0.78 * fem) * fat_k * g_l > 0.16) {
                const it0 = hip.add(Vec3.init(-side * 0.024 * k, -0.056 * k, -0.003 * k));
                const it1 = lerpV(hip, med_c, 0.66).add(Vec3.init(-side * 0.020 * k, 0, -0.001 * k));
                try e.emit(.{ .name = "f_thigh_medial", .p0 = it0, .pmid = lerpV(it0, it1, 0.42).add(Vec3.init(-side * (0.011 + 0.005 * fem) * k, 0, 0.002 * k)), .p1 = it1, .ru = (0.018 + 0.010 * fem) * k * (0.60 + 0.40 * fat_k) * g_l * soft, .rv = (0.0036 + 0.0048 * fem) * k * (0.58 + 0.42 * fat_k) * g_l, .h0 = Vec3.init(-side * 0.96, 0, 0.24), .h1 = Vec3.init(-side * 0.94, 0, 0.18), .snap = leg_m, .part = leg_m, .opt = .{ .peak_t = 0.36, .embed_mid = 0.42, .embed_end = 0.12, .offset_scale = 0.30, .n_pts = 9 } });
            }
            if (fem > 0.25) {
                const la0 = pat_sup.add(Vec3.init(-side * 0.002 * k, 0.058 * k, 0.012 * k));
                const la1 = pat_sup.add(Vec3.init(0, 0.006 * k, 0.012 * k));
                try e.emit(.{ .name = "f_thigh_lower_anterior", .p0 = la0, .pmid = lerpV(la0, la1, 0.52).add(Vec3.init(0, 0, 0.010 * k)), .p1 = la1, .ru = (0.0170 * fem) * k * fat_k * g_l * soft, .rv = (0.0042 * fem) * k * fat_k * g_l, .h0 = Vec3.init(side * 0.04, 0.08, 0.99), .h1 = Vec3.init(0, 0.04, 1), .snap = leg_m, .part = leg_m, .opt = .{ .peak_t = 0.54, .embed_mid = 0.80, .embed_end = 0.30, .offset_scale = 0.38, .extra_mid_m = 0.0010 * k * fem * fat_k, .n_pts = 7, .fair_iters = 1, .bridge_valleys = true } });
            }
            for ([2]f32{ -1.0, 1.0 }) |hs| {
                const h_x = side * hs * 0.0185 * k;
                const hp0 = pat_inf.add(Vec3.init(h_x * 0.95, 0.003 * k, 0.014 * k));
                const hp1 = tib_tub.add(Vec3.init(h_x * 0.85, 0.007 * k, 0.012 * k));
                const hn = Vec3.init(side * hs * 0.48, -0.05, 0.88);
                try e.emit(.{ .name = if (hs < 0) "f_knee_hoffa_med" else "f_knee_hoffa_lat", .p0 = hp0, .pmid = lerpV(hp0, hp1, 0.48).add(Vec3.init(h_x * 0.20, 0, 0.012 * k)), .p1 = hp1, .ru = 0.0094 * k * lean_floor * soft * (0.72 + 0.28 * g_l), .rv = 0.0046 * k * lean_floor * (0.72 + 0.28 * g_l), .h0 = hn, .h1 = hn, .snap = leg_m, .part = leg_m, .opt = .{ .peak_t = 0.46, .end_w = 0.26, .end_d = 0.24, .embed_mid = 0.90, .embed_end = 0.36, .offset_scale = 0.42, .extra_mid_m = 0.0014 * k * lean_floor, .n_pts = 6, .fair_iters = 1, .bridge_valleys = true, .normal_blend = 0.42 } });
            }
            const pa0 = med_c.add(Vec3.init(-side * 0.018 * k, 0.016 * k, 0.005 * k));
            const pa1 = anc.pes_anserinus[si].add(Vec3.init(-side * 0.014 * k, -0.022 * k, -0.002 * k));
            const pop_c = kn_c.add(Vec3.init(0, -0.006 * k, -0.022 * k));
            try e.emit(.{ .name = "f_knee_pes_anserinus", .p0 = pa0, .pmid = lerpV(pa0, pa1, 0.50).add(Vec3.init(-side * 0.014 * k, 0, 0.002 * k)), .p1 = pa1, .ru = (0.0135 + 0.006 * fem) * k * lean_floor * g_l * soft, .rv = (0.0034 + 0.0034 * fem) * k * lean_floor * g_l, .h0 = Vec3.init(-side * 0.88, 0, 0.46), .h1 = Vec3.init(-side * 0.92, -0.04, 0.38), .snap = leg_m, .part = leg_m, .opt = .{ .peak_t = 0.48, .embed_mid = 0.78, .embed_end = 0.28, .offset_scale = 0.38, .extra_mid_m = 0.0010 * k * lean_floor, .n_pts = 7, .fair_iters = 1, .bridge_valleys = true } });
            try e.emit(.{ .name = "f_knee_popliteal", .p0 = pop_c.add(Vec3.init(0, 0.044 * k, -0.004 * k)), .pmid = pop_c.add(Vec3.init(0, 0.002 * k, -0.008 * k)), .p1 = pop_c.add(Vec3.init(0, -0.040 * k, -0.002 * k)), .ru = (0.014 + 0.005 * fem) * k * lean_floor * soft * (0.72 + 0.28 * g_l), .rv = (0.0044 + 0.0022 * fem) * k * lean_floor * (0.72 + 0.28 * g_l), .h0 = Vec3.init(0, 0.06, -0.99), .h1 = Vec3.init(0, -0.06, -0.99), .snap = leg_m, .part = leg_m, .opt = .{ .peak_t = 0.50, .embed_mid = 0.62, .embed_end = 0.20, .offset_scale = 0.36, .n_pts = 7 } });
            const ach_top = lerpV(kn_c, calc, 0.74).add(Vec3.init(0, 0, -0.018 * k));
            const ach_bot = calc.add(Vec3.init(0, 0.014 * k, 0.006 * k));
            for ([2]f32{ -1.0, 1.0 }) |ks| {
                const kx = side * ks * 0.0115 * k;
                const k0 = ach_top.add(Vec3.init(kx * 0.85, 0, 0.004 * k));
                const k1 = ach_bot.add(Vec3.init(kx * 0.98, 0, 0.002 * k));
                const kn = Vec3.init(side * ks * 0.78, -0.05, -0.62);
                try e.emit(.{ .name = if (ks < 0) "f_ankle_kager_med" else "f_ankle_kager_lat", .p0 = k0, .pmid = lerpV(k0, k1, 0.56).add(Vec3.init(kx * 0.32, 0, 0.002 * k)), .p1 = k1, .ru = 0.0076 * k * lean_floor * soft * (0.72 + 0.28 * g_l), .rv = 0.0038 * k * lean_floor * (0.72 + 0.28 * g_l), .h0 = kn, .h1 = kn, .snap = leg_m | foot_m, .part = leg_m | foot_m, .opt = .{ .peak_t = 0.62, .embed_mid = 0.66, .embed_end = 0.20, .offset_scale = 0.30, .n_pts = 6, .fair_iters = 1 } });
            }
            if ((0.28 + 0.72 * fem) * fat_k * g_l > 0.16) {
                const sh = anc.hum_head[si];
                const ua0 = lerpV(sh, anc.deltoid_tub[si], 0.52).add(Vec3.init(side * 0.012 * k, -0.004 * k, -0.017 * k));
                const ua1 = lerpV(sh, anc.olecranon[si], 0.83).add(Vec3.init(side * 0.002 * k, 0.004 * k, -0.017 * k));
                try e.emit(.{ .name = "f_arm_posterior", .p0 = ua0, .pmid = lerpV(ua0, ua1, 0.44).add(Vec3.init(side * 0.008 * k, 0, -0.014 * k)), .p1 = ua1, .ru = (0.016 + 0.009 * fem) * k * (0.60 + 0.40 * fat_k) * g_l * soft, .rv = (0.0036 + 0.0042 * fem) * k * (0.58 + 0.42 * fat_k) * g_l, .h0 = Vec3.init(side * 0.44, 0, -0.90), .h1 = Vec3.init(side * 0.22, 0, -0.97), .snap = arm_m, .part = arm_m, .opt = .{ .peak_t = 0.42, .embed_mid = 0.46, .embed_end = 0.14, .offset_scale = 0.34, .n_pts = 10, .radial_segs = 12 } });
            }
        }
    }
    const cerv_fill_x = (0.91 - 0.09 * sp.sex) * (1.0 - sp.stylize_anime) + 0.94 * sp.stylize_anime;
    const cerv_fill_z = (0.89 - 0.08 * sp.sex) * (1.0 - sp.stylize_anime) + 0.92 * sp.stylize_anime;
    const visc_rows = [_]struct { bone: spec.Bone, y: f32, z: f32, ru: f32, rv: f32 }{ .{ .bone = .pelvis, .y = sp.y_crotch + 0.028, .z = -0.006, .ru = sp.hip_rx * 0.62, .rv = sp.hip_rz_front * 0.65 }, .{ .bone = .pelvis, .y = sp.y_hip_wide, .z = -0.006, .ru = sp.hip_rx * 0.84, .rv = sp.hip_rz_front * 0.82 }, .{ .bone = .spine_low, .y = sp.y_iliac, .z = 0.002, .ru = sp.waist_rx * 0.90, .rv = sp.waist_rz * 0.86 }, .{ .bone = .spine_low, .y = sp.y_waist, .z = 0.008, .ru = sp.waist_rx * 0.88, .rv = sp.waist_rz * 0.84 }, .{ .bone = .spine_mid, .y = sp.y_underbust, .z = -0.002, .ru = sp.chest_rx * 0.84, .rv = sp.chest_rz * 0.82 }, .{ .bone = .chest, .y = sp.y_bust, .z = -0.006, .ru = sp.chest_rx * 0.88, .rv = sp.chest_rz * 0.84 }, .{ .bone = .chest, .y = sp.y_axilla, .z = -0.008, .ru = sp.chest_rx * 0.86, .rv = sp.chest_rz * 0.78 }, .{ .bone = .chest, .y = sp.y_clavicle, .z = -0.004, .ru = sp.neck_rx * (1.05 * cerv_fill_x), .rv = sp.neck_rz * (1.00 * cerv_fill_z) }, .{ .bone = .neck, .y = sp.y_neck_base + 0.012, .z = -0.002 * k, .ru = sp.neck_rx * (1.00 * cerv_fill_x), .rv = sp.neck_rz * (0.98 * cerv_fill_z) }, .{ .bone = .neck, .y = sp.y_chin - 0.006, .z = -0.001 * k, .ru = sp.neck_rx * (1.01 * cerv_fill_x), .rv = sp.neck_rz * (0.99 * cerv_fill_z) }, .{ .bone = .head, .y = sp.y_chin + 0.012, .z = 0.008, .ru = sp.neck_rx * (1.05 * cerv_fill_x), .rv = sp.neck_rz * (1.04 * cerv_fill_z) } };
    var visc_pts: [11]Vec3 = undefined;
    var visc_ru: [11]f32 = undefined;
    var visc_rv: [11]f32 = undefined;
    for (visc_rows, 0..) |row, i| {
        visc_pts[i] = atlas.pt(row.bone, Vec3.init(0, row.y, row.z));
        visc_ru[i] = row.ru;
        visc_rv[i] = row.rv;
    }
    try scene.addFasciaCore("fc_torso_visceral_core", &visc_pts, &visc_ru, &visc_rv, Vec3.init(0, 0, 1));
}
