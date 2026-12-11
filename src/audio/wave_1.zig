const cues = @import("cues.zig");
const hero_cues = @import("hero_cues.zig");
const Cue = cues.Cue;
const Sound = cues.Sound;
const skill = hero_cues.skill;
const ult = hero_cues.ult;

pub fn def(c: Cue) ?Sound {
    return switch (c) {
        .ahri_q => skill(-19, 0.18, 0.14, &.{
            .{ .clip = "shd_05", .rate = 1.28, .rate_end = 1.62, .hp = 450, .len = 0.44, .out = 0.18 },
            .{ .clip = "bat_swish_02", .rate = 1.25, .rate_end = 0.92, .at = 0.02, .db = -4, .hp = 700, .len = 0.34, .out = 0.10 },
            .{ .clip = "rpg_gem_03", .rate = 1.48, .at = 0.06, .db = -5, .len = 0.24, .out = 0.10 },
        }),
        .ahri_w => skill(-20, 0.20, 0.12, &.{
            .{ .clip = "rpg_spell_fire_06", .rate = 1.55, .hp = 900, .lp = 6200, .len = 0.34, .out = 0.16 },
            .{ .clip = "chm_02", .rate = 1.65, .at = 0.03, .db = -3, .len = 0.30, .out = 0.14 },
            .{ .clip = "p1_glass_03", .rate = 1.42, .at = 0.11, .db = -5, .len = 0.26, .out = 0.10 },
            .{ .clip = "swh_02", .rate = 1.30, .at = 0.05, .db = -7, .hp = 260, .len = 0.20 },
        }),
        .ahri_e => skill(-18, 0.24, 0.11, &.{
            .{ .clip = "sfx100v2_air_03", .rate = 1.32, .rate_end = 1.72, .hp = 1200, .lp = 6500, .len = 0.24, .out = 0.08 },
            .{ .clip = "chm_01", .rate = 1.38, .rate_end = 1.52, .at = 0.02, .db = -1, .len = 0.50, .out = 0.24 },
            .{ .clip = "p1_bell_01", .rate = 1.18, .at = 0.08, .db = -4, .lp = 5800, .len = 0.44, .out = 0.22 },
            .{ .clip = "spl_tp", .rate = 1.24, .at = 0.04, .db = -6, .hp = 500, .len = 0.46, .out = 0.22 },
        }),
        .ahri_r => ult(-14, 0.28, 0.20, &.{
            .{ .clip = "shd_07", .rate = 1.20, .rate_end = 1.55, .hp = 400, .len = 0.92, .out = 0.40 },
            .{ .clip = "sfx100v2_air_02", .rate = 1.18, .rate_end = 1.68, .at = 0.02, .db = -4, .hp = 700, .lp = 5500, .len = 0.72, .out = 0.30 },
            .{ .clip = "chm_03", .rate = 1.44, .at = 0.08, .db = -2, .len = 0.84, .out = 0.38 },
            .{ .clip = "sf1_tp_02", .rate = 1.50, .at = 0.16, .db = -4, .len = 0.46, .out = 0.20 },
        }),

        .yasuo_q => skill(-19, 0.14, 0.24, &.{
            .{ .clip = "rpg_blade_01", .rate = 1.38, .hp = 650, .len = 0.24, .out = 0.06 },
            .{ .clip = "swd_slash_03", .rate = 1.42, .at = 0.02, .db = -2, .hp = 900, .len = 0.32, .out = 0.10 },
            .{ .clip = "swh_04", .rate = 1.45, .at = 0.01, .db = -5, .hp = 500, .len = 0.20 },
        }),
        .yasuo_w => skill(-18, 0.22, 0.20, &.{
            .{ .clip = "sfx100v2_air_01", .rate = 0.92, .rate_end = 1.32, .hp = 350, .lp = 4800, .len = 0.62, .out = 0.28 },
            .{ .clip = "bat_swish_03", .rate = 0.88, .at = 0.02, .db = -2, .lp = 3600, .len = 0.50, .out = 0.20 },
            .{ .clip = "rp2_unsheathe_02", .rate = 1.15, .at = 0.04, .db = -6, .hp = 1100, .len = 0.36, .out = 0.14 },
        }),
        .yasuo_e => skill(-21, 0.10, 0.16, &.{
            .{ .clip = "rp2_swing_01", .rate = 1.55, .rate_end = 1.90, .hp = 550, .len = 0.22, .out = 0.06 },
            .{ .clip = "krpg_draw_01", .rate = 1.58, .at = 0.02, .db = -3, .hp = 1000, .len = 0.24, .out = 0.08 },
            .{ .clip = "krpg_cloth", .rate = 1.62, .at = 0.01, .db = -6, .hp = 600, .len = 0.22, .out = 0.08 },
        }),
        .yasuo_r => ult(-13, 0.28, 0.34, &.{
            .{ .clip = "sfx100v2_air_01", .rate = 1.15, .rate_end = 0.72, .hp = 300, .lp = 5200, .len = 1.15, .out = 0.45 },
            .{ .clip = "swd_slash_01", .rate = 1.48, .at = 0.06, .db = -1, .hp = 750, .len = 0.36, .out = 0.10 },
            .{ .clip = "swd_clash_05", .rate = 1.32, .at = 0.24, .db = 0, .hp = 600, .len = 0.46, .out = 0.16 },
            .{ .clip = "bfh1_hit_07", .rate = 0.68, .at = 0.46, .db = 1, .lp = 2600, .len = 0.54, .out = 0.22 },
        }),

        .mel_q => skill(-19, 0.20, 0.16, &.{
            .{ .clip = "rpg_gem_01", .rate = 1.55, .len = 0.22, .out = 0.06 },
            .{ .clip = "p1_glass_01", .rate = 1.45, .at = 0.08, .db = -2, .hp = 800, .len = 0.28, .out = 0.10 },
            .{ .clip = "chm_04", .rate = 1.62, .rate_end = 1.28, .at = 0.04, .db = -3, .hp = 500, .len = 0.46, .out = 0.18 },
            .{ .clip = "rpg_spell_02", .rate = 1.38, .at = 0.18, .db = -4, .len = 0.34, .out = 0.14 },
        }),
        .mel_w => skill(-18, 0.24, 0.18, &.{
            .{ .clip = "shd_02", .rate = 1.35, .rate_end = 1.65, .len = 0.44, .out = 0.18 },
            .{ .clip = "p1_bell_03", .rate = 1.32, .at = 0.02, .db = -2, .hp = 700, .len = 0.46, .out = 0.22 },
            .{ .clip = "bfh1_glass_brk_02", .rate = 1.58, .at = 0.01, .db = -5, .hp = 1400, .len = 0.24, .out = 0.10 },
        }),
        .mel_e => skill(-18, 0.22, 0.20, &.{
            .{ .clip = "shd_06", .rate = 1.12, .rate_end = 0.86, .hp = 450, .len = 0.52, .out = 0.22 },
            .{ .clip = "rpg_spell_fire_01", .rate = 1.18, .at = 0.03, .db = -4, .lp = 4600, .len = 0.42, .out = 0.18 },
            .{ .clip = "rp2_metal_ring", .rate = 1.12, .at = 0.10, .db = -3, .len = 0.38, .out = 0.16 },
        }),
        .mel_r => ult(-13, 0.32, 0.26, &.{
            .{ .clip = "chm_01", .rate = 1.12, .db = -1, .hp = 600, .len = 0.95, .out = 0.42 },
            .{ .clip = "p1_bell_03", .rate = 0.95, .rev = true, .db = -3, .in = 0.08, .len = 0.30, .out = 0.03 },
            .{ .clip = "p1_gong_01", .rate = 0.72, .at = 0.22, .db = 1, .len = 1.12, .out = 0.48 },
            .{ .clip = "elc_boom", .rate = 0.96, .at = 0.24, .db = -1, .lp = 1400, .len = 0.82, .out = 0.38 },
        }),

        .sylas_q => skill(-18, 0.16, 0.30, &.{
            .{ .clip = "chn_01", .rate = 1.32, .hp = 350, .len = 0.36, .out = 0.12 },
            .{ .clip = "rpg_chain_02", .rate = 1.18, .at = 0.06, .db = -2, .hp = 900, .len = 0.34, .out = 0.10 },
            .{ .clip = "elc_hit", .rate = 1.25, .at = 0.18, .db = -1, .lp = 5200, .len = 0.36, .out = 0.16 },
        }),
        .sylas_w => skill(-17, 0.14, 0.32, &.{
            .{ .clip = "bfh1_hit_08", .rate = 0.88, .len = 0.32, .out = 0.10 },
            .{ .clip = "rpg_chain_01", .rate = 1.24, .at = 0.02, .db = -3, .hp = 800, .len = 0.28, .out = 0.10 },
            .{ .clip = "heal_restore", .rate = 1.48, .at = 0.05, .db = -5, .hp = 450, .len = 0.38, .out = 0.18 },
        }),
        .sylas_e => skill(-19, 0.15, 0.26, &.{
            .{ .clip = "chn_02", .rate = 1.38, .rate_end = 1.05, .hp = 450, .len = 0.44, .out = 0.14 },
            .{ .clip = "mw_metal_hit_03", .rate = 1.22, .at = 0.05, .db = -2, .len = 0.26, .out = 0.08 },
            .{ .clip = "shd_04", .rate = 1.30, .at = 0.02, .db = -5, .len = 0.32, .out = 0.14 },
        }),
        .sylas_r => ult(-14, 0.28, 0.30, &.{
            .{ .clip = "chn_03", .rate = 1.08, .rate_end = 1.42, .hp = 400, .len = 0.85, .out = 0.32 },
            .{ .clip = "heal_restore", .rate = 0.92, .rev = true, .at = 0.04, .db = -2, .in = 0.10, .len = 0.44, .out = 0.04 },
            .{ .clip = "sf1_tp_02", .rate = 1.10, .rate_end = 1.55, .at = 0.18, .db = -1, .len = 0.80, .out = 0.34 },
            .{ .clip = "p1_metal_07", .rate = 0.76, .at = 0.02, .db = -3, .len = 0.62, .out = 0.24 },
        }),

        .viego_q => skill(-18, 0.18, 0.28, &.{
            .{ .clip = "wep_unsheathe_02", .rate = 0.95, .len = 0.36, .out = 0.12 },
            .{ .clip = "swd_slash_06", .rate = 0.92, .at = 0.03, .db = -2, .lp = 4600, .len = 0.42, .out = 0.16 },
            .{ .clip = "rp2_shade_02", .rate = 1.22, .at = 0.04, .db = -5, .hp = 400, .len = 0.40, .out = 0.18 },
        }),
        .viego_w => skill(-18, 0.22, 0.24, &.{
            .{ .clip = "rp2_shade_01", .rate = 0.95, .rate_end = 1.38, .len = 0.42, .out = 0.16 },
            .{ .clip = "ghs_breath", .rate = 1.15, .from = 0.15, .at = 0.03, .db = -3, .hp = 350, .lp = 3400, .len = 0.50, .out = 0.22 },
            .{ .clip = "bfh1_hit_06", .rate = 0.78, .at = 0.08, .db = -4, .lp = 2200, .len = 0.34, .out = 0.14 },
        }),
        .viego_e => skill(-20, 0.24, 0.16, &.{
            .{ .clip = "ghs_breath", .rate = 0.78, .rate_end = 0.62, .hp = 250, .lp = 2600, .len = 0.64, .out = 0.30 },
            .{ .clip = "rp2_shade_03", .rate = 0.96, .at = 0.04, .db = -2, .lp = 3200, .len = 0.58, .out = 0.26 },
            .{ .clip = "stm_01", .rate = 0.85, .at = 0.02, .db = -6, .hp = 800, .lp = 3800, .len = 0.52, .out = 0.24 },
        }),
        .viego_r => ult(-12, 0.30, 0.38, &.{
            .{ .clip = "wep_scrape_01", .rate = 1.15, .rate_end = 0.62, .hp = 500, .len = 0.88, .out = 0.36 },
            .{ .clip = "p1_slam_02", .rate = 0.60, .at = 0.06, .db = 1, .len = 0.68, .out = 0.26 },
            .{ .clip = "cr1_howl", .rate = 0.72, .at = 0.04, .db = -3, .lp = 2200, .len = 0.90, .out = 0.38 },
            .{ .clip = "p1_gong_02", .rate = 0.54, .at = 0.08, .db = -4, .lp = 2400, .len = 1.05, .out = 0.48 },
        }),

        .jayce_q => skill(-17, 0.16, 0.34, &.{
            .{ .clip = "swh_06", .rate = 0.75, .len = 0.20, .out = 0.06 },
            .{ .clip = "mw_hammer_01", .rate = 0.72, .at = 0.04, .db = 1, .len = 0.44, .out = 0.16 },
            .{ .clip = "bfh1_rock_breaking_03", .rate = 0.78, .at = 0.05, .db = -3, .lp = 4200, .len = 0.40, .out = 0.16 },
            .{ .clip = "elc_ground", .rate = 1.05, .at = 0.06, .db = -4, .len = 0.26, .out = 0.10 },
        }),
        .jayce_w => skill(-19, 0.18, 0.26, &.{
            .{ .clip = "elc_crackle", .rate = 1.05, .hp = 900, .len = 0.46, .out = 0.18 },
            .{ .clip = "shd_04", .rate = 1.18, .at = 0.02, .db = -2, .hp = 300, .len = 0.56, .out = 0.24 },
            .{ .clip = "elc_hit", .rate = 1.32, .at = 0.05, .db = -4, .len = 0.44, .out = 0.18 },
        }),
        .jayce_e => skill(-17, 0.20, 0.36, &.{
            .{ .clip = "mw_metal_slam", .rate = 0.88, .len = 0.44, .out = 0.16 },
            .{ .clip = "elc_boom", .rate = 1.28, .at = 0.02, .db = 0, .lp = 2400, .len = 0.46, .out = 0.20 },
            .{ .clip = "elc_snap", .rate = 1.15, .at = 0.01, .db = -3, .hp = 1000, .len = 0.30, .out = 0.12 },
        }),
        .jayce_r => ult(-14, 0.22, 0.24, &.{
            .{ .clip = "loop_machine_02", .rate = 1.18, .rate_end = 1.55, .len = 0.42, .out = 0.14 },
            .{ .clip = "krpg_latch", .rate = 0.92, .at = 0.14, .db = -1, .len = 0.24, .out = 0.06 },
            .{ .clip = "shd_05", .rate = 0.95, .rate_end = 1.48, .at = 0.06, .db = -2, .hp = 350, .len = 0.82, .out = 0.34 },
            .{ .clip = "elc_boom", .rate = 1.25, .at = 0.24, .db = -5, .hp = 800, .len = 0.62, .out = 0.26 },
        }),

        .elise_q => skill(-19, 0.14, 0.22, &.{
            .{ .clip = "cr1_spit_01", .rate = 1.32, .hp = 500, .len = 0.34, .out = 0.12 },
            .{ .clip = "rp2_slime_01", .rate = 1.38, .at = 0.03, .db = -2, .len = 0.24, .out = 0.08 },
            .{ .clip = "cr2_bug_01", .rate = 1.45, .at = 0.02, .db = -5, .hp = 1200, .len = 0.24, .out = 0.08 },
        }),
        .elise_w => skill(-18, 0.16, 0.28, &.{
            .{ .clip = "cr2_bug_02", .rate = 1.22, .rate_end = 1.68, .len = 0.26, .out = 0.08 },
            .{ .clip = "ws_slime_04", .rate = 1.05, .at = 0.10, .db = -2, .len = 0.36, .out = 0.14 },
            .{ .clip = "p1_explosion", .rate = 1.35, .at = 0.14, .db = -3, .lp = 2800, .len = 0.36, .out = 0.16 },
        }),
        .elise_e => skill(-19, 0.18, 0.18, &.{
            .{ .clip = "bat_bow", .rate = 1.48, .hp = 700, .len = 0.28, .out = 0.10 },
            .{ .clip = "ws_slime_02", .rate = 1.25, .at = 0.04, .db = -2, .len = 0.34, .out = 0.14 },
            .{ .clip = "stm_03", .rate = 1.42, .rate_end = 1.05, .at = 0.02, .db = -6, .hp = 1600, .len = 0.32, .out = 0.14 },
        }),
        .elise_r => ult(-14, 0.24, 0.28, &.{
            .{ .clip = "cr2_bug_01", .rate = 0.65, .rate_end = 0.92, .len = 0.48, .out = 0.16 },
            .{ .clip = "cr1_alien_03", .rate = 0.78, .at = 0.08, .db = -2, .hp = 500, .len = 0.56, .out = 0.24 },
            .{ .clip = "rp2_bite_02", .rate = 0.85, .at = 0.20, .db = -1, .len = 0.54, .out = 0.22 },
            .{ .clip = "ghs_breath", .rate = 1.38, .from = 0.25, .at = 0.04, .db = -5, .hp = 900, .lp = 4400, .len = 0.82, .out = 0.36 },
        }),

        .nidalee_q => skill(-19, 0.18, 0.22, &.{
            .{ .clip = "bat_swish_04", .rate = 1.18, .rate_end = 1.52, .len = 0.30, .out = 0.10 },
            .{ .clip = "wep_arrow_02", .rate = 0.92, .at = 0.03, .db = -1, .hp = 600, .len = 0.48, .out = 0.20 },
            .{ .clip = "swh_03", .rate = 1.05, .db = -5, .len = 0.20 },
        }),
        .nidalee_w => skill(-21, 0.10, 0.18, &.{
            .{ .clip = "mw_wood_hit_08", .rate = 1.15, .len = 0.26, .out = 0.08 },
            .{ .clip = "mw_wood_brk_01", .rate = 1.38, .at = 0.05, .db = -3, .hp = 600, .len = 0.28, .out = 0.10 },
            .{ .clip = "rpg_item_stone_03", .rate = 1.25, .at = 0.08, .db = -5, .lp = 4800, .len = 0.24, .out = 0.08 },
        }),
        .nidalee_e => skill(-20, 0.20, 0.12, &.{
            .{ .clip = "shd_06", .rate = 1.12, .rate_end = 1.35, .hp = 350, .len = 0.50, .out = 0.22 },
            .{ .clip = "heal_words", .rate = 1.25, .at = 0.03, .db = -3, .lp = 3600, .len = 0.52, .out = 0.24 },
            .{ .clip = "chm_03", .rate = 1.22, .at = 0.08, .db = -6, .hp = 800, .len = 0.42, .out = 0.20 },
        }),
        .nidalee_r => ult(-14, 0.24, 0.32, &.{
            .{ .clip = "cr1_roar_03", .rate = 0.88, .rate_end = 1.12, .len = 0.50, .out = 0.18 },
            .{ .clip = "rp2_wolf", .rate = 1.15, .at = 0.06, .db = -2, .hp = 350, .len = 0.42, .out = 0.16 },
            .{ .clip = "cr2_atk_02", .rate = 1.08, .at = 0.14, .db = -3, .hp = 700, .len = 0.48, .out = 0.20 },
            .{ .clip = "chm_01", .rate = 0.84, .at = 0.02, .db = -5, .lp = 2800, .len = 0.78, .out = 0.34 },
        }),

        .gnar_q => skill(-19, 0.14, 0.20, &.{
            .{ .clip = "bat_swish_02", .rate = 1.48, .rate_end = 0.96, .len = 0.34, .out = 0.10 },
            .{ .clip = "rpg_wood_02", .rate = 1.32, .at = 0.02, .db = -3, .len = 0.20, .out = 0.06 },
            .{ .clip = "swh_05", .rate = 1.65, .rate_end = 1.15, .at = 0.12, .db = -4, .hp = 300, .len = 0.22, .out = 0.08 },
        }),
        .gnar_w => skill(-19, 0.14, 0.18, &.{
            .{ .clip = "cr1_cute_01", .rate = 1.35, .rate_end = 1.65, .len = 0.30, .out = 0.10 },
            .{ .clip = "bg_bang_02", .rate = 1.42, .at = 0.02, .db = -2, .len = 0.24, .out = 0.08 },
            .{ .clip = "rpg_gem_02", .rate = 1.68, .at = 0.06, .db = -4, .len = 0.20, .out = 0.08 },
        }),
        .gnar_e => skill(-20, 0.12, 0.16, &.{
            .{ .clip = "cr1_cute_02", .rate = 1.42, .rate_end = 1.78, .len = 0.32, .out = 0.12 },
            .{ .clip = "p1_plop_02", .rate = 0.95, .rate_end = 1.55, .at = 0.02, .db = -2, .len = 0.26, .out = 0.08 },
            .{ .clip = "rp2_swing_03", .rate = 1.25, .at = 0.14, .db = -4, .len = 0.20, .out = 0.06 },
        }),
        .gnar_r => ult(-12, 0.30, 0.42, &.{
            .{ .clip = "cr2_roar_05", .rate = 0.86, .rate_end = 0.68, .len = 1.15, .out = 0.42 },
            .{ .clip = "cr2_stomp", .rate = 0.62, .at = 0.03, .db = 2, .len = 0.64, .out = 0.24 },
            .{ .clip = "bfh1_rock_breaking_01", .rate = 0.72, .at = 0.10, .db = -1, .len = 0.98, .out = 0.40 },
            .{ .clip = "bfh1_rock_falling_01", .rate = 0.78, .at = 0.22, .db = -4, .len = 0.85, .out = 0.36 },
        }),

        .hwei_q => skill(-19, 0.20, 0.22, &.{
            .{ .clip = "rpg_spell_fire_02", .rate = 1.38, .rate_end = 1.65, .hp = 500, .len = 0.44, .out = 0.18 },
            .{ .clip = "kjng_pizz_01", .rate = 1.25, .at = 0.02, .db = -2, .len = 0.38, .out = 0.14 },
            .{ .clip = "ws_splash_05", .rate = 1.35, .db = -5, .hp = 1000, .len = 0.30, .out = 0.12 },
        }),
        .hwei_w => skill(-20, 0.24, 0.12, &.{
            .{ .clip = "ws_splash_02", .rate = 1.28, .rate_end = 1.58, .hp = 600, .lp = 5400, .len = 0.46, .out = 0.20 },
            .{ .clip = "kjng_steel_01", .rate = 1.32, .at = 0.03, .db = -2, .len = 0.48, .out = 0.22 },
            .{ .clip = "rp2_magic", .rate = 1.15, .at = 0.06, .db = -5, .hp = 900, .len = 0.44, .out = 0.20 },
        }),
        .hwei_e => skill(-19, 0.22, 0.20, &.{
            .{ .clip = "kjng_pizz_02", .rate = 0.95, .rate_end = 0.68, .len = 0.50, .out = 0.20 },
            .{ .clip = "cr1_weird_01", .rate = 0.92, .at = 0.03, .db = -3, .lp = 2800, .len = 0.46, .out = 0.20 },
            .{ .clip = "ws_slime_03", .rate = 1.12, .at = 0.01, .db = -6, .lp = 3600, .len = 0.36, .out = 0.14 },
        }),
        .hwei_r => ult(-13, 0.32, 0.26, &.{
            .{ .clip = "ws_splash_01", .rate = 0.88, .rate_end = 1.25, .hp = 450, .lp = 4600, .len = 0.92, .out = 0.38 },
            .{ .clip = "kjng_steel_02", .rate = 1.12, .rate_end = 0.68, .at = 0.04, .db = -1, .len = 1.02, .out = 0.44 },
            .{ .clip = "rp2_spell", .rate = 0.84, .at = 0.08, .db = -2, .lp = 3800, .len = 1.12, .out = 0.48 },
            .{ .clip = "bfh1_glass_brk_04", .rate = 0.82, .at = 0.28, .db = -4, .hp = 700, .len = 0.72, .out = 0.30 },
        }),

        .aphelios_q => skill(-18, 0.18, 0.24, &.{
            .{ .clip = "gun2_mosin", .rate = 1.32, .hp = 350, .lp = 6200, .len = 0.36, .out = 0.16 },
            .{ .clip = "sf2_05a", .rate = 1.38, .at = 0.02, .db = -2, .hp = 450, .len = 0.34, .out = 0.14 },
            .{ .clip = "p1_glass_04", .rate = 1.52, .at = 0.04, .db = -5, .hp = 1000, .len = 0.38, .out = 0.18 },
        }),
        .aphelios_w => skill(-21, 0.14, 0.12, &.{
            .{ .clip = "sf2_12a", .rate = 1.45, .rate_end = 1.75, .hp = 600, .len = 0.24, .out = 0.08 },
            .{ .clip = "p1_metal_02", .rate = 1.38, .at = 0.03, .db = -3, .hp = 900, .len = 0.22, .out = 0.08 },
            .{ .clip = "chm_04", .rate = 1.82, .at = 0.04, .db = -6, .hp = 700, .len = 0.26, .out = 0.12 },
        }),
        .aphelios_e => skill(-20, 0.20, 0.14, &.{
            .{ .clip = "shd_07", .rate = 1.25, .rate_end = 1.62, .len = 0.28, .out = 0.10 },
            .{ .clip = "rpg_gem_03", .rate = 1.18, .at = 0.04, .db = -3, .len = 0.26, .out = 0.10 },
            .{ .clip = "shd_09", .rate = 1.35, .at = 0.02, .db = -6, .hp = 1200, .lp = 5800, .len = 0.36, .out = 0.16 },
        }),
        .aphelios_r => ult(-13, 0.30, 0.28, &.{
            .{ .clip = "elc_turbo", .rate = 0.92, .rate_end = 1.35, .hp = 250, .len = 0.98, .out = 0.40 },
            .{ .clip = "spl_elec_01", .rate = 0.85, .at = 0.14, .db = 0, .len = 0.96, .out = 0.42 },
            .{ .clip = "p1_bell_01", .rate = 0.92, .at = 0.16, .db = -2, .hp = 600, .len = 1.05, .out = 0.48 },
            .{ .clip = "rpg_blade_03", .rate = 1.28, .at = 0.24, .db = -4, .hp = 900, .len = 0.34, .out = 0.14 },
        }),

        .zed_q => skill(-19, 0.14, 0.24, &.{
            .{ .clip = "rpg_blade_02", .rate = 1.62, .hp = 1100, .len = 0.22, .out = 0.06 },
            .{ .clip = "wep_arrow_01", .rate = 1.55, .rate_end = 1.88, .at = 0.03, .db = -2, .hp = 1200, .len = 0.26, .out = 0.08 },
            .{ .clip = "rpg_blade_02", .rate = 1.38, .at = 0.07, .db = -5, .hp = 950, .len = 0.22, .out = 0.08 },
        }),
        .zed_w => skill(-20, 0.18, 0.16, &.{
            .{ .clip = "rp2_shade_02", .rate = 1.38, .rate_end = 1.78, .lp = 3600, .len = 0.36, .out = 0.14 },
            .{ .clip = "stm_02", .rate = 1.32, .at = 0.02, .db = -4, .hp = 900, .lp = 4400, .len = 0.38, .out = 0.16 },
            .{ .clip = "swh_01", .rate = 1.48, .db = -5, .len = 0.20 },
        }),
        .zed_e => skill(-18, 0.14, 0.28, &.{
            .{ .clip = "krpg_slice_02", .rate = 1.48, .hp = 750, .len = 0.26, .out = 0.08 },
            .{ .clip = "swd_clash_03", .rate = 1.52, .at = 0.03, .db = -2, .hp = 1000, .len = 0.28, .out = 0.10 },
            .{ .clip = "rp2_shade_01", .rate = 1.45, .at = 0.02, .db = -5, .lp = 3000, .len = 0.28, .out = 0.12 },
        }),
        .zed_r => ult(-13, 0.26, 0.34, &.{
            .{ .clip = "ghs_breath", .rate = 0.92, .rate_end = 1.45, .from = 0.40, .hp = 300, .lp = 3200, .len = 0.88, .out = 0.36 },
            .{ .clip = "swd_slash_04", .rate = 1.42, .at = 0.06, .db = 0, .hp = 850, .len = 0.44, .out = 0.16 },
            .{ .clip = "wep_clash_04", .rate = 1.25, .at = 0.22, .db = 1, .hp = 700, .len = 0.48, .out = 0.18 },
            .{ .clip = "rp2_shade_03", .rate = 0.72, .at = 0.10, .db = -2, .lp = 2400, .len = 0.96, .out = 0.42 },
        }),

        .orianna_q => skill(-19, 0.18, 0.18, &.{
            .{ .clip = "mw_spring_01", .rate = 1.38, .rate_end = 1.12, .hp = 500, .len = 0.36, .out = 0.12 },
            .{ .clip = "sf2_04a", .rate = 1.25, .rate_end = 1.55, .at = 0.02, .db = -3, .lp = 5600, .len = 0.34, .out = 0.14 },
            .{ .clip = "rp2_metal_ring", .rate = 1.48, .at = 0.06, .db = -5, .hp = 900, .len = 0.30, .out = 0.12 },
        }),
        .orianna_w => skill(-18, 0.22, 0.22, &.{
            .{ .clip = "sf2_02a", .rate = 1.18, .rate_end = 0.85, .len = 0.38, .out = 0.14 },
            .{ .clip = "sf2_06", .rate = 1.45, .at = 0.02, .db = -2, .hp = 400, .lp = 5000, .len = 0.46, .out = 0.20 },
            .{ .clip = "p1_spring_03", .rate = 1.28, .at = 0.04, .db = -4, .hp = 700, .len = 0.36, .out = 0.14 },
        }),
        .orianna_e => skill(-20, 0.20, 0.14, &.{
            .{ .clip = "p1_spring_03", .rate = 1.58, .rate_end = 1.92, .hp = 600, .len = 0.26, .out = 0.08 },
            .{ .clip = "shd_03", .rate = 1.42, .at = 0.04, .db = -2, .len = 0.42, .out = 0.18 },
            .{ .clip = "p1_bell_02", .rate = 1.52, .at = 0.06, .db = -5, .lp = 5400, .len = 0.34, .out = 0.16 },
        }),
        .orianna_r => ult(-12, 0.32, 0.38, &.{
            .{ .clip = "mw_spring_01", .rate = 0.85, .rate_end = 1.55, .len = 0.34, .out = 0.06 },
            .{ .clip = "sf1_exp_02", .rate = 1.35, .rev = true, .db = -2, .in = 0.06, .len = 0.34, .out = 0.02 },
            .{ .clip = "elc_boom", .rate = 0.76, .at = 0.28, .db = 2, .lp = 2600, .len = 0.86, .out = 0.40 },
            .{ .clip = "mw_metal_sheet", .rate = 0.64, .at = 0.30, .db = -2, .len = 0.64, .out = 0.28 },
        }),

        .gangplank_q => skill(-17, 0.16, 0.34, &.{
            .{ .clip = "gun_magnum", .rate = 1.15, .len = 0.42, .out = 0.18 },
            .{ .clip = "gun_powder", .rate = 1.32, .at = 0.02, .db = -3, .hp = 400, .len = 0.38, .out = 0.16 },
            .{ .clip = "rpg_item_coins_02", .rate = 1.42, .at = 0.10, .db = -7, .hp = 1200, .len = 0.26, .out = 0.10 },
        }),
        .gangplank_w => skill(-19, 0.14, 0.16, &.{
            .{ .clip = "rp2_bite_01", .rate = 1.25, .len = 0.26, .out = 0.08 },
            .{ .clip = "ws_bubble_01", .rate = 1.38, .at = 0.05, .db = -3, .lp = 3600, .len = 0.34, .out = 0.14 },
            .{ .clip = "heal_restore", .rate = 1.22, .at = 0.08, .db = -4, .hp = 500, .len = 0.40, .out = 0.18 },
        }),
        .gangplank_e => skill(-17, 0.20, 0.36, &.{
            .{ .clip = "mw_wood_slam_01", .rate = 0.88, .len = 0.32, .out = 0.10 },
            .{ .clip = "bg_bang_02", .rate = 1.12, .at = 0.06, .db = 0, .len = 0.52, .out = 0.22 },
            .{ .clip = "mw_wood_brk_01", .rate = 0.96, .at = 0.08, .db = -3, .len = 0.42, .out = 0.16 },
        }),
        .gangplank_r => ult(-12, 0.30, 0.42, &.{
            .{ .clip = "bg_cannon_01", .rate = 0.85, .len = 0.88, .out = 0.32 },
            .{ .clip = "bg_cannon_03", .rate = 0.94, .at = 0.18, .db = 0, .len = 0.82, .out = 0.30 },
            .{ .clip = "bg_cannon_02", .rate = 0.78, .at = 0.38, .db = 1, .len = 0.98, .out = 0.42 },
            .{ .clip = "sf1_exp_01", .rate = 0.92, .at = 0.10, .db = -2, .lp = 1400, .len = 1.20, .out = 0.50 },
        }),

        .braum_q => skill(-18, 0.18, 0.26, &.{
            .{ .clip = "ice_spell", .rate = 1.18, .hp = 450, .len = 0.48, .out = 0.20 },
            .{ .clip = "frz_freeze", .rate = 1.32, .at = 0.04, .db = -3, .hp = 800, .len = 0.44, .out = 0.20 },
            .{ .clip = "mw_wood_hit_05", .rate = 0.78, .db = -3, .lp = 1600, .len = 0.28, .out = 0.10 },
        }),
        .braum_w => skill(-19, 0.14, 0.24, &.{
            .{ .clip = "bat_swish_03", .rate = 1.22, .rate_end = 0.88, .lp = 2800, .len = 0.34, .out = 0.12 },
            .{ .clip = "p1_slam_04", .rate = 0.85, .at = 0.08, .db = -1, .len = 0.30, .out = 0.10 },
            .{ .clip = "rp2_chainmail", .rate = 0.92, .at = 0.10, .db = -4, .len = 0.34, .out = 0.14 },
        }),
        .braum_e => skill(-17, 0.20, 0.32, &.{
            .{ .clip = "mw_metal_slam", .rate = 0.68, .len = 0.50, .out = 0.18 },
            .{ .clip = "ice_coldsnap", .rate = 1.05, .at = 0.03, .db = -3, .hp = 700, .len = 0.56, .out = 0.26 },
            .{ .clip = "shd_01", .rate = 0.78, .at = 0.04, .db = -2, .lp = 1800, .len = 0.52, .out = 0.24 },
        }),
        .braum_r => ult(-12, 0.32, 0.38, &.{
            .{ .clip = "bfh1_hit_02", .rate = 0.56, .len = 0.72, .out = 0.26 },
            .{ .clip = "ice_coldsnap", .rate = 0.76, .rate_end = 1.08, .at = 0.04, .db = -1, .hp = 500, .len = 1.12, .out = 0.46 },
            .{ .clip = "frz_freeze", .rate = 0.68, .at = 0.14, .db = -2, .len = 1.08, .out = 0.46 },
            .{ .clip = "hrn_02", .rate = 0.74, .at = 0.06, .db = -6, .lp = 1600, .len = 0.96, .out = 0.42 },
        }),

        .samira_q => skill(-18, 0.12, 0.28, &.{
            .{ .clip = "gun2_cz", .rate = 1.28, .hp = 350, .lp = 6400, .len = 0.30, .out = 0.12 },
            .{ .clip = "krpg_slice_01", .rate = 1.52, .at = 0.02, .db = -4, .hp = 900, .len = 0.24, .out = 0.08 },
            .{ .clip = "bg_shot_02", .rate = 1.40, .at = 0.04, .db = -5, .hp = 600, .len = 0.24, .out = 0.10 },
        }),
        .samira_w => skill(-18, 0.16, 0.26, &.{
            .{ .clip = "swd_slash_05", .rate = 1.42, .hp = 700, .len = 0.34, .out = 0.10 },
            .{ .clip = "swd_clash_02", .rate = 1.38, .at = 0.12, .db = -1, .hp = 850, .len = 0.38, .out = 0.14 },
            .{ .clip = "bat_swish_04", .rate = 1.55, .at = 0.04, .db = -4, .hp = 600, .len = 0.30, .out = 0.10 },
        }),
        .samira_e => skill(-19, 0.12, 0.26, &.{
            .{ .clip = "rp2_swing_02", .rate = 1.35, .rate_end = 1.85, .len = 0.20, .out = 0.06 },
            .{ .clip = "swd_slash_02", .rate = 1.45, .at = 0.03, .db = -1, .hp = 650, .len = 0.34, .out = 0.12 },
            .{ .clip = "rpg_spell_fire_07", .rate = 1.38, .at = 0.04, .db = -5, .hp = 500, .len = 0.34, .out = 0.14 },
        }),
        .samira_r => ult(-12, 0.26, 0.40, &.{
            .{ .clip = "gun_pistol", .rate = 1.48, .hp = 300, .len = 0.30, .out = 0.10 },
            .{ .clip = "gun2_shotty", .rate = 1.25, .at = 0.16, .db = 1, .lp = 5800, .len = 0.44, .out = 0.16 },
            .{ .clip = "gun2_sks", .rate = 1.38, .at = 0.34, .db = 0, .hp = 400, .len = 0.68, .out = 0.26 },
            .{ .clip = "rpg_spell_fire_04", .rate = 1.15, .rate_end = 1.45, .at = 0.04, .db = -3, .hp = 450, .len = 1.05, .out = 0.42 },
        }),

        else => null,
    };
}
