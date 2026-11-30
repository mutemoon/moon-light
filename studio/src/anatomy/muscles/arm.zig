//! L2 Myology Module 4: Shoulder, Arm & Hand Musculature (`muscle_arm.zig`).
//! Calibrated against `ref_03_773282198565576727.jpg` & `ref_05` with true 3-pass BVH layer draping:
//!   Pass 1 (Deep): Brachialis (+ lateral wedge), Coracobrachialis, Triceps Medial, FDS.
//!   Pass 2 (Superficial — draped over Pass 1 BVH):
//!      - 3-Part Multipennate Deltoid Cap tapering tightly between biceps, brachialis & triceps
//!      - Compartment-flattened twin Biceps Long/Short + high-peaked Triceps Long/Lateral + Anconeus
//!      - Interlocking packed Forearm Compartments (helically twisted Brachioradialis, ECRL, ECRB,
//!        Pronator Teres, FCR, Palmaris Longus, FCU, Extensor Digitorum + 3 dorsal slips, EDM, ECU, APL/EPB)
//!        with rich proximal bellies & slender bone-hugging wrist tendons + intrinsic hand muscles.
//!   Pass 3 (Coplanar Aponeuroses & Retinacula — draped flush over Pass 2 BVH!):
//!      - Triceps Horseshoe Aponeurosis & Bicipital Aponeurosis draped directly onto real muscle geometry
//!        (zero floating gap on atrophy, zero red breakthrough on hypertrophy!)
//!      - Wrist Flexor/Extensor Retinacula & Palmar Aponeurosis.
const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../../core/spec.zig");
const ba = @import("../anchors.zig");
const ms = @import("sculpt.zig");

const Vec3 = math.Vec3;
const Bone = spec.Bone;

const ArmFrame = struct {
    side: f32,
    si: usize,
    arm_part: spec.AnatPart,
    hand_part: spec.AnatPart,
    arm_mask: u16,
    hand_mask: u16,
    sh_wrap_mask: u16,
    wr_wrap_mask: u16,
    elbow_mid: Vec3,
    wrist_mid: Vec3,
    ua_down: Vec3,
    ua_up: Vec3,
    ua_lat: Vec3,
    ua_med: Vec3,
    ua_ant: Vec3,
    ua_post: Vec3,
    fa_down: Vec3,
    hand_dors: Vec3,
    hand_palm: Vec3,
    hand_rad: Vec3,
    hand_uln: Vec3,
    fa_mid_flex: Vec3,
    fa_mid_ext: Vec3,
    fa_mid_rad: Vec3,
    vol_biceps: f32,
    vol_triceps: f32,
};

pub fn build(mb: *ms.MuscleBuilder) !void {
    const atlas = mb.atlas;
    const sp = atlas.sp;
    const anc = mb.anchors;
    const k = sp.height / 1.629;
    const torso_mask: u16 = spec.partBit(.torso);

    const bio_deltoid: ms.MuscleBioProfile = .{
        .pcsa_gain = 1.25,
        .tendon_mass_gain = 0.05,
        .sex_gain = 0.18,
        .concave_factor = 0.22,
        .anime_soften = 0.16,
    };
    const bio_upper_arm: ms.MuscleBioProfile = .{
        .pcsa_gain = 1.25,
        .tendon_mass_gain = 0.04,
        .sex_gain = 0.18,
        .concave_factor = 0.16,
        .anime_soften = 0.14,
    };
    const bio_triceps_long: ms.MuscleBioProfile = .{
        .pcsa_gain = 1.25,
        .tendon_mass_gain = 0.04,
        .sex_gain = 0.18,
        .concave_factor = 0.18,
        .ptosis_gain = 0.65,
        .anime_soften = 0.14,
    };
    const bio_forearm: ms.MuscleBioProfile = .{
        .pcsa_gain = 0.88,
        .tendon_mass_gain = 0.04,
        .sex_gain = 0.15,
        .concave_factor = 0.12,
        .anime_soften = 0.18,
    };
    const bio_hand: ms.MuscleBioProfile = .{
        .pcsa_gain = 0.45,
        .tendon_mass_gain = 0.04,
        .sex_gain = 0.10,
        .concave_factor = 0.08,
        .anime_soften = 0.26,
    };

    // Precompute pose-invariant anatomical frames for both arms
    var frames: [2]ArmFrame = undefined;
    for ([2]f32{ 1.0, -1.0 }, 0..) |side, fi| {
        const si = ba.sideIdx(side);
        const arm_part = ba.armPart(side);
        const hand_part = ba.handPart(side);
        const arm_mask = ba.armMask(side);
        const hand_mask = ba.handMask(side);
        const b_ua: Bone = if (side > 0) .upper_arm_l else .upper_arm_r;
        const b_fa: Bone = if (side > 0) .forearm_l else .forearm_r;
        const b_hd: Bone = if (side > 0) .hand_l else .hand_r;

        const elbow_mid = ms.lerpV(anc.hum_med_epi[si], anc.hum_lat_epi[si], 0.5);
        const wrist_mid = ms.lerpV(anc.radial_styloid[si], anc.ulnar_styloid[si], 0.5);

        const ua_down = ms.safeNorm(elbow_mid.sub(anc.hum_head[si]), Vec3.init(0, -1, 0));
        const ua_up = ua_down.mul(-1.0);
        const lat_raw = anc.hum_lat_epi[si].sub(anc.hum_med_epi[si]);
        const ua_lat = ms.safeNorm(lat_raw.sub(ua_down.mul(lat_raw.dot(ua_down))), Vec3.init(side, 0, 0));
        const ua_med = ua_lat.mul(-1.0);
        const ua_ant = ms.safeNorm(ua_down.cross(ua_lat).mul(side), Vec3.init(0, 0, 1));
        const ua_post = ua_ant.mul(-1.0);

        const fa_down = ms.safeNorm(wrist_mid.sub(elbow_mid), ua_down);
        const dors_raw = anc.carpal_dorsal[si].sub(anc.carpal_volar[si]);
        const hand_dors = ms.safeNorm(dors_raw.sub(fa_down.mul(dors_raw.dot(fa_down))), Vec3.init(side, 0, 0));
        const hand_palm = hand_dors.mul(-1.0);
        const rad_raw = anc.radial_styloid[si].sub(anc.ulnar_styloid[si]);
        const hand_rad = ms.safeNorm(rad_raw.sub(fa_down.mul(rad_raw.dot(fa_down))), Vec3.init(0, 0, 1));
        const hand_uln = hand_rad.mul(-1.0);

        const fa_mid_flex = ms.safeNorm(ua_ant.mul(0.50).add(ua_med.mul(0.50)).add(hand_palm.mul(0.45)), hand_palm);
        const fa_mid_ext = ms.safeNorm(ua_post.mul(0.45).add(ua_lat.mul(0.55)).add(hand_dors.mul(0.50)), hand_dors);
        const fa_mid_rad = ms.safeNorm(ua_lat.mul(0.55).add(ua_ant.mul(0.45)).add(hand_rad.mul(0.50)), hand_rad);

        const sh_bind = atlas.bind_joints[@intFromEnum(b_ua)];
        const el_bind = atlas.bind_joints[@intFromEnum(b_fa)];
        const wr_bind = atlas.bind_joints[@intFromEnum(b_hd)];
        const rad_tub_bind = ms.lerpV(el_bind, wr_bind, 0.14);
        const rad_tub_posed_ref = atlas.pt(b_fa, rad_tub_bind);
        const sh_posed_ref = atlas.pt(b_ua, sh_bind);
        const vol_biceps = ms.computeVolRatio(sh_bind, rad_tub_bind, sh_posed_ref, rad_tub_posed_ref);

        const olec_bind = el_bind.add(Vec3.init(0, -0.012 * k, -0.016 * k));
        const olec_posed_ref = atlas.pt(b_fa, olec_bind);
        const vol_triceps = ms.computeVolRatio(sh_bind, olec_bind, sh_posed_ref, olec_posed_ref);

        frames[fi] = .{
            .side = side,
            .si = si,
            .arm_part = arm_part,
            .hand_part = hand_part,
            .arm_mask = arm_mask,
            .hand_mask = hand_mask,
            .sh_wrap_mask = torso_mask | arm_mask,
            .wr_wrap_mask = arm_mask | hand_mask,
            .elbow_mid = elbow_mid,
            .wrist_mid = wrist_mid,
            .ua_down = ua_down,
            .ua_up = ua_up,
            .ua_lat = ua_lat,
            .ua_med = ua_med,
            .ua_ant = ua_ant,
            .ua_post = ua_post,
            .fa_down = fa_down,
            .hand_dors = hand_dors,
            .hand_palm = hand_palm,
            .hand_rad = hand_rad,
            .hand_uln = hand_uln,
            .fa_mid_flex = fa_mid_flex,
            .fa_mid_ext = fa_mid_ext,
            .fa_mid_rad = fa_mid_rad,
            .vol_biceps = vol_biceps,
            .vol_triceps = vol_triceps,
        };
    }

    // =========================================================================
    // PASS 1 (DEEP LAYER): BRACHIALIS, CORACOBRACHIALIS, TRICEPS MEDIAL, FDS
    // =========================================================================
    for (frames) |f| {
        const si = f.si;
        const h1 = anc.hum_shaft[si][1];
        const h2 = anc.hum_shaft[si][2];
        const h3 = anc.hum_shaft[si][3];
        const h4 = anc.hum_shaft[si][4];
        const rs = anc.radius_shaft[si];
        const us = anc.ulna_shaft[si];
        const cv = anc.carpal_volar[si];

        // 1A. Brachialis (Main Anterior Deep Cushion)
        {
            const brach_orig = ms.lerpV(h1, h2, 0.38).add(f.ua_ant.mul(0.006 * k)).add(f.ua_lat.mul(0.002 * k));
            const brach_wp = [_]Vec3{
                h2.add(f.ua_ant.mul(0.0130 * k)).add(f.ua_lat.mul(0.0020 * k)),
                h3.add(f.ua_ant.mul(0.0155 * k)).add(f.ua_lat.mul(0.0015 * k)),
                h4.add(f.ua_ant.mul(0.0150 * k)).add(f.ua_lat.mul(0.0005 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "brachialis",
                .origin = brach_orig,
                .insert = anc.ulna_coronoid[si],
                .waypoints = &brach_wp,
                .outward_hint = f.ua_ant,
                .origin_part = f.arm_mask,
                .insert_part = f.arm_mask,
                .wrap_part = f.arm_mask,
                .part0 = f.arm_part,
                .bone_clearance_mm = 1.6,
                .tendon_r0 = 0.0084,
                .tendon_r1 = 0.0060,
                .tendon_flat0 = 0.46,
                .tendon_flat1 = 0.48,
                .belly_w = 0.0250,
                .belly_h_out = 0.0130,
                .belly_h_in = 0.0080,
                .t_mtj0 = 0.05,
                .t_mtj1 = 0.88,
                .mtj_feather = 0.07,
                .mtj_v_skew = 0.03,
                .peak_t = 0.54,
                .pennation = .fusiform,
                .n_stations = 22,
                .n_radial = 16,
                .color_tone = 0.30,
                .epimysium = 0.14,
                .bio = bio_upper_arm,
                .vol_ratio = f.vol_biceps,
            });
        }

        // 1B. Brachialis Lateral Head (sculpts iconic 3-tier Biceps-Brachialis-Triceps lateral profile, `ref_03`!)
        {
            const brl_orig = anc.deltoid_tub[si].add(f.ua_up.mul(0.012 * k)).add(f.ua_lat.mul(0.002 * k));
            const brl_wp = [_]Vec3{
                h2.add(f.ua_lat.mul(0.0142 * k)).add(f.ua_ant.mul(0.0032 * k)),
                h3.add(f.ua_lat.mul(0.0154 * k)).add(f.ua_ant.mul(0.0052 * k)),
                h4.add(f.ua_lat.mul(0.0110 * k)).add(f.ua_ant.mul(0.0110 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "brachialis_lateral",
                .origin = brl_orig,
                .insert = anc.ulna_coronoid[si].add(f.ua_lat.mul(0.004 * k)),
                .waypoints = &brl_wp,
                .outward_hint = ms.safeNorm(f.ua_lat.mul(0.86).add(f.ua_ant.mul(0.50)), f.ua_lat),
                .origin_part = f.arm_mask,
                .insert_part = f.arm_mask,
                .wrap_part = f.arm_mask,
                .part0 = f.arm_part,
                .bone_clearance_mm = 1.5,
                .tendon_r0 = 0.0070,
                .tendon_r1 = 0.0048,
                .tendon_flat0 = 0.52,
                .tendon_flat1 = 0.50,
                .belly_w = 0.0168,
                .belly_h_out = 0.0120,
                .belly_h_in = 0.0076,
                .t_mtj0 = 0.03,
                .t_mtj1 = 0.87,
                .mtj_feather = 0.06,
                .peak_t = 0.45,
                .pennation = .fusiform,
                .flatten_left = 0.16,
                .flatten_right = 0.16,
                .n_stations = 20,
                .n_radial = 14,
                .color_tone = 0.36,
                .epimysium = 0.14,
                .bio = bio_upper_arm,
                .vol_ratio = f.vol_biceps,
            });
        }

        // 1C. Coracobrachialis
        {
            const cor_wp = [_]Vec3{
                ms.lerpV(anc.coracoid[si], h1, 0.50).add(f.ua_med.mul(0.013 * k)).add(f.ua_ant.mul(0.003 * k)),
                ms.lerpV(h1, h2, 0.45).add(f.ua_med.mul(0.015 * k)).add(f.ua_ant.mul(0.001 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "coracobrachialis",
                .origin = anc.coracoid[si],
                .insert = h2.add(f.ua_med.mul(0.008 * k)),
                .waypoints = &cor_wp,
                .outward_hint = ms.safeNorm(f.ua_med.mul(0.78).add(f.ua_ant.mul(0.62)), f.ua_med),
                .origin_part = torso_mask,
                .insert_part = f.arm_mask,
                .wrap_part = f.sh_wrap_mask,
                .part0 = f.arm_part,
                .bone_clearance_mm = 1.6,
                .tendon_r0 = 0.0044,
                .tendon_r1 = 0.0042,
                .tendon_flat0 = 0.65,
                .tendon_flat1 = 0.55,
                .belly_w = 0.0122,
                .belly_h_out = 0.0108,
                .belly_h_in = 0.0074,
                .t_mtj0 = 0.12,
                .t_mtj1 = 0.84,
                .peak_t = 0.46,
                .n_stations = 18,
                .n_radial = 12,
                .color_tone = 0.28,
                .epimysium = 0.14,
                .bio = bio_upper_arm,
            });
        }

        // 1D. Triceps Medial Head (broad deep cushion directly supporting the draped Horseshoe Aponeurosis!)
        {
            const tri_med_orig = ms.lerpV(h1, h2, 0.50).add(f.ua_post.mul(0.007 * k));
            const tri_med_wp = [_]Vec3{
                h2.add(f.ua_post.mul(0.0110 * k)),
                h3.add(f.ua_post.mul(0.0114 * k)),
                h4.add(f.ua_post.mul(0.0106 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "triceps_medial",
                .origin = tri_med_orig,
                .insert = anc.olecranon[si],
                .waypoints = &tri_med_wp,
                .outward_hint = f.ua_post,
                .origin_part = f.arm_mask,
                .insert_part = f.arm_mask,
                .wrap_part = f.arm_mask,
                .part0 = f.arm_part,
                .bone_clearance_mm = 1.5,
                .tendon_r0 = 0.0084,
                .tendon_r1 = 0.0078,
                .tendon_flat0 = 0.45,
                .tendon_flat1 = 0.40,
                .belly_w = 0.0276,
                .belly_h_out = 0.0100,
                .belly_h_in = 0.0072,
                .t_mtj0 = 0.06,
                .t_mtj1 = 0.90,
                .mtj_feather = 0.08,
                .peak_t = 0.62,
                .n_stations = 20,
                .n_radial = 14,
                .color_tone = 0.30,
                .epimysium = 0.16,
                .bio = bio_upper_arm,
                .vol_ratio = f.vol_triceps,
            });
        }

        // 1E. Flexor Digitorum Superficialis (FDS — deep medial forearm cushion)
        {
            const fds_wp = [_]Vec3{
                ms.lerpV(us[1], rs[1], 0.45).add(f.hand_palm.mul(0.0128 * k)),
                ms.lerpV(us[2], rs[2], 0.45).add(f.hand_palm.mul(0.0108 * k)),
                ms.lerpV(us[3], rs[3], 0.48).add(f.hand_palm.mul(0.0062 * k)),
                cv.add(f.hand_palm.mul(0.0014 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "fds",
                .origin = anc.hum_med_epi[si].add(f.ua_down.mul(0.004 * k)),
                .insert = ms.lerpV(cv, anc.mc_volar_mid[si][2], 0.45),
                .waypoints = &fds_wp,
                .outward_hint = f.hand_palm,
                .origin_part = f.arm_mask,
                .insert_part = f.hand_mask,
                .wrap_part = f.wr_wrap_mask,
                .part0 = f.arm_part,
                .part1 = f.hand_part,
                .bone_clearance_mm = 1.4,
                .tendon_r0 = 0.0054,
                .tendon_r1 = 0.0023,
                .tendon_flat0 = 0.55,
                .tendon_flat1 = 0.45,
                .belly_w = 0.0172,
                .belly_h_out = 0.0114,
                .belly_h_in = 0.0076,
                .t_mtj0 = 0.09,
                .t_mtj1 = 0.66,
                .peak_t = 0.36,
                .n_stations = 22,
                .n_radial = 14,
                .color_tone = 0.28,
                .epimysium = 0.14,
                .bio = bio_forearm,
            });
        }
    }

    // Snapshot deep arm musculature into fast BVH (~1ms)!
    var arm_deep = try mb.captureLayerSurface();
    defer arm_deep.deinit();

    // =========================================================================
    // PASS 2 (SUPERFICIAL LAYER — DRAPED OVER `arm_deep`):
    //   Multipennate Deltoid Cap, Twin Biceps, High-Peaked Triceps, Compact Packed Forearm, Hand!
    // =========================================================================
    for (frames) |f| {
        const side = f.side;
        const si = f.si;
        const h0 = anc.hum_shaft[si][0];
        const h1 = anc.hum_shaft[si][1];
        const h2 = anc.hum_shaft[si][2];
        const h3 = anc.hum_shaft[si][3];
        const h4 = anc.hum_shaft[si][4];
        const rs = anc.radius_shaft[si];
        const us = anc.ulna_shaft[si];
        const cv = anc.carpal_volar[si];
        const cd = anc.carpal_dorsal[si];
        const r_sty = anc.radial_styloid[si];
        const u_sty = anc.ulnar_styloid[si];

        // 2. DELTOID — 3-PART SEAMLESS MULTIPENNATE SHOULDER CAP (`ref_03`!)
        {
            const dt = anc.deltoid_tub[si];
            const gt = anc.hum_greater_tub[si];
            const acro = anc.acromion[si];
            const clav_ac = anc.clavicle_curve[si][6];

            const dt_ant_hi = dt.add(f.ua_ant.mul(0.0105 * k)).add(f.ua_up.mul(0.008 * k));
            const dt_ant = dt.add(f.ua_ant.mul(0.0055 * k)).add(f.ua_up.mul(0.002 * k));
            const dt_tip = dt.add(f.ua_down.mul(0.010 * k)).add(f.ua_lat.mul(0.002 * k));
            const dt_post = dt.add(f.ua_post.mul(0.0060 * k)).add(f.ua_up.mul(0.002 * k));
            const dt_post_hi = dt.add(f.ua_post.mul(0.0105 * k)).add(f.ua_up.mul(0.008 * k));

            const d_ant_orig = [_]Vec3{
                ms.lerpV(anc.clavicle_curve[si][3], anc.clavicle_curve[si][4], 0.45).add(f.ua_ant.mul(0.002 * k)),
                anc.clavicle_curve[si][4].add(f.ua_ant.mul(0.003 * k)),
                anc.clavicle_curve[si][5].add(f.ua_ant.mul(0.003 * k)),
                clav_ac.add(f.ua_ant.mul(0.003 * k)),
                acro.add(f.ua_lat.mul(0.003 * k)).add(f.ua_ant.mul(0.002 * k)),
            };
            const d_ant_ins = [_]Vec3{ dt_ant_hi, dt_ant, dt_tip };
            const d_ant_mid = [_]Vec3{
                ms.lerpV(d_ant_orig[0], dt_ant_hi, 0.48).add(f.ua_ant.mul(0.020 * k)).add(f.ua_lat.mul(0.006 * k)),
                ms.lerpV(d_ant_orig[1], dt_ant_hi, 0.48).add(f.ua_ant.mul(0.021 * k)).add(f.ua_lat.mul(0.012 * k)),
                ms.lerpV(d_ant_orig[2], dt_ant, 0.48).add(f.ua_ant.mul(0.020 * k)).add(f.ua_lat.mul(0.017 * k)),
                ms.lerpV(d_ant_orig[3], dt_ant, 0.48).add(f.ua_ant.mul(0.016 * k)).add(f.ua_lat.mul(0.021 * k)),
                ms.lerpV(d_ant_orig[4], dt_tip, 0.48).add(f.ua_ant.mul(0.010 * k)).add(f.ua_lat.mul(0.022 * k)),
            };
            try mb.addMuscleSheet(.{
                .name = "deltoid_anterior",
                .origin_curve = &d_ant_orig,
                .insert_curve = &d_ant_ins,
                .mid_curve = &d_ant_mid,
                .outward_hint = ms.safeNorm(f.ua_ant.mul(0.72).add(f.ua_lat.mul(0.66)).add(f.ua_up.mul(0.22)), f.ua_ant),
                .origin_part = torso_mask,
                .insert_part = f.arm_mask,
                .wrap_part = f.sh_wrap_mask,
                .part0 = .torso,
                .part1 = f.arm_part,
                .bone_clearance_mm = 2.0,
                .thickness_out = 0.0154,
                .thickness_in = 0.0068,
                .edge_thick = 0.0020,
                .t_mtj0 = 0.035,
                .t_mtj1 = 0.93,
                .mtj_feather = 0.06,
                .peak_v = 0.45,
                .fascicle_grooves = 3,
                .nu = 14,
                .nv = 18,
                .color_tone = 0.56,
                .epimysium = 0.14,
                .shader_pennation = 1.0,
                .bio = bio_deltoid,
            });

            const acro_ant = ms.lerpV(anc.clavicle_curve[si][5], clav_ac, 0.65).add(f.ua_lat.mul(0.003 * k));
            const acro_mid = ms.lerpV(acro, anc.scapula_spine[si][3], 0.50).add(f.ua_lat.mul(0.005 * k));
            const acro_post = ms.lerpV(anc.scapula_spine[si][3], anc.scapula_spine[si][2], 0.30).add(f.ua_lat.mul(0.003 * k));
            const d_lat_orig = [_]Vec3{
                acro_ant,
                clav_ac.add(f.ua_lat.mul(0.004 * k)),
                acro.add(f.ua_lat.mul(0.005 * k)),
                acro_mid,
                anc.scapula_spine[si][3].add(f.ua_lat.mul(0.004 * k)),
                acro_post,
            };
            const d_lat_ins = [_]Vec3{ dt_ant, dt_tip, dt_post };
            const d_lat_mid = [_]Vec3{
                gt.add(f.ua_lat.mul(0.018 * k)).add(f.ua_ant.mul(0.020 * k)).add(f.ua_down.mul(0.032 * k)),
                gt.add(f.ua_lat.mul(0.024 * k)).add(f.ua_ant.mul(0.013 * k)).add(f.ua_down.mul(0.036 * k)),
                gt.add(f.ua_lat.mul(0.026 * k)).add(f.ua_ant.mul(0.004 * k)).add(f.ua_down.mul(0.038 * k)),
                gt.add(f.ua_lat.mul(0.026 * k)).add(f.ua_post.mul(0.005 * k)).add(f.ua_down.mul(0.038 * k)),
                gt.add(f.ua_lat.mul(0.023 * k)).add(f.ua_post.mul(0.014 * k)).add(f.ua_down.mul(0.036 * k)),
                gt.add(f.ua_lat.mul(0.018 * k)).add(f.ua_post.mul(0.021 * k)).add(f.ua_down.mul(0.032 * k)),
            };
            try mb.addMuscleSheet(.{
                .name = "deltoid_lateral",
                .origin_curve = &d_lat_orig,
                .insert_curve = &d_lat_ins,
                .mid_curve = &d_lat_mid,
                .outward_hint = ms.safeNorm(f.ua_lat.mul(0.95).add(f.ua_up.mul(0.24)), f.ua_lat),
                .origin_part = torso_mask,
                .insert_part = f.arm_mask,
                .wrap_part = f.sh_wrap_mask,
                .part0 = .torso,
                .part1 = f.arm_part,
                .bone_clearance_mm = 2.2,
                .thickness_out = 0.0182,
                .thickness_in = 0.0072,
                .edge_thick = 0.0022,
                .t_mtj0 = 0.04,
                .t_mtj1 = 0.93,
                .mtj_feather = 0.06,
                .mtj1_center_boost = 0.015,
                .peak_v = 0.43,
                .fascicle_grooves = 4,
                .nu = 16,
                .nv = 18,
                .color_tone = 0.62,
                .epimysium = 0.15,
                .shader_pennation = 1.0, // multipennate interlocking septa (`ref_03`)!
                .bio = bio_deltoid,
            });

            const d_post_orig = [_]Vec3{
                ms.lerpV(acro, anc.scapula_spine[si][3], 0.55).add(f.ua_post.mul(0.002 * k)),
                anc.scapula_spine[si][3].add(f.ua_down.mul(0.002 * k)),
                anc.scapula_spine[si][2].add(f.ua_down.mul(0.003 * k)),
                anc.scapula_spine[si][1].add(f.ua_down.mul(0.004 * k)),
                ms.lerpV(anc.scapula_spine[si][0], anc.scapula_spine[si][1], 0.35).add(f.ua_down.mul(0.004 * k)),
            };
            const d_post_ins = [_]Vec3{ dt_tip, dt_post, dt_post_hi };
            const d_post_mid = [_]Vec3{
                ms.lerpV(d_post_orig[0], dt_tip, 0.48).add(f.ua_post.mul(0.011 * k)).add(f.ua_lat.mul(0.022 * k)),
                ms.lerpV(d_post_orig[1], dt_post, 0.48).add(f.ua_post.mul(0.017 * k)).add(f.ua_lat.mul(0.020 * k)),
                ms.lerpV(d_post_orig[2], dt_post, 0.48).add(f.ua_post.mul(0.021 * k)).add(f.ua_lat.mul(0.016 * k)),
                ms.lerpV(d_post_orig[3], dt_post_hi, 0.48).add(f.ua_post.mul(0.021 * k)).add(f.ua_lat.mul(0.010 * k)),
                ms.lerpV(d_post_orig[4], dt_post_hi, 0.48).add(f.ua_post.mul(0.018 * k)).add(f.ua_lat.mul(0.005 * k)),
            };
            try mb.addMuscleSheet(.{
                .name = "deltoid_posterior",
                .origin_curve = &d_post_orig,
                .insert_curve = &d_post_ins,
                .mid_curve = &d_post_mid,
                .outward_hint = ms.safeNorm(f.ua_post.mul(0.72).add(f.ua_lat.mul(0.66)).add(f.ua_up.mul(0.18)), f.ua_post),
                .origin_part = torso_mask,
                .insert_part = f.arm_mask,
                .wrap_part = f.sh_wrap_mask,
                .part0 = .torso,
                .part1 = f.arm_part,
                .bone_clearance_mm = 2.0,
                .thickness_out = 0.0154,
                .thickness_in = 0.0068,
                .edge_thick = 0.0020,
                .t_mtj0 = 0.04,
                .t_mtj1 = 0.93,
                .mtj_feather = 0.06,
                .peak_v = 0.46,
                .fascicle_grooves = 3,
                .nu = 14,
                .nv = 18,
                .color_tone = 0.52,
                .epimysium = 0.14,
                .shader_pennation = 1.0,
                .bio = bio_deltoid,
            });
        }

        // 3. BICEPS BRACHII (Compartment-Flattened Twin Heads draped over Brachialis!)
        {
            const flat_seam: f32 = 0.28;
            const bi_long_wp = [_]Vec3{
                anc.bicipital_groove[si].add(f.ua_ant.mul(0.004 * k)),
                h1.add(f.ua_ant.mul(0.022 * k)).add(f.ua_lat.mul(0.0090 * k)),
                h2.add(f.ua_ant.mul(0.025 * k)).add(f.ua_lat.mul(0.0092 * k)),
                h3.add(f.ua_ant.mul(0.023 * k)).add(f.ua_lat.mul(0.0055 * k)),
                f.elbow_mid.add(f.ua_ant.mul(0.0165 * k)).add(f.ua_lat.mul(0.0015 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "biceps_long",
                .origin = anc.glenoid_sup[si],
                .insert = anc.radial_tub[si],
                .waypoints = &bi_long_wp,
                .outward_hint = ms.safeNorm(f.ua_ant.mul(0.90).add(f.ua_lat.mul(0.40)), f.ua_ant),
                .origin_part = torso_mask,
                .insert_part = f.arm_mask,
                .wrap_part = f.sh_wrap_mask,
                .part0 = f.arm_part,
                .bone_clearance_mm = 2.0,
                .tendon_r0 = 0.0034,
                .tendon_r1 = 0.0042,
                .tendon_flat0 = 0.78,
                .tendon_flat1 = 0.56,
                .belly_w = 0.0166,
                .belly_h_out = 0.0176,
                .belly_h_in = 0.0102,
                .t_mtj0 = 0.21,
                .t_mtj1 = 0.82,
                .mtj_feather = 0.11,
                .mtj_v_skew = 0.05,
                .peak_t = 0.52,
                .pennation = .fusiform,
                .flatten_left = if (side < 0.0) flat_seam else 0.0,
                .flatten_right = if (side > 0.0) flat_seam else 0.0,
                .n_stations = 24,
                .n_radial = 16,
                .color_tone = 0.64,
                .epimysium = 0.12,
                .drape_surface = &arm_deep,
                .drape_clearance_mm = 0.9,
                .bio = bio_upper_arm,
                .vol_ratio = f.vol_biceps,
                .record_tendon = .biceps_distal,
            });

            const bi_short_wp = [_]Vec3{
                ms.lerpV(anc.coracoid[si], h1, 0.52).add(f.ua_ant.mul(0.0155 * k)).add(f.ua_med.mul(0.0115 * k)),
                h2.add(f.ua_ant.mul(0.0245 * k)).add(f.ua_med.mul(0.0085 * k)),
                h3.add(f.ua_ant.mul(0.0225 * k)).add(f.ua_med.mul(0.0052 * k)),
                f.elbow_mid.add(f.ua_ant.mul(0.0160 * k)).add(f.ua_med.mul(0.0012 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "biceps_short",
                .origin = anc.coracoid[si],
                .insert = anc.radial_tub[si],
                .waypoints = &bi_short_wp,
                .outward_hint = ms.safeNorm(f.ua_ant.mul(0.90).add(f.ua_med.mul(0.38)), f.ua_ant),
                .origin_part = torso_mask,
                .insert_part = f.arm_mask,
                .wrap_part = f.sh_wrap_mask,
                .part0 = f.arm_part,
                .bone_clearance_mm = 2.0,
                .tendon_r0 = 0.0040,
                .tendon_r1 = 0.0040,
                .tendon_flat0 = 0.68,
                .tendon_flat1 = 0.56,
                .belly_w = 0.0162,
                .belly_h_out = 0.0170,
                .belly_h_in = 0.0100,
                .t_mtj0 = 0.14,
                .t_mtj1 = 0.82,
                .mtj_feather = 0.11,
                .mtj_v_skew = 0.04,
                .peak_t = 0.50,
                .pennation = .fusiform,
                .flatten_left = if (side > 0.0) flat_seam else 0.0,
                .flatten_right = if (side < 0.0) flat_seam else 0.0,
                .n_stations = 24,
                .n_radial = 16,
                .color_tone = 0.58,
                .epimysium = 0.12,
                .drape_surface = &arm_deep,
                .drape_clearance_mm = 0.9,
                .bio = bio_upper_arm,
                .vol_ratio = f.vol_biceps,
            });
        }

        // 4. SUPERFICIAL TRICEPS HEADS & ANCONEUS (`ref_03` & `ref_05`!)
        {
            const tri_long_wp = [_]Vec3{
                h1.add(f.ua_post.mul(0.0195 * k)).add(f.ua_med.mul(0.0115 * k)),
                h2.add(f.ua_post.mul(0.0215 * k)).add(f.ua_med.mul(0.0105 * k)),
                h3.add(f.ua_post.mul(0.0125 * k)).add(f.ua_med.mul(0.0068 * k)),
                h4.add(f.ua_post.mul(0.0085 * k)).add(f.ua_med.mul(0.0022 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "triceps_long",
                .origin = anc.glenoid_inf[si],
                .insert = anc.olecranon[si],
                .waypoints = &tri_long_wp,
                .outward_hint = ms.safeNorm(f.ua_post.mul(0.86).add(f.ua_med.mul(0.50)), f.ua_post),
                .origin_part = torso_mask,
                .insert_part = f.arm_mask,
                .wrap_part = f.sh_wrap_mask,
                .part0 = f.arm_part,
                .bone_clearance_mm = 1.8,
                .tendon_r0 = 0.0054,
                .tendon_r1 = 0.0064,
                .tendon_flat0 = 0.60,
                .tendon_flat1 = 0.38,
                .belly_w = 0.0184,
                .belly_h_out = 0.0184,
                .belly_h_in = 0.0108,
                .t_mtj0 = 0.12,
                .t_mtj1 = 0.60,
                .mtj_feather = 0.13,
                .mtj_v_skew = 0.08,
                .peak_t = 0.44,
                .pennation = .fusiform,
                .n_stations = 24,
                .n_radial = 16,
                .color_tone = 0.46,
                .epimysium = 0.16,
                .drape_surface = &arm_deep,
                .drape_clearance_mm = 0.85,
                .bio = bio_triceps_long,
                .vol_ratio = f.vol_triceps,
            });

            const tri_lat_wp = [_]Vec3{
                h1.add(f.ua_post.mul(0.0185 * k)).add(f.ua_lat.mul(0.0165 * k)),
                h2.add(f.ua_post.mul(0.0208 * k)).add(f.ua_lat.mul(0.0132 * k)),
                h3.add(f.ua_post.mul(0.0120 * k)).add(f.ua_lat.mul(0.0068 * k)),
                h4.add(f.ua_post.mul(0.0085 * k)).add(f.ua_lat.mul(0.0020 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "triceps_lateral",
                .origin = h0.add(f.ua_post.mul(0.008 * k)).add(f.ua_lat.mul(0.006 * k)),
                .insert = anc.olecranon[si],
                .waypoints = &tri_lat_wp,
                .outward_hint = ms.safeNorm(f.ua_post.mul(0.75).add(f.ua_lat.mul(0.66)), f.ua_post),
                .origin_part = f.arm_mask,
                .insert_part = f.arm_mask,
                .wrap_part = f.arm_mask,
                .part0 = f.arm_part,
                .bone_clearance_mm = 1.8,
                .tendon_r0 = 0.0056,
                .tendon_r1 = 0.0062,
                .tendon_flat0 = 0.56,
                .tendon_flat1 = 0.38,
                .belly_w = 0.0188,
                .belly_h_out = 0.0182,
                .belly_h_in = 0.0104,
                .t_mtj0 = 0.09,
                .t_mtj1 = 0.56,
                .mtj_feather = 0.13,
                .mtj_v_skew = 0.09,
                .peak_t = 0.35,
                .pennation = .unipennate,
                .n_stations = 24,
                .n_radial = 16,
                .color_tone = 0.56,
                .epimysium = 0.16,
                .drape_surface = &arm_deep,
                .drape_clearance_mm = 0.85,
                .bio = bio_upper_arm,
                .vol_ratio = f.vol_triceps,
            });

            const anc_wp = [_]Vec3{
                ms.lerpV(anc.hum_lat_epi[si], anc.ulna_shaft[si][0], 0.48).add(f.ua_post.mul(0.0105 * k)).add(f.ua_lat.mul(0.0070 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "anconeus",
                .origin = anc.hum_lat_epi[si].add(f.ua_post.mul(0.004 * k)),
                .insert = anc.ulna_shaft[si][0].add(f.ua_down.mul(0.028 * k)),
                .waypoints = &anc_wp,
                .outward_hint = ms.safeNorm(f.ua_post.mul(0.80).add(f.ua_lat.mul(0.60)), f.ua_post),
                .origin_part = f.arm_mask,
                .insert_part = f.arm_mask,
                .wrap_part = f.arm_mask,
                .part0 = f.arm_part,
                .bone_clearance_mm = 1.4,
                .tendon_r0 = 0.0044,
                .tendon_r1 = 0.0048,
                .tendon_flat0 = 0.52,
                .tendon_flat1 = 0.44,
                .belly_w = 0.0126,
                .belly_h_out = 0.0086,
                .belly_h_in = 0.0054,
                .t_mtj0 = 0.10,
                .t_mtj1 = 0.88,
                .peak_t = 0.50,
                .n_stations = 14,
                .n_radial = 12,
                .color_tone = 0.50,
                .epimysium = 0.14,
                .bio = bio_forearm,
            });
        }

        // 5. PACKED SUPERFICIAL FOREARM COMPARTMENTS (`ref_03` chain-link interlock!)
        {
            // Brachioradialis (helical twist + bold elbow chain-link wedge!)
            const br_wp = [_]Vec3{
                anc.hum_lat_epi[si].add(f.ua_lat.mul(0.0090 * k)).add(f.ua_ant.mul(0.0185 * k)),
                rs[1].add(f.fa_mid_rad.mul(0.0156 * k)).add(f.hand_dors.mul(0.0034 * k)),
                rs[2].add(f.hand_rad.mul(0.0114 * k)).add(f.hand_dors.mul(0.0040 * k)),
                rs[3].add(f.hand_rad.mul(0.0076 * k)).add(f.hand_dors.mul(0.0024 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "brachioradialis",
                .origin = anc.hum_lat_supra[si].add(f.ua_up.mul(0.006 * k)),
                .insert = r_sty.add(f.fa_down.mul(-0.006 * k)),
                .waypoints = &br_wp,
                .outward_hint = f.fa_mid_rad,
                .origin_part = f.arm_mask,
                .insert_part = f.arm_mask,
                .wrap_part = f.arm_mask,
                .part0 = f.arm_part,
                .part1 = f.hand_part,
                .bone_clearance_mm = 1.6,
                .tendon_r0 = 0.0058,
                .tendon_r1 = 0.0023,
                .tendon_flat0 = 0.55,
                .tendon_flat1 = 0.52,
                .belly_w = 0.0168,
                .belly_h_out = 0.0154,
                .belly_h_in = 0.0082,
                .t_mtj0 = 0.06,
                .t_mtj1 = 0.58,
                .mtj_feather = 0.11,
                .mtj_v_skew = 0.05,
                .peak_t = 0.30,
                .pennation = .fusiform,
                .flatten_left = 0.24,
                .flatten_right = 0.24,
                .twist_deg = side * 28.0, // helical forearm ridge twist!
                .n_stations = 24,
                .n_radial = 16,
                .color_tone = 0.66,
                .epimysium = 0.14,
                .bio = bio_forearm,
            });

            // ECRL
            const ecrl_orig = ms.lerpV(anc.hum_lat_supra[si], anc.hum_lat_epi[si], 0.55);
            const ecrl_ins = ms.lerpV(cd, anc.mc_dorsal_mid[si][0], 0.68);
            const ecrl_wp = [_]Vec3{
                anc.hum_lat_epi[si].add(f.ua_lat.mul(0.0130 * k)).add(f.ua_ant.mul(0.004 * k)),
                rs[1].add(f.hand_dors.mul(0.0136 * k)).add(f.hand_rad.mul(0.0088 * k)),
                rs[3].add(f.hand_dors.mul(0.0075 * k)).add(f.hand_rad.mul(0.0060 * k)),
                cd.add(f.hand_dors.mul(0.0018 * k)).add(f.hand_rad.mul(0.0085 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "ecrl",
                .origin = ecrl_orig,
                .insert = ecrl_ins,
                .waypoints = &ecrl_wp,
                .outward_hint = ms.safeNorm(f.hand_dors.mul(0.75).add(f.hand_rad.mul(0.65)), f.hand_dors),
                .origin_part = f.arm_mask,
                .insert_part = f.hand_mask,
                .wrap_part = f.wr_wrap_mask,
                .part0 = f.arm_part,
                .part1 = f.hand_part,
                .bone_clearance_mm = 1.4,
                .tendon_r0 = 0.0048,
                .tendon_r1 = 0.0020,
                .tendon_flat0 = 0.58,
                .tendon_flat1 = 0.50,
                .belly_w = 0.0132,
                .belly_h_out = 0.0118,
                .belly_h_in = 0.0068,
                .t_mtj0 = 0.07,
                .t_mtj1 = 0.53,
                .mtj_v_skew = 0.05,
                .peak_t = 0.28,
                .flatten_left = 0.28,
                .flatten_right = 0.28,
                .n_stations = 22,
                .n_radial = 14,
                .color_tone = 0.56,
                .epimysium = 0.16,
                .bio = bio_forearm,
            });

            // ECRB
            const ecrb_ins = ms.lerpV(cd, anc.mc_dorsal_mid[si][1], 0.65);
            const ecrb_wp = [_]Vec3{
                rs[0].add(f.hand_dors.mul(0.0124 * k)).add(f.hand_rad.mul(0.003 * k)),
                rs[1].add(f.hand_dors.mul(0.0134 * k)).add(f.hand_rad.mul(0.004 * k)),
                rs[3].add(f.hand_dors.mul(0.0074 * k)).add(f.hand_rad.mul(0.0025 * k)),
                cd.add(f.hand_dors.mul(0.0016 * k)).add(f.hand_rad.mul(0.0035 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "ecrb",
                .origin = anc.hum_lat_epi[si],
                .insert = ecrb_ins,
                .waypoints = &ecrb_wp,
                .outward_hint = ms.safeNorm(f.hand_dors.mul(0.90).add(f.hand_rad.mul(0.42)), f.hand_dors),
                .origin_part = f.arm_mask,
                .insert_part = f.hand_mask,
                .wrap_part = f.wr_wrap_mask,
                .part0 = f.arm_part,
                .part1 = f.hand_part,
                .bone_clearance_mm = 1.4,
                .tendon_r0 = 0.0046,
                .tendon_r1 = 0.0019,
                .tendon_flat0 = 0.58,
                .tendon_flat1 = 0.48,
                .belly_w = 0.0122,
                .belly_h_out = 0.0108,
                .belly_h_in = 0.0064,
                .t_mtj0 = 0.09,
                .t_mtj1 = 0.56,
                .peak_t = 0.30,
                .flatten_left = 0.28,
                .flatten_right = 0.28,
                .n_stations = 22,
                .n_radial = 14,
                .color_tone = 0.48,
                .epimysium = 0.16,
                .bio = bio_forearm,
            });

            // Pronator Teres
            const pt_wp = [_]Vec3{
                ms.lerpV(anc.hum_med_epi[si], rs[1], 0.44).add(f.ua_ant.mul(0.0140 * k)).add(f.hand_palm.mul(0.003 * k)),
                ms.lerpV(rs[1], rs[2], 0.40).add(f.hand_rad.mul(0.0098 * k)).add(f.hand_palm.mul(0.004 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "pronator_teres",
                .origin = anc.hum_med_epi[si].add(f.ua_ant.mul(0.004 * k)).add(f.ua_up.mul(0.003 * k)),
                .insert = rs[2],
                .waypoints = &pt_wp,
                .outward_hint = ms.safeNorm(f.ua_ant.mul(0.75).add(f.hand_palm.mul(0.66)), f.ua_ant),
                .origin_part = f.arm_mask,
                .insert_part = f.arm_mask,
                .wrap_part = f.arm_mask,
                .part0 = f.arm_part,
                .bone_clearance_mm = 1.6,
                .tendon_r0 = 0.0052,
                .tendon_r1 = 0.0036,
                .tendon_flat0 = 0.56,
                .tendon_flat1 = 0.50,
                .belly_w = 0.0160,
                .belly_h_out = 0.0126,
                .belly_h_in = 0.0078,
                .t_mtj0 = 0.08,
                .t_mtj1 = 0.84,
                .peak_t = 0.42,
                .flatten_left = 0.24,
                .flatten_right = 0.24,
                .n_stations = 18,
                .n_radial = 14,
                .color_tone = 0.60,
                .epimysium = 0.14,
                .bio = bio_forearm,
            });

            // FCR (tendon-audited `.wrist_flexor`)
            const fcr_wp = [_]Vec3{
                ms.lerpV(anc.hum_med_epi[si], rs[1], 0.35).add(f.fa_mid_flex.mul(0.0140 * k)).add(f.hand_rad.mul(0.004 * k)),
                ms.lerpV(us[1], rs[1], 0.62).add(f.hand_palm.mul(0.0150 * k)).add(f.hand_rad.mul(0.0055 * k)),
                ms.lerpV(us[3], rs[3], 0.68).add(f.hand_palm.mul(0.0075 * k)).add(f.hand_rad.mul(0.0070 * k)),
                cv.add(f.hand_palm.mul(0.0018 * k)).add(f.hand_rad.mul(0.0078 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "fcr",
                .origin = anc.hum_med_epi[si],
                .insert = anc.mc_volar_mid[si][0],
                .waypoints = &fcr_wp,
                .outward_hint = ms.safeNorm(f.hand_palm.mul(0.84).add(f.hand_rad.mul(0.54)), f.hand_palm),
                .origin_part = f.arm_mask,
                .insert_part = f.hand_mask,
                .wrap_part = f.wr_wrap_mask,
                .part0 = f.arm_part,
                .part1 = f.hand_part,
                .bone_clearance_mm = 1.4,
                .tendon_r0 = 0.0044,
                .tendon_r1 = 0.0022,
                .tendon_flat0 = 0.60,
                .tendon_flat1 = 0.56,
                .belly_w = 0.0134,
                .belly_h_out = 0.0118,
                .belly_h_in = 0.0070,
                .t_mtj0 = 0.08,
                .t_mtj1 = 0.55,
                .mtj_feather = 0.10,
                .mtj_v_skew = 0.05,
                .peak_t = 0.30,
                .pennation = .fusiform,
                .flatten_left = 0.28,
                .flatten_right = 0.28,
                .n_stations = 24,
                .n_radial = 14,
                .color_tone = 0.52,
                .epimysium = 0.18,
                .bio = bio_forearm,
                .record_tendon = .wrist_flexor,
            });

            // Palmaris Longus
            const pl_ins = ms.lerpV(cv, anc.mc_volar_mid[si][1], 0.58);
            const pl_wp = [_]Vec3{
                ms.lerpV(us[1], rs[1], 0.48).add(f.hand_palm.mul(0.0170 * k)).add(f.hand_rad.mul(0.001 * k)),
                ms.lerpV(us[2], rs[2], 0.50).add(f.hand_palm.mul(0.0128 * k)),
                ms.lerpV(us[3], rs[3], 0.52).add(f.hand_palm.mul(0.0080 * k)),
                cv.add(f.hand_palm.mul(0.0032 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "palmaris_longus",
                .origin = anc.hum_med_epi[si],
                .insert = pl_ins,
                .waypoints = &pl_wp,
                .outward_hint = f.hand_palm,
                .origin_part = f.arm_mask,
                .insert_part = f.hand_mask,
                .wrap_part = f.wr_wrap_mask,
                .part0 = f.arm_part,
                .part1 = f.hand_part,
                .bone_clearance_mm = 1.5,
                .tendon_r0 = 0.0036,
                .tendon_r1 = 0.0018,
                .tendon_flat0 = 0.60,
                .tendon_flat1 = 0.50,
                .belly_w = 0.0094,
                .belly_h_out = 0.0084,
                .belly_h_in = 0.0054,
                .t_mtj0 = 0.08,
                .t_mtj1 = 0.45,
                .mtj_feather = 0.10,
                .peak_t = 0.28,
                .flatten_left = 0.22,
                .flatten_right = 0.22,
                .n_stations = 24,
                .n_radial = 12,
                .color_tone = 0.62,
                .epimysium = 0.20,
                .bio = bio_forearm,
            });

            // FCU
            const fcu_wp = [_]Vec3{
                us[1].add(f.hand_palm.mul(0.0144 * k)).add(f.hand_uln.mul(0.0086 * k)),
                us[2].add(f.hand_palm.mul(0.0122 * k)).add(f.hand_uln.mul(0.0072 * k)),
                us[3].add(f.hand_palm.mul(0.0074 * k)).add(f.hand_uln.mul(0.0042 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "fcu",
                .origin = anc.hum_med_epi[si].add(f.ua_post.mul(0.003 * k)),
                .insert = anc.pisiform[si],
                .waypoints = &fcu_wp,
                .outward_hint = ms.safeNorm(f.hand_palm.mul(0.78).add(f.hand_uln.mul(0.62)), f.hand_palm),
                .origin_part = f.arm_mask,
                .insert_part = f.hand_mask,
                .wrap_part = f.wr_wrap_mask,
                .part0 = f.arm_part,
                .part1 = f.hand_part,
                .bone_clearance_mm = 1.4,
                .tendon_r0 = 0.0052,
                .tendon_r1 = 0.0024,
                .tendon_flat0 = 0.58,
                .tendon_flat1 = 0.60,
                .belly_w = 0.0150,
                .belly_h_out = 0.0128,
                .belly_h_in = 0.0076,
                .t_mtj0 = 0.08,
                .t_mtj1 = 0.68,
                .mtj_v_skew = 0.05,
                .peak_t = 0.34,
                .flatten_left = 0.26,
                .flatten_right = 0.26,
                .n_stations = 24,
                .n_radial = 14,
                .color_tone = 0.44,
                .epimysium = 0.16,
                .bio = bio_forearm,
            });

            // Extensor Digitorum — Main + Index + Ring + EDM
            const ed_main_wp = [_]Vec3{
                ms.lerpV(rs[1], us[1], 0.45).add(f.fa_mid_ext.mul(0.0150 * k)),
                ms.lerpV(rs[2], us[2], 0.45).add(f.hand_dors.mul(0.0128 * k)),
                ms.lerpV(rs[3], us[3], 0.45).add(f.hand_dors.mul(0.0078 * k)),
                cd.add(f.hand_dors.mul(0.0018 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "extensor_digitorum_main",
                .origin = anc.hum_lat_epi[si],
                .insert = anc.mc_dorsal_mid[si][1],
                .waypoints = &ed_main_wp,
                .outward_hint = f.hand_dors,
                .origin_part = f.arm_mask,
                .insert_part = f.hand_mask,
                .wrap_part = f.wr_wrap_mask,
                .part0 = f.arm_part,
                .part1 = f.hand_part,
                .bone_clearance_mm = 1.4,
                .tendon_r0 = 0.0050,
                .tendon_r1 = 0.0020,
                .tendon_flat0 = 0.56,
                .tendon_flat1 = 0.46,
                .belly_w = 0.0152,
                .belly_h_out = 0.0126,
                .belly_h_in = 0.0072,
                .t_mtj0 = 0.08,
                .t_mtj1 = 0.59,
                .mtj_feather = 0.11,
                .mtj_v_skew = 0.05,
                .peak_t = 0.32,
                .pennation = .bipennate,
                .lobe_grooves = 2,
                .flatten_left = 0.26,
                .flatten_right = 0.26,
                .n_stations = 24,
                .n_radial = 16,
                .color_tone = 0.54,
                .epimysium = 0.16,
                .bio = bio_forearm,
            });

            const ed_idx_wp = [_]Vec3{
                ms.lerpV(rs[1], us[1], 0.34).add(f.hand_dors.mul(0.0136 * k)).add(f.hand_rad.mul(0.0042 * k)),
                ms.lerpV(rs[3], us[3], 0.35).add(f.hand_dors.mul(0.0074 * k)).add(f.hand_rad.mul(0.0040 * k)),
                cd.add(f.hand_dors.mul(0.0016 * k)).add(f.hand_rad.mul(0.0050 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "extensor_digitorum_index",
                .origin = anc.hum_lat_epi[si],
                .insert = anc.mc_dorsal_mid[si][0],
                .waypoints = &ed_idx_wp,
                .outward_hint = ms.safeNorm(f.hand_dors.mul(0.92).add(f.hand_rad.mul(0.38)), f.hand_dors),
                .origin_part = f.arm_mask,
                .insert_part = f.hand_mask,
                .wrap_part = f.wr_wrap_mask,
                .part0 = f.arm_part,
                .part1 = f.hand_part,
                .bone_clearance_mm = 1.4,
                .tendon_r0 = 0.0032,
                .tendon_r1 = 0.0017,
                .tendon_flat0 = 0.55,
                .tendon_flat1 = 0.44,
                .belly_w = 0.0072,
                .belly_h_out = 0.0064,
                .belly_h_in = 0.0044,
                .t_mtj0 = 0.11,
                .t_mtj1 = 0.52,
                .peak_t = 0.32,
                .n_stations = 20,
                .n_radial = 10,
                .color_tone = 0.58,
                .epimysium = 0.16,
                .bio = bio_forearm,
            });

            const ed_ring_wp = [_]Vec3{
                ms.lerpV(rs[1], us[1], 0.56).add(f.hand_dors.mul(0.0136 * k)).add(f.hand_uln.mul(0.0040 * k)),
                ms.lerpV(rs[3], us[3], 0.58).add(f.hand_dors.mul(0.0074 * k)).add(f.hand_uln.mul(0.0038 * k)),
                cd.add(f.hand_dors.mul(0.0016 * k)).add(f.hand_uln.mul(0.0048 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "extensor_digitorum_ring",
                .origin = anc.hum_lat_epi[si],
                .insert = anc.mc_dorsal_mid[si][2],
                .waypoints = &ed_ring_wp,
                .outward_hint = ms.safeNorm(f.hand_dors.mul(0.92).add(f.hand_uln.mul(0.38)), f.hand_dors),
                .origin_part = f.arm_mask,
                .insert_part = f.hand_mask,
                .wrap_part = f.wr_wrap_mask,
                .part0 = f.arm_part,
                .part1 = f.hand_part,
                .bone_clearance_mm = 1.4,
                .tendon_r0 = 0.0032,
                .tendon_r1 = 0.0017,
                .tendon_flat0 = 0.55,
                .tendon_flat1 = 0.44,
                .belly_w = 0.0072,
                .belly_h_out = 0.0064,
                .belly_h_in = 0.0044,
                .t_mtj0 = 0.11,
                .t_mtj1 = 0.52,
                .peak_t = 0.32,
                .n_stations = 20,
                .n_radial = 10,
                .color_tone = 0.50,
                .epimysium = 0.16,
                .bio = bio_forearm,
            });

            const edm_wp = [_]Vec3{
                ms.lerpV(rs[1], us[1], 0.68).add(f.hand_dors.mul(0.0122 * k)).add(f.hand_uln.mul(0.0072 * k)),
                ms.lerpV(rs[3], us[3], 0.72).add(f.hand_dors.mul(0.0068 * k)).add(f.hand_uln.mul(0.0068 * k)),
                cd.add(f.hand_dors.mul(0.0015 * k)).add(f.hand_uln.mul(0.0088 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "extensor_digiti_minimi",
                .origin = anc.hum_lat_epi[si].add(f.ua_post.mul(0.002 * k)),
                .insert = anc.mc_dorsal_mid[si][3],
                .waypoints = &edm_wp,
                .outward_hint = ms.safeNorm(f.hand_dors.mul(0.84).add(f.hand_uln.mul(0.54)), f.hand_dors),
                .origin_part = f.arm_mask,
                .insert_part = f.hand_mask,
                .wrap_part = f.wr_wrap_mask,
                .part0 = f.arm_part,
                .part1 = f.hand_part,
                .bone_clearance_mm = 1.4,
                .tendon_r0 = 0.0030,
                .tendon_r1 = 0.0016,
                .tendon_flat0 = 0.55,
                .tendon_flat1 = 0.44,
                .belly_w = 0.0070,
                .belly_h_out = 0.0062,
                .belly_h_in = 0.0044,
                .t_mtj0 = 0.11,
                .t_mtj1 = 0.54,
                .peak_t = 0.32,
                .n_stations = 20,
                .n_radial = 10,
                .color_tone = 0.46,
                .epimysium = 0.16,
                .bio = bio_forearm,
            });

            // ECU
            const ecu_wp = [_]Vec3{
                us[1].add(f.hand_dors.mul(0.0126 * k)).add(f.hand_uln.mul(0.0074 * k)),
                us[2].add(f.hand_dors.mul(0.0110 * k)).add(f.hand_uln.mul(0.0064 * k)),
                us[3].add(f.hand_dors.mul(0.0066 * k)).add(f.hand_uln.mul(0.0042 * k)),
                u_sty.add(f.hand_dors.mul(0.0048 * k)).add(f.hand_uln.mul(0.0015 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "ecu",
                .origin = anc.hum_lat_epi[si].add(f.ua_post.mul(0.004 * k)),
                .insert = anc.pinky_mc_base[si],
                .waypoints = &ecu_wp,
                .outward_hint = ms.safeNorm(f.hand_dors.mul(0.78).add(f.hand_uln.mul(0.62)), f.hand_dors),
                .origin_part = f.arm_mask,
                .insert_part = f.hand_mask,
                .wrap_part = f.wr_wrap_mask,
                .part0 = f.arm_part,
                .part1 = f.hand_part,
                .bone_clearance_mm = 1.4,
                .tendon_r0 = 0.0046,
                .tendon_r1 = 0.0020,
                .tendon_flat0 = 0.58,
                .tendon_flat1 = 0.52,
                .belly_w = 0.0128,
                .belly_h_out = 0.0112,
                .belly_h_in = 0.0068,
                .t_mtj0 = 0.09,
                .t_mtj1 = 0.62,
                .mtj_v_skew = 0.05,
                .peak_t = 0.32,
                .flatten_left = 0.26,
                .flatten_right = 0.26,
                .n_stations = 22,
                .n_radial = 14,
                .color_tone = 0.42,
                .epimysium = 0.18,
                .bio = bio_forearm,
            });

            // APL / EPB oblique outcropping
            const apl_orig = ms.lerpV(rs[1], rs[2], 0.62).add(f.hand_dors.mul(0.004 * k));
            const apl_wp = [_]Vec3{
                rs[2].add(f.hand_dors.mul(0.0074 * k)).add(f.hand_rad.mul(0.0040 * k)),
                rs[3].add(f.hand_dors.mul(0.0060 * k)).add(f.hand_rad.mul(0.0058 * k)),
                r_sty.add(f.hand_dors.mul(0.0036 * k)).add(f.hand_rad.mul(0.0042 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "apl_epb",
                .origin = apl_orig,
                .insert = anc.thumb_mc_base[si],
                .waypoints = &apl_wp,
                .outward_hint = ms.safeNorm(f.hand_dors.mul(0.72).add(f.hand_rad.mul(0.70)), f.hand_rad),
                .origin_part = f.arm_mask,
                .insert_part = f.hand_mask,
                .wrap_part = f.wr_wrap_mask,
                .part0 = f.arm_part,
                .part1 = f.hand_part,
                .bone_clearance_mm = 1.2,
                .tendon_r0 = 0.0032,
                .tendon_r1 = 0.0018,
                .tendon_flat0 = 0.50,
                .tendon_flat1 = 0.45,
                .belly_w = 0.0070,
                .belly_h_out = 0.0045,
                .belly_h_in = 0.0032,
                .t_mtj0 = 0.14,
                .t_mtj1 = 0.54,
                .mtj_feather = 0.14,
                .peak_t = 0.34,
                .n_stations = 18,
                .n_radial = 12,
                .color_tone = 0.62,
                .epimysium = 0.14,
                .bio = bio_forearm,
            });
        }

        // 6. INTRINSIC HAND MUSCLES (Thenar, Hypothenar, 1st Dorsal Interosseous)
        {
            const th_orig = ms.lerpV(cv, anc.thumb_mc_base[si], 0.30);
            const th_mid = ms.lerpV(anc.thumb_mc_base[si], anc.thumb_mcp[si], 0.42);
            const th_wp = [_]Vec3{
                anc.thumb_mc_base[si].add(f.hand_palm.mul(0.0058 * k)).add(f.hand_rad.mul(0.0005 * k)),
                th_mid.add(f.hand_palm.mul(0.0064 * k)).add(f.hand_rad.mul(0.0012 * k)),
                ms.lerpV(th_mid, anc.thumb_mcp[si], 0.58).add(f.hand_palm.mul(0.0042 * k)).add(f.hand_rad.mul(0.0010 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "thenar_eminence",
                .origin = th_orig,
                .insert = anc.thumb_mcp[si],
                .waypoints = &th_wp,
                .outward_hint = ms.safeNorm(f.hand_palm.mul(0.88).add(f.hand_rad.mul(0.46)), f.hand_palm),
                .origin_part = f.hand_mask,
                .insert_part = f.hand_mask,
                .wrap_part = f.hand_mask,
                .part0 = f.hand_part,
                .bone_clearance_mm = 1.1,
                .tendon_r0 = 0.0042,
                .tendon_r1 = 0.0026,
                .tendon_flat0 = 0.55,
                .tendon_flat1 = 0.58,
                .belly_w = 0.0112,
                .belly_h_out = 0.0072,
                .belly_h_in = 0.0048,
                .t_mtj0 = 0.07,
                .t_mtj1 = 0.88,
                .peak_t = 0.42,
                .n_stations = 18,
                .n_radial = 14,
                .color_tone = 0.58,
                .epimysium = 0.12,
                .bio = bio_hand,
            });

            const hy_mid = ms.lerpV(anc.pisiform[si], anc.pinky_mcp[si], 0.45);
            const hy_wp = [_]Vec3{
                anc.pinky_mc_base[si].add(f.hand_palm.mul(0.0056 * k)).add(f.hand_uln.mul(0.0022 * k)),
                hy_mid.add(f.hand_palm.mul(0.0058 * k)).add(f.hand_uln.mul(0.0028 * k)),
                ms.lerpV(hy_mid, anc.pinky_mcp[si], 0.58).add(f.hand_palm.mul(0.0040 * k)).add(f.hand_uln.mul(0.0022 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "hypothenar_eminence",
                .origin = anc.pisiform[si],
                .insert = anc.pinky_mcp[si],
                .waypoints = &hy_wp,
                .outward_hint = ms.safeNorm(f.hand_palm.mul(0.82).add(f.hand_uln.mul(0.57)), f.hand_palm),
                .origin_part = f.hand_mask,
                .insert_part = f.hand_mask,
                .wrap_part = f.hand_mask,
                .part0 = f.hand_part,
                .bone_clearance_mm = 1.2,
                .tendon_r0 = 0.0038,
                .tendon_r1 = 0.0024,
                .tendon_flat0 = 0.58,
                .tendon_flat1 = 0.58,
                .belly_w = 0.0080,
                .belly_h_out = 0.0060,
                .belly_h_in = 0.0040,
                .t_mtj0 = 0.07,
                .t_mtj1 = 0.88,
                .peak_t = 0.42,
                .n_stations = 18,
                .n_radial = 14,
                .color_tone = 0.50,
                .epimysium = 0.12,
                .bio = bio_hand,
            });

            const fdi_orig = ms.lerpV(anc.thumb_mc_base[si], anc.mc_dorsal_mid[si][0], 0.30);
            const fdi_ins = anc.mc_dorsal_mid[si][0].add(f.fa_down.mul(0.018 * k)).add(f.hand_rad.mul(0.004 * k));
            const fdi_wp = [_]Vec3{
                ms.lerpV(anc.thumb_mcp[si], anc.mc_dorsal_mid[si][0], 0.52).add(f.hand_dors.mul(0.0042 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "first_dorsal_interosseous",
                .origin = fdi_orig,
                .insert = fdi_ins,
                .waypoints = &fdi_wp,
                .outward_hint = ms.safeNorm(f.hand_dors.mul(0.86).add(f.hand_rad.mul(0.50)), f.hand_dors),
                .origin_part = f.hand_mask,
                .insert_part = f.hand_mask,
                .wrap_part = f.hand_mask,
                .part0 = f.hand_part,
                .bone_clearance_mm = 1.1,
                .tendon_r0 = 0.0028,
                .tendon_r1 = 0.0022,
                .tendon_flat0 = 0.55,
                .tendon_flat1 = 0.55,
                .belly_w = 0.0070,
                .belly_h_out = 0.0050,
                .belly_h_in = 0.0038,
                .t_mtj0 = 0.09,
                .t_mtj1 = 0.86,
                .peak_t = 0.46,
                .n_stations = 14,
                .n_radial = 12,
                .color_tone = 0.44,
                .epimysium = 0.12,
                .bio = bio_hand,
            });
        }
    }

    // Snapshot all arm muscles into fast BVH (~1.2ms) so Triceps Horseshoe & Bicipital Aponeurosis drape 100% FLUSH!
    var arm_mid = try mb.captureLayerSurface();
    defer arm_mid.deinit();

    // =========================================================================
    // PASS 3 (COPLANAR SUPERFICIAL APONEUROSES & WRIST RETINACULA — DRAPED OVER `arm_mid`!)
    // =========================================================================
    for (frames) |f| {
        const si = f.si;
        const h2 = anc.hum_shaft[si][2];
        const h3 = anc.hum_shaft[si][3];
        const h4 = anc.hum_shaft[si][4];
        const cv = anc.carpal_volar[si];
        const cd = anc.carpal_dorsal[si];
        const r_sty = anc.radial_styloid[si];
        const u_sty = anc.ulnar_styloid[si];
        const st_ua_tri = ms.evalBioState(sp, bio_upper_arm, f.vol_triceps);

        // 7A. Iconic Flat Pearlescent Triceps Horseshoe Aponeurosis (`ref_03` & `ref_05`!)
        //     Seeded close to deep triceps medial & DRAPED directly over `arm_mid` so it sits 100% flush
        //     with zero air-gap on atrophy AND zero red breakthrough on hypertrophy!
        {
            const hs_half_w = (0.0155 + 0.0028 * st_ua_tri.width_scale) * k;
            const hs_apex_c = ms.lerpV(h2, h3, 0.08).add(f.ua_post.mul(0.015 * k));
            const hs_sh_c = ms.lerpV(h2, h3, 0.54).add(f.ua_post.mul(0.013 * k));
            const hs_orig = [_]Vec3{
                hs_sh_c.add(f.ua_lat.mul(hs_half_w * 0.94)).add(f.ua_down.mul(0.006 * k)),
                hs_apex_c.add(f.ua_lat.mul(hs_half_w * 0.54)).add(f.ua_down.mul(0.005 * k)),
                hs_apex_c.add(f.ua_post.mul(0.0015 * k)),
                hs_apex_c.add(f.ua_med.mul(hs_half_w * 0.54)).add(f.ua_down.mul(0.005 * k)),
                hs_sh_c.add(f.ua_med.mul(hs_half_w * 0.94)).add(f.ua_down.mul(0.006 * k)),
            };
            const hs_mid_c = ms.lerpV(h3, h4, 0.60).add(f.ua_post.mul(0.014 * k));
            const hs_mid = [_]Vec3{
                hs_mid_c.add(f.ua_lat.mul(hs_half_w * 0.80)),
                hs_mid_c.add(f.ua_lat.mul(hs_half_w * 0.40)).add(f.ua_post.mul(0.0012 * k)),
                hs_mid_c.add(f.ua_post.mul(0.0016 * k)),
                hs_mid_c.add(f.ua_med.mul(hs_half_w * 0.40)).add(f.ua_post.mul(0.0012 * k)),
                hs_mid_c.add(f.ua_med.mul(hs_half_w * 0.80)),
            };
            const olec = anc.olecranon[si];
            const hs_ins = [_]Vec3{
                olec.add(f.ua_lat.mul(0.0105 * k)),
                olec.add(f.ua_lat.mul(0.0052 * k)),
                olec,
                olec.add(f.ua_med.mul(0.0052 * k)),
                olec.add(f.ua_med.mul(0.0105 * k)),
            };
            try mb.addAponeurosisSheet(.{
                .name = "triceps_horseshoe_aponeurosis",
                .origin_curve = &hs_orig,
                .insert_curve = &hs_ins,
                .mid_curve = &hs_mid,
                .outward_hint = f.ua_post,
                .origin_part = f.arm_mask,
                .insert_part = f.arm_mask,
                .wrap_part = f.arm_mask,
                .part0 = f.arm_part,
                .snap_origin = false,
                .snap_insert = true,
                .wrap_bone = true,
                .insert_outward_mm = 0.25,
                .bone_clearance_mm = 2.0,
                .thickness = 0.0022,
                .nu = 14,
                .nv = 18,
                .drape_surface = &arm_mid,
                .drape_clearance_mm = 0.75,
                .pin_drape_v0 = false,
                .pin_drape_v1 = true,
                .drape_shrinkwrap = true,
            });
        }

        // 7B. Bicipital Aponeurosis (Lacertus Fibrosus) — draped flush onto Biceps/Pronator Teres!
        {
            const bi_dist_med = f.elbow_mid.add(f.ua_ant.mul(0.016 * k)).add(f.ua_med.mul(0.006 * k)).add(f.ua_up.mul(0.004 * k));
            const ap_orig = [_]Vec3{
                bi_dist_med.add(f.ua_up.mul(0.008 * k)).add(f.ua_lat.mul(0.002 * k)),
                bi_dist_med,
                bi_dist_med.add(f.ua_down.mul(0.008 * k)).add(f.ua_med.mul(0.002 * k)),
            };
            const fa_med_band = ms.lerpV(anc.hum_med_epi[si], anc.ulna_shaft[si][1], 0.78);
            const ap_ins = [_]Vec3{
                fa_med_band.add(f.ua_up.mul(0.004 * k)).add(f.ua_ant.mul(0.011 * k)).add(f.ua_med.mul(0.009 * k)),
                fa_med_band.add(f.ua_down.mul(0.008 * k)).add(f.ua_ant.mul(0.010 * k)).add(f.ua_med.mul(0.011 * k)),
                fa_med_band.add(f.ua_down.mul(0.020 * k)).add(f.ua_ant.mul(0.008 * k)).add(f.ua_med.mul(0.011 * k)),
            };
            try mb.addAponeurosisSheet(.{
                .name = "bicipital_aponeurosis",
                .origin_curve = &ap_orig,
                .insert_curve = &ap_ins,
                .mid_bias = f.ua_ant.mul(0.0020 * k).add(f.ua_med.mul(0.0022 * k)),
                .outward_hint = ms.safeNorm(f.ua_ant.mul(0.74).add(f.ua_med.mul(0.67)), f.ua_ant),
                .origin_part = f.arm_mask,
                .insert_part = f.arm_mask,
                .wrap_part = f.arm_mask,
                .part0 = f.arm_part,
                .snap_origin = false,
                .snap_insert = false,
                .wrap_bone = true,
                .bone_clearance_mm = 2.0,
                .thickness = 0.0011,
                .nu = 8,
                .nv = 10,
                .drape_surface = &arm_mid,
                .drape_clearance_mm = 0.65,
                .pin_drape_v0 = false,
                .pin_drape_v1 = false,
            });
        }

        // 7C. Wrist Retinacula & Palmar Aponeurosis
        {
            const fr_arc = [_]Vec3{
                r_sty.add(f.hand_palm.mul(0.0042 * k)).add(f.fa_down.mul(0.006 * k)),
                ms.lerpV(r_sty, cv, 0.52).add(f.hand_palm.mul(0.0038 * k)),
                cv.add(f.hand_palm.mul(0.0026 * k)),
                ms.lerpV(cv, anc.pisiform[si], 0.52).add(f.hand_palm.mul(0.0032 * k)),
                anc.pisiform[si].add(f.hand_palm.mul(0.0028 * k)),
            };
            try mb.addRetinaculum(.{
                .name = "flexor_retinaculum",
                .arc_curve = &fr_arc,
                .axis_dir = f.fa_down,
                .outward_hint = f.hand_palm,
                .wrap_part = f.wr_wrap_mask,
                .part0 = f.hand_part,
                .part1 = f.arm_part,
                .band_width = 0.0165,
                .thickness = 0.0017,
                .clearance_mm = 2.8,
                .nu = 12,
                .nv = 4,
            });

            const er_arc = [_]Vec3{
                r_sty.add(f.hand_dors.mul(0.0046 * k)).add(f.fa_down.mul(-0.003 * k)),
                ms.lerpV(r_sty, cd, 0.50).add(f.hand_dors.mul(0.0040 * k)).add(f.fa_down.mul(-0.002 * k)),
                cd.add(f.hand_dors.mul(0.0028 * k)),
                ms.lerpV(cd, u_sty, 0.52).add(f.hand_dors.mul(0.0038 * k)).add(f.fa_down.mul(0.002 * k)),
                u_sty.add(f.hand_dors.mul(0.0046 * k)).add(f.fa_down.mul(0.004 * k)),
            };
            try mb.addRetinaculum(.{
                .name = "extensor_retinaculum",
                .arc_curve = &er_arc,
                .axis_dir = f.fa_down,
                .outward_hint = f.hand_dors,
                .wrap_part = f.wr_wrap_mask,
                .part0 = f.hand_part,
                .part1 = f.arm_part,
                .band_width = 0.0175,
                .thickness = 0.0017,
                .clearance_mm = 2.8,
                .nu = 12,
                .nv = 4,
            });

            const pa_orig = [_]Vec3{
                cv.add(f.hand_palm.mul(0.0025 * k)).add(f.hand_rad.mul(0.0045 * k)),
                cv.add(f.hand_palm.mul(0.0028 * k)),
                cv.add(f.hand_palm.mul(0.0025 * k)).add(f.hand_uln.mul(0.0045 * k)),
            };
            const pa_ins = [_]Vec3{
                anc.mc_volar_mid[si][0].add(f.hand_palm.mul(0.0022 * k)),
                anc.mc_volar_mid[si][1].add(f.hand_palm.mul(0.0024 * k)),
                anc.mc_volar_mid[si][2].add(f.hand_palm.mul(0.0024 * k)),
                anc.mc_volar_mid[si][3].add(f.hand_palm.mul(0.0022 * k)),
            };
            try mb.addAponeurosisSheet(.{
                .name = "palmar_aponeurosis",
                .origin_curve = &pa_orig,
                .insert_curve = &pa_ins,
                .mid_bias = f.hand_palm.mul(0.0022 * k),
                .outward_hint = f.hand_palm,
                .origin_part = f.hand_mask,
                .insert_part = f.hand_mask,
                .wrap_part = f.hand_mask,
                .part0 = f.hand_part,
                .snap_origin = false,
                .snap_insert = false,
                .wrap_bone = true,
                .bone_clearance_mm = 1.6,
                .thickness = 0.0013,
                .nu = 6,
                .nv = 8,
            });
        }
    }
}
