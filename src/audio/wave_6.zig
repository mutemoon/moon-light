const cues = @import("cues.zig");
const hero_cues = @import("hero_cues.zig");
const Cue = cues.Cue;
const Sound = cues.Sound;
const skill = hero_cues.skill;
const ult = hero_cues.ult;

pub fn def(c: Cue) ?Sound {
    return switch (c) {
        .alistar_q => skill(-17, 0.20, 0.36, &.{
            .{ .clip = "cr2_stomp", .rate = 0.72, .lp = 1800, .db = 1, .len = 0.44, .out = 0.14 },
            .{ .clip = "bfh1_rock_breaking_01", .rate = 0.78, .at = 0.02, .db = -1, .len = 0.46, .out = 0.16 },
            .{ .clip = "bfh1_rock_falling_02", .rate = 0.85, .at = 0.06, .hp = 260, .db = -4, .len = 0.38, .out = 0.14 },
            .{ .clip = "sfx100v2_hit_02", .rate = 0.62, .at = 0.01, .lp = 900, .db = -3, .len = 0.28, .out = 0.10 },
        }),
        .alistar_w => skill(-18, 0.16, 0.34, &.{
            .{ .clip = "swh_07", .rate = 0.56, .rate_end = 0.92, .lp = 1600, .db = -3, .len = 0.22, .out = 0.06 },
            .{ .clip = "bfh1_hit_02", .rate = 0.74, .at = 0.03, .db = 1, .len = 0.34, .out = 0.12 },
            .{ .clip = "mw_wood_slam_01", .rate = 0.68, .at = 0.04, .lp = 2200, .db = -2, .len = 0.28, .out = 0.10 },
            .{ .clip = "cr1_roar_01", .rate = 0.82, .at = 0.02, .hp = 180, .lp = 2600, .db = -4, .len = 0.34, .out = 0.14 },
        }),
        .alistar_e => skill(-19, 0.16, 0.28, &.{
            .{ .clip = "bfh1_wood_hit_02", .rate = 0.64, .lp = 900, .len = 0.24, .out = 0.08 },
            .{ .clip = "bfh1_rock_falling_08", .rate = 0.82, .at = 0.03, .hp = 300, .lp = 3600, .db = -3, .len = 0.34, .out = 0.12 },
            .{ .clip = "rpg_stones_02", .rate = 0.76, .at = 0.12, .lp = 2400, .db = -4, .len = 0.36, .out = 0.16 },
            .{ .clip = "cr2_stomp", .rate = 0.90, .at = 0.14, .lp = 1400, .db = -2, .len = 0.30, .out = 0.12 },
        }),
        .alistar_r => ult(-12, 0.30, 0.40, &.{
            .{ .clip = "cr1_roar_01", .rate = 0.58, .db = 1, .len = 0.78, .out = 0.26 },
            .{ .clip = "hrn_02", .rate = 0.68, .rate_end = 0.74, .at = 0.04, .hp = 140, .lp = 2400, .db = -2, .len = 1.15, .in = 0.05, .out = 0.45 },
            .{ .clip = "bfh1_rock_breaking_03", .rate = 0.72, .at = 0.01, .hp = 400, .db = -3, .len = 0.46, .out = 0.18 },
            .{ .clip = "rpg_roar_01", .rate = 0.62, .at = 0.08, .lp = 1200, .db = -2, .len = 0.92, .out = 0.35 },
        }),

        .blitzcrank_q => skill(-17, 0.16, 0.32, &.{
            .{ .clip = "stm_01", .rate = 1.38, .hp = 500, .db = -2, .len = 0.34, .out = 0.12 },
            .{ .clip = "mw_spring_01", .rate = 1.18, .rate_end = 1.55, .at = 0.01, .hp = 400, .len = 0.32, .out = 0.10 },
            .{ .clip = "chn_02", .rate = 1.42, .at = 0.03, .hp = 700, .db = -2, .len = 0.36, .out = 0.14 },
            .{ .clip = "elc_hit", .rate = 1.28, .at = 0.06, .db = -3, .len = 0.26, .out = 0.10 },
        }),
        .blitzcrank_w => skill(-19, 0.14, 0.24, &.{
            .{ .clip = "elc_turbo", .rate = 0.88, .rate_end = 1.48, .from = 0.10, .hp = 260, .lp = 6200, .len = 0.56, .out = 0.20 },
            .{ .clip = "stm_02", .rate = 1.15, .at = 0.02, .hp = 800, .db = -3, .len = 0.44, .out = 0.18 },
            .{ .clip = "loop_machine_02", .rate = 1.12, .rate_end = 1.46, .at = 0.04, .lp = 3600, .db = -4, .len = 0.48, .out = 0.18 },
        }),
        .blitzcrank_e => skill(-17, 0.14, 0.36, &.{
            .{ .clip = "p1_slam_04", .rate = 0.82, .db = 1, .len = 0.30, .out = 0.10 },
            .{ .clip = "elc_ground", .rate = 1.12, .at = 0.02, .db = -1, .len = 0.28, .out = 0.10 },
            .{ .clip = "p1_spring_03", .rate = 0.92, .rate_end = 1.38, .at = 0.01, .hp = 350, .db = -3, .len = 0.32, .out = 0.12 },
            .{ .clip = "mw_hammer_02", .rate = 0.84, .at = 0.03, .db = -3, .len = 0.24, .out = 0.08 },
        }),
        .blitzcrank_r => ult(-12, 0.28, 0.42, &.{
            .{ .clip = "elc_boom", .rate = 0.86, .lp = 3200, .db = 1, .len = 0.95, .out = 0.38 },
            .{ .clip = "elc_crackle", .rate = 0.95, .at = 0.02, .hp = 1400, .len = 0.65, .out = 0.22 },
            .{ .clip = "spl_elec_01", .rate = 1.08, .at = 0.05, .hp = 600, .db = -2, .len = 1.05, .out = 0.44 },
            .{ .clip = "stm_03", .rate = 0.78, .at = 0.04, .hp = 900, .db = -5, .len = 0.80, .out = 0.34 },
        }),

        .janna_q => skill(-18, 0.22, 0.16, &.{
            .{ .clip = "sfx100v2_air_01", .rate = 0.88, .rate_end = 1.42, .from = 0.20, .hp = 380, .len = 0.60, .in = 0.04, .out = 0.24 },
            .{ .clip = "bat_swish_03", .rate = 1.12, .rate_end = 1.55, .at = 0.02, .hp = 450, .db = -2, .len = 0.44, .out = 0.16 },
            .{ .clip = "swh_05", .rate = 1.25, .at = 0.08, .hp = 600, .db = -4, .len = 0.24, .out = 0.10 },
        }),
        .janna_w => skill(-20, 0.18, 0.12, &.{
            .{ .clip = "bat_swish_02", .rate = 1.48, .hp = 700, .len = 0.32, .out = 0.12 },
            .{ .clip = "sfx100v2_air_03", .rate = 1.32, .rate_end = 1.68, .at = 0.02, .hp = 900, .db = -2, .len = 0.30, .out = 0.12 },
            .{ .clip = "chm_02", .rate = 1.62, .at = 0.04, .hp = 1100, .db = -5, .len = 0.34, .out = 0.16 },
        }),
        .janna_e => skill(-19, 0.22, 0.12, &.{
            .{ .clip = "sfx100v2_air_02", .rate = 1.15, .rev = true, .hp = 500, .db = -2, .len = 0.42, .in = 0.08, .out = 0.14 },
            .{ .clip = "shd_01", .rate = 1.28, .at = 0.04, .hp = 450, .db = -1, .len = 0.44, .out = 0.20 },
            .{ .clip = "p1_glass_03", .rate = 1.42, .at = 0.06, .hp = 1000, .db = -5, .len = 0.36, .out = 0.16 },
        }),
        .janna_r => ult(-14, 0.32, 0.18, &.{
            .{ .clip = "sfx100v2_air_01", .rate = 1.26, .rate_end = 0.84, .hp = 320, .len = 1.15, .out = 0.48 },
            .{ .clip = "bat_swish_04", .rate = 0.72, .lp = 3400, .db = -1, .len = 0.52, .out = 0.20 },
            .{ .clip = "spl_heal", .rate = 1.05, .at = 0.06, .hp = 300, .db = -2, .len = 1.18, .in = 0.08, .out = 0.48 },
            .{ .clip = "chm_04", .rate = 1.18, .at = 0.10, .hp = 700, .db = -4, .len = 1.10, .out = 0.50 },
        }),

        .karma_q => skill(-18, 0.18, 0.24, &.{
            .{ .clip = "shd_06", .rate = 1.18, .hp = 320, .len = 0.42, .out = 0.16 },
            .{ .clip = "shd_08", .rate = 1.08, .at = 0.04, .hp = 400, .db = -2, .len = 0.44, .out = 0.18 },
            .{ .clip = "bfh1_hit_06", .rate = 1.12, .at = 0.05, .lp = 2400, .db = -4, .len = 0.28, .out = 0.12 },
        }),
        .karma_w => skill(-19, 0.20, 0.18, &.{
            .{ .clip = "p1_glass_03", .rate = 0.96, .rate_end = 1.18, .hp = 280, .db = -1, .len = 0.54, .out = 0.22 },
            .{ .clip = "sf2_06", .rate = 1.18, .at = 0.02, .hp = 450, .lp = 3600, .db = -4, .len = 0.48, .out = 0.20 },
            .{ .clip = "chm_03", .rate = 1.15, .at = 0.06, .hp = 600, .db = -4, .len = 0.44, .out = 0.20 },
        }),
        .karma_e => skill(-19, 0.20, 0.14, &.{
            .{ .clip = "bat_swish_04", .rate = 1.35, .rate_end = 1.72, .hp = 500, .db = -3, .len = 0.26, .out = 0.10 },
            .{ .clip = "shd_01", .rate = 1.12, .at = 0.02, .hp = 300, .db = -1, .len = 0.44, .out = 0.20 },
            .{ .clip = "chm_01", .rate = 1.24, .at = 0.03, .hp = 600, .db = -3, .len = 0.42, .out = 0.20 },
        }),
        .karma_r => ult(-15, 0.28, 0.22, &.{
            .{ .clip = "p1_gong_01", .rate = 0.88, .len = 0.96, .out = 0.42 },
            .{ .clip = "shd_09", .rate = 0.92, .rate_end = 1.18, .at = 0.03, .hp = 400, .db = -2, .len = 0.92, .in = 0.04, .out = 0.40 },
            .{ .clip = "rp2_magic", .rate = 0.96, .at = 0.05, .hp = 300, .db = -3, .len = 0.86, .out = 0.36 },
            .{ .clip = "p1_bell_02", .rate = 1.28, .at = 0.09, .hp = 800, .db = -4, .len = 0.72, .out = 0.34 },
        }),

        .leona_q => skill(-18, 0.18, 0.32, &.{
            .{ .clip = "mw_metal_slam", .rate = 0.96, .db = 1, .len = 0.36, .out = 0.12 },
            .{ .clip = "swd_clash_01", .rate = 1.18, .at = 0.02, .hp = 700, .db = -2, .len = 0.34, .out = 0.14 },
            .{ .clip = "rpg_spell_fire_07", .rate = 1.32, .at = 0.01, .hp = 450, .db = -5, .len = 0.30, .out = 0.12 },
        }),
        .leona_w => skill(-18, 0.22, 0.26, &.{
            .{ .clip = "shd_01", .rate = 0.88, .rate_end = 1.05, .lp = 3600, .db = -1, .len = 0.48, .out = 0.20 },
            .{ .clip = "rpg_spell_fire_02", .rate = 0.95, .at = 0.03, .hp = 350, .lp = 4800, .db = -3, .len = 0.50, .in = 0.06, .out = 0.22 },
            .{ .clip = "p1_bell_01", .rate = 0.82, .at = 0.04, .hp = 500, .db = -4, .len = 0.46, .out = 0.22 },
            .{ .clip = "mw_metal_hit_02", .rate = 0.86, .db = -2, .len = 0.26, .out = 0.10 },
        }),
        .leona_e => skill(-18, 0.20, 0.28, &.{
            .{ .clip = "rp2_unsheathe_02", .rate = 1.28, .hp = 600, .len = 0.34, .out = 0.10 },
            .{ .clip = "swd_slash_04", .rate = 1.12, .rate_end = 1.48, .at = 0.03, .hp = 500, .db = -2, .len = 0.38, .out = 0.14 },
            .{ .clip = "rpg_spell_fire_01", .rate = 1.25, .at = 0.02, .hp = 600, .db = -4, .len = 0.40, .out = 0.18 },
            .{ .clip = "wep_clash_04", .rate = 1.15, .at = 0.08, .db = -3, .len = 0.28, .out = 0.12 },
        }),
        .leona_r => ult(-12, 0.32, 0.38, &.{
            .{ .clip = "rpg_spell_fire_03", .rate = 1.15, .rate_end = 0.68, .db = -1, .len = 0.95, .in = 0.04, .out = 0.38 },
            .{ .clip = "p1_explosion", .rate = 0.62, .at = 0.05, .lp = 3400, .db = 1, .len = 0.72, .out = 0.28 },
            .{ .clip = "p1_gong_01", .rate = 0.74, .at = 0.03, .hp = 260, .db = -2, .len = 1.15, .out = 0.48 },
            .{ .clip = "p1_bell_03", .rate = 0.88, .at = 0.08, .hp = 900, .db = -4, .len = 1.05, .out = 0.46 },
        }),

        .lulu_q => skill(-19, 0.18, 0.14, &.{
            .{ .clip = "shd_07", .rate = 1.56, .hp = 600, .len = 0.36, .out = 0.14 },
            .{ .clip = "sf2_20a", .rate = 1.38, .at = 0.05, .hp = 900, .db = -2, .len = 0.26, .out = 0.10 },
            .{ .clip = "kjng_steel_03", .rate = 1.68, .at = 0.02, .hp = 800, .db = -4, .len = 0.34, .out = 0.14 },
        }),
        .lulu_w => skill(-19, 0.18, 0.14, &.{
            .{ .clip = "cr1_cute_01", .rate = 1.32, .hp = 450, .db = -1, .len = 0.34, .out = 0.12 },
            .{ .clip = "p1_weird_01", .rate = 1.12, .rate_end = 1.62, .at = 0.03, .hp = 500, .db = -1, .len = 0.30, .out = 0.10 },
            .{ .clip = "kjng_steel_01", .rate = 1.52, .at = 0.06, .hp = 700, .db = -4, .len = 0.38, .out = 0.16 },
        }),
        .lulu_e => skill(-20, 0.18, 0.12, &.{
            .{ .clip = "cr1_cute_02", .rate = 1.44, .hp = 600, .db = -2, .len = 0.34, .out = 0.14 },
            .{ .clip = "shd_05", .rate = 1.52, .at = 0.02, .hp = 500, .db = -1, .len = 0.38, .out = 0.16 },
            .{ .clip = "rpg_gem_03", .rate = 1.58, .at = 0.05, .hp = 800, .db = -3, .len = 0.28, .out = 0.12 },
        }),
        .lulu_r => ult(-14, 0.28, 0.24, &.{
            .{ .clip = "sf1_tp_02", .rate = 0.78, .rate_end = 1.48, .len = 0.96, .in = 0.04, .out = 0.38 },
            .{ .clip = "p1_weird_03", .rate = 0.72, .rate_end = 1.28, .at = 0.02, .db = -1, .len = 0.78, .out = 0.28 },
            .{ .clip = "bfh1_hit_01", .rate = 0.76, .at = 0.08, .lp = 2000, .db = -2, .len = 0.56, .out = 0.24 },
            .{ .clip = "kjng_steel_02", .rate = 1.38, .at = 0.12, .hp = 600, .db = -3, .len = 0.88, .out = 0.40 },
        }),

        .milio_q => skill(-18, 0.18, 0.24, &.{
            .{ .clip = "bfh1_wood_hit_02", .rate = 1.12, .lp = 1800, .len = 0.24, .out = 0.08 },
            .{ .clip = "rpg_spell_fire_01", .rate = 1.24, .rate_end = 0.92, .at = 0.02, .lp = 4200, .len = 0.48, .out = 0.18 },
            .{ .clip = "p1_pot_01", .rate = 1.18, .at = 0.09, .lp = 2600, .db = -3, .len = 0.28, .out = 0.10 },
            .{ .clip = "rpg_spell_fire_07", .rate = 1.08, .at = 0.14, .lp = 3600, .db = -2, .len = 0.38, .out = 0.16 },
        }),
        .milio_w => skill(-19, 0.22, 0.14, &.{
            .{ .clip = "rpg_spell_fire_05", .rate = 0.92, .hp = 260, .lp = 3400, .db = -1, .len = 0.56, .in = 0.05, .out = 0.26 },
            .{ .clip = "heal_restore", .rate = 1.04, .at = 0.04, .lp = 3800, .db = -1, .len = 0.58, .in = 0.06, .out = 0.26 },
            .{ .clip = "chm_04", .rate = 1.12, .at = 0.06, .lp = 4200, .db = -4, .len = 0.50, .out = 0.24 },
        }),
        .milio_e => skill(-20, 0.18, 0.14, &.{
            .{ .clip = "rpg_spell_fire_02", .rate = 1.38, .hp = 350, .lp = 3800, .db = -2, .len = 0.36, .out = 0.16 },
            .{ .clip = "shd_02", .rate = 1.32, .at = 0.02, .hp = 300, .lp = 3600, .db = -2, .len = 0.40, .out = 0.18 },
            .{ .clip = "rpg_gem_01", .rate = 1.36, .at = 0.05, .hp = 600, .db = -4, .len = 0.26, .out = 0.12 },
        }),
        .milio_r => ult(-14, 0.32, 0.20, &.{
            .{ .clip = "rpg_spell_fire_04", .rate = 0.86, .rate_end = 1.08, .hp = 200, .lp = 3800, .len = 1.15, .in = 0.08, .out = 0.46 },
            .{ .clip = "heal_words", .rate = 1.12, .at = 0.04, .hp = 260, .lp = 4200, .db = -1, .len = 1.22, .in = 0.10, .out = 0.50 },
            .{ .clip = "chm_02", .rate = 1.06, .at = 0.08, .lp = 4800, .db = -2, .len = 1.08, .out = 0.48 },
            .{ .clip = "p1_bell_01", .rate = 1.18, .at = 0.12, .hp = 500, .lp = 4600, .db = -4, .len = 0.96, .out = 0.44 },
        }),

        .morgana_q => skill(-18, 0.22, 0.22, &.{
            .{ .clip = "rp2_shade_01", .rate = 1.08, .lp = 3400, .len = 0.42, .out = 0.16 },
            .{ .clip = "p1_glass_01", .rate = 0.82, .rate_end = 0.66, .at = 0.02, .hp = 240, .lp = 3600, .db = -2, .len = 0.48, .out = 0.20 },
            .{ .clip = "rpg_chain_01", .rate = 1.12, .at = 0.07, .hp = 900, .db = -4, .len = 0.32, .out = 0.14 },
        }),
        .morgana_w => skill(-19, 0.22, 0.24, &.{
            .{ .clip = "rp2_spell", .rate = 0.72, .hp = 180, .lp = 2800, .db = -1, .len = 0.56, .out = 0.24 },
            .{ .clip = "rpg_spell_fire_06", .rate = 0.74, .at = 0.03, .hp = 400, .lp = 2600, .db = -3, .len = 0.52, .out = 0.24 },
            .{ .clip = "ghs_breath", .rate = 0.76, .at = 0.05, .hp = 320, .lp = 2200, .db = -4, .len = 0.56, .in = 0.05, .out = 0.26 },
        }),
        .morgana_e => skill(-19, 0.24, 0.16, &.{
            .{ .clip = "shd_03", .rate = 0.78, .rate_end = 0.92, .lp = 2800, .len = 0.52, .out = 0.22 },
            .{ .clip = "p1_bell_02", .rate = 0.74, .at = 0.03, .hp = 300, .lp = 3400, .db = -3, .len = 0.54, .in = 0.04, .out = 0.24 },
            .{ .clip = "p1_glass_04", .rate = 0.68, .at = 0.02, .hp = 600, .lp = 3800, .db = -5, .len = 0.42, .out = 0.20 },
        }),
        .morgana_r => ult(-13, 0.32, 0.32, &.{
            .{ .clip = "chn_01", .rate = 0.94, .hp = 350, .db = 1, .len = 0.96, .out = 0.36 },
            .{ .clip = "rp2_shade_03", .rate = 0.66, .at = 0.03, .lp = 2800, .db = -1, .len = 1.08, .out = 0.42 },
            .{ .clip = "p1_gong_02", .rate = 0.62, .at = 0.06, .lp = 2400, .db = -2, .len = 1.15, .out = 0.48 },
            .{ .clip = "rpg_chain_01", .rate = 0.78, .at = 0.14, .hp = 800, .db = -3, .len = 0.72, .out = 0.28 },
        }),

        .nami_q => skill(-18, 0.22, 0.14, &.{
            .{ .clip = "ws_bubble_01", .rate = 1.12, .rate_end = 1.48, .hp = 260, .len = 0.48, .out = 0.18 },
            .{ .clip = "p1_plop_02", .rate = 1.18, .at = 0.02, .hp = 400, .db = -2, .len = 0.30, .out = 0.10 },
            .{ .clip = "ws_splash_05", .rate = 1.24, .at = 0.06, .hp = 450, .db = -3, .len = 0.42, .out = 0.18 },
            .{ .clip = "chm_01", .rate = 1.48, .at = 0.05, .hp = 1000, .db = -6, .len = 0.38, .out = 0.18 },
        }),
        .nami_w => skill(-19, 0.22, 0.12, &.{
            .{ .clip = "ws_splash_02", .rate = 1.32, .hp = 400, .len = 0.44, .out = 0.18 },
            .{ .clip = "ws_bubble_03", .rate = 1.15, .at = 0.04, .hp = 500, .db = -2, .len = 0.44, .out = 0.18 },
            .{ .clip = "heal_restore", .rate = 1.22, .at = 0.05, .hp = 450, .db = -3, .len = 0.48, .out = 0.22 },
        }),
        .nami_e => skill(-20, 0.20, 0.10, &.{
            .{ .clip = "ws_bubble_02", .rate = 1.36, .hp = 350, .db = -1, .len = 0.34, .out = 0.12 },
            .{ .clip = "ws_bubble_02", .rate = 1.62, .at = 0.08, .hp = 450, .db = -3, .len = 0.30, .out = 0.12 },
            .{ .clip = "sfx100v2_loop_water_02", .rate = 1.28, .from = 0.25, .at = 0.02, .hp = 500, .lp = 4800, .db = -3, .len = 0.48, .out = 0.22 },
            .{ .clip = "rpg_gem_02", .rate = 1.44, .at = 0.06, .hp = 900, .db = -5, .len = 0.28, .out = 0.12 },
        }),
        .nami_r => ult(-13, 0.34, 0.28, &.{
            .{ .clip = "ws_water_01", .rate = 0.78, .rate_end = 0.96, .from = 0.15, .hp = 140, .db = 1, .len = 1.30, .in = 0.06, .out = 0.52 },
            .{ .clip = "ws_splash_01", .rate = 0.72, .at = 0.06, .lp = 4800, .db = -1, .len = 1.08, .out = 0.44 },
            .{ .clip = "ws_splash_03", .rate = 0.88, .at = 0.16, .hp = 400, .db = -3, .len = 0.96, .out = 0.42 },
            .{ .clip = "hrn_01", .rate = 0.76, .at = 0.02, .hp = 260, .lp = 2400, .db = -5, .len = 1.05, .in = 0.10, .out = 0.46 },
        }),

        .nautilus_q => skill(-17, 0.22, 0.34, &.{
            .{ .clip = "chn_01", .rate = 0.78, .rate_end = 1.12, .lp = 4200, .db = 1, .len = 0.52, .out = 0.16 },
            .{ .clip = "mw_metal_slam", .rate = 0.64, .at = 0.03, .lp = 2400, .len = 0.38, .out = 0.14 },
            .{ .clip = "ws_splash_02", .rate = 0.74, .at = 0.04, .hp = 250, .lp = 3600, .db = -4, .len = 0.44, .out = 0.18 },
            .{ .clip = "rpg_chain_02", .rate = 0.82, .at = 0.08, .hp = 900, .db = -5, .len = 0.32, .out = 0.12 },
        }),
        .nautilus_w => skill(-18, 0.24, 0.26, &.{
            .{ .clip = "p1_metal_07", .rate = 0.56, .lp = 1600, .len = 0.52, .out = 0.22 },
            .{ .clip = "shd_04", .rate = 0.68, .at = 0.02, .lp = 1800, .db = -2, .len = 0.54, .in = 0.04, .out = 0.24 },
            .{ .clip = "loop_water_boiling", .rate = 0.58, .at = 0.05, .hp = 160, .lp = 2200, .db = -4, .len = 0.48, .out = 0.22 },
            .{ .clip = "chn_02", .rate = 0.62, .at = 0.04, .lp = 2800, .db = -5, .len = 0.40, .out = 0.18 },
        }),
        .nautilus_e => skill(-18, 0.22, 0.32, &.{
            .{ .clip = "ws_splash_01", .rate = 0.66, .lp = 3800, .len = 0.42, .out = 0.16 },
            .{ .clip = "bg_bang_03", .rate = 0.68, .at = 0.02, .lp = 1400, .db = -1, .len = 0.38, .out = 0.16 },
            .{ .clip = "ws_splash_04", .rate = 0.78, .at = 0.14, .lp = 3400, .db = -2, .len = 0.40, .out = 0.16 },
            .{ .clip = "ws_splash_03", .rate = 0.90, .at = 0.26, .lp = 3200, .db = -3, .len = 0.38, .out = 0.18 },
        }),
        .nautilus_r => ult(-12, 0.34, 0.40, &.{
            .{ .clip = "p1_gong_02", .rate = 0.54, .rate_end = 0.46, .lp = 1800, .db = -2, .len = 0.95, .out = 0.42 },
            .{ .clip = "sf1_exp_01", .rate = 0.66, .at = 0.08, .lp = 1600, .db = 1, .len = 1.05, .out = 0.44 },
            .{ .clip = "ws_water_01", .rate = 0.56, .at = 0.04, .hp = 200, .lp = 3200, .db = -3, .len = 1.15, .in = 0.06, .out = 0.48 },
            .{ .clip = "chn_03", .rate = 0.58, .at = 0.12, .hp = 350, .lp = 3600, .db = -4, .len = 0.88, .out = 0.36 },
        }),

        .rakan_q => skill(-19, 0.16, 0.16, &.{
            .{ .clip = "wep_arrow_01", .rate = 1.46, .hp = 600, .len = 0.30, .out = 0.10 },
            .{ .clip = "swh_01", .rate = 1.54, .hp = 700, .db = -3, .len = 0.22, .out = 0.08 },
            .{ .clip = "chm_02", .rate = 1.52, .at = 0.04, .hp = 900, .db = -3, .len = 0.36, .out = 0.16 },
        }),
        .rakan_w => skill(-18, 0.20, 0.24, &.{
            .{ .clip = "krpg_cloth", .rate = 1.36, .hp = 400, .db = -3, .len = 0.32, .out = 0.10 },
            .{ .clip = "chm_03", .rate = 0.92, .at = 0.06, .db = 1, .len = 0.34, .out = 0.12 },
            .{ .clip = "p1_slam_04", .rate = 0.96, .at = 0.07, .lp = 2400, .db = -2, .len = 0.28, .out = 0.10 },
            .{ .clip = "p1_bell_02", .rate = 1.32, .at = 0.09, .hp = 700, .db = -4, .len = 0.38, .out = 0.18 },
        }),
        .rakan_e => skill(-20, 0.16, 0.14, &.{
            .{ .clip = "rp2_swing_01", .rate = 1.38, .rate_end = 1.74, .hp = 500, .db = -1, .len = 0.26, .out = 0.08 },
            .{ .clip = "wep_arrow_02", .rate = 1.52, .at = 0.02, .hp = 900, .db = -4, .len = 0.28, .out = 0.12 },
            .{ .clip = "shd_01", .rate = 1.44, .at = 0.04, .hp = 500, .db = -2, .len = 0.36, .out = 0.16 },
        }),
        .rakan_r => ult(-14, 0.28, 0.22, &.{
            .{ .clip = "krpg_cloth", .rate = 1.05, .rate_end = 1.48, .hp = 350, .db = -2, .len = 0.62, .out = 0.24 },
            .{ .clip = "chm_03", .rate = 1.18, .rate_end = 1.56, .at = 0.02, .hp = 500, .len = 1.02, .out = 0.44 },
            .{ .clip = "hrn_02", .rate = 1.08, .at = 0.05, .db = -1, .len = 0.72, .out = 0.30 },
            .{ .clip = "shd_06", .rate = 1.24, .at = 0.08, .hp = 650, .db = -3, .len = 0.96, .out = 0.42 },
        }),

        .rell_q => skill(-17, 0.18, 0.36, &.{
            .{ .clip = "wep_scrape_01", .rate = 1.32, .hp = 600, .db = -3, .len = 0.30, .out = 0.10 },
            .{ .clip = "mw_hammer_01", .rate = 0.78, .at = 0.03, .db = 1, .len = 0.36, .out = 0.12 },
            .{ .clip = "bfh1_glass_brk_02", .rate = 0.92, .at = 0.05, .hp = 800, .db = -2, .len = 0.32, .out = 0.14 },
            .{ .clip = "elc_snap", .rate = 1.15, .at = 0.02, .hp = 1000, .db = -5, .len = 0.28, .out = 0.10 },
        }),
        .rell_w => skill(-17, 0.22, 0.36, &.{
            .{ .clip = "rp2_chainmail", .rate = 0.76, .rate_end = 0.54, .db = -2, .len = 0.42, .out = 0.14 },
            .{ .clip = "mw_metal_sheet", .rate = 0.68, .at = 0.04, .len = 0.42, .out = 0.16 },
            .{ .clip = "p1_slam_02", .rate = 0.64, .at = 0.06, .lp = 2000, .db = 1, .len = 0.46, .out = 0.18 },
            .{ .clip = "mw_metal_hit_03", .rate = 0.74, .at = 0.10, .hp = 500, .db = -3, .len = 0.30, .out = 0.12 },
        }),
        .rell_e => skill(-19, 0.16, 0.26, &.{
            .{ .clip = "shd_08", .rate = 0.92, .rate_end = 1.38, .hp = 260, .lp = 4200, .db = -2, .len = 0.48, .out = 0.18 },
            .{ .clip = "rp2_metal_ring", .rate = 0.96, .at = 0.03, .hp = 500, .db = -3, .len = 0.42, .out = 0.18 },
            .{ .clip = "mw_metal_hit_01", .rate = 1.12, .at = 0.06, .db = -2, .len = 0.26, .out = 0.10 },
            .{ .clip = "swh_04", .rate = 0.90, .rate_end = 1.35, .hp = 350, .db = -4, .len = 0.24, .out = 0.08 },
        }),
        .rell_r => ult(-13, 0.30, 0.40, &.{
            .{ .clip = "mw_metal_sheet", .rate = 0.62, .rev = true, .len = 0.76, .in = 0.14, .out = 0.16 },
            .{ .clip = "elc_turbo", .rate = 0.74, .rate_end = 1.26, .hp = 160, .lp = 4800, .db = -1, .len = 1.15, .in = 0.08, .out = 0.42 },
            .{ .clip = "mw_metal_slam", .rate = 0.56, .at = 0.16, .lp = 2400, .db = 1, .len = 0.78, .out = 0.32 },
            .{ .clip = "rp2_chainmail", .rate = 0.65, .rev = true, .at = 0.06, .hp = 500, .db = -3, .len = 0.82, .in = 0.18, .out = 0.22 },
        }),

        .renata_q => skill(-18, 0.14, 0.26, &.{
            .{ .clip = "gun_pistol", .rate = 1.34, .hp = 380, .lp = 5400, .len = 0.28, .out = 0.10 },
            .{ .clip = "krpg_latch", .rate = 1.18, .at = 0.04, .hp = 700, .db = -2, .len = 0.24, .out = 0.08 },
            .{ .clip = "ws_slime_04", .rate = 1.35, .at = 0.05, .hp = 600, .db = -4, .len = 0.30, .out = 0.12 },
            .{ .clip = "sf1_shoot_02", .rate = 0.95, .at = 0.01, .hp = 900, .db = -5, .len = 0.22, .out = 0.08 },
        }),
        .renata_w => skill(-19, 0.16, 0.22, &.{
            .{ .clip = "stm_02", .rate = 1.48, .hp = 900, .db = -1, .len = 0.36, .out = 0.14 },
            .{ .clip = "rp2_bubble_01", .rate = 1.24, .rate_end = 1.62, .at = 0.03, .hp = 400, .db = -2, .len = 0.42, .out = 0.16 },
            .{ .clip = "elc_tp", .rate = 0.92, .at = 0.02, .lp = 3600, .db = -3, .len = 0.38, .out = 0.16 },
            .{ .clip = "bfh1_hit_07", .rate = 0.72, .at = 0.06, .lp = 1200, .db = -4, .len = 0.30, .out = 0.12 },
        }),
        .renata_e => skill(-19, 0.18, 0.22, &.{
            .{ .clip = "sf1_rocket_01", .rate = 1.42, .hp = 300, .lp = 4200, .db = -1, .len = 0.42, .out = 0.16 },
            .{ .clip = "ws_slime_01", .rate = 1.18, .at = 0.06, .hp = 500, .db = -3, .len = 0.38, .out = 0.16 },
            .{ .clip = "shd_02", .rate = 1.16, .at = 0.05, .lp = 3000, .db = -3, .len = 0.40, .out = 0.18 },
        }),
        .renata_r => ult(-13, 0.30, 0.30, &.{
            .{ .clip = "stm_03", .rate = 0.62, .from = 0.12, .hp = 300, .lp = 5600, .len = 1.18, .in = 0.06, .out = 0.45 },
            .{ .clip = "ws_slime_03", .rate = 0.68, .at = 0.05, .lp = 3200, .db = -3, .len = 0.82, .out = 0.34 },
            .{ .clip = "shd_07", .rate = 0.72, .rate_end = 0.56, .at = 0.08, .hp = 450, .lp = 4800, .db = -2, .len = 1.05, .in = 0.08, .out = 0.44 },
            .{ .clip = "bg_fw_01", .rate = 0.68, .at = 0.02, .lp = 1800, .db = -2, .len = 0.85, .out = 0.36 },
        }),

        .senna_q => skill(-17, 0.20, 0.30, &.{
            .{ .clip = "gun2_mosin", .rate = 1.18, .lp = 5800, .len = 0.42, .out = 0.16 },
            .{ .clip = "sf1_shoot_01", .rate = 1.15, .at = 0.01, .hp = 700, .db = -2, .len = 0.32, .out = 0.12 },
            .{ .clip = "chm_01", .rate = 1.38, .at = 0.04, .hp = 900, .db = -5, .len = 0.44, .out = 0.20 },
            .{ .clip = "ghs_breath", .rate = 1.35, .at = 0.02, .hp = 500, .lp = 3400, .db = -6, .len = 0.36, .out = 0.16 },
        }),
        .senna_w => skill(-18, 0.22, 0.24, &.{
            .{ .clip = "rp2_shade_02", .rate = 0.92, .lp = 3200, .len = 0.48, .out = 0.20 },
            .{ .clip = "ghs_breath", .rate = 0.84, .rate_end = 0.68, .at = 0.03, .hp = 260, .lp = 2800, .db = -2, .len = 0.54, .out = 0.24 },
            .{ .clip = "sf1_shoot_02", .rate = 0.88, .hp = 600, .db = -4, .len = 0.26, .out = 0.10 },
            .{ .clip = "bfh1_breaking_02", .rate = 0.78, .at = 0.14, .lp = 2400, .db = -3, .len = 0.34, .out = 0.14 },
        }),
        .senna_e => skill(-20, 0.24, 0.14, &.{
            .{ .clip = "ghs_breath", .rate = 0.64, .rev = true, .hp = 220, .lp = 2600, .db = -1, .len = 0.54, .in = 0.10, .out = 0.20 },
            .{ .clip = "rp2_shade_03", .rate = 0.78, .at = 0.05, .lp = 2400, .db = -2, .len = 0.58, .in = 0.06, .out = 0.26 },
            .{ .clip = "sfx100v2_air_02", .rate = 0.72, .at = 0.02, .hp = 400, .lp = 2800, .db = -5, .len = 0.52, .out = 0.24 },
        }),
        .senna_r => ult(-12, 0.32, 0.38, &.{
            .{ .clip = "gun2_mosin", .rate = 0.68, .db = 1, .len = 0.95, .out = 0.36 },
            .{ .clip = "sf2_18a", .rate = 0.78, .rate_end = 0.62, .at = 0.03, .hp = 280, .db = -1, .len = 1.25, .out = 0.48 },
            .{ .clip = "ghs_breath", .rate = 0.56, .at = 0.05, .lp = 2400, .db = -3, .len = 1.18, .in = 0.06, .out = 0.48 },
            .{ .clip = "chm_03", .rate = 0.88, .at = 0.08, .hp = 700, .db = -4, .len = 1.10, .out = 0.48 },
        }),

        .seraphine_q => skill(-18, 0.22, 0.16, &.{
            .{ .clip = "kjng_steel_01", .rate = 1.38, .rate_end = 1.62, .hp = 400, .len = 0.46, .out = 0.18 },
            .{ .clip = "sf2_01a", .rate = 1.22, .at = 0.03, .hp = 700, .db = -3, .len = 0.42, .out = 0.18 },
            .{ .clip = "p1_glass_01", .rate = 1.48, .at = 0.06, .hp = 1000, .db = -5, .len = 0.34, .out = 0.14 },
        }),
        .seraphine_w => skill(-19, 0.24, 0.14, &.{
            .{ .clip = "kjng_steel_02", .rate = 1.05, .hp = 260, .len = 0.56, .in = 0.04, .out = 0.24 },
            .{ .clip = "kjng_steel_03", .rate = 1.32, .at = 0.06, .hp = 450, .db = -3, .len = 0.48, .out = 0.22 },
            .{ .clip = "shd_02", .rate = 1.24, .at = 0.02, .lp = 3600, .db = -3, .len = 0.50, .out = 0.22 },
        }),
        .seraphine_e => skill(-18, 0.20, 0.26, &.{
            .{ .clip = "chm_03", .rate = 0.86, .rate_end = 0.58, .lp = 2800, .db = 1, .len = 0.46, .out = 0.18 },
            .{ .clip = "sf2_08a", .rate = 1.08, .rate_end = 0.72, .at = 0.02, .hp = 350, .db = -2, .len = 0.48, .out = 0.20 },
            .{ .clip = "kjng_steel_01", .rate = 0.76, .at = 0.04, .lp = 2400, .db = -4, .len = 0.42, .out = 0.18 },
        }),
        .seraphine_r => ult(-13, 0.34, 0.24, &.{
            .{ .clip = "heal_restore", .rate = 1.12, .rate_end = 1.26, .hp = 300, .db = 1, .len = 1.02, .in = 0.04, .out = 0.42 },
            .{ .clip = "kjng_steel_02", .rate = 1.18, .at = 0.04, .hp = 350, .db = -2, .len = 1.08, .out = 0.46 },
            .{ .clip = "sf2_16a", .rate = 1.06, .at = 0.06, .hp = 500, .db = -3, .len = 1.18, .in = 0.06, .out = 0.48 },
            .{ .clip = "p1_bell_01", .rate = 0.72, .at = 0.01, .lp = 2400, .db = -2, .len = 0.42, .out = 0.16 },
        }),

        .sona_q => skill(-18, 0.22, 0.18, &.{
            .{ .clip = "kjng_pizz_01", .rate = 1.08, .len = 0.44, .out = 0.16 },
            .{ .clip = "kjng_pizz_01", .rate = 1.62, .at = 0.04, .hp = 400, .db = -2, .len = 0.40, .out = 0.16 },
            .{ .clip = "chm_01", .rate = 1.32, .at = 0.02, .hp = 700, .db = -4, .len = 0.44, .out = 0.20 },
        }),
        .sona_w => skill(-19, 0.24, 0.12, &.{
            .{ .clip = "kjng_pizz_02", .rate = 0.94, .lp = 3600, .len = 0.54, .out = 0.24 },
            .{ .clip = "kjng_pizz_02", .rate = 1.18, .at = 0.06, .lp = 4000, .db = -2, .len = 0.48, .out = 0.22 },
            .{ .clip = "heal_restore", .rate = 1.10, .at = 0.04, .hp = 320, .lp = 4200, .db = -3, .len = 0.56, .out = 0.26 },
        }),
        .sona_e => skill(-20, 0.20, 0.12, &.{
            .{ .clip = "kjng_pizz_03", .rate = 1.24, .hp = 260, .len = 0.42, .out = 0.16 },
            .{ .clip = "kjng_pizz_03", .rate = 1.56, .at = 0.07, .hp = 380, .db = -2, .len = 0.38, .out = 0.16 },
            .{ .clip = "p1_bell_01", .rate = 1.48, .at = 0.10, .hp = 900, .db = -5, .len = 0.38, .out = 0.18 },
            .{ .clip = "swh_03", .rate = 1.42, .at = 0.02, .hp = 600, .db = -6, .len = 0.22, .out = 0.08 },
        }),
        .sona_r => ult(-13, 0.32, 0.28, &.{
            .{ .clip = "kjng_pizz_02", .rate = 0.78, .db = 1, .len = 1.05, .out = 0.42 },
            .{ .clip = "kjng_pizz_03", .rate = 1.18, .at = 0.02, .hp = 300, .len = 0.98, .out = 0.42 },
            .{ .clip = "chm_04", .rate = 1.36, .at = 0.04, .hp = 500, .db = -1, .len = 1.15, .out = 0.48 },
            .{ .clip = "p1_bell_03", .rate = 1.04, .at = 0.03, .hp = 600, .db = -2, .len = 1.18, .out = 0.50 },
        }),

        .soraka_q => skill(-18, 0.24, 0.14, &.{
            .{ .clip = "chm_04", .rate = 1.52, .rate_end = 0.94, .hp = 500, .len = 0.46, .out = 0.18 },
            .{ .clip = "p1_glass_02", .rate = 1.24, .at = 0.07, .hp = 700, .db = -2, .len = 0.36, .out = 0.16 },
            .{ .clip = "chm_02", .rate = 1.36, .at = 0.08, .hp = 600, .db = -3, .len = 0.44, .out = 0.20 },
        }),
        .soraka_w => skill(-19, 0.22, 0.10, &.{
            .{ .clip = "heal_restore", .rate = 1.28, .hp = 360, .len = 0.48, .out = 0.22 },
            .{ .clip = "spl_tp", .rate = 1.16, .at = 0.02, .hp = 450, .lp = 4800, .db = -3, .len = 0.46, .out = 0.20 },
            .{ .clip = "spl_heal", .rate = 1.22, .at = 0.04, .hp = 400, .db = -4, .len = 0.50, .out = 0.22 },
        }),
        .soraka_e => skill(-19, 0.24, 0.14, &.{
            .{ .clip = "spl_tp", .rate = 1.18, .rate_end = 0.86, .hp = 260, .lp = 3600, .db = -1, .len = 0.54, .out = 0.24 },
            .{ .clip = "p1_glass_01", .rate = 1.12, .rev = true, .at = 0.02, .hp = 400, .db = -2, .len = 0.48, .in = 0.10, .out = 0.18 },
            .{ .clip = "p1_glass_04", .rate = 1.32, .at = 0.06, .hp = 800, .db = -4, .len = 0.46, .out = 0.22 },
        }),
        .soraka_r => ult(-13, 0.34, 0.18, &.{
            .{ .clip = "heal_words", .rate = 0.96, .hp = 220, .db = 1, .len = 1.30, .in = 0.06, .out = 0.54 },
            .{ .clip = "chm_01", .rate = 0.94, .at = 0.03, .hp = 400, .db = -1, .len = 1.22, .out = 0.52 },
            .{ .clip = "shd_07", .rate = 1.08, .rate_end = 1.36, .at = 0.06, .hp = 450, .db = -2, .len = 1.18, .in = 0.06, .out = 0.50 },
            .{ .clip = "heal_restore", .rate = 0.88, .at = 0.10, .hp = 300, .db = -2, .len = 1.24, .in = 0.08, .out = 0.54 },
        }),

        else => null,
    };
}
