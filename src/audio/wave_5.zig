const cues = @import("cues.zig");
const hc = @import("hero_cues.zig");
const Cue = cues.Cue;
const Sound = cues.Sound;
const skill = hc.skill;
const ult = hc.ult;

pub fn def(c: Cue) ?Sound {
    return switch (c) {
        .taliyah_q => skill(-19, 0.16, 0.24, &.{
            .{ .clip = "swh_04", .rate = 1.35, .hp = 500, .len = 0.22, .db = -4 },
            .{ .clip = "rpg_stones_04", .at = 0.02, .rate = 1.22, .len = 0.34, .out = 0.08 },
            .{ .clip = "bfh1_rock_falling_08", .at = 0.07, .rate = 1.38, .hp = 400, .len = 0.30, .db = -3, .out = 0.10 },
            .{ .clip = "bfh1_rock_hit_01", .at = 0.13, .rate = 1.15, .len = 0.20, .db = -5 },
        }),
        .taliyah_w => skill(-18, 0.20, 0.30, &.{
            .{ .clip = "cr2_stomp", .rate = 0.72, .lp = 900, .len = 0.46, .db = 1, .out = 0.14 },
            .{ .clip = "bfh1_rock_breaking_03", .at = 0.04, .rate = 0.78, .rate_end = 1.28, .len = 0.44, .db = -1, .out = 0.14 },
            .{ .clip = "bat_swish_03", .at = 0.08, .rate = 0.88, .rate_end = 1.35, .hp = 250, .len = 0.38, .db = -4, .out = 0.12 },
        }),
        .taliyah_e => skill(-19, 0.18, 0.22, &.{
            .{ .clip = "rpg_stones_02", .rate = 1.08, .len = 0.56, .out = 0.16 },
            .{ .clip = "sfx100v2_stones_02", .at = 0.05, .rate = 1.18, .hp = 450, .len = 0.46, .db = -2, .out = 0.14 },
            .{ .clip = "rpg_item_stone_03", .at = 0.11, .rate = 1.32, .hp = 900, .len = 0.34, .db = -5, .out = 0.12 },
        }),
        .taliyah_r => ult(-13, 0.30, 0.34, &.{
            .{ .clip = "loop_rolling", .rate = 0.68, .rate_end = 0.95, .lp = 1200, .len = 1.25, .in = 0.06, .out = 0.35 },
            .{ .clip = "bfh1_rock_breaking_01", .at = 0.04, .rate = 0.76, .len = 1.10, .out = 0.30 },
            .{ .clip = "rpg_stones_03", .at = 0.14, .rate = 0.86, .rate_end = 1.12, .hp = 300, .len = 1.05, .db = -2, .out = 0.32 },
            .{ .clip = "sfx100v2_air_02", .at = 0.22, .rate = 0.92, .rate_end = 1.24, .hp = 600, .len = 0.92, .db = -5, .in = 0.12, .out = 0.30 },
        }),

        .teemo_q => skill(-20, 0.10, 0.14, &.{
            .{ .clip = "swh_07", .rate = 1.65, .hp = 700, .len = 0.20 },
            .{ .clip = "wep_arrow_02", .at = 0.01, .rate = 1.55, .rate_end = 1.25, .hp = 900, .len = 0.26, .db = -2, .out = 0.08 },
            .{ .clip = "cr1_cute_01", .at = 0.04, .rate = 1.62, .hp = 1100, .len = 0.24, .db = -5, .out = 0.09 },
        }),
        .teemo_w => skill(-21, 0.10, 0.12, &.{
            .{ .clip = "sfx100v2_footstep_wood_02", .rate = 1.45, .hp = 300, .len = 0.20, .db = -3 },
            .{ .clip = "p1_spring_03", .at = 0.03, .rate = 1.38, .rate_end = 1.78, .hp = 500, .len = 0.30, .db = -2, .out = 0.10 },
            .{ .clip = "cr1_cute_02", .at = 0.07, .rate = 1.42, .hp = 700, .len = 0.28, .db = -4, .out = 0.10 },
        }),
        .teemo_e => skill(-20, 0.08, 0.16, &.{
            .{ .clip = "cr1_spit_01", .rate = 1.32, .hp = 600, .len = 0.28, .db = -1, .out = 0.09 },
            .{ .clip = "stm_02", .at = 0.03, .from = 0.05, .rate = 1.48, .hp = 1400, .len = 0.32, .db = -4, .out = 0.14 },
            .{ .clip = "rp2_slime_01", .at = 0.05, .rate = 1.55, .hp = 800, .len = 0.22, .db = -5, .out = 0.08 },
        }),
        .teemo_r => ult(-14, 0.22, 0.22, &.{
            .{ .clip = "p1_plop_02", .rate = 0.96, .rate_end = 1.28, .len = 0.38, .db = 1, .out = 0.08 },
            .{ .clip = "p1_explosion", .at = 0.10, .rate = 1.18, .lp = 2200, .len = 0.45, .db = -1, .out = 0.18 },
            .{ .clip = "stm_01", .at = 0.12, .rate = 0.92, .hp = 700, .len = 0.95, .db = -2, .in = 0.04, .out = 0.38 },
            .{ .clip = "rp2_bubble_01", .at = 0.16, .rate = 0.78, .lp = 1900, .len = 0.62, .db = -4, .out = 0.22 },
        }),

        .twisted_fate_q => skill(-19, 0.14, 0.16, &.{
            .{ .clip = "kcas_card_fan", .rate = 1.35, .hp = 400, .len = 0.42, .db = 1, .out = 0.10 },
            .{ .clip = "kcas_card_slide", .at = 0.04, .rate = 1.55, .hp = 600, .len = 0.32, .db = -2, .out = 0.09 },
            .{ .clip = "swh_05", .at = 0.06, .rate = 1.45, .hp = 800, .len = 0.22, .db = -5, .out = 0.08 },
            .{ .clip = "shd_07", .at = 0.08, .rate = 1.65, .hp = 1200, .len = 0.30, .db = -6, .out = 0.12 },
        }),
        .twisted_fate_w => skill(-20, 0.14, 0.14, &.{
            .{ .clip = "kcas_card_shuf", .from = 0.10, .rate = 1.38, .hp = 500, .len = 0.34, .out = 0.08 },
            .{ .clip = "kcas_card_place", .at = 0.14, .rate = 1.45, .hp = 450, .len = 0.28, .db = 1, .out = 0.08 },
            .{ .clip = "rpg_gem_03", .at = 0.15, .rate = 1.32, .hp = 900, .len = 0.26, .db = -4, .out = 0.10 },
        }),
        .twisted_fate_e => skill(-20, 0.12, 0.14, &.{
            .{ .clip = "kcas_card_slide", .rate = 1.22, .hp = 500, .len = 0.34, .out = 0.10 },
            .{ .clip = "rpg_item_coins_02", .at = 0.05, .rate = 1.42, .hp = 1100, .len = 0.32, .db = -3, .out = 0.12 },
            .{ .clip = "spl_tp", .at = 0.08, .rate = 1.35, .hp = 800, .len = 0.28, .db = -5, .out = 0.10 },
        }),
        .twisted_fate_r => ult(-14, 0.30, 0.22, &.{
            .{ .clip = "kcas_card_shuf", .rate = 1.08, .rate_end = 1.45, .hp = 450, .len = 0.82, .db = -1, .out = 0.24 },
            .{ .clip = "spl_tp", .at = 0.06, .rate = 1.18, .rate_end = 1.48, .len = 1.20, .db = 1, .in = 0.04, .out = 0.36 },
            .{ .clip = "p1_bell_03", .at = 0.14, .rate = 0.86, .hp = 700, .len = 0.95, .db = -5, .out = 0.35 },
            .{ .clip = "kcas_card_fan", .at = 0.28, .rate = 0.92, .hp = 400, .len = 0.68, .db = -3, .out = 0.20 },
        }),

        .veigar_q => skill(-19, 0.16, 0.22, &.{
            .{ .clip = "shd_08", .rate = 1.42, .rate_end = 1.05, .len = 0.36, .out = 0.10 },
            .{ .clip = "rp2_magic", .at = 0.02, .rate = 1.28, .hp = 600, .len = 0.34, .db = -2, .out = 0.12 },
            .{ .clip = "p1_weird_01", .at = 0.05, .rate = 1.35, .hp = 700, .len = 0.22, .db = -5, .out = 0.08 },
        }),
        .veigar_w => skill(-17, 0.22, 0.30, &.{
            .{ .clip = "sf2_16a", .rate = 1.25, .rate_end = 0.58, .len = 0.46, .db = -1, .out = 0.14 },
            .{ .clip = "sf1_exp_02", .at = 0.14, .rate = 0.92, .lp = 2600, .len = 0.54, .db = 1, .out = 0.20 },
            .{ .clip = "shd_05", .at = 0.16, .rate = 0.78, .hp = 400, .len = 0.50, .db = -4, .out = 0.20 },
        }),
        .veigar_e => skill(-18, 0.22, 0.24, &.{
            .{ .clip = "shd_04", .rate = 1.12, .rate_end = 0.82, .len = 0.58, .out = 0.18 },
            .{ .clip = "loop_weird_01", .at = 0.04, .rate = 0.95, .hp = 600, .len = 0.52, .db = -3, .out = 0.18 },
            .{ .clip = "elc_ground", .at = 0.08, .rate = 1.18, .hp = 900, .len = 0.26, .db = -3, .out = 0.08 },
        }),
        .veigar_r => ult(-12, 0.30, 0.38, &.{
            .{ .clip = "rp2_spell", .rate = 0.72, .rate_end = 1.35, .len = 0.85, .db = -1, .out = 0.24 },
            .{ .clip = "sf1_exp_01", .at = 0.06, .rate = 0.78, .len = 1.22, .db = 1, .out = 0.40 },
            .{ .clip = "shd_09", .at = 0.08, .rate = 0.82, .hp = 500, .len = 1.08, .db = -2, .out = 0.35 },
            .{ .clip = "cr1_weird_01", .at = 0.12, .rate = 0.68, .lp = 2800, .len = 0.72, .db = -4, .out = 0.26 },
        }),

        .velkoz_q => skill(-19, 0.16, 0.22, &.{
            .{ .clip = "sf2_02a", .rate = 1.28, .len = 0.32, .out = 0.08 },
            .{ .clip = "cr1_alien_03", .at = 0.04, .rate = 1.35, .hp = 800, .len = 0.32, .db = -3, .out = 0.10 },
            .{ .clip = "sf2_20a", .at = 0.12, .rate = 1.42, .hp = 1000, .len = 0.22, .db = -2, .out = 0.07 },
        }),
        .velkoz_w => skill(-18, 0.18, 0.26, &.{
            .{ .clip = "cr1_alien_01", .rate = 0.92, .rate_end = 0.72, .len = 0.52, .out = 0.14 },
            .{ .clip = "spl_elec_01", .at = 0.06, .rate = 0.84, .lp = 2000, .len = 0.56, .db = -2, .out = 0.18 },
            .{ .clip = "sf2_04a", .at = 0.18, .rate = 1.18, .hp = 500, .len = 0.38, .db = -3, .out = 0.12 },
        }),
        .velkoz_e => skill(-18, 0.20, 0.28, &.{
            .{ .clip = "cr2_alien_04", .rate = 1.08, .rate_end = 0.75, .len = 0.42, .db = -2, .out = 0.12 },
            .{ .clip = "sf2_12a", .at = 0.08, .rate = 0.88, .rate_end = 1.32, .len = 0.38, .out = 0.12 },
            .{ .clip = "bfh1_rock_falling_09", .at = 0.10, .rate = 0.94, .lp = 2600, .len = 0.44, .db = -3, .out = 0.16 },
        }),
        .velkoz_r => ult(-12, 0.28, 0.36, &.{
            .{ .clip = "sf2_18a", .rate = 0.88, .rate_end = 1.06, .len = 1.32, .db = 1, .in = 0.03, .out = 0.35 },
            .{ .clip = "spl_elec_02", .at = 0.02, .rate = 0.76, .lp = 1800, .len = 1.28, .out = 0.34 },
            .{ .clip = "cr1_alien_02", .at = 0.05, .rate = 0.82, .hp = 500, .len = 0.95, .db = -3, .out = 0.28 },
            .{ .clip = "sf2_16a", .at = 0.12, .from = 0.15, .rate = 1.15, .hp = 1400, .len = 1.12, .db = -5, .out = 0.32 },
        }),

        .vex_q => skill(-19, 0.18, 0.18, &.{
            .{ .clip = "rp2_shade_01", .rate = 0.85, .rate_end = 1.48, .len = 0.46, .out = 0.12 },
            .{ .clip = "ghs_breath", .at = 0.04, .from = 0.08, .rate = 1.15, .rate_end = 1.65, .hp = 400, .lp = 3200, .len = 0.48, .db = -3, .out = 0.18 },
            .{ .clip = "bat_swish_04", .at = 0.14, .rate = 1.35, .hp = 600, .len = 0.26, .db = -4, .out = 0.08 },
        }),
        .vex_w => skill(-18, 0.18, 0.24, &.{
            .{ .clip = "p1_slam_04", .rate = 0.92, .lp = 1800, .len = 0.28, .out = 0.08 },
            .{ .clip = "shd_02", .at = 0.02, .rate = 1.18, .len = 0.44, .db = -2, .out = 0.14 },
            .{ .clip = "rp2_shade_02", .at = 0.04, .rate = 1.22, .hp = 450, .len = 0.40, .db = -2, .out = 0.14 },
        }),
        .vex_e => skill(-19, 0.22, 0.18, &.{
            .{ .clip = "rp2_shade_03", .rate = 0.86, .rate_end = 0.62, .lp = 2400, .len = 0.62, .out = 0.22 },
            .{ .clip = "ghs_breath", .at = 0.08, .from = 0.22, .rate = 0.74, .hp = 350, .lp = 2200, .len = 0.56, .db = -4, .in = 0.04, .out = 0.22 },
            .{ .clip = "p1_weird_03", .at = 0.10, .rate = 0.94, .hp = 500, .len = 0.42, .db = -5, .out = 0.14 },
        }),
        .vex_r => ult(-13, 0.30, 0.30, &.{
            .{ .clip = "cr1_howl", .rate = 1.18, .rate_end = 1.52, .hp = 350, .len = 0.72, .out = 0.20 },
            .{ .clip = "rp2_shade_03", .at = 0.04, .rate = 0.78, .rate_end = 1.12, .len = 1.18, .out = 0.34 },
            .{ .clip = "sfx100v2_air_01", .at = 0.08, .from = 0.12, .rate = 0.96, .rate_end = 1.38, .hp = 700, .len = 1.05, .db = -4, .out = 0.34 },
            .{ .clip = "p1_gong_02", .at = 0.16, .rate = 0.62, .lp = 1900, .len = 0.92, .db = -5, .out = 0.32 },
        }),

        .viktor_q => skill(-19, 0.14, 0.22, &.{
            .{ .clip = "sf1_shoot_01", .rate = 1.22, .len = 0.24, .out = 0.06 },
            .{ .clip = "shd_06", .at = 0.03, .rate = 1.32, .hp = 300, .len = 0.38, .db = -2, .out = 0.14 },
            .{ .clip = "krpg_latch", .at = 0.06, .rate = 1.45, .hp = 1200, .len = 0.20, .db = -5, .out = 0.06 },
        }),
        .viktor_w => skill(-19, 0.20, 0.20, &.{
            .{ .clip = "shd_08", .rate = 0.92, .rate_end = 0.56, .lp = 2200, .len = 0.62, .out = 0.20 },
            .{ .clip = "shd_03", .at = 0.05, .rate = 0.78, .lp = 1200, .len = 0.58, .db = -2, .out = 0.20 },
            .{ .clip = "elc_crackle", .at = 0.10, .rate = 1.18, .hp = 1800, .len = 0.38, .db = -5, .out = 0.12 },
        }),
        .viktor_e => skill(-17, 0.16, 0.30, &.{
            .{ .clip = "sf2_05a", .rate = 1.08, .rate_end = 0.86, .len = 0.48, .db = 1, .out = 0.12 },
            .{ .clip = "spl_elec_01", .at = 0.03, .rate = 1.18, .hp = 450, .len = 0.56, .db = -1, .out = 0.18 },
            .{ .clip = "elc_snap", .at = 0.18, .from = 0.08, .rate = 1.35, .hp = 900, .len = 0.36, .db = -4, .out = 0.14 },
        }),
        .viktor_r => ult(-12, 0.28, 0.36, &.{
            .{ .clip = "elc_snap", .rate = 0.88, .rate_end = 1.15, .len = 1.08, .out = 0.32 },
            .{ .clip = "shd_07", .at = 0.04, .from = 0.18, .rate = 0.95, .lp = 3800, .len = 1.24, .in = 0.04, .out = 0.38 },
            .{ .clip = "elc_hit", .at = 0.08, .rate = 0.82, .len = 0.82, .db = -1, .out = 0.28 },
            .{ .clip = "elc_turbo", .at = 0.14, .from = 0.12, .rate = 1.12, .hp = 1200, .len = 1.05, .db = -4, .out = 0.34 },
        }),

        .vladimir_q => skill(-19, 0.16, 0.22, &.{
            .{ .clip = "ws_slime_01", .rate = 1.05, .rev = true, .lp = 2800, .len = 0.40, .in = 0.04, .out = 0.08 },
            .{ .clip = "md_01", .at = 0.04, .rate = 0.88, .lp = 2200, .len = 0.38, .db = -2, .out = 0.12 },
            .{ .clip = "rp2_magic", .at = 0.10, .rate = 0.82, .rate_end = 1.12, .lp = 2600, .len = 0.34, .db = -5, .out = 0.12 },
        }),
        .vladimir_w => skill(-18, 0.20, 0.20, &.{
            .{ .clip = "ws_splash_04", .rate = 0.76, .rate_end = 0.58, .lp = 2400, .len = 0.58, .out = 0.18 },
            .{ .clip = "loop_water_boiling", .at = 0.06, .from = 0.15, .rate = 0.82, .lp = 1800, .len = 0.60, .db = -2, .in = 0.04, .out = 0.22 },
            .{ .clip = "md_03", .at = 0.08, .rate = 0.72, .lp = 1500, .len = 0.38, .db = -3, .out = 0.12 },
        }),
        .vladimir_e => skill(-18, 0.16, 0.28, &.{
            .{ .clip = "ws_slime_03", .rate = 0.92, .rate_end = 1.24, .lp = 3000, .len = 0.48, .out = 0.14 },
            .{ .clip = "ws_splash_02", .at = 0.05, .rate = 1.08, .hp = 350, .lp = 3800, .len = 0.46, .db = -2, .out = 0.16 },
            .{ .clip = "md_02", .at = 0.07, .rate = 1.15, .len = 0.26, .db = -3, .out = 0.08 },
        }),
        .vladimir_r => ult(-13, 0.30, 0.34, &.{
            .{ .clip = "ws_splash_01", .rate = 0.64, .lp = 2600, .len = 1.18, .out = 0.36 },
            .{ .clip = "ws_slime_02", .at = 0.03, .rate = 0.58, .lp = 2000, .len = 0.74, .out = 0.24 },
            .{ .clip = "ws_water_01", .at = 0.06, .from = 0.10, .rate = 0.68, .lp = 2200, .len = 1.25, .db = -3, .out = 0.40 },
            .{ .clip = "hrn_02", .at = 0.10, .from = 0.08, .rate = 0.56, .lp = 1400, .len = 1.15, .db = -4, .in = 0.05, .out = 0.42 },
        }),

        .xerath_q => skill(-18, 0.18, 0.28, &.{
            .{ .clip = "elc_crackle", .rate = 1.35, .rate_end = 1.08, .hp = 350, .len = 0.48, .out = 0.14 },
            .{ .clip = "spl_elec_01", .at = 0.02, .rate = 1.42, .hp = 800, .len = 0.44, .db = -1, .out = 0.16 },
            .{ .clip = "sf2_08a", .at = 0.04, .rate = 1.24, .hp = 500, .len = 0.42, .db = -4, .out = 0.14 },
        }),
        .xerath_w => skill(-17, 0.22, 0.34, &.{
            .{ .clip = "elc_boom", .rate = 1.08, .lp = 2800, .len = 0.60, .db = 1, .out = 0.22 },
            .{ .clip = "elc_hit", .at = 0.03, .rate = 1.22, .hp = 400, .len = 0.48, .db = -1, .out = 0.16 },
            .{ .clip = "p1_bell_01", .at = 0.06, .rate = 1.18, .hp = 900, .len = 0.52, .db = -6, .out = 0.20 },
        }),
        .xerath_e => skill(-19, 0.16, 0.24, &.{
            .{ .clip = "spl_elec_01", .rate = 1.28, .len = 0.40, .out = 0.12 },
            .{ .clip = "sf2_08a", .at = 0.03, .rate = 1.15, .rate_end = 1.48, .hp = 500, .len = 0.34, .db = -2, .out = 0.10 },
            .{ .clip = "elc_crackle", .at = 0.05, .rate = 1.48, .hp = 1600, .len = 0.30, .db = -4, .out = 0.10 },
        }),
        .xerath_r => ult(-12, 0.32, 0.40, &.{
            .{ .clip = "shd_05", .rate = 0.82, .rate_end = 1.32, .len = 0.92, .db = -1, .out = 0.26 },
            .{ .clip = "elc_boom", .at = 0.08, .rate = 0.72, .len = 1.25, .db = 1, .out = 0.42 },
            .{ .clip = "sfx100v2_thunder_01", .at = 0.10, .from = 0.08, .rate = 0.96, .lp = 3200, .len = 1.28, .db = -1, .out = 0.44 },
            .{ .clip = "spl_elec_01", .at = 0.14, .from = 0.20, .rate = 1.08, .hp = 1000, .len = 1.05, .db = -4, .out = 0.36 },
        }),

        .ziggs_q => skill(-18, 0.16, 0.32, &.{
            .{ .clip = "mw_spring_01", .rate = 1.35, .hp = 500, .len = 0.26, .db = -4, .out = 0.08 },
            .{ .clip = "bg_bang_02", .at = 0.06, .rate = 1.18, .len = 0.52, .db = 1, .out = 0.18 },
            .{ .clip = "gun_powder", .at = 0.08, .from = 0.06, .rate = 1.35, .hp = 1400, .len = 0.42, .db = -5, .out = 0.16 },
        }),
        .ziggs_w => skill(-18, 0.16, 0.30, &.{
            .{ .clip = "p1_metal_02", .rate = 1.28, .hp = 700, .len = 0.22, .db = -3, .out = 0.06 },
            .{ .clip = "bg_bang_03", .at = 0.05, .rate = 1.12, .rate_end = 1.38, .len = 0.50, .db = 1, .out = 0.16 },
            .{ .clip = "bg_fw_01", .at = 0.07, .rate = 1.25, .hp = 400, .len = 0.46, .db = -3, .out = 0.16 },
        }),
        .ziggs_e => skill(-19, 0.16, 0.26, &.{
            .{ .clip = "bg_shot_02", .rate = 1.25, .len = 0.30, .db = -1, .out = 0.08 },
            .{ .clip = "rpg_item_coins_03", .at = 0.04, .rate = 0.78, .hp = 600, .len = 0.46, .db = -2, .out = 0.14 },
            .{ .clip = "bg_bang_01", .at = 0.10, .rate = 1.42, .hp = 350, .len = 0.42, .db = -2, .out = 0.14 },
        }),
        .ziggs_r => ult(-12, 0.30, 0.42, &.{
            .{ .clip = "sf1_rocket_01", .rate = 1.15, .rate_end = 0.62, .len = 0.72, .db = -1, .out = 0.20 },
            .{ .clip = "bg_cannon_03", .at = 0.10, .rate = 0.68, .len = 1.05, .db = 1, .out = 0.32 },
            .{ .clip = "bg_fw_02", .at = 0.12, .rate = 0.78, .len = 1.22, .out = 0.42 },
            .{ .clip = "rpg_spell_fire_07", .at = 0.18, .rate = 0.72, .lp = 2800, .len = 0.86, .db = -3, .out = 0.30 },
        }),

        .zoe_q => skill(-19, 0.18, 0.14, &.{
            .{ .clip = "rpg_spell_02", .rate = 1.35, .rate_end = 1.72, .hp = 500, .len = 0.38, .out = 0.12 },
            .{ .clip = "chm_03", .at = 0.03, .rate = 1.48, .hp = 900, .len = 0.46, .db = -2, .out = 0.18 },
            .{ .clip = "rpg_gem_01", .at = 0.06, .rate = 1.55, .hp = 1100, .len = 0.22, .db = -4, .out = 0.08 },
        }),
        .zoe_w => skill(-20, 0.16, 0.12, &.{
            .{ .clip = "chm_02", .rate = 1.45, .hp = 700, .len = 0.44, .out = 0.16 },
            .{ .clip = "p1_glass_03", .at = 0.04, .rate = 1.38, .hp = 1000, .len = 0.34, .db = -3, .out = 0.12 },
            .{ .clip = "swh_02", .at = 0.09, .rate = 1.65, .hp = 700, .len = 0.20, .db = -5, .out = 0.07 },
        }),
        .zoe_e => skill(-19, 0.22, 0.12, &.{
            .{ .clip = "ws_bubble_01", .rate = 1.18, .rate_end = 0.86, .len = 0.52, .db = 1, .out = 0.16 },
            .{ .clip = "ws_bubble_02", .at = 0.05, .rate = 1.35, .len = 0.34, .db = -2, .out = 0.10 },
            .{ .clip = "chm_04", .at = 0.09, .rate = 1.12, .rate_end = 0.92, .hp = 600, .len = 0.56, .db = -4, .out = 0.22 },
        }),
        .zoe_r => ult(-15, 0.26, 0.20, &.{
            .{ .clip = "spl_tp", .rate = 1.28, .rate_end = 1.65, .len = 0.42, .out = 0.10 },
            .{ .clip = "sf1_tp_02", .at = 0.04, .rate = 1.22, .rate_end = 0.88, .len = 0.98, .out = 0.32 },
            .{ .clip = "ws_bubble_03", .at = 0.08, .rate = 1.15, .hp = 600, .len = 0.52, .db = -3, .out = 0.18 },
            .{ .clip = "chm_02", .at = 0.22, .rate = 1.35, .hp = 800, .len = 0.82, .db = -3, .out = 0.30 },
        }),

        .zyra_q => skill(-18, 0.16, 0.24, &.{
            .{ .clip = "mw_wood_cracking_02", .rate = 1.18, .hp = 400, .len = 0.24, .out = 0.06 },
            .{ .clip = "mw_wood_brk_01", .at = 0.03, .rate = 1.08, .len = 0.46, .out = 0.14 },
            .{ .clip = "ws_slime_04", .at = 0.07, .rate = 1.25, .hp = 600, .len = 0.34, .db = -4, .out = 0.12 },
        }),
        .zyra_w => skill(-21, 0.12, 0.12, &.{
            .{ .clip = "rpg_wood_02", .rate = 1.32, .len = 0.20, .out = 0.06 },
            .{ .clip = "rp2_slime_02", .at = 0.03, .rate = 1.18, .lp = 2600, .len = 0.24, .db = -3, .out = 0.08 },
            .{ .clip = "cr2_bug_02", .at = 0.06, .rate = 1.38, .hp = 900, .len = 0.24, .db = -6, .out = 0.09 },
        }),
        .zyra_e => skill(-18, 0.16, 0.26, &.{
            .{ .clip = "bat_swish_02", .rate = 1.05, .len = 0.34, .db = -2, .out = 0.10 },
            .{ .clip = "bfh1_breaking_02", .at = 0.03, .rate = 0.96, .len = 0.50, .out = 0.16 },
            .{ .clip = "rpg_item_wood_03", .at = 0.09, .rate = 1.12, .hp = 500, .len = 0.30, .db = -2, .out = 0.10 },
        }),
        .zyra_r => ult(-13, 0.28, 0.34, &.{
            .{ .clip = "bfh1_breaking_03", .rate = 0.68, .len = 0.78, .out = 0.24 },
            .{ .clip = "mw_wood_brk_01", .at = 0.04, .rate = 0.64, .rate_end = 0.92, .len = 0.84, .db = 1, .out = 0.26 },
            .{ .clip = "bfh1_falling_04", .at = 0.10, .rate = 0.88, .hp = 350, .len = 1.18, .db = -2, .out = 0.38 },
            .{ .clip = "cr2_bug_01", .at = 0.18, .rate = 0.72, .hp = 600, .len = 0.44, .db = -4, .out = 0.16 },
        }),

        .swain_q => skill(-17, 0.16, 0.34, &.{
            .{ .clip = "elc_ground", .rate = 0.88, .len = 0.30, .db = 1, .out = 0.08 },
            .{ .clip = "spl_elec_01", .at = 0.02, .from = 0.10, .rate = 0.84, .lp = 3800, .len = 0.40, .db = -1, .out = 0.14 },
            .{ .clip = "bfh1_hit_07", .at = 0.04, .rate = 0.78, .lp = 2000, .len = 0.34, .db = -2, .out = 0.12 },
        }),
        .swain_w => skill(-18, 0.24, 0.24, &.{
            .{ .clip = "crow_caw", .rate = 0.88, .hp = 400, .len = 0.52, .db = -1, .out = 0.14 },
            .{ .clip = "rp2_magic", .at = 0.06, .rate = 0.68, .lp = 2400, .len = 0.60, .out = 0.22 },
            .{ .clip = "p1_slam_02", .at = 0.14, .rate = 0.72, .lp = 1800, .len = 0.48, .db = -2, .out = 0.16 },
        }),
        .swain_e => skill(-18, 0.18, 0.26, &.{
            .{ .clip = "krpg_cloth", .rate = 1.08, .hp = 350, .len = 0.44, .db = -2, .out = 0.12 },
            .{ .clip = "rp2_shade_02", .at = 0.04, .rate = 0.86, .rate_end = 1.18, .len = 0.54, .out = 0.16 },
            .{ .clip = "cr2_atk_02", .at = 0.14, .rate = 0.92, .hp = 500, .len = 0.34, .db = -2, .out = 0.10 },
        }),
        .swain_r => ult(-12, 0.32, 0.38, &.{
            .{ .clip = "crow_caw", .rate = 0.74, .len = 0.68, .db = -1, .out = 0.18 },
            .{ .clip = "cr2_roar_05", .at = 0.03, .rate = 0.68, .lp = 2600, .len = 1.22, .db = 1, .out = 0.38 },
            .{ .clip = "hrn_01", .at = 0.07, .from = 0.10, .rate = 0.62, .lp = 2000, .len = 1.26, .db = -2, .in = 0.06, .out = 0.44 },
            .{ .clip = "rpg_spell_fire_06", .at = 0.12, .rate = 0.76, .hp = 300, .len = 1.05, .db = -3, .out = 0.35 },
        }),

        .rumble_q => skill(-17, 0.14, 0.34, &.{
            .{ .clip = "loop_machine_02", .rate = 1.18, .rate_end = 1.42, .len = 0.58, .db = -1, .out = 0.14 },
            .{ .clip = "rpg_spell_fire_01", .at = 0.02, .rate = 1.08, .hp = 300, .len = 0.64, .db = 1, .out = 0.18 },
            .{ .clip = "stm_03", .at = 0.05, .from = 0.08, .rate = 1.12, .hp = 1400, .len = 0.56, .db = -4, .out = 0.18 },
        }),
        .rumble_w => skill(-19, 0.12, 0.26, &.{
            .{ .clip = "mw_metal_sheet", .rate = 0.95, .len = 0.40, .out = 0.12 },
            .{ .clip = "loop_saw", .at = 0.03, .from = 0.10, .rate = 1.22, .rate_end = 1.62, .hp = 500, .len = 0.44, .db = -2, .out = 0.14 },
            .{ .clip = "p1_metal_07", .at = 0.05, .rate = 1.08, .lp = 2200, .len = 0.38, .db = -3, .out = 0.12 },
        }),
        .rumble_e => skill(-18, 0.14, 0.30, &.{
            .{ .clip = "gun2_shotty", .rate = 1.28, .lp = 3200, .len = 0.32, .out = 0.10 },
            .{ .clip = "chn_03", .at = 0.03, .from = 0.05, .rate = 1.35, .hp = 800, .len = 0.36, .db = -3, .out = 0.12 },
            .{ .clip = "elc_hit", .at = 0.05, .rate = 1.45, .hp = 600, .len = 0.34, .db = -2, .out = 0.12 },
        }),
        .rumble_r => ult(-12, 0.26, 0.42, &.{
            .{ .clip = "sf1_rocket_01", .rate = 1.35, .rate_end = 0.88, .len = 1.02, .out = 0.28 },
            .{ .clip = "bg_cannon_01", .at = 0.08, .rate = 0.96, .len = 0.95, .db = 1, .out = 0.30 },
            .{ .clip = "rpg_spell_fire_04", .at = 0.14, .rate = 0.88, .len = 1.24, .out = 0.40 },
            .{ .clip = "loop_saw", .at = 0.18, .from = 0.20, .rate = 0.82, .rate_end = 1.18, .hp = 700, .len = 0.92, .db = -5, .out = 0.30 },
        }),

        .fiddlesticks_q => skill(-17, 0.22, 0.28, &.{
            .{ .clip = "cr1_scream_01", .rate = 1.12, .rate_end = 0.86, .hp = 500, .len = 0.58, .db = 1, .out = 0.16 },
            .{ .clip = "crow_caw", .at = 0.03, .rate = 1.24, .hp = 600, .len = 0.42, .db = -2, .out = 0.12 },
            .{ .clip = "p1_wooded_box_open", .at = 0.05, .rate = 0.82, .lp = 2000, .len = 0.34, .db = -4, .out = 0.10 },
        }),
        .fiddlesticks_w => skill(-18, 0.22, 0.22, &.{
            .{ .clip = "ghs_breath", .from = 0.15, .rate = 0.95, .rate_end = 1.22, .rev = true, .hp = 300, .lp = 3000, .len = 0.64, .in = 0.06, .out = 0.18 },
            .{ .clip = "cr1_weird_02", .at = 0.04, .rate = 0.76, .lp = 2400, .len = 0.44, .db = -2, .out = 0.14 },
            .{ .clip = "mw_wood_close_02", .at = 0.08, .rate = 0.78, .lp = 1800, .len = 0.38, .db = -5, .out = 0.12 },
        }),
        .fiddlesticks_e => skill(-18, 0.18, 0.28, &.{
            .{ .clip = "wep_scrape_01", .from = 0.08, .rate = 1.28, .hp = 900, .len = 0.42, .out = 0.12 },
            .{ .clip = "swd_slash_06", .at = 0.03, .rate = 0.92, .len = 0.46, .out = 0.14 },
            .{ .clip = "krpg_slice_02", .at = 0.07, .rate = 1.18, .hp = 700, .len = 0.34, .db = -2, .out = 0.10 },
        }),
        .fiddlesticks_r => ult(-12, 0.34, 0.38, &.{
            .{ .clip = "cr1_scream_01", .rate = 0.82, .rate_end = 1.14, .len = 1.08, .db = 1, .out = 0.30 },
            .{ .clip = "crow_caw", .at = 0.03, .rate = 1.05, .len = 0.58, .out = 0.16 },
            .{ .clip = "sfx100v2_air_01", .at = 0.06, .from = 0.25, .rate = 0.76, .hp = 350, .lp = 3800, .len = 1.28, .db = -2, .out = 0.42 },
            .{ .clip = "crow_caw", .at = 0.16, .rate = 1.32, .hp = 500, .len = 0.52, .db = -1, .out = 0.16 },
        }),

        .ivern_q => skill(-19, 0.16, 0.12, &.{
            .{ .clip = "mw_wood_hit_08", .rate = 1.12, .lp = 2800, .len = 0.32, .out = 0.08 },
            .{ .clip = "rpg_item_wood_02", .at = 0.03, .rate = 1.24, .hp = 350, .len = 0.24, .db = -2, .out = 0.08 },
            .{ .clip = "p1_glass_03", .at = 0.06, .rate = 1.18, .hp = 500, .lp = 3600, .len = 0.44, .db = -4, .out = 0.16 },
        }),
        .ivern_w => skill(-20, 0.18, 0.10, &.{
            .{ .clip = "krpg_cloth", .rate = 0.86, .rate_end = 1.18, .hp = 400, .lp = 3200, .len = 0.52, .out = 0.18 },
            .{ .clip = "heal_restore", .at = 0.05, .rate = 1.15, .hp = 450, .lp = 3000, .len = 0.54, .db = -3, .in = 0.04, .out = 0.20 },
            .{ .clip = "sfx100v2_footstep_wood_01", .at = 0.08, .rate = 1.32, .lp = 2400, .len = 0.22, .db = -5, .out = 0.08 },
        }),
        .ivern_e => skill(-19, 0.16, 0.14, &.{
            .{ .clip = "heal_words", .from = 0.08, .rate = 1.22, .hp = 350, .lp = 2800, .len = 0.52, .db = -1, .in = 0.03, .out = 0.18 },
            .{ .clip = "bfh1_wood_hit_02", .at = 0.04, .rate = 1.15, .lp = 2200, .len = 0.28, .out = 0.09 },
            .{ .clip = "p1_pot_01", .at = 0.08, .rate = 1.28, .lp = 2600, .len = 0.34, .db = -3, .out = 0.12 },
        }),
        .ivern_r => ult(-14, 0.26, 0.24, &.{
            .{ .clip = "cr2_stomp", .rate = 0.68, .lp = 1400, .len = 0.62, .db = 1, .out = 0.18 },
            .{ .clip = "rp2_giant_01", .at = 0.05, .rate = 0.78, .lp = 2000, .len = 0.80, .out = 0.26 },
            .{ .clip = "bfh1_rock_falling_03", .at = 0.10, .rate = 0.82, .lp = 2600, .len = 0.92, .db = -2, .out = 0.30 },
            .{ .clip = "heal_restore", .at = 0.14, .from = 0.20, .rate = 0.94, .hp = 450, .len = 1.08, .db = -4, .in = 0.06, .out = 0.38 },
        }),

        .bard_q => skill(-19, 0.20, 0.14, &.{
            .{ .clip = "kjng_pizz_01", .rate = 1.22, .len = 0.40, .out = 0.12 },
            .{ .clip = "kjng_steel_03", .at = 0.03, .rate = 1.28, .hp = 400, .len = 0.46, .db = -1, .out = 0.16 },
            .{ .clip = "chm_01", .at = 0.09, .rate = 1.35, .hp = 700, .len = 0.48, .db = -3, .out = 0.18 },
        }),
        .bard_w => skill(-20, 0.22, 0.10, &.{
            .{ .clip = "kjng_steel_01", .rate = 1.05, .len = 0.58, .out = 0.22 },
            .{ .clip = "kjng_pizz_02", .at = 0.06, .rate = 1.18, .hp = 350, .len = 0.54, .db = -2, .out = 0.20 },
            .{ .clip = "chm_02", .at = 0.10, .rate = 1.12, .hp = 600, .len = 0.56, .db = -4, .out = 0.22 },
        }),
        .bard_e => skill(-18, 0.24, 0.14, &.{
            .{ .clip = "p1_bell_01", .rate = 0.88, .rate_end = 1.14, .lp = 2800, .len = 0.62, .out = 0.20 },
            .{ .clip = "kjng_steel_02", .at = 0.04, .rate = 1.12, .hp = 400, .len = 0.60, .db = -2, .out = 0.22 },
            .{ .clip = "spl_tp", .at = 0.08, .from = 0.12, .rate = 1.32, .hp = 500, .len = 0.56, .db = -4, .in = 0.04, .out = 0.22 },
        }),
        .bard_r => ult(-13, 0.34, 0.20, &.{
            .{ .clip = "kjng_pizz_03", .rate = 0.92, .rate_end = 1.22, .len = 0.88, .db = -1, .out = 0.26 },
            .{ .clip = "p1_gong_01", .at = 0.06, .rate = 0.84, .len = 1.28, .db = 1, .out = 0.44 },
            .{ .clip = "p1_bell_01", .at = 0.10, .rate = 0.96, .hp = 600, .len = 1.18, .db = -1, .out = 0.40 },
            .{ .clip = "chm_04", .at = 0.16, .rate = 0.88, .hp = 700, .len = 1.16, .db = -3, .in = 0.05, .out = 0.42 },
        }),

        else => null,
    };
}
