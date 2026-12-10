//! Hwei (The Visionary): Subject Spellbook (Q/W/E -> 9 spells), Wash Brush (R cancel),
//! Signature of the Visionary passive, and Spiralling Despair.
const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const style = @import("../../style.zig");

const std = c.std;
const dt = c.dt;

const passive_mark_dur: f32 = 4.0;
const passive_delay: f32 = 0.85;
const passive_radius: f32 = 220.0;
const subject_window: f32 = 6.0;

const field_tag_ww: u8 = 91;
const field_tag_wq: u8 = 92;
const field_tag_r_proj: u8 = 93;
const field_tag_r_zone: u8 = 94;

const q_mana = [5]f32{ 80, 90, 100, 110, 120 };
const w_mana = [5]f32{ 90, 95, 100, 105, 110 };
const e_mana = [5]f32{ 50, 55, 60, 65, 70 };

const qq_ab: data.Ability = .{
    .name = "题材：灾厄",
    .desc = "发射火球爆炸，造成魔法伤害与目标最大生命百分比伤害。",
    .kind = .bolt,
    .style = .bolt_magic,
    .cd = 10,
    .cd_per = 1,
    .mana = 80,
    .dmg = 50,
    .dmg_per = 30,
    .ap = 0.70,
    .dtype = .magic,
    .range = 850,
    .radius = 65,
    .speed = 1600,
    .explode = 175,
    .windup = 0.2,
    .recover = 0.1,
};

const qw_ab: data.Ability = .{
    .name = "题材：灾厄",
    .desc = "1 秒后落雷，对已损生命目标造成额外魔法伤害。",
    .kind = .zone,
    .style = .zone_magic,
    .cd = 10,
    .cd_per = 1,
    .mana = 80,
    .dmg = 60,
    .dmg_per = 25,
    .ap = 0.25,
    .dtype = .magic,
    .range = 1800,
    .radius = 165,
    .delay = 1.0,
    .windup = 0.2,
    .recover = 0.1,
};

const qe_ab: data.Ability = .{
    .name = "题材：灾厄",
    .desc = "0.6 秒后沿路径喷发 7 次熔岩，造成持续魔法伤害与减速。",
    .kind = .zone,
    .style = .zone_magic,
    .cd = 10,
    .cd_per = 1,
    .mana = 80,
    .dmg = 20,
    .dmg_per = 15,
    .ap = 0.30,
    .dtype = .magic,
    .range = 1075,
    .radius = 135,
    .cc = .slow,
    .cc_amt = 0.30,
    .cc_dur = 0.5,
    .windup = 0.25,
    .recover = 0.1,
};

const wq_ab: data.Ability = .{
    .name = "瞬流",
    .desc = "制造水路，为友军提供移速加成与幽灵穿兵效果。",
    .kind = .zone,
    .style = .buff_haste,
    .cd = 18,
    .cd_per = 0.5,
    .mana = 90,
    .range = 900,
    .radius = 160,
    .windup = 0.15,
    .recover = 0.08,
};

const ww_ab: data.Ability = .{
    .name = "反映之池",
    .desc = "召唤护盾水域，3 秒内持续为范围内友军刷新护盾。",
    .kind = .zone,
    .style = .buff_shield,
    .cd = 18,
    .cd_per = 0.5,
    .mana = 90,
    .range = 1200,
    .radius = 260,
    .shield = 50,
    .shield_per = 20,
    .ap = 0.30,
    .windup = 0.15,
    .recover = 0.08,
};

const we_ab: data.Ability = .{
    .name = "闪耀之光",
    .desc = "强化接下来 3 次普攻或技能，造成额外魔法伤害并回复法力。",
    .kind = .self_buff,
    .style = .buff_haste,
    .cd = 18,
    .cd_per = 0.5,
    .mana = 90,
    .dmg = 20,
    .dmg_per = 10,
    .ap = 0.15,
    .dtype = .magic,
    .windup = 0.1,
    .recover = 0.05,
};

const eq_abs = [5]data.Ability{
    makeEq(0, 1.000),
    makeEq(1, 1.125),
    makeEq(2, 1.250),
    makeEq(3, 1.375),
    makeEq(4, 1.500),
};

const ew_abs = [5]data.Ability{
    makeEw(0, 1.2),
    makeEw(1, 1.4),
    makeEw(2, 1.6),
    makeEw(3, 1.8),
    makeEw(4, 2.0),
};

const ee_abs = [5]data.Ability{
    makeEe(0, 0.400),
    makeEe(1, 0.475),
    makeEe(2, 0.550),
    makeEe(3, 0.625),
    makeEe(4, 0.700),
};

const r_proj_ab: data.Ability = .{
    .name = "洗笔 / 螺旋绝望",
    .desc = "发射绝望球，命中后扩张减速并引爆。",
    .kind = .bolt,
    .style = .ult_control,
    .cd = 120,
    .cd_per = 20,
    .mana = 100,
    .dmg = 10,
    .dtype = .magic,
    .range = 1340,
    .radius = 85,
    .speed = 1350,
    .windup = 0.25,
    .recover = 0.15,
};

fn makeEq(r: usize, fear_dur: f32) data.Ability {
    _ = r;
    return .{
        .name = "狰狞面孔",
        .desc = "发射恐惧面具，造成魔法伤害并恐惧命中目标。",
        .kind = .bolt,
        .style = .bolt_magic,
        .cd = 13,
        .cd_per = 0.5,
        .mana = 50,
        .dmg = 70,
        .dmg_per = 40,
        .ap = 0.65,
        .dtype = .magic,
        .range = 1050,
        .radius = 70,
        .speed = 1500,
        .cc = .fear,
        .cc_dur = fear_dur,
        .windup = 0.2,
        .recover = 0.1,
    };
}

fn makeEw(r: usize, root_dur: f32) data.Ability {
    _ = r;
    return .{
        .name = "深渊凝视",
        .desc = "放置暗影眼球陷阱，触发造成魔法伤害并禁锢目标。",
        .kind = .zone,
        .style = .zone_magic,
        .cd = 13,
        .cd_per = 0.5,
        .mana = 50,
        .dmg = 70,
        .dmg_per = 40,
        .ap = 0.65,
        .dtype = .magic,
        .range = 950,
        .radius = 160,
        .cc = .root,
        .cc_dur = root_dur,
        .windup = 0.2,
        .recover = 0.1,
    };
}

fn makeEe(r: usize, slow_amt: f32) data.Ability {
    _ = r;
    return .{
        .name = "题材：折磨",
        .desc = "召唤巨颚向中心聚拢敌人，造成魔法伤害与减速。",
        .kind = .zone,
        .style = .zone_magic,
        .cd = 13,
        .cd_per = 0.5,
        .mana = 50,
        .dmg = 70,
        .dmg_per = 40,
        .ap = 0.65,
        .dtype = .magic,
        .range = 850,
        .radius = 220,
        .delay = 0.25,
        .cc = .slow,
        .cc_amt = slow_amt,
        .cc_dur = 1.25,
        .push = -120,
        .windup = 0.2,
        .recover = 0.1,
    };
}

pub const def: data.HeroDef = .{
    .name = "彗",
    .title = "画魂异才",
    .role = "法师 / 辅助",
    .lore = "以灾厄、静谧与折磨三境入画的孤寂画师，每两笔同落敌身便会绽放灵思印记。",
    .passive = .{ "灵思印记", "伤害技能标记敌方英雄 4 秒；另一独立技能命中时消耗印记，0.85 秒后在目标脚下引爆范围魔法伤害。" },
    .base = .{
        .hp = 580,
        .mp = 480,
        .hp_regen = 1.1,
        .mp_regen = 1.5,
        .ad = 54,
        .ap = 0,
        .armor = 21,
        .mr = 30,
        .attack_speed = 0.658,
        .ms = 330,
        .range = 550,
    },
    .per = .{
        .hp = 104,
        .mp = 50,
        .hp_regen = 0.11,
        .mp_regen = 0.15,
        .ad = 3.3,
        .armor = 4.7,
        .mr = 1.3,
        .as_pct = 0.025,
    },
    .projectile_speed = 1500,
    .visual_base = .aatrox,
    .abilities = .{
        .{
            .name = "题材：灾厄",
            .desc = "切入灾厄画境，再按 Q/W/E 施放毁灭之火、断魂闪电或熔岩裂缝。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 10,
            .cd_per = 1,
            .mana = 80,
            .dmg = 50,
            .dmg_per = 30,
            .ap = 0.70,
            .dtype = .magic,
            .range = 1075,
            .radius = 165,
            .windup = 0.2,
            .recover = 0.1,
        },
        .{
            .name = "题材：静谧",
            .desc = "切入静谧画境，再按 Q/W/E 施放瞬流、反映之池或闪耀之光。",
            .kind = .special,
            .style = .buff_shield,
            .cd = 18,
            .cd_per = 0.5,
            .mana = 90,
            .range = 1200,
            .radius = 260,
            .shield = 50,
            .shield_per = 20,
            .ap = 0.30,
            .windup = 0.15,
            .recover = 0.08,
        },
        .{
            .name = "题材：折磨",
            .desc = "切入折磨画境，再按 Q/W/E 施放狰狞面孔、深渊凝视或粉碎深渊。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 13,
            .cd_per = 0.5,
            .mana = 50,
            .dmg = 70,
            .dmg_per = 40,
            .ap = 0.65,
            .dtype = .magic,
            .range = 1100,
            .radius = 220,
            .windup = 0.2,
            .recover = 0.1,
        },
        .{
            .name = "洗笔 / 螺旋绝望",
            .desc = "在画境中施放洗笔退回常态；常态下发射绝望之球，3 秒内叠层减速并在结束时大范围引爆。",
            .kind = .special,
            .style = .ult_control,
            .cd = 120,
            .cd_per = 20,
            .mana = 100,
            .dmg = 200,
            .dmg_per = 125,
            .ap = 0.80,
            .dtype = .magic,
            .range = 1340,
            .radius = 350,
            .windup = 0.25,
            .recover = 0.15,
        },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .zhonyas, .rabadons, .void_staff },
};

fn subjectMana(subj: u8, rank: u8) f32 {
    const idx = c.rankIdx(rank, 5);
    return switch (subj) {
        0 => q_mana[idx],
        1 => w_mana[idx],
        2 => e_mana[idx],
        else => 0,
    };
}

fn nextCastToken(d: *c.kits.DynState) u8 {
    d.u[2] +%= 1;
    if (d.u[2] == 0) d.u[2] = 1;
    return d.u[2];
}

fn clampCursor(origin: Vec2, cursor: Vec2, max_range: f32) Vec2 {
    const delta = cursor.sub(origin);
    const len = delta.len();
    if (len <= max_range or len < 1e-5) return cursor;
    return origin.add(delta.mul(max_range / len));
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    const d = c.dynConst(h);
    if (d.u[0] != 0) {
        if (slot == 3) return 0;
        const subj = d.u[0] - 1;
        return subjectMana(subj, h.rank[subj]);
    }
    return if (slot < 3) subjectMana(slot, h.rank[slot]) else def.abilities[3].mana;
}

pub fn ghost(h: *const comp.Hero) bool {
    return c.dynConst(h).f[8] > 0;
}

pub fn empoweredAttack(h: *const comp.Hero) bool {
    return c.dynConst(h).u[6] > 0;
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = g;
    _ = e;
    _ = cursor;
    if (slot >= 4) return false;
    const d = c.dynConst(h);
    if (d.u[0] != 0) {
        if (slot == 3) return true;
        const subj = d.u[0] - 1;
        return subj < 3 and h.rank[subj] > 0 and h.cd[subj] <= 0;
    }
    return h.rank[slot] > 0 and h.cd[slot] <= 0;
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    if (slot >= 4) return false;
    const d = c.dyn(h);

    // Inside an active subject: R washes brush back to neutral; Q/W/E casts the sub-spell.
    if (d.u[0] != 0) {
        if (slot == 3) {
            d.u[0] = 0;
            d.f[0] = 0;
            return true;
        }
        const subj = d.u[0] - 1;
        if (subj >= 3 or h.rank[subj] == 0 or h.cd[subj] > 0) return false;
        const cost = subjectMana(subj, h.rank[subj]);
        if (h.mp < cost) return false;
        const m = g.w.get(e, .mover) orelse return false;
        if (h.cast_lock > 0 or m.dash_t > 0) {
            h.queued = .{ .slot = slot, .at = cursor, .until = g.time + 0.35 };
            return true;
        }

        const st = g.w.get(e, .stats).?.*;
        var haste_st = st;
        haste_st.haste += c.game.items.extraAbilityHaste(h, subj);
        const rank = h.rank[subj];
        const base_def = &def.abilities[subj];

        h.queued = null;
        g.w.get(e, .unit).?.reveal = 1.2;
        h.mp -= cost;
        h.cd[subj] = base_def.cooldown(rank, haste_st);
        h.cd_max[subj] = h.cd[subj];
        h.recall = 0;
        d.u[0] = 0;
        d.f[0] = 0;

        castSubjectSpell(g, e, h, subj, slot, rank, st, cursor);
        return true;
    }

    // Neutral state: Q/W/E opens that subject book without spending mana or cooldown yet.
    if (slot < 3) {
        if (h.rank[slot] == 0 or h.cd[slot] > 0) return false;
        if (h.mp < subjectMana(slot, h.rank[slot])) return false;
        d.u[0] = slot + 1;
        d.f[0] = subject_window;
        const pos = g.w.get(e, .pos).?;
        pos.face = c.dirTo(pos.p, cursor).angle();
        g.emit(.{ .cast = .{ .src = e, .slot = slot, .p = pos.p, .dir = pos.face, .a = &def.abilities[slot], .variant = 1 } });
        return true;
    }

    // Neutral R: emit telegraph_rect during the 0.25s windup if ready.
    if (slot == 3 and h.rank[3] > 0 and h.cd[3] <= 0 and h.mp >= def.abilities[3].mana and h.cast_lock <= 0) {
        if (g.w.get(e, .mover)) |m| if (m.dash_t <= 0) {
            const pos = c.posOf(g, e);
            const ang = c.dirTo(pos, cursor).angle();
            g.fx(pos, .{
                .kind = .telegraph_rect,
                .dur = def.abilities[3].windup,
                .radius = r_proj_ab.range,
                .width = r_proj_ab.radius,
                .dir = ang,
                .team = c.teamOf(g, e),
                .color = style.vfx_pal.ember,
            });
        };
    }
    return false;
}

fn castSubjectSpell(
    g: *Game,
    e: Entity,
    h: *comp.Hero,
    subj: u8,
    sub: u8,
    rank: u8,
    st: data.Stats,
    cursor: Vec2,
) void {
    const d = c.dyn(h);
    const u = g.w.get(e, .unit).?;
    const pos = g.w.get(e, .pos).?;
    const r_idx = c.rankIdx(rank, 5);
    const dir = c.dirTo(pos.p, cursor);
    const face = dir.angle();

    if (!(subj == 1 and (sub == 1 or sub == 2))) pos.face = face;
    g.w.get(e, .attack).?.windup = 0;
    _ = nextCastToken(d);

    switch (subj) {
        0 => switch (sub) {
            0 => { // QQ - Devastating Fire
                h.cast_lock = qq_ab.windup + qq_ab.recover;
                g.fx(pos.p, .{ .kind = .telegraph_rect, .dur = qq_ab.windup, .radius = qq_ab.range, .width = qq_ab.radius, .dir = face, .team = u.team, .color = style.vfx_pal.flame });
                g.emit(.{ .cast = .{ .src = e, .slot = 0, .p = pos.p, .dir = face, .a = &qq_ab, .variant = 2 } });
                g.emit(.{ .release = .{ .src = e, .slot = 0, .p = pos.p, .dir = face, .a = &qq_ab, .variant = 2 } });
                const dmg = qq_ab.damage(rank, st);
                d.ent[3] = c.fireBolt(g, e, cursor, &qq_ab, dmg, qq_ab.speed, qq_ab.range, qq_ab.radius, false);
                if (g.w.get(d.ent[3], .proj)) |pr| {
                    pr.color = style.vfx_pal.flame;
                    pr.vfx_slot = 0;
                    pr.vfx_variant = 0;
                }
            },
            1 => { // QW - Severing Bolt
                h.cast_lock = qw_ab.windup + qw_ab.recover;
                const tgt = clampCursor(pos.p, cursor, qw_ab.range);
                d.pt[3] = tgt;
                d.f[6] = qw_ab.delay;
                d.f[7] = qw_ab.damage(rank, st);
                g.emit(.{ .cast = .{ .src = e, .slot = 0, .p = pos.p, .dir = face, .a = &qw_ab, .variant = 3 } });
                g.emit(.{ .release = .{ .src = e, .slot = 0, .p = tgt, .dir = face, .a = &qw_ab, .variant = 3 } });
                g.fx(tgt, .{ .kind = .telegraph_ring, .dur = qw_ab.delay, .radius = qw_ab.radius, .team = u.team, .color = style.vfx_pal.flame });
            },
            else => { // QE - Molten Fissure
                h.cast_lock = qe_ab.windup + qe_ab.recover;
                const start = pos.p.add(dir.mul(u.radius + 40));
                const end = start.add(dir.mul(qe_ab.range));
                d.pt[1] = start;
                d.pt[2] = end;
                d.f[9] = 0.6;
                d.u[1] = 7;
                d.f[10] = qe_ab.damage(rank, st);
                d.f[11] = @floatFromInt(rank);
                g.emit(.{ .cast = .{ .src = e, .slot = 0, .p = pos.p, .dir = face, .a = &qe_ab, .variant = 4 } });
                g.emit(.{ .release = .{ .src = e, .slot = 0, .p = start, .dir = face, .a = &qe_ab, .variant = 4 } });
                g.fx(start, .{ .kind = .telegraph_rect, .dur = 0.6, .radius = qe_ab.range, .width = qe_ab.radius, .dir = face, .to = end, .team = u.team, .color = style.vfx_pal.flame });
            },
        },
        1 => switch (sub) {
            0 => { // WQ - Fleeting Current
                h.cast_lock = wq_ab.windup + wq_ab.recover;
                const start = pos.p;
                const end = start.add(dir.mul(wq_ab.range));
                const dur: f32 = 4.0 + 0.5 * @as(f32, @floatFromInt(r_idx));
                const ms_pct: f32 = 0.30 + 0.025 * @as(f32, @floatFromInt(r_idx));
                g.emit(.{ .cast = .{ .src = e, .slot = 1, .p = pos.p, .dir = face, .a = &wq_ab, .variant = 2 } });
                g.emit(.{ .release = .{ .src = e, .slot = 1, .p = pos.p, .dir = face, .a = &wq_ab, .variant = 2 } });
                if (g.fields.spawnGroundZone(e, u.team, start, wq_ab.radius, dur, 0, 0, .magic)) |idx| {
                    g.fields.list[idx].shape = .segment;
                    g.fields.list[idx].half_width = wq_ab.radius;
                    g.fields.list[idx].p2 = end;
                    g.fields.list[idx].cc_amt = ms_pct;
                    g.fields.list[idx].tag = field_tag_wq;
                    g.fields.list[idx].slot = 1;
                }
                applyWqToAllies(g, e, u.team, start, end, wq_ab.radius, ms_pct);
                d.f[8] = 0.6;
            },
            1 => { // WW - Pool of Reflection
                h.cast_lock = ww_ab.windup + ww_ab.recover;
                const tgt = clampCursor(pos.p, cursor, ww_ab.range);
                const shield_amt = ww_ab.shield + ww_ab.shield_per * @as(f32, @floatFromInt(r_idx)) + ww_ab.ap * st.ap;
                g.emit(.{ .cast = .{ .src = e, .slot = 1, .p = pos.p, .dir = face, .a = &ww_ab, .variant = 3 } });
                g.emit(.{ .release = .{ .src = e, .slot = 1, .p = tgt, .dir = face, .a = &ww_ab, .variant = 3 } });
                g.emit(.{ .area = .{ .p = tgt, .dir = 0, .radius = ww_ab.radius, .a = &def.abilities[1], .src = e, .variant = 3 } });
                if (g.fields.spawnGroundZone(e, u.team, tgt, ww_ab.radius, 3.0, 0.5, 0, .magic)) |idx| {
                    g.fields.list[idx].heal = shield_amt;
                    g.fields.list[idx].tag = field_tag_ww;
                    g.fields.list[idx].slot = 1;
                }
                shieldAlliesInPool(g, u.team, tgt, ww_ab.radius, shield_amt);
            },
            else => { // WE - Stirring Lights
                h.cast_lock = we_ab.windup + we_ab.recover;
                d.u[6] = 3;
                if (g.w.get(e, .buffs)) |b| b.add(.{ .kind = .empower, .value = @floatFromInt(rank), .time = 9.0, .src = e });
                g.emit(.{ .cast = .{ .src = e, .slot = 1, .p = pos.p, .dir = face, .a = &we_ab, .variant = 4 } });
                g.emit(.{ .release = .{ .src = e, .slot = 1, .p = pos.p, .dir = face, .a = &we_ab, .variant = 4 } });
            },
        },
        else => switch (sub) {
            0 => { // EQ - Grim Visage
                const a = &eq_abs[r_idx];
                h.cast_lock = a.windup + a.recover;
                g.fx(pos.p, .{ .kind = .telegraph_rect, .dur = a.windup, .radius = a.range, .width = a.radius, .dir = face, .team = u.team, .color = style.vfx_pal.magenta });
                g.emit(.{ .cast = .{ .src = e, .slot = 2, .p = pos.p, .dir = face, .a = a, .variant = 2 } });
                g.emit(.{ .release = .{ .src = e, .slot = 2, .p = pos.p, .dir = face, .a = a, .variant = 2 } });
                const proj = c.fireBolt(g, e, cursor, a, a.damage(rank, st), a.speed, a.range, a.radius, false);
                if (g.w.get(proj, .proj)) |pr| {
                    pr.color = style.vfx_pal.magenta;
                    pr.vfx_slot = 2;
                    pr.vfx_variant = 0;
                }
            },
            1 => { // EW - Gaze of the Abyss
                const a = &ew_abs[r_idx];
                h.cast_lock = a.windup + a.recover;
                const tgt = clampCursor(pos.p, cursor, a.range);
                g.emit(.{ .cast = .{ .src = e, .slot = 2, .p = pos.p, .dir = face, .a = a, .variant = 3 } });
                g.emit(.{ .release = .{ .src = e, .slot = 2, .p = tgt, .dir = face, .a = a, .variant = 3 } });
                g.fx(tgt, .{ .kind = .telegraph_ring, .dur = 0.7, .radius = a.radius, .team = u.team, .color = style.vfx_pal.violet });
                if (g.fields.spawnTrap(e, u.team, tgt, a.radius, 0.7, 2.5, a.damage(rank, st), .magic, .root, a.cc_dur, 0, 0)) |idx| {
                    g.fields.list[idx].slot = 2;
                }
            },
            else => { // EE - Crushing Maw
                const a = &ee_abs[r_idx];
                h.cast_lock = a.windup + a.recover;
                const tgt = clampCursor(pos.p, cursor, a.range);
                g.emit(.{ .cast = .{ .src = e, .slot = 2, .p = pos.p, .dir = face, .a = a, .variant = 4 } });
                g.emit(.{ .release = .{ .src = e, .slot = 2, .p = tgt, .dir = face, .a = a, .variant = 4 } });
                g.fx(tgt, .{ .kind = .telegraph_ring, .dur = a.delay, .radius = a.radius, .team = u.team, .color = style.vfx_pal.magenta });
                _ = g.w.spawnWith(.{
                    .pos = comp.Position{ .p = tgt, .prev = tgt },
                    .zone = comp.Zone{
                        .src = e,
                        .team = u.team,
                        .ability = a,
                        .dmg = a.damage(rank, st),
                        .delay = a.delay,
                        .total_delay = a.delay,
                        .ticks = 1,
                        .push = a.push,
                    },
                });
            },
        },
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    // Only R (Spiralling Despair) reaches special when neutral.
    if (ctx.slot != 3) return;
    const d = c.dyn(ctx.h);
    const u = ctx.g.w.get(ctx.e, .unit).?;
    const pos = c.posOf(ctx.g, ctx.e);
    const dir = c.dirTo(pos, ctx.cursor);

    _ = nextCastToken(d);
    const proj = c.projectile.spawnLinear(ctx.g, .{
        .src = ctx.e,
        .team = u.team,
        .start = pos.add(dir.mul(u.radius)),
        .dir = dir,
        .speed = r_proj_ab.speed,
        .range = r_proj_ab.range,
        .width = r_proj_ab.radius,
        .dmg = r_proj_ab.dmg,
        .dtype = .magic,
        .ability = &r_proj_ab,
        .color = style.vfx_pal.ember,
        .size = 55,
    });
    if (ctx.g.w.get(proj, .proj)) |pr| {
        pr.vfx_slot = 3;
        pr.vfx_variant = 0;
    }

    const r_idx = c.rankIdx(ctx.spell.rank, 3);
    const per_stack = 2.5 * @as(f32, @floatFromInt(r_idx + 1)) + 0.0125 * ctx.stats.ap;
    const burst = 200.0 + 125.0 * @as(f32, @floatFromInt(r_idx)) + 0.80 * ctx.stats.ap;
    if (ctx.g.fields.spawnGroundZone(ctx.e, u.team, pos, 190, 2.0, 0, 0, .magic)) |idx| {
        ctx.g.fields.list[idx].target = proj;
        ctx.g.fields.list[idx].heal = per_stack;
        ctx.g.fields.list[idx].cc_amt = burst;
        ctx.g.fields.list[idx].tag = field_tag_r_proj;
        ctx.g.fields.list[idx].slot = 3;
        ctx.g.fields.list[idx].no_vfx = true;
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const u = g.w.get(e, .unit).?;
    const st = g.w.get(e, .stats).?.*;

    // Subject recast window expiry.
    if (d.u[0] != 0) {
        d.f[0] -= dt;
        if (d.f[0] <= 0) {
            d.u[0] = 0;
            d.f[0] = 0;
        }
    }

    // Clear QQ projectile tracking once resolved.
    if (!d.ent[3].isNone() and g.w.get(d.ent[3], .proj) == null) d.ent[3] = .none;

    // Ghost expiry from WQ.
    if (d.f[8] > 0) d.f[8] = @max(0.0, d.f[8] - dt);

    // Passive mark expiry.
    for (0..3) |i| {
        if (d.f[1 + i] <= 0) continue;
        d.f[1 + i] -= dt;
        if (d.f[1 + i] <= 0 or g.aliveUnit(d.ent[i]) == null) {
            d.ent[i] = .none;
            d.f[1 + i] = 0;
            d.u[3 + i] = 0;
        }
    }

    // Passive delayed signature detonation (0.85s).
    if (d.f[4] > 0) {
        d.f[4] -= dt;
        if (d.f[4] <= 0) {
            d.f[4] = 0;
            const dmg = d.f[5];
            d.f[5] = 0;
            const targets = c.effect.queryCircle(g, e, u.team, d.pt[0], passive_radius, .{});
            for (targets.slice()) |dst| {
                g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .proc = true }, .style = .zone_magic });
            }
            g.emit(.{ .area = .{ .p = d.pt[0], .dir = 0, .radius = passive_radius, .a = &def.abilities[3], .src = e, .variant = 3 } });
        }
    }

    // QW delayed Severing Bolt detonation (1.0s).
    if (d.f[6] > 0) {
        d.f[6] -= dt;
        if (d.f[6] <= 0) {
            d.f[6] = 0;
            const base_dmg = d.f[7];
            d.f[7] = 0;
            const targets = c.effect.queryCircle(g, e, u.team, d.pt[3], qw_ab.radius, .{});
            for (targets.slice()) |dst| {
                const hp = g.w.get(dst, .health) orelse continue;
                const missing = 1.0 - std.math.clamp(hp.hp / @max(1.0, hp.max), 0.0, 1.0);
                const mult = 1.0 + 1.25 * missing;
                g.hit(.{ .src = e, .dst = dst, .amount = base_dmg * mult, .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
            }
            g.fx(d.pt[3], .{ .kind = .sky_bolt, .dur = 0.36, .radius = qw_ab.radius, .color = style.vfx_pal.ember });
            g.emit(.{ .area = .{ .p = d.pt[3], .dir = 0, .radius = qw_ab.radius, .a = &def.abilities[0], .src = e, .variant = 3 } });
        }
    }

    // QE Molten Fissure 7 volcanic ticks after 0.6s delay.
    if (d.u[1] > 0) {
        d.f[9] -= dt;
        if (d.f[9] <= 0) {
            const first_tick = (d.u[1] == 7);
            d.u[1] -= 1;
            d.f[9] = 0.30;
            const seg = d.pt[2].sub(d.pt[1]);
            const angle = seg.angle();
            const len = seg.len();
            const tick_dmg = d.f[10];
            const hits = c.effect.queryRect(g, e, u.team, d.pt[1], angle, len, qe_ab.radius, .{});
            for (hits.slice()) |dst| {
                g.hit(.{
                    .src = e,
                    .dst = dst,
                    .amount = tick_dmg,
                    .dtype = .magic,
                    .flags = if (first_tick) .{ .ability = true } else .{ .proc = true },
                    .style = .zone_magic,
                });
                _ = c.effect.applyCc(g, e, dst, .slow, qe_ab.cc_dur, qe_ab.cc_amt);
            }
            g.emit(.{ .area = .{ .p = d.pt[1], .dir = angle, .radius = qe_ab.radius, .a = &def.abilities[0], .src = e, .variant = 4, .left = d.u[1] } });
        }
    }

    // WE timeout synced from .empower buff.
    if (d.u[6] > 0) {
        if (g.w.get(e, .buffs)) |b| {
            if (!b.has(.empower)) d.u[6] = 0;
        } else {
            d.u[6] = 0;
        }
    }

    // Active spatial fields owned by Hwei (WW, WQ, R).
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or !f.owner.eql(e) or f.left <= 0) continue;
        switch (f.tag) {
            field_tag_ww => {
                f.tick_acc += dt;
                if (f.tick_acc >= 0.5) {
                    f.tick_acc -= 0.5;
                    shieldAlliesInPool(g, u.team, f.p, f.radius, f.heal);
                }
            },
            field_tag_wq => {
                f.tick_acc += dt;
                if (f.tick_acc >= 0.25) {
                    f.tick_acc -= 0.25;
                    applyWqToAllies(g, e, u.team, f.p, f.p2, f.radius, f.cc_amt);
                }
            },
            field_tag_r_proj => {
                if (!f.target.isNone()) {
                    if (g.w.get(f.target, .pos)) |tp| {
                        f.p = tp.p;
                    } else {
                        // Missed at max range without hitting anything.
                        f.* = .{};
                    }
                }
            },
            field_tag_r_zone => {
                if (g.aliveUnit(f.target) != null) f.p = c.posOf(g, f.target);
                const frac = std.math.clamp((f.dur - f.left) / @max(0.01, f.dur), 0.0, 1.0);
                f.radius = 190.0 + (380.0 - 190.0) * frac;
                f.tick_acc += dt;
                if (f.tick_acc >= 0.25) {
                    f.tick_acc -= 0.25;
                    f.hp_ticks = @min(12, f.hp_ticks + 1);
                    const stacks_f: f32 = @floatFromInt(f.hp_ticks);
                    const tick_dmg = f.heal * stacks_f;
                    const slow_amt = @min(0.90, 0.10 * stacks_f);
                    const hits = c.effect.queryCircle(g, e, u.team, f.p, f.radius, .{});
                    for (hits.slice()) |dst| {
                        g.hit(.{ .src = e, .dst = dst, .amount = tick_dmg, .dtype = .magic, .flags = .{ .proc = true }, .style = .ult_control });
                        _ = c.effect.applyCc(g, e, dst, .slow, 0.35, slow_amt);
                    }
                }
                if (f.left <= dt) {
                    const hits = c.effect.queryCircle(g, e, u.team, f.p, f.radius, .{});
                    for (hits.slice()) |dst| {
                        g.hit(.{ .src = e, .dst = dst, .amount = f.cc_amt, .dtype = .magic, .flags = .{ .proc = true }, .style = .ult_burst });
                    }
                    g.emit(.{ .area = .{ .p = f.p, .dir = 0, .radius = f.radius, .a = &def.abilities[3], .src = e, .variant = 2 } });
                    f.* = .{};
                }
            },
            else => {},
        }
    }
    _ = st;
}

fn shieldAlliesInPool(g: *Game, team: u8, center: Vec2, radius: f32, amt: f32) void {
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != team or u.kind.structure()) continue;
        if (r.get(.pos).p.dist(center) <= radius + u.radius) {
            c.effect.shieldUnit(g, r.e, amt, 0.75);
        }
    }
}

fn applyWqToAllies(g: *Game, self_e: Entity, team: u8, start: Vec2, end: Vec2, radius: f32, ms_pct: f32) void {
    var q = g.w.query(&.{ .unit, .pos, .buffs });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != team or u.kind.structure()) continue;
        if (Vec2.segDist(r.get(.pos).p, start, end) <= radius + u.radius) {
            r.get(.buffs).add(.{ .kind = .ms, .value = ms_pct, .time = 0.6, .src = self_e });
            if (r.e.eql(self_e)) {
                if (g.w.get(self_e, .hero)) |sh| c.dyn(sh).f[8] = 0.6;
            }
        }
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (flags.proc) return;
    const d = c.dyn(h);
    const st = g.w.get(src, .stats).?.*;

    // QQ max-HP magic bonus when the tracked QQ fireball hits.
    if (flags.ability and !d.ent[3].isNone()) {
        const near_qq = if (g.w.get(d.ent[3], .pos)) |qp| c.posOf(g, dst).dist(qp.p) <= 240 + tu.radius else false;
        if (near_qq) {
            d.ent[3] = .none;
            if (g.w.get(dst, .health)) |thp| {
                const pct = 0.03 + 0.01 * @as(f32, @floatFromInt(c.rankIdx(h.rank[0], 5)));
                g.hit(.{ .src = src, .dst = dst, .amount = thp.max * pct, .dtype = .magic, .flags = .{ .proc = true }, .style = .bolt_magic });
            }
        }
    }

    // R Spiralling Despair projectile attaches the expanding 3s zone on hit.
    if (flags.ability) {
        for (&g.fields.list) |*f| {
            if (f.kind != .ground_zone or !f.owner.eql(src) or f.tag != field_tag_r_proj) continue;
            if (!f.target.isNone()) {
                const r_pos = if (g.w.get(f.target, .pos)) |pp| pp.p else f.p;
                if (c.posOf(g, dst).dist(r_pos) <= 260 + tu.radius) {
                    f.tag = field_tag_r_zone;
                    f.no_vfx = false;
                    f.slot = 3;
                    f.target = dst;
                    f.p = c.posOf(g, dst);
                    f.radius = 190;
                    f.left = 3.0;
                    f.dur = 3.0;
                    f.charge_dur = 3.0;
                    f.tick_acc = 0.25;
                    f.hp_ticks = 0;
                    g.emit(.{ .area = .{ .p = f.p, .dir = 0, .radius = 220, .a = &def.abilities[3], .src = src, .variant = 1 } });
                    break;
                }
            }
        }
    }

    // WE Stirring Lights bonus magic damage + mana restore (up to 3 hits on basic or ability).
    if (d.u[6] > 0 and (flags.basic or flags.ability)) {
        d.u[6] -= 1;
        var w_rank: u8 = @max(1, h.rank[1]);
        if (g.w.get(src, .buffs)) |b| {
            for (b.list) |x| if (x.kind == .empower and x.value >= 1) {
                w_rank = @intFromFloat(x.value);
                break;
            };
        }
        const w_idx = c.rankIdx(w_rank, 5);
        const bonus_dmg = we_ab.dmg + we_ab.dmg_per * @as(f32, @floatFromInt(w_idx)) + we_ab.ap * st.ap;
        const mana_restore = (45.0 + 5.0 * @as(f32, @floatFromInt(w_idx))) / 3.0;
        g.hit(.{ .src = src, .dst = dst, .amount = bonus_dmg, .dtype = .magic, .flags = .{ .proc = true }, .style = .bolt_magic });
        h.mp = @min(st.mp, h.mp + mana_restore);
        if (d.u[6] == 0) {
            if (g.w.get(src, .buffs)) |b| b.remove(.empower);
        }
    }

    // Passive - Signature of the Visionary: two separate spells on an enemy hero within 4s.
    if (!flags.ability or tu.kind != .hero) return;
    const token = if (d.u[2] == 0) @as(u8, 1) else d.u[2];

    var found_idx: ?usize = null;
    var free_idx: ?usize = null;
    var oldest_idx: usize = 0;
    for (0..3) |i| {
        if (d.f[1 + i] > 0 and d.ent[i].eql(dst)) {
            found_idx = i;
            break;
        }
        if (d.f[1 + i] <= 0 and free_idx == null) free_idx = i;
        if (d.f[1 + i] < d.f[1 + oldest_idx]) oldest_idx = i;
    }

    if (found_idx) |idx| {
        if (d.u[3 + idx] == token) {
            d.f[1 + idx] = passive_mark_dur;
            return;
        }
        // Consume mark and arm delayed explosion beneath target!
        d.ent[idx] = .none;
        d.f[1 + idx] = 0;
        d.u[3 + idx] = 0;
        d.pt[0] = c.posOf(g, dst);
        d.f[4] = passive_delay;
        d.f[5] = c.effect.levelLerp(h.level, 35.0, 252.94) + 0.35 * st.ap;
        g.fx(d.pt[0], .{ .kind = .telegraph_ring, .dur = passive_delay, .radius = passive_radius, .team = c.teamOf(g, src), .color = style.vfx_pal.ember });
    } else {
        const slot_i = free_idx orelse oldest_idx;
        d.ent[slot_i] = dst;
        d.f[1 + slot_i] = passive_mark_dur;
        d.u[3 + slot_i] = token;
    }
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const st = ctx.st;
    const p = ctx.p;
    const tp = ctx.tp;
    const vel = ctx.vel;
    const dist = ctx.dist;
    const d = c.dyn(h);
    const my_hp = g.w.get(e, .health) orelse return false;

    // Already inside a subject: follow up with the best matching sub-spell!
    if (d.u[0] != 0) {
        const subj = d.u[0] - 1;
        switch (subj) {
            0 => { // Disaster
                if (dist <= 820) {
                    g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.18)) } });
                    return true;
                } else if (dist <= 1050) {
                    g.command(e, .{ .cast = .{ .slot = 2, .at = tp.add(vel.mul(0.20)) } });
                    return true;
                } else if (dist <= 1750) {
                    g.command(e, .{ .cast = .{ .slot = 1, .at = tp.add(vel.mul(0.35)) } });
                    return true;
                }
            },
            1 => { // Serenity
                if (my_hp.hp < my_hp.max * 0.65) {
                    g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
                } else if (h.mp < st.mp * 0.50 or dist <= st.range + 200) {
                    g.command(e, .{ .cast = .{ .slot = 2, .at = p } });
                } else {
                    g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
                }
                return true;
            },
            2 => { // Torment
                if (dist <= 820) {
                    g.command(e, .{ .cast = .{ .slot = 2, .at = tp.add(vel.mul(0.15)) } });
                    return true;
                } else if (dist <= 1020) {
                    g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.18)) } });
                    return true;
                } else if (dist <= 950) {
                    g.command(e, .{ .cast = .{ .slot = 1, .at = tp } });
                    return true;
                }
            },
            else => {},
        }
        g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
        return true;
    }

    // Neutral state: cast R directly or open the appropriate subject.
    switch (ctx.slot) {
        3 => if (dist <= 1250 and (ctx.ehp.hp < ctx.ehp.max * 0.85 or dist <= 750)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp.add(vel.mul(0.20)) } });
            return true;
        },
        2 => if (dist <= 1020) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            return true;
        },
        0 => if (dist <= 1500) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
            return true;
        },
        1 => if (dist <= 900 and (my_hp.hp < my_hp.max * 0.70 or h.mp < st.mp * 0.45)) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
            return true;
        },
        else => {},
    }
    return false;
}

test "hwei kit" {
    try std.testing.expectEqual(@as(usize, 4), def.abilities.len);
    try std.testing.expectEqual(@as(u8, 0), def.skill_order[0]);

    if (@hasField(data.HeroKind, "hwei")) {
        const g = try c.testDuel(@field(data.HeroKind, "hwei"));
        defer g.destroy();
        const me = g.player;
        const foe = g.heroes[1][0];
        const mh = g.w.get(me, .hero).?;
        while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
        g.teleport(foe, .{ .x = 6900, .y = 7000 });
        c.runSim(g, 0.1);

        // Open Disaster (Q) -> emits cast variant 1; Wash Brush (R) returns to neutral with no cooldown spent.
        g.events.clearRetainingCapacity();
        g.command(me, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
        try std.testing.expectEqual(@as(u8, 1), mh.kit.dyn.u[0]);
        var saw_q_stance_cast = false;
        for (g.events.items) |ev| {
            if (ev == .cast and ev.cast.slot == 0 and ev.cast.variant == 1) saw_q_stance_cast = true;
        }
        try std.testing.expect(saw_q_stance_cast);
        g.command(me, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
        try std.testing.expectEqual(@as(u8, 0), mh.kit.dyn.u[0]);
        try std.testing.expectEqual(@as(f32, 0), mh.cd[0]);
        try std.testing.expectEqual(@as(f32, 0), mh.cd[3]);

        // Cast EE (Torment -> E) emits telegraph_ring, then QQ (Disaster -> Q) emits telegraph_rect and triggers Passive Signature explosion!
        const hp0 = g.w.get(foe, .health).?.hp;
        g.command(me, .{ .cast = .{ .slot = 2, .at = c.posOf(g, foe) } });
        try std.testing.expectEqual(@as(u8, 3), mh.kit.dyn.u[0]);
        g.command(me, .{ .cast = .{ .slot = 2, .at = c.posOf(g, foe) } });
        try std.testing.expectEqual(@as(u8, 0), mh.kit.dyn.u[0]);
        var saw_ee_ring = false;
        var fq_ee = g.w.query(&.{.fx});
        while (fq_ee.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring) {
            saw_ee_ring = true;
        };
        try std.testing.expect(saw_ee_ring);
        c.runSim(g, 0.65);
        const hp_after_ee = g.w.get(foe, .health).?.hp;
        try std.testing.expect(hp_after_ee < hp0);

        g.command(me, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
        g.command(me, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
        var saw_qq_rect = false;
        var fq_qq = g.w.query(&.{.fx});
        while (fq_qq.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect) {
            saw_qq_rect = true;
        };
        try std.testing.expect(saw_qq_rect);
        c.runSim(g, 1.6);
        try std.testing.expect(g.w.get(foe, .health).?.hp < hp_after_ee);

        // Cast WW (Serenity -> W) to gain shield and spawn field slot 1.
        g.command(me, .{ .cast = .{ .slot = 1, .at = c.posOf(g, me) } });
        g.command(me, .{ .cast = .{ .slot = 1, .at = c.posOf(g, me) } });
        var saw_ww_slot = false;
        for (g.fields.list) |fl| if (fl.kind == .ground_zone and fl.tag == field_tag_ww and fl.slot == 1) {
            saw_ww_slot = true;
        };
        try std.testing.expect(saw_ww_slot);
        c.runSim(g, 0.4);
        try std.testing.expect(g.w.get(me, .health).?.shield > 0);

        // Cast R Spiralling Despair while neutral: telegraph_rect windup, vfx_slot=3 proj, expanding slot=3 zone, final shatter.
        mh.mp = g.w.get(me, .stats).?.mp;
        g.teleport(me, .{ .x = 6400, .y = 7000 });
        const fhp = g.w.get(foe, .health).?;
        fhp.hp = fhp.max;
        g.teleport(foe, .{ .x = 6700, .y = 7000 });
        const hp_before_r = fhp.hp;
        g.events.clearRetainingCapacity();
        g.command(me, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
        var saw_r_rect = false;
        var fq_r = g.w.query(&.{.fx});
        while (fq_r.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect) {
            saw_r_rect = true;
        };
        try std.testing.expect(saw_r_rect);
        c.runSim(g, 0.6);
        var r_zone_r0: f32 = 0;
        for (g.fields.list) |fl| if (fl.kind == .ground_zone and fl.tag == field_tag_r_zone and fl.slot == 3 and !fl.no_vfx) {
            r_zone_r0 = fl.radius;
        };
        try std.testing.expect(r_zone_r0 >= 190.0);
        c.runSim(g, 1.5);
        var r_zone_r1: f32 = 0;
        for (g.fields.list) |fl| if (fl.kind == .ground_zone and fl.tag == field_tag_r_zone and fl.slot == 3) {
            r_zone_r1 = fl.radius;
        };
        try std.testing.expect(r_zone_r1 > r_zone_r0);
        c.runSim(g, 1.8);
        try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before_r);
        var saw_r_impact = false;
        var saw_r_shatter = false;
        for (g.events.items) |ev| if (ev == .area and std.mem.eql(u8, ev.area.a.name, def.abilities[3].name)) {
            if (ev.area.variant == 1) saw_r_impact = true;
            if (ev.area.variant == 2) saw_r_shatter = true;
        };
        try std.testing.expect(saw_r_impact);
        try std.testing.expect(saw_r_shatter);
    }
}
