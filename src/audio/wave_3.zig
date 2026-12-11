const cues = @import("cues.zig");
const hero_cues = @import("hero_cues.zig");
const Cue = cues.Cue;
const Sound = cues.Sound;
const skill = hero_cues.skill;
const ult = hero_cues.ult;

pub fn def(c: Cue) ?Sound {
    return switch (c) {
        .twitch_q => skill(-20, 0.14, 0.12, &.{
            .{ .clip = "krpg_cloth", .rate = 1.35, .hp = 500, .len = 0.34, .out = 0.14 },
            .{ .clip = "stm_01", .rate = 1.45, .rate_end = 1.95, .at = 0.04, .hp = 1200, .lp = 5500, .len = 0.44, .in = 0.06, .out = 0.22, .db = -3 },
            .{ .clip = "rp2_bubble_01", .rate = 1.50, .at = 0.10, .len = 0.28, .out = 0.10, .db = -6 },
        }),
        .twitch_w => skill(-19, 0.16, 0.18, &.{
            .{ .clip = "swh_04", .rate = 0.65, .len = 0.20, .db = -4 },
            .{ .clip = "bfh1_glass_brk_02", .rate = 1.18, .at = 0.06, .hp = 900, .len = 0.30, .out = 0.10, .db = -1 },
            .{ .clip = "ws_slime_01", .rate = 0.92, .at = 0.08, .lp = 4200, .len = 0.44, .out = 0.16 },
            .{ .clip = "stm_02", .rate = 1.15, .at = 0.12, .hp = 900, .lp = 4800, .len = 0.48, .out = 0.24, .db = -5 },
        }),
        .twitch_e => skill(-18, 0.16, 0.30, &.{
            .{ .clip = "ws_slime_03", .rate = 1.25, .rate_end = 0.72, .len = 0.42, .out = 0.14 },
            .{ .clip = "bfh1_hit_08", .rate = 1.05, .at = 0.02, .lp = 3200, .len = 0.30, .out = 0.10, .db = -2 },
            .{ .clip = "cr1_spit_01", .rate = 1.12, .at = 0.03, .hp = 600, .len = 0.36, .out = 0.12, .db = -1 },
        }),
        .twitch_r => ult(-14, 0.24, 0.34, &.{
            .{ .clip = "krpg_latch", .rate = 0.75, .len = 0.34 },
            .{ .clip = "stm_03", .rate = 0.90, .rate_end = 1.25, .at = 0.04, .hp = 700, .len = 0.95, .out = 0.40, .db = -3 },
            .{ .clip = "bat_bow", .rate = 0.78, .rate_end = 1.15, .at = 0.05, .len = 0.56, .out = 0.20, .db = 1 },
            .{ .clip = "ws_slime_04", .rate = 0.60, .at = 0.12, .lp = 4500, .len = 0.72, .out = 0.30, .db = -5 },
        }),

        .varus_q => skill(-18, 0.18, 0.26, &.{
            .{ .clip = "bat_bow", .rate = 0.85, .rate_end = 1.25, .len = 0.46, .out = 0.14 },
            .{ .clip = "wep_arrow_02", .rate = 1.15, .at = 0.03, .hp = 700, .len = 0.48, .out = 0.18, .db = -1 },
            .{ .clip = "rp2_shade_01", .rate = 1.10, .at = 0.05, .lp = 2400, .len = 0.42, .out = 0.18, .db = -5 },
        }),
        .varus_w => skill(-20, 0.20, 0.18, &.{
            .{ .clip = "rp2_shade_02", .rate = 1.20, .rev = true, .in = 0.12, .len = 0.44, .out = 0.12, .db = -2 },
            .{ .clip = "heal_restore", .rate = 0.72, .at = 0.08, .lp = 2000, .len = 0.48, .out = 0.22, .db = -4 },
            .{ .clip = "rpg_blade_03", .rate = 1.45, .at = 0.10, .hp = 1200, .len = 0.26, .out = 0.08, .db = -3 },
        }),
        .varus_e => skill(-18, 0.20, 0.24, &.{
            .{ .clip = "wep_arrow_01", .rate = 1.18, .len = 0.36, .out = 0.10, .db = -1 },
            .{ .clip = "wep_arrow_02", .rate = 0.96, .at = 0.07, .len = 0.42, .out = 0.14, .db = -2 },
            .{ .clip = "rp2_shade_03", .rate = 1.25, .at = 0.10, .lp = 2200, .len = 0.50, .out = 0.24, .db = -6 },
            .{ .clip = "bfh1_rock_falling_08", .rate = 1.15, .at = 0.12, .lp = 3600, .len = 0.34, .out = 0.12, .db = -3 },
        }),
        .varus_r => ult(-13, 0.30, 0.32, &.{
            .{ .clip = "chn_01", .rate = 0.88, .rate_end = 1.18, .len = 1.05, .out = 0.38 },
            .{ .clip = "rp2_shade_03", .rate = 0.75, .at = 0.02, .lp = 2400, .len = 1.15, .out = 0.45, .db = -1 },
            .{ .clip = "rpg_chain_02", .rate = 0.72, .at = 0.04, .hp = 700, .len = 0.62, .out = 0.20, .db = -2 },
            .{ .clip = "p1_gong_02", .rate = 0.58, .at = 0.08, .lp = 1600, .len = 1.00, .out = 0.45, .db = -5 },
        }),

        .vayne_q => skill(-21, 0.10, 0.14, &.{
            .{ .clip = "krpg_cloth", .rate = 1.75, .hp = 400, .len = 0.28, .out = 0.10 },
            .{ .clip = "swh_03", .rate = 0.72, .at = 0.02, .len = 0.20, .db = -3 },
            .{ .clip = "krpg_latch", .rate = 1.48, .at = 0.08, .hp = 1200, .len = 0.20, .out = 0.06, .db = -3 },
        }),
        .vayne_w => skill(-19, 0.16, 0.20, &.{
            .{ .clip = "rp2_metal_ring", .rate = 1.45, .hp = 1000, .len = 0.38, .out = 0.18 },
            .{ .clip = "wep_arrow_01", .rate = 1.65, .at = 0.01, .hp = 900, .len = 0.26, .out = 0.08, .db = -2 },
            .{ .clip = "rpg_gem_03", .rate = 1.35, .at = 0.03, .hp = 1400, .len = 0.22, .out = 0.10, .db = -4 },
        }),
        .vayne_e => skill(-17, 0.16, 0.34, &.{
            .{ .clip = "bat_bow", .rate = 0.68, .len = 0.38, .out = 0.12 },
            .{ .clip = "mw_wood_slam_01", .rate = 0.82, .at = 0.04, .len = 0.38, .out = 0.12, .db = 1 },
            .{ .clip = "mw_metal_hit_02", .rate = 0.95, .at = 0.05, .len = 0.32, .out = 0.10, .db = -2 },
            .{ .clip = "bfh1_wood_hit_02", .rate = 0.72, .at = 0.06, .lp = 1200, .len = 0.34, .out = 0.14, .db = -2 },
        }),
        .vayne_r => ult(-14, 0.28, 0.26, &.{
            .{ .clip = "p1_bell_03", .rate = 0.62, .lp = 3600, .len = 1.10, .out = 0.48, .db = -1 },
            .{ .clip = "ghs_breath", .rate = 0.95, .rate_end = 0.65, .at = 0.02, .hp = 350, .lp = 2800, .len = 1.05, .out = 0.45, .db = -3 },
            .{ .clip = "wep_unsheathe_02", .rate = 0.88, .at = 0.05, .len = 0.50, .out = 0.18 },
            .{ .clip = "crow_caw", .rate = 0.68, .at = 0.10, .lp = 2200, .len = 0.65, .out = 0.30, .db = -6 },
        }),

        .xayah_q => skill(-19, 0.14, 0.20, &.{
            .{ .clip = "krpg_slice_01", .rate = 1.55, .hp = 900, .len = 0.28, .out = 0.10 },
            .{ .clip = "kcas_card_slide", .rate = 1.45, .at = 0.02, .hp = 1400, .len = 0.32, .out = 0.12, .db = -4 },
            .{ .clip = "krpg_slice_02", .rate = 1.70, .at = 0.08, .hp = 1000, .len = 0.28, .out = 0.10, .db = -1 },
        }),
        .xayah_w => skill(-20, 0.16, 0.16, &.{
            .{ .clip = "kcas_card_fan", .rate = 1.25, .rate_end = 1.65, .hp = 800, .len = 0.46, .out = 0.18 },
            .{ .clip = "bat_swish_04", .rate = 1.20, .at = 0.04, .len = 0.30, .out = 0.12, .db = -2 },
            .{ .clip = "rp2_unsheathe_02", .rate = 1.42, .at = 0.09, .hp = 1300, .len = 0.32, .out = 0.14, .db = -4 },
        }),
        .xayah_e => skill(-18, 0.18, 0.28, &.{
            .{ .clip = "sfx100v2_air_02", .rate = 1.45, .rev = true, .in = 0.14, .hp = 700, .len = 0.44, .out = 0.08, .db = -2 },
            .{ .clip = "wep_arrow_01", .rate = 1.30, .rev = true, .at = 0.06, .in = 0.10, .len = 0.36, .out = 0.08 },
            .{ .clip = "swd_clash_03", .rate = 1.55, .at = 0.18, .hp = 900, .len = 0.34, .out = 0.14, .db = -1 },
            .{ .clip = "bfh1_hit_10", .rate = 1.15, .at = 0.19, .len = 0.24, .out = 0.08, .db = -3 },
        }),
        .xayah_r => ult(-14, 0.26, 0.28, &.{
            .{ .clip = "bat_swish_03", .rate = 0.82, .rate_end = 1.55, .len = 0.56, .out = 0.18, .db = -1 },
            .{ .clip = "kcas_card_shuf", .from = 0.15, .rate = 1.35, .at = 0.14, .hp = 1000, .len = 0.78, .out = 0.30 },
            .{ .clip = "swd_slash_06", .rate = 1.25, .at = 0.24, .hp = 700, .len = 0.76, .out = 0.32, .db = 1 },
            .{ .clip = "wep_clash_04", .rate = 1.35, .at = 0.28, .hp = 1100, .len = 0.52, .out = 0.24, .db = -3 },
        }),

        .zeri_q => skill(-19, 0.10, 0.24, &.{
            .{ .clip = "sf1_shoot_02", .rate = 0.72, .hp = 900, .len = 0.20 },
            .{ .clip = "elc_crackle", .rate = 1.65, .at = 0.02, .hp = 1400, .len = 0.24, .out = 0.08, .db = -2 },
            .{ .clip = "elc_snap", .rate = 1.80, .at = 0.04, .hp = 500, .len = 0.22, .out = 0.08, .db = -3 },
        }),
        .zeri_w => skill(-17, 0.18, 0.32, &.{
            .{ .clip = "elc_tp", .rate = 1.25, .len = 0.26, .out = 0.06, .db = -2 },
            .{ .clip = "shd_09", .rate = 1.45, .rate_end = 0.95, .at = 0.10, .hp = 400, .len = 0.52, .out = 0.22, .db = 1 },
            .{ .clip = "elc_snap", .rate = 1.35, .at = 0.11, .hp = 900, .len = 0.36, .out = 0.16, .db = -2 },
        }),
        .zeri_e => skill(-20, 0.14, 0.22, &.{
            .{ .clip = "elc_turbo", .rate = 1.15, .rate_end = 1.85, .hp = 500, .len = 0.44, .out = 0.18 },
            .{ .clip = "elc_ground", .rate = 1.25, .at = 0.04, .hp = 1000, .len = 0.22, .out = 0.08, .db = -3 },
            .{ .clip = "sf1_shoot_01", .rate = 1.10, .at = 0.08, .len = 0.22, .out = 0.08, .db = -4 },
        }),
        .zeri_r => ult(-12, 0.28, 0.40, &.{
            .{ .clip = "elc_boom", .rate = 0.95, .len = 0.85, .out = 0.38, .db = 1 },
            .{ .clip = "spl_elec_02", .rate = 1.10, .at = 0.02, .len = 0.65, .out = 0.28, .db = -3 },
            .{ .clip = "sf2_02a", .rate = 1.05, .rate_end = 1.75, .at = 0.03, .hp = 600, .len = 1.00, .out = 0.42 },
            .{ .clip = "spl_elec_01", .rate = 1.20, .at = 0.05, .hp = 800, .len = 0.95, .out = 0.44, .db = -2 },
        }),

        .akali_q => skill(-19, 0.14, 0.22, &.{
            .{ .clip = "krpg_draw_01", .rate = 1.50, .hp = 900, .len = 0.24, .out = 0.08 },
            .{ .clip = "rpg_blade_02", .rate = 1.38, .at = 0.03, .hp = 1100, .len = 0.22, .out = 0.08, .db = -1 },
            .{ .clip = "swd_slash_03", .rate = 1.55, .at = 0.06, .hp = 1200, .len = 0.30, .out = 0.12, .db = -3 },
        }),
        .akali_w => skill(-19, 0.22, 0.14, &.{
            .{ .clip = "p1_pot_01", .rate = 1.45, .lp = 2800, .len = 0.22, .out = 0.08, .db = -1 },
            .{ .clip = "stm_02", .rate = 0.82, .rate_end = 0.58, .at = 0.03, .hp = 400, .lp = 4200, .len = 0.62, .out = 0.32 },
            .{ .clip = "sfx100v2_air_01", .rate = 0.90, .at = 0.08, .hp = 500, .lp = 2600, .len = 0.54, .out = 0.28, .db = -5 },
        }),
        .akali_e => skill(-19, 0.14, 0.20, &.{
            .{ .clip = "rp2_swing_01", .rate = 1.05, .rate_end = 1.55, .len = 0.22, .out = 0.06, .db = -2 },
            .{ .clip = "rpg_blade_01", .rate = 1.42, .at = 0.05, .hp = 900, .len = 0.22, .out = 0.08 },
            .{ .clip = "wep_clash_03", .rate = 1.50, .at = 0.11, .hp = 1200, .len = 0.28, .out = 0.12, .db = -3 },
        }),
        .akali_r => ult(-13, 0.26, 0.34, &.{
            .{ .clip = "rp2_unsheathe_01", .rate = 1.05, .hp = 600, .len = 0.45, .out = 0.14 },
            .{ .clip = "swh_05", .rate = 0.50, .rate_end = 0.85, .at = 0.02, .len = 0.24, .out = 0.08, .db = -2 },
            .{ .clip = "swd_slash_04", .rate = 0.92, .at = 0.08, .hp = 500, .len = 0.85, .out = 0.38, .db = 1 },
            .{ .clip = "wep_scrape_01", .from = 0.20, .rate = 1.35, .at = 0.12, .hp = 1200, .len = 0.82, .out = 0.40, .db = -4 },
        }),

        .akshan_q => skill(-19, 0.14, 0.20, &.{
            .{ .clip = "bat_swish_02", .rate = 0.88, .rate_end = 1.48, .len = 0.36, .out = 0.12 },
            .{ .clip = "wep_clash_04", .rate = 1.55, .at = 0.03, .hp = 1100, .len = 0.34, .out = 0.14, .db = -3 },
            .{ .clip = "sfx100v2_air_03", .rate = 0.92, .rev = true, .at = 0.12, .in = 0.08, .hp = 800, .len = 0.26, .out = 0.08, .db = -5 },
        }),
        .akshan_w => skill(-21, 0.18, 0.10, &.{
            .{ .clip = "krpg_cloth", .rate = 1.05, .lp = 2800, .len = 0.42, .out = 0.18, .db = -1 },
            .{ .clip = "rp2_magic", .rate = 1.32, .at = 0.05, .hp = 800, .lp = 4600, .len = 0.46, .out = 0.24, .db = -4 },
            .{ .clip = "chm_01", .rate = 1.55, .at = 0.09, .hp = 900, .len = 0.40, .out = 0.20, .db = -6 },
        }),
        .akshan_e => skill(-18, 0.16, 0.26, &.{
            .{ .clip = "mw_spring_01", .rate = 1.38, .hp = 600, .len = 0.28, .out = 0.08, .db = -1 },
            .{ .clip = "chn_02", .rate = 1.42, .rate_end = 1.85, .at = 0.04, .hp = 600, .len = 0.48, .out = 0.18 },
            .{ .clip = "mw_metal_hit_01", .rate = 1.22, .at = 0.07, .len = 0.22, .out = 0.08, .db = -2 },
            .{ .clip = "bg_shot_02", .rate = 1.35, .at = 0.18, .hp = 450, .len = 0.28, .out = 0.10, .db = -3 },
        }),
        .akshan_r => ult(-13, 0.28, 0.36, &.{
            .{ .clip = "sf2_04a", .rate = 0.95, .rate_end = 1.65, .hp = 800, .len = 0.40, .out = 0.10, .db = -3 },
            .{ .clip = "gun2_mosin", .rate = 1.15, .at = 0.14, .lp = 5800, .len = 0.78, .out = 0.34, .db = 1 },
            .{ .clip = "gun_pistol", .rate = 1.05, .at = 0.30, .len = 0.72, .out = 0.32 },
            .{ .clip = "bg_shot_01", .rate = 0.92, .at = 0.46, .len = 0.48, .out = 0.22, .db = -1 },
        }),

        .diana_q => skill(-19, 0.20, 0.18, &.{
            .{ .clip = "swd_slash_01", .rate = 1.08, .rate_end = 1.38, .hp = 500, .len = 0.44, .out = 0.18 },
            .{ .clip = "chm_02", .rate = 1.35, .at = 0.04, .hp = 600, .len = 0.48, .out = 0.24, .db = -2 },
            .{ .clip = "shd_07", .rate = 1.20, .at = 0.06, .hp = 700, .len = 0.42, .out = 0.20, .db = -5 },
        }),
        .diana_w => skill(-19, 0.22, 0.16, &.{
            .{ .clip = "shd_01", .rate = 1.15, .len = 0.48, .out = 0.22, .db = -1 },
            .{ .clip = "p1_glass_03", .rate = 1.18, .at = 0.04, .hp = 800, .len = 0.34, .out = 0.14, .db = -2 },
            .{ .clip = "chm_04", .rate = 1.42, .at = 0.08, .hp = 700, .len = 0.50, .out = 0.26, .db = -4 },
        }),
        .diana_e => skill(-18, 0.18, 0.24, &.{
            .{ .clip = "elc_tp", .rate = 1.45, .hp = 500, .len = 0.30, .out = 0.10 },
            .{ .clip = "swd_slash_05", .rate = 1.40, .at = 0.04, .hp = 800, .len = 0.32, .out = 0.12, .db = -1 },
            .{ .clip = "p1_bell_01", .rate = 1.38, .at = 0.06, .hp = 1000, .len = 0.38, .out = 0.20, .db = -5 },
        }),
        .diana_r => ult(-12, 0.32, 0.32, &.{
            .{ .clip = "shd_05", .rate = 1.25, .rev = true, .in = 0.22, .len = 0.52, .out = 0.06, .db = -1 },
            .{ .clip = "shd_02", .rate = 0.78, .at = 0.24, .lp = 1200, .len = 0.88, .out = 0.40, .db = -2 },
            .{ .clip = "p1_gong_01", .rate = 0.72, .at = 0.26, .len = 1.05, .out = 0.48, .db = 1 },
            .{ .clip = "bfh1_glass_breaking_06", .rate = 0.85, .at = 0.28, .hp = 800, .len = 0.72, .out = 0.34, .db = -2 },
        }),

        .ekko_q => skill(-19, 0.18, 0.20, &.{
            .{ .clip = "mw_spring_01", .rate = 1.25, .rate_end = 0.85, .len = 0.44, .out = 0.16 },
            .{ .clip = "sf2_01a", .rate = 1.15, .at = 0.03, .hp = 700, .len = 0.46, .out = 0.18, .db = -2 },
            .{ .clip = "p1_glass_01", .rate = 1.32, .at = 0.08, .hp = 1000, .len = 0.28, .out = 0.10, .db = -5 },
        }),
        .ekko_w => skill(-19, 0.24, 0.16, &.{
            .{ .clip = "shd_08", .rate = 0.92, .rate_end = 0.65, .len = 0.56, .out = 0.24 },
            .{ .clip = "p1_spring_03", .rate = 0.90, .at = 0.04, .hp = 700, .len = 0.42, .out = 0.18, .db = -3 },
            .{ .clip = "shd_04", .rate = 1.15, .at = 0.06, .lp = 1600, .len = 0.58, .out = 0.28, .db = -4 },
        }),
        .ekko_e => skill(-19, 0.14, 0.22, &.{
            .{ .clip = "sf2_20a", .rate = 0.95, .len = 0.22 },
            .{ .clip = "elc_tp", .rate = 1.35, .rate_end = 1.85, .at = 0.04, .len = 0.28, .out = 0.10, .db = -1 },
            .{ .clip = "mw_metal_hit_03", .rate = 1.32, .at = 0.09, .len = 0.24, .out = 0.08, .db = -3 },
        }),
        .ekko_r => ult(-12, 0.30, 0.34, &.{
            .{ .clip = "sf2_16a", .from = 0.15, .rate = 1.45, .rate_end = 1.95, .rev = true, .in = 0.18, .len = 0.50, .out = 0.05 },
            .{ .clip = "p1_spring_03", .rate = 1.15, .rev = true, .at = 0.04, .in = 0.10, .len = 0.40, .out = 0.06, .db = -2 },
            .{ .clip = "sf1_tp_02", .rate = 1.12, .at = 0.24, .hp = 450, .len = 0.96, .out = 0.46, .db = -2 },
            .{ .clip = "sf1_exp_02", .rate = 0.92, .at = 0.26, .len = 0.90, .out = 0.42, .db = 1 },
        }),

        .evelynn_q => skill(-19, 0.18, 0.22, &.{
            .{ .clip = "rp2_shade_01", .rate = 1.38, .hp = 450, .len = 0.34, .out = 0.12 },
            .{ .clip = "krpg_slice_02", .rate = 1.32, .at = 0.03, .hp = 800, .len = 0.30, .out = 0.10, .db = -2 },
            .{ .clip = "bfh1_rock_breaking_03", .rate = 1.45, .at = 0.06, .lp = 4200, .len = 0.26, .out = 0.10, .db = -5 },
        }),
        .evelynn_w => skill(-19, 0.24, 0.12, &.{
            .{ .clip = "chm_03", .rate = 0.88, .rate_end = 1.08, .hp = 500, .len = 0.60, .out = 0.28 },
            .{ .clip = "ghs_breath", .from = 0.10, .rate = 1.15, .at = 0.04, .hp = 500, .lp = 3200, .len = 0.58, .in = 0.08, .out = 0.28, .db = -3 },
            .{ .clip = "rp2_magic", .rate = 0.78, .at = 0.08, .lp = 2400, .len = 0.54, .out = 0.26, .db = -4 },
        }),
        .evelynn_e => skill(-18, 0.16, 0.30, &.{
            .{ .clip = "swh_06", .rate = 0.58, .len = 0.20 },
            .{ .clip = "swd_slash_02", .rate = 1.28, .at = 0.03, .hp = 600, .len = 0.36, .out = 0.12 },
            .{ .clip = "rp2_shade_02", .rate = 1.12, .at = 0.05, .lp = 2600, .len = 0.40, .out = 0.18, .db = -3 },
        }),
        .evelynn_r => ult(-12, 0.30, 0.36, &.{
            .{ .clip = "cr1_scream_01", .rate = 0.76, .lp = 3600, .len = 0.78, .out = 0.32, .db = -3 },
            .{ .clip = "rp2_shade_03", .rate = 0.68, .at = 0.02, .lp = 2200, .len = 1.10, .out = 0.48 },
            .{ .clip = "swd_slash_06", .rate = 0.72, .at = 0.04, .len = 0.98, .out = 0.42, .db = 1 },
            .{ .clip = "ghs_breath", .rate = 1.35, .rev = true, .at = 0.24, .in = 0.16, .hp = 500, .len = 0.62, .out = 0.24, .db = -4 },
        }),

        .fizz_q => skill(-19, 0.16, 0.20, &.{
            .{ .clip = "ws_splash_05", .rate = 1.35, .hp = 500, .len = 0.34, .out = 0.12 },
            .{ .clip = "rpg_blade_03", .rate = 1.25, .at = 0.02, .hp = 700, .len = 0.28, .out = 0.10, .db = -1 },
            .{ .clip = "ws_bubble_02", .rate = 1.22, .at = 0.06, .len = 0.26, .out = 0.10, .db = -4 },
        }),
        .fizz_w => skill(-20, 0.18, 0.18, &.{
            .{ .clip = "ws_bubble_03", .rate = 1.15, .hp = 600, .len = 0.42, .out = 0.16, .db = -1 },
            .{ .clip = "wep_unsheathe_01", .from = 0.10, .rate = 1.48, .at = 0.02, .hp = 900, .len = 0.36, .out = 0.14 },
            .{ .clip = "ws_water_01", .rate = 1.35, .at = 0.06, .hp = 700, .len = 0.38, .out = 0.18, .db = -5 },
        }),
        .fizz_e => skill(-18, 0.20, 0.22, &.{
            .{ .clip = "p1_plop_02", .rate = 1.15, .rate_end = 1.65, .len = 0.26, .out = 0.06, .db = -1 },
            .{ .clip = "ws_splash_02", .rate = 0.95, .at = 0.14, .len = 0.52, .out = 0.22, .db = 1 },
            .{ .clip = "ws_bubble_01", .rate = 1.10, .at = 0.18, .len = 0.44, .out = 0.20, .db = -3 },
        }),
        .fizz_r => ult(-12, 0.30, 0.38, &.{
            .{ .clip = "hrn_02", .rate = 0.85, .lp = 1500, .len = 0.72, .in = 0.04, .out = 0.28, .db = -4 },
            .{ .clip = "ws_splash_01", .rate = 0.78, .at = 0.16, .len = 1.05, .out = 0.44 },
            .{ .clip = "cr1_roar_02", .rate = 0.62, .at = 0.20, .lp = 2000, .len = 0.98, .out = 0.40, .db = -1 },
            .{ .clip = "rp2_bite_02", .rate = 0.65, .at = 0.22, .len = 0.72, .out = 0.24, .db = 2 },
        }),

        .katarina_q => skill(-19, 0.16, 0.22, &.{
            .{ .clip = "rpg_blade_01", .rate = 1.35, .hp = 800, .len = 0.22, .out = 0.06 },
            .{ .clip = "wep_clash_03", .rate = 1.38, .at = 0.10, .hp = 1000, .len = 0.26, .out = 0.10, .db = -1 },
            .{ .clip = "swd_clash_02", .rate = 1.62, .at = 0.21, .hp = 1200, .len = 0.32, .out = 0.14, .db = -2 },
        }),
        .katarina_w => skill(-20, 0.14, 0.16, &.{
            .{ .clip = "rp2_unsheathe_02", .rate = 1.15, .rate_end = 1.78, .hp = 900, .len = 0.38, .out = 0.14 },
            .{ .clip = "rp2_swing_03", .rate = 0.62, .rate_end = 0.82, .at = 0.02, .len = 0.20, .db = -3 },
            .{ .clip = "p1_metal_02", .rate = 1.45, .at = 0.14, .hp = 1400, .len = 0.20, .out = 0.08, .db = -5 },
        }),
        .katarina_e => skill(-18, 0.12, 0.28, &.{
            .{ .clip = "shd_07", .rate = 1.85, .hp = 600, .len = 0.22, .out = 0.08, .db = -1 },
            .{ .clip = "swd_slash_03", .rate = 1.42, .at = 0.03, .hp = 800, .len = 0.28, .out = 0.10, .db = 1 },
            .{ .clip = "krpg_slice_01", .rate = 1.65, .at = 0.05, .len = 0.24, .out = 0.08, .db = -3 },
        }),
        .katarina_r => ult(-13, 0.26, 0.34, &.{
            .{ .clip = "swd_clash_01", .rate = 1.35, .hp = 800, .len = 0.72, .out = 0.26 },
            .{ .clip = "loop_saw", .rate = 1.65, .rate_end = 1.88, .at = 0.04, .hp = 1200, .len = 1.05, .in = 0.05, .out = 0.40, .db = -3 },
            .{ .clip = "swd_clash_05", .rate = 1.48, .at = 0.18, .hp = 900, .len = 0.75, .out = 0.30 },
            .{ .clip = "wep_clash_02", .from = 0.20, .rate = 1.55, .at = 0.32, .hp = 1000, .len = 0.80, .out = 0.36, .db = -1 },
        }),

        .khazix_q => skill(-17, 0.12, 0.34, &.{
            .{ .clip = "cr2_atk_02", .rate = 1.18, .hp = 500, .len = 0.34, .out = 0.10, .db = 1 },
            .{ .clip = "cr2_bug_01", .rate = 1.15, .at = 0.02, .hp = 700, .len = 0.28, .out = 0.10, .db = -2 },
            .{ .clip = "krpg_chop", .rate = 0.92, .at = 0.04, .len = 0.24, .out = 0.08, .db = -1 },
        }),
        .khazix_w => skill(-19, 0.16, 0.24, &.{
            .{ .clip = "cr1_alien_03", .rate = 1.25, .len = 0.34, .out = 0.12 },
            .{ .clip = "cr1_spit_01", .rate = 0.88, .at = 0.05, .lp = 3800, .len = 0.38, .out = 0.14, .db = -2 },
            .{ .clip = "ws_slime_02", .rate = 1.05, .at = 0.09, .len = 0.34, .out = 0.14, .db = -4 },
        }),
        .khazix_e => skill(-18, 0.14, 0.28, &.{
            .{ .clip = "cr2_bug_02", .rate = 0.85, .rate_end = 1.35, .len = 0.32, .out = 0.10 },
            .{ .clip = "rp2_swing_02", .rate = 0.62, .at = 0.04, .len = 0.22, .out = 0.08, .db = -3 },
            .{ .clip = "cr2_stomp", .rate = 1.15, .at = 0.16, .len = 0.32, .out = 0.12 },
        }),
        .khazix_r => ult(-14, 0.28, 0.26, &.{
            .{ .clip = "cr1_alien_01", .rate = 0.82, .rate_end = 1.25, .len = 0.78, .out = 0.34 },
            .{ .clip = "cr2_alien_04", .rate = 0.90, .rev = true, .at = 0.06, .in = 0.16, .len = 0.72, .out = 0.28, .db = -2 },
            .{ .clip = "ghs_breath", .from = 0.25, .rate = 1.20, .at = 0.08, .hp = 600, .len = 0.85, .out = 0.40, .db = -5 },
            .{ .clip = "cr1_alien_02", .rate = 0.78, .at = 0.12, .lp = 2400, .len = 0.88, .out = 0.40, .db = -3 },
        }),

        .leblanc_q => skill(-19, 0.20, 0.18, &.{
            .{ .clip = "chm_02", .rate = 1.35, .hp = 500, .len = 0.38, .out = 0.14 },
            .{ .clip = "rpg_gem_02", .rate = 0.95, .at = 0.06, .hp = 900, .len = 0.20, .out = 0.08, .db = -1 },
            .{ .clip = "p1_glass_02", .rate = 1.25, .at = 0.08, .hp = 1000, .len = 0.28, .out = 0.12, .db = -4 },
        }),
        .leblanc_w => skill(-18, 0.20, 0.24, &.{
            .{ .clip = "spl_tp", .rate = 1.45, .rate_end = 1.95, .hp = 350, .len = 0.42, .out = 0.16 },
            .{ .clip = "chm_01", .rate = 1.40, .at = 0.04, .lp = 3500, .len = 0.44, .out = 0.20, .db = -3 },
            .{ .clip = "bfh1_glass_falling_03", .rate = 1.22, .at = 0.05, .hp = 1100, .len = 0.38, .out = 0.16, .db = -2 },
        }),
        .leblanc_e => skill(-19, 0.22, 0.18, &.{
            .{ .clip = "rpg_chain_01", .rate = 1.25, .hp = 1000, .len = 0.38, .out = 0.14 },
            .{ .clip = "spl_tp", .rate = 1.32, .at = 0.03, .hp = 800, .len = 0.48, .out = 0.22, .db = -2 },
            .{ .clip = "p1_glass_04", .rate = 1.45, .at = 0.08, .hp = 900, .len = 0.42, .out = 0.20, .db = -5 },
        }),
        .leblanc_r => ult(-14, 0.32, 0.24, &.{
            .{ .clip = "rp2_magic", .rate = 1.05, .len = 0.78, .out = 0.32 },
            .{ .clip = "bfh1_glass_brk_04", .rate = 0.92, .at = 0.05, .hp = 800, .len = 0.72, .out = 0.32, .db = -2 },
            .{ .clip = "rp2_spell", .rate = 1.28, .at = 0.11, .hp = 500, .len = 0.85, .out = 0.38, .db = -1 },
            .{ .clip = "p1_bell_01", .rate = 0.92, .at = 0.16, .hp = 700, .len = 0.82, .out = 0.40, .db = -4 },
        }),

        .naafiri_q => skill(-18, 0.14, 0.30, &.{
            .{ .clip = "swd_slash_04", .rate = 1.32, .hp = 600, .len = 0.38, .out = 0.14 },
            .{ .clip = "rp2_bite_01", .rate = 1.18, .at = 0.04, .len = 0.30, .out = 0.10, .db = -1 },
            .{ .clip = "cr1_bark", .rate = 1.28, .at = 0.06, .lp = 2800, .len = 0.28, .out = 0.10, .db = -4 },
        }),
        .naafiri_w => skill(-18, 0.18, 0.26, &.{
            .{ .clip = "rp2_wolf", .rate = 0.92, .len = 0.42, .out = 0.14 },
            .{ .clip = "rpg_spell_fire_05", .rate = 1.25, .at = 0.04, .lp = 3400, .len = 0.50, .out = 0.22, .db = -3 },
            .{ .clip = "rp2_chainmail", .rate = 1.35, .at = 0.08, .hp = 900, .len = 0.38, .out = 0.16, .db = -4 },
        }),
        .naafiri_e => skill(-17, 0.16, 0.34, &.{
            .{ .clip = "cr2_atk_01", .rate = 0.85, .len = 0.22, .out = 0.06, .db = -1 },
            .{ .clip = "swd_slash_05", .rate = 1.12, .at = 0.04, .hp = 600, .len = 0.34, .out = 0.12 },
            .{ .clip = "cr1_bark", .rate = 0.95, .at = 0.12, .len = 0.34, .out = 0.12, .db = -4 },
            .{ .clip = "swd_clash_04", .rate = 1.28, .at = 0.16, .hp = 700, .len = 0.42, .out = 0.18, .db = 1 },
        }),
        .naafiri_r => ult(-12, 0.28, 0.40, &.{
            .{ .clip = "cr1_howl", .rate = 0.82, .rate_end = 1.05, .len = 0.84, .out = 0.34, .db = 1 },
            .{ .clip = "cr2_roar_05", .rate = 0.85, .at = 0.14, .lp = 2400, .len = 0.98, .out = 0.42 },
            .{ .clip = "wep_clash_01", .rate = 0.95, .at = 0.22, .hp = 700, .len = 0.78, .out = 0.34, .db = -2 },
            .{ .clip = "p1_slam_04", .rate = 0.62, .at = 0.24, .len = 0.46, .out = 0.18, .db = -1 },
        }),

        .pyke_q => skill(-18, 0.18, 0.30, &.{
            .{ .clip = "chn_03", .rate = 1.15, .rate_end = 0.80, .hp = 500, .len = 0.44, .out = 0.16 },
            .{ .clip = "krpg_slice_01", .rate = 0.82, .at = 0.03, .lp = 3600, .len = 0.36, .out = 0.12, .db = 1 },
            .{ .clip = "ws_splash_04", .rate = 0.90, .at = 0.06, .lp = 2800, .len = 0.44, .out = 0.18, .db = -4 },
        }),
        .pyke_w => skill(-19, 0.24, 0.18, &.{
            .{ .clip = "ws_splash_03", .rate = 0.72, .lp = 1800, .len = 0.56, .out = 0.24 },
            .{ .clip = "loop_water_boiling", .rate = 0.65, .at = 0.06, .lp = 1200, .len = 0.58, .in = 0.08, .out = 0.28, .db = -3 },
            .{ .clip = "hrn_01", .rate = 0.52, .at = 0.08, .lp = 950, .len = 0.58, .in = 0.10, .out = 0.28, .db = -5 },
        }),
        .pyke_e => skill(-18, 0.20, 0.26, &.{
            .{ .clip = "ws_water_01", .rate = 0.85, .rate_end = 1.25, .lp = 2800, .len = 0.50, .out = 0.20 },
            .{ .clip = "rp2_shade_01", .rate = 0.82, .at = 0.05, .lp = 2200, .len = 0.48, .out = 0.20, .db = -2 },
            .{ .clip = "md_01", .rate = 0.85, .at = 0.12, .lp = 2600, .len = 0.38, .out = 0.16, .db = -3 },
        }),
        .pyke_r => ult(-12, 0.34, 0.36, &.{
            .{ .clip = "p1_gong_02", .rate = 0.48, .lp = 2400, .len = 1.20, .out = 0.55, .db = 1 },
            .{ .clip = "ws_splash_01", .rate = 0.68, .at = 0.02, .lp = 3200, .len = 0.95, .out = 0.42, .db = -2 },
            .{ .clip = "kjng_steel_01", .rate = 0.72, .at = 0.04, .hp = 300, .len = 0.98, .out = 0.44 },
            .{ .clip = "rpg_item_coins_02", .rate = 1.08, .at = 0.18, .hp = 1200, .len = 0.56, .out = 0.24, .db = -5 },
        }),

        .qiyana_q => skill(-18, 0.18, 0.24, &.{
            .{ .clip = "swd_slash_01", .rate = 1.28, .hp = 600, .len = 0.38, .out = 0.14 },
            .{ .clip = "bfh1_rock_hit_01", .rate = 0.52, .at = 0.03, .len = 0.20, .db = -3 },
            .{ .clip = "ice_spell", .rate = 1.35, .at = 0.04, .hp = 800, .len = 0.44, .out = 0.20, .db = -2 },
        }),
        .qiyana_w => skill(-19, 0.18, 0.18, &.{
            .{ .clip = "rpg_stones_02", .rate = 1.35, .rev = true, .in = 0.12, .len = 0.36, .out = 0.08, .db = -2 },
            .{ .clip = "rp2_metal_ring", .rate = 1.18, .at = 0.08, .hp = 800, .len = 0.38, .out = 0.16 },
            .{ .clip = "rpg_gem_01", .rate = 1.22, .at = 0.10, .len = 0.22, .out = 0.08, .db = -3 },
        }),
        .qiyana_e => skill(-19, 0.14, 0.22, &.{
            .{ .clip = "bat_swish_04", .rate = 1.42, .rate_end = 1.85, .len = 0.26, .out = 0.08, .db = -1 },
            .{ .clip = "sfx100v2_footstep_wood_02", .rate = 1.15, .at = 0.02, .len = 0.20, .out = 0.06, .db = -5 },
            .{ .clip = "wep_clash_01", .rate = 1.48, .at = 0.04, .hp = 700, .len = 0.34, .out = 0.14 },
        }),
        .qiyana_r => ult(-12, 0.32, 0.40, &.{
            .{ .clip = "sfx100v2_air_01", .rate = 0.92, .rate_end = 1.45, .hp = 400, .len = 0.56, .out = 0.18, .db = -2 },
            .{ .clip = "bfh1_rock_breaking_01", .rate = 0.72, .at = 0.14, .len = 0.98, .out = 0.42, .db = 1 },
            .{ .clip = "bg_bang_03", .rate = 0.65, .at = 0.14, .lp = 1800, .len = 0.88, .out = 0.40 },
            .{ .clip = "ice_coldsnap", .from = 0.15, .rate = 0.95, .at = 0.18, .hp = 700, .len = 0.96, .out = 0.44, .db = -1 },
        }),

        else => null,
    };
}
