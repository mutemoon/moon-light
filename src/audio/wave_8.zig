const cues = @import("cues.zig");
const hc = @import("hero_cues.zig");
const Cue = cues.Cue;
const Sound = cues.Sound;
const skill = hc.skill;
const ult = hc.ult;

pub fn def(c: Cue) ?Sound {
    return switch (c) {
        .drmundo_q => skill(-18, 0.12, 0.28, &.{
            .{ .clip = "krpg_chop", .rate = 0.92, .len = 0.24 },
            .{ .clip = "swh_04", .rate = 0.85, .len = 0.16, .db = -6 },
            .{ .clip = "loop_saw", .rate = 1.45, .rate_end = 1.05, .at = 0.02, .from = 0.08, .len = 0.34, .hp = 600, .out = 0.14, .db = -4 },
            .{ .clip = "ws_slime_01", .rate = 1.15, .at = 0.05, .len = 0.36, .hp = 300, .out = 0.12, .db = -3 },
        }),
        .drmundo_w => skill(-19, 0.15, 0.26, &.{
            .{ .clip = "elc_crackle", .rate = 1.05, .len = 0.46, .hp = 500, .out = 0.16, .db = -1 },
            .{ .clip = "elc_ground", .rate = 0.88, .len = 0.28, .db = -2 },
            .{ .clip = "elc_snap", .rate = 1.18, .rate_end = 0.82, .at = 0.03, .len = 0.44, .lp = 3200, .out = 0.18, .db = -3 },
            .{ .clip = "ws_bubble_01", .rate = 1.25, .at = 0.14, .len = 0.34, .lp = 1800, .out = 0.14, .db = -6 },
        }),
        .drmundo_e => skill(-17, 0.10, 0.34, &.{
            .{ .clip = "bfh1_hit_06", .rate = 0.72, .len = 0.38, .lp = 2400, .out = 0.12, .db = 1 },
            .{ .clip = "mw_wood_brk_01", .rate = 0.85, .at = 0.02, .len = 0.32, .hp = 350, .out = 0.10, .db = -3 },
            .{ .clip = "ws_slime_02", .rate = 0.90, .at = 0.04, .len = 0.30, .lp = 2800, .out = 0.12, .db = -5 },
        }),
        .drmundo_r => ult(-13, 0.26, 0.36, &.{
            .{ .clip = "stm_02", .rate = 1.35, .rate_end = 0.90, .len = 0.52, .hp = 800, .out = 0.20, .db = -4 },
            .{ .clip = "cr2_stomp", .rate = 0.62, .at = 0.04, .len = 0.62, .lp = 900, .out = 0.20, .db = -2 },
            .{ .clip = "rp2_ogre_01", .rate = 0.56, .at = 0.06, .len = 0.70, .lp = 2200, .out = 0.22, .db = 1 },
            .{ .clip = "loop_water_boiling", .rate = 0.85, .rate_end = 1.15, .at = 0.10, .len = 0.95, .hp = 240, .lp = 2600, .in = 0.08, .out = 0.35, .db = -4 },
        }),

        .garen_q => skill(-17, 0.16, 0.30, &.{
            .{ .clip = "rp2_unsheathe_02", .rate = 1.15, .len = 0.28, .hp = 600, .out = 0.08, .db = -3 },
            .{ .clip = "swd_slash_01", .rate = 0.88, .at = 0.04, .len = 0.38, .out = 0.14 },
            .{ .clip = "mw_metal_slam", .rate = 0.92, .at = 0.06, .len = 0.40, .lp = 3600, .out = 0.14, .db = 1 },
            .{ .clip = "rp2_metal_ring", .rate = 0.85, .at = 0.08, .len = 0.38, .hp = 500, .out = 0.16, .db = -5 },
        }),
        .garen_w => skill(-19, 0.20, 0.20, &.{
            .{ .clip = "rp2_chainmail", .rate = 0.95, .len = 0.34, .hp = 400, .out = 0.12 },
            .{ .clip = "shd_02", .rate = 1.35, .at = 0.03, .len = 0.46, .out = 0.18, .db = -3 },
            .{ .clip = "p1_bell_01", .rate = 0.78, .at = 0.05, .len = 0.48, .hp = 350, .lp = 3800, .out = 0.22, .db = -2 },
        }),
        .garen_e => skill(-18, 0.14, 0.28, &.{
            .{ .clip = "swd_slash_04", .rate = 1.15, .len = 0.26, .hp = 400, .out = 0.08 },
            .{ .clip = "bat_swish_03", .rate = 0.92, .rate_end = 1.25, .len = 0.56, .lp = 2400, .out = 0.18, .db = -4 },
            .{ .clip = "swd_slash_06", .rate = 1.28, .at = 0.14, .len = 0.28, .hp = 450, .out = 0.08, .db = -1 },
            .{ .clip = "swd_slash_02", .rate = 1.40, .at = 0.28, .len = 0.30, .hp = 500, .out = 0.12 },
        }),
        .garen_r => ult(-12, 0.32, 0.40, &.{
            .{ .clip = "wep_unsheathe_01", .rate = 0.85, .rate_end = 0.55, .len = 0.45, .hp = 500, .out = 0.10, .db = -4 },
            .{ .clip = "mw_metal_slam", .rate = 0.55, .at = 0.14, .len = 0.88, .out = 0.28, .db = 2 },
            .{ .clip = "p1_explosion", .rate = 0.58, .at = 0.16, .len = 0.82, .lp = 1800, .out = 0.30 },
            .{ .clip = "p1_gong_01", .rate = 0.65, .at = 0.18, .len = 1.10, .hp = 220, .out = 0.48, .db = -2 },
        }),

        .gragas_q => skill(-19, 0.14, 0.22, &.{
            .{ .clip = "mw_wood_slam_01", .rate = 0.95, .len = 0.32, .lp = 2800, .out = 0.10 },
            .{ .clip = "loop_rolling", .rate = 1.15, .rate_end = 0.85, .at = 0.05, .len = 0.48, .lp = 2000, .out = 0.18, .db = -2 },
            .{ .clip = "ws_splash_05", .rate = 1.10, .at = 0.08, .len = 0.38, .hp = 400, .out = 0.14, .db = -4 },
        }),
        .gragas_w => skill(-20, 0.12, 0.18, &.{
            .{ .clip = "p1_plop_02", .rate = 0.92, .len = 0.28 },
            .{ .clip = "rp2_bubble_01", .rate = 0.88, .at = 0.08, .len = 0.42, .lp = 2400, .out = 0.15, .db = -2 },
            .{ .clip = "p1_plop_02", .rate = 0.72, .at = 0.18, .len = 0.30, .lp = 2200, .out = 0.12, .db = -3 },
            .{ .clip = "p1_wooden_01", .rate = 0.78, .at = 0.22, .len = 0.28, .lp = 1600, .out = 0.12, .db = -5 },
        }),
        .gragas_e => skill(-17, 0.14, 0.34, &.{
            .{ .clip = "bat_swish_03", .rate = 0.72, .len = 0.26, .lp = 1500, .out = 0.08, .db = -3 },
            .{ .clip = "cr2_stomp", .rate = 0.78, .at = 0.05, .len = 0.40, .lp = 1200, .out = 0.14, .db = 1 },
            .{ .clip = "p1_slam_04", .rate = 0.76, .at = 0.06, .len = 0.34 },
            .{ .clip = "ws_splash_02", .rate = 1.25, .at = 0.10, .len = 0.32, .hp = 500, .out = 0.14, .db = -6 },
        }),
        .gragas_r => ult(-12, 0.28, 0.38, &.{
            .{ .clip = "mw_wood_brk_01", .rate = 0.70, .len = 0.60, .out = 0.18 },
            .{ .clip = "bg_cannon_02", .rate = 0.74, .at = 0.03, .len = 0.98, .lp = 2400, .out = 0.42, .db = 1 },
            .{ .clip = "ws_splash_01", .rate = 0.88, .at = 0.06, .len = 1.05, .hp = 350, .out = 0.42, .db = -2 },
            .{ .clip = "ws_bubble_03", .rate = 0.75, .at = 0.14, .len = 0.66, .hp = 400, .out = 0.25, .db = -6 },
        }),

        .gwen_q => skill(-18, 0.16, 0.20, &.{
            .{ .clip = "wep_clash_03", .rate = 1.75, .len = 0.16, .hp = 900, .out = 0.05, .db = -2 },
            .{ .clip = "wep_clash_04", .rate = 1.82, .at = 0.10, .len = 0.16, .hp = 950, .out = 0.05, .db = -2 },
            .{ .clip = "wep_clash_03", .rate = 1.92, .at = 0.20, .len = 0.16, .hp = 1000, .out = 0.05, .db = -1 },
            .{ .clip = "wep_clash_01", .rate = 1.28, .at = 0.31, .len = 0.34, .hp = 600, .out = 0.14, .db = 1 },
        }),
        .gwen_w => skill(-19, 0.24, 0.12, &.{
            .{ .clip = "krpg_cloth", .rate = 1.20, .len = 0.34, .hp = 400, .out = 0.14, .db = -4 },
            .{ .clip = "sfx100v2_air_02", .rate = 1.25, .at = 0.02, .len = 0.44, .hp = 900, .lp = 4500, .in = 0.06, .out = 0.20, .db = -7 },
            .{ .clip = "p1_bell_03", .rate = 1.38, .at = 0.03, .len = 0.56, .hp = 600, .out = 0.26, .db = -1 },
            .{ .clip = "chm_04", .rate = 1.32, .at = 0.06, .len = 0.58, .hp = 500, .out = 0.28, .db = -4 },
        }),
        .gwen_e => skill(-20, 0.14, 0.16, &.{
            .{ .clip = "swh_01", .rate = 1.55, .rate_end = 1.95, .len = 0.20, .hp = 700, .db = -3 },
            .{ .clip = "wep_clash_04", .rate = 1.62, .at = 0.04, .len = 0.28, .hp = 800, .out = 0.10 },
            .{ .clip = "rpg_gem_03", .rate = 1.48, .at = 0.06, .len = 0.26, .hp = 700, .out = 0.12, .db = -4 },
        }),
        .gwen_r => ult(-14, 0.28, 0.22, &.{
            .{ .clip = "wep_arrow_01", .rate = 1.55, .len = 0.30, .hp = 900, .out = 0.10, .db = -1 },
            .{ .clip = "spl_tp", .rate = 1.18, .rate_end = 1.45, .at = 0.08, .len = 0.88, .hp = 550, .out = 0.38, .db = -3 },
            .{ .clip = "wep_arrow_02", .rate = 1.72, .at = 0.10, .len = 0.32, .hp = 950, .out = 0.10 },
            .{ .clip = "wep_clash_02", .rate = 1.45, .at = 0.20, .from = 0.12, .len = 0.72, .hp = 700, .out = 0.30 },
        }),

        .illaoi_q => skill(-17, 0.20, 0.34, &.{
            .{ .clip = "swh_07", .rate = 0.50, .len = 0.16, .lp = 1400, .db = -4 },
            .{ .clip = "md_01", .rate = 0.72, .at = 0.04, .len = 0.40, .lp = 2400, .out = 0.15, .db = -3 },
            .{ .clip = "p1_slam_02", .rate = 0.68, .at = 0.05, .len = 0.48, .lp = 2200, .out = 0.16, .db = 1 },
            .{ .clip = "ws_splash_03", .rate = 0.85, .at = 0.06, .len = 0.52, .hp = 300, .lp = 4200, .out = 0.20, .db = -2 },
        }),
        .illaoi_w => skill(-18, 0.16, 0.30, &.{
            .{ .clip = "p1_pot_02", .rate = 0.82, .len = 0.36, .lp = 2600, .out = 0.12 },
            .{ .clip = "md_02", .rate = 0.85, .at = 0.04, .len = 0.30, .db = -2 },
            .{ .clip = "ws_splash_04", .rate = 1.15, .at = 0.06, .len = 0.36, .hp = 400, .out = 0.15, .db = -4 },
        }),
        .illaoi_e => skill(-18, 0.24, 0.22, &.{
            .{ .clip = "ws_slime_03", .rate = 1.10, .rate_end = 1.45, .len = 0.36, .hp = 350, .out = 0.12, .db = -2 },
            .{ .clip = "rp2_shade_02", .rate = 0.88, .rate_end = 0.65, .at = 0.06, .len = 0.54, .hp = 260, .out = 0.22 },
            .{ .clip = "ghs_breath", .rate = 0.95, .at = 0.08, .len = 0.42, .hp = 300, .lp = 3200, .in = 0.10, .out = 0.14, .rev = true, .db = -4 },
            .{ .clip = "md_03", .rate = 0.90, .at = 0.14, .len = 0.30, .db = -4 },
        }),
        .illaoi_r => ult(-12, 0.32, 0.40, &.{
            .{ .clip = "p1_slam_02", .rate = 0.48, .len = 0.88, .lp = 2000, .out = 0.30, .db = 2 },
            .{ .clip = "ws_water_01", .rate = 0.72, .at = 0.04, .len = 1.12, .hp = 220, .lp = 4000, .out = 0.45, .db = -1 },
            .{ .clip = "rp2_giant_01", .rate = 0.58, .at = 0.08, .len = 0.92, .lp = 1800, .out = 0.35, .db = -2 },
            .{ .clip = "ws_splash_01", .rate = 0.75, .at = 0.12, .len = 1.00, .hp = 350, .out = 0.40, .db = -3 },
        }),

        .jarvan_q => skill(-18, 0.15, 0.28, &.{
            .{ .clip = "swh_05", .rate = 1.15, .rate_end = 1.65, .len = 0.20, .hp = 220, .db = -2 },
            .{ .clip = "swd_clash_01", .rate = 1.12, .at = 0.03, .len = 0.38, .hp = 450, .out = 0.14 },
            .{ .clip = "rpg_blade_03", .rate = 0.88, .at = 0.06, .len = 0.34, .out = 0.12, .db = -2 },
        }),
        .jarvan_w => skill(-19, 0.22, 0.16, &.{
            .{ .clip = "shd_04", .rate = 1.25, .len = 0.50, .out = 0.20, .db = -2 },
            .{ .clip = "p1_bell_02", .rate = 0.96, .at = 0.03, .len = 0.44, .hp = 400, .out = 0.18 },
            .{ .clip = "chm_01", .rate = 0.85, .rate_end = 0.68, .at = 0.05, .len = 0.48, .lp = 3200, .out = 0.22, .db = -3 },
        }),
        .jarvan_e => skill(-18, 0.16, 0.26, &.{
            .{ .clip = "bat_swish_04", .rate = 1.30, .len = 0.22, .hp = 500, .out = 0.06, .db = -4 },
            .{ .clip = "mw_metal_hit_03", .rate = 0.92, .at = 0.07, .len = 0.32, .out = 0.12, .db = 1 },
            .{ .clip = "mw_metal_hit_01", .rate = 1.18, .at = 0.08, .len = 0.26, .hp = 700, .out = 0.10, .db = -2 },
            .{ .clip = "bfh1_rock_hit_01", .rate = 0.75, .at = 0.09, .len = 0.16, .db = -3 },
        }),
        .jarvan_r => ult(-12, 0.30, 0.42, &.{
            .{ .clip = "bfh1_rock_breaking_01", .rate = 0.68, .len = 0.96, .out = 0.32, .db = 1 },
            .{ .clip = "p1_explosion", .rate = 0.62, .at = 0.02, .len = 0.78, .lp = 1600, .out = 0.28, .db = 1 },
            .{ .clip = "swd_clash_04", .rate = 0.64, .at = 0.06, .len = 0.86, .hp = 350, .out = 0.34, .db = -3 },
            .{ .clip = "bfh1_rock_falling_01", .rate = 0.75, .at = 0.18, .len = 0.92, .lp = 3200, .out = 0.36, .db = -3 },
        }),

        .jax_q => skill(-18, 0.12, 0.26, &.{
            .{ .clip = "bat_swish_02", .rate = 1.35, .rate_end = 1.75, .len = 0.22, .hp = 400, .out = 0.06, .db = -3 },
            .{ .clip = "mw_wood_slam_01", .rate = 1.15, .at = 0.07, .len = 0.30, .out = 0.10, .db = 1 },
            .{ .clip = "mw_wood_hit_08", .rate = 0.95, .at = 0.08, .len = 0.28, .lp = 2400, .out = 0.10, .db = -2 },
        }),
        .jax_w => skill(-19, 0.14, 0.22, &.{
            .{ .clip = "mw_wood_hit_06", .rate = 1.25, .len = 0.22, .db = -1 },
            .{ .clip = "rpg_spell_fire_01", .rate = 1.48, .at = 0.03, .len = 0.34, .hp = 500, .out = 0.14, .db = -2 },
            .{ .clip = "p1_metal_02", .rate = 1.35, .at = 0.04, .len = 0.26, .hp = 700, .out = 0.10, .db = -4 },
        }),
        .jax_e => skill(-18, 0.16, 0.24, &.{
            .{ .clip = "rp2_swing_01", .rate = 1.35, .len = 0.18, .hp = 350, .db = -2 },
            .{ .clip = "rp2_swing_02", .rate = 1.45, .at = 0.11, .len = 0.16, .hp = 400, .db = -2 },
            .{ .clip = "rp2_swing_03", .rate = 1.55, .at = 0.22, .len = 0.16, .hp = 450, .db = -1 },
            .{ .clip = "mw_wood_hammer_02", .rate = 1.05, .at = 0.32, .len = 0.28, .out = 0.10, .db = 1 },
        }),
        .jax_r => ult(-13, 0.26, 0.34, &.{
            .{ .clip = "bfh1_wood_hit_02", .rate = 0.56, .len = 0.48, .lp = 1600, .out = 0.16, .db = 1 },
            .{ .clip = "p1_metal_07", .rate = 0.72, .at = 0.03, .len = 0.88, .hp = 160, .out = 0.36 },
            .{ .clip = "rpg_spell_fire_06", .rate = 0.95, .at = 0.06, .len = 0.86, .hp = 400, .out = 0.38, .db = -3 },
            .{ .clip = "shd_01", .rate = 0.95, .at = 0.09, .len = 0.94, .lp = 2400, .out = 0.42, .db = -4 },
        }),

        .kayle_q => skill(-18, 0.20, 0.24, &.{
            .{ .clip = "swd_slash_03", .rate = 1.32, .len = 0.34, .hp = 600, .out = 0.12 },
            .{ .clip = "rpg_spell_fire_02", .rate = 1.25, .at = 0.03, .len = 0.46, .hp = 450, .out = 0.20, .db = -2 },
            .{ .clip = "chm_02", .rate = 1.42, .at = 0.05, .len = 0.44, .hp = 700, .out = 0.20, .db = -4 },
        }),
        .kayle_w => skill(-20, 0.24, 0.10, &.{
            .{ .clip = "heal_restore", .rate = 1.28, .rate_end = 1.52, .len = 0.56, .hp = 350, .out = 0.26 },
            .{ .clip = "chm_03", .rate = 1.35, .at = 0.04, .len = 0.54, .hp = 650, .out = 0.26, .db = -3 },
            .{ .clip = "rp2_magic", .rate = 1.40, .at = 0.06, .len = 0.44, .hp = 800, .out = 0.20, .db = -6 },
        }),
        .kayle_e => skill(-18, 0.18, 0.26, &.{
            .{ .clip = "rpg_blade_02", .rate = 1.18, .len = 0.26, .hp = 500, .out = 0.08 },
            .{ .clip = "rpg_spell_fire_05", .rate = 1.32, .at = 0.03, .len = 0.40, .hp = 450, .out = 0.16, .db = -1 },
            .{ .clip = "p1_bell_01", .rate = 1.60, .at = 0.05, .len = 0.38, .hp = 800, .out = 0.18, .db = -5 },
        }),
        .kayle_r => ult(-12, 0.34, 0.28, &.{
            .{ .clip = "p1_bell_03", .rate = 0.88, .len = 1.18, .hp = 300, .out = 0.52 },
            .{ .clip = "chm_01", .rate = 1.12, .rate_end = 1.35, .at = 0.06, .len = 1.12, .hp = 500, .out = 0.50, .db = -2 },
            .{ .clip = "rpg_spell_fire_04", .rate = 0.92, .at = 0.14, .len = 1.08, .hp = 320, .out = 0.45, .db = -1 },
            .{ .clip = "swd_clash_02", .rate = 0.82, .at = 0.18, .len = 0.84, .hp = 450, .out = 0.35, .db = -2 },
        }),

        .kled_q => skill(-18, 0.14, 0.28, &.{
            .{ .clip = "chn_02", .rate = 1.38, .len = 0.38, .hp = 550, .out = 0.12, .db = -2 },
            .{ .clip = "krpg_latch", .rate = 0.95, .at = 0.06, .len = 0.26, .out = 0.08, .db = 2 },
            .{ .clip = "rpg_chain_02", .rate = 1.25, .at = 0.09, .len = 0.34, .hp = 700, .out = 0.12, .db = -3 },
        }),
        .kled_w => skill(-18, 0.10, 0.30, &.{
            .{ .clip = "krpg_slice_01", .rate = 1.65, .len = 0.16, .hp = 500, .out = 0.04, .db = -1 },
            .{ .clip = "cr1_bark", .rate = 1.48, .at = 0.04, .len = 0.26, .hp = 400, .out = 0.10, .db = -5 },
            .{ .clip = "krpg_slice_02", .rate = 1.78, .at = 0.09, .len = 0.16, .hp = 550, .out = 0.04 },
            .{ .clip = "rpg_blade_01", .rate = 1.42, .at = 0.18, .len = 0.22, .out = 0.08, .db = 1 },
        }),
        .kled_e => skill(-19, 0.12, 0.26, &.{
            .{ .clip = "swh_06", .rate = 1.25, .rate_end = 1.60, .len = 0.20, .db = -2 },
            .{ .clip = "sfx100v2_footstep_wood_02", .rate = 1.25, .at = 0.03, .len = 0.20, .db = -2 },
            .{ .clip = "swd_slash_05", .rate = 1.38, .at = 0.06, .len = 0.28, .hp = 600, .out = 0.10, .db = -2 },
            .{ .clip = "sfx100v2_footstep_wood_01", .rate = 1.15, .at = 0.12, .len = 0.22, .db = -1 },
        }),
        .kled_r => ult(-12, 0.30, 0.34, &.{
            .{ .clip = "hrn_02", .rate = 1.18, .rate_end = 1.32, .len = 1.24, .hp = 180, .out = 0.42, .db = 2 },
            .{ .clip = "loop_rolling", .rate = 1.28, .rate_end = 1.65, .at = 0.05, .len = 1.00, .lp = 1800, .out = 0.35, .db = -3 },
            .{ .clip = "shd_03", .rate = 1.20, .at = 0.08, .len = 0.90, .out = 0.35, .db = -5 },
            .{ .clip = "chn_01", .rate = 1.22, .at = 0.16, .len = 0.72, .hp = 600, .out = 0.28, .db = -6 },
        }),

        .nasus_q => skill(-17, 0.18, 0.34, &.{
            .{ .clip = "bfh1_hit_02", .rate = 0.68, .len = 0.42, .lp = 2000, .out = 0.14, .db = 1 },
            .{ .clip = "p1_pot_01", .rate = 0.70, .at = 0.02, .len = 0.38, .lp = 2200, .out = 0.14 },
            .{ .clip = "p1_glass_02", .rate = 0.75, .rate_end = 1.15, .at = 0.06, .len = 0.40, .hp = 400, .out = 0.16, .db = -4 },
        }),
        .nasus_w => skill(-19, 0.22, 0.16, &.{
            .{ .clip = "rp2_shade_03", .rate = 0.95, .rate_end = 0.56, .len = 0.58, .lp = 2400, .out = 0.22 },
            .{ .clip = "sfx100v2_air_01", .rate = 0.85, .rate_end = 0.55, .at = 0.03, .len = 0.56, .hp = 500, .lp = 3200, .out = 0.24, .db = -4 },
            .{ .clip = "p1_weird_03", .rate = 0.68, .at = 0.08, .len = 0.46, .lp = 2000, .out = 0.18, .db = -4 },
        }),
        .nasus_e => skill(-18, 0.22, 0.26, &.{
            .{ .clip = "rpg_spell_fire_07", .rate = 0.82, .len = 0.50, .lp = 3200, .out = 0.20 },
            .{ .clip = "shd_05", .rate = 0.80, .at = 0.04, .len = 0.54, .hp = 300, .lp = 3800, .out = 0.24, .db = -2 },
            .{ .clip = "rpg_stones_02", .rate = 0.78, .at = 0.06, .len = 0.46, .lp = 2600, .out = 0.18, .db = -5 },
        }),
        .nasus_r => ult(-12, 0.32, 0.36, &.{
            .{ .clip = "rpg_roar_01", .rate = 0.55, .len = 1.05, .lp = 1800, .out = 0.40, .db = 1 },
            .{ .clip = "sfx100v2_air_01", .rate = 0.68, .rate_end = 0.92, .at = 0.04, .len = 1.24, .hp = 300, .lp = 3600, .in = 0.08, .out = 0.48, .db = -2 },
            .{ .clip = "p1_gong_02", .rate = 0.48, .at = 0.06, .len = 1.20, .lp = 2400, .out = 0.50, .db = -1 },
            .{ .clip = "rpg_spell_fire_03", .rate = 0.66, .at = 0.10, .len = 1.02, .hp = 260, .lp = 2800, .out = 0.42, .db = -4 },
        }),

        .olaf_q => skill(-18, 0.14, 0.30, &.{
            .{ .clip = "bat_swish_02", .rate = 0.92, .len = 0.26, .lp = 2400, .out = 0.08, .db = -2 },
            .{ .clip = "krpg_chop", .rate = 0.80, .at = 0.06, .len = 0.28, .out = 0.08, .db = 1 },
            .{ .clip = "bfh1_rock_breaking_03", .rate = 0.95, .at = 0.09, .len = 0.34, .hp = 400, .out = 0.14, .db = -3 },
        }),
        .olaf_w => skill(-19, 0.14, 0.28, &.{
            .{ .clip = "swd_clash_05", .rate = 0.96, .len = 0.34, .hp = 450, .out = 0.12 },
            .{ .clip = "cr1_roar_03", .rate = 0.92, .at = 0.04, .len = 0.38, .lp = 2600, .out = 0.14, .db = -2 },
            .{ .clip = "shd_06", .rate = 0.88, .at = 0.06, .len = 0.40, .lp = 2000, .out = 0.16, .db = -5 },
        }),
        .olaf_e => skill(-17, 0.20, 0.36, &.{
            .{ .clip = "swd_slash_02", .rate = 0.78, .len = 0.34, .out = 0.10, .db = -1 },
            .{ .clip = "spl_elec_01", .rate = 1.18, .at = 0.03, .len = 0.48, .hp = 500, .out = 0.20, .db = 1 },
            .{ .clip = "elc_hit", .rate = 1.05, .at = 0.04, .len = 0.42, .out = 0.16 },
            .{ .clip = "bfh1_hit_07", .rate = 0.76, .at = 0.05, .len = 0.36, .lp = 2000, .out = 0.14, .db = -2 },
        }),
        .olaf_r => ult(-12, 0.28, 0.42, &.{
            .{ .clip = "cr1_roar_02", .rate = 0.80, .len = 0.98, .lp = 3200, .out = 0.34, .db = 2 },
            .{ .clip = "bfh1_breaking_01", .rate = 0.88, .at = 0.03, .len = 0.65, .hp = 400, .out = 0.22, .db = -2 },
            .{ .clip = "sfx100v2_thunder_01", .rate = 1.05, .at = 0.06, .from = 0.15, .len = 1.12, .lp = 2400, .out = 0.48, .db = -3 },
            .{ .clip = "elc_boom", .rate = 0.85, .at = 0.08, .len = 0.88, .lp = 1600, .out = 0.38, .db = -2 },
        }),

        .pantheon_q => skill(-18, 0.16, 0.28, &.{
            .{ .clip = "wep_arrow_02", .rate = 1.05, .len = 0.38, .hp = 450, .out = 0.14 },
            .{ .clip = "swh_02", .rate = 0.78, .at = 0.02, .len = 0.14, .db = -2 },
            .{ .clip = "swd_clash_03", .rate = 1.25, .at = 0.05, .len = 0.36, .hp = 600, .out = 0.14, .db = -2 },
        }),
        .pantheon_w => skill(-17, 0.14, 0.34, &.{
            .{ .clip = "bat_swish_04", .rate = 1.05, .len = 0.22, .out = 0.06, .db = -4 },
            .{ .clip = "mw_metal_slam", .rate = 1.08, .at = 0.05, .len = 0.38, .out = 0.14, .db = 1 },
            .{ .clip = "p1_metal_07", .rate = 1.15, .at = 0.06, .len = 0.36, .lp = 3200, .out = 0.16, .db = -3 },
            .{ .clip = "sfx100v2_hit_01", .rate = 0.85, .at = 0.07, .len = 0.28, .lp = 1800, .out = 0.10, .db = -2 },
        }),
        .pantheon_e => skill(-18, 0.16, 0.26, &.{
            .{ .clip = "mw_metal_sheet", .rate = 0.85, .len = 0.34, .lp = 3000, .out = 0.12, .db = -1 },
            .{ .clip = "rpg_blade_01", .rate = 1.50, .at = 0.08, .len = 0.18, .hp = 600, .out = 0.05, .db = -1 },
            .{ .clip = "rpg_blade_02", .rate = 1.58, .at = 0.18, .len = 0.18, .hp = 650, .out = 0.05, .db = -1 },
            .{ .clip = "mw_hammer_01", .rate = 0.92, .at = 0.28, .len = 0.32, .out = 0.12, .db = 1 },
        }),
        .pantheon_r => ult(-12, 0.32, 0.42, &.{
            .{ .clip = "sf1_rocket_01", .rate = 1.45, .rate_end = 0.72, .len = 0.56, .hp = 120, .out = 0.16, .db = -2 },
            .{ .clip = "sf1_exp_01", .rate = 0.78, .at = 0.18, .len = 1.08, .lp = 2400, .out = 0.46, .db = 2 },
            .{ .clip = "bfh1_rock_breaking_01", .rate = 0.72, .at = 0.20, .len = 0.84, .hp = 250, .out = 0.32, .db = -1 },
            .{ .clip = "hrn_01", .rate = 0.82, .at = 0.24, .len = 1.04, .hp = 240, .lp = 3000, .in = 0.06, .out = 0.45, .db = -3 },
        }),

        .renekton_q => skill(-18, 0.14, 0.32, &.{
            .{ .clip = "swd_slash_06", .rate = 0.85, .len = 0.42, .out = 0.14 },
            .{ .clip = "cr2_atk_02", .rate = 0.92, .at = 0.04, .len = 0.38, .hp = 350, .out = 0.14, .db = -1 },
            .{ .clip = "swh_07", .rate = 0.62, .at = 0.06, .len = 0.14, .db = -4 },
        }),
        .renekton_w => skill(-17, 0.12, 0.36, &.{
            .{ .clip = "rp2_bite_01", .rate = 0.95, .len = 0.24, .out = 0.06, .db = 1 },
            .{ .clip = "rp2_bite_02", .rate = 0.86, .at = 0.11, .len = 0.34, .out = 0.12, .db = 1 },
            .{ .clip = "bfh1_breaking_02", .rate = 0.90, .at = 0.12, .len = 0.30, .hp = 350, .out = 0.10, .db = -2 },
        }),
        .renekton_e => skill(-19, 0.12, 0.28, &.{
            .{ .clip = "cr2_atk_01", .rate = 1.15, .len = 0.18, .db = -1 },
            .{ .clip = "krpg_slice_02", .rate = 1.18, .rate_end = 1.48, .at = 0.03, .len = 0.32, .hp = 450, .out = 0.12 },
            .{ .clip = "swh_03", .rate = 1.10, .at = 0.05, .len = 0.18, .db = -4 },
        }),
        .renekton_r => ult(-12, 0.28, 0.40, &.{
            .{ .clip = "cr2_roar_04", .rate = 0.70, .len = 1.12, .lp = 2400, .out = 0.40, .db = 2 },
            .{ .clip = "cr2_stomp", .rate = 0.56, .at = 0.02, .len = 0.65, .lp = 1000, .out = 0.22, .db = -1 },
            .{ .clip = "rpg_spell_fire_03", .rate = 0.78, .at = 0.05, .len = 1.05, .hp = 280, .lp = 3200, .out = 0.42, .db = -3 },
            .{ .clip = "bfh1_rock_falling_03", .rate = 0.72, .at = 0.08, .len = 0.88, .lp = 2800, .out = 0.35, .db = -3 },
        }),

        .singed_q => skill(-20, 0.14, 0.18, &.{
            .{ .clip = "stm_01", .rate = 1.15, .rate_end = 0.92, .len = 0.54, .hp = 600, .out = 0.22 },
            .{ .clip = "krpg_latch", .rate = 1.48, .len = 0.18, .hp = 800, .db = -5 },
            .{ .clip = "ws_bubble_02", .rate = 1.18, .at = 0.04, .len = 0.36, .hp = 200, .out = 0.14, .db = -3 },
        }),
        .singed_w => skill(-19, 0.14, 0.20, &.{
            .{ .clip = "ws_slime_04", .rate = 0.88, .len = 0.44, .lp = 3400, .out = 0.16, .db = 1 },
            .{ .clip = "md_01", .rate = 1.05, .at = 0.04, .len = 0.42, .out = 0.16, .db = -1 },
            .{ .clip = "ws_bubble_01", .rate = 0.95, .at = 0.06, .len = 0.46, .lp = 2200, .out = 0.18, .db = -4 },
        }),
        .singed_e => skill(-17, 0.14, 0.30, &.{
            .{ .clip = "bat_swish_03", .rate = 1.15, .rate_end = 1.60, .len = 0.26, .out = 0.08, .db = -2 },
            .{ .clip = "sfx100v2_hit_02", .rate = 0.80, .at = 0.08, .len = 0.36, .lp = 2200, .out = 0.14, .db = 1 },
            .{ .clip = "mw_metal_hit_02", .rate = 0.90, .at = 0.09, .len = 0.30, .hp = 400, .out = 0.12, .db = -4 },
            .{ .clip = "bfh1_hit_08", .rate = 0.82, .at = 0.11, .len = 0.30, .lp = 2000, .out = 0.12, .db = -2 },
        }),
        .singed_r => ult(-14, 0.24, 0.26, &.{
            .{ .clip = "p1_plop_02", .rate = 1.12, .len = 0.28 },
            .{ .clip = "p1_glass_03", .rate = 1.30, .at = 0.04, .len = 0.32, .hp = 800, .out = 0.14, .db = -5 },
            .{ .clip = "loop_water_boiling", .rate = 1.25, .rate_end = 1.68, .at = 0.07, .len = 0.92, .hp = 300, .lp = 3600, .out = 0.36, .db = -1 },
            .{ .clip = "stm_03", .rate = 1.05, .rate_end = 1.42, .at = 0.12, .len = 1.02, .hp = 650, .out = 0.42, .db = -1 },
        }),

        .trundle_q => skill(-17, 0.12, 0.34, &.{
            .{ .clip = "rp2_bite_02", .rate = 0.78, .len = 0.36, .out = 0.12, .db = 1 },
            .{ .clip = "bfh1_glass_brk_02", .rate = 0.92, .at = 0.03, .len = 0.32, .hp = 450, .out = 0.12, .db = -2 },
            .{ .clip = "rpg_monster_01", .rate = 0.85, .at = 0.04, .len = 0.28, .lp = 2400, .out = 0.10, .db = -3 },
        }),
        .trundle_w => skill(-19, 0.22, 0.18, &.{
            .{ .clip = "ice_spell", .rate = 1.05, .len = 0.56, .hp = 350, .out = 0.22 },
            .{ .clip = "ice_coldsnap", .rate = 1.25, .at = 0.04, .len = 0.54, .hp = 600, .out = 0.24, .db = -3 },
            .{ .clip = "bfh1_glass_falling_03", .rate = 0.90, .at = 0.06, .len = 0.44, .hp = 500, .out = 0.18, .db = -5 },
        }),
        .trundle_e => skill(-17, 0.22, 0.32, &.{
            .{ .clip = "bfh1_rock_breaking_01", .rate = 0.86, .len = 0.54, .lp = 3200, .out = 0.20, .db = 1 },
            .{ .clip = "frz_freeze", .rate = 1.10, .rate_end = 0.82, .at = 0.03, .len = 0.58, .hp = 400, .out = 0.22 },
            .{ .clip = "bfh1_glass_brk_04", .rate = 0.82, .at = 0.06, .len = 0.48, .hp = 500, .out = 0.18, .db = -3 },
        }),
        .trundle_r => ult(-13, 0.30, 0.30, &.{
            .{ .clip = "frz_freeze", .rate = 0.72, .rate_end = 1.05, .len = 1.06, .hp = 260, .out = 0.42 },
            .{ .clip = "rp2_giant_01", .rate = 0.68, .at = 0.05, .len = 0.86, .lp = 2200, .out = 0.34 },
            .{ .clip = "ice_coldsnap", .rate = 0.85, .at = 0.08, .len = 0.78, .hp = 450, .in = 0.14, .out = 0.26, .rev = true, .db = -3 },
            .{ .clip = "p1_glass_04", .rate = 0.68, .at = 0.14, .len = 0.82, .hp = 350, .out = 0.34, .db = -4 },
        }),

        .tryndamere_q => skill(-19, 0.18, 0.22, &.{
            .{ .clip = "rpg_spell_fire_06", .rate = 0.90, .rate_end = 1.25, .len = 0.46, .lp = 2800, .out = 0.20, .db = -1 },
            .{ .clip = "p1_pot_02", .rate = 0.66, .at = 0.02, .len = 0.36, .lp = 1400, .out = 0.16, .db = -4 },
            .{ .clip = "heal_words", .rate = 0.82, .at = 0.04, .len = 0.48, .hp = 150, .lp = 2600, .out = 0.22, .db = -3 },
        }),
        .tryndamere_w => skill(-18, 0.20, 0.28, &.{
            .{ .clip = "cr1_howl", .rate = 0.88, .rate_end = 0.68, .len = 0.56, .lp = 3000, .out = 0.22, .db = 1 },
            .{ .clip = "cr1_roar_01", .rate = 0.82, .at = 0.04, .len = 0.42, .lp = 2400, .out = 0.16, .db = -2 },
            .{ .clip = "mw_metal_hit_01", .rate = 0.72, .at = 0.08, .len = 0.32, .hp = 350, .out = 0.14, .db = -5 },
        }),
        .tryndamere_e => skill(-17, 0.14, 0.34, &.{
            .{ .clip = "swd_slash_05", .rate = 0.82, .rate_end = 1.18, .len = 0.48, .out = 0.16, .db = 1 },
            .{ .clip = "bat_swish_03", .rate = 1.05, .at = 0.02, .len = 0.44, .hp = 300, .out = 0.16, .db = -3 },
            .{ .clip = "bfh1_hit_02", .rate = 0.90, .at = 0.06, .len = 0.36, .lp = 2200, .out = 0.14, .db = -1 },
        }),
        .tryndamere_r => ult(-12, 0.30, 0.42, &.{
            .{ .clip = "cr2_roar_05", .rate = 0.88, .len = 1.24, .lp = 3400, .out = 0.42, .db = 2 },
            .{ .clip = "p1_explosion", .rate = 0.66, .at = 0.02, .len = 0.76, .lp = 1500, .out = 0.30, .db = -1 },
            .{ .clip = "rpg_spell_fire_04", .rate = 0.76, .at = 0.04, .len = 1.14, .hp = 260, .lp = 3000, .out = 0.46, .db = -2 },
            .{ .clip = "wep_scrape_01", .rate = 0.92, .at = 0.10, .len = 0.92, .hp = 600, .lp = 4200, .out = 0.38, .db = -5 },
        }),

        else => null,
    };
}
