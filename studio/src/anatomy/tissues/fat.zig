//! Layer 3 (L3): Museum-Grade Anatomical Subcutaneous Adipose Compartments
//! Dynamically seated onto L1 Sculpted Bone + L2 Sculpted Muscle outer fascia via `TissueSurfaceSnapper`.
//!
//! Architecture:
//!   - Smooth high-resolution primary domes (up to 11 stations x 12 radial segments) paired with delicate
//!     feathered transitions eliminate lumpy sausage seams while matching Goldfinger & Anatomy-for-Sculptors plates.
//!   - Non-sinking valley-bridging fairing lets thin superficial compartments (facial malar/nasolabial/buccal,
//!     Hoffa's infrapatellar, male pectoral margin) drape continuously across narrow inter-muscular clefts
//!     without fragmenting underneath high-relief muscles or protruding past the L5 skin shell.
//!   - Pronounced biological sexual dimorphism driven by `gynoid_bias` & `body_fat_pct`.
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

inline fn clamp01(x: f32) f32 {
    return std.math.clamp(x, 0.0, 1.0);
}

inline fn lerp(a: f32, b: f32, t: f32) f32 {
    return a + (b - a) * t;
}

inline fn lerpV(a: Vec3, b: Vec3, t: f32) Vec3 {
    return a.mul(1.0 - t).add(b.mul(t));
}

fn safeNorm(v: Vec3, fb: Vec3) Vec3 {
    const l2 = v.dot(v);
    return if (l2 > 1e-10) v.mul(1.0 / @sqrt(l2)) else fb;
}

inline fn evalQuad(p0: Vec3, pmid: Vec3, p1: Vec3, t: f32) Vec3 {
    const om = 1.0 - t;
    return p0.mul(om * om).add(pmid.mul(2.0 * om * t)).add(p1.mul(t * t));
}

/// Asymmetric bell profile peaking at `t = peak_t` (0.12..0.88), smoothly tapering to `end0`/`end1`.
fn asymProfile(t: f32, peak_t: f32, exp0: f32, exp1: f32, end0: f32, end1: f32) f32 {
    const pt = std.math.clamp(peak_t, 0.12, 0.88);
    if (t <= pt) {
        const u = clamp01(t / pt);
        const s = std.math.pow(f32, @sin(u * (std.math.pi * 0.5)), exp0);
        return lerp(end0, 1.0, s);
    } else {
        const u = clamp01((1.0 - t) / (1.0 - pt));
        const s = std.math.pow(f32, @sin(u * (std.math.pi * 0.5)), exp1);
        return lerp(end1, 1.0, s);
    }
}

const SheetSpec = struct {
    name: []const u8,
    n_pts: usize = 9,
    raw_pts: [MAX_ST]Vec3 = undefined,
    ru: [MAX_ST]f32 = undefined,
    rv: [MAX_ST]f32 = undefined,
    out_hints: [MAX_ST]Vec3 = undefined,
    /// Extra outward lift along local surface normal in meters (e.g. teardrop breast / gluteal projection)
    extra_lift_m: [MAX_ST]f32 = @splat(0.0),
    /// Part mask used when snapping to L1+L2 BVH surface
    snap_mask: u16,
    /// Part mask stamped onto the emitted `AnatStrand` for L5 part-isolated skin contact
    part_mask: u16,
    /// Fraction of half-thickness `rv` lifted outward at mid-belly
    embed_mid: f32 = 0.48,
    /// Fraction of half-thickness `rv` lifted outward at feathered ends
    embed_end: f32 = 0.14,
    /// Scale applied to global `surface_offset_mm`
    offset_scale: f32 = 0.45,
    /// Number of non-sinking Laplacian fairing passes on snapped stations
    fair_iters: u8 = 2,
    /// Bridges narrow inter-muscular clefts by lifting recessed interior stations toward outer ridge chord
    bridge_valleys: bool = false,
    /// Radial cross-section segments (must be even and <= 12)
    radial_segs: u8 = 10,
    /// SDF smooth-union radius contributing to L5 tissue grid
    skin_blend: f32 = 0.018,
    /// Weight on measured BVH surface normal vs anatomical hint
    normal_blend: f32 = 0.60,
    snap_to_muscle: bool = true,
    surface_offset_mm: f32 = 2.0,
};

/// Core anatomical sheet builder:
/// Snaps every station onto the outer L2 muscle / L1 bone fascia surface, bridges narrow muscle clefts
/// when requested, applies non-sinking fairing, guarantees twist-free orientation, emits `AnatStrand`,
/// and records an exact 1:1 `FatTrace`.
fn emitSurfaceFatSheet(
    scene: *AnatomyScene,
    surface: ?*const ba.TissueSurfaceSnapper,
    trace: ?*trace_mod.SculptTrace,
    cfg: SheetSpec,
) !void {
    const n = std.math.clamp(cfg.n_pts, 3, MAX_ST);
    var max_ru: f32 = 0;
    var max_rv: f32 = 0;
    for (0..n) |i| {
        if (cfg.ru[i] > max_ru) max_ru = cfg.ru[i];
        if (cfg.rv[i] > max_rv) max_rv = cfg.rv[i];
    }
    if (max_ru < 0.0022 or max_rv < 0.0010) return;

    var surf_pts: [MAX_ST]Vec3 = undefined;
    var surf_nrms: [MAX_ST]Vec3 = undefined;
    var base_final: [MAX_ST]Vec3 = undefined;
    var final_pts: [MAX_ST]Vec3 = undefined;
    var kinds: [MAX_ST]u8 = @splat(1);
    var shift_sum: f32 = 0.0;
    var gap_sum: f32 = 0.0;

    for (0..n) |i| {
        const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n - 1));
        const end_w = @sin(t * std.math.pi);
        const embed = lerp(cfg.embed_end, cfg.embed_mid, end_w);
        const hint = safeNorm(cfg.out_hints[i], Vec3.init(0, 0, 1));
        const lift_mm = cfg.surface_offset_mm * cfg.offset_scale * (0.25 + 0.75 * end_w) +
            cfg.rv[i] * 1000.0 * embed +
            cfg.extra_lift_m[i] * 1000.0;

        if (cfg.snap_to_muscle) {
            if (surface) |snapper| {
                const res = snapper.snapToOuterSurface(cfg.raw_pts[i], cfg.snap_mask, lift_mm, hint);
                surf_pts[i] = res.surface_pos;
                const nb = clamp01(cfg.normal_blend);
                const blended_n = safeNorm(res.normal.mul(nb).add(hint.mul(1.0 - nb)), hint);
                surf_nrms[i] = blended_n;
                base_final[i] = res.surface_pos.add(blended_n.mul(lift_mm * 0.001));
                final_pts[i] = base_final[i];
                kinds[i] = res.kind;
                shift_sum += res.shift_mm;
                gap_sum += res.gap_mm;
                continue;
            }
        }
        surf_pts[i] = cfg.raw_pts[i];
        surf_nrms[i] = hint;
        base_final[i] = cfg.raw_pts[i].add(hint.mul(lift_mm * 0.001));
        final_pts[i] = base_final[i];
        kinds[i] = 1;
        gap_sum += @abs(lift_mm);
    }

    // Optional valley bridging: prevents thin superficial sheets (e.g. facial SMAS fat compartments over
    // closely spaced expression muscles) from dipping into narrow inter-muscular clefts and fracturing!
    if (cfg.bridge_valleys) {
        var b_iter: u8 = 0;
        while (b_iter < 2) : (b_iter += 1) {
            var tmp_p = final_pts;
            for (1..n - 1) |i| {
                const chord = final_pts[i - 1].add(final_pts[i + 1]).mul(0.5);
                const diff = chord.sub(final_pts[i]).dot(surf_nrms[i]);
                if (diff > 0.0) {
                    const lift = @min(diff * 0.80, 0.0045);
                    tmp_p[i] = final_pts[i].add(surf_nrms[i].mul(lift));
                }
            }
            // Gently align end stations if they dropped sharply into a cleft compared to their inner neighbor
            const d0 = final_pts[1].sub(final_pts[0]).dot(surf_nrms[0]);
            if (d0 > 0.0012) tmp_p[0] = final_pts[0].add(surf_nrms[0].mul(@min((d0 - 0.0012) * 0.65, 0.0035)));
            const d1 = final_pts[n - 2].sub(final_pts[n - 1]).dot(surf_nrms[n - 1]);
            if (d1 > 0.0012) tmp_p[n - 1] = final_pts[n - 1].add(surf_nrms[n - 1].mul(@min((d1 - 0.0012) * 0.65, 0.0035)));
            final_pts = tmp_p;
        }
        base_final = final_pts;
    }

    // Non-sinking Laplacian fairing: smooths lateral jitter while strictly prohibiting inward chord collapse!
    var iter: u8 = 0;
    while (iter < cfg.fair_iters) : (iter += 1) {
        var tmp_p = final_pts;
        var tmp_n = surf_nrms;
        for (1..n - 1) |i| {
            const avg_p = final_pts[i - 1].add(final_pts[i + 1]).mul(0.5);
            var np = final_pts[i].mul(0.65).add(avg_p.mul(0.35));
            const sink = np.sub(base_final[i]).dot(surf_nrms[i]);
            if (sink < 0.0) {
                np = np.add(surf_nrms[i].mul(-sink));
            }
            tmp_p[i] = np;
            tmp_n[i] = safeNorm(surf_nrms[i - 1].mul(0.22).add(surf_nrms[i].mul(0.56)).add(surf_nrms[i + 1].mul(0.22)), surf_nrms[i]);
        }
        final_pts = tmp_p;
        surf_nrms = tmp_n;
    }

    // Twist-free up_hint = weighted outer fascia normal, guaranteed well-orthogonal to start tangent
    var n_acc = Vec3{};
    for (0..n) |i| {
        const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n - 1));
        const w = 0.6 + 1.2 * @sin(t * std.math.pi);
        n_acc = n_acc.add(surf_nrms[i].mul(w));
    }
    var up_hint = safeNorm(n_acc, safeNorm(cfg.out_hints[n / 2], Vec3.init(0, 0, 1)));
    const tan0 = safeNorm(final_pts[1].sub(final_pts[0]), Vec3.init(0, -1, 0));
    if (@abs(up_hint.dot(tan0)) > 0.80) {
        const perp = up_hint.sub(tan0.mul(up_hint.dot(tan0)));
        up_hint = safeNorm(perp, safeNorm(cfg.out_hints[n / 2], Vec3.init(0, 0, 1)));
    }

    var st: sys.AnatStrand = .{
        .name = cfg.name,
        .layer = .fat,
        .n_pts = n,
        .pts = undefined,
        .ru = undefined,
        .rv = undefined,
        .up_hint = up_hint,
        .radial_segs = cfg.radial_segs,
        .skin_blend = cfg.skin_blend,
        .supports_skin = true,
        .visible = true,
        .part_mask = cfg.part_mask,
    };
    for (0..n) |i| {
        st.pts[i] = final_pts[i];
        st.ru[i] = @max(cfg.ru[i], 0.0020);
        st.rv[i] = @max(cfg.rv[i], 0.0012);
    }
    try scene.addStrand(st);

    if (trace) |tr| {
        const mid_i = n / 2;
        const last_i = n - 1;
        try tr.fats.append(tr.gpa, .{
            .name = cfg.name,
            .raw_pts = .{ cfg.raw_pts[0], cfg.raw_pts[mid_i], cfg.raw_pts[last_i] },
            .surface_pts = .{ surf_pts[0], surf_pts[mid_i], surf_pts[last_i] },
            .surface_normals = .{ surf_nrms[0], surf_nrms[mid_i], surf_nrms[last_i] },
            .final_pts = .{ final_pts[0], final_pts[mid_i], final_pts[last_i] },
            .support_kind = .{ kinds[0], kinds[mid_i], kinds[last_i] },
            .attach_shift_mm = shift_sum / @as(f32, @floatFromInt(n)),
            .surface_gap_mm = gap_sum / @as(f32, @floatFromInt(n)),
        });
    }
}

const QuadOpt = struct {
    peak_t: f32 = 0.50,
    exp_w0: f32 = 0.72,
    exp_w1: f32 = 0.72,
    exp_d0: f32 = 0.85,
    exp_d1: f32 = 0.85,
    end_w: f32 = 0.22,
    end_d: f32 = 0.16,
    embed_mid: f32 = 0.48,
    embed_end: f32 = 0.14,
    offset_scale: f32 = 0.45,
    extra_mid_m: f32 = 0.0,
    n_pts: usize = 9,
    radial_segs: u8 = 10,
    fair_iters: u8 = 2,
    bridge_valleys: bool = false,
    normal_blend: f32 = 0.60,
    skin_blend: f32 = 0.018,
};

fn addQuadSheet(
    scene: *AnatomyScene,
    surface: ?*const ba.TissueSurfaceSnapper,
    trace: ?*trace_mod.SculptTrace,
    name: []const u8,
    p0: Vec3,
    pmid: Vec3,
    p1: Vec3,
    ru_max: f32,
    rv_max: f32,
    hint0: Vec3,
    hint1: Vec3,
    snap_mask: u16,
    part_mask: u16,
    opt: QuadOpt,
    snap_on: bool,
    off_mm: f32,
) !void {
    if (ru_max < 0.0022 or rv_max < 0.0010) return;
    const n = std.math.clamp(opt.n_pts, 5, MAX_ST);
    var cfg: SheetSpec = .{
        .name = name,
        .n_pts = n,
        .snap_mask = snap_mask,
        .part_mask = part_mask,
        .embed_mid = opt.embed_mid,
        .embed_end = opt.embed_end,
        .offset_scale = opt.offset_scale,
        .fair_iters = opt.fair_iters,
        .bridge_valleys = opt.bridge_valleys,
        .radial_segs = opt.radial_segs,
        .skin_blend = opt.skin_blend,
        .normal_blend = opt.normal_blend,
        .snap_to_muscle = snap_on,
        .surface_offset_mm = off_mm,
    };
    const h0 = safeNorm(hint0, Vec3.init(0, 0, 1));
    const h1 = safeNorm(hint1, h0);
    for (0..n) |i| {
        const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n - 1));
        cfg.raw_pts[i] = evalQuad(p0, pmid, p1, t);
        const pw = asymProfile(t, opt.peak_t, opt.exp_w0, opt.exp_w1, opt.end_w, opt.end_w);
        const pt = asymProfile(t, opt.peak_t, opt.exp_d0, opt.exp_d1, opt.end_d, opt.end_d);
        cfg.ru[i] = ru_max * pw;
        cfg.rv[i] = rv_max * pt;
        cfg.out_hints[i] = safeNorm(lerpV(h0, h1, t), h0);
        const extra_env = asymProfile(t, opt.peak_t, 1.15, 0.90, 0.0, 0.0);
        cfg.extra_lift_m[i] = opt.extra_mid_m * extra_env;
    }
    try emitSurfaceFatSheet(scene, surface, trace, cfg);
}

pub fn build(
    scene: *AnatomyScene,
    atlas: *const LandmarkAtlas,
    anc: *const ba.OsteoAnchors,
    surface: ?*const ba.TissueSurfaceSnapper,
    trace: ?*trace_mod.SculptTrace,
) !void {
    const sp = atlas.sp;
    const fp = sp.fat_params;
    const k = sp.height / 1.629;
    // Biological adiposity scale: 0.095 lean male -> 0.45x, 0.21 norm female -> 1.0x, 0.36 soft -> 1.71x
    const fat_k = std.math.clamp(sp.body_fat_pct / 0.21, 0.30, 1.85);
    // Floor scale for structural fat pads (Hoffa, popliteal, Kager, pubic, flank, male pec margin)
    const lean_floor = 0.62 + 0.38 * fat_k;
    const soft = std.math.clamp(fp.pad_softness, 0.50, 1.65);
    // Gynoid (female) vs Android (male) distribution bias
    const fem = clamp01(fp.gynoid_bias);
    const male_w = 1.0 - fem;
    const snap_on = fp.snap_to_muscle;
    const off_mm = std.math.clamp(fp.surface_offset_mm, 0.0, 12.0);
    const lax = clamp01(sp.skin_laxity);

    const torso_m: u16 = spec.partBit(.torso);
    const hn_m: u16 = spec.partBit(.head_neck);

    // =========================================================================
    // 0. MIDLINE AXIAL SUPERFICIAL PADS
    //    (Mental/Submental, Cervicodorsal C7, Suprasternal Notch, Infra-Umbilical Shield & Mons Pubis)
    // =========================================================================
    if (fp.buccal > 0.02) {
        const g_b = std.math.clamp(fp.buccal, 0.0, 2.0);
        const f_scale = (0.64 + 0.36 * fem) * (0.54 + 0.46 * fat_k) * g_b;
        const chin = anc.chin_menton;
        const hyoid = anc.hyoid;

        // 0A. Mental Fat Pad (#8 in Ref #5): smooth oval cushion seated cleanly atop mentalis!
        const mn0 = chin.add(Vec3.init(-0.015 * k, 0.008 * k, 0.005 * k));
        const mn1 = chin.add(Vec3.init(0.015 * k, 0.008 * k, 0.005 * k));
        const mnm = chin.add(Vec3.init(0.0, 0.006 * k, 0.012 * k));
        try addQuadSheet(
            scene,
            surface,
            trace,
            "f_face_mental",
            mn0,
            mnm,
            mn1,
            0.0090 * k * soft * (0.78 + 0.22 * f_scale),
            0.0028 * k * f_scale,
            Vec3.init(-0.22, -0.16, 0.96),
            Vec3.init(0.22, -0.16, 0.96),
            hn_m,
            hn_m,
            .{ .embed_mid = 0.85, .embed_end = 0.38, .offset_scale = 0.35, .n_pts = 7, .fair_iters = 1, .bridge_valleys = true, .normal_blend = 0.42 },
            snap_on,
            off_mm,
        );

        // 0B. Submental Fat Pad (#11 in Ref #5): sleek underside cushion bridging chin to hyoid
        const sm0 = chin.add(Vec3.init(0, -0.002 * k, 0.003 * k));
        const sm1 = hyoid.add(Vec3.init(0, 0.005 * k, 0.010 * k));
        const smm = lerpV(sm0, sm1, 0.48).add(Vec3.init(0, -0.004 * k, 0.003 * k));
        try addQuadSheet(
            scene,
            surface,
            trace,
            "f_face_submental",
            sm0,
            smm,
            sm1,
            0.0160 * k * soft * (0.78 + 0.22 * f_scale),
            0.0028 * k * (f_scale + 0.42 * lax),
            Vec3.init(0, -0.82, 0.57),
            Vec3.init(0, -0.88, 0.47),
            hn_m,
            hn_m,
            .{ .peak_t = 0.46, .embed_mid = 0.82, .embed_end = 0.36, .offset_scale = 0.35, .n_pts = 7, .fair_iters = 1, .bridge_valleys = true, .normal_blend = 0.40 },
            snap_on,
            off_mm,
        );
    }

    if (fp.abdominal > 0.02) {
        const g_a = std.math.clamp(fp.abdominal, 0.0, 2.0);
        const xiph = anc.sternum_line[5];
        const sym = anc.pubic_symphysis;

        // 0C. Cervicodorsal Fat Pad (C6-T2 diamond cushion over trapezius aponeurosis, Ref #1 Back)
        const c_top = anc.spinous[5].add(Vec3.init(0, 0.002 * k, -0.007 * k));
        const c_bot = anc.spinous[9].add(Vec3.init(0, -0.002 * k, -0.007 * k));
        const c_mid = anc.spinous[7].add(Vec3.init(0, 0, -0.009 * k));
        try addQuadSheet(
            scene,
            surface,
            trace,
            "f_cervicodorsal",
            c_top,
            c_mid,
            c_bot,
            (0.014 + 0.004 * fem) * k * lean_floor * soft * (0.65 + 0.35 * g_a),
            (0.0024 + 0.0014 * fem) * k * lean_floor * (0.65 + 0.35 * g_a),
            Vec3.init(0, 0.16, -0.98),
            Vec3.init(0, -0.08, -0.99),
            torso_m | hn_m,
            torso_m,
            .{ .peak_t = 0.48, .embed_mid = 0.46, .embed_end = 0.14, .offset_scale = 0.30, .n_pts = 7 },
            snap_on,
            off_mm,
        );

        // 0D. Suprasternal Notch (Pit of Neck) delicate cushion (Ref #1 Front)
        const jug = anc.sternum_line[0];
        try addQuadSheet(
            scene,
            surface,
            trace,
            "f_suprasternal_notch",
            jug.add(Vec3.init(0, 0.010 * k, 0.004 * k)),
            jug.add(Vec3.init(0, 0.0, 0.006 * k)),
            jug.add(Vec3.init(0, -0.012 * k, 0.006 * k)),
            (0.0080 + 0.0022 * fem) * k * lean_floor * soft,
            (0.0018 + 0.0008 * fem) * k * lean_floor,
            Vec3.init(0, 0.08, 0.99),
            Vec3.init(0, 0.0, 1.0),
            torso_m | hn_m,
            torso_m,
            .{ .embed_mid = 0.46, .embed_end = 0.14, .offset_scale = 0.22, .n_pts = 5, .fair_iters = 1 },
            snap_on,
            off_mm,
        );

        // 0E. Unified Infra-Umbilical Abdominal Shield Pad (Refs #1 & #2 Goldfinger!)
        // Seamless rounded oval shield below umbilicus; vanishes on lean males so six-pack rectus stays crisp (Ref #4)!
        const ab_presence = clamp01((fem * 0.85 + (fat_k - 0.55) * 1.10) * g_a);
        if (ab_presence > 0.12) {
            const y_umb = lerp(xiph.y, sym.y, 0.56);
            const z_top = lerp(xiph.z, sym.z, 0.54) + 0.010 * k;
            const z_bot = sym.z + 0.010 * k;
            const ab0 = Vec3.init(0, y_umb + 0.014 * k, z_top);
            const ab1 = Vec3.init(0, sym.y + 0.024 * k, z_bot + 0.003 * k);
            const abm = Vec3.init(0, lerp(ab0.y, ab1.y, 0.52), lerp(z_top, z_bot, 0.50) + 0.006 * k);
            const shield_ru = @min(sp.waist_rx * (0.64 + 0.10 * fem), (0.052 + 0.012 * fem) * k) * soft * (0.76 + 0.24 * fat_k) * (0.60 + 0.40 * ab_presence);
            const shield_rv = (0.0055 + 0.0040 * fem) * k * fat_k * g_a * ab_presence;
            try addQuadSheet(
                scene,
                surface,
                trace,
                "f_abdominal_infraumbilical",
                ab0,
                abm,
                ab1,
                shield_ru,
                shield_rv,
                Vec3.init(0, 0.06, 0.99),
                Vec3.init(0, -0.10, 0.99),
                torso_m,
                torso_m,
                .{
                    .peak_t = 0.54,
                    .exp_w0 = 0.64,
                    .exp_w1 = 0.70,
                    .exp_d0 = 0.84,
                    .exp_d1 = 0.80,
                    .end_w = 0.24,
                    .end_d = 0.18,
                    .embed_mid = 0.44,
                    .embed_end = 0.12,
                    .offset_scale = 0.35,
                    .extra_mid_m = 0.0014 * k * fem * fat_k * g_a,
                    .n_pts = 11,
                    .radial_segs = 12,
                },
                snap_on,
                off_mm,
            );
        }

        // 0F. Unified Pubic Fat Pad / Mons Pubis (Refs #1, #2 & #4 item #2!)
        const pb0 = sym.add(Vec3.init(0, 0.022 * k, 0.010 * k));
        const pb1 = sym.add(Vec3.init(0, -0.022 * k, 0.002 * k));
        const pbm = sym.add(Vec3.init(0, 0.004 * k, 0.014 * k));
        const pb_ru = (0.024 + 0.012 * fem) * k * lean_floor * soft * (0.70 + 0.30 * g_a);
        const pb_rv = (0.0050 + 0.0038 * fem) * k * lean_floor * (0.70 + 0.30 * g_a);
        try addQuadSheet(
            scene,
            surface,
            trace,
            "f_pubic_mons",
            pb0,
            pbm,
            pb1,
            pb_ru,
            pb_rv,
            Vec3.init(0, 0.04, 0.99),
            Vec3.init(0, -0.45, 0.89),
            torso_m,
            torso_m,
            .{
                .peak_t = 0.34,
                .exp_w0 = 0.62,
                .exp_w1 = 0.92,
                .end_w = 0.26,
                .end_d = 0.18,
                .embed_mid = 0.58,
                .embed_end = 0.18,
                .offset_scale = 0.35,
                .extra_mid_m = 0.0010 * k * fem * fat_k,
                .n_pts = 9,
                .radial_segs = 10,
            },
            snap_on,
            off_mm,
        );
    }

    // =========================================================================
    // BILATERAL ANATOMICAL SUBCUTANEOUS ADIPOSE COMPARTMENTS (Left +X, Right -X)
    // =========================================================================
    for ([2]f32{ 1.0, -1.0 }) |side| {
        const si = ba.sideIdx(side);
        const leg_m = ba.legMask(side);
        const foot_m = ba.footMask(side);
        const arm_m = ba.armMask(side);

        // ---------------------------------------------------------------------
        // 1. HEAD & NECK SUPERFICIAL FAT COMPARTMENTS (Ref #5: 16 Compartments)
        // Valley-bridging SMAS-level thin sheets riding smoothly over expression muscles without fragmentation!
        // ---------------------------------------------------------------------
        if (fp.buccal > 0.02) {
            const g_b = std.math.clamp(fp.buccal, 0.0, 2.0);
            const f_scale = (0.62 + 0.38 * fem) * (0.52 + 0.48 * fat_k) * g_b;
            const zyg0 = anc.zygomatic_arch[si][0]; // anterior malar prominence
            const zyg1 = anc.zygomatic_arch[si][1];
            const zyg2 = anc.zygomatic_arch[si][2];
            const gon = anc.gonial_angle[si];
            const mand = anc.mandible_body_lat[si];
            const chin = anc.chin_menton;

            // 1A. Malar / Medial Cheek & Infraorbital Pad (#2 + #3 in Ref #5)
            // Broad smooth apple-cheek pad strictly below inferior orbital margin, bridging zygomaticus origin!
            const mal0 = Vec3.init(side * 0.024 * k, zyg0.y - 0.008 * k, zyg0.z + 0.020 * k);
            const mal1 = zyg2.add(Vec3.init(side * 0.006 * k, -0.006 * k, 0.008 * k));
            const malm = lerpV(zyg0, zyg1, 0.30).add(Vec3.init(side * 0.004 * k, -0.008 * k, 0.017 * k));
            try addQuadSheet(
                scene,
                surface,
                trace,
                "f_face_malar_cheek",
                mal0,
                malm,
                mal1,
                0.0128 * k * soft * (0.78 + 0.22 * f_scale),
                0.0032 * k * f_scale,
                Vec3.init(side * 0.34, 0.02, 0.94),
                Vec3.init(side * 0.84, 0.02, 0.54),
                hn_m,
                hn_m,
                .{
                    .peak_t = 0.45,
                    .end_w = 0.28,
                    .end_d = 0.26,
                    .embed_mid = 0.96,
                    .embed_end = 0.48,
                    .offset_scale = 0.42,
                    .extra_mid_m = 0.0012 * k * f_scale,
                    .n_pts = 8,
                    .fair_iters = 2,
                    .bridge_valleys = true,
                    .normal_blend = 0.38,
                },
                snap_on,
                off_mm,
            );

            // 1B. Nasolabial Fat Compartment (#1 in Ref #5): uninterrupted oblique tear-sheet from alar flank to modiolus!
            const nl0 = Vec3.init(side * 0.018 * k, zyg0.y - 0.013 * k, zyg0.z + 0.027 * k);
            const nl1 = Vec3.init(side * 0.029 * k, lerp(zyg0.y, chin.y, 0.62), lerp(zyg0.z, chin.z, 0.46) + 0.016 * k);
            const nlm = lerpV(nl0, nl1, 0.48).add(Vec3.init(side * 0.004 * k, 0.0, 0.008 * k));
            try addQuadSheet(
                scene,
                surface,
                trace,
                "f_face_nasolabial",
                nl0,
                nlm,
                nl1,
                0.0094 * k * soft * (0.76 + 0.24 * f_scale),
                0.0029 * k * f_scale,
                Vec3.init(side * 0.34, 0.04, 0.94),
                Vec3.init(side * 0.50, -0.04, 0.86),
                hn_m,
                hn_m,
                .{
                    .peak_t = 0.46,
                    .end_w = 0.28,
                    .end_d = 0.26,
                    .embed_mid = 0.98,
                    .embed_end = 0.48,
                    .offset_scale = 0.42,
                    .extra_mid_m = 0.0013 * k * f_scale,
                    .n_pts = 8,
                    .fair_iters = 2,
                    .bridge_valleys = true,
                    .normal_blend = 0.36,
                },
                snap_on,
                off_mm,
            );

            // 1C. Buccal / Middle Cheek Pad (#4 in Ref #5): smooth laminar pad draping over buccinator & masseter!
            const bc0 = lerpV(zyg0, zyg1, 0.62).add(Vec3.init(side * 0.006 * k, -0.014 * k, 0.010 * k));
            const bc1 = lerpV(mand, gon, 0.44).add(Vec3.init(side * 0.007 * k, 0.009 * k, 0.010 * k));
            const bcm = lerpV(bc0, bc1, 0.50).add(Vec3.init(side * 0.008 * k, 0.0, 0.009 * k));
            try addQuadSheet(
                scene,
                surface,
                trace,
                "f_face_buccal",
                bc0,
                bcm,
                bc1,
                0.0142 * k * soft * (0.78 + 0.22 * f_scale),
                0.0033 * k * f_scale,
                Vec3.init(side * 0.74, 0.0, 0.67),
                Vec3.init(side * 0.72, -0.08, 0.69),
                hn_m,
                hn_m,
                .{
                    .peak_t = 0.50,
                    .end_w = 0.28,
                    .end_d = 0.26,
                    .embed_mid = 0.95,
                    .embed_end = 0.46,
                    .offset_scale = 0.42,
                    .extra_mid_m = 0.0010 * k * f_scale,
                    .n_pts = 8,
                    .fair_iters = 2,
                    .bridge_valleys = true,
                    .normal_blend = 0.40,
                },
                snap_on,
                off_mm,
            );

            // 1D. Inferior Jowl Cushion (#6 in Ref #5): sleek lower-cheek sheet blending toward mandibular margin
            const jw0 = lerpV(nl1, bc1, 0.45).add(Vec3.init(side * 0.004 * k, -0.002 * k, 0.008 * k));
            const jw1 = lerpV(mand, chin, 0.48).add(Vec3.init(side * 0.005 * k, 0.004 * k, 0.009 * k));
            const jwm = lerpV(jw0, jw1, 0.50).add(Vec3.init(side * 0.006 * k, -0.001 * k, 0.008 * k));
            try addQuadSheet(
                scene,
                surface,
                trace,
                "f_face_jowl",
                jw0,
                jwm,
                jw1,
                0.0102 * k * soft * (0.76 + 0.24 * f_scale),
                0.0026 * k * (f_scale + 0.35 * lax),
                Vec3.init(side * 0.56, -0.14, 0.82),
                Vec3.init(side * 0.36, -0.22, 0.91),
                hn_m,
                hn_m,
                .{
                    .peak_t = 0.50,
                    .end_w = 0.28,
                    .end_d = 0.24,
                    .embed_mid = 0.94,
                    .embed_end = 0.44,
                    .offset_scale = 0.40,
                    .extra_mid_m = 0.0009 * k * f_scale,
                    .n_pts = 7,
                    .fair_iters = 2,
                    .bridge_valleys = true,
                    .normal_blend = 0.40,
                },
                snap_on,
                off_mm,
            );
        }

        // ---------------------------------------------------------------------
        // 2. MAMMARY GLAND & ADIPOSE COMPARTMENT
        //    Female: Seamless 11x12 Teardrop Dome (clean feathered upper slope!) + Flush Spence Axillary Tail
        //    Male:   Distinct inferolateral Pectoral Fat Pad (#1 in Ref #4) cleanly riding pec major lower border!
        // ---------------------------------------------------------------------
        if (fem > 0.12 and fp.mammary > 0.02) {
            const g_m = std.math.clamp(fp.mammary, 0.0, 2.0);
            const b_scale = fem * (0.55 + 0.45 * g_m) * (0.80 + 0.20 * fat_k);
            const drop = sp.bust_drop * (0.72 + 0.55 * lax);
            const proj = std.math.clamp(sp.bust_protrusion * (0.52 + 0.14 * fat_k) * g_m * fem, 0.006 * k, 0.030 * k);

            const r2 = anc.rib_ant_mid[si][1];
            const r3 = anc.rib_ant_mid[si][2];
            const r4 = anc.rib_ant_mid[si][3];
            const r5 = anc.rib_ant_mid[si][4];
            const r6 = anc.rib_ant_mid[si][5];
            const ax_lat = lerpV(anc.rib_lat[si][1], anc.rib_lat[si][3], 0.48);

            const b_cx = side * @max(@abs(r4.x) + 0.017 * k, sp.bust_sep_x * 0.98);
            const b_top_y = lerp(r2.y, r3.y, 0.62); // cleanly seated below upper clavicular pec ridge -> zero top-cap notch!
            const b_inf_y = lerp(r5.y, r6.y, 0.60) - drop * 0.30;
            const b_mid_y = lerp(b_top_y, b_inf_y, 0.57) - drop * 0.38;
            const b_z = lerp(r3.z, r5.z, 0.50) + 0.010 * k;

            // 2A. Primary Seamless Teardrop Mammary Dome (11 stations x 12 radial segments)
            const p0 = Vec3.init(b_cx - side * 0.005 * k, b_top_y, b_z - 0.001 * k);
            const pm = Vec3.init(b_cx + side * 0.004 * k, b_mid_y, b_z + 0.006 * k);
            const p1 = Vec3.init(b_cx + side * 0.006 * k, b_inf_y, b_z - 0.003 * k);

            const ru_dome = (0.049 + 0.008 * fat_k) * k * b_scale * soft;
            const rv_dome = (0.0148 + 0.0035 * fat_k) * k * b_scale;

            var cfg: SheetSpec = .{
                .name = "f_mammary_teardrop",
                .n_pts = 11,
                .snap_mask = torso_m,
                .part_mask = torso_m,
                .embed_mid = 0.46,
                .embed_end = 0.22,
                .offset_scale = 0.40,
                .fair_iters = 2,
                .bridge_valleys = true,
                .radial_segs = 12,
                .skin_blend = 0.022,
                .normal_blend = 0.44,
                .snap_to_muscle = snap_on,
                .surface_offset_mm = off_mm,
            };
            const h_top = safeNorm(Vec3.init(side * 0.15, 0.16, 0.97), Vec3.init(0, 0, 1));
            const h_bot = safeNorm(Vec3.init(side * 0.24, -0.24, 0.94), Vec3.init(0, 0, 1));
            for (0..11) |i| {
                const t = @as(f32, @floatFromInt(i)) / 10.0;
                cfg.raw_pts[i] = evalQuad(p0, pm, p1, t);
                // Seamless teardrop: soft feathered upper slope merging cleanly onto pec major + full rounded lower pole!
                const w_env = asymProfile(t, 0.58, 0.64, 0.54, 0.24, 0.26);
                const d_env = asymProfile(t, 0.65, 1.18, 0.56, 0.24, 0.22);
                const p_env = asymProfile(t, 0.66, 1.42, 0.54, 0.04, 0.0);
                cfg.ru[i] = ru_dome * w_env;
                cfg.rv[i] = rv_dome * d_env;
                cfg.extra_lift_m[i] = proj * p_env;
                cfg.out_hints[i] = safeNorm(lerpV(h_top, h_bot, t), h_top);
            }
            try emitSurfaceFatSheet(scene, surface, trace, cfg);

            // 2B. Flush Axillary Tail of Spence (tucked cleanly inside superolateral dome -> smooth feather toward axilla!)
            const ax0 = Vec3.init(b_cx + side * ru_dome * 0.36, lerp(b_top_y, b_mid_y, 0.58), b_z - 0.004 * k);
            const ax1 = lerpV(ax_lat, anc.coracoid[si], 0.38).add(Vec3.init(side * 0.002 * k, -0.024 * k, 0.012 * k));
            const axm = lerpV(ax0, ax1, 0.52).add(Vec3.init(side * 0.004 * k, -0.004 * k, 0.006 * k));
            try addQuadSheet(
                scene,
                surface,
                trace,
                "f_mammary_axillary_tail",
                ax0,
                axm,
                ax1,
                (0.019 + 0.003 * fat_k) * k * b_scale * soft,
                (0.0034 + 0.0010 * fat_k) * k * b_scale,
                Vec3.init(side * 0.38, 0.04, 0.92),
                Vec3.init(side * 0.62, 0.02, 0.78),
                torso_m,
                torso_m,
                .{ .peak_t = 0.28, .end_w = 0.22, .end_d = 0.16, .embed_mid = 0.42, .embed_end = 0.10, .offset_scale = 0.28, .n_pts = 7, .radial_segs = 10, .fair_iters = 2 },
                snap_on,
                off_mm,
            );
        } else if (fp.mammary > 0.02 or male_w > 0.4) {
            // Male Pectoral Fat Pad (Ref #4, item #1): unmistakable sleek crescent along inferolateral pectoralis border!
            // Anchored along outer-lower pec margin using chest_rx / chest_rz so probe starts cleanly outside deep ribs!
            const g_m = @max(std.math.clamp(fp.mammary, 0.0, 2.0), 0.85 * male_w);
            const p_chest_z = sp.chest_rz * 0.72;
            const pm0 = atlas.pt(.chest, Vec3.init(side * sp.chest_rx * 0.70, sp.y_underbust + 0.014 * k, p_chest_z));
            const pm1 = atlas.pt(.chest, Vec3.init(side * sp.chest_rx * 0.98, sp.y_axilla - 0.016 * k, sp.chest_rz * 0.32));
            const pmm = atlas.pt(.chest, Vec3.init(side * sp.chest_rx * 0.88, lerp(sp.y_underbust, sp.y_axilla, 0.42), sp.chest_rz * 0.56));
            try addQuadSheet(
                scene,
                surface,
                trace,
                "f_male_pectoral_pad",
                pm0,
                pmm,
                pm1,
                0.0145 * k * lean_floor * soft * (0.70 + 0.30 * g_m),
                0.0046 * k * lean_floor * (0.70 + 0.30 * g_m),
                Vec3.init(side * 0.48, -0.16, 0.86),
                Vec3.init(side * 0.78, -0.06, 0.62),
                torso_m,
                torso_m,
                .{
                    .peak_t = 0.46,
                    .end_w = 0.24,
                    .end_d = 0.22,
                    .embed_mid = 0.90,
                    .embed_end = 0.36,
                    .offset_scale = 0.46,
                    .extra_mid_m = 0.0016 * k * lean_floor,
                    .n_pts = 8,
                    .fair_iters = 1,
                    .bridge_valleys = true,
                    .normal_blend = 0.45,
                },
                snap_on,
                off_mm,
            );
        }

        // ---------------------------------------------------------------------
        // 3. OBLIQUE FLANK / SUPRA-ILIAC CREST FAT PAD (Refs #1, #2 & #4 item #3!)
        // Runs along the SUPERIOR rim of the iliac crest from posterolateral lumbar hollow forward/down toward ASIS!
        // ---------------------------------------------------------------------
        if (fp.abdominal > 0.02) {
            const g_a = std.math.clamp(fp.abdominal, 0.0, 2.0);
            const asis = anc.asis[si];
            const psis = anc.psis[si];
            const fl_post = lerpV(psis, anc.iliac_crest[si][6], 0.48).add(Vec3.init(side * 0.016 * k, 0.024 * k, -0.010 * k));
            const fl_mid = anc.iliac_crest[si][3].add(Vec3.init(side * 0.018 * k, 0.016 * k, 0.004 * k));
            const fl_ant = lerpV(anc.iliac_crest[si][1], asis, 0.74).add(Vec3.init(side * 0.014 * k, 0.012 * k, 0.012 * k));
            const fl_ru = (0.018 + 0.008 * fem) * k * lean_floor * g_a * soft;
            const fl_rv = (0.0054 + 0.0026 * fem) * k * lean_floor * g_a;
            try addQuadSheet(
                scene,
                surface,
                trace,
                "f_flank_iliac_crest",
                fl_post,
                fl_mid,
                fl_ant,
                fl_ru,
                fl_rv,
                Vec3.init(side * 0.56, 0.14, -0.82),
                Vec3.init(side * 0.88, 0.04, 0.47),
                torso_m,
                torso_m,
                .{
                    .peak_t = 0.36,
                    .end_w = 0.24,
                    .end_d = 0.22,
                    .embed_mid = 0.82,
                    .embed_end = 0.30,
                    .offset_scale = 0.44,
                    .extra_mid_m = 0.0012 * k * lean_floor,
                    .n_pts = 9,
                    .fair_iters = 1,
                    .bridge_valleys = true,
                    .normal_blend = 0.50,
                },
                snap_on,
                off_mm,
            );
        }

        // ---------------------------------------------------------------------
        // 4. GLUTEAL FAT COMPLEX (Seamless Primary Dome + Broad Lateral Gluteal + Gluteal Fold Extension)
        // Refs #1, #2 (Goldfinger Back/Side), #4 (Male #4 Lateral Gluteal & #5 Inf Gluteal Extension)
        // ---------------------------------------------------------------------
        if (fp.gluteal > 0.02) {
            const g_g = std.math.clamp(fp.gluteal, 0.0, 2.0);
            const psis = anc.psis[si];
            const isch = anc.ischial_tub[si];
            const troch = anc.greater_troch[si];
            const il_mid = anc.iliac_crest[si][4];
            const il_post = anc.iliac_crest[si][7];
            const sac_mid = anc.sacrum_lat[si][2];
            const g_drop = 0.009 * k * lax;
            const g_y_fold = isch.y - (0.010 + 0.005 * fem) * k - g_drop;

            // 4A. Lateral Gluteal Fat Pad (over Gluteus Medius: tightly bridges Flank Pad -> Posterior Gluteal -> Outer Thigh!)
            if (fem > 0.22) {
                const lg0 = lerpV(il_post, il_mid, 0.46).add(Vec3.init(side * 0.010 * k, -0.010 * k, -0.012 * k));
                const lg1 = troch.add(Vec3.init(side * 0.008 * k, 0.006 * k, -0.002 * k));
                const lgm = lerpV(lg0, lg1, 0.50).add(Vec3.init(side * 0.012 * k, -0.002 * k, -0.008 * k));
                try addQuadSheet(
                    scene,
                    surface,
                    trace,
                    "f_gluteal_lateral",
                    lg0,
                    lgm,
                    lg1,
                    (0.032 + 0.014 * fem) * k * fat_k * g_g * soft,
                    (0.0044 + 0.0042 * fem) * k * fat_k * g_g,
                    Vec3.init(side * 0.78, 0.06, -0.62),
                    Vec3.init(side * 0.94, -0.02, -0.34),
                    torso_m | leg_m,
                    torso_m | leg_m,
                    .{
                        .peak_t = 0.48,
                        .exp_w0 = 0.58,
                        .exp_w1 = 0.62,
                        .embed_mid = 0.44,
                        .embed_end = 0.14,
                        .offset_scale = 0.34,
                        .n_pts = 9,
                        .radial_segs = 12,
                    },
                    snap_on,
                    off_mm,
                );
            }

            // 4B. Posterior Gluteal Dome (Female full continuous hemisphere / Male inferolateral #4 wedge)
            if (fem > 0.22) {
                const gx_top = side * lerp(@abs(sac_mid.x) + 0.018 * k, @abs(il_post.x) + 0.012 * k, 0.50);
                const gx_mid = side * lerp(@abs(isch.x) + 0.014 * k, @abs(troch.x) - 0.014 * k, 0.52);
                const gx_bot = side * lerp(@abs(isch.x) + 0.010 * k, @abs(troch.x) - 0.022 * k, 0.44);

                const gp0 = Vec3.init(gx_top, psis.y + 0.002 * k, psis.z - 0.010 * k);
                const gp1 = Vec3.init(gx_bot, g_y_fold, isch.z - 0.018 * k);
                const gpm = Vec3.init(gx_mid, lerp(gp0.y, gp1.y, 0.56) - g_drop * 0.4, lerp(gp0.z, gp1.z, 0.52) - (0.011 + 0.005 * fem) * k);

                const gp_ru = (0.050 + 0.018 * fem) * k * (0.62 + 0.38 * fat_k) * g_g * soft;
                const gp_rv = (0.0085 + 0.0078 * fem) * k * (0.60 + 0.40 * fat_k) * g_g;

                try addQuadSheet(
                    scene,
                    surface,
                    trace,
                    "f_gluteal_posterior_dome",
                    gp0,
                    gpm,
                    gp1,
                    gp_ru,
                    gp_rv,
                    Vec3.init(side * 0.22, 0.14, -0.96),
                    Vec3.init(side * 0.22, -0.24, -0.94),
                    torso_m | leg_m,
                    torso_m | leg_m,
                    .{
                        .peak_t = 0.56,
                        .exp_w0 = 0.54, // fuller rounded superior-gluteal arc matching Goldfinger back view
                        .exp_w1 = 0.58,
                        .exp_d0 = 0.88,
                        .exp_d1 = 0.64,
                        .end_w = 0.28,
                        .end_d = 0.18,
                        .embed_mid = 0.32,
                        .embed_end = 0.08,
                        .offset_scale = 0.30,
                        .extra_mid_m = 0.0022 * k * fem * fat_k * g_g,
                        .n_pts = 11,
                        .radial_segs = 12,
                        .skin_blend = 0.022,
                        .normal_blend = 0.52,
                    },
                    snap_on,
                    off_mm,
                );
            } else {
                // Male Lateral-Inferior Gluteal Fat Pad (Ref #4, item #4: oblique lower-outer buttock wedge!)
                const mg0 = lerpV(il_post, troch, 0.56).add(Vec3.init(side * 0.012 * k, 0.014 * k, -0.022 * k));
                const mg1 = Vec3.init(side * lerp(@abs(isch.x), @abs(troch.x), 0.38), g_y_fold + 0.004 * k, isch.z - 0.026 * k);
                const mgm = lerpV(mg0, mg1, 0.50).add(Vec3.init(side * 0.008 * k, -0.008 * k, -0.016 * k));
                try addQuadSheet(
                    scene,
                    surface,
                    trace,
                    "f_gluteal_male_lateral",
                    mg0,
                    mgm,
                    mg1,
                    0.027 * k * lean_floor * g_g * soft,
                    0.0070 * k * lean_floor * g_g,
                    Vec3.init(side * 0.56, -0.08, -0.82),
                    Vec3.init(side * 0.26, -0.22, -0.94),
                    torso_m | leg_m,
                    torso_m | leg_m,
                    .{ .peak_t = 0.48, .embed_mid = 0.62, .embed_end = 0.18, .offset_scale = 0.36, .n_pts = 9, .radial_segs = 10 },
                    snap_on,
                    off_mm,
                );
            }

            // 4C. Inferior Gluteal Fat Extension (Ref #2 & Ref #4 item #5: compact cushion beneath gluteal fold!)
            const ig0 = Vec3.init(side * (@abs(isch.x) + 0.004 * k), g_y_fold - 0.006 * k, isch.z - 0.018 * k);
            const ig1 = Vec3.init(side * lerp(@abs(isch.x), @abs(troch.x), 0.78), g_y_fold + 0.004 * k, troch.z - 0.018 * k);
            const igm = lerpV(ig0, ig1, 0.48).add(Vec3.init(side * 0.002 * k, -0.006 * k, -0.010 * k));
            try addQuadSheet(
                scene,
                surface,
                trace,
                "f_gluteal_inf_extension",
                ig0,
                igm,
                ig1,
                (0.013 + 0.006 * fem) * k * lean_floor * g_g * soft,
                (0.0048 + 0.0024 * fem) * k * lean_floor * g_g,
                Vec3.init(side * 0.12, -0.34, -0.93),
                Vec3.init(side * 0.48, -0.22, -0.85),
                torso_m | leg_m,
                torso_m | leg_m,
                .{ .peak_t = 0.46, .embed_mid = 0.52, .embed_end = 0.16, .offset_scale = 0.32, .n_pts = 8, .radial_segs = 10 },
                snap_on,
                off_mm,
            );
        }

        // ---------------------------------------------------------------------
        // 5. LOWER LIMB, KNEE & ANKLE FAT PADS + UPPER ARM CUSHION
        // Refs #1, #2 (Goldfinger), #4 (Male #6 Infrapatellar, #7 Popliteal)
        // ---------------------------------------------------------------------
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
            const pes = anc.pes_anserinus[si];
            const calc = anc.calcaneal_tub[si];

            // 5A. Outer Thigh / Trochanteric "Saddlebag" Fat Pad (Ref #1 & #2 Back/Side)
            const ot_vis = (0.20 + 0.80 * fem) * fat_k * g_l;
            if (ot_vis > 0.16) {
                const ot0 = troch.add(Vec3.init(side * 0.008 * k, 0.012 * k, -0.010 * k));
                const ot1 = lerpV(troch, lat_c, 0.64).add(Vec3.init(side * 0.010 * k, 0, -0.002 * k));
                const otm = lerpV(ot0, ot1, 0.42).add(Vec3.init(side * (0.008 + 0.005 * fem) * k, 0, -0.006 * k));
                try addQuadSheet(
                    scene,
                    surface,
                    trace,
                    "f_thigh_trochanteric_outer",
                    ot0,
                    otm,
                    ot1,
                    (0.024 + 0.012 * fem) * k * (0.60 + 0.40 * fat_k) * g_l * soft,
                    (0.0038 + 0.0052 * fem) * k * (0.58 + 0.42 * fat_k) * g_l,
                    Vec3.init(side * 0.90, 0.0, -0.42),
                    Vec3.init(side * 0.97, 0.0, -0.22),
                    torso_m | leg_m,
                    leg_m,
                    .{
                        .peak_t = 0.40,
                        .embed_mid = 0.38,
                        .embed_end = 0.12,
                        .offset_scale = 0.32,
                        .extra_mid_m = 0.0010 * k * fem * fat_k * g_l,
                        .n_pts = 10,
                        .radial_segs = 10,
                    },
                    snap_on,
                    off_mm,
                );

                // Anterolateral thigh soft transition over mid-vastus lateralis
                if (fem > 0.32) {
                    const al0 = troch.add(Vec3.init(side * 0.004 * k, -0.052 * k, 0.018 * k));
                    const al1 = lerpV(troch, lat_c, 0.74).add(Vec3.init(side * 0.008 * k, 0, 0.018 * k));
                    const alm = lerpV(al0, al1, 0.48).add(Vec3.init(side * 0.006 * k, 0, 0.010 * k));
                    try addQuadSheet(
                        scene,
                        surface,
                        trace,
                        "f_thigh_anterolateral",
                        al0,
                        alm,
                        al1,
                        (0.020 * fem) * k * fat_k * g_l * soft,
                        (0.0042 * fem) * k * fat_k * g_l,
                        Vec3.init(side * 0.78, 0.0, 0.62),
                        Vec3.init(side * 0.72, 0.0, 0.69),
                        leg_m,
                        leg_m,
                        .{ .peak_t = 0.46, .embed_mid = 0.42, .embed_end = 0.12, .offset_scale = 0.30, .n_pts = 8 },
                        snap_on,
                        off_mm,
                    );
                }
            }

            // 5B. Inner Thigh Fat Pad (Ref #1 & #2 Front/Back)
            const it_vis = (0.22 + 0.78 * fem) * fat_k * g_l;
            if (it_vis > 0.16) {
                const it0 = hip.add(Vec3.init(-side * 0.024 * k, -0.056 * k, -0.003 * k));
                const it1 = lerpV(hip, med_c, 0.66).add(Vec3.init(-side * 0.020 * k, 0, -0.001 * k));
                const itm = lerpV(it0, it1, 0.42).add(Vec3.init(-side * (0.011 + 0.005 * fem) * k, 0, 0.002 * k));
                try addQuadSheet(
                    scene,
                    surface,
                    trace,
                    "f_thigh_medial",
                    it0,
                    itm,
                    it1,
                    (0.018 + 0.010 * fem) * k * (0.60 + 0.40 * fat_k) * g_l * soft,
                    (0.0036 + 0.0048 * fem) * k * (0.58 + 0.42 * fat_k) * g_l,
                    Vec3.init(-side * 0.96, 0.0, 0.24),
                    Vec3.init(-side * 0.94, 0.0, 0.18),
                    leg_m,
                    leg_m,
                    .{ .peak_t = 0.36, .embed_mid = 0.42, .embed_end = 0.12, .offset_scale = 0.30, .n_pts = 9 },
                    snap_on,
                    off_mm,
                );
            }

            // 5C. Lower Anterior Thigh / Suprapatellar Fat Pad (Goldfinger Ref #2 Front & Side!)
            if (fem > 0.25) {
                const la0 = pat_sup.add(Vec3.init(-side * 0.002 * k, 0.058 * k, 0.012 * k));
                const la1 = pat_sup.add(Vec3.init(0, 0.006 * k, 0.012 * k));
                const lam = lerpV(la0, la1, 0.52).add(Vec3.init(0, 0, 0.010 * k));
                try addQuadSheet(
                    scene,
                    surface,
                    trace,
                    "f_thigh_lower_anterior",
                    la0,
                    lam,
                    la1,
                    (0.0170 * fem) * k * fat_k * g_l * soft,
                    (0.0042 * fem) * k * fat_k * g_l,
                    Vec3.init(side * 0.04, 0.08, 0.99),
                    Vec3.init(0, 0.04, 1.0),
                    leg_m,
                    leg_m,
                    .{
                        .peak_t = 0.54,
                        .embed_mid = 0.80,
                        .embed_end = 0.30,
                        .offset_scale = 0.38,
                        .extra_mid_m = 0.0010 * k * fem * fat_k,
                        .n_pts = 7,
                        .fair_iters = 1,
                        .bridge_valleys = true,
                    },
                    snap_on,
                    off_mm,
                );
            }

            // 5D. Bilateral Infrapatellar (Hoffa's) Fat Pads flanking Patellar Tendon (Refs #1, #2 & #4 item #6!)
            // Cleanly seated outside the lateral/medial borders of patellar ligament so BOTH male & female show crisp pillows!
            for ([2]f32{ -1.0, 1.0 }) |hs| {
                const h_x = side * hs * 0.0185 * k;
                const hp0 = pat_inf.add(Vec3.init(h_x * 0.95, 0.003 * k, 0.014 * k));
                const hp1 = tib_tub.add(Vec3.init(h_x * 0.85, 0.007 * k, 0.012 * k));
                const hpm = lerpV(hp0, hp1, 0.48).add(Vec3.init(h_x * 0.20, 0, 0.012 * k));
                const h_nrm = safeNorm(Vec3.init(side * hs * 0.48, -0.05, 0.88), Vec3.init(0, 0, 1));
                try addQuadSheet(
                    scene,
                    surface,
                    trace,
                    if (hs < 0) "f_knee_hoffa_med" else "f_knee_hoffa_lat",
                    hp0,
                    hpm,
                    hp1,
                    0.0094 * k * lean_floor * soft * (0.72 + 0.28 * g_l),
                    0.0046 * k * lean_floor * (0.72 + 0.28 * g_l),
                    h_nrm,
                    h_nrm,
                    leg_m,
                    leg_m,
                    .{
                        .peak_t = 0.46,
                        .end_w = 0.26,
                        .end_d = 0.24,
                        .embed_mid = 0.90,
                        .embed_end = 0.36,
                        .offset_scale = 0.42,
                        .extra_mid_m = 0.0014 * k * lean_floor,
                        .n_pts = 6,
                        .fair_iters = 1,
                        .bridge_valleys = true,
                        .normal_blend = 0.42,
                    },
                    snap_on,
                    off_mm,
                );
            }

            // 5E. Pes Anserinus ("Goosefoot") Medial Knee Fat Pad (Ref #1 Front & Back!)
            const pa0 = med_c.add(Vec3.init(-side * 0.018 * k, 0.016 * k, 0.005 * k));
            const pa1 = pes.add(Vec3.init(-side * 0.014 * k, -0.022 * k, -0.002 * k));
            const pam = lerpV(pa0, pa1, 0.50).add(Vec3.init(-side * 0.014 * k, 0, 0.002 * k));
            try addQuadSheet(
                scene,
                surface,
                trace,
                "f_knee_pes_anserinus",
                pa0,
                pam,
                pa1,
                (0.0135 + 0.006 * fem) * k * lean_floor * g_l * soft,
                (0.0034 + 0.0034 * fem) * k * lean_floor * g_l,
                Vec3.init(-side * 0.88, 0.0, 0.46),
                Vec3.init(-side * 0.92, -0.04, 0.38),
                leg_m,
                leg_m,
                .{
                    .peak_t = 0.48,
                    .embed_mid = 0.78,
                    .embed_end = 0.28,
                    .offset_scale = 0.38,
                    .extra_mid_m = 0.0010 * k * lean_floor,
                    .n_pts = 7,
                    .fair_iters = 1,
                    .bridge_valleys = true,
                },
                snap_on,
                off_mm,
            );

            // 5F. Popliteal Fat Pad (Refs #1, #2 & #4 item #7: sleek diamond cushion in posterior knee fossa!)
            const pop_c = kn_c.add(Vec3.init(0, -0.006 * k, -0.022 * k));
            try addQuadSheet(
                scene,
                surface,
                trace,
                "f_knee_popliteal",
                pop_c.add(Vec3.init(0, 0.044 * k, -0.004 * k)),
                pop_c.add(Vec3.init(0, 0.002 * k, -0.008 * k)),
                pop_c.add(Vec3.init(0, -0.040 * k, -0.002 * k)),
                (0.014 + 0.005 * fem) * k * lean_floor * soft * (0.72 + 0.28 * g_l),
                (0.0044 + 0.0022 * fem) * k * lean_floor * (0.72 + 0.28 * g_l),
                Vec3.init(0, 0.06, -0.99),
                Vec3.init(0, -0.06, -0.99),
                leg_m,
                leg_m,
                .{ .peak_t = 0.50, .embed_mid = 0.62, .embed_end = 0.20, .offset_scale = 0.36, .n_pts = 7 },
                snap_on,
                off_mm,
            );

            // 5G. Kager's Pre-Achilles Fat Pad (Ref #1 Back: bilateral retrocalcaneal cushions flanking Achilles tendon!)
            const ach_top = lerpV(kn_c, calc, 0.74).add(Vec3.init(0, 0, -0.018 * k));
            const ach_bot = calc.add(Vec3.init(0, 0.014 * k, 0.006 * k));
            for ([2]f32{ -1.0, 1.0 }) |ks| {
                const kx = side * ks * 0.0115 * k;
                const k0 = ach_top.add(Vec3.init(kx * 0.85, 0, 0.004 * k));
                const k1 = ach_bot.add(Vec3.init(kx * 0.98, 0, 0.002 * k));
                const km = lerpV(k0, k1, 0.56).add(Vec3.init(kx * 0.32, 0, 0.002 * k));
                const knrm = safeNorm(Vec3.init(side * ks * 0.78, -0.05, -0.62), Vec3.init(0, 0, -1));
                try addQuadSheet(
                    scene,
                    surface,
                    trace,
                    if (ks < 0) "f_ankle_kager_med" else "f_ankle_kager_lat",
                    k0,
                    km,
                    k1,
                    0.0076 * k * lean_floor * soft * (0.72 + 0.28 * g_l),
                    0.0038 * k * lean_floor * (0.72 + 0.28 * g_l),
                    knrm,
                    knrm,
                    leg_m | foot_m,
                    leg_m | foot_m,
                    .{ .peak_t = 0.62, .embed_mid = 0.66, .embed_end = 0.20, .offset_scale = 0.30, .n_pts = 6, .fair_iters = 1 },
                    snap_on,
                    off_mm,
                );
            }

            // 5H. Posterior Upper Arm Fat Pad (Ref #1 Back: smooth broad cushion from posterior deltoid down triceps!)
            const sh = anc.hum_head[si];
            const delt = anc.deltoid_tub[si];
            const el = anc.olecranon[si];
            const arm_vis = (0.28 + 0.72 * fem) * fat_k * g_l;
            if (arm_vis > 0.16) {
                const ua0 = lerpV(sh, delt, 0.52).add(Vec3.init(side * 0.012 * k, -0.004 * k, -0.017 * k));
                const ua1 = lerpV(sh, el, 0.83).add(Vec3.init(side * 0.002 * k, 0.004 * k, -0.017 * k));
                const uam = lerpV(ua0, ua1, 0.44).add(Vec3.init(side * 0.008 * k, 0, -0.014 * k));
                try addQuadSheet(
                    scene,
                    surface,
                    trace,
                    "f_arm_posterior",
                    ua0,
                    uam,
                    ua1,
                    (0.016 + 0.009 * fem) * k * (0.60 + 0.40 * fat_k) * g_l * soft,
                    (0.0036 + 0.0042 * fem) * k * (0.58 + 0.42 * fat_k) * g_l,
                    Vec3.init(side * 0.44, 0.0, -0.90),
                    Vec3.init(side * 0.22, 0.0, -0.97),
                    arm_m,
                    arm_m,
                    .{ .peak_t = 0.42, .embed_mid = 0.46, .embed_end = 0.14, .offset_scale = 0.34, .n_pts = 10, .radial_segs = 12 },
                    snap_on,
                    off_mm,
                );
            }
        }
    }

    // =========================================================================
    // DEEP INVESTING FASCIA & VISCERAL CAVITY CORE (Internal L5 skin support only, `visible = false`)
    // =========================================================================
    {
        const cerv_fill_x = (0.91 - 0.09 * sp.sex) * (1.0 - sp.stylize_anime) + 0.94 * sp.stylize_anime;
        const cerv_fill_z = (0.89 - 0.08 * sp.sex) * (1.0 - sp.stylize_anime) + 0.92 * sp.stylize_anime;
        const visc_pts = [_]Vec3{
            atlas.pt(.pelvis, Vec3.init(0, sp.y_crotch + 0.028, -0.006)),
            atlas.pt(.pelvis, Vec3.init(0, sp.y_hip_wide, -0.006)),
            atlas.pt(.spine_low, Vec3.init(0, sp.y_iliac, 0.002)),
            atlas.pt(.spine_low, Vec3.init(0, sp.y_waist, 0.008)),
            atlas.pt(.spine_mid, Vec3.init(0, sp.y_underbust, -0.002)),
            atlas.pt(.chest, Vec3.init(0, sp.y_bust, -0.006)),
            atlas.pt(.chest, Vec3.init(0, sp.y_axilla, -0.008)),
            atlas.pt(.chest, Vec3.init(0, sp.y_clavicle, -0.004)),
            atlas.pt(.neck, Vec3.init(0, sp.y_neck_base + 0.012, -0.002 * k)),
            atlas.pt(.neck, Vec3.init(0, sp.y_chin - 0.006, -0.001 * k)),
            atlas.pt(.head, Vec3.init(0, sp.y_chin + 0.012, 0.008)),
        };
        const visc_ru = [_]f32{
            sp.hip_rx * 0.62,
            sp.hip_rx * 0.84,
            sp.waist_rx * 0.90,
            sp.waist_rx * 0.88,
            sp.chest_rx * 0.84,
            sp.chest_rx * 0.88,
            sp.chest_rx * 0.86,
            sp.neck_rx * (1.05 * cerv_fill_x),
            sp.neck_rx * (1.00 * cerv_fill_x),
            sp.neck_rx * (1.01 * cerv_fill_x),
            sp.neck_rx * (1.05 * cerv_fill_x),
        };
        const visc_rv = [_]f32{
            sp.hip_rz_front * 0.65,
            sp.hip_rz_front * 0.82,
            sp.waist_rz * 0.86,
            sp.waist_rz * 0.84,
            sp.chest_rz * 0.82,
            sp.chest_rz * 0.84,
            sp.chest_rz * 0.78,
            sp.neck_rz * (1.00 * cerv_fill_z),
            sp.neck_rz * (0.98 * cerv_fill_z),
            sp.neck_rz * (0.99 * cerv_fill_z),
            sp.neck_rz * (1.04 * cerv_fill_z),
        };
        try scene.addFasciaCore("fc_torso_visceral_core", &visc_pts, &visc_ru, &visc_rv, Vec3.init(0, 0, 1));
    }
}
