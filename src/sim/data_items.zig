//! League of Legends 2026 (Season 16) item roster, build trees, passives, and actives.
const std = @import("std");
const style = @import("../style.zig");
const data = @import("data.zig");
const Stats = data.Stats;

pub const Tier = enum(u8) { starter, basic, boots, epic, legendary };

pub const ItemId = enum(u8) {
    none,
    // Consumable & Starters
    potion,
    dorans_blade,
    dorans_shield,
    dorans_ring,
    // Basic components
    long_sword,
    pickaxe,
    bf_sword,
    dagger,
    crit_cloak,
    amp_tome,
    blasting_wand,
    needless_rod,
    ruby_crystal,
    sapphire_crystal,
    cloth_armor,
    null_mantle,
    glowing_mote,
    // Boots
    boots,
    steelcaps,
    merc_treads,
    ionian_boots,
    berserkers,
    sorc_shoes,
    // Epic components
    caulfields,
    phage,
    tunneler,
    sheen,
    tiamat,
    vamp_scepter,
    hearthbound,
    bramble_vest,
    bami_cinder,
    giants_belt,
    haunting_guise,
    fiendish_codex,
    dirk,
    // Legendary — Fighter / Bruiser
    sundered_sky,
    black_cleaver,
    trinity_force,
    eclipse,
    steraks_gage,
    deaths_dance,
    ravenous_hydra,
    stridebreaker,
    botrk,
    spear_shojin,
    overlords_bloodmail,
    // Legendary — Crit / Assassin
    infinity_edge,
    bloodthirster,
    bastionbreaker,
    // Legendary — AP Bruiser / Mage
    riftmaker,
    liandrys,
    rylais,
    bloodletters_curse,
    zhonyas,
    rabadons,
    void_staff,
    // Legendary — Tank / Defense
    heartsteel,
    jaksho,
    sunfire_aegis,
    unending_despair,
    thornmail,
    spirit_visage,
};

pub const Passive = enum(u8) {
    none,
    dorans_shield,
    dorans_ring,
    steelcaps,
    merc_treads,
    ionian_boots,
    sorc_shoes,
    phage,
    sheen,
    cleave,
    bramble,
    bami,
    haunting_guise,
    sundered_sky,
    black_cleaver,
    trinity_force,
    eclipse,
    steraks_gage,
    deaths_dance,
    ravenous_hydra,
    stridebreaker,
    botrk,
    spear_shojin,
    overlords_bloodmail,
    bloodthirster,
    bastionbreaker,
    riftmaker,
    liandrys,
    rylais,
    bloodletters_curse,
    rabadons,
    heartsteel,
    jaksho,
    sunfire_aegis,
    unending_despair,
    thornmail,
    spirit_visage,
};

pub const Active = enum(u8) {
    none,
    potion,
    tiamat,
    ravenous,
    stridebreaker,
    stasis,
};

pub const Item = struct {
    name: []const u8,
    short: []const u8, // two-glyph icon badge
    desc: []const u8,
    cost: u16, // total price including components
    tier: Tier = .basic,
    from: []const ItemId = &.{},
    stats: Stats = .{},
    passive: Passive = .none,
    active: Active = .none,
    active_cd: f32 = 0,
    color: [3]f32 = style.slate,
};

const phys = style.k(style.ui.physical, 0.8);
const mag = style.k(style.ui.magic, 0.8);
const def = style.k(style.ui.good, 0.7);
const misc = style.k(style.gold, 0.8);
const red = style.ui.bad;

pub const items = [_]Item{
    .{ .name = "", .short = "", .desc = "", .cost = 0, .tier = .starter },
    // Consumable & Starters
    .{ .name = "生命药水", .short = "红药", .desc = "主动：8 秒内回复 130 生命", .cost = 50, .tier = .starter, .active = .potion, .color = red },
    .{ .name = "多兰之刃", .short = "多兰剑", .desc = "+10 攻击 +80 生命 +2.5% 全能吸血与生命偷取", .cost = 450, .tier = .starter, .stats = .{ .ad = 10, .hp = 80, .lifesteal = 0.025, .omnivamp = 0.025 }, .color = phys },
    .{ .name = "多兰之盾", .short = "多兰盾", .desc = "+110 生命 +0.8/秒回血；受英雄伤害后 8 秒内随已损生命回复至多 45 生命", .cost = 450, .tier = .starter, .stats = .{ .hp = 110, .hp_regen = 0.8 }, .passive = .dorans_shield, .color = def },
    .{ .name = "多兰之戒", .short = "多兰戒", .desc = "+18 法强 +90 生命 +1/秒回蓝；普攻对小兵+5 伤，命中英雄 5 秒回蓝翻倍（无蓝转回血）", .cost = 400, .tier = .starter, .stats = .{ .ap = 18, .hp = 90, .mp_regen = 1.0 }, .passive = .dorans_ring, .color = mag },
    // Basic components
    .{ .name = "长剑", .short = "长剑", .desc = "+10 攻击力", .cost = 350, .tier = .basic, .stats = .{ .ad = 10 }, .color = phys },
    .{ .name = "十字镐", .short = "十字镐", .desc = "+25 攻击力", .cost = 875, .tier = .basic, .stats = .{ .ad = 25 }, .color = phys },
    .{ .name = "暴风之剑", .short = "大剑", .desc = "+40 攻击力", .cost = 1300, .tier = .basic, .stats = .{ .ad = 40 }, .color = phys },
    .{ .name = "短剑", .short = "短剑", .desc = "+10% 攻击速度", .cost = 250, .tier = .basic, .stats = .{ .as_pct = 0.10 }, .color = phys },
    .{ .name = "灵巧披风", .short = "暴击", .desc = "+15% 暴击几率", .cost = 600, .tier = .basic, .stats = .{ .crit = 0.15 }, .color = phys },
    .{ .name = "增幅典籍", .short = "典籍", .desc = "+20 法术强度", .cost = 400, .tier = .basic, .stats = .{ .ap = 20 }, .color = mag },
    .{ .name = "爆裂魔杖", .short = "魔杖", .desc = "+45 法术强度", .cost = 850, .tier = .basic, .stats = .{ .ap = 45 }, .color = mag },
    .{ .name = "无用大棒", .short = "大棒", .desc = "+65 法术强度", .cost = 1200, .tier = .basic, .stats = .{ .ap = 65 }, .color = mag },
    .{ .name = "红水晶", .short = "红晶", .desc = "+150 生命值", .cost = 400, .tier = .basic, .stats = .{ .hp = 150 }, .color = def },
    .{ .name = "蓝水晶", .short = "蓝晶", .desc = "+300 法力值", .cost = 300, .tier = .basic, .stats = .{ .mp = 300 }, .color = mag },
    .{ .name = "布甲", .short = "布甲", .desc = "+15 护甲", .cost = 300, .tier = .basic, .stats = .{ .armor = 15 }, .color = def },
    .{ .name = "抗魔斗篷", .short = "斗篷", .desc = "+20 魔法抗性", .cost = 400, .tier = .basic, .stats = .{ .mr = 20 }, .color = def },
    .{ .name = "微光微粒", .short = "微粒", .desc = "+5 技能急速", .cost = 250, .tier = .basic, .stats = .{ .haste = 5 }, .color = misc },
    // Boots
    .{ .name = "速度之靴", .short = "草鞋", .desc = "+25 移动速度（限购一双鞋）", .cost = 300, .tier = .boots, .stats = .{ .ms = 25 }, .color = misc },
    .{ .name = "铁板靴", .short = "铁板", .desc = "+45 移速 +25 护甲；镀层：格挡 10% 敌方普攻伤害", .cost = 1200, .tier = .boots, .from = &.{ .boots, .cloth_armor }, .stats = .{ .ms = 45, .armor = 25 }, .passive = .steelcaps, .color = def },
    .{ .name = "水银之靴", .short = "水银", .desc = "+45 移速 +20 魔抗；韧性：控制持续时间缩短 30%", .cost = 1250, .tier = .boots, .from = &.{ .boots, .null_mantle }, .stats = .{ .ms = 45, .mr = 20 }, .passive = .merc_treads, .color = def },
    .{ .name = "明朗之靴", .short = "明朗", .desc = "+45 移速 +10 急速；洞察：闪现急速 +10", .cost = 900, .tier = .boots, .from = &.{ .boots, .glowing_mote }, .stats = .{ .ms = 45, .haste = 10 }, .passive = .ionian_boots, .color = misc },
    .{ .name = "狂战士胫甲", .short = "攻速", .desc = "+45 移速 +30% 攻击速度", .cost = 1100, .tier = .boots, .from = &.{ .boots, .dagger, .dagger }, .stats = .{ .ms = 45, .as_pct = 0.30 }, .color = phys },
    .{ .name = "法师之靴", .short = "法穿", .desc = "+45 移速；+12 固定法术穿透", .cost = 1100, .tier = .boots, .from = &.{.boots}, .stats = .{ .ms = 45 }, .passive = .sorc_shoes, .color = mag },
    // Epic components
    .{ .name = "考尔菲德的战锤", .short = "战锤", .desc = "+20 攻击 +10 技能急速", .cost = 1050, .tier = .epic, .from = &.{ .long_sword, .long_sword, .glowing_mote }, .stats = .{ .ad = 20, .haste = 10 }, .color = phys },
    .{ .name = "净蚀", .short = "净蚀", .desc = "+15 攻击 +200 生命；狂怒：普攻命中获 +20 移速（2 秒）", .cost = 1100, .tier = .epic, .from = &.{ .ruby_crystal, .long_sword }, .stats = .{ .ad = 15, .hp = 200 }, .passive = .phage, .color = phys },
    .{ .name = "掘道钻头", .short = "钻头", .desc = "+15 攻击 +250 生命", .cost = 1150, .tier = .epic, .from = &.{ .long_sword, .ruby_crystal }, .stats = .{ .ad = 15, .hp = 250 }, .color = phys },
    .{ .name = "耀光", .short = "耀光", .desc = "+10 技能急速；咒刃：施法后下次普攻附 100% 基础攻击物理伤（1.5 秒）", .cost = 900, .tier = .epic, .from = &.{.glowing_mote}, .stats = .{ .haste = 10 }, .passive = .sheen, .color = misc },
    .{ .name = "提亚马特", .short = "提亚", .desc = "+20 攻击；顺劈：普攻溅射周围；主动：横扫造成 75% 攻击物理伤（10 秒）", .cost = 1200, .tier = .epic, .from = &.{ .long_sword, .long_sword }, .stats = .{ .ad = 20 }, .passive = .cleave, .active = .tiamat, .active_cd = 10, .color = phys },
    .{ .name = "吸血鬼节杖", .short = "吸血", .desc = "+15 攻击 +7% 生命偷取", .cost = 900, .tier = .epic, .from = &.{.long_sword}, .stats = .{ .ad = 15, .lifesteal = 0.07 }, .color = phys },
    .{ .name = "炉缚之斧", .short = "炉斧", .desc = "+20 攻击 +20% 攻击速度", .cost = 1200, .tier = .epic, .from = &.{ .long_sword, .dagger, .long_sword }, .stats = .{ .ad = 20, .as_pct = 0.20 }, .color = phys },
    .{ .name = "棘刺背心", .short = "小反", .desc = "+30 护甲；荆棘：反弹 10 魔法伤害并施加 40% 重伤（3 秒）", .cost = 800, .tier = .epic, .from = &.{ .cloth_armor, .cloth_armor }, .stats = .{ .armor = 30 }, .passive = .bramble, .color = def },
    .{ .name = "斑比的熔渣", .short = "熔渣", .desc = "+150 生命 +5 急速；献祭：交战每秒灼烧周围 15 魔法伤害（兵野+50%）", .cost = 900, .tier = .epic, .from = &.{ .ruby_crystal, .glowing_mote }, .stats = .{ .hp = 150, .haste = 5 }, .passive = .bami, .color = def },
    .{ .name = "巨人腰带", .short = "腰带", .desc = "+350 生命值", .cost = 900, .tier = .epic, .from = &.{.ruby_crystal}, .stats = .{ .hp = 350 }, .color = def },
    .{ .name = "幽魂面具", .short = "面具", .desc = "+30 法强 +200 生命；狂怒：英雄交战每秒增伤 2%（至多 6%）", .cost = 1300, .tier = .epic, .from = &.{ .amp_tome, .ruby_crystal }, .stats = .{ .ap = 30, .hp = 200 }, .passive = .haunting_guise, .color = mag },
    .{ .name = "恶魔法典", .short = "法典", .desc = "+25 法强 +10 技能急速", .cost = 850, .tier = .epic, .from = &.{ .amp_tome, .glowing_mote }, .stats = .{ .ap = 25, .haste = 10 }, .color = mag },
    .{ .name = "锯齿短匕", .short = "短匕", .desc = "+20 攻击 +10 穿甲", .cost = 1000, .tier = .epic, .from = &.{ .long_sword, .long_sword }, .stats = .{ .ad = 20, .lethality = 10 }, .color = phys },
    // Legendary — Fighter / Bruiser
    .{ .name = "裂天", .short = "裂天", .desc = "+40 攻击 +400 生命 +10 急速；光盾打击：对英雄首击必暴（175%）并回复 100% 基础攻击+6% 已损生命（6 秒）", .cost = 3100, .tier = .legendary, .from = &.{ .tunneler, .caulfields, .ruby_crystal }, .stats = .{ .ad = 40, .hp = 400, .haste = 10 }, .passive = .sundered_sky, .color = phys },
    .{ .name = "黑色切割者", .short = "黑切", .desc = "+40 攻击 +400 生命 +20 急速；切割：物理伤害削减目标 5% 护甲（至多 30%，6 秒）并获 +20 移速", .cost = 3000, .tier = .legendary, .from = &.{ .phage, .caulfields, .ruby_crystal }, .stats = .{ .ad = 40, .hp = 400, .haste = 20 }, .passive = .black_cleaver, .color = phys },
    .{ .name = "三相之力", .short = "三相", .desc = "+36 攻击 +30% 攻速 +333 生命 +15 急速；咒刃：施法后下次普攻附 200% 基础攻击物理伤（1.5 秒）+普攻提速", .cost = 3333, .tier = .legendary, .from = &.{ .sheen, .phage, .hearthbound }, .stats = .{ .ad = 36, .as_pct = 0.30, .hp = 333, .haste = 15 }, .passive = .trinity_force, .color = phys },
    .{ .name = "星蚀", .short = "星蚀", .desc = "+60 攻击 +15 急速；永升之月：2 秒内 2 次攻击/技能命中英雄附 6% 目标最大生命物理伤并获护盾（6 秒）", .cost = 2900, .tier = .legendary, .from = &.{ .caulfields, .pickaxe, .long_sword }, .stats = .{ .ad = 60, .haste = 15 }, .passive = .eclipse, .color = phys },
    .{ .name = "斯特拉克的挑战护手", .short = "血手", .desc = "+400 生命；巨爪：+45% 基础攻击、+20% 韧性；救主灵刃：濒死(<30%)获 60% 额外生命护盾（90 秒）", .cost = 3200, .tier = .legendary, .from = &.{ .pickaxe, .tunneler, .ruby_crystal }, .stats = .{ .hp = 400 }, .passive = .steraks_gage, .color = phys },
    .{ .name = "死亡之舞", .short = "死舞", .desc = "+60 攻击 +50 护甲 +15 急速；无视痛苦：30% 所受伤害转为 3 秒真实流血，参与击杀清除流血并回血", .cost = 3300, .tier = .legendary, .from = &.{ .caulfields, .pickaxe, .cloth_armor }, .stats = .{ .ad = 60, .armor = 50, .haste = 15 }, .passive = .deaths_dance, .color = phys },
    .{ .name = "贪欲九头蛇", .short = "贪欲", .desc = "+65 攻击 +15 急速 +12% 吸血；顺劈溅射；主动：横扫造成 80% 攻击物理伤并触发 150% 吸血（10 秒）", .cost = 3300, .tier = .legendary, .from = &.{ .tiamat, .vamp_scepter, .caulfields }, .stats = .{ .ad = 65, .haste = 15, .lifesteal = 0.12 }, .passive = .ravenous_hydra, .active = .ravenous, .active_cd = 10, .color = phys },
    .{ .name = "挺进破坏者", .short = "挺进", .desc = "+40 攻击 +25% 攻速 +450 生命；顺劈+提速；主动：周围 450 造成 80% 攻击伤、减速 35% 并按命中英雄提速（15 秒）", .cost = 3300, .tier = .legendary, .from = &.{ .tiamat, .phage, .dagger }, .stats = .{ .ad = 40, .as_pct = 0.25, .hp = 450 }, .passive = .stridebreaker, .active = .stridebreaker, .active_cd = 15, .color = phys },
    .{ .name = "破败王者之刃", .short = "破败", .desc = "+40 攻击 +25% 攻速 +10% 吸血；普攻附目标 8% 当前生命物理伤；3 击命中英雄偷取 25% 移速（15 秒）", .cost = 3200, .tier = .legendary, .from = &.{ .vamp_scepter, .hearthbound, .pickaxe }, .stats = .{ .ad = 40, .as_pct = 0.25, .lifesteal = 0.10 }, .passive = .botrk, .color = phys },
    .{ .name = "朔极之矛", .short = "青龙", .desc = "+45 攻击 +450 生命；龙力：基础技能额外 +25 急速；聚念：技能命中叠至多 4 层，每层 +3% 技能伤害", .cost = 3100, .tier = .legendary, .from = &.{ .tunneler, .caulfields, .ruby_crystal }, .stats = .{ .ad = 45, .hp = 450 }, .passive = .spear_shojin, .color = phys },
    .{ .name = "霸王血铠", .short = "血铠", .desc = "+40 攻击 +500 生命；暴政：获 2.5% 额外生命的攻击力；报复：随已损生命至多额外提升 12% 攻击力", .cost = 3300, .tier = .legendary, .from = &.{ .tunneler, .tunneler, .ruby_crystal }, .stats = .{ .ad = 40, .hp = 500 }, .passive = .overlords_bloodmail, .color = phys },
    // Legendary — Crit / Assassin
    .{ .name = "无尽之刃", .short = "无尽", .desc = "+70 攻击 +25% 暴击 +40% 暴击伤害", .cost = 3400, .tier = .legendary, .from = &.{ .bf_sword, .pickaxe, .crit_cloak }, .stats = .{ .ad = 70, .crit = 0.25, .crit_dmg = 0.40 }, .color = phys },
    .{ .name = "饮血剑", .short = "饮血", .desc = "+80 攻击 +15% 生命偷取；灵液盾：满血溢出生命偷取转化为护盾", .cost = 3400, .tier = .legendary, .from = &.{ .bf_sword, .pickaxe, .vamp_scepter }, .stats = .{ .ad = 80, .lifesteal = 0.15 }, .passive = .bloodthirster, .color = phys },
    .{ .name = "破垒重刃", .short = "破垒", .desc = "+55 攻击 +22 穿甲 +15 急速；定向爆破：技能附真实伤害（8 秒）；参与击杀后下次攻塔附高额真伤", .cost = 3200, .tier = .legendary, .from = &.{ .dirk, .caulfields, .long_sword }, .stats = .{ .ad = 55, .lethality = 22, .haste = 15 }, .passive = .bastionbreaker, .color = phys },
    // Legendary — AP Bruiser / Mage
    .{ .name = "峡谷制造者", .short = "峡谷", .desc = "+70 法强 +350 生命 +15 急速；虚空腐蚀：交战 4 秒至多 +8% 伤害并获 10% 全能吸血；+2% 额外生命法强", .cost = 3100, .tier = .legendary, .from = &.{ .haunting_guise, .fiendish_codex }, .stats = .{ .ap = 70, .hp = 350, .haste = 15 }, .passive = .riftmaker, .color = mag },
    .{ .name = "兰德里的折磨", .short = "大面", .desc = "+60 法强 +300 生命；折磨：技能灼烧目标 3 秒（每秒 2% 最大生命魔伤）；交战至多 +6% 伤害", .cost = 3000, .tier = .legendary, .from = &.{ .haunting_guise, .blasting_wand }, .stats = .{ .ap = 60, .hp = 300 }, .passive = .liandrys, .color = mag },
    .{ .name = "瑞莱的冰晶节杖", .short = "冰杖", .desc = "+65 法强 +400 生命；冰霜：技能伤害减速目标 30%（1 秒）", .cost = 2600, .tier = .legendary, .from = &.{ .blasting_wand, .giants_belt, .amp_tome }, .stats = .{ .ap = 65, .hp = 400 }, .passive = .rylais, .color = mag },
    .{ .name = "血铭诅咒", .short = "血铭", .desc = "+60 法强 +350 生命 +15 急速；恶腐：技能魔伤削减目标 7.5% 魔抗（至多 30%，6 秒）", .cost = 2900, .tier = .legendary, .from = &.{ .haunting_guise, .fiendish_codex }, .stats = .{ .ap = 60, .hp = 350, .haste = 15 }, .passive = .bloodletters_curse, .color = mag },
    .{ .name = "中娅沙漏", .short = "金身", .desc = "+105 法强 +50 护甲；主动【凝滞】：2.5 秒金身无敌且不可选中，期间无法行动（120 秒）", .cost = 3250, .tier = .legendary, .from = &.{ .needless_rod, .cloth_armor }, .stats = .{ .ap = 105, .armor = 50 }, .active = .stasis, .active_cd = 120, .color = mag },
    .{ .name = "灭世者的死亡之帽", .short = "大帽", .desc = "+130 法强；魔法乐章：总法强提升 30%", .cost = 3500, .tier = .legendary, .from = &.{ .needless_rod, .needless_rod }, .stats = .{ .ap = 130 }, .passive = .rabadons, .color = mag },
    .{ .name = "虚空之杖", .short = "法穿", .desc = "+95 法强 +40% 法术穿透", .cost = 3000, .tier = .legendary, .from = &.{ .blasting_wand, .amp_tome }, .stats = .{ .ap = 95, .magic_pen = 0.40 }, .color = mag },
    // Legendary — Tank / Defense
    .{ .name = "心之钢", .short = "心钢", .desc = "+900 生命 +3/秒回血；庞然吞食：贴近英雄 3 秒充能，普攻附 80+6% 额外生命物理伤并永久增生命（30 秒）", .cost = 3000, .tier = .legendary, .from = &.{ .giants_belt, .ruby_crystal }, .stats = .{ .hp = 900, .hp_regen = 3 }, .passive = .heartsteel, .color = def },
    .{ .name = "千变者贾修", .short = "贾修", .desc = "+350 生命 +45 护甲 +45 魔抗；虚空韧性：英雄交战 5 秒后额外双抗提升 30%", .cost = 3200, .tier = .legendary, .from = &.{ .ruby_crystal, .cloth_armor, .null_mantle }, .stats = .{ .hp = 350, .armor = 45, .mr = 45 }, .passive = .jaksho, .color = def },
    .{ .name = "日炎圣盾", .short = "日炎", .desc = "+450 生命 +50 护甲 +15 急速；献祭：交战每秒灼烧周围 20+1.5% 额外生命魔伤（兵野+50%）", .cost = 2800, .tier = .legendary, .from = &.{ .bami_cinder, .cloth_armor, .ruby_crystal }, .stats = .{ .hp = 450, .armor = 50, .haste = 15 }, .passive = .sunfire_aegis, .color = def },
    .{ .name = "无终恨意", .short = "恨意", .desc = "+400 生命 +45 护甲 +25 魔抗 +10 急速；苦痛：英雄交战每 4 秒震击周围造成 3% 额外生命魔伤并吸取 250% 生命", .cost = 2800, .tier = .legendary, .from = &.{ .ruby_crystal, .cloth_armor, .null_mantle }, .stats = .{ .hp = 400, .armor = 45, .mr = 25, .haste = 10 }, .passive = .unending_despair, .color = def },
    .{ .name = "荆棘之甲", .short = "反甲", .desc = "+75 护甲 +150 生命；荆棘：受普攻反弹 20+15% 额外护甲魔伤并施加 40% 重伤（3 秒）", .cost = 2450, .tier = .legendary, .from = &.{ .bramble_vest, .giants_belt }, .stats = .{ .armor = 75, .hp = 150 }, .passive = .thornmail, .color = def },
    .{ .name = "振奋盔甲", .short = "振奋", .desc = "+400 生命 +50 魔抗 +10 急速 +3/秒回血；无尽活力：所受治疗与护盾效果提升 25%", .cost = 2700, .tier = .legendary, .from = &.{ .giants_belt, .null_mantle, .glowing_mote }, .stats = .{ .hp = 400, .mr = 50, .haste = 10, .hp_regen = 3 }, .passive = .spirit_visage, .color = def },
};

comptime {
    if (items.len != std.enums.values(ItemId).len) @compileError("items table length mismatch with ItemId enum");
}
