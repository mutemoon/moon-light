const cues = @import("cues.zig");
const hero_cues = @import("hero_cues.zig");
const Cue = cues.Cue;
const Sound = cues.Sound;
const skill = hero_cues.skill;
const ult = hero_cues.ult;

pub fn def(c: Cue) ?Sound {
    return switch (c) {
        .belveth_q => skill(-19, 0.14, 0.22, &.{
            .{ .clip = "swh_06", .rate = 1.45, .rate_end = 1.85, .hp = 600, .len = 0.20 },
            .{ .clip = "cr1_alien_03", .at = 0.02, .rate = 1.38, .rate_end = 1.12, .hp = 900, .db = -3, .len = 0.30, .out = 0.10 },
            .{ .clip = "sf2_04a", .at = 0.04, .rate = 1.32, .lp = 5800, .db = -4, .len = 0.28, .out = 0.10 },
        }),
        .belveth_w => skill(-17, 0.20, 0.32, &.{
            .{ .clip = "bfh1_hit_06", .rate = 0.72, .lp = 2400, .len = 0.38, .out = 0.12 },
            .{ .clip = "cr2_alien_04", .at = 0.03, .rate = 0.84, .rate_end = 0.62, .db = -2, .len = 0.48, .out = 0.18 },
            .{ .clip = "sf2_08a", .at = 0.05, .rate = 0.78, .hp = 450, .db = -4, .len = 0.44, .out = 0.16 },
            .{ .clip = "bfh1_rock_falling_02", .at = 0.08, .rate = 0.85, .lp = 3200, .db = -5, .len = 0.38, .out = 0.14 },
        }),
        .belveth_e => skill(-18, 0.18, 0.26, &.{
            .{ .clip = "cr2_atk_02", .rate = 1.48, .hp = 800, .len = 0.34, .out = 0.08 },
            .{ .clip = "sf2_20a", .at = 0.06, .rate = 1.25, .db = -3, .len = 0.20, .out = 0.06 },
            .{ .clip = "sf2_01a", .at = 0.10, .rate = 1.35, .rate_end = 1.68, .db = -2, .len = 0.44, .out = 0.16 },
            .{ .clip = "sf2_12a", .at = 0.18, .rate = 1.18, .hp = 700, .db = -5, .len = 0.36, .out = 0.16 },
        }),
        .belveth_r => ult(-13, 0.30, 0.34, &.{
            .{ .clip = "cr1_alien_02", .rate = 0.72, .rate_end = 0.56, .len = 0.96, .out = 0.32 },
            .{ .clip = "ws_slime_03", .at = 0.02, .rate = 0.76, .lp = 3200, .db = -3, .len = 0.52, .out = 0.16 },
            .{ .clip = "sf2_16a", .at = 0.06, .rate = 0.78, .rate_end = 1.05, .hp = 500, .db = -2, .len = 1.05, .out = 0.38 },
            .{ .clip = "elc_boom", .at = 0.08, .rate = 0.74, .lp = 1200, .db = -1, .len = 0.95, .out = 0.38 },
        }),

        .briar_q => skill(-18, 0.12, 0.32, &.{
            .{ .clip = "p1_slam_04", .rate = 0.96, .len = 0.28, .out = 0.08 },
            .{ .clip = "rpg_chain_02", .at = 0.02, .rate = 1.18, .hp = 900, .db = -4, .len = 0.30, .out = 0.10 },
            .{ .clip = "md_02", .at = 0.04, .rate = 1.15, .lp = 3000, .db = -3, .len = 0.24, .out = 0.08 },
        }),
        .briar_w => skill(-18, 0.14, 0.34, &.{
            .{ .clip = "rp2_bite_02", .rate = 1.16, .len = 0.36, .out = 0.10 },
            .{ .clip = "ws_slime_01", .at = 0.02, .rate = 1.28, .hp = 450, .db = -3, .len = 0.34, .out = 0.12 },
            .{ .clip = "cr2_atk_01", .at = 0.05, .rate = 1.12, .rate_end = 1.42, .db = -2, .len = 0.22, .out = 0.08 },
        }),
        .briar_e => skill(-17, 0.22, 0.30, &.{
            .{ .clip = "cr1_scream_01", .rate = 1.24, .rate_end = 0.96, .hp = 500, .len = 0.56, .out = 0.18 },
            .{ .clip = "ws_slime_04", .at = 0.03, .rate = 0.88, .lp = 4200, .db = -4, .len = 0.42, .out = 0.15 },
            .{ .clip = "bfh1_hit_07", .at = 0.06, .rate = 0.82, .lp = 2600, .db = -2, .len = 0.38, .out = 0.14 },
        }),
        .briar_r => ult(-12, 0.30, 0.38, &.{
            .{ .clip = "mw_metal_slam", .rate = 0.88, .len = 0.44, .out = 0.12 },
            .{ .clip = "cr1_scream_01", .at = 0.04, .rate = 0.92, .rate_end = 1.38, .hp = 420, .db = 1, .len = 0.98, .out = 0.30 },
            .{ .clip = "ws_slime_02", .at = 0.10, .rate = 0.78, .lp = 3600, .db = -2, .len = 0.48, .out = 0.16 },
            .{ .clip = "ws_splash_02", .at = 0.08, .rate = 0.76, .lp = 3400, .db = -3, .len = 0.96, .out = 0.36 },
        }),

        .hecarim_q => skill(-18, 0.16, 0.28, &.{
            .{ .clip = "swd_slash_06", .rate = 0.92, .hp = 320, .lp = 4800, .len = 0.40, .out = 0.12 },
            .{ .clip = "bat_swish_03", .at = 0.02, .rate = 1.15, .rate_end = 0.88, .db = -3, .len = 0.36, .out = 0.12 },
            .{ .clip = "ghs_breath", .at = 0.04, .from = 0.12, .rate = 1.22, .hp = 500, .lp = 3000, .db = -6, .len = 0.38, .out = 0.16 },
        }),
        .hecarim_w => skill(-19, 0.24, 0.20, &.{
            .{ .clip = "rp2_shade_02", .rate = 0.86, .lp = 2800, .len = 0.56, .out = 0.20 },
            .{ .clip = "ghs_breath", .at = 0.04, .from = 0.25, .rate = 0.78, .rate_end = 0.94, .hp = 300, .lp = 2400, .db = -2, .len = 0.60, .out = 0.24 },
            .{ .clip = "rp2_chainmail", .at = 0.06, .rate = 0.95, .hp = 900, .db = -6, .len = 0.42, .out = 0.16 },
        }),
        .hecarim_e => skill(-18, 0.18, 0.30, &.{
            .{ .clip = "cr2_stomp", .rate = 1.18, .lp = 1600, .len = 0.30, .out = 0.08 },
            .{ .clip = "cr2_stomp", .at = 0.15, .rate = 1.32, .lp = 1800, .db = -1, .len = 0.28, .out = 0.08 },
            .{ .clip = "sfx100v2_air_02", .at = 0.03, .rate = 0.76, .rate_end = 1.24, .hp = 400, .lp = 3800, .db = -4, .len = 0.54, .out = 0.18 },
            .{ .clip = "rp2_metal_ring", .at = 0.14, .rate = 0.84, .db = -5, .len = 0.36, .out = 0.14 },
        }),
        .hecarim_r => ult(-12, 0.32, 0.36, &.{
            .{ .clip = "hrn_02", .rate = 0.84, .rate_end = 0.74, .lp = 2600, .len = 1.22, .out = 0.42 },
            .{ .clip = "cr2_stomp", .at = 0.04, .rate = 0.86, .db = 1, .len = 0.46, .out = 0.14 },
            .{ .clip = "rp2_shade_03", .at = 0.08, .rate = 0.78, .rate_end = 0.62, .hp = 280, .db = -1, .len = 1.18, .out = 0.40 },
            .{ .clip = "swd_clash_03", .at = 0.10, .rate = 0.72, .hp = 450, .db = -4, .len = 0.92, .out = 0.34 },
        }),

        .kayn_q => skill(-18, 0.16, 0.28, &.{
            .{ .clip = "rpg_blade_03", .rate = 1.28, .hp = 500, .len = 0.24, .out = 0.06 },
            .{ .clip = "swd_slash_05", .at = 0.11, .rate = 0.94, .lp = 5600, .db = 1, .len = 0.42, .out = 0.14 },
            .{ .clip = "rp2_shade_01", .at = 0.05, .rate = 1.18, .lp = 2400, .db = -5, .len = 0.42, .out = 0.16 },
        }),
        .kayn_w => skill(-17, 0.18, 0.34, &.{
            .{ .clip = "wep_scrape_01", .from = 0.10, .rate = 0.86, .hp = 700, .db = -5, .len = 0.24, .out = 0.08 },
            .{ .clip = "krpg_slice_02", .at = 0.06, .rate = 0.78, .lp = 4800, .len = 0.42, .out = 0.14 },
            .{ .clip = "bfh1_breaking_02", .at = 0.08, .rate = 0.74, .lp = 2600, .db = -2, .len = 0.40, .out = 0.14 },
        }),
        .kayn_e => skill(-20, 0.22, 0.14, &.{
            .{ .clip = "rp2_shade_02", .rate = 1.05, .rate_end = 0.76, .rev = true, .lp = 2400, .len = 0.48, .in = 0.06, .out = 0.16 },
            .{ .clip = "spl_tp", .at = 0.04, .rate = 0.88, .lp = 2200, .db = -4, .len = 0.42, .out = 0.16 },
            .{ .clip = "ghs_breath", .at = 0.08, .from = 0.30, .rate = 1.12, .hp = 600, .lp = 3200, .db = -5, .len = 0.46, .out = 0.20 },
        }),
        .kayn_r => ult(-13, 0.28, 0.36, &.{
            .{ .clip = "sf1_tp_02", .rate = 1.18, .rate_end = 0.66, .lp = 2800, .len = 0.78, .out = 0.26 },
            .{ .clip = "rp2_shade_03", .at = 0.04, .rate = 0.92, .rev = true, .db = -3, .len = 0.74, .in = 0.05, .out = 0.20 },
            .{ .clip = "swd_slash_05", .at = 0.18, .rate = 0.72, .db = 1, .len = 0.76, .out = 0.24 },
            .{ .clip = "rpg_roar_01", .at = 0.16, .rate = 0.74, .lp = 1600, .db = -2, .len = 0.82, .out = 0.32 },
        }),

        .kindred_q => skill(-19, 0.16, 0.14, &.{
            .{ .clip = "bat_bow", .rate = 1.24, .hp = 300, .len = 0.34, .out = 0.10 },
            .{ .clip = "wep_arrow_01", .at = 0.03, .rate = 1.38, .hp = 800, .db = -3, .len = 0.26, .out = 0.08 },
            .{ .clip = "wep_arrow_02", .at = 0.09, .rate = 1.52, .hp = 900, .db = -4, .len = 0.24, .out = 0.08 },
            .{ .clip = "chm_01", .at = 0.02, .rate = 1.65, .hp = 1200, .db = -8, .len = 0.30, .out = 0.14 },
        }),
        .kindred_w => skill(-18, 0.22, 0.22, &.{
            .{ .clip = "cr1_howl", .rate = 1.08, .rate_end = 1.22, .len = 0.62, .out = 0.22 },
            .{ .clip = "rp2_shade_01", .at = 0.04, .rate = 0.92, .lp = 2400, .db = -4, .len = 0.54, .out = 0.20 },
            .{ .clip = "rp2_wolf", .at = 0.10, .rate = 1.12, .db = -3, .len = 0.38, .out = 0.14 },
        }),
        .kindred_e => skill(-19, 0.18, 0.20, &.{
            .{ .clip = "bat_bow", .rate = 0.86, .lp = 3200, .len = 0.42, .out = 0.14 },
            .{ .clip = "wep_arrow_02", .at = 0.02, .rate = 1.15, .hp = 600, .db = -3, .len = 0.34, .out = 0.10 },
            .{ .clip = "rp2_wolf", .at = 0.08, .rate = 0.82, .lp = 2200, .db = -3, .len = 0.42, .out = 0.16 },
            .{ .clip = "p1_bell_02", .at = 0.06, .rate = 0.96, .db = -6, .len = 0.40, .out = 0.18 },
        }),
        .kindred_r => ult(-14, 0.34, 0.18, &.{
            .{ .clip = "p1_bell_03", .rate = 0.88, .hp = 350, .len = 1.28, .out = 0.48 },
            .{ .clip = "chm_04", .at = 0.04, .rate = 0.96, .rate_end = 1.06, .db = -2, .len = 1.25, .out = 0.46 },
            .{ .clip = "heal_restore", .at = 0.08, .rate = 0.92, .lp = 4200, .db = -3, .len = 1.18, .out = 0.48 },
            .{ .clip = "p1_gong_01", .at = 0.02, .rate = 1.12, .lp = 3200, .db = -5, .len = 1.10, .out = 0.42 },
        }),

        .leesin_q => skill(-18, 0.14, 0.22, &.{
            .{ .clip = "swh_01", .rate = 1.18, .rate_end = 1.65, .hp = 350, .len = 0.20 },
            .{ .clip = "bat_swish_04", .at = 0.02, .rate = 1.32, .rate_end = 0.98, .db = -2, .len = 0.30, .out = 0.10 },
            .{ .clip = "spl_heal", .at = 0.04, .rate = 1.55, .hp = 700, .lp = 4800, .db = -5, .len = 0.36, .out = 0.16 },
        }),
        .leesin_w => skill(-19, 0.18, 0.16, &.{
            .{ .clip = "krpg_cloth", .rate = 1.45, .hp = 400, .len = 0.26, .out = 0.08 },
            .{ .clip = "swh_03", .at = 0.02, .rate = 1.35, .db = -3, .len = 0.20 },
            .{ .clip = "shd_01", .at = 0.04, .rate = 1.28, .lp = 2800, .db = -2, .len = 0.42, .out = 0.18 },
            .{ .clip = "p1_bell_01", .at = 0.05, .rate = 1.18, .hp = 900, .db = -7, .len = 0.36, .out = 0.16 },
        }),
        .leesin_e => skill(-17, 0.18, 0.34, &.{
            .{ .clip = "bfh1_hit_10", .rate = 0.92, .len = 0.28, .out = 0.08 },
            .{ .clip = "cr2_stomp", .at = 0.02, .rate = 0.96, .db = 1, .len = 0.36, .out = 0.12 },
            .{ .clip = "bfh1_rock_breaking_03", .at = 0.04, .rate = 1.05, .lp = 4200, .db = -4, .len = 0.38, .out = 0.14 },
        }),
        .leesin_r => ult(-12, 0.28, 0.40, &.{
            .{ .clip = "swh_05", .rate = 0.95, .rate_end = 1.55, .len = 0.22 },
            .{ .clip = "bfh1_hit_02", .at = 0.05, .rate = 0.68, .db = 2, .len = 0.74, .out = 0.24 },
            .{ .clip = "p1_slam_02", .at = 0.06, .rate = 0.74, .db = 0, .len = 0.68, .out = 0.24 },
            .{ .clip = "p1_gong_01", .at = 0.08, .rate = 0.68, .lp = 3200, .db = -3, .len = 1.02, .out = 0.40 },
        }),

        .masteryi_q => skill(-18, 0.16, 0.24, &.{
            .{ .clip = "wep_unsheathe_02", .rate = 1.65, .hp = 600, .len = 0.24, .out = 0.06 },
            .{ .clip = "swd_slash_03", .at = 0.07, .rate = 1.58, .hp = 900, .db = -1, .len = 0.26, .out = 0.08 },
            .{ .clip = "swd_slash_01", .at = 0.16, .rate = 1.72, .hp = 1000, .db = -2, .len = 0.28, .out = 0.10 },
            .{ .clip = "swh_02", .at = 0.22, .rate = 1.78, .hp = 700, .db = -4, .len = 0.20 },
        }),
        .masteryi_w => skill(-20, 0.24, 0.10, &.{
            .{ .clip = "chm_03", .rate = 0.88, .lp = 4200, .len = 0.62, .out = 0.26 },
            .{ .clip = "heal_words", .at = 0.04, .from = 0.15, .rate = 1.05, .lp = 2400, .db = -4, .len = 0.60, .out = 0.26 },
            .{ .clip = "p1_bell_01", .at = 0.02, .rate = 0.92, .hp = 600, .db = -6, .len = 0.56, .out = 0.24 },
        }),
        .masteryi_e => skill(-19, 0.16, 0.20, &.{
            .{ .clip = "krpg_draw_01", .rate = 1.24, .hp = 700, .len = 0.30, .out = 0.08 },
            .{ .clip = "wep_clash_04", .at = 0.03, .rate = 1.48, .hp = 1100, .db = -3, .len = 0.32, .out = 0.12 },
            .{ .clip = "shd_05", .at = 0.05, .rate = 1.32, .hp = 1000, .db = -6, .len = 0.38, .out = 0.16 },
        }),
        .masteryi_r => ult(-13, 0.28, 0.26, &.{
            .{ .clip = "rp2_unsheathe_02", .rate = 1.12, .rate_end = 1.55, .hp = 600, .len = 0.44, .out = 0.12 },
            .{ .clip = "sfx100v2_air_01", .at = 0.03, .rate = 0.88, .rate_end = 1.48, .hp = 500, .lp = 5600, .db = -1, .len = 1.08, .out = 0.40 },
            .{ .clip = "swd_slash_04", .at = 0.08, .rate = 1.18, .hp = 700, .db = -2, .len = 0.78, .out = 0.28 },
            .{ .clip = "chm_02", .at = 0.06, .rate = 1.08, .rate_end = 1.24, .db = -5, .len = 0.96, .out = 0.38 },
        }),

        .nocturne_q => skill(-18, 0.20, 0.24, &.{
            .{ .clip = "rpg_blade_02", .rate = 1.12, .lp = 5200, .len = 0.26, .out = 0.08 },
            .{ .clip = "rp2_shade_01", .at = 0.02, .rate = 1.05, .rate_end = 0.78, .lp = 2400, .db = -2, .len = 0.48, .out = 0.18 },
            .{ .clip = "ghs_breath", .at = 0.05, .from = 0.40, .rate = 1.02, .hp = 400, .lp = 2600, .db = -4, .len = 0.46, .out = 0.20 },
        }),
        .nocturne_w => skill(-20, 0.22, 0.18, &.{
            .{ .clip = "shd_04", .rate = 1.15, .lp = 2000, .len = 0.48, .out = 0.18 },
            .{ .clip = "ghs_breath", .at = 0.02, .rate = 1.24, .rev = true, .lp = 3200, .db = -4, .len = 0.44, .in = 0.04, .out = 0.14 },
            .{ .clip = "rp2_shade_02", .at = 0.06, .rate = 1.28, .hp = 500, .db = -5, .len = 0.42, .out = 0.16 },
        }),
        .nocturne_e => skill(-18, 0.24, 0.26, &.{
            .{ .clip = "loop_weird_01", .rate = 0.76, .rate_end = 0.98, .lp = 3800, .len = 0.58, .out = 0.20 },
            .{ .clip = "cr1_weird_01", .at = 0.04, .rate = 0.84, .lp = 2400, .db = -2, .len = 0.54, .out = 0.18 },
            .{ .clip = "ghs_breath", .at = 0.08, .from = 0.60, .rate = 0.72, .lp = 2000, .db = -5, .len = 0.56, .out = 0.22 },
        }),
        .nocturne_r => ult(-12, 0.34, 0.36, &.{
            .{ .clip = "sfx100v2_thunder_01", .from = 0.10, .rate = 0.58, .lp = 1800, .len = 1.24, .out = 0.46 },
            .{ .clip = "cr1_scream_01", .at = 0.04, .rate = 0.66, .rate_end = 0.48, .hp = 300, .lp = 3600, .db = 1, .len = 1.18, .out = 0.38 },
            .{ .clip = "ghs_breath", .at = 0.08, .from = 0.50, .rate = 0.56, .hp = 260, .db = -2, .len = 1.20, .out = 0.48 },
            .{ .clip = "cr1_weird_02", .at = 0.12, .rate = 0.64, .lp = 2200, .db = -4, .len = 0.76, .out = 0.28 },
        }),

        .reksai_q => skill(-18, 0.14, 0.30, &.{
            .{ .clip = "cr2_bug_01", .rate = 1.12, .hp = 500, .len = 0.30, .out = 0.08 },
            .{ .clip = "krpg_slice_01", .at = 0.02, .rate = 0.88, .lp = 4600, .db = -1, .len = 0.36, .out = 0.12 },
            .{ .clip = "bfh1_rock_falling_08", .at = 0.05, .rate = 1.15, .lp = 3400, .db = -4, .len = 0.32, .out = 0.12 },
        }),
        .reksai_w => skill(-19, 0.18, 0.28, &.{
            .{ .clip = "bfh1_rock_falling_03", .rate = 0.82, .rate_end = 0.60, .lp = 2800, .len = 0.54, .out = 0.18 },
            .{ .clip = "rpg_stones_03", .at = 0.03, .rate = 0.78, .lp = 2200, .db = -2, .len = 0.50, .out = 0.18 },
            .{ .clip = "cr2_bug_02", .at = 0.08, .rate = 0.88, .hp = 600, .db = -5, .len = 0.32, .out = 0.12 },
        }),
        .reksai_e => skill(-17, 0.16, 0.36, &.{
            .{ .clip = "rp2_bite_01", .rate = 0.86, .len = 0.36, .out = 0.10 },
            .{ .clip = "cr2_atk_03", .at = 0.02, .rate = 0.82, .db = -2, .len = 0.20 },
            .{ .clip = "bfh1_breaking_03", .at = 0.04, .rate = 0.92, .lp = 3400, .db = -3, .len = 0.38, .out = 0.14 },
            .{ .clip = "rpg_monster_01", .at = 0.05, .rate = 0.95, .hp = 400, .db = -4, .len = 0.28, .out = 0.10 },
        }),
        .reksai_r => ult(-12, 0.28, 0.40, &.{
            .{ .clip = "cr1_roar_03", .rate = 1.22, .rate_end = 1.62, .hp = 400, .db = 1, .len = 0.48, .out = 0.12 },
            .{ .clip = "cr1_alien_01", .at = 0.04, .rate = 1.12, .rate_end = 0.68, .db = 0, .len = 0.78, .out = 0.26 },
            .{ .clip = "bfh1_rock_breaking_01", .at = 0.12, .rate = 0.72, .lp = 3200, .db = 1, .len = 0.96, .out = 0.34 },
            .{ .clip = "bfh1_rock_falling_01", .at = 0.20, .rate = 0.78, .lp = 2400, .db = -3, .len = 0.88, .out = 0.36 },
        }),

        .shyvana_q => skill(-18, 0.14, 0.32, &.{
            .{ .clip = "mw_metal_hit_02", .rate = 1.18, .len = 0.22, .out = 0.06 },
            .{ .clip = "rp2_bite_02", .at = 0.08, .rate = 1.24, .db = 0, .len = 0.28, .out = 0.08 },
            .{ .clip = "rpg_spell_fire_07", .at = 0.04, .rate = 1.38, .hp = 350, .db = -4, .len = 0.34, .out = 0.12 },
        }),
        .shyvana_w => skill(-18, 0.20, 0.28, &.{
            .{ .clip = "rpg_spell_fire_05", .rate = 0.98, .rate_end = 1.18, .hp = 260, .len = 0.58, .out = 0.22 },
            .{ .clip = "rpg_spell_fire_02", .at = 0.04, .rate = 0.84, .lp = 3200, .db = -3, .len = 0.56, .out = 0.22 },
            .{ .clip = "sfx100v2_air_03", .at = 0.02, .rate = 0.82, .lp = 3800, .db = -5, .len = 0.32, .out = 0.12 },
        }),
        .shyvana_e => skill(-17, 0.20, 0.34, &.{
            .{ .clip = "rpg_spell_fire_01", .rate = 1.12, .rate_end = 0.86, .len = 0.52, .out = 0.18 },
            .{ .clip = "bg_fw_01", .at = 0.03, .rate = 1.16, .lp = 2800, .db = -2, .len = 0.48, .out = 0.18 },
            .{ .clip = "cr1_roar_03", .at = 0.02, .rate = 0.88, .lp = 2600, .db = -4, .len = 0.38, .out = 0.14 },
        }),
        .shyvana_r => ult(-12, 0.32, 0.40, &.{
            .{ .clip = "cr2_roar_05", .rate = 0.86, .rate_end = 0.72, .db = 1, .len = 1.24, .out = 0.38 },
            .{ .clip = "rpg_spell_fire_03", .at = 0.03, .rate = 0.74, .hp = 260, .db = -1, .len = 1.28, .out = 0.44 },
            .{ .clip = "sf1_exp_02", .at = 0.05, .rate = 0.78, .lp = 2200, .db = -2, .len = 1.05, .out = 0.40 },
            .{ .clip = "rpg_spell_fire_06", .at = 0.14, .rate = 0.92, .hp = 450, .db = -4, .len = 0.95, .out = 0.38 },
        }),

        .udyr_q => skill(-18, 0.16, 0.30, &.{
            .{ .clip = "elc_crackle", .rate = 1.08, .hp = 800, .len = 0.44, .out = 0.14 },
            .{ .clip = "krpg_slice_02", .at = 0.02, .rate = 1.24, .hp = 500, .db = -2, .len = 0.36, .out = 0.12 },
            .{ .clip = "elc_snap", .at = 0.05, .rate = 1.28, .hp = 400, .db = -4, .len = 0.38, .out = 0.14 },
            .{ .clip = "rp2_ogre_01", .at = 0.03, .rate = 0.88, .lp = 2200, .db = -3, .len = 0.42, .out = 0.14 },
        }),
        .udyr_w => skill(-19, 0.20, 0.24, &.{
            .{ .clip = "mw_metal_hit_03", .rate = 0.78, .lp = 3400, .len = 0.34, .out = 0.10 },
            .{ .clip = "rpg_item_stone_01", .at = 0.02, .rate = 0.84, .lp = 2400, .db = -2, .len = 0.48, .out = 0.18 },
            .{ .clip = "shd_02", .at = 0.04, .rate = 1.08, .lp = 1800, .db = -3, .len = 0.54, .out = 0.22 },
        }),
        .udyr_e => skill(-17, 0.18, 0.32, &.{
            .{ .clip = "cr2_stomp", .rate = 0.92, .db = 1, .len = 0.40, .out = 0.12 },
            .{ .clip = "rpg_spell_fire_06", .at = 0.03, .rate = 1.22, .rate_end = 1.48, .hp = 350, .db = -3, .len = 0.48, .out = 0.18 },
            .{ .clip = "hrn_01", .at = 0.04, .from = 0.10, .rate = 1.12, .lp = 2600, .db = -5, .len = 0.44, .out = 0.18 },
        }),
        .udyr_r => ult(-14, 0.32, 0.22, &.{
            .{ .clip = "ice_coldsnap", .rate = 0.96, .hp = 450, .len = 1.05, .out = 0.40 },
            .{ .clip = "sfx100v2_air_01", .at = 0.04, .from = 0.20, .rate = 0.82, .rate_end = 1.08, .hp = 400, .lp = 4800, .db = -2, .len = 1.12, .out = 0.44 },
            .{ .clip = "ice_spell", .at = 0.06, .rate = 0.92, .hp = 600, .db = -3, .len = 0.92, .out = 0.36 },
            .{ .clip = "frz_freeze", .at = 0.10, .rate = 1.05, .lp = 4400, .db = -5, .len = 0.96, .out = 0.40 },
        }),

        .urgot_q => skill(-18, 0.16, 0.30, &.{
            .{ .clip = "bg_cannon_03", .rate = 1.18, .lp = 3600, .len = 0.38, .out = 0.12 },
            .{ .clip = "ws_bubble_01", .at = 0.05, .rate = 1.32, .lp = 2800, .db = -2, .len = 0.44, .out = 0.16 },
            .{ .clip = "stm_02", .at = 0.08, .rate = 1.15, .hp = 900, .db = -5, .len = 0.42, .out = 0.18 },
        }),
        .urgot_w => skill(-17, 0.12, 0.36, &.{
            .{ .clip = "gun2_shotty", .rate = 1.28, .lp = 4800, .len = 0.34, .out = 0.10 },
            .{ .clip = "loop_machine_02", .at = 0.03, .rate = 1.38, .hp = 350, .db = -2, .len = 0.46, .out = 0.14 },
            .{ .clip = "mw_metal_hit_01", .at = 0.12, .rate = 1.42, .hp = 800, .db = -5, .len = 0.22, .out = 0.08 },
        }),
        .urgot_e => skill(-17, 0.18, 0.34, &.{
            .{ .clip = "stm_01", .rate = 1.12, .rate_end = 0.78, .hp = 600, .db = -3, .len = 0.42, .out = 0.14 },
            .{ .clip = "p1_metal_07", .at = 0.02, .rate = 0.76, .lp = 2400, .len = 0.48, .out = 0.16 },
            .{ .clip = "loop_rolling", .at = 0.04, .rate = 1.15, .lp = 1800, .db = -2, .len = 0.46, .out = 0.16 },
            .{ .clip = "mw_metal_sheet", .at = 0.08, .rate = 0.85, .db = -4, .len = 0.36, .out = 0.14 },
        }),
        .urgot_r => ult(-12, 0.28, 0.42, &.{
            .{ .clip = "bg_bang_03", .rate = 0.82, .lp = 3000, .db = 1, .len = 0.58, .out = 0.18 },
            .{ .clip = "loop_saw", .at = 0.05, .rate = 0.76, .rate_end = 1.18, .hp = 300, .db = 0, .len = 1.20, .out = 0.36 },
            .{ .clip = "chn_03", .at = 0.08, .rate = 0.92, .hp = 600, .db = -2, .len = 1.16, .out = 0.38 },
            .{ .clip = "chn_01", .at = 0.16, .rate = 0.74, .lp = 3200, .db = -3, .len = 1.08, .out = 0.40 },
        }),

        .vi_q => skill(-17, 0.16, 0.34, &.{
            .{ .clip = "shd_07", .rate = 1.32, .rate_end = 1.88, .hp = 300, .db = -3, .len = 0.44, .out = 0.14 },
            .{ .clip = "p1_slam_02", .at = 0.06, .rate = 0.88, .db = 1, .len = 0.46, .out = 0.14 },
            .{ .clip = "stm_03", .at = 0.02, .rate = 1.24, .hp = 1200, .db = -6, .len = 0.34, .out = 0.12 },
        }),
        .vi_w => skill(-18, 0.14, 0.30, &.{
            .{ .clip = "mw_hammer_02", .rate = 0.92, .len = 0.24, .out = 0.06 },
            .{ .clip = "shd_08", .at = 0.02, .rate = 1.48, .hp = 450, .db = -3, .len = 0.42, .out = 0.16 },
            .{ .clip = "bfh1_breaking_01", .at = 0.04, .rate = 1.18, .lp = 4800, .db = -4, .len = 0.36, .out = 0.14 },
        }),
        .vi_e => skill(-17, 0.18, 0.36, &.{
            .{ .clip = "bfh1_hit_01", .rate = 0.82, .lp = 4200, .len = 0.44, .out = 0.14 },
            .{ .clip = "elc_hit", .at = 0.02, .rate = 1.15, .hp = 350, .db = -2, .len = 0.46, .out = 0.16 },
            .{ .clip = "bg_bang_02", .at = 0.04, .rate = 1.05, .lp = 2800, .db = -3, .len = 0.42, .out = 0.16 },
        }),
        .vi_r => ult(-12, 0.28, 0.42, &.{
            .{ .clip = "elc_turbo", .rate = 0.92, .rate_end = 1.48, .hp = 400, .db = -3, .len = 0.74, .out = 0.22 },
            .{ .clip = "bfh1_hit_02", .at = 0.08, .rate = 0.56, .db = 2, .len = 0.86, .out = 0.28 },
            .{ .clip = "p1_explosion", .at = 0.10, .rate = 0.62, .lp = 2600, .db = 0, .len = 0.78, .out = 0.28 },
            .{ .clip = "bfh1_rock_falling_09", .at = 0.16, .rate = 0.74, .lp = 3800, .db = -4, .len = 0.86, .out = 0.34 },
        }),

        .warwick_q => skill(-18, 0.12, 0.34, &.{
            .{ .clip = "rp2_bite_01", .rate = 1.04, .db = 1, .len = 0.36, .out = 0.10 },
            .{ .clip = "krpg_chop", .at = 0.03, .rate = 0.94, .db = -2, .len = 0.24, .out = 0.08 },
            .{ .clip = "rp2_wolf", .at = 0.04, .rate = 1.24, .hp = 350, .db = -3, .len = 0.36, .out = 0.12 },
        }),
        .warwick_w => skill(-19, 0.24, 0.24, &.{
            .{ .clip = "cr1_howl", .rate = 0.82, .rate_end = 0.96, .len = 0.66, .out = 0.24 },
            .{ .clip = "stm_02", .at = 0.04, .rate = 0.88, .rate_end = 1.28, .hp = 700, .lp = 4200, .db = -6, .len = 0.54, .out = 0.22 },
            .{ .clip = "cr1_bark", .at = 0.02, .rate = 0.78, .lp = 2000, .db = -4, .len = 0.40, .out = 0.16 },
        }),
        .warwick_e => skill(-17, 0.22, 0.34, &.{
            .{ .clip = "cr1_roar_01", .rate = 0.84, .db = 1, .len = 0.44, .out = 0.14 },
            .{ .clip = "cr2_roar_04", .at = 0.03, .rate = 0.92, .lp = 2400, .db = -1, .len = 0.58, .out = 0.22 },
            .{ .clip = "p1_metal_02", .at = 0.02, .rate = 1.15, .hp = 1200, .db = -7, .len = 0.24, .out = 0.08 },
        }),
        .warwick_r => ult(-12, 0.26, 0.40, &.{
            .{ .clip = "bat_swish_02", .rate = 0.86, .rate_end = 1.42, .len = 0.34, .out = 0.08 },
            .{ .clip = "cr1_roar_02", .at = 0.03, .rate = 0.76, .rate_end = 0.94, .db = 1, .len = 0.98, .out = 0.30 },
            .{ .clip = "rp2_bite_02", .at = 0.14, .rate = 0.96, .db = 0, .len = 0.48, .out = 0.14 },
            .{ .clip = "rp2_bite_01", .at = 0.36, .rate = 1.12, .db = -1, .len = 0.36, .out = 0.14 },
        }),

        .wukong_q => skill(-17, 0.16, 0.32, &.{
            .{ .clip = "rp2_swing_01", .rate = 1.12, .len = 0.22 },
            .{ .clip = "mw_wood_hit_05", .at = 0.04, .rate = 0.82, .db = 1, .len = 0.34, .out = 0.10 },
            .{ .clip = "mw_wood_brk_01", .at = 0.05, .rate = 1.05, .lp = 4200, .db = -2, .len = 0.38, .out = 0.14 },
            .{ .clip = "p1_gong_02", .at = 0.06, .rate = 1.38, .hp = 500, .db = -7, .len = 0.36, .out = 0.16 },
        }),
        .wukong_w => skill(-20, 0.18, 0.16, &.{
            .{ .clip = "p1_wooden_01", .rate = 1.22, .len = 0.28, .out = 0.08 },
            .{ .clip = "rp2_swing_03", .at = 0.03, .rate = 1.38, .rate_end = 1.75, .db = -3, .len = 0.20 },
            .{ .clip = "rpg_spell_02", .at = 0.04, .rate = 1.35, .hp = 600, .db = -5, .len = 0.38, .out = 0.16 },
        }),
        .wukong_e => skill(-18, 0.16, 0.24, &.{
            .{ .clip = "bat_swish_02", .rate = 1.48, .rate_end = 1.82, .hp = 450, .len = 0.26, .out = 0.08 },
            .{ .clip = "mw_wood_hit_08", .at = 0.04, .rate = 1.24, .db = -1, .len = 0.28, .out = 0.08 },
            .{ .clip = "swh_04", .at = 0.10, .rate = 1.55, .db = -3, .len = 0.20 },
            .{ .clip = "rpg_gem_03", .at = 0.06, .rate = 1.32, .hp = 800, .db = -6, .len = 0.28, .out = 0.12 },
        }),
        .wukong_r => ult(-13, 0.26, 0.32, &.{
            .{ .clip = "bat_swish_03", .rate = 1.35, .rate_end = 1.65, .len = 0.38, .out = 0.10 },
            .{ .clip = "sfx100v2_air_02", .at = 0.04, .rate = 0.92, .rate_end = 1.30, .hp = 350, .db = -1, .len = 0.96, .out = 0.34 },
            .{ .clip = "bfh1_wood_hit_02", .at = 0.08, .rate = 0.72, .db = 0, .len = 0.36, .out = 0.10 },
            .{ .clip = "bat_swish_04", .at = 0.30, .rate = 1.12, .rate_end = 0.88, .db = -2, .len = 0.38, .out = 0.14 },
        }),

        .yorick_q => skill(-17, 0.18, 0.34, &.{
            .{ .clip = "mw_wood_slam_01", .rate = 0.78, .db = 1, .len = 0.42, .out = 0.12 },
            .{ .clip = "bfh1_rock_hit_01", .at = 0.02, .rate = 0.72, .db = -1, .len = 0.20 },
            .{ .clip = "rpg_stones_04", .at = 0.05, .rate = 0.86, .lp = 3200, .db = -3, .len = 0.38, .out = 0.14 },
            .{ .clip = "ghs_breath", .at = 0.06, .from = 0.80, .rate = 0.88, .lp = 2200, .db = -6, .len = 0.42, .out = 0.18 },
        }),
        .yorick_w => skill(-18, 0.22, 0.28, &.{
            .{ .clip = "rpg_stones_02", .rate = 0.72, .rate_end = 0.94, .lp = 2800, .len = 0.60, .out = 0.20 },
            .{ .clip = "sfx100v2_stones_02", .at = 0.05, .rate = 0.80, .lp = 3400, .db = -2, .len = 0.54, .out = 0.18 },
            .{ .clip = "bfh1_falling_05", .at = 0.09, .rate = 0.76, .lp = 3000, .db = -4, .len = 0.52, .out = 0.20 },
        }),
        .yorick_e => skill(-19, 0.22, 0.22, &.{
            .{ .clip = "md_01", .rate = 0.92, .lp = 3400, .len = 0.40, .out = 0.14 },
            .{ .clip = "rp2_shade_02", .at = 0.04, .rate = 0.74, .lp = 2400, .db = -2, .len = 0.58, .out = 0.22 },
            .{ .clip = "md_03", .at = 0.06, .rate = 0.84, .lp = 2800, .db = -4, .len = 0.38, .out = 0.14 },
        }),
        .yorick_r => ult(-13, 0.34, 0.30, &.{
            .{ .clip = "p1_gong_02", .rate = 0.54, .lp = 2600, .db = 1, .len = 1.32, .out = 0.50 },
            .{ .clip = "p1_bell_03", .at = 0.05, .rate = 0.66, .hp = 350, .db = -2, .len = 1.26, .out = 0.48 },
            .{ .clip = "rp2_shade_03", .at = 0.10, .rate = 0.72, .rate_end = 0.58, .lp = 2800, .db = -1, .len = 1.24, .out = 0.46 },
            .{ .clip = "bfh1_falling_04", .at = 0.14, .rate = 0.68, .lp = 2600, .db = -5, .len = 1.05, .out = 0.42 },
        }),

        else => null,
    };
}
