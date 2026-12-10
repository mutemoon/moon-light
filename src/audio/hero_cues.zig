//! Per-hero distinct CC0 sound recipes (10 heroes beyond 磐's base clay-hammer set) + weapon-family swings/hits.
const cues = @import("cues.zig");
const Cue = cues.Cue;
const Sound = cues.Sound;
const Layer = cues.Layer;

fn heroSkill(level: f32, room: f32, drive: f32, takes: []const []const Layer) Sound {
    return .{ .takes = takes, .level = level, .room = room, .drive = drive, .far = 2200, .jitter = 0.05, .max = 3 };
}
fn heroUlt(level: f32, takes: []const []const Layer) Sound {
    return .{ .takes = takes, .level = level, .room = 0.28, .drive = 0.35, .far = 2600, .jitter = 0.04, .max = 3 };
}

pub fn def(c: Cue) Sound {
    return switch (c) {
        // Weapon-family basic attack swings & hits
        .swing_blade => .{ .takes = &.{
            &.{ .{ .clip = "rpg_blade_02", .rate = 1.35, .hp = 900, .len = 0.22 }, .{ .clip = "sfx100v2_air_03", .rate = 1.45, .db = -7, .hp = 1200, .len = 0.18 } },
            &.{ .{ .clip = "rpg_blade_02", .rate = 1.5, .hp = 1000, .len = 0.20 }, .{ .clip = "sfx100v2_air_02", .rate = 1.6, .db = -9, .hp = 1400, .len = 0.16 } },
        }, .level = -30, .far = 1500, .max = 3 },
        .swing_heavy => .{ .takes = &.{
            &.{ .{ .clip = "sfx100v2_air_01", .rate = 0.55, .lp = 1400, .len = 0.28 }, .{ .clip = "rpg_blade_02", .rate = 0.48, .db = -3, .lp = 2000, .len = 0.28 } },
            &.{ .{ .clip = "sfx100v2_air_02", .rate = 0.5, .lp = 1600, .len = 0.30 }, .{ .clip = "rpg_blade_02", .rate = 0.44, .db = -3, .lp = 1800, .len = 0.28 } },
        }, .level = -29, .far = 1600, .max = 3 },
        .swing_fist => .{ .takes = &.{
            &.{ .{ .clip = "sfx100v2_air_03", .rate = 0.95, .lp = 2400, .len = 0.16 }, .{ .clip = "mw_wood_hit_06", .rate = 1.3, .db = -8, .len = 0.12 } },
            &.{ .{ .clip = "sfx100v2_air_02", .rate = 1.1, .lp = 2600, .len = 0.15 }, .{ .clip = "p1_wooden_01", .rate = 1.4, .db = -9, .len = 0.1 } },
        }, .level = -30, .far = 1500, .max = 3 },
        .hit_blade => .{ .takes = &.{
            &.{ .{ .clip = "rpg_blade_02", .rate = 1.55, .hp = 600, .len = 0.18 }, .{ .clip = "p1_dishes_04", .rate = 1.35, .db = -5, .len = 0.16 }, .{ .clip = "sfx100v2_hit_01", .rate = 1.15, .db = -3 } },
            &.{ .{ .clip = "rpg_blade_02", .rate = 1.4, .hp = 700, .len = 0.18 }, .{ .clip = "p1_glass_02", .rate = 1.6, .db = -9, .len = 0.14 }, .{ .clip = "sfx100v2_hit_02", .rate = 1.1, .db = -3 } },
        }, .level = -22, .room = 0.08, .drive = 0.2, .far = 1800 },
        .hit_fire => .{ .takes = &.{
            &.{ .{ .clip = "bfh1_hit_02", .rate = 0.82 }, .{ .clip = "rpg_spell_fire_01", .rate = 1.1, .len = 0.24, .db = -4, .hp = 400 }, .{ .clip = "rpg_blade_02", .rate = 0.72, .db = -5, .len = 0.22 } },
            &.{ .{ .clip = "bfh1_hit_06", .rate = 0.75 }, .{ .clip = "rpg_spell_fire_06", .rate = 1.0, .len = 0.26, .db = -5, .hp = 350 }, .{ .clip = "p1_slam_02", .rate = 0.85, .db = -4 } },
        }, .level = -21, .room = 0.1, .drive = 0.3, .far = 1900 },
        .hit_thunder => .{ .takes = &.{
            &.{ .{ .clip = "p1_slam_02", .rate = 0.95 }, .{ .clip = "bfh1_glass_breaking_01", .rate = 1.5, .len = 0.16, .hp = 1800, .db = -6 }, .{ .clip = "bfh1_hit_08", .rate = 0.9, .db = -2 } },
            &.{ .{ .clip = "bfh1_hit_02", .rate = 0.9 }, .{ .clip = "sfx100v2_thunder_01", .rate = 2.0, .len = 0.22, .hp = 700, .db = -5 }, .{ .clip = "mw_wood_hammer_02", .rate = 0.85, .db = -4 } },
        }, .level = -21, .room = 0.1, .drive = 0.32, .far = 1900 },

        // 隙 (ash): crisp bamboo-blade & night wind
        .ash_q => heroSkill(-21, 0.12, 0.2, &.{&.{ .{ .clip = "rpg_blade_02", .rate = 1.75, .hp = 800 }, .{ .clip = "mw_wood_cracking_02", .rate = 1.6, .db = -4, .len = 0.18 }, .{ .clip = "p1_glass_02", .rate = 1.4, .db = -7 } }}),
        .ash_w => heroSkill(-20, 0.14, 0.22, &.{&.{ .{ .clip = "sfx100v2_air_03", .rate = 1.65, .hp = 900, .len = 0.26 }, .{ .clip = "rpg_blade_02", .rate = 1.45, .at = 0.04 }, .{ .clip = "p1_dishes_02", .rate = 1.6, .at = 0.06, .db = -6, .len = 0.24 } }}),
        .ash_e => heroSkill(-21, 0.12, 0.15, &.{&.{ .{ .clip = "mw_wood_hit_07", .rate = 1.5 }, .{ .clip = "sfx100v2_air_02", .rate = 1.5, .at = 0.05, .len = 0.3, .hp = 600 }, .{ .clip = "rpg_blade_02", .rate = 1.6, .at = 0.06, .db = -3 } }}),
        .ash_r => heroUlt(-16, &.{&.{ .{ .clip = "mw_wood_cracking_02", .rate = 1.2 }, .{ .clip = "sfx100v2_air_03", .rate = 1.35, .at = 0.05, .len = 0.45 }, .{ .clip = "rpg_blade_02", .rate = 1.8, .at = 0.08 }, .{ .clip = "p1_bell_02", .rate = 1.25, .at = 0.04, .db = -5 } }}),

        // 亚托克斯 (aatrox): roaring furnace greatsword + iron chains
        .aatrox_q => heroSkill(-17, 0.20, 0.38, &.{&.{ .{ .clip = "rpg_spell_fire_03", .rate = 0.72, .len = 0.42 }, .{ .clip = "bfh1_hit_02", .rate = 0.68, .at = 0.02 }, .{ .clip = "p1_explosion", .rate = 0.85, .at = 0.03, .db = -4, .len = 0.35 } }}),
        .aatrox_w => heroSkill(-20, 0.18, 0.25, &.{&.{ .{ .clip = "p1_dishes_01", .rate = 0.9, .len = 0.32 }, .{ .clip = "p1_dishes_04", .rate = 1.15, .at = 0.06, .db = -3, .len = 0.28 }, .{ .clip = "rpg_spell_fire_02", .rate = 1.1, .db = -6, .len = 0.35 } }}),
        .aatrox_e => heroSkill(-22, 0.10, 0.20, &.{&.{ .{ .clip = "rpg_spell_fire_05", .rate = 1.45, .len = 0.24, .out = 0.12 }, .{ .clip = "sfx100v2_air_02", .rate = 1.35, .len = 0.20, .db = -4 } }}),
        .aatrox_r => heroUlt(-14, &.{&.{ .{ .clip = "p1_explosion", .rate = 0.52 }, .{ .clip = "rpg_spell_fire_04", .rate = 0.62, .at = 0.04, .len = 1.2, .out = 0.5 }, .{ .clip = "p1_gong_02", .rate = 0.48, .at = 0.06, .db = -4 }, .{ .clip = "sfx100v2_thunder_01", .rate = 0.85, .at = 0.08, .len = 1.1, .db = -6, .out = 0.5 } }}),

        // 锐雯 (riven): jade-glass runeblade & wind flicks
        .riven_q => heroSkill(-20, 0.16, 0.22, &.{&.{ .{ .clip = "p1_glass_02", .rate = 1.15 }, .{ .clip = "rpg_blade_02", .rate = 1.25, .at = 0.02 }, .{ .clip = "sfx100v2_air_03", .rate = 1.25, .db = -5, .len = 0.22 } }}),
        .riven_w => heroSkill(-18, 0.22, 0.30, &.{&.{ .{ .clip = "bfh1_glass_breaking_01", .rate = 1.1, .len = 0.36 }, .{ .clip = "p1_bell_02", .rate = 0.9, .db = -3 }, .{ .clip = "bfh1_hit_06", .rate = 0.95, .db = -4 } }}),
        .riven_e => heroSkill(-22, 0.15, 0.12, &.{&.{ .{ .clip = "sfx100v2_air_02", .rate = 1.45, .len = 0.24 }, .{ .clip = "p1_glass_02", .rate = 1.5, .at = 0.03, .db = -4 } }}),
        .riven_r => heroUlt(-15, &.{&.{ .{ .clip = "bfh1_glass_breaking_06", .rate = 0.85, .len = 0.7 }, .{ .clip = "p1_gong_01", .rate = 1.1, .at = 0.04, .db = -2 }, .{ .clip = "sfx100v2_air_03", .rate = 0.9, .at = 0.02, .len = 0.6, .db = -5 } }}),

        // 菲奥娜 (fiora): fencing rapier & golden vital bells
        .fiora_q => heroSkill(-20, 0.18, 0.15, &.{&.{ .{ .clip = "rpg_blade_02", .rate = 1.9, .hp = 1000, .len = 0.18 }, .{ .clip = "p1_bell_02", .rate = 1.45, .at = 0.03, .db = -2 } }}),
        .fiora_w => heroSkill(-18, 0.24, 0.25, &.{&.{ .{ .clip = "p1_dishes_02", .rate = 1.2 }, .{ .clip = "p1_bell_02", .rate = 1.15, .at = 0.02 }, .{ .clip = "p1_gong_01", .rate = 1.35, .at = 0.04, .db = -4 } }}),
        .fiora_e => heroSkill(-21, 0.12, 0.18, &.{&.{ .{ .clip = "rpg_blade_02", .rate = 1.7 }, .{ .clip = "rpg_blade_02", .rate = 1.95, .at = 0.09, .db = -2 } }}),
        .fiora_r => heroUlt(-16, &.{&.{ .{ .clip = "p1_bell_02", .rate = 1.0 }, .{ .clip = "p1_bell_02", .rate = 1.25, .at = 0.09, .db = -2 }, .{ .clip = "p1_bell_02", .rate = 1.5, .at = 0.18, .db = -1 }, .{ .clip = "p1_gong_01", .rate = 1.2, .at = 0.22, .db = -3 } }}),

        // 艾瑞莉娅 (irelia): shimmering porcelain feather-blades
        .irelia_q => heroSkill(-21, 0.14, 0.15, &.{&.{ .{ .clip = "p1_dishes_04", .rate = 1.55, .hp = 900, .len = 0.18 }, .{ .clip = "sfx100v2_air_03", .rate = 1.75, .len = 0.18, .db = -4 } }}),
        .irelia_w => heroSkill(-20, 0.20, 0.18, &.{&.{ .{ .clip = "p1_dishes_01", .rate = 1.3, .rev = true, .len = 0.35 }, .{ .clip = "bfh1_glass_falling_03", .rate = 1.2, .at = 0.12, .db = -5, .len = 0.3 } }}),
        .irelia_e => heroSkill(-19, 0.20, 0.20, &.{&.{ .{ .clip = "p1_glass_02", .rate = 1.75 }, .{ .clip = "p1_dishes_03", .rate = 1.4, .at = 0.04, .db = -3, .len = 0.28 }, .{ .clip = "p1_bell_02", .rate = 1.65, .at = 0.06, .db = -5 } }}),
        .irelia_r => heroUlt(-15, &.{&.{ .{ .clip = "bfh1_glass_breaking_01", .rate = 1.25, .len = 0.6 }, .{ .clip = "p1_dishes_02", .rate = 1.35, .at = 0.04 }, .{ .clip = "p1_dishes_04", .rate = 1.5, .at = 0.12, .db = -3 }, .{ .clip = "p1_gong_01", .rate = 1.25, .at = 0.08, .db = -4 } }}),

        // 卡蜜尔 (camille): mechanical scissor-blades & grapple cable
        .camille_q => heroSkill(-19, 0.14, 0.25, &.{&.{ .{ .clip = "rpg_blade_02", .rate = 1.6, .hp = 700 }, .{ .clip = "p1_slam_02", .rate = 1.25, .at = 0.03, .db = -2 }, .{ .clip = "p1_bell_02", .rate = 1.7, .at = 0.04, .db = -6 } }}),
        .camille_w => heroSkill(-21, 0.14, 0.18, &.{&.{ .{ .clip = "sfx100v2_air_02", .rate = 1.25, .len = 0.32 }, .{ .clip = "rpg_blade_02", .rate = 1.15, .at = 0.05 } }}),
        .camille_e => heroSkill(-20, 0.14, 0.20, &.{&.{ .{ .clip = "loop_rolling", .rate = 2.1, .len = 0.34, .hp = 900, .out = 0.12 }, .{ .clip = "p1_dishes_04", .rate = 1.2, .at = 0.03, .db = -4 }, .{ .clip = "sfx100v2_air_03", .rate = 1.4, .at = 0.1, .len = 0.25, .db = -5 } }}),
        .camille_r => heroUlt(-15, &.{&.{ .{ .clip = "p1_slam_02", .rate = 0.72 }, .{ .clip = "p1_bell_02", .rate = 0.75, .at = 0.04 }, .{ .clip = "p1_gong_01", .rate = 0.85, .at = 0.06, .db = -3 }, .{ .clip = "bfh1_glass_breaking_06", .rate = 1.1, .at = 0.05, .db = -7, .len = 0.5 } }}),

        // 德莱厄斯 (darius): heavy blood-iron greataxe & dread execute
        .darius_q => heroSkill(-18, 0.16, 0.35, &.{&.{ .{ .clip = "rpg_blade_02", .rate = 0.52, .lp = 2600 }, .{ .clip = "sfx100v2_air_01", .rate = 0.65, .len = 0.38, .db = -4 }, .{ .clip = "bfh1_hit_06", .rate = 0.7, .at = 0.06, .db = -2 } }}),
        .darius_w => heroSkill(-19, 0.12, 0.32, &.{&.{ .{ .clip = "bfh1_hit_02", .rate = 0.78 }, .{ .clip = "mw_wood_hammer_02", .rate = 0.75, .db = -3 }, .{ .clip = "bfh1_breaking_01", .rate = 0.9, .db = -4, .len = 0.26 } }}),
        .darius_e => heroSkill(-19, 0.14, 0.28, &.{&.{ .{ .clip = "p1_dishes_01", .rate = 0.62, .len = 0.3 }, .{ .clip = "bfh1_rock_falling_02", .rate = 0.75, .at = 0.04, .db = -3 }, .{ .clip = "p1_slam_02", .rate = 0.8, .at = 0.06, .db = -4 } }}),
        .darius_r => heroUlt(-13, &.{&.{ .{ .clip = "p1_slam_02", .rate = 0.55 }, .{ .clip = "bfh1_hit_02", .rate = 0.52, .db = 1 }, .{ .clip = "p1_gong_02", .rate = 0.58, .at = 0.03, .db = -2 }, .{ .clip = "bfh1_breaking_03", .rate = 0.65, .at = 0.04, .db = -3 } }}),

        // 莫德凯撒 (mordekaiser): hollow iron kiln mace & underworld realm gong
        .mordekaiser_q => heroSkill(-17, 0.24, 0.36, &.{&.{ .{ .clip = "p1_pot_02", .rate = 0.55 }, .{ .clip = "bfh1_hit_02", .rate = 0.58, .db = -1 }, .{ .clip = "p1_gong_02", .rate = 0.45, .at = 0.03, .db = -5 } }}),
        .mordekaiser_w => heroSkill(-20, 0.24, 0.22, &.{&.{ .{ .clip = "p1_pot_01", .rate = 0.62 }, .{ .clip = "loop_water_boiling", .rate = 0.55, .lp = 900, .len = 0.48, .out = 0.2, .db = -5 }, .{ .clip = "p1_gong_02", .rate = 0.68, .db = -6 } }}),
        .mordekaiser_e => heroSkill(-19, 0.22, 0.25, &.{&.{ .{ .clip = "rpg_spell_fire_07", .rate = 0.62, .lp = 1800, .len = 0.5 }, .{ .clip = "bfh1_rock_falling_01", .rate = 0.65, .at = 0.08, .db = -4, .len = 0.4 } }}),
        .mordekaiser_r => heroUlt(-13, &.{&.{ .{ .clip = "p1_gong_02", .rate = 0.36 }, .{ .clip = "sfx100v2_thunder_01", .rate = 0.68, .at = 0.04, .len = 1.6, .out = 0.7, .db = -3 }, .{ .clip = "p1_pot_02", .rate = 0.45, .at = 0.05, .db = -4 } }}),

        // 沃利贝尔 (volibear): cracking thunderbolt & beastly lightning
        .volibear_q => heroSkill(-19, 0.16, 0.30, &.{&.{ .{ .clip = "sfx100v2_thunder_01", .rate = 1.45, .len = 0.45, .out = 0.2 }, .{ .clip = "bfh1_hit_06", .rate = 0.85, .db = -3 } }}),
        .volibear_w => heroSkill(-18, 0.14, 0.35, &.{&.{ .{ .clip = "bfh1_breaking_02", .rate = 0.85 }, .{ .clip = "p1_slam_02", .rate = 0.9, .db = -2 }, .{ .clip = "bfh1_glass_breaking_01", .rate = 1.65, .hp = 1600, .len = 0.18, .db = -6 } }}),
        .volibear_e => heroSkill(-16, 0.24, 0.35, &.{&.{ .{ .clip = "sfx100v2_thunder_01", .rate = 1.25, .len = 0.9, .out = 0.45 }, .{ .clip = "bfh1_glass_breaking_01", .rate = 1.4, .hp = 1200, .len = 0.28, .db = -4 }, .{ .clip = "p1_explosion", .rate = 0.9, .at = 0.03, .db = -5, .len = 0.4 } }}),
        .volibear_r => heroUlt(-12, &.{&.{ .{ .clip = "sfx100v2_thunder_01", .rate = 0.82, .len = 1.8, .out = 0.8 }, .{ .clip = "p1_explosion", .rate = 0.58, .at = 0.02 }, .{ .clip = "bfh1_rock_breaking_01", .rate = 0.65, .at = 0.04, .db = -2 }, .{ .clip = "bfh1_glass_breaking_06", .rate = 1.3, .at = 0.03, .hp = 1500, .db = -6, .len = 0.5 } }}),

        // 瑟提 (sett): heavy bronze boxing gauntlets & haymaker blast
        .sett_q => heroSkill(-19, 0.10, 0.38, &.{&.{ .{ .clip = "bfh1_hit_02", .rate = 1.05 }, .{ .clip = "p1_slam_02", .rate = 1.05, .at = 0.02, .db = -2 }, .{ .clip = "mw_wood_hammer_02", .rate = 0.9, .db = -4 } }}),
        .sett_w => heroUlt(-14, &.{&.{ .{ .clip = "p1_explosion", .rate = 0.72, .len = 0.75, .out = 0.3 }, .{ .clip = "bfh1_hit_02", .rate = 0.62, .db = 1 }, .{ .clip = "rpg_spell_fire_03", .rate = 0.85, .at = 0.02, .len = 0.6, .db = -3 } }}),
        .sett_e => heroSkill(-18, 0.14, 0.34, &.{&.{ .{ .clip = "p1_slam_02", .rate = 0.82 }, .{ .clip = "bfh1_hit_08", .rate = 0.78, .at = 0.03 }, .{ .clip = "bfh1_rock_hit_01", .rate = 0.8, .at = 0.05, .db = -3 } }}),
        .sett_r => heroUlt(-12, &.{&.{ .{ .clip = "p1_explosion", .rate = 0.48 }, .{ .clip = "bfh1_hit_02", .rate = 0.5, .db = 1 }, .{ .clip = "bfh1_rock_breaking_01", .rate = 0.55, .at = 0.05 }, .{ .clip = "bfh1_rock_falling_01", .rate = 0.65, .at = 0.18, .db = -3 } }}),

        else => unreachable,
    };
}
