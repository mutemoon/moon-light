//! Single Source of Truth for ALL procedural anatomy sculpting parameters in Moon Studio.
//! Strictly layered to mirror causal dependencies:
//!   GlobalParams -> BoneParams (L1) -> MuscleParams (L2) -> FatParams (L3) -> SkinParams (L5)
//! Also provides `diffStage()` so interactive parameter edits rebuild ONLY the affected downstream stages!
const std = @import("std");

pub const StyleMode = enum(u8) {
    anatomy_pure = 0,
    anatomy_study = 1,
    anime_base = 2,
};

pub const PresetId = enum(u8) {
    anime_teen = 0,
    real_female = 1,
    real_male = 2,
    high_fat = 3,
    elder_lax = 4,
    real_child = 5,
    anime_male = 6,
    anime_petite = 7,

    pub fn label(self: PresetId) []const u8 {
        return switch (self) {
            .anime_teen => "二次元少女",
            .real_female => "真实女性",
            .real_male => "健美男性",
            .high_fat => "高体脂体态",
            .elder_lax => "老年松弛",
            .real_child => "写实儿童",
            .anime_male => "二次元成男",
            .anime_petite => "二次元萝莉",
        };
    }

    pub fn specName(self: PresetId) []const u8 {
        return switch (self) {
            .anime_teen => "anime_female_stylized",
            .real_female => "ansur2_female_real",
            .real_male => "ansur2_male_real",
            .high_fat => "ansur2_high_fat",
            .elder_lax => "ansur2_elder_lax",
            .real_child => "ansur2_child_real",
            .anime_male => "anime_male_stylized",
            .anime_petite => "anime_petite_stylized",
        };
    }

    pub fn parseCli(name: []const u8) ?PresetId {
        if (std.mem.eql(u8, name, "anime") or std.mem.eql(u8, name, "anime_teen") or std.mem.eql(u8, name, "genshin")) return .anime_teen;
        if (std.mem.eql(u8, name, "female") or std.mem.eql(u8, name, "real_female")) return .real_female;
        if (std.mem.eql(u8, name, "male") or std.mem.eql(u8, name, "real_male")) return .real_male;
        if (std.mem.eql(u8, name, "high_fat") or std.mem.eql(u8, name, "fat")) return .high_fat;
        if (std.mem.eql(u8, name, "elder") or std.mem.eql(u8, name, "elder_lax")) return .elder_lax;
        if (std.mem.eql(u8, name, "child") or std.mem.eql(u8, name, "real_child")) return .real_child;
        if (std.mem.eql(u8, name, "anime_male")) return .anime_male;
        if (std.mem.eql(u8, name, "anime_petite") or std.mem.eql(u8, name, "petite") or std.mem.eql(u8, name, "loli")) return .anime_petite;
        return null;
    }
};

/// Earliest pipeline stage invalidated by a parameter edit (ordered by causal depth).
pub const DirtyStage = enum(u8) {
    none = 0,
    render_only = 1,
    skin = 2,
    fat = 3,
    muscle = 4,
    bone = 5,
};

pub const GlobalParams = struct {
    /// 0.0 = ANSUR II Female baseline, 1.0 = ANSUR II Male baseline
    sex: f32 = 0.0,
    /// 0.0 = 100% Real Medical ANSUR II, 1.0 = Stylized Anime 3-Render-2
    stylize_anime: f32 = 1.0,
    /// Stature multiplier on top of preset height (0.85..1.20)
    height_scale: f32 = 1.0,
    /// Cranial height/size multiplier (0.80..1.28)
    head_scale: f32 = 1.0,
    /// Lower limb length proportion multiplier (0.85..1.18)
    leg_ratio: f32 = 1.0,
    /// Upper limb length proportion multiplier (0.85..1.18)
    arm_ratio: f32 = 1.0,
    /// Bind A-pose abduction angle in degrees (10..48)
    arm_a_pose_deg: f32 = 21.0,
};

pub const BoneParams = struct {
    /// Global cortical bone thickness / skeletal robustness multiplier (0.65..1.50)
    robustness: f32 = 1.0,
    /// Biacromial / shoulder-girdle breadth multiplier (0.75..1.35)
    shoulder_width: f32 = 1.0,
    /// Thoracic ribcage lateral width multiplier (0.75..1.35)
    ribcage_width: f32 = 1.0,
    /// Thoracic ribcage anteroposterior depth multiplier (0.75..1.35)
    ribcage_depth: f32 = 1.0,
    /// Pelvic iliac wing breadth & hip-joint spacing multiplier (0.75..1.35)
    pelvis_width: f32 = 1.0,
    /// Anterior pelvic tilt in degrees (-5..20)
    pelvis_tilt_deg: f32 = 6.0,
    /// Spinal lumbar lordosis S-curve amplitude multiplier (0.35..1.85)
    spine_lordosis: f32 = 1.0,
    /// Clavicle S-arch curvature & anterior prominence multiplier (0.35..1.85)
    clavicle_curve: f32 = 1.0,
    /// Cranium lateral width multiplier (0.80..1.25)
    cranium_width: f32 = 1.0,
    /// Mandibular gonial breadth / jaw width multiplier (0.70..1.30)
    jaw_width: f32 = 1.0,
    /// Cervical spine length multiplier (0.72..1.35)
    neck_length: f32 = 1.0,
    /// Resting forward inclination of the cervical column about C7-T1 in degrees (0..18); the head
    /// counter-rotates so the gaze stays level (ear ~1.5-2cm ahead of acromion at the default).
    neck_incline_deg: f32 = 9.0,
    /// Articular epiphysis / condyle / malleolus / trochanter flare multiplier (0.75..1.40)
    joint_flare: f32 = 1.0,
};

pub const MuscleParams = struct {
    /// Global physiological muscle cross-section (PCSA) hypertrophy scale (0.45..1.75)
    mass: f32 = 0.72,
    /// Outward free-surface belly projection multiplier (0.50..1.65)
    belly_bulge: f32 = 1.0,
    /// Transverse belly width multiplier (0.65..1.45)
    belly_width: f32 = 1.0,
    /// Muscular striation / facet squareness & intermuscular groove depth (0.0..1.0)
    definition: f32 = 0.50,
    /// Myotendinous junction shift (-0.14 longer belly .. +0.16 longer pearlescent tendon)
    tendon_bias: f32 = 0.0,
    /// Collagen tendon cross-section multiplier on top of bone-locked diameter (0.65..1.45)
    tendon_scale: f32 = 1.0,
    /// Pennation & fascicle groove surface relief multiplier (0.0..2.0)
    fascicle_relief: f32 = 1.0,
    /// Mid-belly clearance when wrapping over convex bone cortex in millimeters (0.2..5.5)
    bone_clearance_mm: f32 = 1.6,
    /// Lock muscle origin/insertion endpoints onto L1 sculpted bone cortex via BVH
    snap_to_bone: bool = true,
    /// Regional hypertrophy multipliers (0.50..1.65)
    region_head_neck: f32 = 1.0,
    region_torso: f32 = 1.0,
    region_arm: f32 = 1.0,
    region_leg: f32 = 1.0,
};

pub const FatParams = struct {
    /// Subcutaneous body fat percentage (0.06..0.45)
    body_fat_pct: f32 = 0.21,
    /// Estrogenic gynoid vs android fat distribution (0.0 male-like .. 1.0 female-like)
    gynoid_bias: f32 = 1.0,
    /// Superficial fascia outward lift from L1+L2 outer surface in millimeters (0.0..12.0)
    surface_offset_mm: f32 = 2.0,
    /// Automatically seat every adipose pad onto newly sculpted L2 muscle + L1 bone outer surface via BVH!
    snap_to_muscle: bool = true,
    /// Lateral spread & softness of adipose depots (0.50..1.65)
    pad_softness: f32 = 1.0,
    /// Regional adipose depot thickness multipliers (0.0..2.0)
    buccal: f32 = 1.0,
    mammary: f32 = 1.0,
    abdominal: f32 = 1.0,
    gluteal: f32 = 1.0,
    limb: f32 = 1.0,
};

pub const SkinParams = struct {
    /// Elastic dermal pre-tension & fascia adhesion (0.0 loose .. 1.0 vacuum athletic)
    tightness: f32 = 0.54,
    /// Dermal elastosis & gravitational drape (0.0 youthful .. 1.0 aged lax)
    laxity: f32 = 0.0,
    /// Dermal bending stiffness (0.12 fine folds .. 0.95 broad smooth cel planes)
    bend_stiffness: f32 = 0.88,
    /// Include sculpted 3D guide-strand hair
    include_hair: bool = true,
    /// Surface blocking palette mode
    style_mode: StyleMode = .anime_base,
};

pub const AnatomyParams = struct {
    preset: PresetId = .anime_teen,
    global: GlobalParams = .{},
    bone: BoneParams = .{},
    muscle: MuscleParams = .{},
    fat: FatParams = .{},
    skin: SkinParams = .{},

    pub fn fromPreset(preset: PresetId) AnatomyParams {
        return switch (preset) {
            .anime_teen => .{
                .preset = .anime_teen,
                .global = .{ .sex = 0.0, .stylize_anime = 1.0 },
                .bone = .{},
                .muscle = .{ .mass = 0.72, .definition = 0.35 },
                .fat = .{ .body_fat_pct = 0.21, .gynoid_bias = 1.0 },
                .skin = .{ .tightness = 0.54, .laxity = 0.0, .bend_stiffness = 0.88, .include_hair = true, .style_mode = .anime_base },
            },
            .real_female => .{
                .preset = .real_female,
                .global = .{ .sex = 0.0, .stylize_anime = 0.0 },
                .bone = .{},
                .muscle = .{ .mass = 0.92, .definition = 0.48 },
                .fat = .{ .body_fat_pct = 0.21, .gynoid_bias = 1.0 },
                .skin = .{ .tightness = 0.64, .laxity = 0.0, .bend_stiffness = 0.62, .include_hair = false, .style_mode = .anatomy_pure },
            },
            .real_male => .{
                .preset = .real_male,
                .global = .{ .sex = 1.0, .stylize_anime = 0.0 },
                .bone = .{},
                .muscle = .{ .mass = 1.16, .definition = 0.78 },
                .fat = .{ .body_fat_pct = 0.095, .gynoid_bias = 0.0 },
                .skin = .{ .tightness = 0.86, .laxity = 0.0, .bend_stiffness = 0.44, .include_hair = false, .style_mode = .anatomy_pure },
            },
            .high_fat => .{
                .preset = .high_fat,
                .global = .{ .sex = 0.0, .stylize_anime = 0.0 },
                .bone = .{},
                .muscle = .{ .mass = 0.88, .definition = 0.30 },
                .fat = .{ .body_fat_pct = 0.36, .gynoid_bias = 0.95 },
                .skin = .{ .tightness = 0.28, .laxity = 0.16, .bend_stiffness = 0.86, .include_hair = false, .style_mode = .anatomy_pure },
            },
            .elder_lax => .{
                .preset = .elder_lax,
                .global = .{ .sex = 0.0, .stylize_anime = 0.0 },
                .bone = .{},
                .muscle = .{ .mass = 0.72, .definition = 0.42 },
                .fat = .{ .body_fat_pct = 0.20, .gynoid_bias = 0.85 },
                .skin = .{ .tightness = 0.10, .laxity = 0.92, .bend_stiffness = 0.16, .include_hair = false, .style_mode = .anatomy_pure },
            },
            .real_child => .{
                .preset = .real_child,
                .global = .{ .sex = 0.25, .stylize_anime = 0.0, .height_scale = 0.70, .head_scale = 1.28, .leg_ratio = 0.86 },
                .bone = .{ .robustness = 0.78, .shoulder_width = 0.88, .pelvis_width = 0.86, .neck_length = 0.86 },
                .muscle = .{ .mass = 0.62, .definition = 0.18 },
                .fat = .{ .body_fat_pct = 0.23, .gynoid_bias = 0.20, .buccal = 1.35, .mammary = 0.0, .abdominal = 1.15, .gluteal = 0.90, .limb = 1.10 },
                .skin = .{ .tightness = 0.48, .laxity = 0.0, .bend_stiffness = 0.80, .include_hair = false, .style_mode = .anatomy_pure },
            },
            .anime_male => .{
                .preset = .anime_male,
                .global = .{ .sex = 1.0, .stylize_anime = 1.0, .height_scale = 1.04, .leg_ratio = 1.05 },
                .bone = .{ .shoulder_width = 1.04, .pelvis_width = 0.96, .jaw_width = 0.92 },
                .muscle = .{ .mass = 0.96, .definition = 0.56 },
                .fat = .{ .body_fat_pct = 0.12, .gynoid_bias = 0.0, .mammary = 0.0 },
                .skin = .{ .tightness = 0.74, .laxity = 0.0, .bend_stiffness = 0.72, .include_hair = true, .style_mode = .anime_base },
            },
            .anime_petite => .{
                .preset = .anime_petite,
                .global = .{ .sex = 0.0, .stylize_anime = 1.0, .height_scale = 0.82, .head_scale = 1.22, .leg_ratio = 0.92 },
                .bone = .{ .robustness = 0.80, .shoulder_width = 0.88, .pelvis_width = 0.90, .neck_length = 0.92 },
                .muscle = .{ .mass = 0.60, .definition = 0.22 },
                .fat = .{ .body_fat_pct = 0.22, .gynoid_bias = 0.45, .buccal = 1.25, .mammary = 0.25 },
                .skin = .{ .tightness = 0.50, .laxity = 0.0, .bend_stiffness = 0.90, .include_hair = true, .style_mode = .anime_base },
            },
        };
    }

    pub fn eqlGlobal(a: GlobalParams, b: GlobalParams) bool {
        return std.meta.eql(a, b);
    }

    pub fn eqlBone(a: BoneParams, b: BoneParams) bool {
        return std.meta.eql(a, b);
    }

    pub fn eqlMuscle(a: MuscleParams, b: MuscleParams) bool {
        return std.meta.eql(a, b);
    }

    pub fn eqlFat(a: FatParams, b: FatParams) bool {
        return std.meta.eql(a, b);
    }

    pub fn eqlSkin(a: SkinParams, b: SkinParams) bool {
        return std.meta.eql(a, b);
    }

    /// Computes the exact minimum pipeline stage that must be rebuilt when transitioning from `prev` to `cur`.
    pub fn diffStage(prev: AnatomyParams, cur: AnatomyParams) DirtyStage {
        if (!eqlGlobal(prev.global, cur.global) or !eqlBone(prev.bone, cur.bone)) return .bone;
        // Note: skin.laxity drives geriatric muscle ptosis in L2 muscle_sculpt, so laxity shifts trigger .muscle!
        if (!eqlMuscle(prev.muscle, cur.muscle) or prev.skin.laxity != cur.skin.laxity) return .muscle;
        if (!eqlFat(prev.fat, cur.fat)) return .fat;
        if (!eqlSkin(prev.skin, cur.skin)) return .skin;
        return .none;
    }
};
