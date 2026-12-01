//! First-principles anatomical & stylized character specification.
//! Coordinate system: +Y up (sole = 0.0), +Z forward, +X character's left, physical meters.
const std = @import("std");
const math = @import("ui_kit").math;
pub const params = @import("params.zig");
pub const Vec2 = math.Vec2;
pub const Vec3 = math.Vec3;

pub const Region = enum(u8) {
    body_skin = 0,
    face_skin = 1,
    lip = 2,
    eye_sclera = 3,
    eye_iris = 4,
    eyelash = 5,
    eyebrow = 6,
    hair = 7,
    cloth_pri = 8,
    cloth_sec = 9,
    cloth_drk = 10,
    gold = 11,
    stage = 12,
    bone = 13,
    muscle = 14,
    tendon = 15,
    fat = 16,
    vessel = 17,
};

pub const Bone = enum(u8) {
    pelvis = 0,
    spine_low = 1,
    spine_mid = 2,
    chest = 3,
    neck = 4,
    head = 5,
    clavicle_l = 6,
    upper_arm_l = 7,
    forearm_l = 8,
    hand_l = 9,
    clavicle_r = 10,
    upper_arm_r = 11,
    forearm_r = 12,
    hand_r = 13,
    thigh_l = 14,
    shin_l = 15,
    foot_l = 16,
    thigh_r = 17,
    shin_r = 18,
    foot_r = 19,
};
pub const bone_count = std.enums.values(Bone).len;

/// 10 disjoint anatomical parts for part-isolated exact triangle BVH contact barriers.
/// Prevents armpit / inner-thigh / wrist-vs-thigh cross-limb tunneling while eliminating all `skip` blind spots!
pub const AnatPart = enum(u8) {
    torso = 0,
    head_neck = 1,
    arm_l = 2,
    hand_l = 3,
    arm_r = 4,
    hand_r = 5,
    leg_l = 6,
    foot_l = 7,
    leg_r = 8,
    foot_r = 9,
};
pub const anat_part_count = std.enums.values(AnatPart).len;

pub inline fn partBit(p: AnatPart) u16 {
    return @as(u16, 1) << @as(u4, @intCast(@intFromEnum(p)));
}

pub fn boneToPart(b: Bone) AnatPart {
    return switch (b) {
        .pelvis, .spine_low, .spine_mid, .chest, .clavicle_l, .clavicle_r => .torso,
        .neck, .head => .head_neck,
        .upper_arm_l, .forearm_l => .arm_l,
        .hand_l => .hand_l,
        .upper_arm_r, .forearm_r => .arm_r,
        .hand_r => .hand_r,
        .thigh_l, .shin_l => .leg_l,
        .foot_l => .foot_l,
        .thigh_r, .shin_r => .leg_r,
        .foot_r => .foot_r,
    };
}

pub const StyleMode = params.StyleMode;

pub const CharSpec = struct {
    name: []const u8 = "anime_teen_base",
    style_mode: StyleMode = .anime_base,
    /// Full structured procedural parameter blocks (carried alongside derived ANSUR II metrics).
    bone_params: params.BoneParams = .{},
    muscle_params: params.MuscleParams = .{},
    fat_params: params.FatParams = .{},

    // --- First-Principles Biological & Stylization Parameters (ANSUR II driven) ---
    /// 0.0 = ANSUR II Adult Female baseline, 1.0 = ANSUR II Adult Male baseline
    sex: f32 = 0.0,
    /// 0.0 = 100% Real Medical ANSUR II Proportions, 1.0 = Stylized Anime 3-Render-2 Proportions
    stylize_anime: f32 = 1.0,
    /// Physiological muscle cross-section hypertrophy scale (0.7 slender .. 1.0 normal .. 1.45 athletic)
    muscle_mass: f32 = 0.88,
    /// Subcutaneous body fat percentage (0.08 lean/vascular .. 0.22 healthy female .. 0.36 soft plump)
    body_fat_pct: f32 = 0.20,
    /// Elastic skin membrane pre-tension & fascia adhesion (0.1 loose draped .. 0.6 youthful taut .. 1.0 vacuum athletic)
    skin_tightness: f32 = 0.62,
    /// Dermal elastosis & gravity drape (0.0 youthful collagen .. 1.0 aged lax skin with gravity slide & folds)
    skin_laxity: f32 = 0.0,
    /// Dermal bending resistance (0.15 fine micro-folds/wrinkles .. 0.55 natural dermis .. 0.90 broad smooth cel planes)
    skin_bend_stiffness: f32 = 0.78,
    /// Include hair & layered anime eyes (true for anime mode, optional for medical anatomy view)
    include_hair: bool = true,

    // --- Macro Proportions (Stylized Anime Teen Female ~6.5 heads, 1.56-1.58m) ---
    height: f32 = 1.56,
    head_h: f32 = 0.258, // chin to skull crown (~1/6.05 of height, youthful anime scale)
    head_w: f32 = 0.178, // softer rounded anime cheek width
    head_d: f32 = 0.194, // front-to-back cranial depth

    // Vertical anatomical landmarks (in meters from ground y = 0)
    y_ankle: f32 = 0.072,
    y_calf_peak: f32 = 0.305,
    y_knee: f32 = 0.435,
    y_crotch: f32 = 0.748,
    y_hip_joint: f32 = 0.805,
    y_hip_wide: f32 = 0.790,
    y_iliac: f32 = 0.865,
    y_waist: f32 = 0.950,
    y_underbust: f32 = 1.032,
    y_bust: f32 = 1.098,
    y_axilla: f32 = 1.156,
    y_shoulder: f32 = 1.200,
    y_clavicle: f32 = 1.226,
    y_neck_base: f32 = 1.258,
    y_chin: f32 = 1.304,

    // Horizontal half-widths & depths (meters)
    neck_rx: f32 = 0.040,
    neck_rz: f32 = 0.043,
    shoulder_x: f32 = 0.128, // graceful delicate anime shoulders matching Yoimiya
    chest_rx: f32 = 0.112,
    chest_rz: f32 = 0.084,
    waist_rx: f32 = 0.084,
    waist_rz: f32 = 0.068,
    hip_rx: f32 = 0.140,
    hip_rz_front: f32 = 0.084,
    hip_rz_back: f32 = 0.098, // smooth natural gluteal curve (no harsh shelf)

    // Soft-tissue & anatomical sculpture parameters
    bust_protrusion: f32 = 0.038,
    bust_sep_x: f32 = 0.054,
    bust_drop: f32 = 0.011,
    clavicle_prominence: f32 = 0.0045,
    lumbar_curve: f32 = 0.018,
    pelvis_tilt_deg: f32 = 6.0,
    thigh_rx: f32 = 0.064,
    thigh_rz: f32 = 0.068,
    knee_r: f32 = 0.042,
    calf_rx: f32 = 0.045,
    calf_rz: f32 = 0.047,
    ankle_rx: f32 = 0.026,
    ankle_rz: f32 = 0.031,

    // Limb lengths & natural A-pose angle
    arm_a_pose_deg: f32 = 21.0,
    upper_arm_len: f32 = 0.238,
    forearm_len: f32 = 0.212,
    hand_len: f32 = 0.134,
    hip_x: f32 = 0.072,
    foot_len: f32 = 0.165,

    // --- Cephalometric Anime Face Landmarks (Yoimiya-matched big expressive eyes!) ---
    eye_y_frac: f32 = 0.398,
    eye_x: f32 = 0.0345,
    eye_half_w: f32 = 0.0252,
    eye_half_h: f32 = 0.0182,
    eye_tilt: f32 = 0.08,
    nose_y_frac: f32 = 0.268,
    nose_protrusion: f32 = 0.0245, // crisp adorable upturned anime nose in 90-deg profile
    nose_upturn: f32 = 0.0042,
    mouth_y_frac: f32 = 0.148,
    mouth_half_w: f32 = 0.0170,
    chin_z_bias: f32 = 0.011,
    cheek_fullness: f32 = 0.0115,
    jaw_taper: f32 = 0.76,

    // --- Linear-space Palette (Yoimiya-inspired warm sunlit Genshin colors) ---
    skin_color: [3]f32 = .{ 0.97, 0.77, 0.67 },
    face_color: [3]f32 = .{ 0.99, 0.80, 0.71 },
    lip_color: [3]f32 = .{ 0.84, 0.36, 0.35 },
    hair_color: [3]f32 = .{ 0.90, 0.56, 0.26 }, // rich warm sunlit honey-blonde (linear!)
    lash_color: [3]f32 = .{ 0.07, 0.030, 0.024 }, // bold deep warm espresso-brown
    brow_color: [3]f32 = .{ 0.36, 0.18, 0.09 },
    cloth_pri: [3]f32 = .{ 0.76, 0.11, 0.09 }, // vibrant Yoimiya vermilion crimson
    cloth_sec: [3]f32 = .{ 0.94, 0.90, 0.86 }, // warm sarashi ivory
    cloth_drk: [3]f32 = .{ 0.08, 0.06, 0.10 }, // obsidian indigo
    gold_color: [3]f32 = .{ 0.90, 0.62, 0.15 },

    pub fn headCenterY(self: CharSpec) f32 {
        return self.y_chin + self.head_h * 0.5;
    }
    pub fn yCrown(self: CharSpec) f32 {
        return self.y_chin + self.head_h;
    }
    pub fn yEye(self: CharSpec) f32 {
        return self.y_chin + self.head_h * self.eye_y_frac;
    }
    pub fn yNose(self: CharSpec) f32 {
        return self.y_chin + self.head_h * self.nose_y_frac;
    }
    pub fn yMouth(self: CharSpec) f32 {
        return self.y_chin + self.head_h * self.mouth_y_frac;
    }

    /// Single-source manubrium top / clavicle sternal-end Z: T1 body + thoracic inlet depth
    /// (inlet AP ~5.0-5.8cm + T1 half-body + manubrium; notch sits ~7.6cm F / ~8.4cm M ahead of T1 body).
    pub fn sternumTopZ(self: CharSpec) f32 {
        const k = self.height / 1.629;
        const z_t1 = (-0.027 + 0.007 * self.stylize_anime) * k; // mirrors thorax.zig `z_t1`
        const depth_k = std.math.clamp(self.bone_params.ribcage_depth, 0.75, 1.35);
        const inlet = (0.0710 + 0.0090 * self.sex) * k * (1.0 - 0.12 * self.stylize_anime) * depth_k;
        return z_t1 + inlet;
    }

    pub fn regionColor(self: CharSpec, r: Region) [3]f32 {
        return switch (r) {
            .body_skin => self.skin_color,
            .face_skin => self.face_color,
            .lip => self.lip_color,
            .eye_sclera => .{ 0.98, 0.97, 0.99 },
            .eye_iris => .{ 0.95, 0.62, 0.18 },
            .eyelash => self.lash_color,
            .eyebrow => self.brow_color,
            .hair => self.hair_color,
            .cloth_pri => self.cloth_pri,
            .cloth_sec => self.cloth_sec,
            .cloth_drk => self.cloth_drk,
            .gold => self.gold_color,
            .stage => .{ 0.82, 0.84, 0.88 },
            .bone => .{ 0.84, 0.78, 0.65 }, // warm cortical ivory bone
            .muscle => .{ 0.40, 0.068, 0.062 }, // classical écorché desaturated deep crimson
            .tendon => .{ 0.86, 0.83, 0.78 }, // warm pearlescent silver-ivory collagen tendon / aponeurosis
            .fat => .{ 0.90, 0.72, 0.30 }, // warm golden-amber adipose tissue
            .vessel => .{ 0.09, 0.24, 0.56 }, // superficial venous cobalt blue
        };
    }

    /// Computes canonical skeletal joint world positions in bind A-pose.
    pub fn joints(self: CharSpec) [bone_count]Vec3 {
        var j: [bone_count]Vec3 = @splat(.{});
        const a = self.arm_a_pose_deg * std.math.pi / 180.0;
        const sa = @sin(a);
        const ca = @cos(a);

        const k_j = self.height / 1.629;
        j[@intFromEnum(Bone.pelvis)] = Vec3.init(0, self.y_hip_joint, 0.0);
        j[@intFromEnum(Bone.spine_low)] = Vec3.init(0, self.y_waist, -0.012 * k_j);
        j[@intFromEnum(Bone.spine_mid)] = Vec3.init(0, self.y_underbust, -0.018 * k_j);
        j[@intFromEnum(Bone.chest)] = Vec3.init(0, self.y_axilla, -0.012 * k_j);
        j[@intFromEnum(Bone.neck)] = Vec3.init(0, self.y_clavicle + 0.030 * k_j, -0.024 * k_j);
        j[@intFromEnum(Bone.head)] = Vec3.init(0, self.y_chin + self.head_h * 0.225, -0.022 * k_j);

        // Left (+X) and Right (-X) arms in graceful downward A-pose (aligned on true lateral plumb line!)
        for ([2]f32{ 1.0, -1.0 }) |side| {
            const clav: usize = if (side > 0) @intFromEnum(Bone.clavicle_l) else @intFromEnum(Bone.clavicle_r);
            const uarm: usize = if (side > 0) @intFromEnum(Bone.upper_arm_l) else @intFromEnum(Bone.upper_arm_r);
            const farm: usize = if (side > 0) @intFromEnum(Bone.forearm_l) else @intFromEnum(Bone.forearm_r);
            const hand: usize = if (side > 0) @intFromEnum(Bone.hand_l) else @intFromEnum(Bone.hand_r);

            const sh = Vec3.init(side * self.shoulder_x, self.y_shoulder, -0.020 * k_j);
            const el = Vec3.init(sh.x + side * sa * self.upper_arm_len, sh.y - ca * self.upper_arm_len, sh.z - 0.012 * k_j);
            const wr = Vec3.init(el.x + side * sa * self.forearm_len * 0.92, el.y - ca * self.forearm_len * 1.02, el.z + 0.026 * k_j);
            // Anchor clavicle bone rotation strictly at the anatomical Sternoclavicular (SC) joint!
            j[clav] = Vec3.init(side * (0.0175 + 0.0025 * self.sex) * k_j, self.y_clavicle - 0.001 * k_j, self.sternumTopZ());
            j[uarm] = sh;
            j[farm] = el;
            j[hand] = wr;
        }

        // Left (+X) and Right (-X) legs
        for ([2]f32{ 1.0, -1.0 }) |side| {
            const th: usize = if (side > 0) @intFromEnum(Bone.thigh_l) else @intFromEnum(Bone.thigh_r);
            const sh: usize = if (side > 0) @intFromEnum(Bone.shin_l) else @intFromEnum(Bone.shin_r);
            const ft: usize = if (side > 0) @intFromEnum(Bone.foot_l) else @intFromEnum(Bone.foot_r);
            j[th] = Vec3.init(side * self.hip_x, self.y_hip_joint, 0.0);
            j[sh] = Vec3.init(side * (self.hip_x * 0.90), self.y_knee, 0.008);
            j[ft] = Vec3.init(side * (self.hip_x * 0.86), self.y_ankle, -0.010);
        }
        return j;
    }

    pub const bone_parent = [bone_count]u8{
        0, // pelvis
        0, // spine_low
        1, // spine_mid
        2, // chest
        3, // neck
        4, // head
        3, // clavicle_l
        6, // upper_arm_l
        7, // forearm_l
        8, // hand_l
        3, // clavicle_r
        10, // upper_arm_r
        11, // forearm_r
        12, // hand_r
        0, // thigh_l
        14, // shin_l
        15, // foot_l
        0, // thigh_r
        17, // shin_r
        18, // foot_r
    };
};

pub const anime_preset: CharSpec = .{};
