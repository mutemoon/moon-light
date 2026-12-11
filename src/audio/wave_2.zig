const cues = @import("cues.zig");
const hc = @import("hero_cues.zig");
const Cue = cues.Cue;
const Sound = cues.Sound;
const skill = hc.skill;
const ult = hc.ult;

pub fn def(c: Cue) ?Sound {
    return switch (c) {
        .ashe_q => skill(-19, 0.14, 0.14, &.{
            .{ .clip = "bat_bow", .rate = 1.32, .hp = 500, .len = 0.26 },
            .{ .clip = "ice_spell", .at = 0.02, .rate = 1.45, .rate_end = 1.78, .hp = 900, .db = -3, .len = 0.34, .out = 0.14 },
            .{ .clip = "wep_arrow_01", .at = 0.06, .rate = 1.55, .hp = 1100, .db = -4, .len = 0.22 },
            .{ .clip = "rpg_gem_02", .at = 0.09, .rate = 1.62, .db = -6, .len = 0.20 },
        }),
        .ashe_w => skill(-18, 0.16, 0.18, &.{
            .{ .clip = "bat_bow", .rate = 1.08, .hp = 350, .len = 0.30 },
            .{ .clip = "wep_arrow_02", .at = 0.02, .rate = 1.35, .rate_end = 1.05, .hp = 800, .db = -2, .len = 0.36, .out = 0.12 },
            .{ .clip = "ice_coldsnap", .at = 0.04, .rate = 1.28, .hp = 1000, .db = -4, .len = 0.40, .out = 0.18 },
            .{ .clip = "bat_swish_04", .at = 0.07, .rate = 1.48, .db = -5, .len = 0.24 },
        }),
        .ashe_e => skill(-20, 0.22, 0.10, &.{
            .{ .clip = "sfx100v2_air_02", .rate = 1.18, .rate_end = 1.55, .hp = 600, .lp = 5200, .len = 0.48, .in = 0.04, .out = 0.22 },
            .{ .clip = "chm_03", .at = 0.03, .rate = 1.52, .rate_end = 1.78, .hp = 1200, .db = -4, .len = 0.42, .out = 0.20 },
            .{ .clip = "p1_glass_03", .at = 0.06, .rate = 1.38, .db = -7, .len = 0.30, .out = 0.14 },
        }),
        .ashe_r => ult(-13, 0.30, 0.24, &.{
            .{ .clip = "frz_freeze", .rate = 0.78, .rate_end = 1.08, .hp = 220, .len = 1.05, .out = 0.38 },
            .{ .clip = "bat_bow", .at = 0.02, .rate = 0.68, .lp = 3800, .db = 1, .len = 0.52, .out = 0.18 },
            .{ .clip = "bfh1_glass_breaking_06", .at = 0.08, .rate = 0.84, .hp = 700, .db = -2, .len = 0.82, .out = 0.30 },
            .{ .clip = "ice_coldsnap", .at = 0.14, .rate = 0.72, .hp = 450, .db = -3, .len = 1.08, .out = 0.45 },
        }),

        .caitlyn_q => skill(-18, 0.14, 0.26, &.{
            .{ .clip = "gun2_sks", .rate = 1.08, .lp = 6800, .len = 0.42, .out = 0.14 },
            .{ .clip = "mw_metal_sheet", .at = 0.03, .rate = 1.38, .rate_end = 0.92, .hp = 900, .db = -5, .len = 0.32, .out = 0.12 },
            .{ .clip = "swh_04", .at = 0.05, .rate = 1.65, .hp = 800, .db = -6, .len = 0.22 },
        }),
        .caitlyn_w => skill(-20, 0.10, 0.18, &.{
            .{ .clip = "mw_spring_01", .rate = 1.35, .hp = 600, .len = 0.28, .out = 0.10 },
            .{ .clip = "krpg_latch", .at = 0.04, .rate = 1.22, .db = 1, .len = 0.22 },
            .{ .clip = "p1_metal_02", .at = 0.08, .rate = 1.45, .hp = 1200, .db = -5, .len = 0.20 },
        }),
        .caitlyn_e => skill(-19, 0.12, 0.20, &.{
            .{ .clip = "bg_shot_02", .rate = 1.18, .lp = 5200, .len = 0.28, .out = 0.10 },
            .{ .clip = "krpg_cloth", .at = 0.02, .rate = 1.52, .hp = 500, .db = -2, .len = 0.34, .out = 0.14 },
            .{ .clip = "bat_swish_02", .at = 0.05, .rate = 1.32, .rate_end = 0.88, .db = -4, .len = 0.28 },
        }),
        .caitlyn_r => ult(-12, 0.30, 0.34, &.{
            .{ .clip = "shd_07", .rate = 0.92, .rate_end = 1.48, .hp = 900, .db = -4, .len = 0.32, .in = 0.04, .out = 0.04 },
            .{ .clip = "krpg_latch", .at = 0.22, .rate = 0.88, .db = -3, .len = 0.20 },
            .{ .clip = "gun2_mosin", .at = 0.26, .rate = 0.82, .lp = 7200, .db = 2, .len = 0.95, .out = 0.35 },
            .{ .clip = "rp2_metal_ring", .at = 0.30, .rate = 1.12, .hp = 1400, .db = -6, .len = 0.58, .out = 0.26 },
        }),

        .corki_q => skill(-18, 0.16, 0.28, &.{
            .{ .clip = "swh_03", .rate = 1.12, .rate_end = 0.72, .lp = 2800, .db = -4, .len = 0.22 },
            .{ .clip = "bg_bang_02", .at = 0.08, .rate = 1.18, .lp = 5800, .db = 1, .len = 0.44, .out = 0.18 },
            .{ .clip = "rpg_spell_fire_01", .at = 0.10, .rate = 1.35, .hp = 700, .db = -3, .len = 0.36, .out = 0.16 },
        }),
        .corki_w => skill(-18, 0.14, 0.26, &.{
            .{ .clip = "loop_machine_02", .rate = 1.15, .rate_end = 1.62, .hp = 180, .lp = 3600, .len = 0.54, .out = 0.18 },
            .{ .clip = "rpg_spell_fire_03", .at = 0.04, .rate = 1.22, .hp = 350, .db = -2, .len = 0.56, .out = 0.24 },
            .{ .clip = "stm_02", .at = 0.06, .rate = 1.30, .hp = 1100, .db = -6, .len = 0.44, .out = 0.20 },
        }),
        .corki_e => skill(-18, 0.12, 0.30, &.{
            .{ .clip = "loop_machine_02", .rate = 1.75, .hp = 300, .lp = 4800, .db = -2, .len = 0.46, .out = 0.14 },
            .{ .clip = "bg_shot_01", .rate = 1.55, .hp = 400, .len = 0.22 },
            .{ .clip = "bg_shot_02", .at = 0.10, .rate = 1.68, .hp = 450, .db = -1, .len = 0.22 },
            .{ .clip = "bg_shot_01", .at = 0.21, .rate = 1.62, .hp = 450, .db = -2, .len = 0.24, .out = 0.08 },
        }),
        .corki_r => ult(-13, 0.26, 0.38, &.{
            .{ .clip = "sf1_rocket_01", .rate = 1.12, .rate_end = 1.55, .lp = 4200, .len = 0.72, .out = 0.22 },
            .{ .clip = "bg_bang_03", .at = 0.16, .rate = 0.76, .lp = 5200, .db = 2, .len = 0.82, .out = 0.30 },
            .{ .clip = "rpg_spell_fire_06", .at = 0.20, .rate = 0.88, .hp = 400, .db = -3, .len = 0.78, .out = 0.34 },
            .{ .clip = "sf1_exp_02", .at = 0.18, .rate = 0.92, .lp = 2600, .db = -2, .len = 0.86, .out = 0.38 },
        }),

        .draven_q => skill(-18, 0.12, 0.26, &.{
            .{ .clip = "loop_saw", .rate = 0.92, .rate_end = 1.42, .hp = 400, .lp = 5600, .len = 0.44, .out = 0.16 },
            .{ .clip = "wep_unsheathe_02", .at = 0.02, .rate = 1.35, .hp = 700, .db = -2, .len = 0.28, .out = 0.10 },
            .{ .clip = "rp2_metal_ring", .at = 0.06, .rate = 1.38, .hp = 1100, .db = -5, .len = 0.32, .out = 0.14 },
        }),
        .draven_w => skill(-19, 0.10, 0.28, &.{
            .{ .clip = "cr2_stomp", .rate = 1.22, .lp = 1800, .db = 1, .len = 0.26 },
            .{ .clip = "swh_05", .at = 0.02, .rate = 1.18, .rate_end = 1.68, .hp = 350, .db = -2, .len = 0.24 },
            .{ .clip = "rpg_blade_03", .at = 0.05, .rate = 1.45, .hp = 1000, .db = -5, .len = 0.24, .out = 0.10 },
        }),
        .draven_e => skill(-17, 0.16, 0.34, &.{
            .{ .clip = "swd_slash_05", .rate = 0.86, .hp = 300, .len = 0.42, .out = 0.14 },
            .{ .clip = "krpg_chop", .at = 0.05, .rate = 0.88, .db = 1, .len = 0.24 },
            .{ .clip = "loop_saw", .at = 0.04, .from = 0.35, .rate = 1.22, .rate_end = 0.85, .hp = 600, .db = -4, .len = 0.38, .out = 0.16 },
        }),
        .draven_r => ult(-12, 0.26, 0.40, &.{
            .{ .clip = "loop_saw", .rate = 0.68, .rate_end = 1.18, .hp = 250, .lp = 5200, .db = 1, .len = 1.08, .out = 0.36 },
            .{ .clip = "wep_scrape_01", .at = 0.04, .rate = 0.85, .rate_end = 1.25, .hp = 800, .db = -3, .len = 0.92, .out = 0.34 },
            .{ .clip = "swd_clash_04", .at = 0.02, .rate = 0.72, .lp = 4400, .db = -1, .len = 0.75, .out = 0.26 },
            .{ .clip = "bfh1_hit_07", .at = 0.08, .rate = 0.65, .lp = 2200, .db = -2, .len = 0.42, .out = 0.16 },
        }),

        .ezreal_q => skill(-19, 0.14, 0.16, &.{
            .{ .clip = "sf1_shoot_01", .rate = 1.28, .hp = 400, .len = 0.22 },
            .{ .clip = "chm_01", .at = 0.01, .rate = 1.58, .hp = 700, .db = -2, .len = 0.28, .out = 0.12 },
            .{ .clip = "swh_02", .at = 0.03, .rate = 1.55, .hp = 350, .db = -6, .len = 0.20 },
        }),
        .ezreal_w => skill(-20, 0.18, 0.12, &.{
            .{ .clip = "shd_08", .rate = 1.18, .rate_end = 1.42, .hp = 600, .len = 0.40, .out = 0.16 },
            .{ .clip = "spl_tp", .at = 0.03, .rate = 1.32, .hp = 800, .db = -3, .len = 0.36, .out = 0.14 },
            .{ .clip = "rpg_gem_03", .at = 0.08, .rate = 1.45, .db = -5, .len = 0.24, .out = 0.10 },
        }),
        .ezreal_e => skill(-19, 0.18, 0.16, &.{
            .{ .clip = "sf1_tp_02", .rate = 1.22, .rate_end = 1.65, .hp = 350, .len = 0.34, .out = 0.12 },
            .{ .clip = "spl_tp", .rate = 1.48, .rev = true, .hp = 180, .db = -4, .len = 0.24, .in = 0.05, .out = 0.03 },
            .{ .clip = "sf1_shoot_02", .at = 0.09, .rate = 1.18, .hp = 900, .db = -3, .len = 0.20 },
        }),
        .ezreal_r => ult(-13, 0.28, 0.24, &.{
            .{ .clip = "shd_06", .rate = 1.15, .rate_end = 1.72, .hp = 450, .db = -3, .len = 0.42, .in = 0.06, .out = 0.06 },
            .{ .clip = "sf2_06", .at = 0.22, .rate = 0.92, .rate_end = 0.68, .hp = 250, .db = 1, .len = 0.98, .out = 0.36 },
            .{ .clip = "sf1_tp_02", .at = 0.24, .rate = 0.88, .hp = 500, .db = -2, .len = 0.96, .out = 0.40 },
            .{ .clip = "chm_04", .at = 0.28, .rate = 1.12, .hp = 900, .db = -5, .len = 0.82, .out = 0.36 },
        }),

        .graves_q => skill(-17, 0.16, 0.34, &.{
            .{ .clip = "gun2_shotty", .rate = 1.08, .lp = 4800, .len = 0.34, .out = 0.12 },
            .{ .clip = "gun_powder", .at = 0.05, .rate = 1.18, .hp = 350, .lp = 4200, .db = -2, .len = 0.46, .out = 0.16 },
            .{ .clip = "bg_bang_01", .at = 0.18, .rate = 1.12, .lp = 4600, .db = -1, .len = 0.36, .out = 0.14 },
        }),
        .graves_w => skill(-19, 0.18, 0.20, &.{
            .{ .clip = "p1_pot_01", .rate = 1.22, .lp = 2400, .db = -2, .len = 0.24 },
            .{ .clip = "stm_01", .at = 0.05, .rate = 0.92, .rate_end = 0.72, .hp = 500, .lp = 4400, .len = 0.54, .out = 0.24 },
            .{ .clip = "gun_powder", .at = 0.04, .from = 0.30, .rate = 0.88, .lp = 2800, .db = -4, .len = 0.38, .out = 0.16 },
        }),
        .graves_e => skill(-19, 0.10, 0.26, &.{
            .{ .clip = "bat_swish_03", .rate = 1.12, .lp = 2600, .db = -2, .len = 0.28, .out = 0.10 },
            .{ .clip = "mw_metal_hit_03", .at = 0.04, .rate = 1.25, .hp = 500, .db = 1, .len = 0.22 },
            .{ .clip = "mw_metal_hit_01", .at = 0.12, .rate = 1.08, .hp = 400, .db = 0, .len = 0.20 },
        }),
        .graves_r => ult(-12, 0.28, 0.42, &.{
            .{ .clip = "gun2_shotty", .rate = 0.68, .lp = 3800, .db = 2, .len = 0.62, .out = 0.22 },
            .{ .clip = "bg_cannon_03", .at = 0.04, .rate = 0.78, .lp = 4600, .db = 1, .len = 0.84, .out = 0.32 },
            .{ .clip = "sf1_exp_01", .at = 0.10, .rate = 0.95, .lp = 2200, .db = -2, .len = 0.95, .out = 0.40 },
            .{ .clip = "bfh1_rock_breaking_03", .at = 0.14, .rate = 0.82, .hp = 600, .db = -4, .len = 0.44, .out = 0.18 },
        }),

        .jhin_q => skill(-19, 0.18, 0.20, &.{
            .{ .clip = "kjng_pizz_01", .rate = 1.18, .hp = 300, .len = 0.32, .out = 0.12 },
            .{ .clip = "p1_metal_07", .at = 0.04, .rate = 1.42, .hp = 500, .db = -2, .len = 0.28, .out = 0.10 },
            .{ .clip = "bg_shot_01", .at = 0.12, .rate = 1.35, .lp = 4800, .db = -3, .len = 0.26, .out = 0.10 },
            .{ .clip = "kjng_pizz_02", .at = 0.16, .rate = 1.48, .hp = 400, .db = -4, .len = 0.26, .out = 0.10 },
        }),
        .jhin_w => skill(-17, 0.22, 0.28, &.{
            .{ .clip = "kjng_pizz_02", .rate = 1.35, .hp = 350, .db = -3, .len = 0.28, .out = 0.10 },
            .{ .clip = "gun_magnum", .at = 0.08, .rate = 1.18, .lp = 6200, .db = 2, .len = 0.50, .out = 0.20 },
            .{ .clip = "p1_bell_01", .at = 0.10, .rate = 1.28, .hp = 1000, .db = -6, .len = 0.48, .out = 0.22 },
        }),
        .jhin_e => skill(-20, 0.20, 0.14, &.{
            .{ .clip = "kjng_pizz_03", .rate = 0.88, .lp = 3200, .len = 0.46, .out = 0.18 },
            .{ .clip = "p1_glass_01", .at = 0.04, .rate = 1.12, .hp = 900, .db = -4, .len = 0.34, .out = 0.14 },
            .{ .clip = "krpg_latch", .at = 0.02, .rate = 1.48, .hp = 1000, .db = -6, .len = 0.20 },
        }),
        .jhin_r => ult(-12, 0.34, 0.30, &.{
            .{ .clip = "bg_cannon_02", .rate = 0.92, .lp = 5800, .db = 1, .len = 0.62, .out = 0.20 },
            .{ .clip = "hrn_01", .at = 0.04, .rate = 0.88, .lp = 3600, .db = -2, .len = 1.18, .in = 0.06, .out = 0.45 },
            .{ .clip = "gun_magnum", .at = 0.18, .rate = 0.72, .lp = 5000, .db = 2, .len = 1.02, .out = 0.38 },
            .{ .clip = "p1_gong_01", .at = 0.38, .rate = 1.12, .hp = 400, .db = -3, .len = 0.32, .out = 0.12 },
        }),

        .jinx_q => skill(-20, 0.10, 0.22, &.{
            .{ .clip = "mw_metal_hit_02", .rate = 1.45, .hp = 500, .len = 0.22 },
            .{ .clip = "p1_spring_03", .at = 0.03, .rate = 1.42, .hp = 700, .db = -2, .len = 0.26, .out = 0.10 },
            .{ .clip = "loop_machine_02", .at = 0.06, .rate = 1.48, .rate_end = 1.88, .hp = 450, .db = -4, .len = 0.24, .out = 0.10 },
        }),
        .jinx_w => skill(-18, 0.16, 0.28, &.{
            .{ .clip = "spl_elec_01", .rate = 1.45, .rate_end = 1.85, .hp = 600, .db = -4, .len = 0.22, .out = 0.06 },
            .{ .clip = "elc_snap", .at = 0.08, .rate = 1.22, .rate_end = 0.88, .db = 1, .len = 0.46, .out = 0.16 },
            .{ .clip = "elc_crackle", .at = 0.10, .rate = 1.35, .hp = 1400, .db = -4, .len = 0.34, .out = 0.14 },
        }),
        .jinx_e => skill(-19, 0.14, 0.24, &.{
            .{ .clip = "rp2_bite_02", .rate = 1.32, .hp = 500, .len = 0.24 },
            .{ .clip = "mw_metal_hit_01", .at = 0.06, .rate = 1.55, .hp = 800, .db = -2, .len = 0.22 },
            .{ .clip = "bg_fw_01", .at = 0.10, .rate = 1.38, .hp = 600, .db = -4, .len = 0.36, .out = 0.14 },
        }),
        .jinx_r => ult(-12, 0.28, 0.40, &.{
            .{ .clip = "bg_fw_02", .rate = 1.08, .rate_end = 1.45, .hp = 350, .len = 0.92, .out = 0.30 },
            .{ .clip = "sf1_rocket_01", .at = 0.04, .rate = 0.92, .rate_end = 1.32, .lp = 3800, .db = 1, .len = 0.88, .out = 0.30 },
            .{ .clip = "p1_explosion", .at = 0.24, .rate = 0.72, .lp = 5200, .db = 2, .len = 0.78, .out = 0.28 },
            .{ .clip = "bg_fw_01", .at = 0.30, .rate = 0.95, .hp = 700, .db = -3, .len = 0.88, .out = 0.36 },
        }),

        .kaisa_q => skill(-18, 0.16, 0.22, &.{
            .{ .clip = "sf2_20a", .rate = 1.35, .hp = 500, .len = 0.20 },
            .{ .clip = "sf2_04a", .at = 0.05, .rate = 1.48, .rate_end = 1.82, .hp = 600, .db = -1, .len = 0.26, .out = 0.10 },
            .{ .clip = "sf2_12a", .at = 0.10, .rate = 1.62, .rate_end = 1.22, .hp = 700, .db = -2, .len = 0.28, .out = 0.12 },
            .{ .clip = "cr1_alien_03", .at = 0.03, .rate = 1.42, .hp = 1000, .db = -6, .len = 0.26, .out = 0.10 },
        }),
        .kaisa_w => skill(-18, 0.20, 0.26, &.{
            .{ .clip = "cr1_alien_01", .rate = 1.18, .rate_end = 1.52, .hp = 350, .db = -2, .len = 0.36, .out = 0.12 },
            .{ .clip = "sf2_18a", .at = 0.03, .rate = 1.25, .rate_end = 0.82, .lp = 5800, .db = 1, .len = 0.48, .out = 0.18 },
            .{ .clip = "sf2_08a", .at = 0.06, .rate = 1.32, .hp = 800, .db = -4, .len = 0.38, .out = 0.16 },
        }),
        .kaisa_e => skill(-20, 0.18, 0.16, &.{
            .{ .clip = "elc_turbo", .rate = 0.95, .rate_end = 1.65, .hp = 400, .len = 0.46, .in = 0.04, .out = 0.16 },
            .{ .clip = "shd_09", .at = 0.02, .rate = 1.25, .rate_end = 1.60, .hp = 900, .db = -5, .len = 0.42, .out = 0.18 },
            .{ .clip = "cr2_alien_04", .at = 0.06, .rate = 1.35, .hp = 700, .db = -6, .len = 0.34, .out = 0.14 },
        }),
        .kaisa_r => ult(-13, 0.28, 0.30, &.{
            .{ .clip = "sf2_16a", .rate = 1.18, .rate_end = 1.78, .hp = 350, .db = -1, .len = 0.76, .out = 0.22 },
            .{ .clip = "sf1_tp_02", .at = 0.04, .rate = 0.92, .rate_end = 1.45, .lp = 4800, .db = 1, .len = 0.88, .out = 0.32 },
            .{ .clip = "shd_02", .at = 0.14, .rate = 0.98, .hp = 250, .len = 0.86, .out = 0.34 },
            .{ .clip = "cr1_alien_02", .at = 0.12, .rate = 0.85, .hp = 400, .db = -4, .len = 0.74, .out = 0.30 },
        }),

        .kalista_q => skill(-18, 0.18, 0.20, &.{
            .{ .clip = "wep_arrow_01", .rate = 0.86, .hp = 450, .db = 1, .len = 0.36, .out = 0.12 },
            .{ .clip = "rp2_shade_02", .at = 0.02, .rate = 1.35, .rate_end = 0.95, .hp = 600, .db = -3, .len = 0.40, .out = 0.16 },
            .{ .clip = "rp2_unsheathe_02", .at = 0.04, .rate = 1.28, .hp = 900, .db = -4, .len = 0.28, .out = 0.10 },
        }),
        .kalista_w => skill(-20, 0.24, 0.10, &.{
            .{ .clip = "ghs_breath", .rate = 1.18, .rate_end = 0.92, .hp = 450, .lp = 3400, .len = 0.52, .in = 0.05, .out = 0.24 },
            .{ .clip = "rp2_shade_01", .at = 0.04, .rate = 1.22, .hp = 500, .db = -3, .len = 0.44, .out = 0.20 },
            .{ .clip = "p1_bell_03", .at = 0.08, .rate = 1.38, .hp = 1400, .db = -7, .len = 0.36, .out = 0.18 },
        }),
        .kalista_e => skill(-17, 0.20, 0.30, &.{
            .{ .clip = "krpg_slice_02", .rate = 1.12, .rev = true, .hp = 500, .db = -2, .len = 0.22, .out = 0.03 },
            .{ .clip = "bfh1_breaking_02", .at = 0.08, .rate = 0.95, .db = 2, .len = 0.36, .out = 0.14 },
            .{ .clip = "rp2_shade_03", .at = 0.06, .rate = 1.18, .hp = 500, .db = -3, .len = 0.46, .out = 0.20 },
            .{ .clip = "wep_clash_04", .at = 0.09, .rate = 1.35, .hp = 1000, .db = -5, .len = 0.28, .out = 0.12 },
        }),
        .kalista_r => ult(-13, 0.32, 0.28, &.{
            .{ .clip = "ghs_breath", .from = 0.30, .rate = 0.75, .rate_end = 1.25, .hp = 250, .lp = 3800, .db = -1, .len = 0.92, .in = 0.06, .out = 0.32 },
            .{ .clip = "rp2_shade_03", .at = 0.06, .rate = 0.72, .hp = 300, .len = 0.98, .out = 0.38 },
            .{ .clip = "bfh1_hit_01", .at = 0.22, .rate = 0.68, .lp = 3200, .db = 2, .len = 0.68, .out = 0.26 },
            .{ .clip = "chn_03", .at = 0.08, .rate = 0.88, .hp = 900, .db = -5, .len = 0.84, .out = 0.34 },
        }),

        .lucian_q => skill(-18, 0.16, 0.24, &.{
            .{ .clip = "sf2_05a", .rate = 1.28, .rate_end = 1.02, .hp = 400, .db = 1, .len = 0.38, .out = 0.14 },
            .{ .clip = "gun_pistol", .at = 0.02, .rate = 1.32, .hp = 500, .lp = 6400, .db = -2, .len = 0.28, .out = 0.10 },
            .{ .clip = "rp2_magic", .at = 0.04, .rate = 1.42, .hp = 1400, .db = -5, .len = 0.34, .out = 0.16 },
        }),
        .lucian_w => skill(-19, 0.18, 0.18, &.{
            .{ .clip = "gun_pistol", .rate = 1.45, .hp = 600, .db = -2, .len = 0.22 },
            .{ .clip = "chm_02", .at = 0.03, .rate = 1.25, .hp = 500, .len = 0.40, .out = 0.16 },
            .{ .clip = "rpg_spell_fire_02", .at = 0.05, .rate = 1.48, .hp = 900, .db = -5, .len = 0.32, .out = 0.14 },
        }),
        .lucian_e => skill(-20, 0.12, 0.16, &.{
            .{ .clip = "swh_01", .rate = 1.28, .rate_end = 1.82, .hp = 500, .len = 0.20 },
            .{ .clip = "elc_snap", .at = 0.02, .rate = 1.55, .hp = 900, .db = -3, .len = 0.24, .out = 0.10 },
            .{ .clip = "krpg_draw_01", .at = 0.05, .rate = 1.52, .hp = 1100, .db = -5, .len = 0.22 },
        }),
        .lucian_r => ult(-13, 0.26, 0.34, &.{
            .{ .clip = "gun2_cz", .rate = 1.35, .hp = 350, .lp = 6400, .db = 1, .len = 0.36, .out = 0.10 },
            .{ .clip = "gun_pistol", .at = 0.18, .rate = 1.45, .hp = 400, .lp = 6500, .db = 1, .len = 0.38, .out = 0.12 },
            .{ .clip = "gun2_cz", .at = 0.38, .from = 0.25, .rate = 1.48, .hp = 400, .lp = 6600, .len = 0.46, .out = 0.20 },
            .{ .clip = "spl_elec_01", .at = 0.04, .rate = 1.18, .rate_end = 1.48, .hp = 240, .db = -3, .len = 0.90, .out = 0.36 },
        }),

        .missfortune_q => skill(-18, 0.14, 0.26, &.{
            .{ .clip = "bg_shot_01", .rate = 1.05, .lp = 5600, .db = 1, .len = 0.30, .out = 0.10 },
            .{ .clip = "bg_shot_02", .at = 0.12, .rate = 1.32, .hp = 500, .len = 0.28, .out = 0.10 },
            .{ .clip = "p1_metal_02", .at = 0.10, .rate = 1.68, .rate_end = 1.95, .hp = 1400, .db = -5, .len = 0.22 },
        }),
        .missfortune_w => skill(-20, 0.14, 0.14, &.{
            .{ .clip = "rpg_item_coins_02", .rate = 1.28, .hp = 900, .db = -2, .len = 0.32, .out = 0.12 },
            .{ .clip = "krpg_cloth", .at = 0.02, .rate = 1.35, .hp = 400, .db = -3, .len = 0.30, .out = 0.12 },
            .{ .clip = "swh_06", .at = 0.05, .rate = 1.38, .rate_end = 1.78, .hp = 700, .db = -3, .len = 0.22 },
        }),
        .missfortune_e => skill(-18, 0.18, 0.22, &.{
            .{ .clip = "bg_shot_02", .rate = 1.25, .hp = 400, .db = -2, .len = 0.24 },
            .{ .clip = "bfh1_rock_falling_09", .at = 0.06, .rate = 1.35, .hp = 700, .db = -1, .len = 0.52, .out = 0.20 },
            .{ .clip = "bfh1_glass_falling_03", .at = 0.12, .rate = 1.18, .hp = 1100, .lp = 5800, .db = -4, .len = 0.44, .out = 0.18 },
        }),
        .missfortune_r => ult(-12, 0.28, 0.40, &.{
            .{ .clip = "bg_cannon_01", .rate = 1.15, .lp = 5200, .db = 1, .len = 0.68, .out = 0.24 },
            .{ .clip = "bg_bang_01", .at = 0.16, .rate = 1.28, .hp = 250, .lp = 5600, .db = 1, .len = 0.64, .out = 0.24 },
            .{ .clip = "bg_bang_02", .at = 0.34, .rate = 1.22, .hp = 250, .lp = 5600, .len = 0.72, .out = 0.30 },
            .{ .clip = "gun_powder", .at = 0.06, .rate = 1.08, .hp = 400, .db = -3, .len = 1.08, .out = 0.42 },
        }),

        .nilah_q => skill(-18, 0.16, 0.22, &.{
            .{ .clip = "swh_07", .rate = 0.95, .rate_end = 1.48, .hp = 450, .db = 1, .len = 0.20 },
            .{ .clip = "ws_splash_05", .at = 0.02, .rate = 1.25, .hp = 450, .len = 0.36, .out = 0.14 },
            .{ .clip = "krpg_slice_01", .at = 0.04, .rate = 1.42, .hp = 900, .db = -4, .len = 0.26, .out = 0.10 },
        }),
        .nilah_w => skill(-20, 0.22, 0.12, &.{
            .{ .clip = "ws_water_01", .rate = 1.35, .hp = 500, .lp = 5200, .db = -2, .len = 0.48, .in = 0.04, .out = 0.20 },
            .{ .clip = "chm_01", .at = 0.03, .rate = 1.38, .hp = 900, .db = -3, .len = 0.44, .out = 0.20 },
            .{ .clip = "ws_bubble_03", .at = 0.06, .rate = 1.28, .hp = 800, .db = -5, .len = 0.36, .out = 0.16 },
        }),
        .nilah_e => skill(-19, 0.16, 0.16, &.{
            .{ .clip = "ws_splash_02", .rate = 1.45, .rate_end = 1.08, .hp = 400, .len = 0.34, .out = 0.14 },
            .{ .clip = "rp2_swing_01", .at = 0.02, .rate = 1.52, .hp = 600, .db = -3, .len = 0.22 },
            .{ .clip = "ws_bubble_02", .at = 0.06, .rate = 1.42, .db = -5, .len = 0.24, .out = 0.10 },
        }),
        .nilah_r => ult(-13, 0.30, 0.24, &.{
            .{ .clip = "ws_splash_01", .rate = 0.85, .rate_end = 1.22, .rev = true, .hp = 250, .db = 0, .len = 0.42, .in = 0.08, .out = 0.04 },
            .{ .clip = "ws_splash_03", .at = 0.26, .rate = 0.88, .hp = 350, .db = 1, .len = 0.96, .out = 0.38 },
            .{ .clip = "heal_restore", .at = 0.14, .rate = 1.18, .hp = 600, .db = -3, .len = 1.02, .out = 0.44 },
            .{ .clip = "chm_02", .at = 0.28, .rate = 1.15, .hp = 900, .db = -4, .len = 0.86, .out = 0.38 },
        }),

        .quinn_q => skill(-18, 0.16, 0.22, &.{
            .{ .clip = "crow_caw", .rate = 1.48, .rate_end = 1.22, .hp = 700, .len = 0.32, .out = 0.10 },
            .{ .clip = "bat_swish_04", .at = 0.02, .rate = 1.18, .rate_end = 1.62, .hp = 450, .db = -2, .len = 0.30, .out = 0.10 },
            .{ .clip = "sfx100v2_air_03", .at = 0.12, .rate = 1.12, .hp = 600, .db = -1, .len = 0.28, .out = 0.12 },
        }),
        .quinn_w => skill(-20, 0.22, 0.10, &.{
            .{ .clip = "sfx100v2_air_01", .rate = 1.35, .rate_end = 0.95, .hp = 500, .lp = 4800, .db = -2, .len = 0.50, .in = 0.05, .out = 0.22 },
            .{ .clip = "p1_bell_02", .at = 0.04, .rate = 1.48, .hp = 1100, .db = -3, .len = 0.40, .out = 0.18 },
            .{ .clip = "bat_swish_02", .at = 0.02, .rate = 0.92, .lp = 2800, .db = -5, .len = 0.34, .out = 0.14 },
        }),
        .quinn_e => skill(-18, 0.14, 0.24, &.{
            .{ .clip = "rp2_swing_02", .rate = 1.28, .hp = 350, .len = 0.20 },
            .{ .clip = "mw_wood_hit_08", .at = 0.07, .rate = 1.18, .db = 1, .len = 0.24, .out = 0.08 },
            .{ .clip = "bat_bow", .at = 0.14, .rate = 1.48, .hp = 600, .db = -3, .len = 0.24, .out = 0.08 },
        }),
        .quinn_r => ult(-14, 0.28, 0.22, &.{
            .{ .clip = "crow_caw", .rate = 1.38, .rate_end = 1.65, .hp = 600, .len = 0.42, .out = 0.14 },
            .{ .clip = "sfx100v2_air_02", .at = 0.04, .rate = 0.78, .rate_end = 1.22, .hp = 300, .lp = 5200, .db = 1, .len = 0.98, .in = 0.05, .out = 0.36 },
            .{ .clip = "bat_swish_03", .at = 0.08, .rate = 0.72, .lp = 2800, .db = -1, .len = 0.58, .out = 0.20 },
            .{ .clip = "bat_swish_02", .at = 0.38, .rate = 0.76, .lp = 3000, .db = -2, .len = 0.48, .out = 0.20 },
        }),

        .sivir_q => skill(-17, 0.16, 0.28, &.{
            .{ .clip = "swd_slash_03", .rate = 0.92, .rate_end = 1.35, .hp = 450, .db = 1, .len = 0.46, .out = 0.16 },
            .{ .clip = "swh_04", .at = 0.04, .rate = 0.95, .rate_end = 1.35, .hp = 350, .db = -2, .len = 0.24 },
            .{ .clip = "swh_05", .at = 0.18, .rate = 1.05, .rate_end = 0.78, .hp = 350, .db = -3, .len = 0.24 },
            .{ .clip = "wep_clash_03", .at = 0.02, .rate = 1.18, .hp = 900, .db = -5, .len = 0.30, .out = 0.12 },
        }),
        .sivir_w => skill(-19, 0.16, 0.20, &.{
            .{ .clip = "krpg_draw_01", .rate = 1.22, .hp = 600, .len = 0.28, .out = 0.10 },
            .{ .clip = "swd_clash_01", .at = 0.05, .rate = 1.55, .hp = 1000, .db = -2, .len = 0.26, .out = 0.10 },
            .{ .clip = "swd_clash_02", .at = 0.14, .rate = 1.72, .hp = 1100, .db = -4, .len = 0.26, .out = 0.12 },
        }),
        .sivir_e => skill(-19, 0.20, 0.14, &.{
            .{ .clip = "shd_04", .rate = 1.18, .rate_end = 1.42, .lp = 3200, .len = 0.46, .in = 0.03, .out = 0.18 },
            .{ .clip = "spl_heal", .at = 0.02, .rate = 1.28, .hp = 600, .db = -2, .len = 0.42, .out = 0.18 },
            .{ .clip = "p1_glass_02", .at = 0.05, .rate = 1.15, .hp = 900, .db = -6, .len = 0.28, .out = 0.12 },
        }),
        .sivir_r => ult(-12, 0.30, 0.28, &.{
            .{ .clip = "hrn_02", .rate = 1.08, .rate_end = 1.18, .hp = 180, .lp = 4200, .db = 2, .len = 1.22, .in = 0.05, .out = 0.44 },
            .{ .clip = "bfh1_hit_02", .at = 0.02, .rate = 0.72, .lp = 1800, .db = -2, .len = 0.44, .out = 0.18 },
            .{ .clip = "bfh1_hit_06", .at = 0.24, .rate = 0.78, .lp = 1900, .db = -3, .len = 0.44, .out = 0.20 },
            .{ .clip = "sfx100v2_air_01", .at = 0.06, .rate = 1.25, .rate_end = 1.65, .hp = 500, .lp = 4200, .db = -6, .len = 0.95, .out = 0.40 },
        }),

        .smolder_q => skill(-18, 0.14, 0.24, &.{
            .{ .clip = "cr1_cute_01", .rate = 1.35, .hp = 400, .db = -1, .len = 0.24, .out = 0.08 },
            .{ .clip = "rpg_spell_fire_05", .at = 0.04, .rate = 1.38, .hp = 450, .db = 1, .len = 0.38, .out = 0.16 },
            .{ .clip = "rpg_spell_fire_07", .at = 0.06, .rate = 1.32, .lp = 3800, .db = -3, .len = 0.32, .out = 0.14 },
        }),
        .smolder_w => skill(-18, 0.16, 0.22, &.{
            .{ .clip = "cr1_spit_01", .rate = 1.25, .hp = 350, .db = 1, .len = 0.30, .out = 0.10 },
            .{ .clip = "ws_slime_02", .at = 0.03, .rate = 1.28, .hp = 400, .db = -2, .len = 0.34, .out = 0.14 },
            .{ .clip = "rpg_spell_fire_02", .at = 0.06, .rate = 1.22, .hp = 500, .db = -3, .len = 0.38, .out = 0.16 },
        }),
        .smolder_e => skill(-19, 0.14, 0.18, &.{
            .{ .clip = "cr1_cute_02", .rate = 1.42, .hp = 500, .db = -2, .len = 0.28, .out = 0.10 },
            .{ .clip = "rp2_swing_03", .at = 0.02, .rate = 1.35, .hp = 400, .db = -2, .len = 0.20 },
            .{ .clip = "rp2_swing_02", .at = 0.14, .rate = 1.48, .hp = 450, .db = -2, .len = 0.20 },
            .{ .clip = "rpg_spell_fire_01", .at = 0.10, .rate = 1.65, .hp = 700, .db = -4, .len = 0.30, .out = 0.14 },
        }),
        .smolder_r => ult(-12, 0.32, 0.38, &.{
            .{ .clip = "cr1_cute_02", .rate = 1.55, .rate_end = 1.82, .hp = 600, .db = -3, .len = 0.24, .out = 0.06 },
            .{ .clip = "cr2_roar_05", .at = 0.12, .rate = 0.82, .lp = 4200, .db = 2, .len = 1.08, .out = 0.38 },
            .{ .clip = "rpg_spell_fire_04", .at = 0.20, .rate = 0.74, .hp = 220, .db = 1, .len = 1.12, .out = 0.45 },
            .{ .clip = "rpg_spell_fire_03", .at = 0.26, .rate = 0.92, .hp = 500, .db = -3, .len = 1.02, .out = 0.42 },
        }),

        .tristana_q => skill(-19, 0.12, 0.22, &.{
            .{ .clip = "p1_spring_03", .rate = 1.65, .hp = 800, .db = -2, .len = 0.24, .out = 0.08 },
            .{ .clip = "spl_elec_01", .at = 0.02, .rate = 1.42, .rate_end = 1.85, .hp = 500, .db = -1, .len = 0.36, .out = 0.14 },
            .{ .clip = "rpg_spell_fire_06", .at = 0.06, .rate = 1.58, .hp = 900, .db = -5, .len = 0.26, .out = 0.12 },
        }),
        .tristana_w => skill(-18, 0.16, 0.28, &.{
            .{ .clip = "bg_cannon_03", .rate = 1.22, .lp = 4800, .db = 1, .len = 0.34, .out = 0.12 },
            .{ .clip = "sf1_rocket_01", .at = 0.03, .rate = 1.35, .rate_end = 1.78, .hp = 350, .db = -2, .len = 0.44, .out = 0.18 },
            .{ .clip = "swh_02", .at = 0.06, .rate = 1.18, .rate_end = 1.55, .db = -4, .len = 0.22 },
        }),
        .tristana_e => skill(-18, 0.14, 0.26, &.{
            .{ .clip = "bg_bang_03", .rate = 1.45, .hp = 400, .db = -1, .len = 0.26, .out = 0.10 },
            .{ .clip = "mw_metal_slam", .at = 0.05, .rate = 1.48, .hp = 600, .db = -2, .len = 0.24, .out = 0.08 },
            .{ .clip = "bg_fw_01", .at = 0.08, .from = 0.20, .rate = 1.55, .hp = 900, .db = -3, .len = 0.38, .out = 0.16 },
        }),
        .tristana_r => ult(-12, 0.30, 0.42, &.{
            .{ .clip = "bg_cannon_02", .rate = 0.72, .lp = 5200, .db = 2, .len = 1.08, .out = 0.38 },
            .{ .clip = "p1_slam_04", .at = 0.01, .rate = 0.65, .lp = 2400, .db = 1, .len = 0.42, .out = 0.16 },
            .{ .clip = "sf1_exp_02", .at = 0.06, .rate = 0.78, .lp = 2600, .db = -1, .len = 0.98, .out = 0.40 },
            .{ .clip = "p1_gong_01", .at = 0.08, .rate = 0.88, .hp = 450, .lp = 4200, .db = -6, .len = 0.76, .out = 0.34 },
        }),

        else => null,
    };
}
