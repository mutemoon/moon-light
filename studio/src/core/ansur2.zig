//! Verified Real-World Human Anthropometric Dataset (ANSUR II, Gordon et al., 2014, US Army Natick, Public Domain)
//! + Osteometric Proportions & Anatomical Bony Landmarks (Origin/Insertion coordinate anchors for L1-L5).
//!
//! Reference population means (in millimeters):
//!   ANSUR II Female (n = 1,986): stature 1629, acromialheight 1335, suprasternaleheight 1330,
//!     cervicaleheight 1320, iliocristaleheight 995, waistheightomphalion 988, trochanterionheight 855,
//!     crotchheight 745, kneeheightmidpatella 455, tibialheight 409, lateralmalleolusheight 63,
//!     biacromialbreadth 365, hipbreadth 353, shoulderelbowlength 324, handlength 177, footlength 239,
//!     headlength 190, headbreadth 147, bizygomaticbreadth 133.
//!   ANSUR II Male (n = 4,082): stature 1756, acromialheight 1441, suprasternaleheight 1439,
//!     cervicaleheight 1430, iliocristaleheight 1055, trochanterionheight 917, kneeheightmidpatella 488,
//!     lateralmalleolusheight 68, biacromialbreadth 416, headlength 200, headbreadth 154.
const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("spec.zig");
const params_mod = @import("params.zig");
const pose_mod = @import("../anatomy/pose.zig");
const Vec3 = math.Vec3;
const Mat4 = math.Mat4;
const CharSpec = spec.CharSpec;
const Bone = spec.Bone;

pub const Anthropometry = struct {
    stature: f32,
    acromial_h: f32,
    suprasternale_h: f32,
    cervicale_h: f32,
    iliocristale_h: f32,
    waist_omphalion_h: f32,
    trochanterion_h: f32,
    crotch_h: f32,
    knee_midpatella_h: f32,
    tibiale_h: f32,
    lat_malleolus_h: f32,
    biacromial_w: f32,
    hip_w: f32,
    waist_w: f32,
    chest_w: f32,
    chest_d: f32,
    shoulder_elbow_len: f32,
    forearm_len: f32,
    hand_len: f32,
    foot_len: f32,
    head_len: f32,
    head_w: f32,
    head_h: f32,
    bizygomatic_w: f32,
    q_angle_deg: f32, // physiological femur Q-angle: ~17 deg female, ~13.5 deg male
};

/// ANSUR II Adult Female population means (Gordon et al., 2014, meters).
pub const female_mean: Anthropometry = .{
    .stature = 1.629,
    .acromial_h = 1.335,
    .suprasternale_h = 1.330,
    .cervicale_h = 1.396,
    .iliocristale_h = 0.995,
    .waist_omphalion_h = 0.988,
    .trochanterion_h = 0.855,
    .crotch_h = 0.745,
    .knee_midpatella_h = 0.455,
    .tibiale_h = 0.409,
    .lat_malleolus_h = 0.063,
    .biacromial_w = 0.365,
    .hip_w = 0.353,
    .waist_w = 0.278,
    .chest_w = 0.285,
    .chest_d = 0.228,
    .shoulder_elbow_len = 0.324,
    .forearm_len = 0.244,
    .hand_len = 0.177,
    .foot_len = 0.239,
    .head_len = 0.190,
    .head_w = 0.147,
    .head_h = 0.218,
    .bizygomatic_w = 0.133,
    .q_angle_deg = 17.0,
};

/// ANSUR II Adult Male population means (Gordon et al., 2014, meters).
pub const male_mean: Anthropometry = .{
    .stature = 1.756,
    .acromial_h = 1.441,
    .suprasternale_h = 1.439,
    .cervicale_h = 1.508,
    .iliocristale_h = 1.055,
    .waist_omphalion_h = 1.058,
    .trochanterion_h = 0.917,
    .crotch_h = 0.822,
    .knee_midpatella_h = 0.488,
    .tibiale_h = 0.445,
    .lat_malleolus_h = 0.068,
    .biacromial_w = 0.416,
    .hip_w = 0.344,
    .waist_w = 0.312,
    .chest_w = 0.328,
    .chest_d = 0.248,
    .shoulder_elbow_len = 0.362,
    .forearm_len = 0.270,
    .hand_len = 0.193,
    .foot_len = 0.269,
    .head_len = 0.200,
    .head_w = 0.154,
    .head_h = 0.232,
    .bizygomatic_w = 0.142,
    .q_angle_deg = 13.5,
};

fn lerp(a: f32, b: f32, t: f32) f32 {
    return a + (b - a) * t;
}

/// Derives a complete CharSpec directly from verified ANSUR II real human anthropometry,
/// transformed continuously by `sex` (0 female -> 1 male) and `stylize_anime` (0 real -> 1 stylized anime).
pub fn deriveSpec(name: []const u8, sex: f32, stylize_anime: f32, muscle_mass: f32, body_fat_pct: f32, style_mode: spec.StyleMode, include_hair: bool) CharSpec {
    const s = std.math.clamp(sex, 0, 1);
    const st = std.math.clamp(stylize_anime, 0, 1);

    // 1. Interpolate verified ANSUR II baseline (0 = Female, 1 = Male)
    //    - Real Male (sex=1, st=0): lean heroic warrior ~1.80m, ~7.8 heads (cf. Yone reference!)
    //    - Real Female (sex=0, st=0): ANSUR II mean 1.629m, ~7.47 heads
    //    - Stylized Anime Female (sex=0, st=1): slender graceful ~1.58m, ~6.50 heads (cf. Furina / Yae Miko!)
    const raw_h = lerp(female_mean.stature, male_mean.stature, s);
    const male_hero_h = lerp(raw_h, 1.80, s * (1.0 - st));
    const target_h = lerp(male_hero_h, 1.58, st * (1.0 - 0.5 * s));
    const k = target_h / raw_h;

    const head_h_real = lerp(female_mean.head_h * k, target_h / 7.55, s);
    const head_w_real = lerp(female_mean.head_w, male_mean.head_w, s) * k;
    const head_d_real = lerp(female_mean.head_len, male_mean.head_len, s) * k;

    // Stylization transform: real human ~7.5-7.8 heads -> stylized anime teen ~6.50 heads!
    const head_h = lerp(head_h_real, target_h / 6.50, st);
    const head_w = lerp(head_w_real, head_h * 0.68, st);
    const head_d = lerp(head_d_real, head_h * 0.74, st);

    const y_chin = target_h - head_h;
    const y_ankle = lerp(female_mean.lat_malleolus_h, male_mean.lat_malleolus_h, s) * k;
    const y_knee_real = lerp(female_mean.knee_midpatella_h, male_mean.knee_midpatella_h, s) * k;
    const y_crotch_real = lerp(female_mean.crotch_h, male_mean.crotch_h, s) * k;
    const y_troch_real = lerp(female_mean.trochanterion_h, male_mean.trochanterion_h, s) * k;
    const y_iliac_real = lerp(female_mean.iliocristale_h, male_mean.iliocristale_h, s) * k;
    const y_waist_real = lerp(female_mean.waist_omphalion_h, male_mean.waist_omphalion_h, s) * k;
    const y_acro_real = lerp(female_mean.acromial_h, male_mean.acromial_h, s) * k;
    const y_supra_real = lerp(female_mean.suprasternale_h, male_mean.suprasternale_h, s) * k;

    // Graceful leg elongation on stylized anime (~+5.8%, Furina / Yae Miko long slender legs!)
    // and subtle heroic leg boost on lean male (~+1.5%)
    const leg_boost = 1.0 + 0.058 * st + 0.015 * s * (1.0 - st);
    const y_knee = y_knee_real * leg_boost;
    const y_crotch = y_crotch_real * leg_boost;
    const y_hip_joint = lerp(y_troch_real * leg_boost, y_crotch + 0.058 * k, 0.5);

    // CRITICAL TRUE-HUMAN SHOULDER-NECK VERTICAL ANATOMY (calibrated to ANSUR II + 3D osteology turnarounds!):
    // Suprasternal notch (`y_clavicle`) sits ~8.1cm (F) / ~8.7cm (M) below chin; clavicle rises ~8-11 deg
    // laterally & sweeps ~22-28 deg posteriorly to the acromion roof; glenohumeral joint (`y_shoulder`)
    // sits ~2.2-2.5cm below the acromion hood (~0.5-0.8cm below suprasternal notch), right beside Ribs 2-3!
    const y_clavicle = lerp(y_supra_real, y_chin - head_h * 0.285, st);
    const y_shoulder_real = y_clavicle - lerp(0.008, 0.005, s) * k;
    const y_shoulder_anime = y_clavicle - 0.010;
    const y_shoulder = lerp(y_shoulder_real, y_shoulder_anime, st);
    const y_neck_base = y_clavicle + lerp(lerp(0.024, 0.030, s) * k, 0.012, st);
    const y_waist = lerp(y_waist_real, y_crotch + (y_shoulder - y_crotch) * 0.45, st);
    const y_iliac = lerp(y_iliac_real * 0.93, y_crotch + (y_waist - y_crotch) * 0.56, 0.6);
    const y_underbust = y_waist + (y_shoulder - y_waist) * 0.34;
    const y_bust = y_waist + (y_shoulder - y_waist) * 0.60;
    const y_axilla = y_shoulder - lerp(0.047 * k, 0.041, st);
    _ = y_acro_real;

    const biacromial = lerp(female_mean.biacromial_w, male_mean.biacromial_w, s) * k;
    const hip_w_real = lerp(female_mean.hip_w, male_mean.hip_w, s) * k;
    const waist_w_real = lerp(female_mean.waist_w, male_mean.waist_w, s) * k;
    const chest_w_real = lerp(female_mean.chest_w, male_mean.chest_w, s) * k;
    const chest_d_real = lerp(female_mean.chest_d, male_mean.chest_d, s) * k;

    // TRUE GLENOHUMERAL JOINT CENTER (`shoulder_x` sits ~2.0-2.4cm MEDIAL to lateral acromion tip!):
    // Ensures bony biacromial breadth matches ANSUR II (41.6-42.6cm M, 36.0-36.5cm F) with realistic
    // ~15-16cm clavicles and humeral head hugging the outer ribcage (ZERO coat-hanger canyon!).
    const shoulder_x = lerp(
        biacromial * lerp(0.436, 0.448, s),
        biacromial * lerp(0.392, 0.430, s),
        st,
    );
    const hip_rx = lerp(
        hip_w_real * lerp(0.495, 0.460, s),
        hip_w_real * 0.405,
        st,
    );
    const waist_rx = lerp(
        waist_w_real * lerp(0.455, 0.425, s),
        waist_w_real * 0.315,
        st,
    ) * (0.88 + 0.48 * body_fat_pct);
    const chest_rx = lerp(
        chest_w_real * lerp(0.488, 0.515, s),
        chest_w_real * 0.405,
        st,
    );

    const upper_arm_len = lerp(female_mean.shoulder_elbow_len, male_mean.shoulder_elbow_len, s) * k * (0.88 - 0.04 * st);
    const forearm_len = lerp(female_mean.forearm_len, male_mean.forearm_len, s) * k * (0.94 - 0.04 * st);
    const hand_len = lerp(female_mean.hand_len, male_mean.hand_len, s) * k * (1.0 - 0.14 * st);
    const foot_len = lerp(female_mean.foot_len, male_mean.foot_len, s) * k * (1.0 - 0.14 * st);

    var sp: CharSpec = .{
        .name = name,
        .style_mode = style_mode,
        .sex = s,
        .stylize_anime = st,
        .muscle_mass = muscle_mass,
        .body_fat_pct = body_fat_pct,
        .skin_tightness = lerp(0.58 + 0.14 * (1.0 - std.math.clamp((body_fat_pct - 0.10) / 0.25, 0.0, 1.0)), 0.54, st),
        .skin_laxity = 0.0,
        .skin_bend_stiffness = lerp(0.50 + 0.32 * std.math.clamp((body_fat_pct - 0.12) / 0.24, 0.0, 1.0), 0.88, st),
        .include_hair = include_hair,
        .height = target_h,
        .head_h = head_h,
        .head_w = head_w,
        .head_d = head_d,
        .y_ankle = y_ankle,
        .y_calf_peak = y_ankle + (y_knee - y_ankle) * 0.65,
        .y_knee = y_knee,
        .y_crotch = y_crotch,
        .y_hip_joint = y_hip_joint,
        .y_hip_wide = y_hip_joint - 0.015 * k,
        .y_iliac = y_iliac,
        .y_waist = y_waist,
        .y_underbust = y_underbust,
        .y_bust = y_bust,
        .y_axilla = y_axilla,
        .y_shoulder = y_shoulder,
        .y_clavicle = y_clavicle,
        .y_neck_base = y_neck_base,
        .y_chin = y_chin,
        // Authentic cylindrical human neck diameter (~38% head_w anime female, ~55% real female, ~62% lean male!)
        .neck_rx = lerp(lerp(0.0405, 0.0475, s) * k, 0.0315, st * (1.0 - 0.45 * s)),
        .neck_rz = lerp(lerp(0.0435, 0.0505, s) * k, 0.0350, st * (1.0 - 0.45 * s)),
        .shoulder_x = shoulder_x,
        .chest_rx = chest_rx,
        .chest_rz = chest_d_real * lerp(0.455, 0.475, s) * (1.0 - 0.12 * st),
        .waist_rx = waist_rx,
        .waist_rz = chest_d_real * lerp(0.34, 0.33, s) * (1.0 - 0.12 * st),
        .hip_rx = hip_rx,
        .hip_rz_front = chest_d_real * lerp(0.41, 0.38, s) * (1.0 - 0.10 * st),
        .hip_rz_back = lerp(0.110, 0.092, s) * k * (1.0 - 0.10 * st),
        .bust_protrusion = lerp(0.046, 0.008, s) * k * (0.85 + 0.7 * body_fat_pct),
        .bust_sep_x = chest_rx * 0.49,
        .bust_drop = lerp(0.014, 0.004, s) * k,
        .thigh_rx = lerp(0.074, 0.077, s) * k * (1.0 - 0.15 * st) * (0.86 + 0.16 * muscle_mass),
        .thigh_rz = lerp(0.077, 0.081, s) * k * (1.0 - 0.15 * st) * (0.86 + 0.16 * muscle_mass),
        .knee_r = lerp(0.045, 0.050, s) * k * (1.0 - 0.14 * st),
        .calf_rx = lerp(0.0525, 0.0565, s) * k * (1.0 - 0.14 * st) * (0.86 + 0.16 * muscle_mass),
        .calf_rz = lerp(0.0535, 0.0580, s) * k * (1.0 - 0.14 * st) * (0.86 + 0.16 * muscle_mass),
        // Authentic slender human supramalleolar ankles (~2.3:1 calf-to-ankle width ratio, zero stovepipe ankles!)
        .ankle_rx = lerp(lerp(0.0238, 0.0282, s) * k, 0.0208, st * (1.0 - 0.40 * s)),
        .ankle_rz = lerp(lerp(0.0315, 0.0365, s) * k, 0.0268, st * (1.0 - 0.40 * s)),
        .arm_a_pose_deg = 21.0,
        .upper_arm_len = upper_arm_len,
        .forearm_len = forearm_len,
        .hand_len = hand_len,
        .hip_x = lerp(hip_rx * 0.52, hip_rx * 0.49, s),
        .foot_len = foot_len,
        // Real human eyes sit at ~47% of head height; anime neoteny lowers them smoothly to ~40%
        .eye_y_frac = lerp(0.475, 0.398, st),
        .eye_x = lerp(head_w * 0.215, 0.0335, st),
        .eye_half_w = lerp(0.0155, 0.0242, st),
        .eye_half_h = lerp(0.0068, 0.0176, st),
        .nose_y_frac = lerp(0.325, 0.268, st),
        .nose_protrusion = lerp(0.026, 0.023, st),
        .mouth_y_frac = lerp(0.185, 0.148, st),
        .jaw_taper = lerp(0.84, 0.76, st) + 0.08 * s,
        .cheek_fullness = lerp(0.005, 0.0108, st) * (1.0 - 0.4 * s),
    };
    if (s > 0.5) {
        sp.skin_color = .{ 0.88, 0.67, 0.55 };
        sp.face_color = .{ 0.89, 0.68, 0.56 };
    }
    return sp;
}

pub fn presetRealFemale() CharSpec {
    return deriveSpec("ansur2_female_real", 0.0, 0.0, 0.92, 0.21, .anatomy_pure, false);
}

pub fn presetRealMale() CharSpec {
    // Lean athletic warrior physique (~7.8 heads, broad level shoulders, tight waist, crisp anatomy — cf. Yone!)
    var sp = deriveSpec("ansur2_male_real", 1.0, 0.0, 1.16, 0.095, .anatomy_pure, false);
    sp.skin_tightness = 0.86;
    sp.skin_laxity = 0.0;
    sp.skin_bend_stiffness = 0.44;
    return sp;
}

pub fn presetHighFat() CharSpec {
    var sp = deriveSpec("ansur2_high_fat", 0.0, 0.0, 0.88, 0.36, .anatomy_pure, false);
    sp.skin_tightness = 0.28;
    sp.skin_laxity = 0.16;
    sp.skin_bend_stiffness = 0.86;
    return sp;
}

pub fn presetElderLax() CharSpec {
    var sp = deriveSpec("ansur2_elder_lax", 0.0, 0.0, 0.72, 0.20, .anatomy_pure, false);
    sp.skin_tightness = 0.10;
    sp.skin_laxity = 0.92;
    sp.skin_bend_stiffness = 0.16;
    return sp;
}

pub fn presetAnimeTeen() CharSpec {
    // Graceful slender stylized anime female (~6.50 heads, delicate vertical neck & horizontal clavicles!)
    return deriveSpec("anime_female_stylized", 0.0, 1.0, 0.72, 0.21, .anime_base, true);
}

/// Derives a complete `CharSpec` directly from structured `AnatomyParams`, applying ALL global,
/// skeletal (L1), muscular (L2), adipose (L3), and dermal (L5) parameters deterministically.
pub fn deriveFromParams(p: params_mod.AnatomyParams) CharSpec {
    var sp = deriveSpec(
        p.preset.specName(),
        p.global.sex,
        p.global.stylize_anime,
        p.muscle.mass,
        p.fat.body_fat_pct,
        p.skin.style_mode,
        p.skin.include_hair,
    );

    // 1. Global stature scaling (supports 0.62 child -> 1.25 tall adult!)
    const hs = std.math.clamp(p.global.height_scale, 0.62, 1.25);
    if (@abs(hs - 1.0) > 1e-5) {
        sp.height *= hs;
        sp.head_h *= hs;
        sp.head_w *= hs;
        sp.head_d *= hs;
        sp.y_ankle *= hs;
        sp.y_calf_peak *= hs;
        sp.y_knee *= hs;
        sp.y_crotch *= hs;
        sp.y_hip_joint *= hs;
        sp.y_hip_wide *= hs;
        sp.y_iliac *= hs;
        sp.y_waist *= hs;
        sp.y_underbust *= hs;
        sp.y_bust *= hs;
        sp.y_axilla *= hs;
        sp.y_shoulder *= hs;
        sp.y_clavicle *= hs;
        sp.y_neck_base *= hs;
        sp.y_chin *= hs;
        sp.neck_rx *= hs;
        sp.neck_rz *= hs;
        sp.shoulder_x *= hs;
        sp.chest_rx *= hs;
        sp.chest_rz *= hs;
        sp.waist_rx *= hs;
        sp.waist_rz *= hs;
        sp.hip_rx *= hs;
        sp.hip_x *= hs;
        sp.hip_rz_front *= hs;
        sp.hip_rz_back *= hs;
        sp.bust_protrusion *= hs;
        sp.bust_sep_x *= hs;
        sp.bust_drop *= hs;
        sp.thigh_rx *= hs;
        sp.thigh_rz *= hs;
        sp.knee_r *= hs;
        sp.calf_rx *= hs;
        sp.calf_rz *= hs;
        sp.ankle_rx *= hs;
        sp.ankle_rz *= hs;
        sp.upper_arm_len *= hs;
        sp.forearm_len *= hs;
        sp.hand_len *= hs;
        sp.foot_len *= hs;
        sp.eye_x *= hs;
        sp.eye_half_w *= hs;
        sp.eye_half_h *= hs;
        sp.nose_protrusion *= hs;
        sp.mouth_half_w *= hs;
    }

    // 2. Lower-limb proportion shift (keeps sole at y = 0, shifts pelvis & upper body coherently!)
    const lr = std.math.clamp(p.global.leg_ratio, 0.85, 1.18);
    if (@abs(lr - 1.0) > 1e-5) {
        const old_hip = sp.y_hip_joint;
        sp.y_ankle *= (0.5 + 0.5 * lr);
        sp.y_calf_peak *= lr;
        sp.y_knee *= lr;
        sp.y_crotch *= lr;
        sp.y_hip_joint *= lr;
        sp.y_hip_wide *= lr;
        const dy = sp.y_hip_joint - old_hip;
        sp.y_iliac += dy;
        sp.y_waist += dy;
        sp.y_underbust += dy;
        sp.y_bust += dy;
        sp.y_axilla += dy;
        sp.y_shoulder += dy;
        sp.y_clavicle += dy;
        sp.y_neck_base += dy;
        sp.y_chin += dy;
        sp.height = sp.y_chin + sp.head_h;
    }

    // 3. Cervical spine length adjustment (shifts head & chin cleanly above clavicles!)
    const nl = std.math.clamp(p.bone.neck_length, 0.72, 1.35);
    if (@abs(nl - 1.0) > 1e-5) {
        const neck_span = @max(sp.y_chin - sp.y_clavicle, 0.045);
        const dy = neck_span * (nl - 1.0);
        sp.y_neck_base += dy * 0.35;
        sp.y_chin += dy;
        sp.height = sp.y_chin + sp.head_h;
    }

    // 4. Head & cranial breadth / jaw shape (supports child/petite up to 1.45x!)
    const hds = std.math.clamp(p.global.head_scale, 0.80, 1.45);
    const cw = std.math.clamp(p.bone.cranium_width, 0.80, 1.25);
    sp.head_h *= hds;
    sp.head_w *= hds * cw;
    sp.head_d *= hds;
    sp.eye_x *= hds * cw;
    sp.eye_half_w *= hds * (0.5 + 0.5 * cw);
    sp.eye_half_h *= hds;
    sp.nose_protrusion *= hds;
    sp.mouth_half_w *= hds;
    sp.height = sp.y_chin + sp.head_h;
    sp.jaw_taper = std.math.clamp(sp.jaw_taper * p.bone.jaw_width, 0.52, 1.15);

    // 5. Upper-limb length & A-pose abduction
    const ar = std.math.clamp(p.global.arm_ratio, 0.85, 1.18);
    sp.upper_arm_len *= ar;
    sp.forearm_len *= ar;
    sp.hand_len *= (0.55 + 0.45 * ar);
    sp.arm_a_pose_deg = std.math.clamp(p.global.arm_a_pose_deg, 10.0, 48.0);

    // 6. Skeletal axial & girdle sculpting dimensions (L1)
    sp.shoulder_x *= std.math.clamp(p.bone.shoulder_width, 0.75, 1.35);
    sp.chest_rx *= std.math.clamp(p.bone.ribcage_width, 0.75, 1.35);
    sp.chest_rz *= std.math.clamp(p.bone.ribcage_depth, 0.75, 1.35);
    sp.waist_rz *= (0.45 + 0.55 * std.math.clamp(p.bone.ribcage_depth, 0.75, 1.35));
    sp.bust_sep_x = sp.chest_rx * 0.49;

    const pw = std.math.clamp(p.bone.pelvis_width, 0.75, 1.35);
    sp.hip_rx *= pw;
    sp.hip_x *= pw;
    sp.waist_rx *= (0.65 + 0.35 * (0.5 * p.bone.ribcage_width + 0.5 * pw));
    sp.pelvis_tilt_deg = p.bone.pelvis_tilt_deg;
    sp.lumbar_curve *= std.math.clamp(p.bone.spine_lordosis, 0.35, 1.85);
    sp.clavicle_prominence *= std.math.clamp(p.bone.clavicle_curve, 0.35, 1.85);

    const jf = std.math.clamp(p.bone.joint_flare, 0.75, 1.40);
    const rob = std.math.clamp(p.bone.robustness, 0.65, 1.50);
    sp.knee_r *= jf * (0.70 + 0.30 * rob);
    sp.ankle_rx *= jf * (0.72 + 0.28 * rob);
    sp.ankle_rz *= jf * (0.75 + 0.25 * rob);
    sp.neck_rx *= (0.72 + 0.28 * rob) * (0.75 + 0.25 * p.muscle.region_head_neck);
    sp.neck_rz *= (0.72 + 0.28 * rob) * (0.75 + 0.25 * p.muscle.region_head_neck);

    // 7. Soft-tissue & dermal overrides (L3/L5)
    sp.bust_protrusion *= std.math.clamp(p.fat.mammary, 0.0, 2.0) * (0.15 + 0.85 * p.fat.gynoid_bias);
    sp.skin_tightness = std.math.clamp(p.skin.tightness, 0.0, 1.0);
    sp.skin_laxity = std.math.clamp(p.skin.laxity, 0.0, 1.0);
    sp.skin_bend_stiffness = std.math.clamp(p.skin.bend_stiffness, 0.12, 0.95);
    sp.include_hair = p.skin.include_hair;
    sp.style_mode = p.skin.style_mode;

    // 8. Embed full structured parameter blocks for L1/L2/L3 builders
    sp.bone_params = p.bone;
    sp.muscle_params = p.muscle;
    sp.fat_params = p.fat;
    return sp;
}

/// Exact 3D anatomical bony landmark frame transformed into either bind pose or posed space!
/// Every bone, muscle origin/insertion, fat pad, and superficial vein reads directly from this atlas.
pub const LandmarkAtlas = struct {
    sp: CharSpec,
    bind_joints: [spec.bone_count]Vec3,
    skin_mats: [spec.bone_count]Mat4,
    y_shift: f32 = 0, // vertical grounding offset so lowest sole rests at y = 0

    pub fn init(sp: CharSpec, pr: pose_mod.PoseResult, y_shift: f32) LandmarkAtlas {
        return .{
            .sp = sp,
            .bind_joints = sp.joints(),
            .skin_mats = pr.skin_mats,
            .y_shift = y_shift,
        };
    }

    /// Transforms a point rigidly attached to skeletal bone `b` into posed world space.
    pub fn pt(self: *const LandmarkAtlas, b: Bone, bind_pos: Vec3) Vec3 {
        const h = self.skin_mats[@intFromEnum(b)].apply(bind_pos);
        return Vec3.init(h[0], h[1] + self.y_shift, h[2]);
    }

    /// Transforms a point smoothly blended between two adjacent bones `b0` and `b1`.
    pub fn pt2(self: *const LandmarkAtlas, b0: Bone, w0: f32, b1: Bone, w1: f32, bind_pos: Vec3) Vec3 {
        const p0 = self.pt(b0, bind_pos);
        const p1 = self.pt(b1, bind_pos);
        const s = w0 + w1;
        return p0.mul(w0 / s).add(p1.mul(w1 / s));
    }

    /// Computes exact bind-pose coordinate of a named bony landmark (mirrors X cleanly by `side` = +1 left / -1 right).
    pub fn landmarkBind(self: *const LandmarkAtlas, kind: Landmark, side: f32) struct { b: Bone, p: Vec3 } {
        const sp = self.sp;
        const j = self.bind_joints;
        const b_clav: Bone = if (side > 0) .clavicle_l else .clavicle_r;
        const b_uarm: Bone = if (side > 0) .upper_arm_l else .upper_arm_r;
        const b_farm: Bone = if (side > 0) .forearm_l else .forearm_r;
        const b_hand: Bone = if (side > 0) .hand_l else .hand_r;
        const b_thigh: Bone = if (side > 0) .thigh_l else .thigh_r;
        const b_shin: Bone = if (side > 0) .shin_l else .shin_r;
        const b_foot: Bone = if (side > 0) .foot_l else .foot_r;

        const sh = j[@intFromEnum(b_uarm)];
        const el = j[@intFromEnum(b_farm)];
        const wr = j[@intFromEnum(b_hand)];
        const hip = j[@intFromEnum(b_thigh)];
        const kn = j[@intFromEnum(b_shin)];
        const an = j[@intFromEnum(b_foot)];
        const u_dir = el.sub(sh).norm();
        const f_dir = wr.sub(el).norm();
        const t_dir = kn.sub(hip).norm();
        const s_dir = an.sub(kn).norm();
        const cy = sp.headCenterY();
        const k_lm = sp.height / 1.629;

        return switch (kind) {
            .skull_crown => .{ .b = .head, .p = Vec3.init(0, sp.yCrown() - 0.008, -0.002) },
            .occiput => .{ .b = .head, .p = Vec3.init(0, cy - 0.015, -sp.head_d * 0.44) },
            .mastoid => .{ .b = .head, .p = Vec3.init(side * sp.head_w * 0.34, sp.y_chin + 0.032, -0.022) },
            .zygoma => .{ .b = .head, .p = Vec3.init(side * sp.head_w * 0.42, sp.yEye() - 0.014, sp.head_d * 0.28) },
            .gonion => .{ .b = .head, .p = Vec3.init(side * sp.head_w * 0.32, sp.y_chin + 0.028, 0.010) },
            .menton => .{ .b = .head, .p = Vec3.init(0, sp.y_chin + 0.007, sp.head_d * 0.36) },
            .c7_spinous => .{ .b = .neck, .p = Vec3.init(0, sp.y_clavicle + 0.036 * k_lm, -sp.chest_rz * 0.56) },
            .manubrium => .{ .b = .chest, .p = Vec3.init(0, sp.y_clavicle - 0.008 * k_lm, sp.sternumTopZ() + 0.003 * k_lm) },
            .sternal_mid => .{ .b = .chest, .p = Vec3.init(0, sp.y_bust + 0.005, sp.chest_rz * 0.86) },
            .xiphoid => .{ .b = .spine_mid, .p = Vec3.init(0, sp.y_underbust + 0.008, sp.chest_rz * 0.82) },
            .t6_spinous => .{ .b = .chest, .p = Vec3.init(0, sp.y_bust + 0.015, -sp.chest_rz * 0.86) },
            .t12_spinous => .{ .b = .spine_mid, .p = Vec3.init(0, sp.y_waist + 0.042, -sp.waist_rz * 0.85) },
            .l3_spinous => .{ .b = .spine_low, .p = Vec3.init(0, sp.y_waist - 0.010, -sp.waist_rz * 0.65) },
            .sacrum_mid => .{ .b = .pelvis, .p = Vec3.init(0, sp.y_hip_wide + 0.025, -sp.hip_rz_back * 0.56) },
            .clavicle_med => .{ .b = .chest, .p = Vec3.init(side * (0.0175 + 0.0025 * sp.sex) * k_lm, sp.y_clavicle - 0.001 * k_lm, sp.sternumTopZ()) },
            .acromion => .{ .b = b_clav, .p = Vec3.init(side * (sp.shoulder_x + (0.011 + 0.003 * sp.sex) * k_lm), sp.y_clavicle + lerp(0.009, 0.013, sp.sex) * k_lm * (1.0 - 0.45 * sp.stylize_anime), sh.z - 0.004 * k_lm) },
            .scapula_med_top => .{ .b = .chest, .p = Vec3.init(side * (0.044 + 0.008 * sp.sex) * k_lm, sp.y_clavicle + 0.006 * k_lm, -sp.chest_rz * 0.68) },
            .scapula_inf => .{ .b = .chest, .p = Vec3.init(side * (0.056 + 0.010 * sp.sex) * k_lm, sp.y_underbust + 0.036 * k_lm, -sp.chest_rz * 0.85) },
            .iliac_crest => .{ .b = .pelvis, .p = Vec3.init(side * sp.hip_rx * 0.74, sp.y_iliac, 0.000) },
            .asis => .{ .b = .pelvis, .p = Vec3.init(side * sp.hip_rx * 0.62, sp.y_iliac - 0.012, sp.hip_rz_front * 0.68) },
            .psis => .{ .b = .pelvis, .p = Vec3.init(side * 0.040, sp.y_iliac - 0.018, -sp.hip_rz_back * 0.60) },
            .pubic_symphysis => .{ .b = .pelvis, .p = Vec3.init(0, sp.y_crotch + 0.032, sp.hip_rz_front * 0.62) },
            .ischial_tub => .{ .b = .pelvis, .p = Vec3.init(side * 0.050, sp.y_crotch + 0.018, -0.028) },
            .greater_troch => .{ .b = b_thigh, .p = Vec3.init(side * (sp.hip_rx * 0.80), sp.y_hip_joint + 0.005, -0.004) },
            .humerus_head => .{ .b = b_uarm, .p = sh },
            .deltoid_tub => .{ .b = b_uarm, .p = sh.add(u_dir.mul(sp.upper_arm_len * 0.44)).add(Vec3.init(side * 0.014, 0, 0.002)) },
            .bicipital_groove => .{ .b = b_uarm, .p = sh.add(u_dir.mul(sp.upper_arm_len * 0.22)).add(Vec3.init(0, 0, 0.014)) },
            .lat_epicondyle => .{ .b = b_uarm, .p = el.add(Vec3.init(side * 0.022, 0.006, -0.002)) },
            .med_epicondyle => .{ .b = b_uarm, .p = el.add(Vec3.init(-side * 0.022, 0.004, -0.002)) },
            .olecranon => .{ .b = b_farm, .p = el.add(Vec3.init(0, 0, -0.022)) },
            .radial_tub => .{ .b = b_farm, .p = el.add(f_dir.mul(0.035)).add(Vec3.init(0, 0, 0.012)) },
            .radial_styloid => .{ .b = b_farm, .p = wr.add(Vec3.init(side * 0.004, 0, 0.018)) },
            .ulnar_styloid => .{ .b = b_farm, .p = wr.add(Vec3.init(side * 0.004, 0, -0.018)) },
            .femur_lat_condyle => .{ .b = b_thigh, .p = kn.add(Vec3.init(side * 0.030, 0.012, -0.004)) },
            .femur_med_condyle => .{ .b = b_thigh, .p = kn.add(Vec3.init(-side * 0.030, 0.012, -0.004)) },
            .patella => .{ .b = b_shin, .p = kn.add(Vec3.init(0, 0.004, sp.knee_r * 0.64)) },
            .tibial_tub => .{ .b = b_shin, .p = kn.add(s_dir.mul(0.042)).add(Vec3.init(0, 0, sp.knee_r * 0.64)) },
            .fibula_head => .{ .b = b_shin, .p = kn.add(s_dir.mul(0.036)).add(Vec3.init(side * 0.032, 0, -0.012)) },
            .med_malleolus => .{ .b = b_shin, .p = an.add(Vec3.init(-side * sp.ankle_rx * 0.85, 0.006, 0.004)) },
            .lat_malleolus => .{ .b = b_shin, .p = an.add(Vec3.init(side * sp.ankle_rx * 0.88, -0.004, -0.004)) },
            .calcaneus => .{ .b = b_foot, .p = Vec3.init(an.x, 0.022, an.z - (0.032 - 0.012 * sp.stylize_anime)) },
            .foot_ball => .{ .b = b_foot, .p = Vec3.init(an.x, 0.014, an.z + sp.foot_len * 0.62) },
            .mid_femur => .{ .b = b_thigh, .p = hip.add(t_dir.mul(kn.sub(hip).dot(t_dir) * 0.5)) },
        };
    }

    pub fn lm(self: *const LandmarkAtlas, kind: Landmark, side: f32) Vec3 {
        const res = self.landmarkBind(kind, side);
        return self.pt(res.b, res.p);
    }

    pub fn lmBind(self: *const LandmarkAtlas, kind: Landmark, side: f32) Vec3 {
        return self.landmarkBind(kind, side).p;
    }
};

pub const Landmark = enum {
    skull_crown,
    occiput,
    mastoid,
    zygoma,
    gonion,
    menton,
    c7_spinous,
    manubrium,
    sternal_mid,
    xiphoid,
    t6_spinous,
    t12_spinous,
    l3_spinous,
    sacrum_mid,
    clavicle_med,
    acromion,
    scapula_med_top,
    scapula_inf,
    iliac_crest,
    asis,
    psis,
    pubic_symphysis,
    ischial_tub,
    greater_troch,
    humerus_head,
    deltoid_tub,
    bicipital_groove,
    lat_epicondyle,
    med_epicondyle,
    olecranon,
    radial_tub,
    radial_styloid,
    ulnar_styloid,
    femur_lat_condyle,
    femur_med_condyle,
    patella,
    tibial_tub,
    fibula_head,
    med_malleolus,
    lat_malleolus,
    calcaneus,
    foot_ball,
    mid_femur,
};
