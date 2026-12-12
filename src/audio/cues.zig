const std = @import("std");
const hero_cues = @import("hero_cues.zig");

const base_cue_names = [_][]const u8{
    "ui_hover",   "ui_click",       "ui_deny",      "shop_open",   "shop_close",  "buy",       "sell",        "learn",       "gold",        "potion",
    "ping_omw",   "ping_danger",    "ping_missing", "ping_assist", "match_start", "level_up",  "kill_mine",   "kill_ours",   "kill_theirs", "died",
    "tower_ours", "tower_theirs",   "win",          "lose",        "tower_warn",  "heartbeat", "first_blood", "multi_kill",  "boss_spawn",  "boss_slain",
    "step",       "step_water",     "blink",        "recall",      "recall_done", "respawn",   "minion_hit",  "minion_die",  "ranged_shot", "siege_shot",
    "siege_hit",  "tower_shot",     "tower_hit",    "tower_fall",  "core_fall",   "hero_die",  "swing",       "swing_blade", "swing_heavy", "swing_fist",
    "swing_bow",  "swing_gun",      "swing_magic",  "swing_claw",  "swing_chime", "hit",       "hit_blade",   "hit_fire",    "hit_thunder", "hit_arrow",
    "hit_gun",    "hit_magic",      "hit_claw",     "hit_chime",   "crit",        "stone_hit", "skill_hit",   "struck",      "cancel",      "ward_place",
    "proj_block", "proj_intercept", "proj_reflect", "form_swap",   "night",       "river",     "kiln_bed",    "forest_bed",  "music_bed",   "q_cast",
    "q_hit",      "w_cast",         "w_hit",        "e_cast",      "e_dash",      "e_hit",     "r_cast",      "r_burst",     "r_return",
};

const hero_cue_names = [_][]const u8{
    "ash",      "aatrox",       "riven",      "fiora",     "irelia",   "camille",    "darius",  "mordekaiser", "volibear",   "sett",
    "ahri",     "yasuo",        "mel",        "sylas",     "viego",    "jayce",      "elise",   "nidalee",     "gnar",       "hwei",
    "aphelios", "zed",          "orianna",    "gangplank", "braum",    "samira",     "ashe",    "caitlyn",     "corki",      "draven",
    "ezreal",   "graves",       "jhin",       "jinx",      "kaisa",    "kalista",    "lucian",  "missfortune", "nilah",      "quinn",
    "sivir",    "smolder",      "tristana",   "twitch",    "varus",    "vayne",      "xayah",   "zeri",        "akali",      "akshan",
    "diana",    "ekko",         "evelynn",    "fizz",      "katarina", "khazix",     "leblanc", "naafiri",     "pyke",       "qiyana",
    "rengar",   "shaco",        "talon",      "yone",      "anivia",   "annie",      "aurora",  "brand",       "cassiopeia", "heimerdinger",
    "kennen",   "lissandra",    "lux",        "malzahar",  "neeko",    "ryze",       "syndra",  "taliyah",     "teemo",      "twisted_fate",
    "veigar",   "velkoz",       "vex",        "viktor",    "vladimir", "xerath",     "ziggs",   "zoe",         "zyra",       "swain",
    "rumble",   "fiddlesticks", "ivern",      "bard",      "alistar",  "blitzcrank", "janna",   "karma",       "leona",      "lulu",
    "milio",    "morgana",      "nami",       "nautilus",  "rakan",    "rell",       "renata",  "senna",       "seraphine",  "sona",
    "soraka",   "tahm_kench",   "taric",      "thresh",    "yuumi",    "zilean",     "amumu",   "galio",       "maokai",     "nunu",
    "ornn",     "rammus",       "sejuani",    "shen",      "sion",     "skarner",    "zac",     "drmundo",     "garen",      "gragas",
    "gwen",     "illaoi",       "jarvan",     "jax",       "kayle",    "kled",       "nasus",   "olaf",        "pantheon",   "renekton",
    "singed",   "trundle",      "tryndamere", "belveth",   "briar",    "hecarim",    "kayn",    "kindred",     "leesin",     "masteryi",
    "nocturne", "reksai",       "shyvana",    "udyr",      "urgot",    "vi",         "warwick", "wukong",      "yorick",
};

const cue_names = blk: {
    @setEvalBranchQuota(50_000);
    var names: [base_cue_names.len + hero_cue_names.len * 4][]const u8 = undefined;
    for (base_cue_names, 0..) |n, i| names[i] = n;
    for (hero_cue_names, 0..) |h, hi| {
        for ([4][]const u8{ "_q", "_w", "_e", "_r" }, 0..) |suf, si| {
            names[base_cue_names.len + hi * 4 + si] = h ++ suf;
        }
    }
    break :blk names;
};

pub const Cue = @Enum(u16, .exhaustive, &cue_names, &std.simd.iota(u16, cue_names.len));

pub const hero_cue_base: u16 = @backingInt(Cue.ash_q);
pub const warden_cue_base: u16 = @backingInt(Cue.q_cast);

pub const Layer = struct { clip: []const u8, at: f32 = 0, from: f32 = 0, len: f32 = 30, rate: f32 = 1, rate_end: f32 = 0, db: f32 = 0, hp: f32 = 0, lp: f32 = 0, in: f32 = 0.001, out: f32 = 0.03, rev: bool = false };
pub const LayerOpts = struct { at: f32 = 0, from: f32 = 0, len: f32 = 30, rate_end: f32 = 0, db: f32 = 0, hp: f32 = 0, lp: f32 = 0, in: f32 = 0.001, out: f32 = 0.03, rev: bool = false };
pub const Bus = enum(u8) { ui, world, bed, music, announce };
pub const Sound = struct { takes: []const []const Layer, level: f32, room: f32 = 0, drive: f32 = 0, loop: f32 = 0, bus: Bus = .world, far: f32 = 2000, jitter: f32 = 0.06, gap: f32 = 0.04, max: u8 = 4 };
pub const SoundOpts = struct { room: f32 = 0, drive: f32 = 0, loop: f32 = 0, bus: Bus = .world, far: f32 = 2000, jitter: f32 = 0.06, gap: f32 = 0.04, max: u8 = 4 };
pub const Entry = struct { c: Cue, s: Sound };

pub fn l(clip: []const u8, r: f32, o: LayerOpts) Layer {
    return .{ .clip = clip, .at = o.at, .from = o.from, .len = o.len, .rate = r, .rate_end = o.rate_end, .db = o.db, .hp = o.hp, .lp = o.lp, .in = o.in, .out = o.out, .rev = o.rev };
}

pub fn sfx(level: f32, takes: []const []const Layer, o: SoundOpts) Sound {
    return .{ .takes = takes, .level = level, .room = o.room, .drive = o.drive, .loop = o.loop, .bus = o.bus, .far = o.far, .jitter = o.jitter, .gap = o.gap, .max = o.max };
}

pub fn one(level: f32, layers: []const Layer, o: SoundOpts) Sound {
    return sfx(level, &.{layers}, o);
}

pub fn bed(level: f32, loop_v: f32, layers: []const Layer, o: SoundOpts) Sound {
    return .{ .takes = &.{layers}, .level = level, .room = o.room, .drive = o.drive, .loop = loop_v, .bus = o.bus, .far = o.far, .jitter = 0, .gap = o.gap, .max = o.max };
}

fn ui(level: f32, takes: []const []const Layer) Sound {
    return sfx(level, takes, .{ .bus = .ui, .jitter = 0.02, .max = 2 });
}

fn ui1(level: f32, layers: []const Layer) Sound {
    return ui(level, &.{layers});
}

fn news(level: f32, room: f32, layers: []const Layer) Sound {
    return one(level, layers, .{ .room = room, .bus = .announce, .jitter = 0, .gap = 0.5, .max = 2 });
}

fn big(level: f32, takes: []const []const Layer) Sound {
    return sfx(level, takes, .{ .room = 0.22, .drive = 0.35, .far = 2600, .jitter = 0.04, .max = 3 });
}

fn big1(level: f32, layers: []const Layer) Sound {
    return big(level, &.{layers});
}

fn step(comptime body: []const u8, comptime grit: []const u8, comptime k: f32) []const Layer {
    return &.{ l(body, k, .{ .lp = 700, .len = 0.16 }), l(grit, k + 0.1, .{ .db = -9, .lp = 4500, .len = 0.12 }) };
}

fn blow(comptime body: []const u8, comptime crack: []const u8, comptime k: f32) []const Layer {
    return &.{ l(body, k, .{}), l(crack, k, .{ .db = -2, .lp = 7000 }), l("mw_wood_hit_09", k, .{ .db = -1 }), l("p1_dishes_04", k, .{ .len = 0.14, .db = -11, .lp = 5500 }) };
}

const base_cues = [_]Entry{
    .{ .c = .ui_hover, .s = ui1(-40, &.{l("rpg_wood_02", 1.35, .{ .lp = 5000, .out = 0.02 })}) },
    .{ .c = .ui_click, .s = ui1(-30, &.{ l("mw_wood_hit_07", 1.1, .{}), l("rpg_item_wood_02", 1.2, .{ .db = -8 }) }) },
    .{ .c = .ui_deny, .s = ui1(-29, &.{ l("mw_wood_hit_09", 1.1, .{}), l("mw_wood_hit_09", 0.92, .{ .at = 0.1, .db = -3 }) }) },
    .{ .c = .shop_open, .s = ui1(-28, &.{ l("p1_wooded_box_open", 1, .{}), l("rpg_book_02", 1, .{ .at = 0.05, .db = -10 }) }) },
    .{ .c = .shop_close, .s = ui1(-29, &.{l("mw_wood_close_02", 1, .{})}) },
    .{ .c = .buy, .s = ui(-25, &.{ &.{ l("rpg_item_coins_01", 1, .{}), l("rpg_item_wood_02", 0.85, .{ .at = 0.07, .db = -4 }) }, &.{ l("rpg_item_coins_02", 1.05, .{}), l("rpg_item_wood_02", 0.8, .{ .at = 0.09, .db = -4 }) } }) },
    .{ .c = .sell, .s = ui1(-26, &.{l("rpg_item_coins_03", 0.92, .{})}) },
    .{ .c = .learn, .s = ui1(-25, &.{ l("mw_wood_hit_07", 0.9, .{ .db = -4 }), l("p1_glass_02", 0.9, .{ .at = 0.05 }), l("p1_glass_02", 1.35, .{ .at = 0.13, .db = -3 }) }) },
    .{ .c = .gold, .s = ui(-31, &.{ &.{l("rpg_item_coins_01", 1.2, .{ .len = 0.16, .lp = 6500 })}, &.{l("rpg_item_coins_03", 1.25, .{ .len = 0.16, .lp = 6500 })} }) },
    .{ .c = .potion, .s = ui1(-28, &.{ l("p1_plop_02", 1, .{}), l("loop_water_boiling", 1.5, .{ .at = 0.08, .len = 0.45, .out = 0.2, .db = -6 }) }) },
    .{ .c = .ping_omw, .s = ui1(-22, &.{ l("p1_bell_02", 1.2, .{}), l("p1_bell_02", 1.6, .{ .at = 0.11, .db = -1 }) }) },
    .{ .c = .ping_danger, .s = ui1(-20, &.{ l("p1_bell_02", 0.72, .{}), l("p1_bell_02", 0.96, .{ .at = 0.1, .db = -1 }), l("p1_bell_02", 0.72, .{ .at = 0.2, .db = -2 }) }) },
    .{ .c = .ping_missing, .s = ui1(-22, &.{ l("p1_glass_02", 1.05, .{}), l("p1_glass_02", 1.38, .{ .at = 0.14, .db = -2 }) }) },
    .{ .c = .ping_assist, .s = ui1(-21, &.{ l("p1_gong_01", 1.4, .{}), l("p1_bell_02", 1.35, .{ .at = 0.09, .db = -3 }) }) },
    .{ .c = .ward_place, .s = one(-24, &.{ l("mw_wood_hit_07", 1.15, .{}), l("p1_glass_02", 1.25, .{ .at = 0.04, .db = -4 }) }, .{ .room = 0.18, .far = 1800, .max = 3 }) },
    .{ .c = .match_start, .s = news(-20, 0.3, &.{ l("p1_gong_02", 0.55, .{}), l("p1_gong_01", 0.5, .{ .at = 0.03, .db = -6, .lp = 2500 }) }) },
    .{ .c = .first_blood, .s = news(-16, 0.34, &.{ l("p1_gong_01", 0.65, .{}), l("p1_gong_01", 0.98, .{ .at = 0.14 }), l("p1_gong_01", 1.3, .{ .at = 0.28 }), l("bfh1_hit_02", 0.65, .{ .db = -2 }) }) },
    .{ .c = .multi_kill, .s = news(-16, 0.32, &.{ l("p1_bell_02", 0.9, .{}), l("p1_bell_02", 1.2, .{ .at = 0.1 }), l("p1_gong_01", 1.15, .{ .at = 0.18, .db = -1 }) }) },
    .{ .c = .boss_spawn, .s = news(-18, 0.38, &.{ l("sfx100v2_thunder_01", 0.72, .{ .len = 2.0, .out = 0.9, .db = -4 }), l("p1_gong_02", 0.42, .{ .at = 0.12 }), l("p1_gong_01", 0.63, .{ .at = 0.45, .db = -4 }) }) },
    .{ .c = .boss_slain, .s = news(-15, 0.36, &.{ l("p1_gong_01", 0.55, .{}), l("p1_gong_01", 0.82, .{ .at = 0.18 }), l("p1_gong_01", 1.1, .{ .at = 0.36 }), l("sfx100v2_thunder_01", 0.9, .{ .len = 1.6, .out = 0.8, .db = -5 }) }) },
    .{ .c = .level_up, .s = news(-23, 0.25, &.{ l("p1_gong_01", 0.8, .{ .db = -6 }), l("p1_gong_01", 1.0, .{ .at = 0.11, .db = -4 }), l("p1_gong_01", 1.2, .{ .at = 0.22, .db = -2 }), l("p1_gong_01", 1.6, .{ .at = 0.33 }), l("rpg_spell_fire_01", 1, .{ .db = -12, .hp = 500 }) }) },
    .{ .c = .kill_mine, .s = news(-18, 0.28, &.{ l("p1_gong_01", 0.75, .{}), l("p1_gong_01", 1.125, .{ .at = 0.12, .db = -1 }), l("p1_dishes_04", 0.75, .{ .db = -5 }), l("bfh1_hit_02", 0.7, .{ .db = -4 }) }) },
    .{ .c = .kill_ours, .s = news(-26, 0.28, &.{ l("p1_gong_01", 0.9, .{}), l("p1_gong_01", 1.125, .{ .at = 0.14, .db = -3 }) }) },
    .{ .c = .kill_theirs, .s = news(-26, 0.28, &.{ l("p1_gong_02", 0.75, .{}), l("p1_gong_02", 0.63, .{ .at = 0.2, .db = -3 }) }) },
    .{ .c = .died, .s = news(-19, 0.35, &.{ l("p1_gong_02", 0.42, .{ .db = -1 }), l("p1_pot_02", 0.6, .{}), l("rpg_spell_fire_07", 0.6, .{ .at = 0.25, .db = -6, .lp = 1500, .out = 0.4 }) }) },
    .{ .c = .tower_ours, .s = news(-21, 0.3, &.{ l("p1_gong_02", 0.6, .{}), l("p1_gong_02", 0.5, .{ .at = 0.32 }) }) },
    .{ .c = .tower_theirs, .s = news(-21, 0.3, &.{ l("p1_gong_01", 0.67, .{}), l("p1_gong_01", 1.0, .{ .at = 0.26 }) }) },
    .{ .c = .win, .s = news(-17, 0.35, &.{ l("p1_gong_01", 0.6, .{}), l("p1_gong_01", 0.75, .{ .at = 0.3 }), l("p1_gong_01", 0.9, .{ .at = 0.6 }), l("p1_gong_01", 1.2, .{ .at = 1.0 }), l("p1_gong_02", 0.6, .{ .at = 1.0, .db = -3 }), l("p1_dishes_02", 0.7, .{ .at = 1.0, .db = -8, .rev = true }) }) },
    .{ .c = .lose, .s = news(-18, 0.35, &.{ l("p1_gong_02", 0.6, .{}), l("p1_gong_02", 0.5, .{ .at = 0.5 }), l("p1_gong_02", 0.4, .{ .at = 1.05 }), l("bfh1_rock_falling_03", 0.6, .{ .at = 1.1, .db = -8 }) }) },
    .{ .c = .tower_warn, .s = news(-24, 0.1, &.{ l("p1_bell_02", 0.5, .{ .lp = 4500 }), l("p1_bell_02", 0.5, .{ .at = 0.16, .lp = 4500, .db = -2 }) }) },
    .{ .c = .heartbeat, .s = bed(-25, 0.02, &.{ l("bfh1_wood_hit_02", 0.62, .{ .lp = 220 }), l("bfh1_wood_hit_02", 0.55, .{ .at = 0.27, .lp = 180, .db = -4 }), l("bfh1_wood_hit_02", 0.5, .{ .at = 0.95, .len = 0.2, .db = -60 }) }, .{ .bus = .ui }) },
    .{ .c = .step, .s = sfx(-35, &.{ step("mw_wood_hit_09", "rpg_stones_04", 0.86), step("sfx100v2_footstep_wood_01", "sfx100v2_stones_02", 0.8), step("mw_wood_hit_09", "rpg_item_stone_04", 0.78), step("sfx100v2_footstep_wood_02", "rpg_stones_04", 0.74) }, .{ .far = 1400, .max = 3 }) },
    .{ .c = .step_water, .s = sfx(-34, &.{ &.{l("sfx100v2_footstep_wet_01", 0.8, .{})}, &.{l("sfx100v2_footstep_wet_02", 0.85, .{})}, &.{l("sfx100v2_footstep_wet_03", 0.8, .{})} }, .{ .far = 1400, .max = 3 }) },
    .{ .c = .blink, .s = one(-20, &.{ l("sfx100v2_air_02", 1.1, .{ .rev = true, .len = 0.25, .db = -3, .hp = 400 }), l("p1_glass_02", 0.8, .{ .at = 0.1 }), l("sfx100v2_hit_02", 0.8, .{ .at = 0.1, .db = -4 }) }, .{ .room = 0.2, .far = 2200 }) },
    .{ .c = .recall, .s = bed(-31, 1, &.{ l("loop_water_boiling", 0.5, .{ .lp = 500, .len = 7 }), l("sfx100v2_air_01", 0.5, .{ .lp = 1800, .db = -14, .len = 5 }) }, .{}) },
    .{ .c = .recall_done, .s = one(-23, &.{ l("sfx100v2_air_02", 0.7, .{ .rev = true, .len = 0.5, .db = -8 }), l("p1_gong_01", 0.9, .{ .at = 0.25 }), l("p1_glass_02", 0.6, .{ .at = 0.28, .db = -5 }) }, .{ .room = 0.3 }) },
    .{ .c = .respawn, .s = one(-22, &.{ l("p1_dishes_02", 0.75, .{ .rev = true, .db = -4 }), l("rpg_spell_fire_05", 0.8, .{ .at = 0.2, .lp = 3500 }), l("p1_gong_01", 0.75, .{ .at = 0.45, .db = -4 }) }, .{ .room = 0.25 }) },
    .{ .c = .minion_hit, .s = sfx(-36, &.{ &.{ l("bfh1_rock_hit_01", 1, .{}), l("mw_wood_hit_05", 1.3, .{ .db = -4 }) }, &.{l("rpg_stones_04", 1.15, .{ .len = 0.12 })}, &.{ l("rpg_item_wood_03", 1.2, .{ .len = 0.14 }), l("bfh1_rock_hit_01", 1.2, .{ .db = -5 }) }, &.{l("rpg_item_stone_04", 0.9, .{ .len = 0.14, .lp = 6000 })} }, .{ .far = 1500, .jitter = 0.12, .gap = 0.07, .max = 3 }) },
    .{ .c = .minion_die, .s = sfx(-29, &.{ &.{ l("p1_dishes_04", 0.95, .{ .lp = 6000 }), l("bfh1_rock_falling_08", 0.9, .{ .db = -3 }) }, &.{ l("p1_dishes_01", 0.85, .{ .lp = 6000, .from = 0.2, .len = 0.3 }), l("bfh1_hit_10", 1, .{ .db = -4 }) }, &.{ l("bfh1_breaking_02", 1.05, .{}), l("p1_dishes_03", 1.0, .{ .db = -6, .len = 0.4, .lp = 6000 }) } }, .{ .far = 1600, .jitter = 0.1, .gap = 0.06 }) },
    .{ .c = .ranged_shot, .s = sfx(-38, &.{ &.{ l("sfx100v2_air_03", 1.2, .{ .lp = 5000 }), l("mw_wood_hit_06", 1, .{ .db = -6 }) }, &.{ l("sfx100v2_air_03", 1.05, .{ .lp = 5000 }), l("rpg_wood_02", 1, .{ .db = -6 }) } }, .{ .far = 1300, .jitter = 0.12, .gap = 0.09, .max = 2 }) },
    .{ .c = .siege_shot, .s = one(-27, &.{ l("mw_wood_hammer_02", 0.6, .{}), l("rpg_spell_fire_01", 1.2, .{ .len = 0.3, .db = -7, .lp = 4000 }) }, .{ .room = 0.12 }) },
    .{ .c = .siege_hit, .s = one(-27, &.{ l("bfh1_breaking_03", 0.8, .{}), l("bfh1_hit_06", 0.7, .{ .db = -2 }) }, .{ .room = 0.12 }) },
    .{ .c = .tower_shot, .s = sfx(-21, &.{ &.{ l("rpg_spell_fire_06", 0.85, .{ .len = 0.5, .out = 0.2 }), l("p1_slam_02", 0.75, .{ .db = 1 }), l("p1_glass_02", 0.5, .{ .db = -10 }) }, &.{ l("rpg_spell_fire_02", 0.85, .{ .len = 0.5, .out = 0.2 }), l("p1_slam_02", 0.7, .{ .db = 1 }), l("p1_glass_02", 0.46, .{ .db = -10 }) } }, .{ .room = 0.15, .drive = 0.2, .far = 2300, .jitter = 0.03 }) },
    .{ .c = .tower_hit, .s = one(-21, &.{ l("bfh1_breaking_03", 0.8, .{}), l("rpg_spell_fire_07", 0.9, .{ .db = -2 }), l("p1_dishes_04", 0.7, .{ .db = -8 }) }, .{ .room = 0.12, .drive = 0.2 }) },
    .{ .c = .tower_fall, .s = big1(-13, &.{ l("bfh1_hit_02", 0.55, .{}), l("bfh1_rock_breaking_01", 0.55, .{ .db = -1 }), l("bfh1_rock_falling_01", 0.55, .{ .at = 0.3, .db = -2 }), l("bfh1_falling_04", 0.6, .{ .at = 0.45, .db = -5, .lp = 5000 }), l("bfh1_rock_falling_03", 0.6, .{ .at = 1.0, .db = -5 }), l("p1_dishes_03", 0.5, .{ .at = 0.15, .db = -7 }), l("sfx100v2_thunder_01", 0.9, .{ .len = 2.2, .db = -5, .out = 1 }) }) },
    .{ .c = .core_fall, .s = big1(-11, &.{ l("bfh1_hit_02", 0.45, .{}), l("p1_explosion", 0.4, .{ .db = -1 }), l("bfh1_glass_breaking_01", 0.5, .{ .db = -4, .lp = 6000 }), l("bfh1_glass_breaking_06", 0.45, .{ .at = 0.3, .db = -7 }), l("bfh1_rock_breaking_01", 0.45, .{ .at = 0.1 }), l("bfh1_rock_falling_01", 0.45, .{ .at = 0.6, .db = -2 }), l("p1_gong_02", 0.35, .{ .at = 0.1, .db = -4 }), l("sfx100v2_thunder_01", 0.75, .{ .len = 4, .db = -4, .out = 2 }) }) },
    .{ .c = .hero_die, .s = big1(-18, &.{ l("bfh1_hit_06", 0.6, .{}), l("bfh1_rock_breaking_01", 0.8, .{ .db = -2 }), l("p1_dishes_03", 0.65, .{ .at = 0.04, .db = -3 }), l("bfh1_falling_05", 0.8, .{ .at = 0.2, .db = -7, .lp = 5000 }) }) },
    .{ .c = .swing, .s = sfx(-31, &.{ &.{l("sfx100v2_air_03", 0.62, .{ .lp = 3200 })}, &.{l("rpg_blade_02", 0.55, .{ .lp = 2800 })}, &.{l("sfx100v2_air_03", 0.52, .{ .lp = 3000 })} }, .{ .far = 1500, .max = 3 }) },
    .{ .c = .hit, .s = sfx(-23, &.{ blow("bfh1_hit_06", "bfh1_rock_hit_01", 0.8), blow("bfh1_hit_08", "bfh1_rock_falling_08", 0.75), blow("sfx100v2_hit_01", "rpg_stones_04", 0.8), blow("sfx100v2_hit_02", "bfh1_hit_10", 0.78) }, .{ .room = 0.08, .drive = 0.25, .far = 1800 }) },
    .{ .c = .crit, .s = sfx(-19, &.{ &.{ l("bfh1_hit_02", 0.85, .{}), l("bfh1_hit_06", 0.65, .{}), l("bfh1_rock_breaking_03", 0.75, .{ .db = -3 }), l("p1_dishes_04", 0.75, .{ .db = -6 }) }, &.{ l("bfh1_hit_02", 0.8, .{}), l("bfh1_hit_08", 0.65, .{}), l("bfh1_breaking_01", 0.85, .{ .db = -4, .len = 0.5 }), l("p1_dishes_04", 0.68, .{ .db = -6 }) } }, .{ .room = 0.14, .drive = 0.35, .far = 2000 }) },
    .{ .c = .stone_hit, .s = sfx(-26, &.{ &.{ l("bfh1_rock_falling_02", 0.75, .{}), l("mw_wood_hit_08", 0.7, .{ .db = -3 }) }, &.{ l("bfh1_hit_01", 0.75, .{}), l("bfh1_rock_hit_01", 0.7, .{ .db = -2 }), l("mw_wood_hit_08", 0.62, .{ .db = -3 }) } }, .{ .room = 0.1, .drive = 0.2, .gap = 0.07 }) },
    .{ .c = .skill_hit, .s = sfx(-25, &.{ &.{ l("bfh1_breaking_02", 0.8, .{}), l("bfh1_hit_08", 0.75, .{ .db = -2 }) }, &.{ l("bfh1_breaking_03", 0.85, .{}), l("bfh1_hit_06", 0.75, .{ .db = -2 }) } }, .{ .gap = 0.06, .max = 3 }) },
    .{ .c = .struck, .s = ui(-28, &.{ &.{ l("p1_pot_01", 0.8, .{}), l("p1_dishes_01", 0.7, .{ .from = 0.2, .len = 0.2, .db = -9, .lp = 5000 }) }, &.{ l("p1_pot_01", 0.7, .{}), l("p1_dishes_04", 0.65, .{ .len = 0.2, .db = -9, .lp = 5000 }) } }) },
    .{ .c = .cancel, .s = one(-27, &.{ l("rpg_spell_fire_07", 1.1, .{ .len = 0.3, .out = 0.2, .lp = 2500 }), l("rpg_item_stone_03", 0.8, .{ .from = 0.1, .db = -6 }) }, .{}) },
    .{ .c = .q_cast, .s = one(-28, &.{ l("rpg_stones_03", 1.3, .{ .rev = true, .len = 0.34, .in = 0.2, .lp = 4500 }), l("mw_wood_cracking_02", 0.6, .{ .db = -5, .len = 0.3 }) }, .{ .max = 3 }) },
    .{ .c = .q_hit, .s = big(-17, &.{ &.{ l("bfh1_hit_02", 0.75, .{}), l("bfh1_rock_breaking_01", 0.8, .{}), l("p1_dishes_04", 0.7, .{ .at = 0.02, .db = -5 }), l("bfh1_rock_falling_01", 0.8, .{ .at = 0.06, .db = -5 }) }, &.{ l("bfh1_hit_02", 0.7, .{}), l("bfh1_rock_breaking_01", 0.74, .{}), l("p1_dishes_03", 0.75, .{ .at = 0.02, .db = -6, .len = 0.4 }), l("bfh1_rock_falling_03", 0.85, .{ .at = 0.06, .db = -6 }) } }) },
    .{ .c = .w_cast, .s = one(-28, &.{ l("p1_dishes_02", 0.9, .{ .rev = true, .len = 0.24, .in = 0.12 }), l("rpg_item_stone_01", 1.2, .{ .len = 0.24, .db = -3 }) }, .{ .max = 3 }) },
    .{ .c = .w_hit, .s = one(-21, &.{ l("p1_gong_01", 0.6, .{}), l("p1_gong_01", 0.9, .{ .at = 0.05, .db = -5 }), l("p1_glass_02", 0.55, .{ .at = 0.02, .db = -6 }), l("sfx100v2_air_02", 0.6, .{ .lp = 1800, .db = -9, .in = 0.1 }) }, .{ .room = 0.3, .far = 2000, .jitter = 0.02, .max = 3 }) },
    .{ .c = .e_cast, .s = one(-27, &.{ l("rpg_spell_fire_05", 1, .{ .from = 0.25, .len = 0.26, .in = 0.12, .lp = 3500 }), l("p1_wooden_01", 0.7, .{ .db = -4 }) }, .{ .max = 3 }) },
    .{ .c = .e_dash, .s = one(-22, &.{ l("rpg_spell_fire_03", 0.75, .{ .from = 0.25, .len = 0.6, .out = 0.35, .lp = 5000 }), l("loop_rolling", 1.2, .{ .len = 0.55, .out = 0.3, .db = -2 }), l("sfx100v2_air_02", 0.6, .{ .len = 0.5, .db = -8, .lp = 3000, .out = 0.3 }) }, .{ .drive = 0.2, .far = 2200 }) },
    .{ .c = .e_hit, .s = big1(-18, &.{ l("bfh1_hit_02", 0.7, .{}), l("p1_pot_02", 0.7, .{ .db = -2 }), l("bfh1_breaking_02", 0.75, .{ .db = -1 }), l("bfh1_rock_falling_02", 0.7, .{ .at = 0.05, .db = -4 }), l("p1_dishes_01", 0.75, .{ .from = 0.2, .db = -8 }) }) },
    .{ .c = .r_cast, .s = one(-23, &.{ l("rpg_spell_fire_04", 1.6, .{ .rev = true, .len = 0.6, .in = 0.35, .lp = 4000 }), l("bfh1_rock_falling_09", 0.8, .{ .db = -8, .lp = 5000, .len = 0.5 }), l("rpg_stones_02", 1.2, .{ .at = 0.12, .len = 0.45, .db = -6 }), l("bfh1_glass_falling_03", 0.7, .{ .at = 0.25, .len = 0.34, .db = -10, .lp = 5500 }) }, .{ .room = 0.08, .far = 2400, .max = 3 }) },
    .{ .c = .r_burst, .s = big1(-13, &.{ l("p1_explosion", 0.6, .{}), l("bfh1_hit_02", 0.55, .{ .db = 1 }), l("bfh1_rock_breaking_01", 0.65, .{}), l("bfh1_glass_breaking_01", 0.55, .{ .db = -6, .lp = 6000 }), l("p1_dishes_03", 0.6, .{ .at = 0.06, .db = -5 }), l("bfh1_rock_falling_03", 0.7, .{ .at = 0.2, .db = -6 }), l("sfx100v2_thunder_01", 1.1, .{ .len = 1.5, .db = -9, .out = 0.9 }) }) },
    .{ .c = .r_return, .s = big1(-18, &.{ l("bfh1_hit_07", 0.8, .{}), l("bfh1_hit_10", 0.7, .{ .db = -3 }), l("p1_dishes_04", 0.8, .{ .at = 0.04, .db = -4 }), l("p1_dishes_04", 0.7, .{ .at = 0.09, .db = -5 }), l("bfh1_hit_10", 0.6, .{ .at = 0.13, .db = -4 }), l("p1_gong_01", 0.6, .{ .at = 0.14, .db = -3 }), l("rpg_spell_fire_05", 0.8, .{ .at = 0.1, .db = -7, .lp = 2500 }) }) },
    .{ .c = .night, .s = bed(-42, 1.5, &.{ l("sfx100v2_air_01", 0.3, .{ .lp = 420, .hp = 60 }), l("sfx100v2_air_01", 0.21, .{ .lp = 900, .db = -9, .len = 8.6 }) }, .{ .bus = .bed }) },
    .{ .c = .river, .s = bed(-35, 1, &.{l("sfx100v2_loop_water_02", 0.9, .{ .lp = 3500 })}, .{ .bus = .bed }) },
    .{ .c = .kiln_bed, .s = bed(-37, 1.2, &.{ l("loop_water_boiling", 0.42, .{ .lp = 620, .hp = 80, .len = 6.0 }), l("rpg_spell_fire_05", 0.52, .{ .lp = 1400, .db = -10, .len = 5.5 }) }, .{ .bus = .bed }) },
    .{ .c = .forest_bed, .s = bed(-40, 1.4, &.{ l("sfx100v2_air_02", 0.34, .{ .lp = 1100, .hp = 180, .len = 6.0 }), l("sfx100v2_air_03", 0.28, .{ .lp = 1600, .hp = 260, .at = 1.4, .db = -8, .len = 4.6 }) }, .{ .bus = .bed }) },
    .{ .c = .music_bed, .s = bed(-34, 1.5, &.{ l("p1_gong_01", 0.44, .{ .at = 0.0, .len = 3.2, .in = 0.45, .out = 1.2, .lp = 1200, .db = -2 }), l("p1_glass_02", 0.66, .{ .at = 1.4, .len = 2.2, .in = 0.2, .out = 0.9, .lp = 2400, .db = -8 }), l("p1_gong_01", 0.55, .{ .at = 2.8, .len = 3.0, .in = 0.4, .out = 1.1, .lp = 1300, .db = -3 }), l("p1_bell_02", 0.50, .{ .at = 4.2, .len = 2.2, .in = 0.25, .out = 0.9, .lp = 2000, .db = -7 }), l("p1_gong_02", 0.37, .{ .at = 5.4, .len = 2.8, .in = 0.5, .out = 1.1, .lp = 950, .db = -4 }) }, .{ .room = 0.35, .bus = .music }) },
};

pub fn fillTable(t: *[count]Sound, set: *[count]bool, entries: []const Entry) void {
    for (entries) |e| {
        const i = @backingInt(e.c);
        if (set[i]) @compileError("duplicate cue " ++ @tagName(e.c));
        t[i] = e.s;
        set[i] = true;
    }
}

const table = blk: {
    @setEvalBranchQuota(100_000);
    var t: [count]Sound = undefined;
    var set: [count]bool = @splat(false);
    fillTable(&t, &set, &base_cues);
    hero_cues.fill(&t, &set);
    for (set, 0..) |ok, i| if (!ok) @compileError("missing cue " ++ @tagName(@as(Cue, @fromBackingInt(@intCast(i)))));
    break :blk t;
};

pub fn sound(c: Cue) *const Sound {
    return &table[@backingInt(c)];
}

pub const rate = 44100;
pub const count = @typeInfo(Cue).@"enum".field_names.len;
pub const max_takes = 4;
pub const magic = [4]u8{ 'M', 'S', 'X', '2' };
pub const FileHeader = extern struct { magic: [4]u8 = magic, cue_count: u32 = count };
pub const Take = extern struct { first: u32, len: u32, scale: f32 };
pub const Header = extern struct { takes: [max_takes]Take, n: u32 };
