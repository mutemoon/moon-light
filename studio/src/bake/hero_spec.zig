//! Hero specifications for Moon Studio -> Game low-poly vertex-baked pipeline.
//! Zero dependencies on main game `src/`; enum indices are comptime-checked in `src/sculpt/main.zig`.
const std = @import("std");
const math = @import("ui_kit").math;
const params = @import("../core/params.zig");
const ansur = @import("../core/ansur2.zig");
const spec = @import("../core/spec.zig");
const Vec3 = math.Vec3;
const Mat4 = math.Mat4;

pub const HeroId = enum(u8) {
    warden = 0,
    ash = 1,
    aatrox = 2,
    riven = 3,
    fiora = 4,
    irelia = 5,
    camille = 6,
    darius = 7,
    mordekaiser = 8,
    volibear = 9,
    sett = 10,
};

pub const BodyArchetype = enum(u8) {
    body_female_slim = 0,
    body_female_robe = 1,
    body_female_armor = 2,
    body_male_agile = 3,
    body_male_robe = 4,
    body_male_heavy = 5,
    body_yordle = 6,
    body_beast = 7,
    body_floating = 8,
};

pub const ArchetypeProfile = struct {
    id: BodyArchetype,
    params: params.AnatomyParams,
    rig_height: f32,
    height: f32,
    pal: Palette,
};

/// Must match `src/style.zig` `Family` enum indices.
pub const Fam = struct {
    pub const gold: u8 = 2;
    pub const silk: u8 = 3;
    pub const glow: u8 = 5;
    pub const anime_skin: u8 = 11;
    pub const anime_hair: u8 = 12;
    pub const anime_cloth: u8 = 13;
    pub const anime_metal: u8 = 14;
    pub const anime_eye: u8 = 15;
};

/// Must match `src/style.zig` `Mat` enum indices (used by `metrics.zig` tiers).
pub const MatId = struct {
    pub const gold: u8 = 4;
    pub const silk_team: u8 = 5;
    pub const team_glow: u8 = 11;
    pub const anime_accent: u8 = 36; // style.Mat.glaze_amber (tier .accent)
    pub const anime_skin: u8 = 44;
    pub const anime_hair: u8 = 45;
    pub const anime_cloth: u8 = 46;
    pub const anime_cloth_team: u8 = 47;
    pub const anime_metal: u8 = 48;
    pub const anime_eye: u8 = 49;
    pub const anime_glow: u8 = 50;
};

/// Must match `src/skeleton.zig` `Bone` enum indices (0..34).
pub const GameBone = enum(u8) {
    hips = 0,
    spine = 1,
    chest = 2,
    neck = 3,
    head = 4,
    arm_l = 5,
    fore_l = 6,
    hand_l = 7,
    arm_r = 8,
    fore_r = 9,
    hand_r = 10,
    thigh_l = 11,
    shin_l = 12,
    foot_l = 13,
    thigh_r = 14,
    shin_r = 15,
    foot_r = 16,
    weapon = 17,
    offhand = 18,
    cape0 = 19,
    cape1 = 20,
    cape2 = 21,
    cape3 = 22,
    cape4 = 23,
    skirt_f = 24,
    skirt_b = 25,
    skirt_l = 26,
    skirt_r = 27,
    shell0 = 28,
    shell1 = 29,
    shell2 = 30,
    shell3 = 31,
    shell4 = 32,
    shell5 = 33,
    shell_r = 34,
    shell_l = 35,
};
pub const game_bone_count = std.enums.values(GameBone).len;

pub const BakeVertex = extern struct {
    p: [3]f32,
    n: [3]f32,
    color: [4]u8, // sRGB rgb + emissive
    mat: [4]u8, // metal, rough, ao, edge
    bones: [4]u8, // b0, b1, mat_id, fam_id
    weights: [4]u8, // w0, w1, 0, team_frac
};

pub const HairStyle = enum {
    martial_topknot,
    swordsman_ponytail,
    wild_long,
    shattered_bob,
    noble_chignon,
    ribbon_twin_long,
    silver_asym_cut,
    swept_war_mane,
    horned_kiln_crown,
    volibear_wild_mane,
    sett_crest,
};

pub const OutfitStyle = enum {
    heavy_warden,
    agile_ash,
    warlord_aatrox,
    agile_riven,
    duelist_fiora,
    dancer_irelia,
    wire_camille,
    heavy_darius,
    overlord_mordekaiser,
    beast_volibear,
    sett_coat,
};

pub const WeaponKind = enum {
    great_hammer,
    tang_blade,
    demon_greatsword,
    broken_runeblade,
    gilded_rapier,
    porcelain_fan_blades,
    wire_scythe_hook,
    executioner_greataxe,
    kiln_iron_mace,
    thunder_claws,
    ceramic_gauntlets,
};

pub const Palette = struct {
    skin: [3]f32,
    hair: [3]f32,
    hair_tip: [3]f32,
    cloth_pri: [3]f32, // main robe / armor cloth (linear)
    cloth_sec: [3]f32, // inner collar / wrap (linear)
    cloth_drk: [3]f32, // trousers / boots / dark base (linear)
    metal: [3]f32, // dark iron / bronze armor plates (linear)
    trim: [3]f32, // gold / silver ornament (linear)
    accent: [3]f32, // hero hue (linear)
    eye_top: [3]f32, // iris upper dark tone (linear)
    eye_bot: [3]f32, // iris lower bright hero tone (linear)
};

pub const HeroProfile = struct {
    id: HeroId,
    params: params.AnatomyParams,
    rig_height: f32,
    /// Silhouette height in rig units (docs/art.md 体型与步态): the hero scales by height / rig_height, clips stay at rig_height.
    height: f32,
    hair: HairStyle,
    outfit: OutfitStyle,
    weapon: WeaponKind,
    pal: Palette,
};

fn srgb(hex: u24) [3]f32 {
    const r = @as(f32, @floatFromInt((hex >> 16) & 0xff)) / 255.0;
    const g = @as(f32, @floatFromInt((hex >> 8) & 0xff)) / 255.0;
    const b = @as(f32, @floatFromInt(hex & 0xff)) / 255.0;
    return .{
        std.math.pow(f32, r, 2.2),
        std.math.pow(f32, g, 2.2),
        std.math.pow(f32, b, 2.2),
    };
}

pub fn profileOf(id: HeroId) HeroProfile {
    return switch (id) {
        .warden => blk: {
            // V3 Korean-anime towering aristocratic vanguard (8.5-9 heads, broad shoulders, cinched waist, long legs).
            var p = params.AnatomyParams.fromPreset(.anime_male);
            p.global.height_scale = 1.09;
            p.global.head_scale = 0.88;
            p.global.leg_ratio = 1.09;
            p.bone.robustness = 1.02;
            p.bone.shoulder_width = 1.18;
            p.bone.ribcage_width = 1.04;
            p.bone.ribcage_depth = 0.98;
            p.bone.pelvis_width = 0.88;
            p.bone.jaw_width = 0.84;
            p.muscle.mass = 0.98;
            p.muscle.definition = 0.58;
            p.fat.body_fat_pct = 0.11;
            p.skin.include_hair = false;
            break :blk .{
                .id = .warden,
                .params = p,
                .rig_height = 2.04,
                .height = 2.25,
                .hair = .martial_topknot,
                .outfit = .heavy_warden,
                .weapon = .great_hammer,
                .pal = .{
                    .skin = srgb(0xE5C2AE), // refined fair Korean-anime skin (no highlight blowout)
                    .hair = srgb(0x20232E), // deep obsidian hair root
                    .hair_tip = srgb(0x9BB5CC), // cool moonlight silver-ice-blue sweeping tips
                    .cloth_pri = srgb(0x232632), // rich matte velvet obsidian-charcoal (clean cel shading, no crushed black)
                    .cloth_sec = srgb(0x2D3140), // deep slate jacquard lining
                    .cloth_drk = srgb(0x1C1F2A), // dark obsidian tailored trousers & matte armored boots
                    .metal = srgb(0x313644), // dark forged obsidian-iron plates
                    .trim = srgb(0xC8B388), // muted antique champagne-bronze sculpts
                    .accent = srgb(0xFF9A2E), // vivid molten-amber crystal core
                    .eye_top = srgb(0x6E3208),
                    .eye_bot = srgb(0xFFB338),
                },
            };
        },
        .ash => blk: {
            var p = params.AnatomyParams.fromPreset(.anime_male);
            p.global.height_scale = 1.00;
            p.global.leg_ratio = 1.10;
            p.bone.robustness = 0.88;
            p.bone.shoulder_width = 0.93;
            p.bone.ribcage_width = 0.92;
            p.bone.pelvis_width = 0.90;
            p.bone.jaw_width = 0.86;
            p.bone.neck_incline_deg = 13.0;
            p.muscle.mass = 0.80;
            p.muscle.definition = 0.50;
            p.fat.body_fat_pct = 0.10;
            p.skin.include_hair = false;
            break :blk .{
                .id = .ash,
                .params = p,
                .rig_height = 1.92,
                .height = 2.00,
                .hair = .swordsman_ponytail,
                .outfit = .agile_ash,
                .weapon = .tang_blade,
                .pal = .{
                    .skin = srgb(0xE0B094),
                    .hair = srgb(0x1E2233),
                    .hair_tip = srgb(0x524B78),
                    .cloth_pri = srgb(0x293845),
                    .cloth_sec = srgb(0xD8D4CC),
                    .cloth_drk = srgb(0x171A24),
                    .metal = srgb(0x464B5C),
                    .trim = srgb(0xC2B8A3),
                    .accent = srgb(0xA98BFF),
                    .eye_top = srgb(0x34235E),
                    .eye_bot = srgb(0xB89CFF),
                },
            };
        },
        .aatrox => blk: {
            var p = params.AnatomyParams.fromPreset(.anime_male);
            p.global.height_scale = 1.09;
            p.global.leg_ratio = 1.12;
            p.global.head_scale = 0.94;
            p.bone.robustness = 1.14;
            p.bone.shoulder_width = 1.20;
            p.bone.ribcage_width = 1.12;
            p.bone.pelvis_width = 0.94;
            p.bone.jaw_width = 0.94;
            p.bone.neck_length = 1.08;
            p.muscle.mass = 1.10;
            p.muscle.definition = 0.68;
            p.fat.body_fat_pct = 0.11;
            p.skin.include_hair = false;
            break :blk .{
                .id = .aatrox,
                .params = p,
                .rig_height = 2.08,
                .height = 2.20,
                .hair = .wild_long,
                .outfit = .warlord_aatrox,
                .weapon = .demon_greatsword,
                .pal = .{
                    .skin = srgb(0xD49F80),
                    .hair = srgb(0x211920),
                    .hair_tip = srgb(0x8C2323),
                    .cloth_pri = srgb(0x4B181C),
                    .cloth_sec = srgb(0xCFC4BC),
                    .cloth_drk = srgb(0x19151B),
                    .metal = srgb(0x27232A),
                    .trim = srgb(0xDF9E46),
                    .accent = srgb(0xF04438),
                    .eye_top = srgb(0x5B1111),
                    .eye_bot = srgb(0xFF5A36),
                },
            };
        },
        .riven => blk: {
            var p = params.AnatomyParams.fromPreset(.anime_teen);
            p.global.height_scale = 0.98;
            p.global.leg_ratio = 0.98;
            p.global.head_scale = 1.12;
            p.bone.shoulder_width = 0.84;
            p.bone.ribcage_width = 0.88;
            p.bone.jaw_width = 0.88;
            p.muscle.mass = 0.66;
            p.muscle.definition = 0.42;
            p.skin.include_hair = false;
            break :blk .{
                .id = .riven,
                .params = p,
                .rig_height = 1.90,
                .height = 1.80,
                .hair = .shattered_bob,
                .outfit = .agile_riven,
                .weapon = .broken_runeblade,
                .pal = .{
                    .skin = srgb(0xE8C0A8),
                    .hair = srgb(0xCFD8DC),
                    .hair_tip = srgb(0x4BE3B4),
                    .cloth_pri = srgb(0x233838),
                    .cloth_sec = srgb(0xD6ECE4),
                    .cloth_drk = srgb(0x141F22),
                    .metal = srgb(0x3B4A4D),
                    .trim = srgb(0xC5D2BA),
                    .accent = srgb(0x4BE3B4),
                    .eye_top = srgb(0x124E45),
                    .eye_bot = srgb(0x5CF2C4),
                },
            };
        },
        .fiora => blk: {
            var p = params.AnatomyParams.fromPreset(.anime_teen);
            p.global.height_scale = 1.00;
            p.global.leg_ratio = 1.14;
            p.bone.shoulder_width = 0.92;
            p.bone.pelvis_width = 0.82;
            p.bone.jaw_width = 0.85;
            p.bone.neck_length = 1.10;
            p.muscle.mass = 0.70;
            p.muscle.definition = 0.36;
            p.skin.include_hair = false;
            break :blk .{
                .id = .fiora,
                .params = p,
                .rig_height = 1.93,
                .height = 2.00,
                .hair = .noble_chignon,
                .outfit = .duelist_fiora,
                .weapon = .gilded_rapier,
                .pal = .{
                    .skin = srgb(0xECC6AE),
                    .hair = srgb(0x4B1D2C),
                    .hair_tip = srgb(0x8D364D),
                    .cloth_pri = srgb(0x202A40),
                    .cloth_sec = srgb(0xE2DFD6),
                    .cloth_drk = srgb(0x151B28),
                    .metal = srgb(0x4A5061),
                    .trim = srgb(0xF2CE5E),
                    .accent = srgb(0xF2CE5E),
                    .eye_top = srgb(0x6B4B0E),
                    .eye_bot = srgb(0xFFD86B),
                },
            };
        },
        .irelia => blk: {
            var p = params.AnatomyParams.fromPreset(.anime_teen);
            p.global.height_scale = 0.96;
            p.global.leg_ratio = 0.96;
            p.global.head_scale = 1.18;
            p.bone.shoulder_width = 0.80;
            p.bone.ribcage_width = 0.86;
            p.bone.neck_length = 1.04;
            p.bone.jaw_width = 0.84;
            p.muscle.mass = 0.60;
            p.muscle.definition = 0.30;
            p.skin.include_hair = false;
            break :blk .{
                .id = .irelia,
                .params = p,
                .rig_height = 1.86,
                .height = 1.70,
                .hair = .ribbon_twin_long,
                .outfit = .dancer_irelia,
                .weapon = .porcelain_fan_blades,
                .pal = .{
                    .skin = srgb(0xEED0BE),
                    .hair = srgb(0x1C1B26),
                    .hair_tip = srgb(0x7B4268),
                    .cloth_pri = srgb(0x2C2D3B),
                    .cloth_sec = srgb(0xEAE2E4),
                    .cloth_drk = srgb(0x191822),
                    .metal = srgb(0xD2C8CF),
                    .trim = srgb(0xDFB884),
                    .accent = srgb(0xEC6EB4),
                    .eye_top = srgb(0x6C1E4D),
                    .eye_bot = srgb(0xF482C2),
                },
            };
        },
        .camille => blk: {
            var p = params.AnatomyParams.fromPreset(.anime_teen);
            p.global.height_scale = 1.01;
            p.global.leg_ratio = 1.16;
            p.bone.shoulder_width = 0.86;
            p.bone.pelvis_width = 0.88;
            p.bone.jaw_width = 0.86;
            p.bone.neck_length = 1.20;
            p.muscle.mass = 0.72;
            p.muscle.definition = 0.44;
            p.fat.body_fat_pct = 0.16;
            p.skin.include_hair = false;
            break :blk .{
                .id = .camille,
                .params = p,
                .rig_height = 1.94,
                .height = 2.10,
                .hair = .silver_asym_cut,
                .outfit = .wire_camille,
                .weapon = .wire_scythe_hook,
                .pal = .{
                    .skin = srgb(0xE5BEAA),
                    .hair = srgb(0x9BA7BA),
                    .hair_tip = srgb(0x4E6894),
                    .cloth_pri = srgb(0x1F2C42),
                    .cloth_sec = srgb(0xCDD9E8),
                    .cloth_drk = srgb(0x131926),
                    .metal = srgb(0x52617A),
                    .trim = srgb(0xBAC8DB),
                    .accent = srgb(0x8EB8FA),
                    .eye_top = srgb(0x224378),
                    .eye_bot = srgb(0xA4C8FF),
                },
            };
        },
        .darius => blk: {
            var p = params.AnatomyParams.fromPreset(.anime_male);
            p.global.height_scale = 1.10;
            p.global.head_scale = 0.88;
            p.global.leg_ratio = 0.98;
            p.bone.robustness = 1.40;
            p.bone.shoulder_width = 1.35;
            p.bone.ribcage_width = 1.30;
            p.bone.ribcage_depth = 1.18;
            p.bone.pelvis_width = 0.98;
            p.bone.jaw_width = 1.08;
            p.bone.neck_length = 0.86;
            p.muscle.mass = 1.45;
            p.muscle.definition = 0.70;
            p.fat.body_fat_pct = 0.12;
            p.skin.include_hair = false;
            break :blk .{
                .id = .darius,
                .params = p,
                .rig_height = 2.10,
                .height = 2.40,
                .hair = .swept_war_mane,
                .outfit = .heavy_darius,
                .weapon = .executioner_greataxe,
                .pal = .{
                    .skin = srgb(0xCE997C),
                    .hair = srgb(0x232227),
                    .hair_tip = srgb(0x73322E),
                    .cloth_pri = srgb(0x3E2323),
                    .cloth_sec = srgb(0xC2B6AE),
                    .cloth_drk = srgb(0x1D1819),
                    .metal = srgb(0x36363D),
                    .trim = srgb(0xB88B58),
                    .accent = srgb(0xB83B2E),
                    .eye_top = srgb(0x54120F),
                    .eye_bot = srgb(0xE04E3E),
                },
            };
        },
        .mordekaiser => blk: {
            var p = params.AnatomyParams.fromPreset(.anime_male);
            p.global.height_scale = 1.12;
            p.global.head_scale = 0.86;
            p.global.leg_ratio = 0.92;
            p.bone.robustness = 1.42;
            p.bone.shoulder_width = 1.30;
            p.bone.ribcage_width = 1.28;
            p.bone.ribcage_depth = 1.30;
            p.bone.pelvis_width = 1.22;
            p.bone.neck_length = 0.80;
            p.muscle.mass = 1.40;
            p.muscle.definition = 0.56;
            p.fat.body_fat_pct = 0.22;
            p.skin.include_hair = false;
            break :blk .{
                .id = .mordekaiser,
                .params = p,
                .rig_height = 2.14,
                .height = 2.45,
                .hair = .horned_kiln_crown,
                .outfit = .overlord_mordekaiser,
                .weapon = .kiln_iron_mace,
                .pal = .{
                    .skin = srgb(0xC99E8B),
                    .hair = srgb(0x1B1926),
                    .hair_tip = srgb(0x4E3888),
                    .cloth_pri = srgb(0x252236),
                    .cloth_sec = srgb(0xB8B5C8),
                    .cloth_drk = srgb(0x14131E),
                    .metal = srgb(0x222532),
                    .trim = srgb(0x9C8AB8),
                    .accent = srgb(0x6B48CC),
                    .eye_top = srgb(0x2B1966),
                    .eye_bot = srgb(0x8D6BFF),
                },
            };
        },
        .volibear => blk: {
            var p = params.AnatomyParams.fromPreset(.anime_male);
            p.global.height_scale = 1.10;
            p.global.head_scale = 0.86;
            p.global.leg_ratio = 0.90;
            p.global.arm_ratio = 1.15;
            p.bone.robustness = 1.45;
            p.bone.shoulder_width = 1.35;
            p.bone.ribcage_width = 1.32;
            p.bone.ribcage_depth = 1.24;
            p.bone.pelvis_width = 0.96;
            p.bone.jaw_width = 1.10;
            p.bone.neck_length = 0.78;
            p.bone.neck_incline_deg = 18.0;
            p.muscle.mass = 1.50;
            p.muscle.definition = 0.70;
            p.fat.body_fat_pct = 0.13;
            p.skin.include_hair = false;
            break :blk .{
                .id = .volibear,
                .params = p,
                .rig_height = 2.09,
                .height = 2.50,
                .hair = .volibear_wild_mane,
                .outfit = .beast_volibear,
                .weapon = .thunder_claws,
                .pal = .{
                    .skin = srgb(0xD7A990),
                    .hair = srgb(0xD8E4EB),
                    .hair_tip = srgb(0x28C4FF),
                    .cloth_pri = srgb(0x22303D),
                    .cloth_sec = srgb(0xCFDCE6),
                    .cloth_drk = srgb(0x161D26),
                    .metal = srgb(0x3B4756),
                    .trim = srgb(0xC29D5B),
                    .accent = srgb(0x28C4FF),
                    .eye_top = srgb(0x0D4D70),
                    .eye_bot = srgb(0x52D4FF),
                },
            };
        },
        .sett => blk: {
            var p = params.AnatomyParams.fromPreset(.anime_male);
            p.global.height_scale = 1.08;
            p.global.arm_ratio = 1.14;
            p.global.leg_ratio = 0.94;
            p.global.head_scale = 0.92;
            p.bone.robustness = 1.30;
            p.bone.shoulder_width = 1.30;
            p.bone.ribcage_width = 1.22;
            p.bone.ribcage_depth = 1.14;
            p.bone.neck_length = 0.84;
            p.muscle.mass = 1.34;
            p.muscle.definition = 0.74;
            p.fat.body_fat_pct = 0.12;
            p.skin.include_hair = false;
            break :blk .{
                .id = .sett,
                .params = p,
                .rig_height = 2.06,
                .height = 2.30,
                .hair = .sett_crest,
                .outfit = .sett_coat,
                .weapon = .ceramic_gauntlets,
                .pal = .{
                    .skin = srgb(0xDDA987),
                    .hair = srgb(0x9E361E),
                    .hair_tip = srgb(0xFF5E2B),
                    .cloth_pri = srgb(0x3D2E27),
                    .cloth_sec = srgb(0xBFB3A2),
                    .cloth_drk = srgb(0x201916),
                    .metal = srgb(0x47423F),
                    .trim = srgb(0xD89A46),
                    .accent = srgb(0xFF5E2B),
                    .eye_top = srgb(0x6E2009),
                    .eye_bot = srgb(0xFF7B47),
                },
            };
        },
    };
}

/// Converts Studio coordinates (+X left, +Y up, +Z forward) to Game bind coordinates (+X forward, +Y up, +Z right).
pub inline fn studioToGame(p: Vec3, scale: f32, ground_y_shift: f32) Vec3 {
    return Vec3.init(p.z * scale, (p.y + ground_y_shift) * scale, -p.x * scale);
}

pub inline fn studioDirToGame(d: Vec3) Vec3 {
    return Vec3.init(d.z, d.y, -d.x).norm();
}

/// Computes world bone transforms to straighten Studio's A-pose arms straight down (-Y) into Game's hanging bind pose!
fn vLen(v: Vec3) f32 {
    return @sqrt(v.dot(v));
}

pub const HangRig = struct {
    studio_mats: [spec.bone_count]Mat4,
    game_joints: [spec.bone_count]Vec3,
    scale: f32,
    y_shift: f32,

    pub fn build(sp: spec.CharSpec, rig_height: f32) HangRig {
        const bind = sp.joints();
        var world: [spec.bone_count]Mat4 = undefined;
        var skin: [spec.bone_count]Mat4 = undefined;

        for (0..spec.bone_count) |i| world[i] = Mat4.translate(bind[i].x, bind[i].y, bind[i].z);

        // Straighten left & right arms directly downward (-Y) below shoulder joint so Game 2-bone IK lengths are exact!
        const arm_pairs = [_][3]spec.Bone{
            .{ .upper_arm_l, .forearm_l, .hand_l },
            .{ .upper_arm_r, .forearm_r, .hand_r },
        };
        var out_joints = bind;
        for (arm_pairs) |tri| {
            const b0 = @intFromEnum(tri[0]);
            const b1 = @intFromEnum(tri[1]);
            const b2 = @intFromEnum(tri[2]);
            const sh = bind[b0];
            const el = bind[b1];
            const wr = bind[b2];
            const l1 = vLen(el.sub(sh));
            const l2 = vLen(wr.sub(el));

            const d1_src = el.sub(sh).norm();
            const d2_src = wr.sub(el).norm();
            const down = Vec3.init(0, -1, 0);

            const m_u = rotBetweenAt(sh, sh, d1_src, down);
            const el_new = Vec3.init(sh.x, sh.y - l1, sh.z);
            const m_f = rotBetweenAt(el, el_new, d2_src, down);
            const wr_new = Vec3.init(sh.x, sh.y - l1 - l2, sh.z);
            // Hand shares forearm vertical axis
            const m_h = rotBetweenAt(wr, wr_new, d2_src, down);

            world[b0] = m_u;
            world[b1] = m_f;
            world[b2] = m_h;
            out_joints[b0] = sh;
            out_joints[b1] = el_new;
            out_joints[b2] = wr_new;
        }

        // Legs: keep straight downward plumb in X/Z under hip joint so thigh->shin->foot aligns cleanly in Game bind!
        const leg_pairs = [_][3]spec.Bone{
            .{ .thigh_l, .shin_l, .foot_l },
            .{ .thigh_r, .shin_r, .foot_r },
        };
        for (leg_pairs) |tri| {
            const b0 = @intFromEnum(tri[0]);
            const b1 = @intFromEnum(tri[1]);
            const b2 = @intFromEnum(tri[2]);
            const hp = bind[b0];
            const kn = bind[b1];
            const ak = bind[b2];
            const l1 = vLen(kn.sub(hp));
            const l2 = vLen(ak.sub(kn));
            const down = Vec3.init(0, -1, 0);
            const kn_new = Vec3.init(hp.x, hp.y - l1, hp.z);
            const ak_new = Vec3.init(hp.x, hp.y - l1 - l2, hp.z);

            world[b0] = rotBetweenAt(hp, hp, kn.sub(hp).norm(), down);
            world[b1] = rotBetweenAt(kn, kn_new, ak.sub(kn).norm(), down);
            world[b2] = Mat4.translate(ak_new.x - ak.x, ak_new.y - ak.y, ak_new.z - ak.z);
            out_joints[b0] = hp;
            out_joints[b1] = kn_new;
            out_joints[b2] = ak_new;
        }

        for (0..spec.bone_count) |i| {
            const b: spec.Bone = @enumFromInt(i);
            const is_limb = switch (b) {
                .upper_arm_l, .forearm_l, .hand_l, .upper_arm_r, .forearm_r, .hand_r, .thigh_l, .shin_l, .foot_l, .thigh_r, .shin_r, .foot_r => true,
                else => false,
            };
            skin[i] = if (is_limb) world[i] else Mat4.identity;
        }

        const y_shift: f32 = 0.0;
        const scale = rig_height / sp.height;
        return .{
            .studio_mats = skin,
            .game_joints = out_joints,
            .scale = scale,
            .y_shift = y_shift,
        };
    }

    pub fn withGround(self: HangRig, min_studio_y: f32) HangRig {
        var r = self;
        r.y_shift = -min_studio_y;
        return r;
    }

    pub fn toGame(self: HangRig, studio_pt: Vec3) Vec3 {
        return studioToGame(studio_pt, self.scale, self.y_shift);
    }

    pub fn studioBoneToGame(b: spec.Bone) GameBone {
        return switch (b) {
            .pelvis => .hips,
            .spine_low => .spine,
            .spine_mid, .chest, .clavicle_l, .clavicle_r => .chest,
            .neck => .neck,
            .head => .head,
            .upper_arm_l => .arm_l,
            .forearm_l => .fore_l,
            .hand_l => .hand_l,
            .upper_arm_r => .arm_r,
            .forearm_r => .fore_r,
            .hand_r => .hand_r,
            .thigh_l => .thigh_l,
            .shin_l => .shin_l,
            .foot_l => .foot_l,
            .thigh_r => .thigh_r,
            .shin_r => .shin_r,
            .foot_r => .foot_r,
        };
    }
};

fn rotBetweenAt(src_pivot: Vec3, dst_pivot: Vec3, from_dir: Vec3, to_dir: Vec3) Mat4 {
    const a = from_dir.norm();
    const b = to_dir.norm();
    const axis_raw = a.cross(b);
    const sin_a = vLen(axis_raw);
    const cos_a = std.math.clamp(a.dot(b), -1.0, 1.0);
    var r = Mat4.identity;
    if (sin_a > 1e-5) {
        const k = axis_raw.mul(1.0 / sin_a);
        const angle = std.math.atan2(sin_a, cos_a);
        const c = @cos(angle);
        const s = @sin(angle);
        const t = 1.0 - c;
        // Rodrigues matrix in column-major order
        r = .{ .m = .{
            t * k.x * k.x + c,       t * k.x * k.y + k.z * s, t * k.x * k.z - k.y * s, 0,
            t * k.x * k.y - k.z * s, t * k.y * k.y + c,       t * k.y * k.z + k.x * s, 0,
            t * k.x * k.z + k.y * s, t * k.y * k.z - k.x * s, t * k.z * k.z + c,       0,
            0,                       0,                       0,                       1,
        } };
    }
    return Mat4.translate(dst_pivot.x, dst_pivot.y, dst_pivot.z)
        .mul(r)
        .mul(Mat4.translate(-src_pivot.x, -src_pivot.y, -src_pivot.z));
}

/// Computes exact 36-bone Game bind pivots directly from AnatomyParams & rig_height.
pub fn computeParamsPivots(ap: params.AnatomyParams, rig_height: f32) [game_bone_count][3]f32 {
    const sp = ansur.deriveFromParams(ap);
    const hr = HangRig.build(sp, rig_height);
    const j = hr.game_joints;
    const s = hr.scale;

    var out: [game_bone_count][3]f32 = @splat(.{ 0, 1.0, 0 });
    const set = struct {
        fn f(arr: *[game_bone_count][3]f32, gb: GameBone, v: Vec3) void {
            arr[@intFromEnum(gb)] = .{ v.x, v.y, v.z };
        }
    }.f;

    set(&out, .hips, studioToGame(j[@intFromEnum(spec.Bone.pelvis)], s, 0));
    set(&out, .spine, studioToGame(j[@intFromEnum(spec.Bone.spine_low)], s, 0));
    set(&out, .chest, studioToGame(j[@intFromEnum(spec.Bone.chest)], s, 0));
    set(&out, .neck, studioToGame(j[@intFromEnum(spec.Bone.neck)], s, 0));
    set(&out, .head, studioToGame(j[@intFromEnum(spec.Bone.head)], s, 0));

    // Notice coordinate mirror: Studio +X (character left) maps to Game -Z (`arm_l`), Studio -X maps to Game +Z (`arm_r`)
    set(&out, .arm_l, studioToGame(j[@intFromEnum(spec.Bone.upper_arm_l)], s, 0));
    set(&out, .fore_l, studioToGame(j[@intFromEnum(spec.Bone.forearm_l)], s, 0));
    set(&out, .hand_l, studioToGame(j[@intFromEnum(spec.Bone.hand_l)], s, 0));

    set(&out, .arm_r, studioToGame(j[@intFromEnum(spec.Bone.upper_arm_r)], s, 0));
    set(&out, .fore_r, studioToGame(j[@intFromEnum(spec.Bone.forearm_r)], s, 0));
    set(&out, .hand_r, studioToGame(j[@intFromEnum(spec.Bone.hand_r)], s, 0));

    set(&out, .thigh_l, studioToGame(j[@intFromEnum(spec.Bone.thigh_l)], s, 0));
    set(&out, .shin_l, studioToGame(j[@intFromEnum(spec.Bone.shin_l)], s, 0));
    set(&out, .foot_l, studioToGame(j[@intFromEnum(spec.Bone.foot_l)], s, 0));

    set(&out, .thigh_r, studioToGame(j[@intFromEnum(spec.Bone.thigh_r)], s, 0));
    set(&out, .shin_r, studioToGame(j[@intFromEnum(spec.Bone.shin_r)], s, 0));
    set(&out, .foot_r, studioToGame(j[@intFromEnum(spec.Bone.foot_r)], s, 0));

    const hand_r_g = studioToGame(j[@intFromEnum(spec.Bone.hand_r)], s, 0);
    const hand_l_g = studioToGame(j[@intFromEnum(spec.Bone.hand_l)], s, 0);
    const grip_drop = sp.hand_len * 0.55 * s;
    set(&out, .weapon, Vec3.init(hand_r_g.x, hand_r_g.y - grip_drop, hand_r_g.z));
    set(&out, .offhand, Vec3.init(hand_l_g.x, hand_l_g.y - grip_drop, hand_l_g.z));

    const chest_g = studioToGame(j[@intFromEnum(spec.Bone.chest)], s, 0);
    const hips_g = studioToGame(j[@intFromEnum(spec.Bone.pelvis)], s, 0);
    for (0..5) |ci| {
        const y = chest_g.y + 0.08 - 0.22 * @as(f32, @floatFromInt(ci));
        set(&out, @enumFromInt(@intFromEnum(GameBone.cape0) + ci), Vec3.init(chest_g.x - 0.16, y, chest_g.z));
    }
    set(&out, .skirt_f, Vec3.init(hips_g.x + 0.14, hips_g.y, hips_g.z));
    set(&out, .skirt_b, Vec3.init(hips_g.x - 0.14, hips_g.y, hips_g.z));
    set(&out, .skirt_l, Vec3.init(hips_g.x, hips_g.y, hips_g.z - 0.16));
    set(&out, .skirt_r, Vec3.init(hips_g.x, hips_g.y, hips_g.z + 0.16));

    // Orbiting玄盾 / shield pieces around chest
    const shell_angles = [6]f32{ -0.45, 0.42, 1.38, 2.28, 3.30, 4.45 };
    for (shell_angles, 0..) |ang, si| {
        const rr: f32 = 0.34;
        set(&out, @enumFromInt(@intFromEnum(GameBone.shell0) + si), Vec3.init(
            chest_g.x + @cos(ang) * rr,
            chest_g.y - 0.04,
            chest_g.z + @sin(ang) * rr,
        ));
    }
    const sh_l_g = studioToGame(j[@intFromEnum(spec.Bone.upper_arm_l)], s, 0);
    const sh_r_g = studioToGame(j[@intFromEnum(spec.Bone.upper_arm_r)], s, 0);
    set(&out, .shell_l, Vec3.init(sh_l_g.x, sh_l_g.y + 0.08, sh_l_g.z - 0.04));
    set(&out, .shell_r, Vec3.init(sh_r_g.x, sh_r_g.y + 0.08, sh_r_g.z + 0.04));
    return out;
}

pub fn computeGamePivots(id: HeroId) [game_bone_count][3]f32 {
    const prof = profileOf(id);
    return computeParamsPivots(prof.params, prof.rig_height);
}

pub fn computeArchetypePivots(arch: BodyArchetype) [game_bone_count][3]f32 {
    const prof = archetypeProfile(arch);
    return computeParamsPivots(prof.params, prof.rig_height);
}

fn neutralModularPalette() Palette {
    return .{
        .skin = srgb(0xFFFFFF),
        .hair = srgb(0xFFFFFF),
        .hair_tip = srgb(0xFFFFFF),
        .cloth_pri = srgb(0xFFFFFF),
        .cloth_sec = srgb(0xFFFFFF),
        .cloth_drk = srgb(0xD8D8D8),
        .metal = srgb(0xFFFFFF),
        .trim = srgb(0xFFFFFF),
        .accent = srgb(0xFFFFFF),
        .eye_top = srgb(0xC0C0C0),
        .eye_bot = srgb(0xFFFFFF),
    };
}

pub fn archetypeProfile(arch: BodyArchetype) ArchetypeProfile {
    const pal = neutralModularPalette();
    return switch (arch) {
        .body_female_slim => blk: {
            var p = params.AnatomyParams.fromPreset(.anime_teen);
            p.global.height_scale = 0.99;
            p.global.leg_ratio = 1.12;
            p.global.head_scale = 1.06;
            p.bone.shoulder_width = 0.84;
            p.bone.ribcage_width = 0.86;
            p.bone.pelvis_width = 0.94;
            p.bone.jaw_width = 0.84;
            p.bone.neck_length = 1.08;
            p.muscle.mass = 0.64;
            p.muscle.definition = 0.34;
            p.skin.include_hair = false;
            break :blk .{ .id = arch, .params = p, .rig_height = 1.92, .height = 1.92, .pal = pal };
        },
        .body_female_robe => blk: {
            var p = params.AnatomyParams.fromPreset(.anime_teen);
            p.global.height_scale = 0.98;
            p.global.leg_ratio = 1.08;
            p.global.head_scale = 1.08;
            p.bone.shoulder_width = 0.82;
            p.bone.ribcage_width = 0.84;
            p.bone.pelvis_width = 0.92;
            p.bone.jaw_width = 0.82;
            p.bone.neck_length = 1.10;
            p.muscle.mass = 0.58;
            p.muscle.definition = 0.28;
            p.skin.include_hair = false;
            break :blk .{ .id = arch, .params = p, .rig_height = 1.90, .height = 1.88, .pal = pal };
        },
        .body_female_armor => blk: {
            var p = params.AnatomyParams.fromPreset(.anime_teen);
            p.global.height_scale = 1.03;
            p.global.leg_ratio = 1.14;
            p.global.head_scale = 0.98;
            p.bone.shoulder_width = 0.96;
            p.bone.ribcage_width = 0.94;
            p.bone.pelvis_width = 0.94;
            p.bone.jaw_width = 0.86;
            p.bone.neck_length = 1.08;
            p.muscle.mass = 0.78;
            p.muscle.definition = 0.44;
            p.skin.include_hair = false;
            break :blk .{ .id = arch, .params = p, .rig_height = 1.98, .height = 2.08, .pal = pal };
        },
        .body_male_agile => blk: {
            var p = params.AnatomyParams.fromPreset(.anime_male);
            p.global.height_scale = 1.02;
            p.global.leg_ratio = 1.08;
            p.bone.robustness = 0.92;
            p.bone.shoulder_width = 0.98;
            p.bone.ribcage_width = 0.95;
            p.bone.pelvis_width = 0.90;
            p.bone.jaw_width = 0.86;
            p.muscle.mass = 0.86;
            p.muscle.definition = 0.52;
            p.fat.body_fat_pct = 0.10;
            p.skin.include_hair = false;
            break :blk .{ .id = arch, .params = p, .rig_height = 1.95, .height = 2.02, .pal = pal };
        },
        .body_male_robe => blk: {
            var p = params.AnatomyParams.fromPreset(.anime_male);
            p.global.height_scale = 1.05;
            p.global.leg_ratio = 1.04;
            p.bone.robustness = 0.96;
            p.bone.shoulder_width = 1.04;
            p.bone.ribcage_width = 0.98;
            p.bone.pelvis_width = 0.92;
            p.bone.jaw_width = 0.86;
            p.muscle.mass = 0.84;
            p.muscle.definition = 0.46;
            p.fat.body_fat_pct = 0.12;
            p.skin.include_hair = false;
            break :blk .{ .id = arch, .params = p, .rig_height = 2.00, .height = 2.10, .pal = pal };
        },
        .body_male_heavy => blk: {
            var p = params.AnatomyParams.fromPreset(.anime_male);
            p.global.height_scale = 1.10;
            p.global.head_scale = 0.88;
            p.global.leg_ratio = 0.98;
            p.bone.robustness = 1.32;
            p.bone.shoulder_width = 1.24;
            p.bone.ribcage_width = 1.18;
            p.bone.ribcage_depth = 1.14;
            p.bone.pelvis_width = 0.96;
            p.bone.jaw_width = 1.02;
            p.bone.neck_length = 0.88;
            p.muscle.mass = 1.28;
            p.muscle.definition = 0.66;
            p.fat.body_fat_pct = 0.12;
            p.skin.include_hair = false;
            break :blk .{ .id = arch, .params = p, .rig_height = 2.08, .height = 2.34, .pal = pal };
        },
        .body_yordle => blk: {
            var p = params.AnatomyParams.fromPreset(.anime_teen);
            p.global.height_scale = 0.78;
            p.global.head_scale = 1.32;
            p.global.leg_ratio = 0.78;
            p.global.arm_ratio = 0.92;
            p.bone.robustness = 0.95;
            p.bone.shoulder_width = 0.86;
            p.bone.ribcage_width = 0.92;
            p.bone.pelvis_width = 0.94;
            p.bone.jaw_width = 0.96;
            p.bone.neck_length = 0.78;
            p.muscle.mass = 0.56;
            p.muscle.definition = 0.20;
            p.fat.body_fat_pct = 0.16;
            p.skin.include_hair = false;
            break :blk .{ .id = arch, .params = p, .rig_height = 1.56, .height = 1.48, .pal = pal };
        },
        .body_beast => blk: {
            var p = params.AnatomyParams.fromPreset(.anime_male);
            p.global.height_scale = 1.10;
            p.global.head_scale = 0.88;
            p.global.leg_ratio = 0.92;
            p.global.arm_ratio = 1.16;
            p.bone.robustness = 1.42;
            p.bone.shoulder_width = 1.32;
            p.bone.ribcage_width = 1.28;
            p.bone.ribcage_depth = 1.24;
            p.bone.pelvis_width = 1.00;
            p.bone.jaw_width = 1.10;
            p.bone.neck_length = 0.80;
            p.bone.neck_incline_deg = 16.0;
            p.muscle.mass = 1.44;
            p.muscle.definition = 0.68;
            p.fat.body_fat_pct = 0.14;
            p.skin.include_hair = false;
            break :blk .{ .id = arch, .params = p, .rig_height = 2.09, .height = 2.45, .pal = pal };
        },
        .body_floating => blk: {
            var p = params.AnatomyParams.fromPreset(.anime_teen);
            p.global.height_scale = 1.02;
            p.global.leg_ratio = 1.06;
            p.global.head_scale = 1.02;
            p.bone.shoulder_width = 0.92;
            p.bone.ribcage_width = 0.90;
            p.bone.pelvis_width = 0.88;
            p.bone.neck_length = 1.12;
            p.muscle.mass = 0.68;
            p.muscle.definition = 0.36;
            p.skin.include_hair = false;
            break :blk .{ .id = arch, .params = p, .rig_height = 1.96, .height = 2.04, .pal = pal };
        },
    };
}
