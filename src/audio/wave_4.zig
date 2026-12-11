const cues = @import("cues.zig");
const hc = @import("hero_cues.zig");
const Cue = cues.Cue;
const Sound = cues.Sound;
const skill = hc.skill;
const ult = hc.ult;

pub fn def(c: Cue) ?Sound {
    return switch (c) {
        .rengar_q => skill(-18, 0.12, 0.32, &.{
            .{ .clip = "krpg_slice_01", .rate = 1.24, .hp = 420, .len = 0.24, .out = 0.08 },
            .{ .clip = "cr2_atk_02", .at = 0.03, .rate = 1.16, .db = -2, .len = 0.28, .out = 0.08 },
            .{ .clip = "rp2_bite_01", .at = 0.07, .rate = 1.08, .db = -4, .len = 0.26, .out = 0.08 },
        }),
        .rengar_w => skill(-17, 0.20, 0.34, &.{
            .{ .clip = "cr1_roar_03", .rate = 0.94, .rate_end = 0.78, .len = 0.48, .out = 0.16 },
            .{ .clip = "rpg_roar_01", .at = 0.02, .rate = 1.06, .lp = 1400, .db = -2, .len = 0.50, .out = 0.18 },
            .{ .clip = "p1_slam_04", .at = 0.04, .rate = 0.88, .db = -5, .len = 0.26, .out = 0.10 },
        }),
        .rengar_e => skill(-19, 0.14, 0.22, &.{
            .{ .clip = "bat_swish_04", .rate = 1.38, .rate_end = 1.06, .len = 0.30, .out = 0.08 },
            .{ .clip = "rpg_chain_02", .at = 0.04, .rate = 1.28, .hp = 900, .db = -3, .len = 0.34, .out = 0.12 },
            .{ .clip = "bfh1_rock_hit_01", .at = 0.12, .rate = 1.15, .db = -4, .len = 0.16, .out = 0.06 },
        }),
        .rengar_r => ult(-13, 0.28, 0.34, &.{
            .{ .clip = "cr1_roar_02", .rate = 0.78, .rate_end = 0.62, .lp = 2400, .len = 0.96, .out = 0.34 },
            .{ .clip = "bfh1_wood_hit_02", .at = 0.06, .rate = 0.60, .lp = 240, .db = -1, .len = 0.36, .out = 0.12 },
            .{ .clip = "bfh1_wood_hit_02", .at = 0.34, .rate = 0.54, .lp = 220, .db = -2, .len = 0.36, .out = 0.14 },
            .{ .clip = "krpg_draw_01", .at = 0.28, .rate = 1.05, .hp = 1200, .db = -5, .len = 0.38, .out = 0.14 },
        }),

        .shaco_q => skill(-20, 0.16, 0.16, &.{
            .{ .clip = "stm_01", .rate = 1.62, .hp = 1000, .len = 0.24, .out = 0.10 },
            .{ .clip = "p1_weird_01", .at = 0.02, .rate = 1.36, .rate_end = 1.78, .db = -3, .len = 0.22, .out = 0.08 },
            .{ .clip = "krpg_cloth", .at = 0.03, .rate = 1.48, .hp = 700, .db = -5, .len = 0.22, .out = 0.08 },
        }),
        .shaco_w => skill(-19, 0.18, 0.22, &.{
            .{ .clip = "p1_wooded_box_open", .rate = 1.18, .len = 0.30, .out = 0.08 },
            .{ .clip = "p1_spring_03", .at = 0.06, .rate = 1.32, .rate_end = 1.66, .db = -1, .len = 0.36, .out = 0.12 },
            .{ .clip = "cr1_weird_02", .at = 0.10, .rate = 1.45, .hp = 600, .db = -4, .len = 0.30, .out = 0.12 },
        }),
        .shaco_e => skill(-19, 0.14, 0.24, &.{
            .{ .clip = "krpg_slice_02", .rate = 1.56, .hp = 850, .len = 0.22, .out = 0.08 },
            .{ .clip = "wep_clash_03", .at = 0.03, .rate = 1.44, .db = -4, .len = 0.26, .out = 0.10 },
            .{ .clip = "ws_slime_04", .at = 0.05, .rate = 1.38, .hp = 900, .db = -6, .len = 0.24, .out = 0.08 },
        }),
        .shaco_r => ult(-14, 0.26, 0.28, &.{
            .{ .clip = "p1_spring_03", .rate = 0.92, .rate_end = 1.48, .len = 0.48, .out = 0.14 },
            .{ .clip = "bfh1_glass_brk_02", .at = 0.04, .rate = 1.08, .db = -2, .len = 0.38, .out = 0.12 },
            .{ .clip = "p1_weird_03", .at = 0.08, .rate = 1.18, .rate_end = 0.84, .db = -1, .len = 0.62, .out = 0.22 },
            .{ .clip = "bg_bang_01", .at = 0.18, .rate = 1.24, .hp = 260, .db = -3, .len = 0.64, .out = 0.24 },
        }),

        .talon_q => skill(-18, 0.12, 0.28, &.{
            .{ .clip = "swd_slash_03", .rate = 1.38, .hp = 600, .len = 0.26, .out = 0.08 },
            .{ .clip = "krpg_chop", .at = 0.05, .rate = 1.24, .db = -2, .len = 0.20, .out = 0.06 },
            .{ .clip = "wep_clash_04", .at = 0.07, .rate = 1.32, .db = -4, .len = 0.24, .out = 0.08 },
        }),
        .talon_w => skill(-19, 0.14, 0.20, &.{
            .{ .clip = "rpg_blade_01", .rate = 1.52, .hp = 900, .len = 0.20, .out = 0.06 },
            .{ .clip = "rpg_blade_02", .at = 0.06, .rate = 1.66, .hp = 1000, .db = -2, .len = 0.20, .out = 0.06 },
            .{ .clip = "rpg_blade_03", .at = 0.12, .rate = 1.44, .hp = 850, .db = -3, .len = 0.24, .out = 0.08 },
            .{ .clip = "swh_02", .at = 0.02, .rate = 1.48, .db = -6, .len = 0.16, .out = 0.06 },
        }),
        .talon_e => skill(-20, 0.12, 0.14, &.{
            .{ .clip = "krpg_cloth", .rate = 1.28, .hp = 450, .len = 0.30, .out = 0.10 },
            .{ .clip = "sfx100v2_stones_02", .at = 0.03, .rate = 1.32, .db = -3, .len = 0.24, .out = 0.08 },
            .{ .clip = "swh_04", .at = 0.08, .rate = 1.36, .rate_end = 1.05, .db = -4, .len = 0.22, .out = 0.08 },
        }),
        .talon_r => ult(-14, 0.26, 0.28, &.{
            .{ .clip = "rp2_unsheathe_02", .rate = 1.26, .hp = 600, .len = 0.44, .out = 0.14 },
            .{ .clip = "swd_clash_02", .at = 0.05, .rate = 1.38, .db = -1, .len = 0.62, .out = 0.22 },
            .{ .clip = "swd_clash_05", .at = 0.16, .rate = 1.54, .db = -2, .len = 0.64, .out = 0.24 },
            .{ .clip = "rp2_shade_02", .at = 0.10, .rate = 1.12, .lp = 2600, .db = -4, .len = 0.72, .out = 0.28 },
        }),

        .yone_q => skill(-18, 0.16, 0.26, &.{
            .{ .clip = "swd_slash_01", .rate = 1.42, .hp = 650, .len = 0.28, .out = 0.08 },
            .{ .clip = "sfx100v2_air_03", .at = 0.03, .rate = 1.18, .rate_end = 1.58, .hp = 500, .db = -3, .len = 0.28, .out = 0.10 },
            .{ .clip = "wep_unsheathe_02", .at = 0.02, .rate = 1.30, .db = -5, .len = 0.26, .out = 0.08 },
        }),
        .yone_w => skill(-18, 0.20, 0.24, &.{
            .{ .clip = "swd_slash_04", .rate = 0.92, .lp = 5200, .len = 0.44, .out = 0.14 },
            .{ .clip = "ghs_breath", .at = 0.04, .from = 0.18, .rate = 1.24, .hp = 450, .lp = 3200, .db = -3, .len = 0.46, .out = 0.18 },
            .{ .clip = "shd_02", .at = 0.08, .rate = 1.32, .db = -6, .len = 0.36, .out = 0.14 },
        }),
        .yone_e => skill(-19, 0.20, 0.18, &.{
            .{ .clip = "shd_07", .rate = 1.22, .rate_end = 1.54, .len = 0.34, .out = 0.12 },
            .{ .clip = "rp2_shade_01", .at = 0.03, .rate = 1.34, .hp = 500, .db = -3, .len = 0.38, .out = 0.14 },
            .{ .clip = "p1_bell_01", .at = 0.05, .rate = 1.16, .lp = 3800, .db = -6, .len = 0.42, .out = 0.18 },
        }),
        .yone_r => ult(-12, 0.30, 0.36, &.{
            .{ .clip = "wep_unsheathe_01", .from = 0.10, .rate = 1.22, .rev = true, .hp = 600, .len = 0.36, .in = 0.08, .out = 0.06 },
            .{ .clip = "swd_clash_04", .at = 0.16, .rate = 0.88, .db = 1, .len = 0.92, .out = 0.32 },
            .{ .clip = "ghs_breath", .at = 0.12, .from = 0.25, .rate = 0.84, .rate_end = 1.28, .db = -2, .len = 0.96, .out = 0.36 },
            .{ .clip = "p1_gong_02", .at = 0.22, .rate = 0.72, .db = -3, .len = 0.96, .out = 0.38 },
        }),

        .anivia_q => skill(-18, 0.22, 0.20, &.{
            .{ .clip = "ice_spell", .rate = 1.08, .rate_end = 1.32, .len = 0.50, .out = 0.18 },
            .{ .clip = "bfh1_glass_brk_04", .at = 0.08, .rate = 1.18, .db = -3, .len = 0.42, .out = 0.16 },
            .{ .clip = "rpg_gem_03", .at = 0.03, .rate = 1.26, .db = -5, .len = 0.28, .out = 0.10 },
        }),
        .anivia_w => skill(-17, 0.24, 0.28, &.{
            .{ .clip = "frz_freeze", .rate = 0.86, .len = 0.56, .out = 0.18 },
            .{ .clip = "bfh1_rock_breaking_01", .at = 0.02, .rate = 1.18, .hp = 350, .db = -2, .len = 0.52, .out = 0.18 },
            .{ .clip = "bfh1_glass_breaking_01", .at = 0.06, .rate = 0.94, .db = -4, .len = 0.48, .out = 0.18 },
        }),
        .anivia_e => skill(-19, 0.18, 0.18, &.{
            .{ .clip = "ice_coldsnap", .rate = 1.46, .hp = 700, .len = 0.34, .out = 0.12 },
            .{ .clip = "swh_01", .at = 0.01, .rate = 1.54, .hp = 900, .db = -4, .len = 0.16, .out = 0.06 },
            .{ .clip = "p1_glass_03", .at = 0.05, .rate = 1.36, .db = -5, .len = 0.30, .out = 0.12 },
        }),
        .anivia_r => ult(-13, 0.32, 0.24, &.{
            .{ .clip = "sfx100v2_air_01", .rate = 0.72, .rate_end = 1.08, .hp = 360, .len = 1.22, .out = 0.42 },
            .{ .clip = "ice_coldsnap", .at = 0.04, .rate = 0.78, .db = -1, .len = 1.16, .out = 0.40 },
            .{ .clip = "bfh1_glass_falling_03", .at = 0.14, .rate = 0.92, .db = -4, .len = 0.56, .out = 0.22 },
            .{ .clip = "chm_03", .at = 0.08, .rate = 1.18, .hp = 1100, .db = -6, .len = 1.05, .out = 0.42 },
        }),

        .annie_q => skill(-19, 0.14, 0.24, &.{
            .{ .clip = "rpg_spell_fire_01", .rate = 1.38, .rate_end = 1.14, .len = 0.34, .out = 0.12 },
            .{ .clip = "bg_shot_01", .at = 0.01, .rate = 1.46, .hp = 500, .db = -4, .len = 0.22, .out = 0.08 },
            .{ .clip = "p1_glass_01", .at = 0.04, .rate = 1.62, .hp = 1200, .db = -8, .len = 0.20, .out = 0.08 },
        }),
        .annie_w => skill(-18, 0.16, 0.30, &.{
            .{ .clip = "rpg_spell_fire_02", .rate = 1.16, .len = 0.46, .out = 0.16 },
            .{ .clip = "rpg_spell_fire_06", .at = 0.04, .rate = 1.24, .hp = 380, .db = -2, .len = 0.42, .out = 0.16 },
            .{ .clip = "stm_02", .at = 0.06, .rate = 1.35, .hp = 900, .db = -6, .len = 0.36, .out = 0.14 },
        }),
        .annie_e => skill(-20, 0.16, 0.16, &.{
            .{ .clip = "rpg_spell_fire_05", .rate = 1.32, .lp = 3600, .len = 0.38, .out = 0.14 },
            .{ .clip = "shd_01", .at = 0.02, .rate = 1.44, .db = -3, .len = 0.36, .out = 0.14 },
            .{ .clip = "rpg_gem_02", .at = 0.05, .rate = 1.38, .db = -7, .len = 0.22, .out = 0.08 },
        }),
        .annie_r => ult(-12, 0.28, 0.40, &.{
            .{ .clip = "p1_explosion", .rate = 0.72, .len = 0.72, .out = 0.26 },
            .{ .clip = "cr2_roar_04", .at = 0.05, .rate = 0.88, .rate_end = 0.74, .db = 1, .len = 0.94, .out = 0.32 },
            .{ .clip = "rpg_spell_fire_03", .at = 0.03, .rate = 0.84, .db = -2, .len = 1.05, .out = 0.38 },
            .{ .clip = "cr2_stomp", .at = 0.08, .rate = 0.80, .db = -3, .len = 0.48, .out = 0.16 },
        }),

        .aurora_q => skill(-19, 0.18, 0.16, &.{
            .{ .clip = "p1_glass_02", .rate = 1.46, .rate_end = 1.18, .len = 0.38, .out = 0.14 },
            .{ .clip = "chm_02", .at = 0.03, .rate = 1.38, .hp = 700, .db = -3, .len = 0.34, .out = 0.12 },
            .{ .clip = "chm_01", .at = 0.06, .rate = 1.56, .db = -7, .len = 0.32, .out = 0.14 },
        }),
        .aurora_w => skill(-20, 0.18, 0.12, &.{
            .{ .clip = "cr1_cute_01", .rate = 1.36, .hp = 600, .db = -4, .len = 0.24, .out = 0.08 },
            .{ .clip = "spl_tp", .at = 0.02, .rate = 1.62, .rate_end = 1.92, .len = 0.34, .out = 0.14 },
            .{ .clip = "swh_03", .at = 0.03, .rate = 1.48, .db = -5, .len = 0.16, .out = 0.06 },
        }),
        .aurora_e => skill(-18, 0.18, 0.22, &.{
            .{ .clip = "shd_08", .rate = 1.24, .len = 0.42, .out = 0.14 },
            .{ .clip = "sf2_04a", .at = 0.03, .rate = 1.16, .rate_end = 0.86, .db = -3, .len = 0.38, .out = 0.14 },
            .{ .clip = "p1_spring_03", .at = 0.06, .rate = 1.42, .hp = 900, .db = -6, .len = 0.26, .out = 0.10 },
        }),
        .aurora_r => ult(-13, 0.30, 0.26, &.{
            .{ .clip = "spl_tp", .rate = 0.86, .rate_end = 1.36, .len = 0.88, .out = 0.30 },
            .{ .clip = "sf1_tp_02", .at = 0.05, .rate = 1.08, .db = -1, .len = 1.08, .out = 0.38 },
            .{ .clip = "shd_03", .at = 0.08, .rate = 1.18, .db = -3, .len = 0.96, .out = 0.36 },
            .{ .clip = "chm_02", .at = 0.14, .rate = 1.24, .db = -4, .len = 0.98, .out = 0.38 },
        }),

        .brand_q => skill(-18, 0.16, 0.30, &.{
            .{ .clip = "rpg_spell_fire_06", .rate = 1.34, .len = 0.38, .out = 0.12 },
            .{ .clip = "bg_bang_02", .at = 0.02, .rate = 1.38, .hp = 350, .db = -3, .len = 0.32, .out = 0.12 },
            .{ .clip = "rpg_spell_fire_07", .at = 0.05, .rate = 1.22, .db = -4, .len = 0.36, .out = 0.14 },
        }),
        .brand_w => skill(-17, 0.22, 0.36, &.{
            .{ .clip = "rpg_spell_fire_04", .rate = 0.88, .len = 0.58, .out = 0.20 },
            .{ .clip = "bg_cannon_01", .at = 0.04, .rate = 0.86, .db = -1, .len = 0.54, .out = 0.20 },
            .{ .clip = "bfh1_rock_breaking_03", .at = 0.06, .rate = 0.92, .db = -5, .len = 0.42, .out = 0.16 },
        }),
        .brand_e => skill(-18, 0.18, 0.30, &.{
            .{ .clip = "rpg_spell_fire_01", .rate = 1.12, .rate_end = 1.48, .len = 0.40, .out = 0.14 },
            .{ .clip = "bg_fw_01", .at = 0.03, .rate = 1.34, .hp = 450, .db = -3, .len = 0.42, .out = 0.16 },
            .{ .clip = "bfh1_hit_08", .at = 0.02, .rate = 0.95, .db = -4, .len = 0.28, .out = 0.10 },
        }),
        .brand_r => ult(-12, 0.30, 0.40, &.{
            .{ .clip = "rpg_spell_fire_03", .rate = 0.94, .rate_end = 1.28, .len = 1.12, .out = 0.38 },
            .{ .clip = "bg_fw_02", .at = 0.04, .rate = 1.08, .db = -2, .len = 1.10, .out = 0.38 },
            .{ .clip = "bg_bang_03", .at = 0.12, .rate = 0.96, .db = -1, .len = 0.72, .out = 0.28 },
            .{ .clip = "sf1_exp_02", .at = 0.28, .rate = 1.12, .db = -3, .len = 0.82, .out = 0.34 },
        }),

        .cassiopeia_q => skill(-18, 0.16, 0.24, &.{
            .{ .clip = "stm_03", .rate = 1.32, .hp = 700, .len = 0.36, .out = 0.14 },
            .{ .clip = "ws_bubble_03", .at = 0.04, .rate = 1.22, .db = -2, .len = 0.34, .out = 0.12 },
            .{ .clip = "ws_slime_02", .at = 0.08, .rate = 1.14, .db = -3, .len = 0.34, .out = 0.12 },
        }),
        .cassiopeia_w => skill(-19, 0.20, 0.20, &.{
            .{ .clip = "cr1_spit_01", .rate = 0.96, .len = 0.44, .out = 0.14 },
            .{ .clip = "stm_01", .at = 0.04, .rate = 0.86, .lp = 4400, .db = -2, .len = 0.56, .out = 0.22 },
            .{ .clip = "md_03", .at = 0.08, .rate = 0.92, .db = -4, .len = 0.34, .out = 0.14 },
        }),
        .cassiopeia_e => skill(-19, 0.12, 0.22, &.{
            .{ .clip = "cr1_spit_01", .rate = 1.54, .hp = 800, .len = 0.20, .out = 0.06 },
            .{ .clip = "rp2_bite_02", .at = 0.04, .rate = 1.48, .db = -2, .len = 0.22, .out = 0.08 },
            .{ .clip = "swh_07", .at = 0.01, .rate = 1.62, .db = -6, .len = 0.12, .out = 0.04 },
        }),
        .cassiopeia_r => ult(-13, 0.28, 0.34, &.{
            .{ .clip = "cr1_scream_01", .rate = 1.12, .rate_end = 0.72, .hp = 520, .len = 0.92, .out = 0.30 },
            .{ .clip = "bfh1_rock_breaking_01", .at = 0.08, .rate = 0.82, .db = 0, .len = 0.94, .out = 0.32 },
            .{ .clip = "stm_02", .at = 0.02, .rate = 0.92, .hp = 900, .db = -4, .len = 0.88, .out = 0.32 },
            .{ .clip = "rpg_stones_02", .at = 0.16, .rate = 0.84, .db = -4, .len = 0.72, .out = 0.28 },
        }),

        .heimerdinger_q => skill(-19, 0.14, 0.20, &.{
            .{ .clip = "mw_metal_hit_01", .rate = 1.32, .len = 0.22, .out = 0.06 },
            .{ .clip = "loop_machine_02", .at = 0.04, .rate = 1.24, .rate_end = 1.52, .db = -2, .len = 0.42, .out = 0.14 },
            .{ .clip = "krpg_latch", .at = 0.10, .rate = 1.42, .db = -4, .len = 0.20, .out = 0.08 },
        }),
        .heimerdinger_w => skill(-18, 0.16, 0.28, &.{
            .{ .clip = "sf1_shoot_02", .rate = 1.28, .len = 0.18, .out = 0.06 },
            .{ .clip = "sf1_rocket_01", .at = 0.03, .rate = 1.48, .hp = 450, .db = -2, .len = 0.46, .out = 0.16 },
            .{ .clip = "bg_fw_01", .at = 0.09, .rate = 1.52, .hp = 700, .db = -3, .len = 0.38, .out = 0.14 },
            .{ .clip = "sf1_shoot_02", .at = 0.15, .rate = 1.42, .db = -4, .len = 0.18, .out = 0.06 },
        }),
        .heimerdinger_e => skill(-18, 0.16, 0.26, &.{
            .{ .clip = "mw_spring_01", .rate = 1.38, .len = 0.26, .out = 0.08 },
            .{ .clip = "elc_hit", .at = 0.08, .rate = 1.32, .db = -1, .len = 0.36, .out = 0.14 },
            .{ .clip = "bg_bang_01", .at = 0.10, .rate = 1.28, .hp = 320, .db = -3, .len = 0.36, .out = 0.14 },
        }),
        .heimerdinger_r => ult(-14, 0.24, 0.30, &.{
            .{ .clip = "shd_08", .rate = 1.12, .rate_end = 1.58, .len = 0.88, .out = 0.30 },
            .{ .clip = "loop_machine_02", .at = 0.04, .rate = 1.04, .rate_end = 1.62, .db = -2, .len = 0.68, .out = 0.22 },
            .{ .clip = "elc_turbo", .at = 0.12, .rate = 1.18, .hp = 600, .db = -3, .len = 0.88, .out = 0.34 },
            .{ .clip = "p1_bell_02", .at = 0.24, .rate = 1.46, .db = -5, .len = 0.46, .out = 0.18 },
        }),

        .kennen_q => skill(-19, 0.14, 0.24, &.{
            .{ .clip = "swh_05", .rate = 1.68, .hp = 700, .len = 0.16, .out = 0.05 },
            .{ .clip = "elc_crackle", .at = 0.02, .rate = 1.48, .hp = 1100, .db = -2, .len = 0.32, .out = 0.10 },
            .{ .clip = "spl_elec_01", .at = 0.04, .rate = 1.56, .db = -4, .len = 0.28, .out = 0.10 },
        }),
        .kennen_w => skill(-18, 0.18, 0.30, &.{
            .{ .clip = "spl_elec_01", .rate = 1.34, .hp = 500, .len = 0.42, .out = 0.14 },
            .{ .clip = "elc_ground", .at = 0.02, .rate = 1.22, .db = -1, .len = 0.28, .out = 0.10 },
            .{ .clip = "elc_crackle", .at = 0.06, .rate = 1.44, .db = -4, .len = 0.36, .out = 0.14 },
        }),
        .kennen_e => skill(-19, 0.16, 0.24, &.{
            .{ .clip = "elc_turbo", .rate = 1.42, .rate_end = 1.78, .hp = 600, .len = 0.46, .out = 0.16 },
            .{ .clip = "elc_snap", .at = 0.03, .rate = 1.38, .hp = 1200, .db = -3, .len = 0.42, .out = 0.16 },
            .{ .clip = "sfx100v2_air_02", .at = 0.02, .rate = 1.48, .db = -6, .len = 0.36, .out = 0.14 },
        }),
        .kennen_r => ult(-12, 0.28, 0.38, &.{
            .{ .clip = "elc_boom", .rate = 1.04, .len = 0.96, .out = 0.34 },
            .{ .clip = "spl_elec_01", .at = 0.03, .rate = 1.06, .rate_end = 1.38, .db = 0, .len = 1.12, .out = 0.38 },
            .{ .clip = "sfx100v2_thunder_01", .at = 0.06, .rate = 1.32, .db = -2, .len = 1.14, .out = 0.42 },
            .{ .clip = "elc_crackle", .at = 0.18, .rate = 1.24, .hp = 1400, .db = -3, .len = 0.56, .out = 0.22 },
        }),

        .lissandra_q => skill(-18, 0.18, 0.26, &.{
            .{ .clip = "bfh1_glass_brk_02", .rate = 1.22, .len = 0.34, .out = 0.10 },
            .{ .clip = "ice_spell", .at = 0.03, .rate = 0.88, .db = -2, .len = 0.44, .out = 0.16 },
            .{ .clip = "wep_clash_01", .at = 0.06, .rate = 1.42, .hp = 1200, .db = -6, .len = 0.28, .out = 0.10 },
        }),
        .lissandra_w => skill(-17, 0.22, 0.28, &.{
            .{ .clip = "frz_freeze", .rate = 1.14, .len = 0.46, .out = 0.16 },
            .{ .clip = "bfh1_glass_breaking_06", .at = 0.02, .rate = 1.06, .db = -2, .len = 0.44, .out = 0.16 },
            .{ .clip = "p1_dishes_03", .at = 0.06, .rate = 0.88, .db = -5, .len = 0.36, .out = 0.14 },
        }),
        .lissandra_e => skill(-19, 0.22, 0.20, &.{
            .{ .clip = "ice_coldsnap", .rate = 0.92, .rate_end = 1.18, .lp = 4600, .len = 0.52, .out = 0.18 },
            .{ .clip = "rp2_shade_02", .at = 0.04, .rate = 0.96, .lp = 2600, .db = -3, .len = 0.48, .out = 0.18 },
            .{ .clip = "bfh1_rock_falling_08", .at = 0.08, .rate = 1.18, .db = -5, .len = 0.34, .out = 0.12 },
        }),
        .lissandra_r => ult(-12, 0.32, 0.36, &.{
            .{ .clip = "frz_freeze", .rate = 0.72, .len = 1.18, .out = 0.40 },
            .{ .clip = "bfh1_glass_breaking_01", .at = 0.04, .rate = 0.74, .db = 0, .len = 0.86, .out = 0.30 },
            .{ .clip = "p1_gong_02", .at = 0.06, .rate = 0.62, .db = -2, .len = 1.12, .out = 0.42 },
            .{ .clip = "ghs_breath", .at = 0.10, .from = 0.20, .rate = 0.74, .lp = 2400, .db = -4, .len = 1.05, .out = 0.38 },
        }),

        .lux_q => skill(-19, 0.20, 0.14, &.{
            .{ .clip = "shd_06", .rate = 1.38, .hp = 500, .len = 0.42, .out = 0.16 },
            .{ .clip = "chm_03", .at = 0.02, .rate = 1.48, .db = -2, .len = 0.40, .out = 0.16 },
            .{ .clip = "rpg_gem_01", .at = 0.06, .rate = 1.54, .db = -5, .len = 0.26, .out = 0.10 },
        }),
        .lux_w => skill(-20, 0.20, 0.12, &.{
            .{ .clip = "swh_02", .rate = 1.34, .hp = 600, .len = 0.18, .out = 0.06 },
            .{ .clip = "shd_04", .at = 0.02, .rate = 1.42, .hp = 400, .db = -2, .len = 0.44, .out = 0.18 },
            .{ .clip = "p1_glass_02", .at = 0.06, .rate = 1.36, .db = -4, .len = 0.34, .out = 0.14 },
        }),
        .lux_e => skill(-18, 0.22, 0.20, &.{
            .{ .clip = "shd_05", .rate = 1.18, .rate_end = 1.44, .len = 0.50, .out = 0.18 },
            .{ .clip = "chm_04", .at = 0.04, .rate = 1.32, .db = -2, .len = 0.46, .out = 0.18 },
            .{ .clip = "sf1_exp_02", .at = 0.10, .rate = 1.38, .hp = 350, .db = -4, .len = 0.42, .out = 0.16 },
        }),
        .lux_r => ult(-12, 0.30, 0.34, &.{
            .{ .clip = "shd_07", .rate = 1.24, .rate_end = 1.82, .len = 0.46, .out = 0.08 },
            .{ .clip = "sf2_18a", .at = 0.16, .rate = 0.88, .rate_end = 0.68, .db = 1, .len = 1.06, .out = 0.36 },
            .{ .clip = "chm_01", .at = 0.16, .rate = 1.12, .db = -2, .len = 1.02, .out = 0.40 },
            .{ .clip = "spl_elec_02", .at = 0.18, .rate = 1.16, .db = -3, .len = 0.96, .out = 0.36 },
        }),

        .malzahar_q => skill(-18, 0.22, 0.24, &.{
            .{ .clip = "ghs_breath", .rate = 1.18, .len = 0.46, .out = 0.16 },
            .{ .clip = "cr1_alien_01", .at = 0.04, .rate = 1.14, .db = -2, .len = 0.44, .out = 0.16 },
            .{ .clip = "sf2_12a", .at = 0.08, .rate = 1.26, .db = -4, .len = 0.34, .out = 0.14 },
        }),
        .malzahar_w => skill(-19, 0.16, 0.20, &.{
            .{ .clip = "cr2_bug_01", .rate = 1.28, .len = 0.28, .out = 0.08 },
            .{ .clip = "cr2_bug_02", .at = 0.09, .rate = 1.44, .db = -2, .len = 0.26, .out = 0.08 },
            .{ .clip = "cr1_alien_03", .at = 0.04, .rate = 1.22, .db = -4, .len = 0.32, .out = 0.12 },
        }),
        .malzahar_e => skill(-19, 0.20, 0.20, &.{
            .{ .clip = "cr1_weird_01", .rate = 1.26, .rate_end = 0.94, .len = 0.44, .out = 0.16 },
            .{ .clip = "loop_weird_01", .at = 0.03, .rate = 1.18, .hp = 500, .db = -3, .len = 0.44, .out = 0.18 },
            .{ .clip = "cr2_alien_04", .at = 0.06, .rate = 1.12, .db = -5, .len = 0.38, .out = 0.14 },
        }),
        .malzahar_r => ult(-13, 0.30, 0.34, &.{
            .{ .clip = "sf2_16a", .rate = 0.84, .rate_end = 1.16, .len = 1.16, .out = 0.38 },
            .{ .clip = "cr1_alien_02", .at = 0.04, .rate = 0.88, .db = -1, .len = 0.96, .out = 0.32 },
            .{ .clip = "sf2_18a", .at = 0.06, .rate = 0.78, .lp = 3600, .db = -2, .len = 1.08, .out = 0.38 },
            .{ .clip = "elc_snap", .at = 0.02, .rate = 0.72, .lp = 2400, .db = -5, .len = 1.02, .out = 0.38 },
        }),

        .neeko_q => skill(-19, 0.16, 0.18, &.{
            .{ .clip = "p1_plop_02", .rate = 1.24, .len = 0.26, .out = 0.08 },
            .{ .clip = "heal_restore", .at = 0.06, .rate = 1.34, .db = -2, .len = 0.38, .out = 0.14 },
            .{ .clip = "kjng_steel_03", .at = 0.08, .rate = 1.44, .db = -5, .len = 0.34, .out = 0.14 },
        }),
        .neeko_w => skill(-20, 0.16, 0.12, &.{
            .{ .clip = "cr1_cute_02", .rate = 1.28, .hp = 500, .len = 0.28, .out = 0.10 },
            .{ .clip = "shd_05", .at = 0.03, .rate = 1.56, .db = -3, .len = 0.32, .out = 0.12 },
            .{ .clip = "krpg_cloth", .at = 0.02, .rate = 1.38, .db = -5, .len = 0.24, .out = 0.08 },
        }),
        .neeko_e => skill(-18, 0.18, 0.22, &.{
            .{ .clip = "bat_swish_02", .rate = 1.26, .rate_end = 1.56, .len = 0.32, .out = 0.10 },
            .{ .clip = "mw_wood_cracking_02", .at = 0.04, .rate = 1.32, .db = -3, .len = 0.26, .out = 0.08 },
            .{ .clip = "rpg_spell_02", .at = 0.06, .rate = 1.22, .db = -2, .len = 0.40, .out = 0.16 },
        }),
        .neeko_r => ult(-13, 0.28, 0.30, &.{
            .{ .clip = "sf1_tp_02", .rate = 1.18, .rate_end = 1.62, .rev = true, .len = 0.42, .in = 0.06, .out = 0.06 },
            .{ .clip = "p1_gong_02", .at = 0.18, .rate = 1.08, .db = 1, .len = 0.72, .out = 0.26 },
            .{ .clip = "shd_07", .at = 0.20, .rate = 1.12, .db = -1, .len = 0.94, .out = 0.36 },
            .{ .clip = "p1_bell_03", .at = 0.22, .rate = 1.24, .db = -4, .len = 0.92, .out = 0.36 },
        }),

        .ryze_q => skill(-18, 0.14, 0.24, &.{
            .{ .clip = "sf1_shoot_01", .rate = 1.36, .len = 0.22, .out = 0.06 },
            .{ .clip = "rp2_spell", .at = 0.02, .rate = 1.48, .hp = 450, .db = -2, .len = 0.34, .out = 0.12 },
            .{ .clip = "elc_crackle", .at = 0.03, .rate = 1.34, .hp = 1200, .db = -5, .len = 0.28, .out = 0.10 },
        }),
        .ryze_w => skill(-18, 0.18, 0.26, &.{
            .{ .clip = "p1_glass_04", .rate = 1.18, .len = 0.36, .out = 0.12 },
            .{ .clip = "shd_01", .at = 0.02, .rate = 1.24, .db = -2, .len = 0.40, .out = 0.14 },
            .{ .clip = "rpg_book_02", .at = 0.04, .rate = 1.32, .hp = 700, .db = -5, .len = 0.28, .out = 0.10 },
        }),
        .ryze_e => skill(-19, 0.16, 0.20, &.{
            .{ .clip = "rp2_magic", .rate = 1.42, .len = 0.36, .out = 0.12 },
            .{ .clip = "elc_tp", .at = 0.02, .rate = 1.28, .db = -3, .len = 0.30, .out = 0.10 },
            .{ .clip = "rpg_gem_03", .at = 0.05, .rate = 1.48, .db = -6, .len = 0.24, .out = 0.08 },
        }),
        .ryze_r => ult(-13, 0.30, 0.28, &.{
            .{ .clip = "spl_tp", .rate = 0.78, .rate_end = 1.42, .len = 1.12, .out = 0.36 },
            .{ .clip = "rp2_spell", .at = 0.06, .rate = 0.92, .db = -2, .len = 1.06, .out = 0.38 },
            .{ .clip = "p1_gong_01", .at = 0.14, .rate = 0.88, .db = -3, .len = 0.98, .out = 0.38 },
            .{ .clip = "elc_turbo", .at = 0.04, .rate = 0.96, .lp = 2800, .db = -4, .len = 0.96, .out = 0.34 },
        }),

        .syndra_q => skill(-18, 0.20, 0.28, &.{
            .{ .clip = "sf2_08a", .rate = 0.86, .rate_end = 0.68, .len = 0.44, .out = 0.14 },
            .{ .clip = "p1_pot_02", .at = 0.02, .rate = 0.74, .lp = 1800, .db = -2, .len = 0.38, .out = 0.14 },
            .{ .clip = "rp2_shade_01", .at = 0.04, .rate = 0.96, .db = -5, .len = 0.40, .out = 0.14 },
        }),
        .syndra_w => skill(-18, 0.20, 0.26, &.{
            .{ .clip = "sf2_01a", .rate = 0.92, .rev = true, .len = 0.26, .in = 0.06, .out = 0.06 },
            .{ .clip = "bfh1_hit_06", .at = 0.10, .rate = 0.80, .db = 0, .len = 0.38, .out = 0.14 },
            .{ .clip = "shd_09", .at = 0.08, .rate = 0.88, .lp = 2800, .db = -4, .len = 0.42, .out = 0.16 },
        }),
        .syndra_e => skill(-17, 0.22, 0.32, &.{
            .{ .clip = "p1_slam_02", .rate = 0.86, .len = 0.42, .out = 0.14 },
            .{ .clip = "shd_03", .at = 0.02, .rate = 0.92, .rate_end = 1.34, .db = -2, .len = 0.46, .out = 0.16 },
            .{ .clip = "sfx100v2_air_02", .at = 0.03, .rate = 0.94, .hp = 350, .db = -4, .len = 0.44, .out = 0.16 },
        }),
        .syndra_r => ult(-12, 0.30, 0.38, &.{
            .{ .clip = "sf2_08a", .rate = 1.12, .len = 0.38, .out = 0.10 },
            .{ .clip = "sf2_12a", .at = 0.12, .rate = 1.24, .db = 0, .len = 0.36, .out = 0.10 },
            .{ .clip = "sf2_20a", .at = 0.24, .rate = 1.36, .db = 1, .len = 0.34, .out = 0.10 },
            .{ .clip = "elc_boom", .at = 0.28, .rate = 0.78, .db = 0, .len = 0.96, .out = 0.36 },
        }),

        else => null,
    };
}
