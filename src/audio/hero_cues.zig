const cues = @import("cues.zig");
pub const Cue = cues.Cue;
pub const Sound = cues.Sound;
pub const Layer = cues.Layer;
pub const Entry = cues.Entry;
pub const l = cues.l;

const waves = .{
    @import("wave_1.zig"), @import("wave_2.zig"), @import("wave_3.zig"),
    @import("wave_4.zig"), @import("wave_5.zig"), @import("wave_6.zig"),
    @import("wave_7.zig"), @import("wave_8.zig"), @import("wave_9.zig"),
};

pub fn sk(c: Cue, level: f32, room: f32, drive: f32, layers: []const Layer) Entry {
    return .{ .c = c, .s = cues.one(level, layers, .{ .room = room, .drive = drive, .far = 2200, .jitter = 0.05, .gap = 0.14, .max = 3 }) };
}

pub fn ul(c: Cue, level: f32, room: f32, drive: f32, layers: []const Layer) Entry {
    return .{ .c = c, .s = cues.one(level, layers, .{ .room = room, .drive = drive, .far = 2600, .jitter = 0.04, .gap = 0.18, .max = 3 }) };
}

fn sw(c: Cue, level: f32, far: f32, room: f32, drive: f32, takes: []const []const Layer) Entry {
    return .{ .c = c, .s = cues.sfx(level, takes, .{ .room = room, .drive = drive, .far = far, .max = 3 }) };
}

fn ht(c: Cue, level: f32, room: f32, drive: f32, far: f32, takes: []const []const Layer) Entry {
    return .{ .c = c, .s = cues.sfx(level, takes, .{ .room = room, .drive = drive, .far = far }) };
}

const core_cues = [_]Entry{
    sw(.swing_blade, -30, 1500, 0, 0, &.{ &.{ l("swd_slash_01", 1.25, .{ .hp = 700, .len = 0.22 }), l("swh_01", 1.35, .{ .db = -7, .hp = 900, .len = 0.18 }) }, &.{ l("swd_slash_02", 1.32, .{ .hp = 750, .len = 0.20 }), l("swh_02", 1.4, .{ .db = -8, .hp = 1000, .len = 0.16 }) } }),
    sw(.swing_heavy, -29, 1600, 0, 0, &.{ &.{ l("swh_06", 0.62, .{ .lp = 1800, .len = 0.28 }), l("swd_slash_05", 0.58, .{ .db = -4, .lp = 2200, .len = 0.28 }) }, &.{ l("swh_07", 0.58, .{ .lp = 1700, .len = 0.30 }), l("rpg_blade_02", 0.50, .{ .db = -4, .lp = 2000, .len = 0.28 }) } }),
    sw(.swing_fist, -30, 1500, 0, 0, &.{ &.{ l("swh_03", 1.05, .{ .lp = 2400, .len = 0.16 }), l("mw_wood_hit_06", 1.3, .{ .db = -8, .len = 0.12 }) }, &.{ l("swh_04", 1.15, .{ .lp = 2600, .len = 0.15 }), l("p1_wooden_01", 1.4, .{ .db = -9, .len = 0.10 }) } }),
    sw(.swing_bow, -28, 1600, 0, 0, &.{ &.{ l("bat_bow", 1.12, .{ .len = 0.24 }), l("wep_arrow_01", 1.3, .{ .db = -7, .len = 0.16 }) }, &.{ l("bat_bow", 1.02, .{ .len = 0.24 }), l("swh_01", 1.6, .{ .db = -9, .hp = 1200, .len = 0.14 }) } }),
    sw(.swing_gun, -26, 1800, 0.08, 0.2, &.{ &.{ l("gun_pistol", 1.15, .{ .len = 0.24, .lp = 6500 }), l("mw_metal_hit_01", 1.7, .{ .db = -10, .len = 0.10 }) }, &.{ l("gun2_cz", 1.12, .{ .len = 0.24, .lp = 6200 }), l("krpg_latch", 1.5, .{ .db = -11, .len = 0.10 }) } }),
    sw(.swing_magic, -29, 1600, 0.10, 0, &.{ &.{ l("shd_05", 1.48, .{ .len = 0.22, .hp = 500 }), l("swh_02", 1.3, .{ .db = -7, .hp = 900, .len = 0.16 }) }, &.{ l("shd_06", 1.42, .{ .len = 0.22, .hp = 550 }), l("p1_glass_02", 1.4, .{ .db = -8, .len = 0.16 }) } }),
    sw(.swing_claw, -29, 1500, 0, 0, &.{ &.{ l("krpg_slice_01", 1.25, .{ .len = 0.18 }), l("cr2_atk_01", 1.35, .{ .db = -7, .len = 0.16 }) }, &.{ l("krpg_slice_02", 1.32, .{ .len = 0.18 }), l("swh_05", 1.4, .{ .db = -8, .len = 0.15 }) } }),
    sw(.swing_chime, -29, 1600, 0.12, 0, &.{ &.{ l("chm_01", 1.28, .{ .len = 0.24 }), l("swh_01", 1.45, .{ .db = -10, .hp = 1000, .len = 0.14 }) }, &.{ l("chm_02", 1.35, .{ .len = 0.24 }), l("p1_bell_01", 1.55, .{ .db = -9, .len = 0.18 }) } }),
    ht(.hit_blade, -22, 0.08, 0.2, 1800, &.{ &.{ l("swd_clash_01", 1.35, .{ .hp = 600, .len = 0.18 }), l("krpg_slice_01", 1.25, .{ .db = -3, .len = 0.16 }), l("sfx100v2_hit_01", 1.15, .{ .db = -4 }) }, &.{ l("wep_clash_01", 1.25, .{ .hp = 700, .len = 0.18 }), l("krpg_slice_02", 1.2, .{ .db = -3, .len = 0.16 }), l("sfx100v2_hit_02", 1.1, .{ .db = -4 }) } }),
    ht(.hit_fire, -21, 0.1, 0.3, 1900, &.{ &.{ l("bfh1_hit_02", 0.82, .{}), l("rpg_spell_fire_01", 1.1, .{ .len = 0.24, .db = -4, .hp = 400 }), l("mw_metal_hit_01", 0.78, .{ .db = -5, .len = 0.22 }) }, &.{ l("bfh1_hit_06", 0.75, .{}), l("rpg_spell_fire_06", 1.0, .{ .len = 0.26, .db = -5, .hp = 350 }), l("p1_slam_02", 0.85, .{ .db = -4 }) } }),
    ht(.hit_thunder, -21, 0.1, 0.32, 1900, &.{ &.{ l("p1_slam_02", 0.95, .{}), l("elc_hit", 1.25, .{ .len = 0.18, .db = -4 }), l("bfh1_hit_08", 0.9, .{ .db = -2 }) }, &.{ l("bfh1_hit_02", 0.9, .{}), l("elc_ground", 1.35, .{ .len = 0.20, .db = -4 }), l("mw_wood_hammer_02", 0.85, .{ .db = -4 }) } }),
    ht(.hit_arrow, -23, 0.06, 0.18, 1800, &.{ &.{ l("mw_wood_hit_06", 1.45, .{ .len = 0.14 }), l("krpg_chop", 1.35, .{ .db = -4, .len = 0.14 }), l("sfx100v2_hit_01", 1.3, .{ .db = -5, .len = 0.12 }) }, &.{ l("mw_wood_hit_07", 1.5, .{ .len = 0.14 }), l("wep_arrow_01", 1.4, .{ .db = -6, .len = 0.12 }), l("sfx100v2_hit_02", 1.25, .{ .db = -5, .len = 0.12 }) } }),
    ht(.hit_gun, -22, 0.08, 0.25, 1900, &.{ &.{ l("bg_bang_01", 1.45, .{ .len = 0.16, .hp = 300 }), l("bfh1_hit_06", 1.2, .{ .db = -4, .len = 0.14 }) }, &.{ l("bg_shot_01", 1.35, .{ .len = 0.16, .hp = 350 }), l("mw_metal_hit_02", 1.5, .{ .db = -7, .len = 0.12 }) } }),
    ht(.hit_magic, -23, 0.12, 0.15, 1800, &.{ &.{ l("shd_07", 1.4, .{ .len = 0.20, .hp = 400 }), l("p1_glass_02", 1.35, .{ .db = -5, .len = 0.16 }), l("sfx100v2_hit_01", 1.1, .{ .db = -5, .len = 0.12 }) }, &.{ l("rp2_magic", 1.36, .{ .len = 0.20, .hp = 450 }), l("rpg_gem_01", 1.3, .{ .db = -5, .len = 0.16 }), l("sfx100v2_hit_02", 1.15, .{ .db = -5, .len = 0.12 }) } }),
    ht(.hit_claw, -22, 0.08, 0.26, 1800, &.{ &.{ l("rp2_bite_01", 1.18, .{ .len = 0.18 }), l("krpg_slice_01", 1.1, .{ .db = -3, .len = 0.16 }), l("bfh1_hit_08", 1.05, .{ .db = -4, .len = 0.14 }) }, &.{ l("rp2_bite_02", 1.12, .{ .len = 0.18 }), l("krpg_slice_02", 1.15, .{ .db = -3, .len = 0.16 }), l("bfh1_hit_06", 1.0, .{ .db = -4, .len = 0.14 }) } }),
    ht(.hit_chime, -23, 0.16, 0.1, 1800, &.{ &.{ l("chm_03", 1.3, .{ .len = 0.22 }), l("rpg_gem_02", 1.4, .{ .db = -5, .len = 0.16 }), l("p1_glass_01", 1.25, .{ .db = -7, .len = 0.16 }) }, &.{ l("chm_04", 1.22, .{ .len = 0.22 }), l("p1_bell_01", 1.45, .{ .db = -5, .len = 0.18 }), l("p1_glass_03", 1.2, .{ .db = -7, .len = 0.16 }) } }),
    .{ .c = .proj_block, .s = cues.one(-21, &.{ l("swh_02", 1.4, .{ .hp = 600, .len = 0.24 }), l("shd_01", 1.3, .{ .db = -3, .len = 0.22 }) }, .{ .room = 0.15, .gap = 0.08 }) },
    .{ .c = .proj_intercept, .s = cues.one(-20, &.{ l("mw_metal_slam", 1.05, .{ .len = 0.26 }), l("shd_02", 1.15, .{ .db = -3, .len = 0.22 }) }, .{ .room = 0.16, .drive = 0.22, .far = 2100, .gap = 0.08 }) },
    .{ .c = .proj_reflect, .s = cues.one(-19, &.{ l("swd_clash_03", 1.35, .{ .len = 0.24 }), l("chm_02", 1.25, .{ .at = 0.02, .db = -3, .len = 0.28 }), l("shd_02", 1.4, .{ .db = -5, .len = 0.22 }) }, .{ .room = 0.22, .drive = 0.18, .far = 2200, .gap = 0.08 }) },
    .{ .c = .form_swap, .s = cues.one(-22, &.{ l("sf1_tp_02", 1.25, .{ .len = 0.26 }), l("krpg_latch", 1.15, .{ .at = 0.04, .db = -4, .len = 0.18 }) }, .{ .room = 0.14, .gap = 0.12 }) },
    sk(.ash_q, -20, 0.12, 0.20, &.{ l("wep_unsheathe_01", 1.35, .{ .hp = 700, .len = 0.24 }), l("mw_wood_cracking_02", 1.55, .{ .at = 0.03, .db = -4, .len = 0.18 }), l("krpg_slice_01", 1.5, .{ .at = 0.05, .db = -3, .len = 0.18 }) }),
    sk(.ash_w, -19, 0.14, 0.22, &.{ l("swh_01", 1.45, .{ .hp = 800, .len = 0.26 }), l("swd_slash_01", 1.35, .{ .at = 0.04, .len = 0.24 }), l("p1_dishes_02", 1.55, .{ .at = 0.07, .db = -6, .len = 0.22 }) }),
    sk(.ash_e, -20, 0.12, 0.16, &.{ l("mw_wood_hit_07", 1.45, .{ .len = 0.16 }), l("swh_03", 1.55, .{ .rate_end = 1.9, .at = 0.04, .len = 0.28, .hp = 600 }), l("rpg_blade_01", 1.55, .{ .at = 0.06, .db = -3, .len = 0.22 }) }),
    ul(.ash_r, -15, 0.24, 0.28, &.{ l("mw_wood_cracking_02", 1.15, .{ .len = 0.28 }), l("swh_05", 1.3, .{ .rate_end = 1.85, .at = 0.04, .len = 0.44 }), l("swd_slash_03", 1.65, .{ .at = 0.08, .len = 0.34 }), l("chm_01", 1.15, .{ .at = 0.05, .db = -6, .len = 0.45 }) }),
    sk(.aatrox_q, -17, 0.20, 0.38, &.{ l("rpg_spell_fire_03", 0.72, .{ .len = 0.42 }), l("bfh1_hit_02", 0.66, .{ .at = 0.02, .len = 0.36 }), l("bg_cannon_01", 0.78, .{ .at = 0.03, .db = -4, .len = 0.34 }) }),
    sk(.aatrox_w, -19, 0.18, 0.26, &.{ l("chn_01", 1.05, .{ .len = 0.38 }), l("rpg_chain_01", 0.92, .{ .at = 0.05, .db = -3, .len = 0.30 }), l("rpg_spell_fire_02", 1.05, .{ .db = -6, .len = 0.32 }) }),
    sk(.aatrox_e, -21, 0.12, 0.22, &.{ l("rpg_spell_fire_05", 1.42, .{ .len = 0.24, .out = 0.12 }), l("swh_06", 1.18, .{ .len = 0.22, .db = -3 }) }),
    ul(.aatrox_r, -13, 0.28, 0.40, &.{ l("cr1_roar_01", 0.72, .{ .len = 0.85, .out = 0.3 }), l("p1_explosion", 0.52, .{ .at = 0.02, .len = 0.75 }), l("rpg_spell_fire_04", 0.62, .{ .at = 0.05, .len = 0.95, .out = 0.4, .db = -3 }), l("p1_gong_02", 0.46, .{ .at = 0.07, .db = -5, .len = 0.9 }) }),
    sk(.riven_q, -19, 0.16, 0.22, &.{ l("swd_slash_02", 1.18, .{ .len = 0.26 }), l("rpg_gem_01", 1.15, .{ .at = 0.02, .db = -4, .len = 0.24 }), l("swh_02", 1.25, .{ .db = -5, .len = 0.22 }) }),
    sk(.riven_w, -18, 0.22, 0.30, &.{ l("bfh1_glass_breaking_01", 1.12, .{ .len = 0.34 }), l("p1_bell_02", 0.92, .{ .db = -3, .len = 0.34 }), l("bfh1_hit_06", 0.95, .{ .db = -4, .len = 0.24 }) }),
    sk(.riven_e, -21, 0.15, 0.14, &.{ l("swh_04", 1.42, .{ .len = 0.24 }), l("shd_01", 1.35, .{ .at = 0.03, .db = -4, .len = 0.24 }) }),
    ul(.riven_r, -14, 0.26, 0.32, &.{ l("bfh1_glass_breaking_06", 0.88, .{ .len = 0.65 }), l("swd_clash_02", 0.95, .{ .at = 0.03, .db = -2, .len = 0.45 }), l("sfx100v2_air_03", 0.85, .{ .rate_end = 1.25, .at = 0.04, .len = 0.6, .db = -4 }) }),
    sk(.fiora_q, -20, 0.16, 0.16, &.{ l("swd_slash_04", 1.65, .{ .hp = 900, .len = 0.20 }), l("chm_02", 1.48, .{ .at = 0.03, .db = -3, .len = 0.26 }) }),
    sk(.fiora_w, -18, 0.24, 0.26, &.{ l("swd_clash_04", 1.18, .{ .len = 0.34 }), l("p1_bell_02", 1.15, .{ .at = 0.02, .db = -2, .len = 0.34 }), l("rp2_metal_ring", 1.25, .{ .at = 0.04, .db = -5, .len = 0.38 }) }),
    sk(.fiora_e, -20, 0.12, 0.18, &.{ l("wep_clash_02", 1.45, .{ .len = 0.20 }), l("swd_slash_01", 1.65, .{ .at = 0.09, .db = -2, .len = 0.20 }) }),
    ul(.fiora_r, -15, 0.28, 0.22, &.{ l("chm_01", 1.0, .{ .len = 0.40 }), l("chm_02", 1.25, .{ .at = 0.09, .db = -2, .len = 0.40 }), l("chm_03", 1.5, .{ .at = 0.18, .db = -1, .len = 0.45 }), l("p1_gong_01", 1.2, .{ .at = 0.22, .db = -4, .len = 0.6 }) }),
    sk(.irelia_q, -20, 0.14, 0.16, &.{ l("rp2_unsheathe_01", 1.45, .{ .hp = 800, .len = 0.20 }), l("swh_01", 1.72, .{ .len = 0.18, .db = -4 }) }),
    sk(.irelia_w, -19, 0.20, 0.18, &.{ l("p1_dishes_01", 1.28, .{ .rev = true, .len = 0.34 }), l("rpg_gem_02", 1.25, .{ .at = 0.12, .db = -4, .len = 0.30 }) }),
    sk(.irelia_e, -19, 0.20, 0.22, &.{ l("wep_clash_03", 1.65, .{ .len = 0.22 }), l("p1_glass_02", 1.72, .{ .at = 0.03, .db = -3, .len = 0.26 }), l("chm_04", 1.55, .{ .at = 0.06, .db = -5, .len = 0.30 }) }),
    ul(.irelia_r, -14, 0.26, 0.26, &.{ l("bfh1_glass_breaking_01", 1.25, .{ .len = 0.55 }), l("swd_clash_05", 1.35, .{ .at = 0.04, .len = 0.45 }), l("p1_dishes_04", 1.5, .{ .at = 0.12, .db = -3, .len = 0.35 }), l("p1_gong_01", 1.25, .{ .at = 0.08, .db = -5, .len = 0.6 }) }),
    sk(.camille_q, -19, 0.14, 0.25, &.{ l("wep_clash_01", 1.48, .{ .hp = 600, .len = 0.22 }), l("mw_metal_hit_01", 1.25, .{ .at = 0.03, .db = -2, .len = 0.20 }), l("chm_03", 1.75, .{ .at = 0.04, .db = -6, .len = 0.24 }) }),
    sk(.camille_w, -20, 0.14, 0.18, &.{ l("swd_slash_06", 1.15, .{ .len = 0.32 }), l("mw_metal_sheet", 1.28, .{ .at = 0.04, .db = -5, .len = 0.26 }) }),
    sk(.camille_e, -19, 0.14, 0.20, &.{ l("chn_02", 1.55, .{ .len = 0.30, .hp = 700 }), l("krpg_latch", 1.35, .{ .at = 0.04, .db = -3, .len = 0.18 }), l("swh_04", 1.45, .{ .at = 0.10, .len = 0.24, .db = -4 }) }),
    ul(.camille_r, -14, 0.26, 0.32, &.{ l("mw_metal_slam", 0.78, .{ .len = 0.45 }), l("shd_03", 0.85, .{ .at = 0.03, .len = 0.55 }), l("p1_gong_01", 0.85, .{ .at = 0.06, .db = -3, .len = 0.65 }), l("bfh1_glass_breaking_06", 1.1, .{ .at = 0.05, .db = -7, .len = 0.48 }) }),
    sk(.darius_q, -18, 0.16, 0.35, &.{ l("swd_slash_05", 0.58, .{ .lp = 2800, .len = 0.38 }), l("swh_07", 0.68, .{ .len = 0.36, .db = -4 }), l("bfh1_hit_06", 0.70, .{ .at = 0.08, .db = -2, .len = 0.28 }) }),
    sk(.darius_w, -18, 0.12, 0.34, &.{ l("bfh1_hit_02", 0.78, .{ .len = 0.28 }), l("krpg_chop", 0.72, .{ .db = -2, .len = 0.24 }), l("bfh1_breaking_01", 0.90, .{ .db = -4, .len = 0.26 }) }),
    sk(.darius_e, -19, 0.14, 0.28, &.{ l("mw_metal_hit_02", 0.68, .{ .len = 0.28 }), l("bfh1_rock_falling_02", 0.75, .{ .at = 0.04, .db = -3, .len = 0.28 }), l("p1_slam_02", 0.80, .{ .at = 0.06, .db = -4, .len = 0.26 }) }),
    ul(.darius_r, -12, 0.26, 0.40, &.{ l("p1_slam_02", 0.54, .{ .len = 0.48 }), l("bfh1_hit_02", 0.50, .{ .db = 1, .len = 0.46 }), l("mw_metal_slam", 0.60, .{ .at = 0.03, .db = -2, .len = 0.50 }), l("p1_gong_02", 0.56, .{ .at = 0.05, .db = -3, .len = 0.75 }) }),
    sk(.mordekaiser_q, -17, 0.24, 0.36, &.{ l("mw_hammer_01", 0.58, .{ .len = 0.38 }), l("p1_pot_02", 0.55, .{ .at = 0.02, .db = -1, .len = 0.36 }), l("p1_gong_02", 0.44, .{ .at = 0.03, .db = -5, .len = 0.55 }) }),
    sk(.mordekaiser_w, -19, 0.24, 0.24, &.{ l("rp2_chainmail", 0.72, .{ .len = 0.36 }), l("p1_pot_01", 0.62, .{ .at = 0.02, .db = -2, .len = 0.34 }), l("ghs_breath", 0.68, .{ .lp = 1400, .len = 0.46, .out = 0.2, .db = -6 }) }),
    sk(.mordekaiser_e, -19, 0.22, 0.26, &.{ l("rp2_shade_01", 0.68, .{ .lp = 1800, .len = 0.46 }), l("mw_metal_hit_03", 0.62, .{ .at = 0.08, .db = -3, .len = 0.36 }) }),
    ul(.mordekaiser_r, -12, 0.32, 0.36, &.{ l("p1_gong_02", 0.36, .{ .len = 1.1 }), l("ghs_breath", 0.52, .{ .at = 0.03, .len = 1.0, .out = 0.4, .db = -3 }), l("sfx100v2_thunder_01", 0.66, .{ .at = 0.05, .len = 1.2, .out = 0.5, .db = -4 }) }),
    sk(.volibear_q, -18, 0.16, 0.30, &.{ l("cr1_roar_02", 0.92, .{ .len = 0.38 }), l("elc_crackle", 1.25, .{ .at = 0.04, .len = 0.36, .db = -4 }) }),
    sk(.volibear_w, -18, 0.14, 0.36, &.{ l("rp2_bite_01", 0.80, .{ .len = 0.26 }), l("p1_slam_02", 0.88, .{ .db = -2, .len = 0.26 }), l("elc_hit", 1.35, .{ .at = 0.03, .db = -4, .len = 0.22 }) }),
    sk(.volibear_e, -16, 0.24, 0.36, &.{ l("spl_elec_01", 0.95, .{ .len = 0.65, .out = 0.3 }), l("sfx100v2_thunder_01", 1.22, .{ .at = 0.03, .len = 0.78, .out = 0.35, .db = -3 }), l("elc_boom", 0.92, .{ .at = 0.04, .db = -4, .len = 0.42 }) }),
    ul(.volibear_r, -12, 0.30, 0.42, &.{ l("cr2_roar_04", 0.76, .{ .len = 0.75, .out = 0.25 }), l("sfx100v2_thunder_01", 0.82, .{ .at = 0.03, .len = 1.15, .out = 0.5 }), l("elc_boom", 0.70, .{ .at = 0.04, .db = -1, .len = 0.65 }), l("bfh1_rock_breaking_01", 0.65, .{ .at = 0.06, .db = -3, .len = 0.55 }) }),
    sk(.sett_q, -18, 0.10, 0.38, &.{ l("bfh1_hit_02", 1.05, .{ .len = 0.22 }), l("p1_slam_04", 1.08, .{ .at = 0.04, .db = -2, .len = 0.22 }), l("mw_wood_hammer_02", 0.92, .{ .db = -4, .len = 0.20 }) }),
    ul(.sett_w, -13, 0.22, 0.40, &.{ l("bg_cannon_02", 0.82, .{ .len = 0.62, .out = 0.25 }), l("bfh1_hit_02", 0.62, .{ .db = 1, .len = 0.40 }), l("rpg_spell_fire_03", 0.88, .{ .at = 0.03, .len = 0.55, .db = -3 }) }),
    sk(.sett_e, -18, 0.14, 0.34, &.{ l("p1_slam_02", 0.82, .{ .len = 0.28 }), l("bfh1_hit_08", 0.78, .{ .at = 0.03, .len = 0.26 }), l("cr2_stomp", 0.90, .{ .at = 0.05, .db = -3, .len = 0.28 }) }),
    ul(.sett_r, -12, 0.28, 0.42, &.{ l("p1_explosion", 0.48, .{ .len = 0.78 }), l("cr2_stomp", 0.65, .{ .at = 0.02, .db = 1, .len = 0.55 }), l("bfh1_rock_breaking_01", 0.55, .{ .at = 0.06, .len = 0.60 }), l("bfh1_rock_falling_01", 0.65, .{ .at = 0.16, .db = -3, .len = 0.55 }) }),
};

pub fn fill(t: *[cues.count]Sound, set: *[cues.count]bool) void {
    cues.fillTable(t, set, &core_cues);
    inline for (waves) |W| cues.fillTable(t, set, &W.entries);
}
