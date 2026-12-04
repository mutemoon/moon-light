//! Per-hero static definitions & kit tuning constants, split from data.zig to stay within the line budget.
const std = @import("std");
const data = @import("data.zig");
const HeroDef = data.HeroDef;

pub const raw_heroes = [_]HeroDef{
    .{
        .name = "磐",
        .title = "镇岳卫",
        .role = "近战 · 承伤反击",
        .lore = "玄甲映月，六盾镇关；立身处便是不可逾越的城垣。",
        .passive = .{ "负岳", "所受伤害的 40% 蓄为「岳势」；岳势是你的攻防弹药" },
        .base = .{ .hp = 660, .mp = 300, .hp_regen = 1.8, .mp_regen = 1.6, .ad = 64, .armor = 36, .mr = 32, .attack_speed = 0.68, .ms = 325, .range = 160 },
        .per = .{ .hp = 108, .mp = 40, .hp_regen = 0.16, .mp_regen = 0.12, .ad = 4.2, .armor = 4.4, .mr = 2.0, .as_pct = 0.025 },
        .projectile_speed = 0,
        .color = undefined,
        .abilities = .{
            .{ .style = .cleave, .windup = 0.34, .recover = 0.30, .name = "裂岳", .desc = "扇形重击并减速 30%；附加岳势 25% 的伤害", .kind = .cone, .cd = 7, .cd_per = 0.6, .mana = 35, .dmg = 65, .dmg_per = 36, .ad = 0.75, .range = 500, .radius = 0.65, .cc = .slow, .cc_amt = 0.3, .cc_dur = 1.5 },
            .{ .style = .mend, .windup = 0.24, .recover = 0.16, .name = "磐壁", .desc = "消耗全部岳势，等量化为护盾并提升双抗 4 秒", .kind = .self_buff, .cd = 14, .cd_per = 1, .mana = 50, .shield = 70, .shield_per = 35, .buff = .{ .armor = 14, .mr = 14 }, .buff_per = .{ .armor = 4, .mr = 4 }, .buff_dur = 4 },
            .{ .style = .charge, .windup = 0.24, .recover = 0.30, .name = "破关", .desc = "冲锋，落点范围伤害并眩晕 0.6 秒", .kind = .dash, .cd = 13, .cd_per = 0.8, .mana = 45, .dmg = 55, .dmg_per = 32, .ad = 0.5, .range = 750, .radius = 220, .speed = 2000, .cc = .stun, .cc_amt = 1, .cc_dur = 0.6 },
            .{ .style = .sunder, .windup = 0.60, .recover = 0.30, .name = "镇岳阵", .desc = "六盾外扩重创周围（附加岳势 60%）；3 秒后合围，拉回敌人并治疗", .kind = .special, .cd = 90, .cd_per = 12, .mana = 100, .dmg = 160, .dmg_per = 95, .ad = 0.8, .radius = 520, .cc = .stun, .cc_amt = 1, .cc_dur = 0.75 },
        },
        .skill_order = .{ 0, 2, 1 },
        .build = &.{ .dorans_shield, .boots, .sunfire_aegis, .steelcaps, .heartsteel, .jaksho, .spirit_visage, .thornmail },
    },
    .{
        .name = "隙",
        .title = "隐竹客",
        .role = "近战 · 机动刺杀",
        .lore = "夜风过竹林，刀影掠檐壁；他从不在一处站满一秒。",
        .passive = .{ "落灰", "补刀小兵或野怪 +0.2 穿甲，上限 30；阵亡减半" },
        .base = .{ .hp = 660, .mp = 300, .hp_regen = 1.9, .mp_regen = 1.6, .ad = 70, .armor = 36, .mr = 32, .attack_speed = 0.76, .ms = 340, .range = 150 },
        .per = .{ .hp = 108, .mp = 38, .hp_regen = 0.16, .mp_regen = 0.12, .ad = 4.4, .armor = 4.4, .mr = 2.0, .as_pct = 0.03 },
        .projectile_speed = 0,
        .color = undefined,
        .abilities = .{
            .{ .style = .whet, .windup = 0, .recover = 0, .name = "开刃", .desc = "立即重置普攻；4 秒内下次普攻额外 +30% 攻击力，可暴击，命中后获得衰减移速加成", .kind = .special, .cd = 6, .cd_per = 0.5, .mana = 25, .dmg = 40, .dmg_per = 30, .ad = 0.3, .radius = 260 },
            .{ .style = .whirl, .windup = 0.18, .recover = 0.12, .name = "回风", .desc = "对身边每个敌人各打出一次普攻（含开刃与暴击）", .kind = .special, .cd = 7, .cd_per = 0.5, .mana = 35, .radius = 300 },
            .{ .style = .vault, .windup = 0, .recover = 0.15, .name = "借壁", .desc = "瞬移到墙或建筑上蓄力（再按 E 或右键立即弹出），对沿途敌人造成伤害", .kind = .special, .cd = 16, .cd_per = 1, .mana = 50, .dmg = 65, .dmg_per = 35, .ad = 0.65, .range = 600, .radius = 120 },
            .{ .style = .grove, .windup = 0, .recover = 0.30, .name = "过林", .desc = "连按三次种下三棵灵竹木，依次蹲踩弹射；刀光掠过沿线敌人，伤害逐段增加", .kind = .special, .cd = 100, .cd_per = 15, .mana = 100, .dmg = 150, .dmg_per = 90, .ad = 0.8, .range = 650, .radius = 110 },
        },
        .skill_order = .{ 0, 1, 2 },
        .build = &.{ .dorans_blade, .boots, .eclipse, .ionian_boots, .bastionbreaker, .sundered_sky, .deaths_dance, .steraks_gage },
    },
    .{
        .name = "炽",
        .title = "焚炎君",
        .role = "近战 · 战士压制",
        .lore = "玄冠赤焰披，重刃劈阵前；愈战愈烈的焚炎将一切退路化为灰烬。",
        .passive = .{ "焦刃", "强化普攻 +50 射程，附最大生命魔法伤与等额回复" },
        .base = .{ .hp = 650, .mp = 0, .hp_regen = 0.6, .mp_regen = 0, .ad = 64, .armor = 38, .mr = 32, .attack_speed = 0.66, .ms = 345, .range = 175 },
        .per = .{ .hp = 114, .mp = 0, .hp_regen = 0.2, .mp_regen = 0, .ad = 5.0, .armor = 4.45, .mr = 2.05, .as_pct = 0.025 },
        .projectile_speed = 0,
        .color = undefined,
        .abilities = .{
            .{ .style = .pyre_q, .windup = 0.35, .recover = 0.15, .name = "裂斩", .desc = "4 秒内三段巨刃重斩，每段伤害递增；甜区 +70% 伤害并击飞 0.25 秒", .kind = .special, .cd = 14, .cd_per = 2, .mana = 0, .dmg = 10, .dmg_per = 15, .ad = 0.60, .range = 625, .radius = 300, .cc = .stun, .cc_amt = 1, .cc_dur = 0.25 },
            .{ .style = .pyre_w, .windup = 0.22, .recover = 0.14, .name = "缚链", .desc = "掷出炽链减速目标；命中英雄/大野生成 1 秒束缚圈，未逃脱则拉回并造成二次伤害", .kind = .bolt, .cd = 20, .cd_per = 2, .mana = 0, .dmg = 30, .dmg_per = 10, .ad = 0.40, .range = 825, .radius = 80, .speed = 1800, .cc = .slow, .cc_amt = 0.25, .cc_dur = 1.0, .dtype = .physical },
            .{ .style = .pyre_e, .windup = 0, .recover = 0.05, .name = "掠步", .desc = "被动对英雄伤害 16%+ 转化为治疗；主动短距突进重置普攻，可在其他技能期间施放", .kind = .special, .cd = 9, .cd_per = 1, .mana = 0, .range = 300, .speed = 2680 },
            .{ .style = .pyre_r, .windup = 0, .recover = 0, .name = "焚躯", .desc = "恐惧小兵野怪 3 秒，获衰减高额移速、+20-40% 攻击力、+50-100% 自疗增幅，击杀延长", .kind = .special, .cd = 120, .cd_per = 20, .mana = 0, .radius = 600 },
        },
        .skill_order = .{ 0, 2, 1 },
        .build = &.{ .dorans_blade, .boots, .sundered_sky, .steelcaps, .eclipse, .black_cleaver, .deaths_dance, .steraks_gage },
    },
    .{
        .name = "缺",
        .title = "断剑客",
        .role = "近战 · 轻装刺杀",
        .lore = "断刃尚留半寸锋，随步起落如风卷残雪。",
        .passive = .{ "聚芒", "施放技能积聚剑芒（上限3层），普攻耗层附额外物伤" },
        .base = .{ .hp = 605, .mp = 0, .hp_regen = 1.7, .mp_regen = 0, .ad = 64, .armor = 33, .mr = 32, .attack_speed = 0.66, .ms = 340, .range = 145 },
        .per = .{ .hp = 100, .mp = 0, .hp_regen = 0.14, .mp_regen = 0, .ad = 3.8, .armor = 4.2, .mr = 2.0, .as_pct = 0.035 },
        .projectile_speed = 0,
        .color = undefined,
        .abilities = .{
            .{ .style = .shard_q, .windup = 0.18, .recover = 0.10, .name = "折舞", .desc = "三段突斩并重置普攻；第三段范围扩大、击退且可翻越薄墙", .kind = .special, .cd = 13, .cd_per = 0, .mana = 0, .dmg = 45, .dmg_per = 30, .ad = 0.60, .range = 225, .radius = 150, .cc = .stun, .cc_amt = 1, .cc_dur = 0.25 },
            .{ .style = .shard_w, .windup = 0.25, .recover = 0.12, .name = "震鸣", .desc = "自身迸发震波，造成物理伤害并眩晕周围敌人 0.75 秒", .kind = .special, .cd = 11, .cd_per = 1, .mana = 0, .dmg = 65, .dmg_per = 30, .ad = 1.0, .radius = 300, .cc = .stun, .cc_amt = 1, .cc_dur = 0.75 },
            .{ .style = .shard_e, .windup = 0, .recover = 0, .name = "釉步", .desc = "短距冲刺获得 1 秒护盾；可在冲刺与技能期间自由穿插施放", .kind = .special, .cd = 10, .cd_per = 1, .mana = 0, .range = 250, .shield = 70, .shield_per = 25 },
            .{ .style = .shard_r, .windup = 0.25, .recover = 0.12, .name = "续刃", .desc = "一段重铸长剑增攻、射程与范围 15 秒；二段斩月按已损生命倍增斩杀", .kind = .special, .cd = 120, .cd_per = 30, .mana = 0, .dmg = 100, .dmg_per = 50, .ad = 0.60, .range = 1100, .radius = 200 },
        },
        .skill_order = .{ 0, 2, 1 },
        .build = &.{ .dorans_blade, .boots, .eclipse, .ionian_boots, .sundered_sky, .black_cleaver, .deaths_dance, .ravenous_hydra },
    },
    .{
        .name = "甄",
        .title = "鉴锋手",
        .role = "近战 · 决斗刺杀",
        .lore = "百炼器胎皆有瑕隙，一针点破，金石亦折。",
        .passive = .{ "鉴瑕", "显露敌方英雄方位破绽，击破造成真伤并回血加速" },
        .base = .{ .hp = 620, .mp = 300, .hp_regen = 1.7, .mp_regen = 1.6, .ad = 66, .armor = 34, .mr = 32, .attack_speed = 0.69, .ms = 345, .range = 155 },
        .per = .{ .hp = 100, .mp = 45, .hp_regen = 0.15, .mp_regen = 0.14, .ad = 3.9, .armor = 4.3, .mr = 2.05, .as_pct = 0.032 },
        .projectile_speed = 0,
        .color = undefined,
        .abilities = .{
            .{ .style = .glint_q, .windup = 0.10, .recover = 0.08, .name = "点刺", .desc = "向指定方向突刺并优先击打破绽或残血目标，命中返还 40% 冷却", .kind = .special, .cd = 13, .cd_per = 1.75, .mana = 20, .dmg = 40, .dmg_per = 30, .ad = 0.90, .range = 400, .radius = 260 },
            .{ .style = .glint_w, .windup = 0, .recover = 0.10, .name = "卸势", .desc = "0.75 秒招架免一切伤控后反刺；格挡硬控则改为眩晕 2 秒", .kind = .special, .cd = 24, .cd_per = 2, .mana = 50, .dmg = 100, .dmg_per = 40, .ap = 1.0, .dtype = .magic, .range = 750, .cc = .stun, .cc_amt = 1, .cc_dur = 2.0 },
            .{ .style = .glint_e, .windup = 0, .recover = 0, .name = "连刺", .desc = "重置普攻并提升攻速；下两击依次减速 40% 与必定暴击", .kind = .special, .cd = 11, .cd_per = 1, .mana = 40, .range = 425 },
            .{ .style = .glint_r, .windup = 0.12, .recover = 0.08, .name = "四鉴", .desc = "锁定显露四处破绽；4 秒内全破或击杀展开团队持续回血阵", .kind = .special, .cd = 110, .cd_per = 20, .mana = 100, .range = 500, .radius = 500 },
        },
        .skill_order = .{ 0, 2, 1 },
        .build = &.{ .dorans_blade, .boots, .ravenous_hydra, .steelcaps, .trinity_force, .eclipse, .deaths_dance, .steraks_gage },
    },
    .{
        .name = "翎",
        .title = "瓷羽伶",
        .role = "近战 · 机动战士",
        .lore = "千片青瓷作翎羽，一念收拢成屏，散开则掠阵无双。",
        .passive = .{ "瓷鸣", "技能命中叠层提攻速（最多4层），满层普攻附魔伤" },
        .base = .{ .hp = 630, .mp = 350, .hp_regen = 1.7, .mp_regen = 1.6, .ad = 65, .armor = 36, .mr = 30, .attack_speed = 0.66, .ms = 335, .range = 165 },
        .per = .{ .hp = 104, .mp = 50, .hp_regen = 0.16, .mp_regen = 0.14, .ad = 4.0, .armor = 4.3, .mr = 2.0, .as_pct = 0.025 },
        .projectile_speed = 0,
        .color = undefined,
        .abilities = .{
            .{ .style = .plume_q, .windup = 0.10, .recover = 0.06, .name = "掠瓷", .desc = "冲向目标造成物伤并回血；击杀或命中裂印目标立即刷新冷却", .kind = .special, .cd = 10, .cd_per = 1, .mana = 20, .dmg = 20, .dmg_per = 20, .ad = 0.60, .range = 600 },
            .{ .style = .plume_w, .windup = 0, .recover = 0.10, .name = "敛屏", .desc = "蓄力防御减免 30–50% 双伤，再按或期满前挥扫造成物理伤害", .kind = .special, .cd = 20, .cd_per = 2, .mana = 50, .dmg = 40, .dmg_per = 40, .ad = 0.60, .range = 825, .radius = 240 },
            .{ .style = .plume_e, .windup = 0.08, .recover = 0.06, .name = "双引", .desc = "两段掷刃连线汇合，眩晕路径敌人并标记英雄与大野「裂印」", .kind = .special, .cd = 16, .cd_per = 1.5, .mana = 30, .dmg = 40, .dmg_per = 50, .ap = 0.70, .dtype = .magic, .range = 850, .radius = 110 },
            .{ .style = .plume_r, .windup = 0.22, .recover = 0.12, .name = "千片阵", .desc = "齐射瓷刃标记「裂印」，命中首位敌方英雄展开减速伤害领域", .kind = .bolt, .cd = 125, .cd_per = 20, .mana = 100, .dmg = 100, .dmg_per = 100, .ap = 0.60, .dtype = .magic, .range = 950, .radius = 90, .speed = 1800, .pierce = true },
        },
        .skill_order = .{ 0, 2, 1 },
        .build = &.{ .dorans_blade, .boots, .botrk, .steelcaps, .trinity_force, .sundered_sky, .deaths_dance, .steraks_gage },
    },
    .{
        .name = "弦",
        .title = "悬丝影",
        .role = "近战 · 切入刺杀",
        .lore = "银丝挂高壁，月华锁孤囚；剪锋所指，无墙可阻，无路可逃。",
        .passive = .{ "应釉", "普攻敌方英雄周期性生成 6% 最大生命护盾" },
        .base = .{ .hp = 635, .mp = 340, .hp_regen = 1.7, .mp_regen = 1.6, .ad = 66, .armor = 35, .mr = 32, .attack_speed = 0.65, .ms = 340, .range = 150 },
        .per = .{ .hp = 105, .mp = 45, .hp_regen = 0.15, .mp_regen = 0.14, .ad = 3.8, .armor = 4.4, .mr = 2.05, .as_pct = 0.025 },
        .projectile_speed = 0,
        .color = undefined,
        .abilities = .{
            .{ .style = .cord_q, .windup = 0, .recover = 0, .name = "双切", .desc = "两段强化普攻并加速；延迟 0.75 秒以上二段大幅增伤并转真伤", .kind = .special, .cd = 9, .cd_per = 1, .mana = 40, .dmg = 60, .dmg_per = 25, .ad = 0.90, .range = 325 },
            .{ .style = .cord_w, .windup = 0.25, .recover = 0.12, .name = "弧扫", .desc = "蓄力扇形横扫；外圈附加最大生命伤、重减速并回血", .kind = .special, .cd = 15, .cd_per = 1, .mana = 50, .dmg = 80, .dmg_per = 40, .range = 610, .radius = 0.55 },
            .{ .style = .cord_e, .windup = 0.08, .recover = 0.08, .name = "悬索", .desc = "射索挂墙后蹬壁冲刺，朝英雄距翻倍并撞晕获攻速加成", .kind = .special, .cd = 16, .cd_per = 1, .mana = 70, .dmg = 80, .dmg_per = 30, .ad = 0.75, .range = 800, .radius = 120, .cc = .stun, .cc_amt = 1, .cc_dur = 1.0 },
            .{ .style = .cord_r, .windup = 0, .recover = 0.10, .name = "月牢", .desc = "短暂不可选中跃向目标并震开余敌，4 秒禁区禁止脱离且附当前生命魔伤", .kind = .special, .cd = 140, .cd_per = 25, .mana = 100, .range = 475, .radius = 450 },
        },
        .skill_order = .{ 0, 2, 1 },
        .build = &.{ .dorans_blade, .boots, .trinity_force, .steelcaps, .ravenous_hydra, .spear_shojin, .deaths_dance, .steraks_gage },
    },
    .{
        .name = "砺",
        .title = "重斧卫",
        .role = "近战 · 重装处决",
        .lore = "百斤玄铁开坯斧，见血愈沸，断阵无归。",
        .passive = .{ "渗裂", "普攻技能叠 5 层流血，满层触发沸势 +50% 总攻击力" },
        .base = .{ .hp = 652, .mp = 263, .hp_regen = 2.0, .mp_regen = 1.4, .ad = 64, .armor = 39, .mr = 32, .attack_speed = 0.625, .ms = 340, .range = 175 },
        .per = .{ .hp = 114, .mp = 45, .hp_regen = 0.18, .mp_regen = 0.12, .ad = 5.0, .armor = 4.6, .mr = 2.05, .as_pct = 0.02 },
        .projectile_speed = 0,
        .color = undefined,
        .abilities = .{
            .{ .style = .grit_q, .windup = 0.55, .recover = 0.15, .name = "旋斧", .desc = "环身挥斧；外圈全伤叠流血并按命中英雄回复已损生命，内圈半伤", .kind = .special, .cd = 9, .cd_per = 1, .mana = 40, .dmg = 90, .dmg_per = 15, .ad = 0.90, .radius = 400 },
            .{ .style = .grit_w, .windup = 0, .recover = 0, .name = "沉劈", .desc = "重置并扩距普攻至 300 造成高额伤与减速；击杀返蓝并减半冷却", .kind = .special, .cd = 5, .cd_per = 0, .mana = 30, .range = 300, .cc = .slow, .cc_amt = 0.5, .cc_dur = 1.0 },
            .{ .style = .grit_e, .windup = 0.24, .recover = 0.14, .name = "拽斧", .desc = "被动获高额护甲穿透；主动将前方锥形敌人强拉击飞并减速", .kind = .special, .cd = 26, .cd_per = 2.5, .mana = 45, .range = 535, .radius = 0.50, .cc = .stun, .cc_amt = 1, .cc_dur = 0.75 },
            .{ .style = .grit_r, .windup = 0.35, .recover = 0.15, .name = "断坯", .desc = "跃斩真实伤害，目标每层渗裂+30%伤；斩杀后可再次施放", .kind = .special, .cd = 120, .cd_per = 20, .mana = 100, .dmg = 100, .dmg_per = 100, .ad = 1.20, .dtype = .true_damage, .range = 460 },
        },
        .skill_order = .{ 0, 2, 1 },
        .build = &.{ .dorans_blade, .boots, .stridebreaker, .steelcaps, .steraks_gage, .black_cleaver, .deaths_dance, .jaksho },
    },
    .{
        .name = "玄",
        .title = "封窑主",
        .role = "近战 · 法系重装",
        .lore = "黑窑一闭天地绝，杵落处万籁俱灰，生者唯剩其一。",
        .passive = .{ "烟萦", "命中 3 次激活黑烟光环持续魔伤、加速且普攻附 40% AP" },
        .base = .{ .hp = 645, .mp = 0, .hp_regen = 1.8, .mp_regen = 0, .ad = 61, .armor = 37, .mr = 32, .attack_speed = 0.62, .ms = 335, .range = 175 },
        .per = .{ .hp = 108, .mp = 0, .hp_regen = 0.16, .mp_regen = 0, .ad = 3.7, .armor = 4.2, .mr = 2.0, .as_pct = 0.02 },
        .projectile_speed = 0,
        .color = undefined,
        .abilities = .{
            .{ .style = .soot_q, .windup = 0.45, .recover = 0.15, .name = "重杵", .desc = "前方矩形猛砸造成魔法伤害，仅命中孤立单个目标时显著增伤", .kind = .special, .cd = 8, .cd_per = 1, .mana = 0, .dmg = 45, .dmg_per = 35, .ad = 1.20, .ap = 0.70, .dtype = .magic, .range = 625, .radius = 160 },
            .{ .style = .soot_w, .windup = 0, .recover = 0.08, .name = "凝壳", .desc = "被动储伤为池；一段化为护盾，二段重施消耗剩余护盾回血", .kind = .special, .cd = 12, .cd_per = 1, .mana = 0, .dtype = .magic },
            .{ .style = .soot_e, .windup = 0.35, .recover = 0.15, .name = "烟爪", .desc = "被动获法术穿透；主动伸爪拖拽前方敌人 250 单位并造成魔伤", .kind = .special, .cd = 18, .cd_per = 2, .mana = 0, .dmg = 45, .dmg_per = 15, .ap = 0.40, .dtype = .magic, .range = 700, .radius = 160 },
            .{ .style = .soot_r, .windup = 0.38, .recover = 0.15, .name = "封窑", .desc = "将目标拖入黑窑单挑 7 秒隔绝外界；击杀窃取 10% 属性并召残影", .kind = .special, .cd = 140, .cd_per = 20, .mana = 0, .dtype = .magic, .range = 650, .radius = 1200 },
        },
        .skill_order = .{ 0, 2, 1 },
        .build = &.{ .dorans_ring, .boots, .rylais, .steelcaps, .riftmaker, .liandrys, .bloodletters_curse, .zhonyas },
    },
    .{
        .name = "霆",
        .title = "撼塔兽",
        .role = "近战 · 重装破阵",
        .lore = "奔雷起足，裂塔熄火；古窑石兽怒吼时，城垣亦随之震颤。",
        .passive = .{ "涌息", "攻击或承受伤害时周期性回复自身生命，肉搏续航极强" },
        .base = .{ .hp = 650, .mp = 350, .hp_regen = 1.9, .mp_regen = 1.6, .ad = 65, .armor = 37, .mr = 32, .attack_speed = 0.625, .ms = 340, .range = 175 },
        .per = .{ .hp = 112, .mp = 45, .hp_regen = 0.17, .mp_regen = 0.14, .ad = 4.0, .armor = 4.5, .mr = 2.1, .as_pct = 0.025 },
        .projectile_speed = 0,
        .color = undefined,
        .abilities = .{
            .{ .style = .storm_q, .windup = 0, .recover = 0, .name = "奔雷", .desc = "获得移速加成（朝敌方英雄更强），下次普攻造成重击并眩晕", .kind = .special, .cd = 14, .cd_per = 1, .mana = 50, .dmg = 50, .dmg_per = 25, .ad = 0.75, .range = 300 },
            .{ .style = .storm_w, .windup = 0.14, .recover = 0.10, .name = "重啮", .desc = "撕咬目标并留印；对同一印记再施造成双倍伤并回复自身生命", .kind = .special, .cd = 5, .cd_per = 0, .mana = 30, .dmg = 40, .dmg_per = 20, .ad = 0.65, .range = 325 },
            .{ .style = .storm_e, .windup = 0.12, .recover = 0.10, .name = "落霆", .desc = "指定区 1.2 秒后落雷减速；落雷时自身位于圈内则获得护盾", .kind = .special, .cd = 13, .cd_per = 0, .mana = 60, .dmg = 70, .dmg_per = 35, .ad = 0.80, .range = 1200, .radius = 300 },
            .{ .style = .storm_r, .windup = 0.15, .recover = 0.15, .name = "天倾", .desc = "跃砸范围减速、获额外生命，并震熄附近敌方防御塔 4–8 秒", .kind = .special, .cd = 160, .cd_per = 20, .mana = 100, .dmg = 150, .dmg_per = 125, .ad = 1.50, .range = 550, .radius = 350 },
        },
        .skill_order = .{ 1, 0, 2 },
        .build = &.{ .dorans_ring, .boots, .riftmaker, .merc_treads, .unending_despair, .spirit_visage, .jaksho, .steraks_gage },
    },
    .{
        .name = "魁",
        .title = "陶拳豪",
        .role = "近战 · 承伤重拳",
        .lore = "双拳擂碎千钧胎，挨得最狠的拳，往往打回最致命的一击。",
        .passive = .{ "蓄劲", "所受物伤 80% 存为烈劲，普攻消耗烈劲附加物理伤害" },
        .base = .{ .hp = 670, .mp = 0, .hp_regen = 2.0, .mp_regen = 0, .ad = 64, .armor = 35, .mr = 32, .attack_speed = 0.625, .ms = 340, .range = 150 },
        .per = .{ .hp = 115, .mp = 0, .hp_regen = 0.18, .mp_regen = 0, .ad = 4.1, .armor = 4.4, .mr = 2.0, .as_pct = 0.025 },
        .projectile_speed = 0,
        .color = undefined,
        .abilities = .{
            .{ .style = .brawl_q, .windup = 0, .recover = 0, .name = "连拳", .desc = "朝敌方英雄移动加速，重置并强化下两击附目标最大生命伤", .kind = .special, .cd = 9, .cd_per = 1, .mana = 0, .range = 350 },
            .{ .style = .brawl_w, .windup = 0.25, .recover = 0.12, .name = "轰劲", .desc = "消耗全部烈劲化盾并轰拳：中轴线真伤，两侧物理伤害", .kind = .special, .cd = 18, .cd_per = 1.5, .mana = 0, .dmg = 60, .dmg_per = 20, .range = 600, .radius = 130 },
            .{ .style = .brawl_e, .windup = 0.22, .recover = 0.12, .name = "夹撞", .desc = "拉拽双侧敌人向自身造成物伤；双侧命中则撞晕，单侧仅减速", .kind = .special, .cd = 16, .cd_per = 1.5, .mana = 0, .dmg = 60, .dmg_per = 20, .ad = 0.80, .range = 490, .radius = 140 },
            .{ .style = .brawl_r, .windup = 0.15, .recover = 0.15, .name = "抱砸", .desc = "抱起敌方英雄跃砸指定方向，落地范围高额物理伤并减速", .kind = .special, .cd = 120, .cd_per = 20, .mana = 0, .dmg = 200, .dmg_per = 100, .ad = 1.50, .range = 400, .radius = 320 },
        },
        .skill_order = .{ 1, 0, 2 },
        .build = &.{ .dorans_blade, .boots, .stridebreaker, .steelcaps, .overlords_bloodmail, .steraks_gage, .black_cleaver, .heartsteel },
    },
};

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

pub const pyre = struct {
    pub const passive_cd_max: f32 = 22.0;
    pub const passive_cd_min: f32 = 8.59;
    pub const passive_range: f32 = 50.0;
    pub const passive_hp_min: f32 = 0.04;
    pub const passive_hp_max: f32 = 0.1071;
    pub const passive_wild_cap_min: f32 = 100.0;
    pub const passive_wild_cap_max: f32 = 345.88;
    pub const passive_reduce: f32 = 2.0;
    pub const passive_sweet_reduce: f32 = 4.0;
    pub const q_window: f32 = 4.0;
    pub const q_recast_lock: f32 = 0.45;
    pub const q_len: f32 = 625.0;
    pub const q_width: f32 = 180.0;
    pub const q_sweet_bonus: f32 = 0.70;
    pub const q_knockup: f32 = 0.25;
    pub const q_wild_bonus: f32 = 25.0;
    pub const w_tether_t: f32 = 1.0;
    pub const w_tether_r: f32 = 260.0;
    pub const e_speed: f32 = 1600.0;
    pub const e_ult_speed: f32 = 2680.0;
    pub const e_vamp_base: f32 = 0.16;
    pub const e_vamp_per_100hp: f32 = 0.01;
    pub const r_dur: f32 = 10.0;
    pub const r_extend: f32 = 5.0;
    pub const r_fear_dur: f32 = 3.0;
    pub const r_ad = [3]f32{ 0.20, 0.30, 0.40 };
    pub const r_ms = [3]f32{ 0.60, 0.80, 1.00 };
    pub const r_heal = [3]f32{ 0.50, 0.75, 1.00 };
};

pub const shard = struct {
    pub const stack_cap: u8 = 3;
    pub const stack_dur: f32 = 6.0;
    pub const passive_ad_min: f32 = 0.30;
    pub const passive_ad_max: f32 = 0.4676;
    pub const passive_wild_bonus: f32 = 50.0;
    pub const q_window: f32 = 4.0;
    pub const q_recast_lock: f32 = 0.3125;
    pub const q_knockback: f32 = 75.0;
    pub const r_dur: f32 = 15.0;
    pub const r_ad_pct: f32 = 0.25;
    pub const r_range_bonus: f32 = 75.0;
    pub const r_angle: f32 = 0.32;
};

pub const glint = struct {
    pub const vital_refresh: f32 = 4.0;
    pub const vital_dmg: f32 = 0.03;
    pub const vital_ms: f32 = 0.08;
    pub const vital_r_ms: f32 = 0.30;
    pub const vital_ms_dur: f32 = 1.5;
    pub const q_refund: f32 = 0.40;
    pub const parry_dur: f32 = 0.75;
    pub const parry_slow: f32 = 0.50;
    pub const parry_cc_dur: f32 = 2.0;
    pub const e_as = [5]f32{ 0.50, 0.60, 0.70, 0.80, 0.90 };
    pub const e_slow: f32 = 0.40;
    pub const e_slow_dur: f32 = 1.0;
    pub const r_dur: f32 = 8.0;
    pub const r_zone_win: f32 = 4.0;
    pub const r_zone_dur: f32 = 4.0;
    pub const r_vital_pct = [3]f32{ 0.03, 0.035, 0.04 };
    pub const r_heal = [3]f32{ 50.0, 75.0, 100.0 };
};

pub const plume = struct {
    pub const stack_cap: u8 = 4;
    pub const stack_dur: f32 = 6.0;
    pub const mark_dur: f32 = 4.0;
    pub const w_max_hold: f32 = 2.0;
    pub const w_min_hold: f32 = 0.15;
    pub const w_reduce = [5]f32{ 0.30, 0.35, 0.40, 0.45, 0.50 };
    pub const e_win: f32 = 4.0;
    pub const e_stun = [5]f32{ 0.75, 1.0, 1.25, 1.5, 1.75 };
    pub const cage_r: f32 = 320.0;
    pub const cage_dur = [3]f32{ 2.5, 3.0, 3.5 };
    pub const cage_dmg = [3]f32{ 50.0, 90.0, 130.0 };
    pub const cage_slow = [3]f32{ 0.30, 0.40, 0.50 };
    pub const cage_slow_dur = [3]f32{ 1.5, 2.0, 2.5 };
};

pub const cord = struct {
    pub const shield_cd: f32 = 14.0;
    pub const shield_pct: f32 = 0.06;
    pub const shield_dur: f32 = 2.0;
    pub const q_win: f32 = 2.25;
    pub const q_true_delay: f32 = 0.75;
    pub const q_true_frac: f32 = 0.60;
    pub const q_ms: f32 = 0.40;
    pub const q_ms_dur: f32 = 1.0;
    pub const q2_base = [5]f32{ 70.0, 115.0, 160.0, 205.0, 250.0 };
    pub const w_inner_r: f32 = 260.0;
    pub const w_outer_pct = [5]f32{ 0.06, 0.07, 0.08, 0.09, 0.10 };
    pub const w_slow: f32 = 0.90;
    pub const w_slow_dur: f32 = 2.0;
    pub const w_heal_ratio: f32 = 0.75;
    pub const e_wall_hold: f32 = 1.0;
    pub const e_hero_range: f32 = 1600.0;
    pub const e_as = [5]f32{ 0.50, 0.55, 0.60, 0.65, 0.70 };
    pub const e_as_dur: f32 = 5.0;
    pub const r_leap_dur: f32 = 0.30;
    pub const r_arena_dur: f32 = 4.0;
    pub const r_arena_r: f32 = 450.0;
    pub const r_onhit = [3]f32{ 0.05, 0.10, 0.15 };
};

pub const grit = struct {
    pub const bleed_cap: u8 = 5;
    pub const bleed_dur: f32 = 5.0;
    pub const bleed_dps: f32 = 2.4;
    pub const wrath_dur: f32 = 5.0;
    pub const wrath_ad_pct: f32 = 0.50;
    pub const q_inner_r: f32 = 200.0;
    pub const q_heal_pct: f32 = 0.17;
    pub const w_ad_bonus = [5]f32{ 0.60, 0.70, 0.80, 0.90, 1.00 };
    pub const e_pen = [5]f32{ 0.20, 0.25, 0.30, 0.35, 0.40 };
    pub const r_per_stack: f32 = 0.30;
    pub const r_recast_win: f32 = 6.0;
};

pub const soot = struct {
    pub const stack_cap: u8 = 3;
    pub const stack_dur: f32 = 4.0;
    pub const aura_r: f32 = 375.0;
    pub const aura_ms: f32 = 0.03;
    pub const pool_pct: f32 = 0.075;
    pub const pool_min_pct: f32 = 0.05;
    pub const pool_max_pct: f32 = 0.30;
    pub const w_shield_dur: f32 = 5.0;
    pub const w_heal = [5]f32{ 0.325, 0.35, 0.375, 0.40, 0.425 };
    pub const e_pen = [5]f32{ 0.025, 0.05, 0.075, 0.10, 0.125 };
    pub const e_pull: f32 = 250.0;
    pub const r_dur: f32 = 7.0;
    pub const r_r: f32 = 1200.0;
    pub const r_steal: f32 = 0.10;
};

pub const storm = struct {
    pub const passive_icd: f32 = 0.5;
    pub const passive_atk_pct: f32 = 0.012;
    pub const passive_hit_pct: f32 = 0.008;
    pub const q_dur: f32 = 4.0;
    pub const q_ms = [5]f32{ 0.30, 0.35, 0.40, 0.45, 0.50 };
    pub const q_stun = [5]f32{ 0.50, 0.75, 1.00, 1.25, 1.50 };
    pub const w_mark_dur: f32 = 8.0;
    pub const e_delay: f32 = 1.2;
    pub const e_slow = [5]f32{ 0.25, 0.30, 0.35, 0.40, 0.45 };
    pub const e_shield = [5]f32{ 80.0, 120.0, 160.0, 200.0, 240.0 };
    pub const r_dur: f32 = 12.0;
    pub const r_hp = [3]f32{ 200.0, 400.0, 600.0 };
    pub const r_slow = [3]f32{ 0.30, 0.40, 0.50 };
    pub const r_disable = [3]f32{ 4.0, 6.0, 8.0 };
    pub const r_tower_r: f32 = 600.0;
};

pub const brawl = struct {
    pub const grit_store: f32 = 0.80;
    pub const grit_cap_pct: f32 = 0.50;
    pub const grit_spend: f32 = 0.10;
    pub const q_win: f32 = 4.0;
    pub const q_ms_dur: f32 = 1.5;
    pub const q_ms = [5]f32{ 0.30, 0.35, 0.40, 0.45, 0.50 };
    pub const q_pct = [5]f32{ 0.03, 0.035, 0.04, 0.045, 0.05 };
    pub const w_shield_ratio: f32 = 0.50;
    pub const w_shield_dur: f32 = 0.75;
    pub const w_center_w: f32 = 55.0;
    pub const e_stun_base: f32 = 0.50;
    pub const e_stun_per: f32 = 0.0625;
    pub const e_slow: f32 = 0.50;
    pub const e_slow_dur: f32 = 0.50;
    pub const r_flight: f32 = 0.55;
    pub const r_slow = [3]f32{ 0.40, 0.50, 0.60 };
    pub const r_slow_dur: f32 = 1.5;
};
