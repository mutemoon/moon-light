//! Static tuning data: heroes, abilities, items, minions, structures.
const std = @import("std");
const style = @import("../style.zig");
const map = @import("map.zig");
const hero_data = @import("data_heroes.zig");
const item_data = @import("data_items.zig");
const hero_reg = @import("heroes/registry.zig");

pub const DamageType = enum { physical, magic, true_damage };

/// Additive stat block. Items, buffs and level growth are all expressed with it.
pub const Stats = struct {
    hp: f32 = 0,
    mp: f32 = 0,
    hp_regen: f32 = 0, // per second
    mp_regen: f32 = 0,
    ad: f32 = 0,
    ap: f32 = 0,
    armor: f32 = 0,
    mr: f32 = 0,
    attack_speed: f32 = 0, // base attacks/s
    as_pct: f32 = 0, // bonus attack speed
    ms: f32 = 0, // units per second
    range: f32 = 0, // units
    crit: f32 = 0,
    crit_dmg: f32 = 0, // bonus over the base 1.75x
    lifesteal: f32 = 0, // basic attacks
    omnivamp: f32 = 0, // abilities
    haste: f32 = 0, // cooldown = base * 100/(100+haste)
    armor_pen: f32 = 0, // fraction
    lethality: f32 = 0, // flat
    magic_pen: f32 = 0, // fraction

    pub fn addScaled(s: *Stats, o: Stats, k: f32) void {
        inline for (comptime std.meta.fieldNames(Stats)) |n| @field(s, n) += @field(o, n) * k;
    }
    pub fn attackPeriod(s: Stats) f32 {
        return 1 / std.math.clamp(s.attack_speed * (1 + s.as_pct), 0.2, 2.5);
    }
};

// ---------------------------------------------------------------- abilities

pub const AbilityKind = enum {
    bolt, // linear projectile toward the cursor
    cone, // instant frontal cone
    nova, // instant circle around the caster
    zone, // delayed / ticking circle at the cursor
    dash, // dash toward the cursor, optional impact damage
    self_buff,
    special, // code in kits.zig; bots cast it within `radius`
};

/// Purely cosmetic: which effect recipe the presentation layer plays.
pub const Style = enum {
    cleave, mend, charge, sunder,
    whet, whirl, vault, grove,
    aatrox_q, aatrox_w, aatrox_e, aatrox_r,
    riven_q, riven_w, riven_e, riven_r,
    fiora_q, fiora_w, fiora_e, fiora_r,
    irelia_q, irelia_w, irelia_e, irelia_r,
    camille_q, camille_w, camille_e, camille_r,
    darius_q, darius_w, darius_e, darius_r,
    mordekaiser_q, mordekaiser_w, mordekaiser_e, mordekaiser_r,
    volibear_q, volibear_w, volibear_e, volibear_r,
    sett_q, sett_w, sett_e, sett_r,
    arc_slash, bolt_magic, bolt_phys, zone_magic, zone_phys, dash_strike, buff_shield, buff_haste, wall_field, summon_cast, ult_burst, ult_control,
};

pub const Cc = enum {
    none,
    slow,
    root,
    grounded,
    silence,
    disarm,
    blind,
    stun,
    knockup,
    fear,
    charm,
    taunt,
    suppress,
    stasis,
    polymorph,
};

pub const Ability = struct {
    name: []const u8,
    desc: []const u8,
    kind: AbilityKind,
    style: Style,
    cd: f32,
    cd_per: f32 = 0, // cooldown reduction per rank
    mana: f32,
    dmg: f32 = 0,
    dmg_per: f32 = 0,
    ad: f32 = 0, // ratios
    ap: f32 = 0,
    dtype: DamageType = .physical,
    range: f32 = 0,
    radius: f32 = 0, // aoe radius or bolt half-width in units; cone half-angle in radians
    speed: f32 = 0,
    pierce: bool = false,
    explode: f32 = 0, // bolt explosion radius
    /// Seconds from the key press to the hit, and from the hit to regaining control. The clip must match (docs/heroes.md).
    windup: f32 = 0,
    recover: f32 = 0,
    delay: f32 = 0,
    ticks: u8 = 1,
    interval: f32 = 0.5,
    cc: Cc = .none,
    cc_amt: f32 = 0,
    cc_dur: f32 = 0,
    push: f32 = 0, // displacement in units: > 0 away from the centre, < 0 toward it
    // self_buff / dash extras
    shield: f32 = 0,
    shield_per: f32 = 0,
    buff: Stats = .{},
    buff_per: Stats = .{},
    ms_pct: f32 = 0,
    buff_dur: f32 = 0,
    color: [3]f32 = style.moon, // always the owner's hue, filled in below

    pub fn damage(a: Ability, rank: u8, s: Stats) f32 {
        return a.dmg + a.dmg_per * @as(f32, @floatFromInt(rank -| 1)) + a.ad * s.ad + a.ap * s.ap;
    }
    pub fn cooldown(a: Ability, rank: u8, s: Stats) f32 {
        return (a.cd - a.cd_per * @as(f32, @floatFromInt(rank -| 1))) * 100 / (100 + s.haste);
    }
};

pub const core_hero_count: usize = 11;

pub const HeroKind = enum(u8) {
    warden, ash, aatrox, riven, fiora, irelia, camille, darius, mordekaiser, volibear, sett,
    // Wave 1
    ahri, yasuo, mel, sylas, viego, jayce, elise, nidalee, gnar, hwei, aphelios, zed, orianna, gangplank, braum, samira,
    // Wave 2
    ashe, caitlyn, corki, draven, ezreal, graves, jhin, jinx, kaisa, kalista, lucian, missfortune, nilah, quinn, sivir, smolder, tristana,
    // Wave 3
    twitch, varus, vayne, xayah, zeri, akali, akshan, diana, ekko, evelynn, fizz, katarina, khazix, leblanc, naafiri, pyke, qiyana,
    // Wave 4
    rengar, shaco, talon, yone, anivia, annie, aurora, brand, cassiopeia, heimerdinger, kennen, lissandra, lux, malzahar, neeko, ryze, syndra,
    // Wave 5
    taliyah, teemo, twisted_fate, veigar, velkoz, vex, viktor, vladimir, xerath, ziggs, zoe, zyra, swain, rumble, fiddlesticks, ivern, bard,
    // Wave 6
    alistar, blitzcrank, janna, karma, leona, lulu, milio, morgana, nami, nautilus, rakan, rell, renata, senna, seraphine, sona, soraka,
    // Wave 7
    tahm_kench, taric, thresh, yuumi, zilean, amumu, galio, maokai, nunu, ornn, rammus, sejuani, shen, sion, skarner, zac,
    // Wave 8
    drmundo, garen, gragas, gwen, illaoi, jarvan, jax, kayle, kled, nasus, olaf, pantheon, renekton, singed, trundle, tryndamere,
    // Wave 9
    belveth, briar, hecarim, kayn, kindred, leesin, masteryi, nocturne, reksai, shyvana, udyr, urgot, vi, warwick, wukong, yorick,
};

pub const ResourceKind = enum(u8) { mana, none, energy, fury, heat, flow, ferocity, ammo };

pub const hero_count = std.enums.values(HeroKind).len;

comptime {
    std.debug.assert(style.hero_hues.len == hero_count);
    std.debug.assert(style.hero_model_pals.len == hero_count);
}

/// Stat and basic-attack overrides active while in alternate form (`spell.form == 1`).
pub const FormMod = struct {
    range_delta: f32 = 0,
    proj_speed: f32 = 0,
    stats: Stats = .{},
};

pub const HeroDef = struct {
    name: []const u8,
    title: []const u8,
    role: []const u8,
    lore: []const u8,
    passive: [2][]const u8, // name, text
    base: Stats,
    per: Stats,
    projectile_speed: f32, // 0 = melee
    attack_windup_pct: f32 = 0.22,
    color: [3]f32 = style.moon,
    abilities: [4]Ability,
    alt_abilities: ?[4]Ability = null,
    alt_form: ?FormMod = null,
    visual_base: HeroKind = .ash,
    resource: ResourceKind = .mana,
    ammo_max: u8 = 0,
    reload_time: f32 = 0,
    skill_order: [3]u8, // bot max order for Q/W/E
    build: []const ItemId,
};

pub fn visualBase(k: HeroKind) HeroKind {
    return if (@intFromEnum(k) < core_hero_count) k else hero(k).visual_base;
}

pub fn hero(k: HeroKind) *const HeroDef {
    return &heroes[@backingInt(k)];
}

const heroes = blk: {
    @setEvalBranchQuota(250000);
    var t: [hero_count]HeroDef = undefined;
    for (hero_data.raw_heroes, 0..) |hd, i| t[i] = hd;
    for (hero_reg.entries, 0..) |M, ri| t[core_hero_count + ri] = M.def;
    for (&t, 0..) |*h, i| {
        const hue = style.heroHue(i);
        h.color = hue;
        for (&h.abilities) |*a| a.color = hue;
        if (h.alt_abilities) |*alt| for (alt) |*a| {
            a.color = hue;
        };
    }
    break :blk t;
};

// -------------------------------------------------------------------- items

pub const Tier = item_data.Tier;
pub const ItemId = item_data.ItemId;
pub const Passive = item_data.Passive;
pub const Active = item_data.Active;
pub const Item = item_data.Item;
pub const items = item_data.items;

pub fn item(id: ItemId) *const Item {
    return &items[@backingInt(id)];
}

// ------------------------------------------------------ minions & structures

pub const UnitKind = enum {
    hero,
    melee,
    ranged,
    siege,
    summon,
    tower,
    core,
    barracks,
    // jungle (team `neutral`), docs/jungle.md
    blue_buff,
    wolf_big,
    wolf,
    turtle,
    red_buff,
    hen_big,
    hen,
    bug_big,
    bug,
    dragon,
    baron,

    pub fn structure(k: UnitKind) bool {
        return k == .tower or k == .core or k == .barracks;
    }
    pub fn wild(k: UnitKind) bool {
        return @intFromEnum(k) >= @intFromEnum(UnitKind.blue_buff);
    }
};

pub const MinionDef = struct {
    stats: Stats,
    growth: Stats, // per minute
    radius: f32,
    projectile_speed: f32,
    gold: f32,
    xp: f32,
};

/// Values from the LoL asset configs (SRU_Order*). Gold keeps the prototype's economy until its source is read.
pub fn minion(k: UnitKind) MinionDef {
    return switch (k) {
        .melee => .{ .stats = .{ .hp = 430, .ad = 11, .attack_speed = 1.25, .ms = 350, .range = 110 }, .growth = .{ .hp = 26, .ad = 1.1, .armor = 0.8, .mr = 0.5 }, .radius = 35.7, .projectile_speed = 0, .gold = 21, .xp = 99 },
        .ranged => .{ .stats = .{ .hp = 275, .ad = 19.5, .attack_speed = 0.6667, .ms = 350, .range = 550 }, .growth = .{ .hp = 16, .ad = 2.0, .armor = 0.3, .mr = 0.4 }, .radius = 35.7, .projectile_speed = 650, .gold = 16, .xp = 50 },
        .siege => .{ .stats = .{ .hp = 750, .ad = 36, .armor = 20, .attack_speed = 1.0, .ms = 350, .range = 300 }, .growth = .{ .hp = 55, .ad = 3.2, .armor = 1, .mr = 0.5 }, .radius = 55.7, .projectile_speed = 1200, .gold = 60, .xp = 120 },
        else => unreachable,
    };
}

/// Jungle monsters. Growth is per minute of game time at spawn.
pub fn wild(k: UnitKind) MinionDef {
    return switch (k) {
        .blue_buff, .red_buff => .{ .stats = .{ .hp = 1700, .ad = 34, .armor = 18, .mr = 18, .attack_speed = 0.5, .ms = 260, .range = 150 }, .growth = .{ .hp = 85, .ad = 1.6, .armor = 0.6, .mr = 0.6 }, .radius = 105, .projectile_speed = 0, .gold = 95, .xp = 272 },
        .wolf_big => .{ .stats = .{ .hp = 780, .ad = 15, .armor = 10, .mr = 8, .attack_speed = 0.7, .ms = 340, .range = 130 }, .growth = .{ .hp = 40, .ad = 0.8, .armor = 0.4 }, .radius = 70, .projectile_speed = 0, .gold = 48, .xp = 128 },
        .wolf => .{ .stats = .{ .hp = 270, .ad = 5, .armor = 6, .attack_speed = 0.8, .ms = 360, .range = 110 }, .growth = .{ .hp = 14, .ad = 0.3, .armor = 0.2 }, .radius = 45, .projectile_speed = 0, .gold = 14, .xp = 35 },
        .turtle => .{ .stats = .{ .hp = 1250, .ad = 28, .armor = 24, .mr = 6, .attack_speed = 0.45, .ms = 220, .range = 140 }, .growth = .{ .hp = 62, .ad = 1.3, .armor = 0.6 }, .radius = 95, .projectile_speed = 0, .gold = 72, .xp = 192 },
        .hen_big => .{ .stats = .{ .hp = 680, .ad = 14, .armor = 8, .mr = 8, .attack_speed = 0.85, .ms = 350, .range = 120 }, .growth = .{ .hp = 36, .ad = 0.7, .armor = 0.3 }, .radius = 62, .projectile_speed = 0, .gold = 42, .xp = 99 },
        .hen => .{ .stats = .{ .hp = 170, .ad = 3, .attack_speed = 1.0, .ms = 370, .range = 100 }, .growth = .{ .hp = 9, .ad = 0.2 }, .radius = 34, .projectile_speed = 0, .gold = 10, .xp = 26 },
        .bug_big => .{ .stats = .{ .hp = 1050, .ad = 22, .armor = 30, .mr = 10, .attack_speed = 0.55, .ms = 240, .range = 130 }, .growth = .{ .hp = 52, .ad = 1.0, .armor = 0.7 }, .radius = 85, .projectile_speed = 0, .gold = 62, .xp = 160 },
        .bug => .{ .stats = .{ .hp = 430, .ad = 9, .armor = 20, .attack_speed = 0.6, .ms = 260, .range = 110 }, .growth = .{ .hp = 22, .ad = 0.4, .armor = 0.4 }, .radius = 55, .projectile_speed = 0, .gold = 20, .xp = 54 },
        .dragon => .{ .stats = .{ .hp = 4600, .ad = 65, .armor = 28, .mr = 30, .attack_speed = 0.55, .ms = 260, .range = 240 }, .growth = .{ .hp = 240, .ad = 3.0, .armor = 1.2, .mr = 1.2 }, .radius = 135, .projectile_speed = 0, .gold = 150, .xp = 350 },
        .baron => .{ .stats = .{ .hp = 9200, .ad = 115, .armor = 55, .mr = 45, .attack_speed = 0.65, .ms = 220, .range = 280 }, .growth = .{ .hp = 380, .ad = 4.5, .armor = 1.8, .mr = 1.5 }, .radius = 160, .projectile_speed = 0, .gold = 300, .xp = 600 },
        else => unreachable,
    };
}
/// Seconds before the first camps stand, and between a camp's clearing and its return.
pub const camp_first: f32 = 90;
pub const camp_back: f32 = 120;
pub const buff_back: f32 = 240;
/// Boons from the two buff monsters, for the killer.
pub const boon_time: f32 = 90;
pub const lunar_stats: Stats = .{ .mp_regen = 5, .haste = 15 }; // 月辉
pub const ember_stats: Stats = .{ .hp_regen = 3 }; // 窑火: plus burn and slow on basic hits
pub fn emberBurn(level: u8) f32 {
    return 9 + 2 * @as(f32, @floatFromInt(level));
}
pub const ember_slow: f32 = 0.15;

pub const tower_shot_speed: f32 = 1800;
pub const tower_stats: Stats = .{ .hp = 3000, .ad = 165, .armor = 45, .mr = 45, .attack_speed = 0.83, .range = 1050 };
pub const high_stats: Stats = .{ .hp = 3300, .ad = 180, .armor = 50, .mr = 50, .attack_speed = 0.83, .range = 1050 };
pub const guard_stats: Stats = .{ .hp = 3000, .ad = 190, .armor = 55, .mr = 55, .attack_speed = 0.95, .range = 1050 };
pub const barracks_stats: Stats = .{ .hp = 2400, .armor = 30, .mr = 30, .hp_regen = 4 };
/// Broken barracks fire up again after this long, with this share of health.
pub const relight_time: f32 = 150;
pub const relight_hp: f32 = 0.6;
pub fn towerStats(tier: u8) Stats {
    var s = switch (tier) {
        map.tier_guard => guard_stats,
        map.tier_high => high_stats,
        else => tower_stats,
    };
    if (tier == map.tier_inner) s.ad += 15;
    return s;
}
pub const core_stats: Stats = .{ .hp = 4500, .armor = 40, .mr = 40, .hp_regen = 6 };

pub const max_level = 18;

pub const ash = hero_data.ash;
pub const aatrox = hero_data.aatrox;
pub const riven = hero_data.riven;
pub const fiora = hero_data.fiora;
pub const irelia = hero_data.irelia;
pub const camille = hero_data.camille;
pub const darius = hero_data.darius;
pub const mordekaiser = hero_data.mordekaiser;
pub const volibear = hero_data.volibear;
pub const sett = hero_data.sett;

pub fn xpForNext(level: u8) f32 {
    return 190 + 95 * @as(f32, @floatFromInt(level));
}

test "item recipes never exceed total cost" {
    for (items) |it| {
        var sum: u32 = 0;
        for (it.from) |c| sum += item(c).cost;
        try std.testing.expect(sum <= it.cost);
    }
}
