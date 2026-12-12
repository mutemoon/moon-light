const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("spec.zig");
const params_mod = @import("params.zig");
const pose_mod = @import("../anatomy/pose.zig");
const Vec3 = math.Vec3;
const Mat4 = math.Mat4;
const CharSpec = spec.CharSpec;
const Bone = spec.Bone;

pub const Anthropometry = struct { stature: f32, acromial_h: f32, suprasternale_h: f32, cervicale_h: f32, iliocristale_h: f32, waist_omphalion_h: f32, trochanterion_h: f32, crotch_h: f32, knee_midpatella_h: f32, tibiale_h: f32, lat_malleolus_h: f32, biacromial_w: f32, hip_w: f32, waist_w: f32, chest_w: f32, chest_d: f32, shoulder_elbow_len: f32, forearm_len: f32, hand_len: f32, foot_len: f32, head_len: f32, head_w: f32, head_h: f32, bizygomatic_w: f32, q_angle_deg: f32 };

pub const female_mean: Anthropometry = .{ .stature = 1.629, .acromial_h = 1.335, .suprasternale_h = 1.330, .cervicale_h = 1.396, .iliocristale_h = 0.995, .waist_omphalion_h = 0.988, .trochanterion_h = 0.855, .crotch_h = 0.745, .knee_midpatella_h = 0.455, .tibiale_h = 0.409, .lat_malleolus_h = 0.063, .biacromial_w = 0.365, .hip_w = 0.353, .waist_w = 0.278, .chest_w = 0.285, .chest_d = 0.228, .shoulder_elbow_len = 0.324, .forearm_len = 0.244, .hand_len = 0.177, .foot_len = 0.239, .head_len = 0.190, .head_w = 0.147, .head_h = 0.218, .bizygomatic_w = 0.133, .q_angle_deg = 17.0 };

pub const male_mean: Anthropometry = .{ .stature = 1.756, .acromial_h = 1.441, .suprasternale_h = 1.439, .cervicale_h = 1.508, .iliocristale_h = 1.055, .waist_omphalion_h = 1.058, .trochanterion_h = 0.917, .crotch_h = 0.822, .knee_midpatella_h = 0.488, .tibiale_h = 0.445, .lat_malleolus_h = 0.068, .biacromial_w = 0.416, .hip_w = 0.344, .waist_w = 0.312, .chest_w = 0.328, .chest_d = 0.248, .shoulder_elbow_len = 0.362, .forearm_len = 0.270, .hand_len = 0.193, .foot_len = 0.269, .head_len = 0.200, .head_w = 0.154, .head_h = 0.232, .bizygomatic_w = 0.142, .q_angle_deg = 13.5 };

fn lerp(a: f32, b: f32, t: f32) f32 {
    return a + (b - a) * t;
}

fn sexLerpK(comptime field: []const u8, s: f32, k: f32) f32 {
    return lerp(@field(female_mean, field), @field(male_mean, field), s) * k;
}
const cl = std.math.clamp;

pub fn deriveSpec(name: []const u8, sex: f32, stylize_anime: f32, muscle_mass: f32, body_fat_pct: f32, style_mode: spec.StyleMode, include_hair: bool) CharSpec {
    const s = cl(sex, 0, 1);
    const st = cl(stylize_anime, 0, 1);
    const raw_h = lerp(female_mean.stature, male_mean.stature, s);
    const target_h = lerp(lerp(raw_h, 1.80, s * (1.0 - st)), 1.58, st * (1.0 - 0.5 * s));
    const k = target_h / raw_h;
    const head_h = lerp(lerp(female_mean.head_h * k, target_h / 7.55, s), target_h / 6.50, st);
    const head_w = lerp(sexLerpK("head_w", s, k), head_h * 0.68, st);
    const y_chin = target_h - head_h;
    const y_ankle = sexLerpK("lat_malleolus_h", s, k);
    const leg_boost = 1.0 + 0.058 * st + 0.015 * s * (1.0 - st);
    const y_knee = sexLerpK("knee_midpatella_h", s, k) * leg_boost;
    const y_crotch = sexLerpK("crotch_h", s, k) * leg_boost;
    const y_hip_joint = lerp(sexLerpK("trochanterion_h", s, k) * leg_boost, y_crotch + 0.058 * k, 0.5);
    const y_clavicle = lerp(sexLerpK("suprasternale_h", s, k), y_chin - head_h * 0.285, st);
    const y_shoulder = lerp(y_clavicle - lerp(0.008, 0.005, s) * k, y_clavicle - 0.010, st);
    const y_waist = lerp(sexLerpK("waist_omphalion_h", s, k), y_crotch + (y_shoulder - y_crotch) * 0.45, st);
    const chest_w_real = sexLerpK("chest_w", s, k);
    const chest_d_real = sexLerpK("chest_d", s, k);
    const hip_rx = lerp(sexLerpK("hip_w", s, k) * lerp(0.495, 0.460, s), sexLerpK("hip_w", s, k) * 0.405, st);
    const chest_rx = lerp(chest_w_real * lerp(0.488, 0.515, s), chest_w_real * 0.405, st);

    var sp: CharSpec = .{ .name = name, .style_mode = style_mode, .sex = s, .stylize_anime = st, .muscle_mass = muscle_mass, .body_fat_pct = body_fat_pct, .skin_tightness = lerp(0.58 + 0.14 * (1.0 - cl((body_fat_pct - 0.10) / 0.25, 0.0, 1.0)), 0.54, st), .skin_laxity = 0.0, .skin_bend_stiffness = lerp(0.50 + 0.32 * cl((body_fat_pct - 0.12) / 0.24, 0.0, 1.0), 0.88, st), .include_hair = include_hair, .height = target_h, .head_h = head_h, .head_w = head_w, .head_d = lerp(sexLerpK("head_len", s, k), head_h * 0.74, st), .y_ankle = y_ankle, .y_calf_peak = y_ankle + (y_knee - y_ankle) * 0.65, .y_knee = y_knee, .y_crotch = y_crotch, .y_hip_joint = y_hip_joint, .y_hip_wide = y_hip_joint - 0.015 * k, .y_iliac = lerp(sexLerpK("iliocristale_h", s, k) * 0.93, y_crotch + (y_waist - y_crotch) * 0.56, 0.6), .y_waist = y_waist, .y_underbust = y_waist + (y_shoulder - y_waist) * 0.34, .y_bust = y_waist + (y_shoulder - y_waist) * 0.60, .y_axilla = y_shoulder - lerp(0.047 * k, 0.041, st), .y_shoulder = y_shoulder, .y_clavicle = y_clavicle, .y_neck_base = y_clavicle + lerp(lerp(0.024, 0.030, s) * k, 0.012, st), .y_chin = y_chin, .neck_rx = lerp(lerp(0.0405, 0.0475, s) * k, 0.0315, st * (1.0 - 0.45 * s)), .neck_rz = lerp(lerp(0.0435, 0.0505, s) * k, 0.0350, st * (1.0 - 0.45 * s)), .shoulder_x = lerp(sexLerpK("biacromial_w", s, k) * lerp(0.436, 0.448, s), sexLerpK("biacromial_w", s, k) * lerp(0.392, 0.430, s), st), .chest_rx = chest_rx, .chest_rz = chest_d_real * lerp(0.455, 0.475, s) * (1.0 - 0.12 * st), .waist_rx = lerp(sexLerpK("waist_w", s, k) * lerp(0.455, 0.425, s), sexLerpK("waist_w", s, k) * 0.315, st) * (0.88 + 0.48 * body_fat_pct), .waist_rz = chest_d_real * lerp(0.34, 0.33, s) * (1.0 - 0.12 * st), .hip_rx = hip_rx, .hip_rz_front = chest_d_real * lerp(0.41, 0.38, s) * (1.0 - 0.10 * st), .hip_rz_back = lerp(0.110, 0.092, s) * k * (1.0 - 0.10 * st), .bust_protrusion = lerp(0.046, 0.008, s) * k * (0.85 + 0.7 * body_fat_pct), .bust_sep_x = chest_rx * 0.49, .bust_drop = lerp(0.014, 0.004, s) * k, .thigh_rx = lerp(0.074, 0.077, s) * k * (1.0 - 0.15 * st) * (0.86 + 0.16 * muscle_mass), .thigh_rz = lerp(0.077, 0.081, s) * k * (1.0 - 0.15 * st) * (0.86 + 0.16 * muscle_mass), .knee_r = lerp(0.045, 0.050, s) * k * (1.0 - 0.14 * st), .calf_rx = lerp(0.0525, 0.0565, s) * k * (1.0 - 0.14 * st) * (0.86 + 0.16 * muscle_mass), .calf_rz = lerp(0.0535, 0.0580, s) * k * (1.0 - 0.14 * st) * (0.86 + 0.16 * muscle_mass), .ankle_rx = lerp(lerp(0.0238, 0.0282, s) * k, 0.0208, st * (1.0 - 0.40 * s)), .ankle_rz = lerp(lerp(0.0315, 0.0365, s) * k, 0.0268, st * (1.0 - 0.40 * s)), .arm_a_pose_deg = 21.0, .upper_arm_len = sexLerpK("shoulder_elbow_len", s, k) * (0.88 - 0.04 * st), .forearm_len = sexLerpK("forearm_len", s, k) * (0.94 - 0.04 * st), .hand_len = sexLerpK("hand_len", s, k) * (1.0 - 0.14 * st), .hip_x = lerp(hip_rx * 0.52, hip_rx * 0.49, s), .foot_len = sexLerpK("foot_len", s, k) * (1.0 - 0.14 * st), .eye_y_frac = lerp(0.475, 0.398, st), .eye_x = lerp(head_w * 0.215, 0.0335, st), .eye_half_w = lerp(0.0155, 0.0242, st), .eye_half_h = lerp(0.0068, 0.0176, st), .nose_y_frac = lerp(0.325, 0.268, st), .nose_protrusion = lerp(0.026, 0.023, st), .mouth_y_frac = lerp(0.185, 0.148, st), .jaw_taper = lerp(0.84, 0.76, st) + 0.08 * s, .cheek_fullness = lerp(0.005, 0.0108, st) * (1.0 - 0.4 * s) };
    if (s > 0.5) {
        sp.skin_color = .{ 0.88, 0.67, 0.55 };
        sp.face_color = .{ 0.89, 0.68, 0.56 };
    }
    return sp;
}

fn presetWithSkin(name: []const u8, sex: f32, mus: f32, fat: f32, tight: f32, lax: f32, bend: f32) CharSpec {
    var sp = deriveSpec(name, sex, 0.0, mus, fat, .anatomy_pure, false);
    sp.skin_tightness = tight;
    sp.skin_laxity = lax;
    sp.skin_bend_stiffness = bend;
    return sp;
}
pub fn presetRealFemale() CharSpec {
    return deriveSpec("ansur2_female_real", 0.0, 0.0, 0.92, 0.21, .anatomy_pure, false);
}
pub fn presetRealMale() CharSpec {
    return presetWithSkin("ansur2_male_real", 1.0, 1.16, 0.095, 0.86, 0.0, 0.44);
}
pub fn presetHighFat() CharSpec {
    return presetWithSkin("ansur2_high_fat", 0.0, 0.88, 0.36, 0.28, 0.16, 0.86);
}
pub fn presetElderLax() CharSpec {
    return presetWithSkin("ansur2_elder_lax", 0.0, 0.72, 0.20, 0.10, 0.92, 0.16);
}
pub fn presetAnimeTeen() CharSpec {
    return deriveSpec("anime_female_stylized", 0.0, 1.0, 0.72, 0.21, .anime_base, true);
}

pub fn deriveFromParams(p: params_mod.AnatomyParams) CharSpec {
    var sp = deriveSpec(p.preset.specName(), p.global.sex, p.global.stylize_anime, p.muscle.mass, p.fat.body_fat_pct, p.skin.style_mode, p.skin.include_hair);
    const hs = std.math.clamp(p.global.height_scale, 0.62, 1.25);
    if (@abs(hs - 1.0) > 1e-5) {
        const hs_fields = .{ "height", "head_h", "head_w", "head_d", "y_ankle", "y_calf_peak", "y_knee", "y_crotch", "y_hip_joint", "y_hip_wide", "y_iliac", "y_waist", "y_underbust", "y_bust", "y_axilla", "y_shoulder", "y_clavicle", "y_neck_base", "y_chin", "neck_rx", "neck_rz", "shoulder_x", "chest_rx", "chest_rz", "waist_rx", "waist_rz", "hip_rx", "hip_x", "hip_rz_front", "hip_rz_back", "bust_protrusion", "bust_sep_x", "bust_drop", "thigh_rx", "thigh_rz", "knee_r", "calf_rx", "calf_rz", "ankle_rx", "ankle_rz", "upper_arm_len", "forearm_len", "hand_len", "foot_len", "eye_x", "eye_half_w", "eye_half_h", "nose_protrusion", "mouth_half_w" };
        inline for (hs_fields) |f| @field(sp, f) *= hs;
    }
    const lr = std.math.clamp(p.global.leg_ratio, 0.85, 1.18);
    if (@abs(lr - 1.0) > 1e-5) {
        const old_hip = sp.y_hip_joint;
        sp.y_ankle *= (0.5 + 0.5 * lr);
        inline for (.{ "y_calf_peak", "y_knee", "y_crotch", "y_hip_joint", "y_hip_wide" }) |f| @field(sp, f) *= lr;
        const dy = sp.y_hip_joint - old_hip;
        inline for (.{ "y_iliac", "y_waist", "y_underbust", "y_bust", "y_axilla", "y_shoulder", "y_clavicle", "y_neck_base", "y_chin" }) |f| @field(sp, f) += dy;
        sp.height = sp.y_chin + sp.head_h;
    }
    const nl = std.math.clamp(p.bone.neck_length, 0.72, 1.35);
    if (@abs(nl - 1.0) > 1e-5) {
        const dy = @max(sp.y_chin - sp.y_clavicle, 0.045) * (nl - 1.0);
        sp.y_neck_base += dy * 0.35;
        sp.y_chin += dy;
        sp.height = sp.y_chin + sp.head_h;
    }

    const hds = cl(p.global.head_scale, 0.80, 1.45);
    const cw = cl(p.bone.cranium_width, 0.80, 1.25);
    inline for (.{ "head_h", "head_d", "eye_half_h", "nose_protrusion", "mouth_half_w" }) |f| @field(sp, f) *= hds;
    sp.head_w *= hds * cw;
    sp.eye_x *= hds * cw;
    sp.eye_half_w *= hds * (0.5 + 0.5 * cw);
    sp.height = sp.y_chin + sp.head_h;
    sp.jaw_taper = cl(sp.jaw_taper * p.bone.jaw_width, 0.52, 1.15);

    const ar = cl(p.global.arm_ratio, 0.85, 1.18);
    sp.upper_arm_len *= ar;
    sp.forearm_len *= ar;
    sp.hand_len *= (0.55 + 0.45 * ar);
    sp.arm_a_pose_deg = cl(p.global.arm_a_pose_deg, 10.0, 48.0);

    const rd = cl(p.bone.ribcage_depth, 0.75, 1.35);
    sp.shoulder_x *= cl(p.bone.shoulder_width, 0.75, 1.35);
    sp.chest_rx *= cl(p.bone.ribcage_width, 0.75, 1.35);
    sp.chest_rz *= rd;
    sp.waist_rz *= (0.45 + 0.55 * rd);
    sp.bust_sep_x = sp.chest_rx * 0.49;

    const pw = cl(p.bone.pelvis_width, 0.75, 1.35);
    sp.hip_rx *= pw;
    sp.hip_x *= pw;
    sp.waist_rx *= (0.65 + 0.35 * (0.5 * p.bone.ribcage_width + 0.5 * pw));
    sp.pelvis_tilt_deg = p.bone.pelvis_tilt_deg;
    sp.lumbar_curve *= cl(p.bone.spine_lordosis, 0.35, 1.85);
    sp.clavicle_prominence *= cl(p.bone.clavicle_curve, 0.35, 1.85);

    const jf = cl(p.bone.joint_flare, 0.75, 1.40);
    const rob = cl(p.bone.robustness, 0.65, 1.50);
    sp.knee_r *= jf * (0.70 + 0.30 * rob);
    sp.ankle_rx *= jf * (0.72 + 0.28 * rob);
    sp.ankle_rz *= jf * (0.75 + 0.25 * rob);
    const nk = (0.72 + 0.28 * rob) * (0.75 + 0.25 * p.muscle.region_head_neck);
    sp.neck_rx *= nk;
    sp.neck_rz *= nk;

    sp.bust_protrusion *= cl(p.fat.mammary, 0.0, 2.0) * (0.15 + 0.85 * p.fat.gynoid_bias);
    sp.skin_tightness = cl(p.skin.tightness, 0.0, 1.0);
    sp.skin_laxity = cl(p.skin.laxity, 0.0, 1.0);
    sp.skin_bend_stiffness = cl(p.skin.bend_stiffness, 0.12, 0.95);
    sp.include_hair = p.skin.include_hair;
    sp.style_mode = p.skin.style_mode;
    sp.bone_params = p.bone;
    sp.muscle_params = p.muscle;
    sp.fat_params = p.fat;
    return sp;
}

pub const LandmarkAtlas = struct {
    sp: CharSpec,
    bind_joints: [spec.bone_count]Vec3,
    skin_mats: [spec.bone_count]Mat4,
    y_shift: f32 = 0,

    pub fn init(sp: CharSpec, pr: pose_mod.PoseResult, y_shift: f32) LandmarkAtlas {
        return .{ .sp = sp, .bind_joints = sp.joints(), .skin_mats = pr.skin_mats, .y_shift = y_shift };
    }
    pub fn pt(self: *const LandmarkAtlas, b: Bone, bind_pos: Vec3) Vec3 {
        const h = self.skin_mats[@backingInt(b)].apply(bind_pos);
        return Vec3.init(h[0], h[1] + self.y_shift, h[2]);
    }
    pub fn pt2(self: *const LandmarkAtlas, b0: Bone, w0: f32, b1: Bone, w1: f32, bind_pos: Vec3) Vec3 {
        const s = w0 + w1;
        return self.pt(b0, bind_pos).mul(w0 / s).add(self.pt(b1, bind_pos).mul(w1 / s));
    }
    pub fn landmarkBind(self: *const LandmarkAtlas, kind: Landmark, side: f32) struct { b: Bone, p: Vec3 } {
        const sp = self.sp;
        const j = self.bind_joints;
        const bs: [7]Bone = if (side > 0) .{ .clavicle_l, .upper_arm_l, .forearm_l, .hand_l, .thigh_l, .shin_l, .foot_l } else .{ .clavicle_r, .upper_arm_r, .forearm_r, .hand_r, .thigh_r, .shin_r, .foot_r };
        const sh = j[@backingInt(bs[1])];
        const el = j[@backingInt(bs[2])];
        const wr = j[@backingInt(bs[3])];
        const hip = j[@backingInt(bs[4])];
        const kn = j[@backingInt(bs[5])];
        const an = j[@backingInt(bs[6])];
        const u_dir = el.sub(sh).norm();
        const f_dir = wr.sub(el).norm();
        const t_dir = kn.sub(hip).norm();
        const s_dir = an.sub(kn).norm();
        const cy = sp.headCenterY();
        const k_lm = sp.height / 1.629;
        const v3 = Vec3.init;

        return switch (kind) {
            .skull_crown => .{ .b = .head, .p = v3(0, sp.yCrown() - 0.008, -0.002) },
            .occiput => .{ .b = .head, .p = v3(0, cy - 0.015, -sp.head_d * 0.44) },
            .mastoid => .{ .b = .head, .p = v3(side * sp.head_w * 0.34, sp.y_chin + 0.032, -0.022) },
            .zygoma => .{ .b = .head, .p = v3(side * sp.head_w * 0.42, sp.yEye() - 0.014, sp.head_d * 0.28) },
            .gonion => .{ .b = .head, .p = v3(side * sp.head_w * 0.32, sp.y_chin + 0.028, 0.010) },
            .menton => .{ .b = .head, .p = v3(0, sp.y_chin + 0.007, sp.head_d * 0.36) },
            .c7_spinous => .{ .b = .neck, .p = v3(0, sp.y_clavicle + 0.036 * k_lm, -sp.chest_rz * 0.56) },
            .manubrium => .{ .b = .chest, .p = v3(0, sp.y_clavicle - 0.008 * k_lm, sp.sternumTopZ() + 0.003 * k_lm) },
            .sternal_mid => .{ .b = .chest, .p = v3(0, sp.y_bust + 0.005, sp.chest_rz * 0.86) },
            .xiphoid => .{ .b = .spine_mid, .p = v3(0, sp.y_underbust + 0.008, sp.chest_rz * 0.82) },
            .t6_spinous => .{ .b = .chest, .p = v3(0, sp.y_bust + 0.015, -sp.chest_rz * 0.86) },
            .t12_spinous => .{ .b = .spine_mid, .p = v3(0, sp.y_waist + 0.042, -sp.waist_rz * 0.85) },
            .l3_spinous => .{ .b = .spine_low, .p = v3(0, sp.y_waist - 0.010, -sp.waist_rz * 0.65) },
            .sacrum_mid => .{ .b = .pelvis, .p = v3(0, sp.y_hip_wide + 0.025, -sp.hip_rz_back * 0.56) },
            .clavicle_med => .{ .b = .chest, .p = v3(side * (0.0175 + 0.0025 * sp.sex) * k_lm, sp.y_clavicle - 0.001 * k_lm, sp.sternumTopZ()) },
            .acromion => .{ .b = bs[0], .p = v3(side * (sp.shoulder_x + (0.011 + 0.003 * sp.sex) * k_lm), sp.y_clavicle + lerp(0.009, 0.013, sp.sex) * k_lm * (1.0 - 0.45 * sp.stylize_anime), sh.z - 0.004 * k_lm) },
            .scapula_med_top => .{ .b = .chest, .p = v3(side * (0.044 + 0.008 * sp.sex) * k_lm, sp.y_clavicle + 0.006 * k_lm, -sp.chest_rz * 0.68) },
            .scapula_inf => .{ .b = .chest, .p = v3(side * (0.056 + 0.010 * sp.sex) * k_lm, sp.y_underbust + 0.036 * k_lm, -sp.chest_rz * 0.85) },
            .iliac_crest => .{ .b = .pelvis, .p = v3(side * sp.hip_rx * 0.74, sp.y_iliac, 0) },
            .asis => .{ .b = .pelvis, .p = v3(side * sp.hip_rx * 0.62, sp.y_iliac - 0.012, sp.hip_rz_front * 0.68) },
            .psis => .{ .b = .pelvis, .p = v3(side * 0.040, sp.y_iliac - 0.018, -sp.hip_rz_back * 0.60) },
            .pubic_symphysis => .{ .b = .pelvis, .p = v3(0, sp.y_crotch + 0.032, sp.hip_rz_front * 0.62) },
            .ischial_tub => .{ .b = .pelvis, .p = v3(side * 0.050, sp.y_crotch + 0.018, -0.028) },
            .greater_troch => .{ .b = bs[4], .p = v3(side * (sp.hip_rx * 0.80), sp.y_hip_joint + 0.005, -0.004) },
            .humerus_head => .{ .b = bs[1], .p = sh },
            .deltoid_tub => .{ .b = bs[1], .p = sh.add(u_dir.mul(sp.upper_arm_len * 0.44)).add(v3(side * 0.014, 0, 0.002)) },
            .bicipital_groove => .{ .b = bs[1], .p = sh.add(u_dir.mul(sp.upper_arm_len * 0.22)).add(v3(0, 0, 0.014)) },
            .lat_epicondyle => .{ .b = bs[1], .p = el.add(v3(side * 0.022, 0.006, -0.002)) },
            .med_epicondyle => .{ .b = bs[1], .p = el.add(v3(-side * 0.022, 0.004, -0.002)) },
            .olecranon => .{ .b = bs[2], .p = el.add(v3(0, 0, -0.022)) },
            .radial_tub => .{ .b = bs[2], .p = el.add(f_dir.mul(0.035)).add(v3(0, 0, 0.012)) },
            .radial_styloid => .{ .b = bs[2], .p = wr.add(v3(side * 0.004, 0, 0.018)) },
            .ulnar_styloid => .{ .b = bs[2], .p = wr.add(v3(side * 0.004, 0, -0.018)) },
            .femur_lat_condyle => .{ .b = bs[4], .p = kn.add(v3(side * 0.030, 0.012, -0.004)) },
            .femur_med_condyle => .{ .b = bs[4], .p = kn.add(v3(-side * 0.030, 0.012, -0.004)) },
            .patella => .{ .b = bs[5], .p = kn.add(v3(0, 0.004, sp.knee_r * 0.64)) },
            .tibial_tub => .{ .b = bs[5], .p = kn.add(s_dir.mul(0.042)).add(v3(0, 0, sp.knee_r * 0.64)) },
            .fibula_head => .{ .b = bs[5], .p = kn.add(s_dir.mul(0.036)).add(v3(side * 0.032, 0, -0.012)) },
            .med_malleolus => .{ .b = bs[5], .p = an.add(v3(-side * sp.ankle_rx * 0.85, 0.006, 0.004)) },
            .lat_malleolus => .{ .b = bs[5], .p = an.add(v3(side * sp.ankle_rx * 0.88, -0.004, -0.004)) },
            .calcaneus => .{ .b = bs[6], .p = v3(an.x, 0.022, an.z - (0.032 - 0.012 * sp.stylize_anime)) },
            .foot_ball => .{ .b = bs[6], .p = v3(an.x, 0.014, an.z + sp.foot_len * 0.62) },
            .mid_femur => .{ .b = bs[4], .p = hip.add(t_dir.mul(kn.sub(hip).dot(t_dir) * 0.5)) },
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

pub const Landmark = enum { skull_crown, occiput, mastoid, zygoma, gonion, menton, c7_spinous, manubrium, sternal_mid, xiphoid, t6_spinous, t12_spinous, l3_spinous, sacrum_mid, clavicle_med, acromion, scapula_med_top, scapula_inf, iliac_crest, asis, psis, pubic_symphysis, ischial_tub, greater_troch, humerus_head, deltoid_tub, bicipital_groove, lat_epicondyle, med_epicondyle, olecranon, radial_tub, radial_styloid, ulnar_styloid, femur_lat_condyle, femur_med_condyle, patella, tibial_tub, fibula_head, med_malleolus, lat_malleolus, calcaneus, foot_ball, mid_femur };
