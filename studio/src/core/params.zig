const std = @import("std");

pub const StyleMode = enum(u8) { anatomy_pure = 0, anatomy_study = 1, anime_base = 2 };

pub const PresetId = enum(u8) {
    anime_teen = 0,
    real_female = 1,
    real_male = 2,
    high_fat = 3,
    elder_lax = 4,
    real_child = 5,
    anime_male = 6,
    anime_petite = 7,

    const Meta = struct { label: []const u8, spec: []const u8, aliases: []const []const u8 };
    const meta = [8]Meta{
        .{ .label = "二次元少女", .spec = "anime_female_stylized", .aliases = &.{ "anime", "anime_teen", "genshin" } },
        .{ .label = "真实女性", .spec = "ansur2_female_real", .aliases = &.{ "female", "real_female" } },
        .{ .label = "健美男性", .spec = "ansur2_male_real", .aliases = &.{ "male", "real_male" } },
        .{ .label = "高体脂体态", .spec = "ansur2_high_fat", .aliases = &.{ "high_fat", "fat" } },
        .{ .label = "老年松弛", .spec = "ansur2_elder_lax", .aliases = &.{ "elder", "elder_lax" } },
        .{ .label = "写实儿童", .spec = "ansur2_child_real", .aliases = &.{ "child", "real_child" } },
        .{ .label = "二次元成男", .spec = "anime_male_stylized", .aliases = &.{"anime_male"} },
        .{ .label = "二次元萝莉", .spec = "anime_petite_stylized", .aliases = &.{ "anime_petite", "petite", "loli" } },
    };

    pub fn label(self: PresetId) []const u8 {
        return meta[@backingInt(self)].label;
    }
    pub fn specName(self: PresetId) []const u8 {
        return meta[@backingInt(self)].spec;
    }
    pub fn parseCli(name: []const u8) ?PresetId {
        for (meta, 0..) |m, i| for (m.aliases) |al| if (std.mem.eql(u8, name, al)) return @fromBackingInt(@intCast(i));
        return null;
    }
};

pub const DirtyStage = enum(u8) { none = 0, render_only = 1, skin = 2, fat = 3, muscle = 4, bone = 5 };

pub const GlobalParams = struct { sex: f32 = 0.0, stylize_anime: f32 = 1.0, height_scale: f32 = 1.0, head_scale: f32 = 1.0, leg_ratio: f32 = 1.0, arm_ratio: f32 = 1.0, arm_a_pose_deg: f32 = 21.0 };
pub const BoneParams = struct { robustness: f32 = 1.0, shoulder_width: f32 = 1.0, ribcage_width: f32 = 1.0, ribcage_depth: f32 = 1.0, pelvis_width: f32 = 1.0, pelvis_tilt_deg: f32 = 6.0, spine_lordosis: f32 = 1.0, clavicle_curve: f32 = 1.0, cranium_width: f32 = 1.0, jaw_width: f32 = 1.0, neck_length: f32 = 1.0, neck_incline_deg: f32 = 9.0, joint_flare: f32 = 1.0 };
pub const MuscleParams = struct { mass: f32 = 0.72, belly_bulge: f32 = 1.0, belly_width: f32 = 1.0, definition: f32 = 0.50, tendon_bias: f32 = 0.0, tendon_scale: f32 = 1.0, fascicle_relief: f32 = 1.0, bone_clearance_mm: f32 = 1.6, snap_to_bone: bool = true, region_head_neck: f32 = 1.0, region_torso: f32 = 1.0, region_arm: f32 = 1.0, region_leg: f32 = 1.0 };
pub const FatParams = struct { body_fat_pct: f32 = 0.21, gynoid_bias: f32 = 1.0, surface_offset_mm: f32 = 2.0, snap_to_muscle: bool = true, pad_softness: f32 = 1.0, buccal: f32 = 1.0, mammary: f32 = 1.0, abdominal: f32 = 1.0, gluteal: f32 = 1.0, limb: f32 = 1.0 };
pub const SkinParams = struct { tightness: f32 = 0.54, laxity: f32 = 0.0, bend_stiffness: f32 = 0.88, include_hair: bool = true, style_mode: StyleMode = .anime_base };
pub const AnatomyParams = struct {
    preset: PresetId = .anime_teen,
    global: GlobalParams = .{},
    bone: BoneParams = .{},
    muscle: MuscleParams = .{},
    fat: FatParams = .{},
    skin: SkinParams = .{},

    const preset_table = [8]AnatomyParams{
        .{ .preset = .anime_teen, .global = .{ .sex = 0.0, .stylize_anime = 1.0 }, .muscle = .{ .mass = 0.72, .definition = 0.35 }, .fat = .{ .body_fat_pct = 0.21, .gynoid_bias = 1.0 }, .skin = .{ .tightness = 0.54, .laxity = 0.0, .bend_stiffness = 0.88, .include_hair = true, .style_mode = .anime_base } },
        .{ .preset = .real_female, .global = .{ .sex = 0.0, .stylize_anime = 0.0 }, .muscle = .{ .mass = 0.92, .definition = 0.48 }, .fat = .{ .body_fat_pct = 0.21, .gynoid_bias = 1.0 }, .skin = .{ .tightness = 0.64, .laxity = 0.0, .bend_stiffness = 0.62, .include_hair = false, .style_mode = .anatomy_pure } },
        .{ .preset = .real_male, .global = .{ .sex = 1.0, .stylize_anime = 0.0 }, .muscle = .{ .mass = 1.16, .definition = 0.78 }, .fat = .{ .body_fat_pct = 0.095, .gynoid_bias = 0.0 }, .skin = .{ .tightness = 0.86, .laxity = 0.0, .bend_stiffness = 0.44, .include_hair = false, .style_mode = .anatomy_pure } },
        .{ .preset = .high_fat, .global = .{ .sex = 0.0, .stylize_anime = 0.0 }, .muscle = .{ .mass = 0.88, .definition = 0.30 }, .fat = .{ .body_fat_pct = 0.36, .gynoid_bias = 0.95 }, .skin = .{ .tightness = 0.28, .laxity = 0.16, .bend_stiffness = 0.86, .include_hair = false, .style_mode = .anatomy_pure } },
        .{ .preset = .elder_lax, .global = .{ .sex = 0.0, .stylize_anime = 0.0 }, .muscle = .{ .mass = 0.72, .definition = 0.42 }, .fat = .{ .body_fat_pct = 0.20, .gynoid_bias = 0.85 }, .skin = .{ .tightness = 0.10, .laxity = 0.92, .bend_stiffness = 0.16, .include_hair = false, .style_mode = .anatomy_pure } },
        .{ .preset = .real_child, .global = .{ .sex = 0.25, .stylize_anime = 0.0, .height_scale = 0.70, .head_scale = 1.28, .leg_ratio = 0.86 }, .bone = .{ .robustness = 0.78, .shoulder_width = 0.88, .pelvis_width = 0.86, .neck_length = 0.86 }, .muscle = .{ .mass = 0.62, .definition = 0.18 }, .fat = .{ .body_fat_pct = 0.23, .gynoid_bias = 0.20, .buccal = 1.35, .mammary = 0.0, .abdominal = 1.15, .gluteal = 0.90, .limb = 1.10 }, .skin = .{ .tightness = 0.48, .laxity = 0.0, .bend_stiffness = 0.80, .include_hair = false, .style_mode = .anatomy_pure } },
        .{ .preset = .anime_male, .global = .{ .sex = 1.0, .stylize_anime = 1.0, .height_scale = 1.04, .leg_ratio = 1.05 }, .bone = .{ .shoulder_width = 1.04, .pelvis_width = 0.96, .jaw_width = 0.92 }, .muscle = .{ .mass = 0.96, .definition = 0.56 }, .fat = .{ .body_fat_pct = 0.12, .gynoid_bias = 0.0, .mammary = 0.0 }, .skin = .{ .tightness = 0.74, .laxity = 0.0, .bend_stiffness = 0.72, .include_hair = true, .style_mode = .anime_base } },
        .{ .preset = .anime_petite, .global = .{ .sex = 0.0, .stylize_anime = 1.0, .height_scale = 0.82, .head_scale = 1.22, .leg_ratio = 0.92 }, .bone = .{ .robustness = 0.80, .shoulder_width = 0.88, .pelvis_width = 0.90, .neck_length = 0.92 }, .muscle = .{ .mass = 0.60, .definition = 0.22 }, .fat = .{ .body_fat_pct = 0.22, .gynoid_bias = 0.45, .buccal = 1.25, .mammary = 0.25 }, .skin = .{ .tightness = 0.50, .laxity = 0.0, .bend_stiffness = 0.90, .include_hair = true, .style_mode = .anime_base } },
    };

    pub fn fromPreset(preset: PresetId) AnatomyParams {
        return preset_table[@backingInt(preset)];
    }

    pub fn diffStage(prev: AnatomyParams, cur: AnatomyParams) DirtyStage {
        if (!std.meta.eql(prev.global, cur.global) or !std.meta.eql(prev.bone, cur.bone)) return .bone;
        if (!std.meta.eql(prev.muscle, cur.muscle) or prev.skin.laxity != cur.skin.laxity) return .muscle;
        if (!std.meta.eql(prev.fat, cur.fat)) return .fat;
        if (!std.meta.eql(prev.skin, cur.skin)) return .skin;
        return .none;
    }
};

pub const CliOverrides = struct {
    mass: ?f32 = null,
    fat: ?f32 = null,
    sex: ?f32 = null,
    anime: ?f32 = null,
    height: ?f32 = null,
    head: ?f32 = null,
    laxity: ?f32 = null,

    pub fn parseFlag(self: *CliOverrides, a: []const u8) bool {
        inline for (.{ .{ "--mass=", "mass" }, .{ "--fat=", "fat" }, .{ "--sex=", "sex" }, .{ "--anime=", "anime" }, .{ "--height=", "height" }, .{ "--head=", "head" }, .{ "--laxity=", "laxity" } }) |f| {
            if (std.mem.startsWith(u8, a, f[0])) {
                @field(self, f[1]) = std.fmt.parseFloat(f32, a[f[0].len..]) catch null;
                return true;
            }
        }
        return false;
    }

    pub fn apply(self: CliOverrides, p: *AnatomyParams) void {
        if (self.mass) |v| p.muscle.mass = std.math.clamp(v, 0.45, 1.80);
        if (self.fat) |v| p.fat.body_fat_pct = std.math.clamp(v, 0.06, 0.45);
        if (self.sex) |v| p.global.sex = std.math.clamp(v, 0.0, 1.0);
        if (self.anime) |v| p.global.stylize_anime = std.math.clamp(v, 0.0, 1.0);
        if (self.height) |v| p.global.height_scale = std.math.clamp(v, 0.62, 1.25);
        if (self.head) |v| p.global.head_scale = std.math.clamp(v, 0.80, 1.45);
        if (self.laxity) |v| p.skin.laxity = std.math.clamp(v, 0.0, 1.0);
    }
};
