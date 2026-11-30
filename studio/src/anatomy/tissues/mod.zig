//! Layer 3 (L3): True Anatomical Subcutaneous Adipose Depots (dynamically seated onto L1 Bone + L2 Muscle outer surface!)
//! Layer 4 (L4): True Superficial Venous Network (Cephalic, Basilic, Median Cubital, Dorsal Hand Arch,
//!               Great & Small Saphenous, External Jugular, Superficial Temporal veins).
//!
//! Causal Dependency Chain:
//!   L1 Sculpted Bones (`OsteoAnchors`) + L2 Sculpted Muscles (`TissueSurfaceSnapper`)
//!   -> L3 Adipose Pads sample true outer muscle/bone fascia surface and lift along outward normal by `surface_offset_mm`!
//!   When ANY skeletal or muscular parameter changes, every fat pad automatically migrates to the NEW outer surface.
const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../../core/spec.zig");
const ansur = @import("../../core/ansur2.zig");
const sys = @import("../system.zig");
const ba = @import("../anchors.zig");
const trace_mod = @import("../trace.zig");

const Vec3 = math.Vec3;
const Bone = spec.Bone;
const LandmarkAtlas = ansur.LandmarkAtlas;
const AnatomyScene = sys.AnatomyScene;

fn vecLen(v: Vec3) f32 {
    return @sqrt(v.dot(v));
}

fn lerpV(a: Vec3, b: Vec3, t: f32) Vec3 {
    return a.mul(1.0 - t).add(b.mul(t));
}

fn safeNorm(v: Vec3, fb: Vec3) Vec3 {
    const l2 = v.dot(v);
    return if (l2 > 1e-10) v.mul(1.0 / @sqrt(l2)) else fb;
}

/// Helper: attaches a 3-station subcutaneous adipose pad onto the TRUE outer surface of newly sculpted
/// L2 muscles + L1 bones via `TissueSurfaceSnapper`, then lifts along the outer fascia normal and records `FatTrace`!
fn addAttachedFatPad(
    scene: *AnatomyScene,
    surface: ?*const ba.TissueSurfaceSnapper,
    trace: ?*trace_mod.SculptTrace,
    name: []const u8,
    raw_p0: Vec3,
    raw_mid: Vec3,
    raw_p1: Vec3,
    ru: f32,
    rv: f32,
    up_hint_in: Vec3,
    part_mask: u16,
    snap_to_muscle: bool,
    surface_offset_mm: f32,
    mid_extra_lift_mm: f32,
) !void {
    if (ru < 0.0015 or rv < 0.0010) return;
    const up_hint = safeNorm(up_hint_in, Vec3.init(0, 0, 1));
    const raw = [3]Vec3{ raw_p0, raw_mid, raw_p1 };
    var surf_pts = raw;
    var surf_nrms = [3]Vec3{ up_hint, up_hint, up_hint };
    var final_pts = raw;
    var support_kind = [3]u8{ 1, 1, 1 };
    var shift_sum: f32 = 0.0;
    var gap_sum: f32 = 0.0;

    // Seat ends flush to outer fascia (`offset + 0.12 * rv`), mid resting right on the muscle surface (`offset + 0.22 * rv`)
    // so fat cushions hug sculpted muscles tightly without sinking inside or protruding past skin containment!
    const lifts_mm = [3]f32{
        surface_offset_mm + rv * 120.0,
        surface_offset_mm + rv * 220.0 + mid_extra_lift_mm,
        surface_offset_mm + rv * 120.0,
    };

    if (snap_to_muscle) {
        if (surface) |snapper| {
            for (0..3) |i| {
                const res = snapper.snapToOuterSurface(raw[i], part_mask, lifts_mm[i], up_hint);
                surf_pts[i] = res.surface_pos;
                surf_nrms[i] = res.normal;
                final_pts[i] = res.lifted_pos;
                support_kind[i] = res.kind;
                shift_sum += res.shift_mm;
                gap_sum += res.gap_mm;
            }
        }
    }

    // Use averaged outer fascia normal so elliptical pad cross-section lies tangent to muscle surface!
    const avg_n = safeNorm(surf_nrms[0].add(surf_nrms[1].mul(1.5)).add(surf_nrms[2]), up_hint);
    try scene.addFatPad(name, final_pts[0], final_pts[1], final_pts[2], ru, rv, avg_n);

    if (trace) |tr| {
        try tr.fats.append(tr.gpa, .{
            .name = name,
            .raw_pts = raw,
            .surface_pts = surf_pts,
            .surface_normals = surf_nrms,
            .final_pts = final_pts,
            .support_kind = support_kind,
            .attach_shift_mm = shift_sum / 3.0,
            .surface_gap_mm = gap_sum / 3.0,
        });
    }
}

pub fn buildFatAndVessels(scene: *AnatomyScene, atlas: *const LandmarkAtlas) !void {
    const fallback = ba.OsteoAnchors.initFallback(atlas);
    try buildFatAndVesselsAttached(scene, atlas, &fallback, null, null);
}

pub fn buildFatAndVesselsAttached(
    scene: *AnatomyScene,
    atlas: *const LandmarkAtlas,
    anc: *const ba.OsteoAnchors,
    surface: ?*const ba.TissueSurfaceSnapper,
    trace: ?*trace_mod.SculptTrace,
) !void {
    const sp = atlas.sp;
    const fp = sp.fat_params;
    const k = sp.height / 1.629;
    // Fat thickness multiplier directly driven by biological body fat percentage (0.12 lean -> 0.55x, 0.22 norm -> 1.0x, 0.36 soft -> 1.65x)
    const fat_k = std.math.clamp(sp.body_fat_pct / 0.21, 0.30, 1.85);
    const soft = std.math.clamp(fp.pad_softness, 0.50, 1.65);
    // Estrogenic gynoid fat distribution (defaults to 1-sex on presets, independently tunable via fp.gynoid_bias!)
    const fem = std.math.clamp(fp.gynoid_bias, 0.0, 1.0);
    const snap_on = fp.snap_to_muscle;
    const off_mm = std.math.clamp(fp.surface_offset_mm, 0.0, 12.0);
    const j = atlas.bind_joints;

    const torso_m: u16 = spec.partBit(.torso);
    const hn_m: u16 = spec.partBit(.head_neck);

    // =========================================================================
    // LAYER 3: SUBCUTANEOUS ADIPOSE FAT PADS (Anchored to L1 OsteoAnchors & Seated on L2 Muscle Fascia!)
    // =========================================================================
    for ([2]f32{ 1.0, -1.0 }) |side| {
        const si = ba.sideIdx(side);
        const b_th: Bone = if (side > 0) .thigh_l else .thigh_r;
        const b_ua: Bone = if (side > 0) .upper_arm_l else .upper_arm_r;
        const b_fa: Bone = if (side > 0) .forearm_l else .forearm_r;
        const leg_m = ba.legMask(side);
        const arm_m = ba.armMask(side);

        // 1. Facial Buccal & Malar Fat Pads (anchored from L1 zygomatic arch & gonial angle -> seated on masseter!)
        if (fp.buccal > 0.02) {
            const g_b = std.math.clamp(fp.buccal, 0.0, 2.0);
            const f_p0 = anc.zygomatic_arch[si][0].add(Vec3.init(0, -0.002 * k, 0.006 * k));
            const f_p1 = lerpV(anc.gonial_angle[si], anc.chin_menton, 0.44).add(Vec3.init(0, 0.012 * k, 0.008 * k));
            const f_mid = lerpV(f_p0, f_p1, 0.5).add(Vec3.init(side * 0.005 * k, 0, 0.007 * k));
            const rf = (0.009 + 0.003 * fem) * k * fat_k * g_b;
            try addAttachedFatPad(
                scene,
                surface,
                trace,
                "f_buccal_malar",
                f_p0,
                f_mid,
                f_p1,
                rf * soft,
                rf * 0.38,
                Vec3.init(side * 0.55, 0, 0.84),
                hn_m,
                snap_on,
                off_mm * 0.35,
                0.0,
            );
        }

        // 2. Mammary Gland & Adipose Capsule (anchored to L1 anterior ribs 2..6 -> seated over L2 pectoralis major!)
        if (fem > 0.12 and fp.mammary > 0.02) {
            const g_m = std.math.clamp(fp.mammary, 0.0, 2.0);
            const p_top = lerpV(anc.rib_ant_mid[si][1], anc.rib_ant_mid[si][2], 0.5).add(Vec3.init(side * 0.012 * k, 0.012 * k, 0.010 * k));
            const p_bot = anc.rib_ant_mid[si][5].add(Vec3.init(side * 0.015 * k, -0.006 * k, 0.012 * k));
            const p_apex = lerpV(p_top, p_bot, 0.58).add(Vec3.init(side * 0.006 * k, -sp.bust_drop * 0.85, sp.bust_protrusion * (0.42 + 0.22 * fat_k)));
            const rw = (0.042 + 0.005 * fat_k) * k * fem * (0.55 + 0.45 * g_m) * soft;
            const rd = (0.0135 + 0.0035 * fat_k) * k * fem * g_m;
            try addAttachedFatPad(
                scene,
                surface,
                trace,
                "f_mammary_capsule",
                p_top,
                p_apex,
                p_bot,
                rw,
                rd,
                Vec3.init(side * 0.12, -0.08, 0.98),
                torso_m,
                snap_on,
                off_mm * 0.50,
                0.0,
            );
        }

        // 3. Infra-Umbilical Abdominal & Lateral Flank Adipose Sheet (anchored to L1 ribs/iliac crest/trochanter -> seated on obliques & rectus!)
        if (fp.abdominal > 0.02) {
            const g_a = std.math.clamp(fp.abdominal, 0.0, 2.0);
            const a0 = lerpV(anc.costal_arch[si][1], anc.asis[si], 0.42).add(Vec3.init(-side * 0.012 * k, 0.010 * k, 0.014 * k));
            const a1 = lerpV(anc.pubic_crest[si], anc.asis[si], 0.35).add(Vec3.init(0, 0.012 * k, 0.014 * k));
            const amid = lerpV(a0, a1, 0.5).add(Vec3.init(side * 0.004 * k, 0, 0.006 * k * fat_k));
            try addAttachedFatPad(
                scene,
                surface,
                trace,
                "f_abdominal_pad",
                a0,
                amid,
                a1,
                0.034 * k * fat_k * g_a * soft,
                0.009 * k * fat_k * g_a,
                Vec3.init(side * 0.14, 0, 0.99),
                torso_m,
                snap_on,
                off_mm,
                0.0,
            );

            const fl0 = anc.rib_10_12_tip[si][0].add(Vec3.init(side * 0.008 * k, -0.014 * k, 0.002 * k));
            const fl1 = anc.greater_troch[si].add(Vec3.init(side * 0.004 * k, -0.006 * k, -0.004 * k));
            const flm = anc.iliac_crest[si][3].add(Vec3.init(side * (0.006 + 0.004 * fem) * k * fat_k, -0.010 * k, -0.004 * k));
            try addAttachedFatPad(
                scene,
                surface,
                trace,
                "f_iliac_trochanteric",
                fl0,
                flm,
                fl1,
                0.026 * k * (0.65 + 0.35 * fem) * fat_k * g_a * soft,
                0.008 * k * fat_k * g_a,
                Vec3.init(side, 0, 0),
                torso_m | leg_m,
                snap_on,
                off_mm,
                0.0,
            );
        }

        // 4. Gluteal Subcutaneous Adipose Pad (anchored from L1 PSIS & ischial tuberosity -> seated on L2 Gluteus Maximus!)
        if (fp.gluteal > 0.02) {
            const g_g = std.math.clamp(fp.gluteal, 0.0, 2.0);
            const g0 = anc.psis[si].add(Vec3.init(side * 0.024 * k, -0.014 * k, -0.020 * k));
            const g1 = anc.ischial_tub[si].add(Vec3.init(side * 0.018 * k, -0.016 * k, -0.034 * k));
            const gmid = lerpV(g0, g1, 0.54).add(Vec3.init(side * 0.018 * k, -0.006 * k, -(0.022 + 0.016 * fem) * k * fat_k));
            try addAttachedFatPad(
                scene,
                surface,
                trace,
                "f_gluteal_pad",
                g0,
                gmid,
                g1,
                0.048 * k * (0.75 + 0.25 * fem) * fat_k * g_g * soft,
                (0.015 + 0.012 * fem) * k * fat_k * g_g,
                Vec3.init(side * 0.25, -0.05, -0.96),
                torso_m | leg_m,
                snap_on,
                off_mm,
                2.5 * fem * g_g,
            );
        }

        // 5. Medial & Anterior-Lateral Thigh + Posterior Upper-Arm Cushions (seated on quadriceps / adductors / triceps!)
        if (fp.limb > 0.02) {
            const g_l = std.math.clamp(fp.limb, 0.0, 2.0);
            const hip = anc.fem_head[si];
            const kn = lerpV(anc.fem_med_condyle[si], anc.fem_lat_condyle[si], 0.5);
            const m0 = hip.add(Vec3.init(-side * 0.016 * k, -0.064 * k, 0.002));
            const m1 = kn.add(Vec3.init(-side * 0.024 * k, 0.075 * k, 0.004));
            const mmid = lerpV(m0, m1, 0.48).add(Vec3.init(-side * (0.010 + 0.006 * fem) * k * fat_k, 0, 0));
            try addAttachedFatPad(
                scene,
                surface,
                trace,
                "f_thigh_medial",
                m0,
                mmid,
                m1,
                0.022 * k * fat_k * g_l * soft,
                (0.010 + 0.005 * fem) * k * fat_k * g_l,
                Vec3.init(-side, 0, 0.12),
                leg_m,
                snap_on,
                off_mm * 0.85,
                0.0,
            );

            const l0 = anc.greater_troch[si].add(Vec3.init(side * 0.010 * k, -0.036 * k, 0.004));
            const l1 = anc.fem_lat_condyle[si].add(Vec3.init(side * 0.014 * k, 0.085 * k, 0.006));
            const lmid = lerpV(l0, l1, 0.42).add(Vec3.init(side * (0.008 + 0.006 * fem) * k * fat_k, 0, 0.006 * k));
            try addAttachedFatPad(
                scene,
                surface,
                trace,
                "f_thigh_lateral",
                l0,
                lmid,
                l1,
                0.025 * k * fat_k * g_l * soft,
                (0.009 + 0.005 * fem) * k * fat_k * g_l,
                Vec3.init(side, 0, 0.25),
                leg_m,
                snap_on,
                off_mm * 0.85,
                0.0,
            );

            // Posterior Upper-Arm Subcutaneous Cushion (seated on L2 Triceps Brachii!)
            const sh = anc.hum_head[si];
            const el = anc.olecranon[si];
            const arm0 = lerpV(sh, el, 0.22).add(Vec3.init(side * 0.008 * k, 0, -0.020 * k));
            const arm1 = lerpV(sh, el, 0.82).add(Vec3.init(0, 0, -0.018 * k));
            const umid = lerpV(arm0, arm1, 0.5).add(Vec3.init(side * 0.006 * k, 0, -0.014 * k * fat_k));
            try addAttachedFatPad(
                scene,
                surface,
                trace,
                "f_triceps_pad",
                arm0,
                umid,
                arm1,
                0.018 * k * fat_k * g_l * soft,
                0.0095 * k * fat_k * g_l,
                Vec3.init(side * 0.25, 0, -0.96),
                arm_m,
                snap_on,
                off_mm * 0.75,
                0.0,
            );
            _ = b_th;
            _ = b_ua;
            _ = b_fa;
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

    // =========================================================================
    // LAYER 4: SUPERFICIAL VENOUS NETWORK (Real fascial venous pathways!)
    // =========================================================================
    const vr = 0.0026 * k;
    for ([2]f32{ 1.0, -1.0 }) |side| {
        const si = ba.sideIdx(side);
        const b_hd: Bone = if (side > 0) .hand_l else .hand_r;
        const sh = anc.hum_head[si];
        const el = lerpV(anc.hum_med_epi[si], anc.hum_lat_epi[si], 0.5);
        const wr = lerpV(anc.radial_styloid[si], anc.ulnar_styloid[si], 0.5);
        const rad_st = anc.radial_styloid[si];
        const uln_st = anc.ulnar_styloid[si];
        const delto_pect = lerpV(anc.clavicle_curve[si][0], anc.acromion[si], 0.65).add(Vec3.init(0, -0.018 * k, 0.022 * k));

        // 1. Cephalic Vein
        const ceph = [_]Vec3{
            rad_st.add(Vec3.init(side * 0.004, -0.022 * k, 0.010 * k)),
            rad_st.add(Vec3.init(side * 0.005, 0.004, 0.008 * k)),
            lerpV(wr, el, 0.45).add(Vec3.init(side * 0.016 * k, 0, 0.016 * k)),
            el.add(Vec3.init(side * 0.016 * k, 0.005, 0.017 * k)),
            lerpV(el, sh, 0.55).add(Vec3.init(side * 0.018 * k, 0, 0.018 * k)),
            delto_pect.add(Vec3.init(0, 0, -0.006)),
        };
        try scene.addVessel("v_cephalic", &ceph, vr * 0.72, vr * 1.15);

        // 2. Basilic + Median Cubital Vein
        const bas = [_]Vec3{
            uln_st.add(Vec3.init(-side * 0.005, -0.018 * k, -0.006)),
            lerpV(wr, el, 0.45).add(Vec3.init(-side * 0.022 * k, 0, 0.006)),
            el.add(Vec3.init(-side * 0.022 * k, 0.004, 0.018 * k)),
            lerpV(el, sh, 0.55).add(Vec3.init(-side * 0.018 * k, 0, 0.014 * k)),
        };
        try scene.addVessel("v_basilic", &bas, vr * 0.68, vr * 1.05);

        const cubital = [_]Vec3{
            el.add(Vec3.init(side * 0.020 * k, -0.010 * k, 0.025 * k)),
            el.add(Vec3.init(0, 0.002, 0.026 * k)),
            el.add(Vec3.init(-side * 0.020 * k, 0.012 * k, 0.020 * k)),
        };
        try scene.addVessel("v_median_cubital", &cubital, vr * 0.85, vr * 0.90);

        // 3. Dorsal Venous Arch on back of hand
        const hand_d = atlas.pt(b_hd, j[@intFromEnum(b_hd)].add(Vec3.init(side * 0.35, -0.92, 0.15))).sub(wr).norm();
        const darch = [_]Vec3{
            rad_st.add(hand_d.mul(0.024 * k)).add(Vec3.init(side * 0.004 * k, 0, 0.010 * k)),
            wr.add(hand_d.mul(0.038 * k)).add(Vec3.init(side * 0.006 * k, 0, 0.004 * k)),
            wr.add(hand_d.mul(0.034 * k)).add(Vec3.init(side * 0.006 * k, 0, -0.008 * k)),
            uln_st.add(hand_d.mul(0.022 * k)).add(Vec3.init(side * 0.004 * k, 0, -0.008 * k)),
        };
        try scene.addVessel("v_dorsal_hand_arch", &darch, vr * 0.55, vr * 0.55);

        // 4. Great Saphenous Vein
        const med_mal = anc.med_malleolus[si];
        const lat_mal = anc.lat_malleolus[si];
        const med_kn = anc.fem_med_condyle[si];
        const hip = anc.fem_head[si];
        const kn = lerpV(anc.fem_med_condyle[si], anc.fem_lat_condyle[si], 0.5);
        const gsv = [_]Vec3{
            med_mal.add(Vec3.init(-side * 0.004 * k, -0.028 * k, 0.056 * k)),
            med_mal.add(Vec3.init(-side * 0.002 * k, -0.002 * k, 0.012 * k)),
            lerpV(med_mal, med_kn, 0.32).add(Vec3.init(-side * 0.004 * k, 0, 0.006 * k)),
            lerpV(med_mal, med_kn, 0.68).add(Vec3.init(-side * 0.006 * k, 0, 0.002 * k)),
            med_kn.add(Vec3.init(-side * 0.010 * k, -0.008, -0.004)),
            lerpV(kn, hip, 0.50).add(Vec3.init(-side * 0.036 * k, 0, 0.018 * k)),
            anc.pubic_symphysis.add(Vec3.init(side * 0.042 * k, 0.008, 0.014)),
        };
        try scene.addVessel("v_great_saphenous", &gsv, vr * 0.65, vr * 1.15);

        // 5. Small Saphenous Vein
        const ssv = [_]Vec3{
            lat_mal.add(Vec3.init(side * 0.004 * k, -0.022 * k, 0.044 * k)),
            lat_mal.add(Vec3.init(side * 0.003 * k, -0.003 * k, -0.011 * k)),
            lerpV(lat_mal, kn, 0.36).add(Vec3.init(side * 0.004 * k, 0, -0.036 * k)),
            lerpV(lat_mal, kn, 0.70).add(Vec3.init(0, 0, -0.048 * k)),
            kn.add(Vec3.init(0, -0.015, -0.034 * k)),
        };
        try scene.addVessel("v_small_saphenous", &ssv, vr * 0.60, vr * 0.85);

        // 6. External Jugular & Superficial Temporal Vein
        const ejv = [_]Vec3{
            anc.gonial_angle[si].add(Vec3.init(-side * 0.004, 0.004, -0.014)),
            lerpV(anc.gonial_angle[si], anc.clavicle_curve[si][0], 0.5).add(Vec3.init(side * 0.011 * k, 0, 0.004 * k)),
            lerpV(anc.clavicle_curve[si][0], anc.acromion[si], 0.45).add(Vec3.init(0, 0.002, 0.006 * k)),
        };
        try scene.addVessel("v_external_jugular", &ejv, vr * 0.85, vr * 1.05);

        const stv = [_]Vec3{
            anc.zygomatic_arch[si][0].add(Vec3.init(side * 0.004, 0.004, -0.018)),
            atlas.pt(.head, Vec3.init(side * sp.head_w * 0.45, sp.yEye() + 0.036, 0.002)),
            atlas.pt(.head, Vec3.init(side * sp.head_w * 0.36, sp.yEye() + 0.068, 0.020)),
        };
        try scene.addVessel("v_superficial_temporal", &stv, vr * 0.58, vr * 0.45);
    }
}
