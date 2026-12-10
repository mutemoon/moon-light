//! Every sound in the game: which recorded clips it is cut from, how they are edited, and how it plays.
//! Clips are CC0 recordings (clips/CREDITS.md); nothing here is synthesised. Rules: docs/art.md#声音.

const hero_cues = @import("hero_cues.zig");

pub const Cue = enum(u8) {
    // interface & pings
    ui_hover, ui_click, ui_deny, shop_open, shop_close, buy, sell, learn, gold, potion,
    ping_omw, ping_danger, ping_missing, ping_assist,
    // match & announcer, not placed in the world
    match_start, level_up, kill_mine, kill_ours, kill_theirs, died, tower_ours, tower_theirs, win, lose, tower_warn, heartbeat,
    first_blood, multi_kill, boss_spawn, boss_slain,
    // world
    step, step_water, blink, recall, recall_done, respawn, minion_hit, minion_die, ranged_shot, siege_shot, siege_hit, tower_shot, tower_hit, tower_fall, core_fall,
    hero_die, swing, swing_blade, swing_heavy, swing_fist, hit, hit_blade, hit_fire, hit_thunder, crit, stone_hit, skill_hit, struck, cancel, ward_place,
    // 磐
    q_cast, q_hit, w_cast, w_hit, e_cast, e_dash, e_hit, r_cast, r_burst, r_return,
    // 10 other heroes (hero_cues.zig)
    ash_q, ash_w, ash_e, ash_r,
    aatrox_q, aatrox_w, aatrox_e, aatrox_r,
    riven_q, riven_w, riven_e, riven_r,
    fiora_q, fiora_w, fiora_e, fiora_r,
    irelia_q, irelia_w, irelia_e, irelia_r,
    camille_q, camille_w, camille_e, camille_r,
    darius_q, darius_w, darius_e, darius_r,
    mordekaiser_q, mordekaiser_w, mordekaiser_e, mordekaiser_r,
    volibear_q, volibear_w, volibear_e, volibear_r,
    sett_q, sett_w, sett_e, sett_r,
    // beds & music
    night, river, kiln_bed, forest_bed, music_bed,
};

/// One clip laid into a take. Seconds count from the clip's own onset and are measured after the pitch change.
pub const Layer = struct {
    clip: []const u8,
    at: f32 = 0,
    from: f32 = 0,
    len: f32 = 30,
    rate: f32 = 1, // tape speed: pitch and length together
    db: f32 = 0, // relative to other layers; every clip is first brought to one loudness
    hp: f32 = 0, // high-pass, Hz
    lp: f32 = 0, // low-pass, Hz
    in: f32 = 0.001,
    out: f32 = 0.03,
    rev: bool = false, // backwards, for breaths in
};

pub const Bus = enum(u8) { ui, world, bed, music, announce };

pub const Sound = struct {
    takes: []const []const Layer,
    level: f32, // loudest 50 ms, dBFS
    room: f32 = 0, // share of open-air tail
    drive: f32 = 0, // saturation, glues layers and adds weight
    loop: f32 = 0, // seconds of crossfade; 0 = one-shot
    bus: Bus = .world,
    far: f32 = 2000, // units until silent
    jitter: f32 = 0.06, // pitch spread per play
    gap: f32 = 0.04, // seconds before it may play again
    max: u8 = 4, // voices at once
};

fn ui(level: f32, takes: []const []const Layer) Sound {
    return .{ .takes = takes, .level = level, .bus = .ui, .jitter = 0.02, .max = 2 };
}
/// Placed nowhere, heard everywhere, rare.
fn news(level: f32, room: f32, takes: []const []const Layer) Sound {
    return .{ .takes = takes, .level = level, .room = room, .bus = .announce, .jitter = 0, .gap = 0.5, .max = 2 };
}
fn big(level: f32, takes: []const []const Layer) Sound {
    return .{ .takes = takes, .level = level, .room = 0.22, .drive = 0.35, .far = 2600, .jitter = 0.04, .max = 3 };
}

pub fn sound(c: Cue) *const Sound {
    return &table[@intFromEnum(c)];
}
const table = blk: {
    @setEvalBranchQuota(120000);
    var t: [count]Sound = undefined;
    for (&t, 0..) |*s, i| s.* = def(@enumFromInt(i));
    break :blk t;
};
fn def(c: Cue) Sound {
    return switch (c) {
        // Old timber under a light hand.
        .ui_hover => ui(-40, &.{&.{.{ .clip = "rpg_wood_02", .rate = 1.35, .lp = 5000, .out = 0.02 }}}),
        .ui_click => ui(-30, &.{&.{ .{ .clip = "mw_wood_hit_07", .rate = 1.1 }, .{ .clip = "rpg_item_wood_02", .rate = 1.2, .db = -8 } }}),
        .ui_deny => ui(-29, &.{&.{ .{ .clip = "mw_wood_hit_09", .rate = 1.1 }, .{ .clip = "mw_wood_hit_09", .rate = 0.92, .at = 0.1, .db = -3 } }}),
        .shop_open => ui(-28, &.{&.{ .{ .clip = "p1_wooded_box_open" }, .{ .clip = "rpg_book_02", .at = 0.05, .db = -10 } }}),
        .shop_close => ui(-29, &.{&.{.{ .clip = "mw_wood_close_02" }}}),
        .buy => ui(-25, &.{ &.{ .{ .clip = "rpg_item_coins_01" }, .{ .clip = "rpg_item_wood_02", .at = 0.07, .rate = 0.85, .db = -4 } }, &.{ .{ .clip = "rpg_item_coins_02", .rate = 1.05 }, .{ .clip = "rpg_item_wood_02", .at = 0.09, .rate = 0.8, .db = -4 } } }),
        .sell => ui(-26, &.{&.{.{ .clip = "rpg_item_coins_03", .rate = 0.92 }}}),
        .learn => ui(-25, &.{&.{ .{ .clip = "mw_wood_hit_07", .rate = 0.9, .db = -4 }, .{ .clip = "p1_glass_02", .at = 0.05, .rate = 0.9 }, .{ .clip = "p1_glass_02", .at = 0.13, .rate = 1.35, .db = -3 } }}),
        .gold => ui(-31, &.{ &.{.{ .clip = "rpg_item_coins_01", .rate = 1.2, .len = 0.16, .lp = 6500 }}, &.{.{ .clip = "rpg_item_coins_03", .rate = 1.25, .len = 0.16, .lp = 6500 }} }),
        .potion => ui(-28, &.{&.{ .{ .clip = "p1_plop_02" }, .{ .clip = "loop_water_boiling", .at = 0.08, .len = 0.45, .out = 0.2, .rate = 1.5, .db = -6 } }}),
        .ping_omw => ui(-22, &.{&.{ .{ .clip = "p1_bell_02", .rate = 1.2 }, .{ .clip = "p1_bell_02", .rate = 1.6, .at = 0.11, .db = -1 } }}),
        .ping_danger => ui(-20, &.{&.{ .{ .clip = "p1_bell_02", .rate = 0.72 }, .{ .clip = "p1_bell_02", .rate = 0.96, .at = 0.1, .db = -1 }, .{ .clip = "p1_bell_02", .rate = 0.72, .at = 0.2, .db = -2 } }}),
        .ping_missing => ui(-22, &.{&.{ .{ .clip = "p1_glass_02", .rate = 1.05 }, .{ .clip = "p1_glass_02", .rate = 1.38, .at = 0.14, .db = -2 } }}),
        .ping_assist => ui(-21, &.{&.{ .{ .clip = "p1_gong_01", .rate = 1.4 }, .{ .clip = "p1_bell_02", .rate = 1.35, .at = 0.09, .db = -3 } }}),
        .ward_place => .{ .takes = &.{&.{ .{ .clip = "mw_wood_hit_07", .rate = 1.15 }, .{ .clip = "p1_glass_02", .rate = 1.25, .at = 0.04, .db = -4 } }}, .level = -24, .room = 0.18, .far = 1800, .max = 3 },

        // Struck bronze carries the news; its pitch tells good from bad.
        .match_start => news(-20, 0.3, &.{&.{ .{ .clip = "p1_gong_02", .rate = 0.55 }, .{ .clip = "p1_gong_01", .rate = 0.5, .at = 0.03, .db = -6, .lp = 2500 } }}),
        .first_blood => news(-16, 0.34, &.{&.{ .{ .clip = "p1_gong_01", .rate = 0.65 }, .{ .clip = "p1_gong_01", .rate = 0.98, .at = 0.14 }, .{ .clip = "p1_gong_01", .rate = 1.3, .at = 0.28 }, .{ .clip = "bfh1_hit_02", .rate = 0.65, .db = -2 } }}),
        .multi_kill => news(-16, 0.32, &.{&.{ .{ .clip = "p1_bell_02", .rate = 0.9 }, .{ .clip = "p1_bell_02", .rate = 1.2, .at = 0.1 }, .{ .clip = "p1_gong_01", .rate = 1.15, .at = 0.18, .db = -1 } }}),
        .boss_spawn => news(-18, 0.38, &.{&.{ .{ .clip = "sfx100v2_thunder_01", .rate = 0.72, .len = 2.0, .out = 0.9, .db = -4 }, .{ .clip = "p1_gong_02", .rate = 0.42, .at = 0.12 }, .{ .clip = "p1_gong_01", .rate = 0.63, .at = 0.45, .db = -4 } }}),
        .boss_slain => news(-15, 0.36, &.{&.{ .{ .clip = "p1_gong_01", .rate = 0.55 }, .{ .clip = "p1_gong_01", .rate = 0.82, .at = 0.18 }, .{ .clip = "p1_gong_01", .rate = 1.1, .at = 0.36 }, .{ .clip = "sfx100v2_thunder_01", .rate = 0.9, .len = 1.6, .out = 0.8, .db = -5 } }}),
        .level_up => news(-23, 0.25, &.{&.{ .{ .clip = "p1_gong_01", .rate = 0.8, .db = -6 }, .{ .clip = "p1_gong_01", .rate = 1.0, .at = 0.11, .db = -4 }, .{ .clip = "p1_gong_01", .rate = 1.2, .at = 0.22, .db = -2 }, .{ .clip = "p1_gong_01", .rate = 1.6, .at = 0.33 }, .{ .clip = "rpg_spell_fire_01", .db = -12, .hp = 500 } }}),
        .kill_mine => news(-18, 0.28, &.{&.{ .{ .clip = "p1_gong_01", .rate = 0.75 }, .{ .clip = "p1_gong_01", .rate = 1.125, .at = 0.12, .db = -1 }, .{ .clip = "p1_dishes_04", .rate = 0.75, .db = -5 }, .{ .clip = "bfh1_hit_02", .rate = 0.7, .db = -4 } }}),
        .kill_ours => news(-26, 0.28, &.{&.{ .{ .clip = "p1_gong_01", .rate = 0.9 }, .{ .clip = "p1_gong_01", .rate = 1.125, .at = 0.14, .db = -3 } }}),
        .kill_theirs => news(-26, 0.28, &.{&.{ .{ .clip = "p1_gong_02", .rate = 0.75 }, .{ .clip = "p1_gong_02", .rate = 0.63, .at = 0.2, .db = -3 } }}),
        .died => news(-19, 0.35, &.{&.{ .{ .clip = "p1_gong_02", .rate = 0.42, .db = -1 }, .{ .clip = "p1_pot_02", .rate = 0.6 }, .{ .clip = "rpg_spell_fire_07", .rate = 0.6, .at = 0.25, .db = -6, .lp = 1500, .out = 0.4 } }}),
        .tower_ours => news(-21, 0.3, &.{&.{ .{ .clip = "p1_gong_02", .rate = 0.6 }, .{ .clip = "p1_gong_02", .rate = 0.5, .at = 0.32 } }}),
        .tower_theirs => news(-21, 0.3, &.{&.{ .{ .clip = "p1_gong_01", .rate = 0.67 }, .{ .clip = "p1_gong_01", .rate = 1.0, .at = 0.26 } }}),
        .win => news(-17, 0.35, &.{&.{ .{ .clip = "p1_gong_01", .rate = 0.6 }, .{ .clip = "p1_gong_01", .rate = 0.75, .at = 0.3 }, .{ .clip = "p1_gong_01", .rate = 0.9, .at = 0.6 }, .{ .clip = "p1_gong_01", .rate = 1.2, .at = 1.0 }, .{ .clip = "p1_gong_02", .rate = 0.6, .at = 1.0, .db = -3 }, .{ .clip = "p1_dishes_02", .rate = 0.7, .at = 1.0, .db = -8, .rev = true } }}),
        .lose => news(-18, 0.35, &.{&.{ .{ .clip = "p1_gong_02", .rate = 0.6 }, .{ .clip = "p1_gong_02", .rate = 0.5, .at = 0.5 }, .{ .clip = "p1_gong_02", .rate = 0.4, .at = 1.05 }, .{ .clip = "bfh1_rock_falling_03", .rate = 0.6, .at = 1.1, .db = -8 } }}),
        .tower_warn => news(-24, 0.1, &.{&.{ .{ .clip = "p1_bell_02", .rate = 0.5, .lp = 4500 }, .{ .clip = "p1_bell_02", .rate = 0.5, .at = 0.16, .lp = 4500, .db = -2 } }}),
        .heartbeat => .{ .takes = &.{&.{ .{ .clip = "bfh1_wood_hit_02", .rate = 0.62, .lp = 220 }, .{ .clip = "bfh1_wood_hit_02", .rate = 0.55, .at = 0.27, .lp = 180, .db = -4 }, .{ .clip = "bfh1_wood_hit_02", .rate = 0.5, .at = 0.95, .len = 0.2, .db = -60 } }}, .level = -25, .loop = 0.02, .bus = .ui, .jitter = 0 },

        // World. Fired clay is dry and mid-heavy: cut the glassy top, keep the crack.
        .step => .{ .takes = &.{ step("mw_wood_hit_09", "rpg_stones_04", 0.86), step("sfx100v2_footstep_wood_01", "sfx100v2_stones_02", 0.8), step("mw_wood_hit_09", "rpg_item_stone_04", 0.78), step("sfx100v2_footstep_wood_02", "rpg_stones_04", 0.74) }, .level = -35, .far = 1400, .max = 3 },
        .step_water => .{ .takes = &.{ &.{.{ .clip = "sfx100v2_footstep_wet_01", .rate = 0.8 }}, &.{.{ .clip = "sfx100v2_footstep_wet_02", .rate = 0.85 }}, &.{.{ .clip = "sfx100v2_footstep_wet_03", .rate = 0.8 }} }, .level = -34, .far = 1400, .max = 3 },
        .blink => .{ .takes = &.{&.{ .{ .clip = "sfx100v2_air_02", .rate = 1.1, .rev = true, .len = 0.25, .db = -3, .hp = 400 }, .{ .clip = "p1_glass_02", .at = 0.1, .rate = 0.8 }, .{ .clip = "sfx100v2_hit_02", .at = 0.1, .rate = 0.8, .db = -4 } }}, .level = -20, .room = 0.2, .far = 2200 },
        .recall => .{ .takes = &.{&.{ .{ .clip = "loop_water_boiling", .rate = 0.5, .lp = 500, .len = 7 }, .{ .clip = "sfx100v2_air_01", .rate = 0.5, .lp = 1800, .db = -14, .len = 5 } }}, .level = -31, .loop = 1, .jitter = 0 },
        .recall_done => .{ .takes = &.{&.{ .{ .clip = "sfx100v2_air_02", .rate = 0.7, .rev = true, .len = 0.5, .db = -8 }, .{ .clip = "p1_gong_01", .rate = 0.9, .at = 0.25 }, .{ .clip = "p1_glass_02", .rate = 0.6, .at = 0.28, .db = -5 } }}, .level = -23, .room = 0.3 },
        .respawn => .{ .takes = &.{&.{ .{ .clip = "p1_dishes_02", .rate = 0.75, .rev = true, .db = -4 }, .{ .clip = "rpg_spell_fire_05", .rate = 0.8, .at = 0.2, .lp = 3500 }, .{ .clip = "p1_gong_01", .rate = 0.75, .at = 0.45, .db = -4 } }}, .level = -22, .room = 0.25 },

        .minion_hit => .{ .takes = &.{ &.{ .{ .clip = "bfh1_rock_hit_01" }, .{ .clip = "mw_wood_hit_05", .db = -4, .rate = 1.3 } }, &.{.{ .clip = "rpg_stones_04", .rate = 1.15, .len = 0.12 }}, &.{ .{ .clip = "rpg_item_wood_03", .rate = 1.2, .len = 0.14 }, .{ .clip = "bfh1_rock_hit_01", .rate = 1.2, .db = -5 } }, &.{.{ .clip = "rpg_item_stone_04", .rate = 0.9, .len = 0.14, .lp = 6000 }} }, .level = -36, .far = 1500, .jitter = 0.12, .gap = 0.07, .max = 3 },
        .minion_die => .{ .takes = &.{ &.{ .{ .clip = "p1_dishes_04", .rate = 0.95, .lp = 6000 }, .{ .clip = "bfh1_rock_falling_08", .rate = 0.9, .db = -3 } }, &.{ .{ .clip = "p1_dishes_01", .rate = 0.85, .lp = 6000, .from = 0.2, .len = 0.3 }, .{ .clip = "bfh1_hit_10", .db = -4 } }, &.{ .{ .clip = "bfh1_breaking_02", .rate = 1.05 }, .{ .clip = "p1_dishes_03", .rate = 1.0, .db = -6, .len = 0.4, .lp = 6000 } } }, .level = -29, .far = 1600, .jitter = 0.1, .gap = 0.06 },
        .ranged_shot => .{ .takes = &.{ &.{ .{ .clip = "sfx100v2_air_03", .rate = 1.2, .lp = 5000 }, .{ .clip = "mw_wood_hit_06", .db = -6 } }, &.{ .{ .clip = "sfx100v2_air_03", .rate = 1.05, .lp = 5000 }, .{ .clip = "rpg_wood_02", .db = -6 } } }, .level = -38, .far = 1300, .jitter = 0.12, .gap = 0.09, .max = 2 },
        .siege_shot => .{ .takes = &.{&.{ .{ .clip = "mw_wood_hammer_02", .rate = 0.6 }, .{ .clip = "rpg_spell_fire_01", .rate = 1.2, .len = 0.3, .db = -7, .lp = 4000 } }}, .level = -27, .room = 0.12 },
        .siege_hit => .{ .takes = &.{&.{ .{ .clip = "bfh1_breaking_03", .rate = 0.8 }, .{ .clip = "bfh1_hit_06", .rate = 0.7, .db = -2 } }}, .level = -27, .room = 0.12 },
        .tower_shot => .{ .takes = &.{ &.{ .{ .clip = "rpg_spell_fire_06", .rate = 0.85, .len = 0.5, .out = 0.2 }, .{ .clip = "p1_slam_02", .rate = 0.75, .db = 1 }, .{ .clip = "p1_glass_02", .rate = 0.5, .db = -10 } }, &.{ .{ .clip = "rpg_spell_fire_02", .rate = 0.85, .len = 0.5, .out = 0.2 }, .{ .clip = "p1_slam_02", .rate = 0.7, .db = 1 }, .{ .clip = "p1_glass_02", .rate = 0.46, .db = -10 } } }, .level = -21, .room = 0.15, .drive = 0.2, .far = 2300, .jitter = 0.03 },
        .tower_hit => .{ .takes = &.{&.{ .{ .clip = "bfh1_breaking_03", .rate = 0.8 }, .{ .clip = "rpg_spell_fire_07", .rate = 0.9, .db = -2 }, .{ .clip = "p1_dishes_04", .rate = 0.7, .db = -8 } }}, .level = -21, .room = 0.12, .drive = 0.2 },
        .tower_fall => big(-13, &.{&.{ .{ .clip = "bfh1_hit_02", .rate = 0.55 }, .{ .clip = "bfh1_rock_breaking_01", .rate = 0.55, .db = -1 }, .{ .clip = "bfh1_rock_falling_01", .rate = 0.55, .at = 0.3, .db = -2 }, .{ .clip = "bfh1_falling_04", .rate = 0.6, .at = 0.45, .db = -5, .lp = 5000 }, .{ .clip = "bfh1_rock_falling_03", .rate = 0.6, .at = 1.0, .db = -5 }, .{ .clip = "p1_dishes_03", .rate = 0.5, .at = 0.15, .db = -7 }, .{ .clip = "sfx100v2_thunder_01", .rate = 0.9, .len = 2.2, .db = -5, .out = 1 } }}),
        .core_fall => big(-11, &.{&.{ .{ .clip = "bfh1_hit_02", .rate = 0.45 }, .{ .clip = "p1_explosion", .rate = 0.4, .db = -1 }, .{ .clip = "bfh1_glass_breaking_01", .rate = 0.5, .db = -4, .lp = 6000 }, .{ .clip = "bfh1_glass_breaking_06", .rate = 0.45, .at = 0.3, .db = -7 }, .{ .clip = "bfh1_rock_breaking_01", .rate = 0.45, .at = 0.1 }, .{ .clip = "bfh1_rock_falling_01", .rate = 0.45, .at = 0.6, .db = -2 }, .{ .clip = "p1_gong_02", .rate = 0.35, .at = 0.1, .db = -4 }, .{ .clip = "sfx100v2_thunder_01", .rate = 0.75, .len = 4, .db = -4, .out = 2 } }}),

        .hero_die => big(-18, &.{&.{ .{ .clip = "bfh1_hit_06", .rate = 0.6 }, .{ .clip = "bfh1_rock_breaking_01", .rate = 0.8, .db = -2 }, .{ .clip = "p1_dishes_03", .rate = 0.65, .at = 0.04, .db = -3 }, .{ .clip = "bfh1_falling_05", .rate = 0.8, .at = 0.2, .db = -7, .lp = 5000 } }}),
        .swing => .{ .takes = &.{ &.{.{ .clip = "sfx100v2_air_03", .rate = 0.62, .lp = 3200 }}, &.{.{ .clip = "rpg_blade_02", .rate = 0.55, .lp = 2800 }}, &.{.{ .clip = "sfx100v2_air_03", .rate = 0.52, .lp = 3000 }} }, .level = -31, .far = 1500, .max = 3 },
        .hit => .{ .takes = &.{ blow("bfh1_hit_06", "bfh1_rock_hit_01", 0.8), blow("bfh1_hit_08", "bfh1_rock_falling_08", 0.75), blow("sfx100v2_hit_01", "rpg_stones_04", 0.8), blow("sfx100v2_hit_02", "bfh1_hit_10", 0.78) }, .level = -23, .room = 0.08, .drive = 0.25, .far = 1800 },
        .crit => .{ .takes = &.{ &.{ .{ .clip = "bfh1_hit_02", .rate = 0.85 }, .{ .clip = "bfh1_hit_06", .rate = 0.65 }, .{ .clip = "bfh1_rock_breaking_03", .rate = 0.75, .db = -3 }, .{ .clip = "p1_dishes_04", .rate = 0.75, .db = -6 } }, &.{ .{ .clip = "bfh1_hit_02", .rate = 0.8 }, .{ .clip = "bfh1_hit_08", .rate = 0.65 }, .{ .clip = "bfh1_breaking_01", .rate = 0.85, .db = -4, .len = 0.5 }, .{ .clip = "p1_dishes_04", .rate = 0.68, .db = -6 } } }, .level = -19, .room = 0.14, .drive = 0.35, .far = 2000 },
        .stone_hit => .{ .takes = &.{ &.{ .{ .clip = "bfh1_rock_falling_02", .rate = 0.75 }, .{ .clip = "mw_wood_hit_08", .rate = 0.7, .db = -3 } }, &.{ .{ .clip = "bfh1_hit_01", .rate = 0.75 }, .{ .clip = "bfh1_rock_hit_01", .rate = 0.7, .db = -2 }, .{ .clip = "mw_wood_hit_08", .rate = 0.62, .db = -3 } } }, .level = -26, .room = 0.1, .drive = 0.2, .gap = 0.07 },
        .skill_hit => .{ .takes = &.{ &.{ .{ .clip = "bfh1_breaking_02", .rate = 0.8 }, .{ .clip = "bfh1_hit_08", .rate = 0.75, .db = -2 } }, &.{ .{ .clip = "bfh1_breaking_03", .rate = 0.85 }, .{ .clip = "bfh1_hit_06", .rate = 0.75, .db = -2 } } }, .level = -25, .gap = 0.06, .max = 3 },
        // Under the attacker's blow: the shell taking it.
        .struck => ui(-28, &.{ &.{ .{ .clip = "p1_pot_01", .rate = 0.8 }, .{ .clip = "p1_dishes_01", .rate = 0.7, .from = 0.2, .len = 0.2, .db = -9, .lp = 5000 } }, &.{ .{ .clip = "p1_pot_01", .rate = 0.7 }, .{ .clip = "p1_dishes_04", .rate = 0.65, .len = 0.2, .db = -9, .lp = 5000 } } }),
        .cancel => .{ .takes = &.{&.{ .{ .clip = "rpg_spell_fire_07", .rate = 1.1, .len = 0.3, .out = 0.2, .lp = 2500 }, .{ .clip = "rpg_item_stone_03", .rate = 0.8, .from = 0.1, .db = -6 } }}, .level = -27 },

        // 磐: gather 55%, strike, cool. The windups end exactly on their hits (data.zig windup).
        .q_cast => .{ .takes = &.{&.{ .{ .clip = "rpg_stones_03", .rate = 1.3, .rev = true, .len = 0.34, .in = 0.2, .lp = 4500 }, .{ .clip = "mw_wood_cracking_02", .rate = 0.6, .db = -5, .len = 0.3 } }}, .level = -28, .max = 3 },
        .q_hit => big(-17, &.{ &.{ .{ .clip = "bfh1_hit_02", .rate = 0.75 }, .{ .clip = "bfh1_rock_breaking_01", .rate = 0.8 }, .{ .clip = "p1_dishes_04", .rate = 0.7, .at = 0.02, .db = -5 }, .{ .clip = "bfh1_rock_falling_01", .rate = 0.8, .at = 0.06, .db = -5 } }, &.{ .{ .clip = "bfh1_hit_02", .rate = 0.7 }, .{ .clip = "bfh1_rock_breaking_01", .rate = 0.74 }, .{ .clip = "p1_dishes_03", .rate = 0.75, .at = 0.02, .db = -6, .len = 0.4 }, .{ .clip = "bfh1_rock_falling_03", .rate = 0.85, .at = 0.06, .db = -6 } } }),
        .w_cast => .{ .takes = &.{&.{ .{ .clip = "p1_dishes_02", .rate = 0.9, .rev = true, .len = 0.24, .in = 0.12 }, .{ .clip = "rpg_item_stone_01", .rate = 1.2, .len = 0.24, .db = -3 } }}, .level = -28, .max = 3 },
        .w_hit => .{ .takes = &.{&.{ .{ .clip = "p1_gong_01", .rate = 0.6 }, .{ .clip = "p1_gong_01", .rate = 0.9, .at = 0.05, .db = -5 }, .{ .clip = "p1_glass_02", .rate = 0.55, .at = 0.02, .db = -6 }, .{ .clip = "sfx100v2_air_02", .rate = 0.6, .lp = 1800, .db = -9, .in = 0.1 } }}, .level = -21, .room = 0.3, .far = 2000, .jitter = 0.02, .max = 3 },
        .e_cast => .{ .takes = &.{&.{ .{ .clip = "rpg_spell_fire_05", .from = 0.25, .len = 0.26, .in = 0.12, .lp = 3500 }, .{ .clip = "p1_wooden_01", .rate = 0.7, .db = -4 } }}, .level = -27, .max = 3 },
        .e_dash => .{ .takes = &.{&.{ .{ .clip = "rpg_spell_fire_03", .rate = 0.75, .from = 0.25, .len = 0.6, .out = 0.35, .lp = 5000 }, .{ .clip = "loop_rolling", .rate = 1.2, .len = 0.55, .out = 0.3, .db = -2 }, .{ .clip = "sfx100v2_air_02", .rate = 0.6, .len = 0.5, .db = -8, .lp = 3000, .out = 0.3 } }}, .level = -22, .drive = 0.2, .far = 2200 },
        .e_hit => big(-18, &.{&.{ .{ .clip = "bfh1_hit_02", .rate = 0.7 }, .{ .clip = "p1_pot_02", .rate = 0.7, .db = -2 }, .{ .clip = "bfh1_breaking_02", .rate = 0.75, .db = -1 }, .{ .clip = "bfh1_rock_falling_02", .rate = 0.7, .at = 0.05, .db = -4 }, .{ .clip = "p1_dishes_01", .rate = 0.75, .from = 0.2, .db = -8 } }}),
        .r_cast => .{ .takes = &.{&.{ .{ .clip = "rpg_spell_fire_04", .rate = 1.6, .rev = true, .len = 0.6, .in = 0.35, .lp = 4000 }, .{ .clip = "bfh1_rock_falling_09", .rate = 0.8, .db = -8, .lp = 5000, .len = 0.5 }, .{ .clip = "rpg_stones_02", .rate = 1.2, .at = 0.12, .len = 0.45, .db = -6 }, .{ .clip = "bfh1_glass_falling_03", .rate = 0.7, .at = 0.25, .len = 0.34, .db = -10, .lp = 5500 } }}, .level = -23, .room = 0.08, .far = 2400, .max = 3 },
        .r_burst => big(-13, &.{&.{ .{ .clip = "p1_explosion", .rate = 0.6 }, .{ .clip = "bfh1_hit_02", .rate = 0.55, .db = 1 }, .{ .clip = "bfh1_rock_breaking_01", .rate = 0.65 }, .{ .clip = "bfh1_glass_breaking_01", .rate = 0.55, .db = -6, .lp = 6000 }, .{ .clip = "p1_dishes_03", .rate = 0.6, .at = 0.06, .db = -5 }, .{ .clip = "bfh1_rock_falling_03", .rate = 0.7, .at = 0.2, .db = -6 }, .{ .clip = "sfx100v2_thunder_01", .rate = 1.1, .len = 1.5, .db = -9, .out = 0.9 } }}),
        .r_return => big(-18, &.{&.{ .{ .clip = "bfh1_hit_07", .rate = 0.8 }, .{ .clip = "bfh1_hit_10", .rate = 0.7, .db = -3 }, .{ .clip = "p1_dishes_04", .rate = 0.8, .at = 0.04, .db = -4 }, .{ .clip = "p1_dishes_04", .rate = 0.7, .at = 0.09, .db = -5 }, .{ .clip = "bfh1_hit_10", .rate = 0.6, .at = 0.13, .db = -4 }, .{ .clip = "p1_gong_01", .rate = 0.6, .at = 0.14, .db = -3 }, .{ .clip = "rpg_spell_fire_05", .rate = 0.8, .at = 0.1, .db = -7, .lp = 2500 } }}),

        .night => .{ .takes = &.{&.{ .{ .clip = "sfx100v2_air_01", .rate = 0.3, .lp = 420, .hp = 60 }, .{ .clip = "sfx100v2_air_01", .rate = 0.21, .lp = 900, .db = -9, .len = 8.6 } }}, .level = -42, .loop = 1.5, .bus = .bed, .jitter = 0 },
        .river => .{ .takes = &.{&.{.{ .clip = "sfx100v2_loop_water_02", .rate = 0.9, .lp = 3500 }}}, .level = -35, .loop = 1, .bus = .bed, .jitter = 0 },
        .kiln_bed => .{ .takes = &.{&.{ .{ .clip = "loop_water_boiling", .rate = 0.42, .lp = 620, .hp = 80, .len = 6.0 }, .{ .clip = "rpg_spell_fire_05", .rate = 0.52, .lp = 1400, .db = -10, .len = 5.5 } }}, .level = -37, .loop = 1.2, .bus = .bed, .jitter = 0 },
        .forest_bed => .{ .takes = &.{&.{ .{ .clip = "sfx100v2_air_02", .rate = 0.34, .lp = 1100, .hp = 180, .len = 6.0 }, .{ .clip = "sfx100v2_air_03", .rate = 0.28, .lp = 1600, .hp = 260, .at = 1.4, .db = -8, .len = 4.6 } }}, .level = -40, .loop = 1.4, .bus = .bed, .jitter = 0 },
        .music_bed => .{ .takes = &.{&.{
            .{ .clip = "p1_gong_01", .rate = 0.44, .at = 0.0, .len = 3.2, .in = 0.45, .out = 1.2, .lp = 1200, .db = -2 },
            .{ .clip = "p1_glass_02", .rate = 0.66, .at = 1.4, .len = 2.2, .in = 0.2, .out = 0.9, .lp = 2400, .db = -8 },
            .{ .clip = "p1_gong_01", .rate = 0.55, .at = 2.8, .len = 3.0, .in = 0.4, .out = 1.1, .lp = 1300, .db = -3 },
            .{ .clip = "p1_bell_02", .rate = 0.50, .at = 4.2, .len = 2.2, .in = 0.25, .out = 0.9, .lp = 2000, .db = -7 },
            .{ .clip = "p1_gong_02", .rate = 0.37, .at = 5.4, .len = 2.8, .in = 0.5, .out = 1.1, .lp = 950, .db = -4 },
        }}, .level = -34, .room = 0.35, .loop = 1.5, .bus = .music, .jitter = 0 },

        else => hero_cues.def(c),
    };
}

/// A heavy clay foot: body and grit.
fn step(comptime body: []const u8, comptime grit: []const u8, comptime k: f32) []const Layer {
    return &.{ .{ .clip = body, .rate = k, .lp = 700, .len = 0.16 }, .{ .clip = grit, .rate = k + 0.1, .db = -9, .lp = 4500, .len = 0.12 } };
}
/// Hammer into fired clay: weight, crack, chip.
fn blow(comptime body: []const u8, comptime crack: []const u8, comptime k: f32) []const Layer {
    return &.{ .{ .clip = body, .rate = k }, .{ .clip = crack, .rate = k, .db = -2, .lp = 7000 }, .{ .clip = "mw_wood_hit_09", .rate = k, .db = -1 }, .{ .clip = "p1_dishes_04", .rate = k, .len = 0.14, .db = -11, .lp = 5500 } };
}

/// sounds.bin: `count` headers, then i16 mono samples.
pub const rate = 44100;
pub const count = @typeInfo(Cue).@"enum".field_names.len;
pub const max_takes = 4;
pub const Take = extern struct { first: u32, len: u32 };
pub const Header = extern struct { takes: [max_takes]Take, n: u32 };
