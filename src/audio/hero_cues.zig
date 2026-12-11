const cues = @import("cues.zig");
const Cue = cues.Cue;
const Sound = cues.Sound;
const Layer = cues.Layer;

const wave_1 = @import("wave_1.zig");
const wave_2 = @import("wave_2.zig");
const wave_3 = @import("wave_3.zig");
const wave_4 = @import("wave_4.zig");
const wave_5 = @import("wave_5.zig");
const wave_6 = @import("wave_6.zig");
const wave_7 = @import("wave_7.zig");
const wave_8 = @import("wave_8.zig");
const wave_9 = @import("wave_9.zig");

pub fn skill(level: f32, room: f32, drive: f32, layers: []const Layer) Sound {
    return .{ .takes = &.{layers}, .level = level, .room = room, .drive = drive, .far = 2200, .jitter = 0.05, .gap = 0.14, .max = 3 };
}
pub fn ult(level: f32, room: f32, drive: f32, layers: []const Layer) Sound {
    return .{ .takes = &.{layers}, .level = level, .room = room, .drive = drive, .far = 2600, .jitter = 0.04, .gap = 0.18, .max = 3 };
}

pub fn def(c: Cue) Sound {
    return switch (c) {
        .swing_blade => .{ .takes = &.{
            &.{ .{ .clip = "swd_slash_01", .rate = 1.25, .hp = 700, .len = 0.22 }, .{ .clip = "swh_01", .rate = 1.35, .db = -7, .hp = 900, .len = 0.18 } },
            &.{ .{ .clip = "swd_slash_02", .rate = 1.32, .hp = 750, .len = 0.20 }, .{ .clip = "swh_02", .rate = 1.4, .db = -8, .hp = 1000, .len = 0.16 } },
        }, .level = -30, .far = 1500, .max = 3 },
        .swing_heavy => .{ .takes = &.{
            &.{ .{ .clip = "swh_06", .rate = 0.62, .lp = 1800, .len = 0.28 }, .{ .clip = "swd_slash_05", .rate = 0.58, .db = -4, .lp = 2200, .len = 0.28 } },
            &.{ .{ .clip = "swh_07", .rate = 0.58, .lp = 1700, .len = 0.30 }, .{ .clip = "rpg_blade_02", .rate = 0.50, .db = -4, .lp = 2000, .len = 0.28 } },
        }, .level = -29, .far = 1600, .max = 3 },
        .swing_fist => .{ .takes = &.{
            &.{ .{ .clip = "swh_03", .rate = 1.05, .lp = 2400, .len = 0.16 }, .{ .clip = "mw_wood_hit_06", .rate = 1.3, .db = -8, .len = 0.12 } },
            &.{ .{ .clip = "swh_04", .rate = 1.15, .lp = 2600, .len = 0.15 }, .{ .clip = "p1_wooden_01", .rate = 1.4, .db = -9, .len = 0.10 } },
        }, .level = -30, .far = 1500, .max = 3 },
        .swing_bow => .{ .takes = &.{
            &.{ .{ .clip = "bat_bow", .rate = 1.12, .len = 0.24 }, .{ .clip = "wep_arrow_01", .rate = 1.3, .db = -7, .len = 0.16 } },
            &.{ .{ .clip = "bat_bow", .rate = 1.02, .len = 0.24 }, .{ .clip = "swh_01", .rate = 1.6, .db = -9, .hp = 1200, .len = 0.14 } },
        }, .level = -28, .far = 1600, .max = 3 },
        .swing_gun => .{ .takes = &.{
            &.{ .{ .clip = "gun_pistol", .rate = 1.15, .len = 0.24, .lp = 6500 }, .{ .clip = "mw_metal_hit_01", .rate = 1.7, .db = -10, .len = 0.10 } },
            &.{ .{ .clip = "gun2_cz", .rate = 1.12, .len = 0.24, .lp = 6200 }, .{ .clip = "krpg_latch", .rate = 1.5, .db = -11, .len = 0.10 } },
        }, .level = -26, .room = 0.08, .drive = 0.2, .far = 1800, .max = 3 },
        .swing_magic => .{ .takes = &.{
            &.{ .{ .clip = "shd_05", .rate = 1.48, .len = 0.22, .hp = 500 }, .{ .clip = "swh_02", .rate = 1.3, .db = -7, .hp = 900, .len = 0.16 } },
            &.{ .{ .clip = "shd_06", .rate = 1.42, .len = 0.22, .hp = 550 }, .{ .clip = "p1_glass_02", .rate = 1.4, .db = -8, .len = 0.16 } },
        }, .level = -29, .room = 0.10, .far = 1600, .max = 3 },
        .swing_claw => .{ .takes = &.{
            &.{ .{ .clip = "krpg_slice_01", .rate = 1.25, .len = 0.18 }, .{ .clip = "cr2_atk_01", .rate = 1.35, .db = -7, .len = 0.16 } },
            &.{ .{ .clip = "krpg_slice_02", .rate = 1.32, .len = 0.18 }, .{ .clip = "swh_05", .rate = 1.4, .db = -8, .len = 0.15 } },
        }, .level = -29, .far = 1500, .max = 3 },
        .swing_chime => .{ .takes = &.{
            &.{ .{ .clip = "chm_01", .rate = 1.28, .len = 0.24 }, .{ .clip = "swh_01", .rate = 1.45, .db = -10, .hp = 1000, .len = 0.14 } },
            &.{ .{ .clip = "chm_02", .rate = 1.35, .len = 0.24 }, .{ .clip = "p1_bell_01", .rate = 1.55, .db = -9, .len = 0.18 } },
        }, .level = -29, .room = 0.12, .far = 1600, .max = 3 },

        .hit_blade => .{ .takes = &.{
            &.{ .{ .clip = "swd_clash_01", .rate = 1.35, .hp = 600, .len = 0.18 }, .{ .clip = "krpg_slice_01", .rate = 1.25, .db = -3, .len = 0.16 }, .{ .clip = "sfx100v2_hit_01", .rate = 1.15, .db = -4 } },
            &.{ .{ .clip = "wep_clash_01", .rate = 1.25, .hp = 700, .len = 0.18 }, .{ .clip = "krpg_slice_02", .rate = 1.2, .db = -3, .len = 0.16 }, .{ .clip = "sfx100v2_hit_02", .rate = 1.1, .db = -4 } },
        }, .level = -22, .room = 0.08, .drive = 0.2, .far = 1800 },
        .hit_fire => .{ .takes = &.{
            &.{ .{ .clip = "bfh1_hit_02", .rate = 0.82 }, .{ .clip = "rpg_spell_fire_01", .rate = 1.1, .len = 0.24, .db = -4, .hp = 400 }, .{ .clip = "mw_metal_hit_01", .rate = 0.78, .db = -5, .len = 0.22 } },
            &.{ .{ .clip = "bfh1_hit_06", .rate = 0.75 }, .{ .clip = "rpg_spell_fire_06", .rate = 1.0, .len = 0.26, .db = -5, .hp = 350 }, .{ .clip = "p1_slam_02", .rate = 0.85, .db = -4 } },
        }, .level = -21, .room = 0.1, .drive = 0.3, .far = 1900 },
        .hit_thunder => .{ .takes = &.{
            &.{ .{ .clip = "p1_slam_02", .rate = 0.95 }, .{ .clip = "elc_hit", .rate = 1.25, .len = 0.18, .db = -4 }, .{ .clip = "bfh1_hit_08", .rate = 0.9, .db = -2 } },
            &.{ .{ .clip = "bfh1_hit_02", .rate = 0.9 }, .{ .clip = "elc_ground", .rate = 1.35, .len = 0.20, .db = -4 }, .{ .clip = "mw_wood_hammer_02", .rate = 0.85, .db = -4 } },
        }, .level = -21, .room = 0.1, .drive = 0.32, .far = 1900 },
        .hit_arrow => .{ .takes = &.{
            &.{ .{ .clip = "mw_wood_hit_06", .rate = 1.45, .len = 0.14 }, .{ .clip = "krpg_chop", .rate = 1.35, .db = -4, .len = 0.14 }, .{ .clip = "sfx100v2_hit_01", .rate = 1.3, .db = -5, .len = 0.12 } },
            &.{ .{ .clip = "mw_wood_hit_07", .rate = 1.5, .len = 0.14 }, .{ .clip = "wep_arrow_01", .rate = 1.4, .db = -6, .len = 0.12 }, .{ .clip = "sfx100v2_hit_02", .rate = 1.25, .db = -5, .len = 0.12 } },
        }, .level = -23, .room = 0.06, .drive = 0.18, .far = 1800 },
        .hit_gun => .{ .takes = &.{
            &.{ .{ .clip = "bg_bang_01", .rate = 1.45, .len = 0.16, .hp = 300 }, .{ .clip = "bfh1_hit_06", .rate = 1.2, .db = -4, .len = 0.14 } },
            &.{ .{ .clip = "bg_shot_01", .rate = 1.35, .len = 0.16, .hp = 350 }, .{ .clip = "mw_metal_hit_02", .rate = 1.5, .db = -7, .len = 0.12 } },
        }, .level = -22, .room = 0.08, .drive = 0.25, .far = 1900 },
        .hit_magic => .{ .takes = &.{
            &.{ .{ .clip = "shd_07", .rate = 1.4, .len = 0.20, .hp = 400 }, .{ .clip = "p1_glass_02", .rate = 1.35, .db = -5, .len = 0.16 }, .{ .clip = "sfx100v2_hit_01", .rate = 1.1, .db = -5, .len = 0.12 } },
            &.{ .{ .clip = "rp2_magic", .rate = 1.36, .len = 0.20, .hp = 450 }, .{ .clip = "rpg_gem_01", .rate = 1.3, .db = -5, .len = 0.16 }, .{ .clip = "sfx100v2_hit_02", .rate = 1.15, .db = -5, .len = 0.12 } },
        }, .level = -23, .room = 0.12, .drive = 0.15, .far = 1800 },
        .hit_claw => .{ .takes = &.{
            &.{ .{ .clip = "rp2_bite_01", .rate = 1.18, .len = 0.18 }, .{ .clip = "krpg_slice_01", .rate = 1.1, .db = -3, .len = 0.16 }, .{ .clip = "bfh1_hit_08", .rate = 1.05, .db = -4, .len = 0.14 } },
            &.{ .{ .clip = "rp2_bite_02", .rate = 1.12, .len = 0.18 }, .{ .clip = "krpg_slice_02", .rate = 1.15, .db = -3, .len = 0.16 }, .{ .clip = "bfh1_hit_06", .rate = 1.0, .db = -4, .len = 0.14 } },
        }, .level = -22, .room = 0.08, .drive = 0.26, .far = 1800 },
        .hit_chime => .{ .takes = &.{
            &.{ .{ .clip = "chm_03", .rate = 1.3, .len = 0.22 }, .{ .clip = "rpg_gem_02", .rate = 1.4, .db = -5, .len = 0.16 }, .{ .clip = "p1_glass_01", .rate = 1.25, .db = -7, .len = 0.16 } },
            &.{ .{ .clip = "chm_04", .rate = 1.22, .len = 0.22 }, .{ .clip = "p1_bell_01", .rate = 1.45, .db = -5, .len = 0.18 }, .{ .clip = "p1_glass_03", .rate = 1.2, .db = -7, .len = 0.16 } },
        }, .level = -23, .room = 0.16, .drive = 0.1, .far = 1800 },

        .proj_block => .{ .takes = &.{&.{ .{ .clip = "swh_02", .rate = 1.4, .hp = 600, .len = 0.24 }, .{ .clip = "shd_01", .rate = 1.3, .db = -3, .len = 0.22 } }}, .level = -21, .room = 0.15, .far = 2000, .gap = 0.08 },
        .proj_intercept => .{ .takes = &.{&.{ .{ .clip = "mw_metal_slam", .rate = 1.05, .len = 0.26 }, .{ .clip = "shd_02", .rate = 1.15, .db = -3, .len = 0.22 } }}, .level = -20, .room = 0.16, .drive = 0.22, .far = 2100, .gap = 0.08 },
        .proj_reflect => .{ .takes = &.{&.{ .{ .clip = "swd_clash_03", .rate = 1.35, .len = 0.24 }, .{ .clip = "chm_02", .rate = 1.25, .at = 0.02, .db = -3, .len = 0.28 }, .{ .clip = "shd_02", .rate = 1.4, .db = -5, .len = 0.22 } }}, .level = -19, .room = 0.22, .drive = 0.18, .far = 2200, .gap = 0.08 },
        .form_swap => .{ .takes = &.{&.{ .{ .clip = "sf1_tp_02", .rate = 1.25, .len = 0.26 }, .{ .clip = "krpg_latch", .rate = 1.15, .at = 0.04, .db = -4, .len = 0.18 } }}, .level = -22, .room = 0.14, .far = 2000, .gap = 0.12 },

        .ash_q => skill(-20, 0.12, 0.20, &.{ .{ .clip = "wep_unsheathe_01", .rate = 1.35, .hp = 700, .len = 0.24 }, .{ .clip = "mw_wood_cracking_02", .rate = 1.55, .at = 0.03, .db = -4, .len = 0.18 }, .{ .clip = "krpg_slice_01", .rate = 1.5, .at = 0.05, .db = -3, .len = 0.18 } }),
        .ash_w => skill(-19, 0.14, 0.22, &.{ .{ .clip = "swh_01", .rate = 1.45, .hp = 800, .len = 0.26 }, .{ .clip = "swd_slash_01", .rate = 1.35, .at = 0.04, .len = 0.24 }, .{ .clip = "p1_dishes_02", .rate = 1.55, .at = 0.07, .db = -6, .len = 0.22 } }),
        .ash_e => skill(-20, 0.12, 0.16, &.{ .{ .clip = "mw_wood_hit_07", .rate = 1.45, .len = 0.16 }, .{ .clip = "swh_03", .rate = 1.55, .rate_end = 1.9, .at = 0.04, .len = 0.28, .hp = 600 }, .{ .clip = "rpg_blade_01", .rate = 1.55, .at = 0.06, .db = -3, .len = 0.22 } }),
        .ash_r => ult(-15, 0.24, 0.28, &.{ .{ .clip = "mw_wood_cracking_02", .rate = 1.15, .len = 0.28 }, .{ .clip = "swh_05", .rate = 1.3, .rate_end = 1.85, .at = 0.04, .len = 0.44 }, .{ .clip = "swd_slash_03", .rate = 1.65, .at = 0.08, .len = 0.34 }, .{ .clip = "chm_01", .rate = 1.15, .at = 0.05, .db = -6, .len = 0.45 } }),

        .aatrox_q => skill(-17, 0.20, 0.38, &.{ .{ .clip = "rpg_spell_fire_03", .rate = 0.72, .len = 0.42 }, .{ .clip = "bfh1_hit_02", .rate = 0.66, .at = 0.02, .len = 0.36 }, .{ .clip = "bg_cannon_01", .rate = 0.78, .at = 0.03, .db = -4, .len = 0.34 } }),
        .aatrox_w => skill(-19, 0.18, 0.26, &.{ .{ .clip = "chn_01", .rate = 1.05, .len = 0.38 }, .{ .clip = "rpg_chain_01", .rate = 0.92, .at = 0.05, .db = -3, .len = 0.30 }, .{ .clip = "rpg_spell_fire_02", .rate = 1.05, .db = -6, .len = 0.32 } }),
        .aatrox_e => skill(-21, 0.12, 0.22, &.{ .{ .clip = "rpg_spell_fire_05", .rate = 1.42, .len = 0.24, .out = 0.12 }, .{ .clip = "swh_06", .rate = 1.18, .len = 0.22, .db = -3 } }),
        .aatrox_r => ult(-13, 0.28, 0.40, &.{ .{ .clip = "cr1_roar_01", .rate = 0.72, .len = 0.85, .out = 0.3 }, .{ .clip = "p1_explosion", .rate = 0.52, .at = 0.02, .len = 0.75 }, .{ .clip = "rpg_spell_fire_04", .rate = 0.62, .at = 0.05, .len = 0.95, .out = 0.4, .db = -3 }, .{ .clip = "p1_gong_02", .rate = 0.46, .at = 0.07, .db = -5, .len = 0.9 } }),

        .riven_q => skill(-19, 0.16, 0.22, &.{ .{ .clip = "swd_slash_02", .rate = 1.18, .len = 0.26 }, .{ .clip = "rpg_gem_01", .rate = 1.15, .at = 0.02, .db = -4, .len = 0.24 }, .{ .clip = "swh_02", .rate = 1.25, .db = -5, .len = 0.22 } }),
        .riven_w => skill(-18, 0.22, 0.30, &.{ .{ .clip = "bfh1_glass_breaking_01", .rate = 1.12, .len = 0.34 }, .{ .clip = "p1_bell_02", .rate = 0.92, .db = -3, .len = 0.34 }, .{ .clip = "bfh1_hit_06", .rate = 0.95, .db = -4, .len = 0.24 } }),
        .riven_e => skill(-21, 0.15, 0.14, &.{ .{ .clip = "swh_04", .rate = 1.42, .len = 0.24 }, .{ .clip = "shd_01", .rate = 1.35, .at = 0.03, .db = -4, .len = 0.24 } }),
        .riven_r => ult(-14, 0.26, 0.32, &.{ .{ .clip = "bfh1_glass_breaking_06", .rate = 0.88, .len = 0.65 }, .{ .clip = "swd_clash_02", .rate = 0.95, .at = 0.03, .db = -2, .len = 0.45 }, .{ .clip = "sfx100v2_air_03", .rate = 0.85, .rate_end = 1.25, .at = 0.04, .len = 0.6, .db = -4 } }),

        .fiora_q => skill(-20, 0.16, 0.16, &.{ .{ .clip = "swd_slash_04", .rate = 1.65, .hp = 900, .len = 0.20 }, .{ .clip = "chm_02", .rate = 1.48, .at = 0.03, .db = -3, .len = 0.26 } }),
        .fiora_w => skill(-18, 0.24, 0.26, &.{ .{ .clip = "swd_clash_04", .rate = 1.18, .len = 0.34 }, .{ .clip = "p1_bell_02", .rate = 1.15, .at = 0.02, .db = -2, .len = 0.34 }, .{ .clip = "rp2_metal_ring", .rate = 1.25, .at = 0.04, .db = -5, .len = 0.38 } }),
        .fiora_e => skill(-20, 0.12, 0.18, &.{ .{ .clip = "wep_clash_02", .rate = 1.45, .len = 0.20 }, .{ .clip = "swd_slash_01", .rate = 1.65, .at = 0.09, .db = -2, .len = 0.20 } }),
        .fiora_r => ult(-15, 0.28, 0.22, &.{ .{ .clip = "chm_01", .rate = 1.0, .len = 0.40 }, .{ .clip = "chm_02", .rate = 1.25, .at = 0.09, .db = -2, .len = 0.40 }, .{ .clip = "chm_03", .rate = 1.5, .at = 0.18, .db = -1, .len = 0.45 }, .{ .clip = "p1_gong_01", .rate = 1.2, .at = 0.22, .db = -4, .len = 0.6 } }),

        .irelia_q => skill(-20, 0.14, 0.16, &.{ .{ .clip = "rp2_unsheathe_01", .rate = 1.45, .hp = 800, .len = 0.20 }, .{ .clip = "swh_01", .rate = 1.72, .len = 0.18, .db = -4 } }),
        .irelia_w => skill(-19, 0.20, 0.18, &.{ .{ .clip = "p1_dishes_01", .rate = 1.28, .rev = true, .len = 0.34 }, .{ .clip = "rpg_gem_02", .rate = 1.25, .at = 0.12, .db = -4, .len = 0.30 } }),
        .irelia_e => skill(-19, 0.20, 0.22, &.{ .{ .clip = "wep_clash_03", .rate = 1.65, .len = 0.22 }, .{ .clip = "p1_glass_02", .rate = 1.72, .at = 0.03, .db = -3, .len = 0.26 }, .{ .clip = "chm_04", .rate = 1.55, .at = 0.06, .db = -5, .len = 0.30 } }),
        .irelia_r => ult(-14, 0.26, 0.26, &.{ .{ .clip = "bfh1_glass_breaking_01", .rate = 1.25, .len = 0.55 }, .{ .clip = "swd_clash_05", .rate = 1.35, .at = 0.04, .len = 0.45 }, .{ .clip = "p1_dishes_04", .rate = 1.5, .at = 0.12, .db = -3, .len = 0.35 }, .{ .clip = "p1_gong_01", .rate = 1.25, .at = 0.08, .db = -5, .len = 0.6 } }),

        .camille_q => skill(-19, 0.14, 0.25, &.{ .{ .clip = "wep_clash_01", .rate = 1.48, .hp = 600, .len = 0.22 }, .{ .clip = "mw_metal_hit_01", .rate = 1.25, .at = 0.03, .db = -2, .len = 0.20 }, .{ .clip = "chm_03", .rate = 1.75, .at = 0.04, .db = -6, .len = 0.24 } }),
        .camille_w => skill(-20, 0.14, 0.18, &.{ .{ .clip = "swd_slash_06", .rate = 1.15, .len = 0.32 }, .{ .clip = "mw_metal_sheet", .rate = 1.28, .at = 0.04, .db = -5, .len = 0.26 } }),
        .camille_e => skill(-19, 0.14, 0.20, &.{ .{ .clip = "chn_02", .rate = 1.55, .len = 0.30, .hp = 700 }, .{ .clip = "krpg_latch", .rate = 1.35, .at = 0.04, .db = -3, .len = 0.18 }, .{ .clip = "swh_04", .rate = 1.45, .at = 0.10, .len = 0.24, .db = -4 } }),
        .camille_r => ult(-14, 0.26, 0.32, &.{ .{ .clip = "mw_metal_slam", .rate = 0.78, .len = 0.45 }, .{ .clip = "shd_03", .rate = 0.85, .at = 0.03, .len = 0.55 }, .{ .clip = "p1_gong_01", .rate = 0.85, .at = 0.06, .db = -3, .len = 0.65 }, .{ .clip = "bfh1_glass_breaking_06", .rate = 1.1, .at = 0.05, .db = -7, .len = 0.48 } }),

        .darius_q => skill(-18, 0.16, 0.35, &.{ .{ .clip = "swd_slash_05", .rate = 0.58, .lp = 2800, .len = 0.38 }, .{ .clip = "swh_07", .rate = 0.68, .len = 0.36, .db = -4 }, .{ .clip = "bfh1_hit_06", .rate = 0.70, .at = 0.08, .db = -2, .len = 0.28 } }),
        .darius_w => skill(-18, 0.12, 0.34, &.{ .{ .clip = "bfh1_hit_02", .rate = 0.78, .len = 0.28 }, .{ .clip = "krpg_chop", .rate = 0.72, .db = -2, .len = 0.24 }, .{ .clip = "bfh1_breaking_01", .rate = 0.90, .db = -4, .len = 0.26 } }),
        .darius_e => skill(-19, 0.14, 0.28, &.{ .{ .clip = "mw_metal_hit_02", .rate = 0.68, .len = 0.28 }, .{ .clip = "bfh1_rock_falling_02", .rate = 0.75, .at = 0.04, .db = -3, .len = 0.28 }, .{ .clip = "p1_slam_02", .rate = 0.80, .at = 0.06, .db = -4, .len = 0.26 } }),
        .darius_r => ult(-12, 0.26, 0.40, &.{ .{ .clip = "p1_slam_02", .rate = 0.54, .len = 0.48 }, .{ .clip = "bfh1_hit_02", .rate = 0.50, .db = 1, .len = 0.46 }, .{ .clip = "mw_metal_slam", .rate = 0.60, .at = 0.03, .db = -2, .len = 0.50 }, .{ .clip = "p1_gong_02", .rate = 0.56, .at = 0.05, .db = -3, .len = 0.75 } }),

        .mordekaiser_q => skill(-17, 0.24, 0.36, &.{ .{ .clip = "mw_hammer_01", .rate = 0.58, .len = 0.38 }, .{ .clip = "p1_pot_02", .rate = 0.55, .at = 0.02, .db = -1, .len = 0.36 }, .{ .clip = "p1_gong_02", .rate = 0.44, .at = 0.03, .db = -5, .len = 0.55 } }),
        .mordekaiser_w => skill(-19, 0.24, 0.24, &.{ .{ .clip = "rp2_chainmail", .rate = 0.72, .len = 0.36 }, .{ .clip = "p1_pot_01", .rate = 0.62, .at = 0.02, .db = -2, .len = 0.34 }, .{ .clip = "ghs_breath", .rate = 0.68, .lp = 1400, .len = 0.46, .out = 0.2, .db = -6 } }),
        .mordekaiser_e => skill(-19, 0.22, 0.26, &.{ .{ .clip = "rp2_shade_01", .rate = 0.68, .lp = 1800, .len = 0.46 }, .{ .clip = "mw_metal_hit_03", .rate = 0.62, .at = 0.08, .db = -3, .len = 0.36 } }),
        .mordekaiser_r => ult(-12, 0.32, 0.36, &.{ .{ .clip = "p1_gong_02", .rate = 0.36, .len = 1.1 }, .{ .clip = "ghs_breath", .rate = 0.52, .at = 0.03, .len = 1.0, .out = 0.4, .db = -3 }, .{ .clip = "sfx100v2_thunder_01", .rate = 0.66, .at = 0.05, .len = 1.2, .out = 0.5, .db = -4 } }),

        .volibear_q => skill(-18, 0.16, 0.30, &.{ .{ .clip = "cr1_roar_02", .rate = 0.92, .len = 0.38 }, .{ .clip = "elc_crackle", .rate = 1.25, .at = 0.04, .len = 0.36, .db = -4 } }),
        .volibear_w => skill(-18, 0.14, 0.36, &.{ .{ .clip = "rp2_bite_01", .rate = 0.80, .len = 0.26 }, .{ .clip = "p1_slam_02", .rate = 0.88, .db = -2, .len = 0.26 }, .{ .clip = "elc_hit", .rate = 1.35, .at = 0.03, .db = -4, .len = 0.22 } }),
        .volibear_e => skill(-16, 0.24, 0.36, &.{ .{ .clip = "spl_elec_01", .rate = 0.95, .len = 0.65, .out = 0.3 }, .{ .clip = "sfx100v2_thunder_01", .rate = 1.22, .at = 0.03, .len = 0.78, .out = 0.35, .db = -3 }, .{ .clip = "elc_boom", .rate = 0.92, .at = 0.04, .db = -4, .len = 0.42 } }),
        .volibear_r => ult(-12, 0.30, 0.42, &.{ .{ .clip = "cr2_roar_04", .rate = 0.76, .len = 0.75, .out = 0.25 }, .{ .clip = "sfx100v2_thunder_01", .rate = 0.82, .at = 0.03, .len = 1.15, .out = 0.5 }, .{ .clip = "elc_boom", .rate = 0.70, .at = 0.04, .db = -1, .len = 0.65 }, .{ .clip = "bfh1_rock_breaking_01", .rate = 0.65, .at = 0.06, .db = -3, .len = 0.55 } }),

        .sett_q => skill(-18, 0.10, 0.38, &.{ .{ .clip = "bfh1_hit_02", .rate = 1.05, .len = 0.22 }, .{ .clip = "p1_slam_04", .rate = 1.08, .at = 0.04, .db = -2, .len = 0.22 }, .{ .clip = "mw_wood_hammer_02", .rate = 0.92, .db = -4, .len = 0.20 } }),
        .sett_w => ult(-13, 0.22, 0.40, &.{ .{ .clip = "bg_cannon_02", .rate = 0.82, .len = 0.62, .out = 0.25 }, .{ .clip = "bfh1_hit_02", .rate = 0.62, .db = 1, .len = 0.40 }, .{ .clip = "rpg_spell_fire_03", .rate = 0.88, .at = 0.03, .len = 0.55, .db = -3 } }),
        .sett_e => skill(-18, 0.14, 0.34, &.{ .{ .clip = "p1_slam_02", .rate = 0.82, .len = 0.28 }, .{ .clip = "bfh1_hit_08", .rate = 0.78, .at = 0.03, .len = 0.26 }, .{ .clip = "cr2_stomp", .rate = 0.90, .at = 0.05, .db = -3, .len = 0.28 } }),
        .sett_r => ult(-12, 0.28, 0.42, &.{ .{ .clip = "p1_explosion", .rate = 0.48, .len = 0.78 }, .{ .clip = "cr2_stomp", .rate = 0.65, .at = 0.02, .db = 1, .len = 0.55 }, .{ .clip = "bfh1_rock_breaking_01", .rate = 0.55, .at = 0.06, .len = 0.60 }, .{ .clip = "bfh1_rock_falling_01", .rate = 0.65, .at = 0.16, .db = -3, .len = 0.55 } }),

        else => {
            inline for (.{ wave_1, wave_2, wave_3, wave_4, wave_5, wave_6, wave_7, wave_8, wave_9 }) |W| {
                if (W.def(c)) |s| return s;
            }
            unreachable;
        },
    };
}
