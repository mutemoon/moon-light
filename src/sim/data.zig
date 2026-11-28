//! Static tuning data: heroes, abilities, items, minions, structures.
const std = @import("std");
const style = @import("../style.zig");
const map = @import("map.zig");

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
pub const Style = enum { cleave, mend, charge, sunder, whet, whirl, vault, grove };

pub const Cc = enum { none, slow, root, stun };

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

pub const HeroKind = enum(u8) { warden, ash };

pub const hero_count = std.enums.values(HeroKind).len;

pub const HeroDef = struct {
    name: []const u8,
    title: []const u8,
    role: []const u8,
    lore: []const u8,
    passive: [2][]const u8, // name, text
    base: Stats,
    per: Stats,
    projectile_speed: f32, // 0 = melee
    color: [3]f32,
    abilities: [4]Ability,
    skill_order: [3]u8, // bot max order for Q/W/E
    build: []const ItemId,
};

pub fn hero(k: HeroKind) *const HeroDef {
    return &heroes[@backingInt(k)];
}

const heroes = blk: {
    var t = raw_heroes;
    for (&t, style.hue) |*h, hue| {
        h.color = hue;
        for (&h.abilities) |*a| a.color = hue;
    }
    break :blk t;
};

const raw_heroes = [_]HeroDef{
    .{
        .name = "磐",
        .title = "守窑人",
        .role = "近战 · 承伤反击",
        .lore = "他守着最后一座活窑，每道裂痕都是一次没有倒下的证明。",
        .passive = .{ "金缮", "所受伤害的 40% 化为身上的裂痕；裂痕是你的弹药" },
        .base = .{ .hp = 660, .mp = 300, .hp_regen = 1.8, .mp_regen = 1.6, .ad = 64, .armor = 36, .mr = 32, .attack_speed = 0.68, .ms = 325, .range = 160 },
        .per = .{ .hp = 108, .mp = 40, .hp_regen = 0.16, .mp_regen = 0.12, .ad = 4.2, .armor = 4.4, .mr = 2.0, .as_pct = 0.025 },
        .projectile_speed = 0,
        .color = undefined,
        .abilities = .{
            .{ .style = .cleave, .windup = 0.34, .recover = 0.30, .name = "开片", .desc = "扇形重击并减速 30%；附加裂痕 25% 的伤害", .kind = .cone, .cd = 7, .cd_per = 0.6, .mana = 35, .dmg = 65, .dmg_per = 36, .ad = 0.75, .range = 500, .radius = 0.65, .cc = .slow, .cc_amt = 0.3, .cc_dur = 1.5 },
            .{ .style = .mend, .windup = 0.24, .recover = 0.16, .name = "弥合", .desc = "消耗全部裂痕，等量化为护盾并提升双抗 4 秒", .kind = .self_buff, .cd = 14, .cd_per = 1, .mana = 50, .shield = 70, .shield_per = 35, .buff = .{ .armor = 14, .mr = 14 }, .buff_per = .{ .armor = 4, .mr = 4 }, .buff_dur = 4 },
            .{ .style = .charge, .windup = 0.24, .recover = 0.30, .name = "倾窑", .desc = "冲锋，落点范围伤害并眩晕 0.6 秒", .kind = .dash, .cd = 13, .cd_per = 0.8, .mana = 45, .dmg = 55, .dmg_per = 32, .ad = 0.5, .range = 750, .radius = 220, .speed = 2000, .cc = .stun, .cc_amt = 1, .cc_dur = 0.6 },
            .{ .style = .sunder, .windup = 0.60, .recover = 0.30, .name = "碎身", .desc = "崩碎外壳重创周围（附加裂痕 60%）；3 秒后碎片归体，拉回敌人并治疗", .kind = .special, .cd = 90, .cd_per = 12, .mana = 100, .dmg = 160, .dmg_per = 95, .ad = 0.8, .radius = 520, .cc = .stun, .cc_amt = 1, .cc_dur = 0.75 },
        },
        .skill_order = .{ 0, 2, 1 },
        .build = &.{ .boots, .titan_belt, .war_hammer, .swift_boots, .thorn_mail, .aegis_charm, .blood_drinker },
    },
    .{
        .name = "隙",
        .title = "柴烧客",
        .role = "近战 · 机动刺杀",
        .lore = "烧他的是整片林子；他踩着那些树的魂，从不在一处站满一秒。",
        .passive = .{ "落灰", "补刀小兵或野怪 +0.2 穿甲，上限 30；阵亡减半" },
        .base = .{ .hp = 660, .mp = 300, .hp_regen = 1.9, .mp_regen = 1.6, .ad = 70, .armor = 36, .mr = 32, .attack_speed = 0.76, .ms = 340, .range = 150 },
        .per = .{ .hp = 108, .mp = 38, .hp_regen = 0.16, .mp_regen = 0.12, .ad = 4.4, .armor = 4.4, .mr = 2.0, .as_pct = 0.03 },
        .projectile_speed = 0,
        .color = undefined,
        .abilities = .{
            .{ .style = .whet, .windup = 0, .recover = 0, .name = "开刃", .desc = "立即重置普攻；4 秒内下次普攻额外 +30% 攻击力，可暴击，命中后获得衰减移速加成", .kind = .special, .cd = 6, .cd_per = 0.5, .mana = 25, .dmg = 40, .dmg_per = 30, .ad = 0.3, .radius = 260 },
            .{ .style = .whirl, .windup = 0.18, .recover = 0.12, .name = "回风", .desc = "对身边每个敌人各打出一次普攻（含开刃与暴击）", .kind = .special, .cd = 7, .cd_per = 0.5, .mana = 35, .radius = 300 },
            .{ .style = .vault, .windup = 0, .recover = 0.15, .name = "借壁", .desc = "瞬移到墙或建筑上蓄力（再按 E 或右键立即弹出），对沿途敌人造成伤害", .kind = .special, .cd = 16, .cd_per = 1, .mana = 50, .dmg = 65, .dmg_per = 35, .ad = 0.65, .range = 600, .radius = 120 },
            .{ .style = .grove, .windup = 0, .recover = 0.30, .name = "过林", .desc = "连按三次种下三棵虚树干，依次蹲踩弹射；刀光掠过沿线敌人，伤害逐段增加", .kind = .special, .cd = 100, .cd_per = 15, .mana = 100, .dmg = 150, .dmg_per = 90, .ad = 0.8, .range = 650, .radius = 110 },
        },
        .skill_order = .{ 0, 1, 2 },
        .build = &.{ .boots, .war_hammer, .swift_boots, .blood_drinker, .sunder_blade, .aegis_charm },
    },
};

// -------------------------------------------------------------------- items

pub const ItemId = enum(u8) {
    none,
    potion,
    short_blade,
    novice_wand,
    leather_vest,
    ward_cloak,
    red_crystal,
    blue_crystal,
    wind_dagger,
    eagle_glove,
    boots,
    swift_boots,
    sunder_blade,
    blood_drinker,
    thunder_blades,
    war_hammer,
    star_crown,
    ember_tome,
    void_scepter,
    echo_staff,
    thorn_mail,
    aegis_charm,
    titan_belt,
};

pub const Passive = enum { none, on_hit_magic, burn, thorns, lifeline, ap_amp, empower };

pub const Item = struct {
    name: []const u8,
    short: []const u8, // two-glyph icon text
    desc: []const u8,
    cost: u16, // total price including components
    from: []const ItemId = &.{},
    stats: Stats = .{},
    passive: Passive = .none,
    color: [3]f32 = style.slate,
};

pub fn item(id: ItemId) *const Item {
    return &items[@backingInt(id)];
}

const phys = style.k(style.ui.physical, 0.8);
const mag = style.k(style.ui.magic, 0.8);
const def = style.k(style.ui.good, 0.7);
const misc = style.k(style.gold, 0.8);

pub const items = [_]Item{
    .{ .name = "", .short = "", .desc = "", .cost = 0 },
    .{ .name = "治疗药水", .short = "药", .desc = "使用：8 秒内回复 130 生命", .cost = 50, .color = style.ui.bad },
    .{ .name = "精铁短刃", .short = "短刃", .desc = "+10 攻击力", .cost = 350, .stats = .{ .ad = 10 }, .color = phys },
    .{ .name = "学徒法杖", .short = "法杖", .desc = "+20 法强", .cost = 400, .stats = .{ .ap = 20 }, .color = mag },
    .{ .name = "硬皮甲", .short = "皮甲", .desc = "+16 护甲", .cost = 300, .stats = .{ .armor = 16 }, .color = def },
    .{ .name = "御法披风", .short = "披风", .desc = "+20 魔抗", .cost = 400, .stats = .{ .mr = 20 }, .color = def },
    .{ .name = "赤晶", .short = "赤晶", .desc = "+150 生命", .cost = 400, .stats = .{ .hp = 150 }, .color = def },
    .{ .name = "蓝晶", .short = "蓝晶", .desc = "+240 法力", .cost = 300, .stats = .{ .mp = 240 }, .color = mag },
    .{ .name = "风刃匕首", .short = "匕首", .desc = "+12% 攻速", .cost = 300, .stats = .{ .as_pct = 0.12 }, .color = phys },
    .{ .name = "鹰眼手套", .short = "手套", .desc = "+15% 暴击", .cost = 600, .stats = .{ .crit = 0.15 }, .color = phys },
    .{ .name = "轻便靴", .short = "轻靴", .desc = "+40 移速", .cost = 300, .stats = .{ .ms = 40 }, .color = misc },
    .{ .name = "疾行之靴", .short = "疾行", .desc = "+80 移速 +15% 攻速 +10 急速", .cost = 1000, .from = &.{ .boots, .wind_dagger }, .stats = .{ .ms = 80, .as_pct = 0.15, .haste = 10 }, .color = misc },
    .{ .name = "断界重剑", .short = "断界", .desc = "+60 攻击 +25% 暴击 +35% 暴伤", .cost = 3300, .from = &.{ .short_blade, .short_blade, .eagle_glove }, .stats = .{ .ad = 60, .crit = 0.25, .crit_dmg = 0.35 }, .color = phys },
    .{ .name = "饮魂刃", .short = "饮魂", .desc = "+50 攻击 +18% 生命偷取", .cost = 3000, .from = &.{ .short_blade, .short_blade, .red_crystal }, .stats = .{ .ad = 50, .lifesteal = 0.18, .hp = 100 }, .color = phys },
    .{ .name = "雷鸣双刃", .short = "雷鸣", .desc = "+40% 攻速 +20% 暴击；普攻附带 35 魔法伤害", .cost = 2600, .from = &.{ .wind_dagger, .wind_dagger, .eagle_glove }, .stats = .{ .as_pct = 0.40, .crit = 0.20 }, .passive = .on_hit_magic, .color = phys },
    .{ .name = "破甲战锤", .short = "破甲", .desc = "+40 攻击 +30% 护甲穿透 +10 穿甲", .cost = 2900, .from = &.{ .short_blade, .short_blade }, .stats = .{ .ad = 40, .armor_pen = 0.30, .lethality = 10, .haste = 10 }, .color = phys },
    .{ .name = "星界法冠", .short = "法冠", .desc = "+110 法强；总法强提升 25%", .cost = 3400, .from = &.{ .novice_wand, .novice_wand }, .stats = .{ .ap = 110 }, .passive = .ap_amp, .color = mag },
    .{ .name = "余烬典籍", .short = "余烬", .desc = "+75 法强 +200 生命；技能灼烧 3 秒", .cost = 2900, .from = &.{ .novice_wand, .red_crystal }, .stats = .{ .ap = 75, .hp = 200, .haste = 10 }, .passive = .burn, .color = mag },
    .{ .name = "虚空权杖", .short = "虚空", .desc = "+70 法强 +35% 法术穿透", .cost = 2800, .from = &.{ .novice_wand, .novice_wand }, .stats = .{ .ap = 70, .magic_pen = 0.35 }, .color = mag },
    .{ .name = "回响之杖", .short = "回响", .desc = "+65 法强 +300 法力 +20 急速；施法后强化下次普攻", .cost = 2700, .from = &.{ .novice_wand, .blue_crystal }, .stats = .{ .ap = 65, .mp = 300, .haste = 20, .mp_regen = 1.5 }, .passive = .empower, .color = mag },
    .{ .name = "荆棘战甲", .short = "荆棘", .desc = "+65 护甲 +250 生命；反弹普攻伤害", .cost = 2600, .from = &.{ .leather_vest, .leather_vest, .red_crystal }, .stats = .{ .armor = 65, .hp = 250 }, .passive = .thorns, .color = def },
    .{ .name = "圣辉护符", .short = "圣辉", .desc = "+50 魔抗 +300 生命；濒死时获得护盾（60 秒）", .cost = 2700, .from = &.{ .ward_cloak, .red_crystal }, .stats = .{ .mr = 50, .hp = 300 }, .passive = .lifeline, .color = def },
    .{ .name = "泰坦腰带", .short = "泰坦", .desc = "+450 生命 +20 急速 +25 攻击", .cost = 2800, .from = &.{ .red_crystal, .red_crystal, .short_blade }, .stats = .{ .hp = 450, .haste = 20, .ad = 25, .hp_regen = 2 }, .color = def },
};

// ------------------------------------------------------ minions & structures

pub const UnitKind = enum {
    hero,
    melee,
    ranged,
    siege,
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

/// 隙's kit timings and tuning (docs/heroes.md#ash). Perches are the crouch on a trunk or wall before each launch.
pub const ash = struct {
    pub const stack_lethality: f32 = 0.2;
    pub const stack_cap: u8 = 150;
    pub const whet_time: f32 = 4;
    pub const whet_ms: f32 = 0.35;
    pub const whet_ms_dur: f32 = 1.5;
    pub const vault_perch: f32 = 0.38;
    pub const vault_dist: f32 = 750;
    pub const vault_speed: f32 = 2800;
    pub const vault_cone: f32 = 35.0 * std.math.pi / 180.0;
    pub const grove_draw: f32 = 2.5;
    pub const grove_perch = [3]f32{ 0.22, 0.22, 0.45 };
    pub const grove_mult = [3]f32{ 1.0, 1.4, 2.0 };
    pub const grove_speed: f32 = 3200;
};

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
