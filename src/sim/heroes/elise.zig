//! Elise, the Spider Queen — dual-form Human (ranged) / Spider (melee + spiderling swarm) assassin-fighter.
const c = @import("common.zig");
const std = c.std;
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const human_q_range: f32 = 575;
const human_q_speed: f32 = 1800;

const human_w_range: f32 = 950;
const human_w_radius: f32 = 240;
const human_w_ttl: f32 = 3.0;
const human_w_tag: u8 = 2;

const human_e_range: f32 = 1100;
const human_e_speed: f32 = 1600;
const human_e_width: f32 = 55;

const spider_q_range: f32 = 475;
const spider_q_speed: f32 = 1400;
const spider_q_arc_h: f32 = 1.15;

const spider_w_dur: f32 = 3.0;

const rappel_range: f32 = 750;
const rappel_air_dur: f32 = 1.5;
const rappel_ascent_dur: f32 = 0.16;
const rappel_descent_dur: f32 = 0.20;
const rappel_amp_dur: f32 = 5.0;

const spiderling_tag: u8 = 1;
const spiderling_ttl: f32 = 60.0;

pub const def: data.HeroDef = .{
    .name = "Elise",
    .title = "蜘蛛女皇",
    .role = "刺客",
    .lore = "人类与蜘蛛双形态猎手，人类形态积累幼虫控制目标，化作蜘蛛率领群蛛收割。",
    .passive = .{
        "蜘蛛女王",
        "人类形态技能命中积累蜘蛛幼虫（最多2-5只）；蜘蛛形态普攻附带魔法伤害与治疗并召唤幼虫协同作战。",
    },
    .base = .{
        .hp = 620,
        .mp = 324,
        .hp_regen = 5.5,
        .mp_regen = 6.0,
        .ad = 55,
        .armor = 30,
        .mr = 30,
        .attack_speed = 0.625,
        .ms = 330,
        .range = 550,
    },
    .per = .{
        .hp = 109,
        .mp = 50,
        .hp_regen = 0.6,
        .mp_regen = 0.8,
        .ad = 3.0,
        .armor = 4.9,
        .mr = 1.3,
        .as_pct = 0.0175,
    },
    .projectile_speed = 1600,
    .visual_base = .irelia,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{
        .dorans_ring,
        .sorc_shoes,
        .liandrys,
        .zhonyas,
        .rabadons,
        .void_staff,
        .riftmaker,
    },
    // Form 0: Human (ranged 550)
    .abilities = .{
        .{
            .name = "神经毒素",
            .desc = "向目标发射毒素，造成魔法伤害与基于目标当前生命值的额外伤害。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 6,
            .mana = 80,
            .dmg = 40,
            .dmg_per = 30,
            .dtype = .magic,
            .range = human_q_range,
            .speed = human_q_speed,
            .windup = 0.2,
            .recover = 0.1,
        },
        .{
            .name = "自爆蜘蛛",
            .desc = "放出狂暴蜘蛛搜寻敌人并引爆，造成范围魔法伤害。",
            .kind = .special,
            .style = .summon_cast,
            .cd = 12,
            .mana = 60,
            .dmg = 60,
            .dmg_per = 45,
            .ap = 0.95,
            .dtype = .magic,
            .range = human_w_range,
            .radius = human_w_radius,
            .windup = 0.2,
            .recover = 0.1,
        },
        .{
            .name = "结茧",
            .desc = "发射蛛网眩晕命中的首个敌人1.6秒-2.4秒。",
            .kind = .special,
            .style = .ult_control,
            .cd = 12,
            .cd_per = 0.5,
            .mana = 50,
            .dtype = .magic,
            .range = human_e_range,
            .radius = human_e_width,
            .speed = human_e_speed,
            .windup = 0.2,
            .recover = 0.1,
            .cc = .stun,
            .cc_dur = 1.6,
        },
        .{
            .name = "蜘蛛形态",
            .desc = "化身蜘蛛进入近战形态，获得25移动速度并召唤已积蓄的蜘蛛幼虫。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 4,
            .mana = 0,
            .windup = 0,
            .recover = 0,
        },
    },
    // Form 1: Spider (melee 125)
    .alt_abilities = .{
        .{
            .name = "剧毒之蜇",
            .desc = "突进撕咬目标，造成基于目标已损失生命值的魔法伤害并指挥幼虫集火。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 6,
            .mana = 0,
            .dmg = 60,
            .dmg_per = 30,
            .dtype = .magic,
            .range = spider_q_range,
            .speed = spider_q_speed,
            .windup = 0.1,
            .recover = 0.1,
        },
        .{
            .name = "掠行狂暴",
            .desc = "3秒内大幅提升自身与蜘蛛幼虫攻击速度，并在普攻命中时治疗自身。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 10,
            .mana = 0,
            .windup = 0,
            .recover = 0,
            .buff_dur = spider_w_dur,
        },
        .{
            .name = "盘绕之网",
            .desc = "跃向空中获得1.5秒不可选中状态，随后落向目标或指定点。",
            .kind = .special,
            .style = .vault,
            .cd = 22,
            .cd_per = 1.5,
            .mana = 0,
            .range = rappel_range,
            .windup = 0,
            .recover = 0.1,
        },
        .{
            .name = "人类形态",
            .desc = "恢复人类远程形态并收回存活的蜘蛛幼虫。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 4,
            .mana = 0,
            .windup = 0,
            .recover = 0,
        },
    },
    .alt_form = .{
        .range_delta = -425,
        .proj_speed = 0,
        .stats = .{ .ms = 25 },
    },
};

fn levelTier(level: u8) u8 {
    if (level >= 16) return 3;
    if (level >= 11) return 2;
    if (level >= 6) return 1;
    return 0;
}

fn maxSpiderlings(level: u8) u8 {
    return 2 + levelTier(level);
}

fn spiderPassiveMult(h: *const comp.Hero) f32 {
    const d = c.dynConst(h);
    if (d.f[3] <= 0) return 1.0;
    const rank = @max(@as(u8, 1), d.u[2]);
    return 1.40 + 0.15 * @as(f32, @floatFromInt(rank - 1));
}

fn spiderOnHitMagic(h: *const comp.Hero, st: data.Stats) f32 {
    const tier: f32 = @floatFromInt(levelTier(h.level));
    return (12.0 + 10.0 * tier + 0.15 * st.ap) * spiderPassiveMult(h);
}

fn spiderOnHitHeal(h: *const comp.Hero, st: data.Stats) f32 {
    const tier: f32 = @floatFromInt(levelTier(h.level));
    return (6.0 + 2.0 * tier + 0.08 * st.ap) * spiderPassiveMult(h);
}

fn spawnSpiderlingSwarm(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const cap = maxSpiderlings(h.level);
    const existing = c.summon.countOwned(g, e, spiderling_tag);
    const wanted = @min(cap, d.u[0]);
    if (wanted <= existing) return;

    const st = g.w.get(e, .stats).?.*;
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const tier: f32 = @floatFromInt(levelTier(h.level));
    const sp_hp = 90.0 + 35.0 * tier;
    const sp_ad = 8.0 + 6.0 * tier + 0.15 * st.ap;

    const to_spawn = wanted - existing;
    for (0..to_spawn) |idx| {
        const ang = @as(f32, @floatFromInt(idx)) * (std.math.tau / @as(f32, @floatFromInt(@max(@as(u8, 1), to_spawn))));
        const offset = Vec2.fromAngle(ang).mul(55.0);
        _ = c.summon.spawn(g, .{
            .owner = e,
            .team = team,
            .kind = .pet,
            .p = pos.add(offset),
            .hp = sp_hp,
            .ad = sp_ad,
            .armor = 30,
            .mr = 50,
            .ms = 355,
            .range = 100,
            .attack_speed = 1.0,
            .radius = 22,
            .ttl = spiderling_ttl,
            .leash = 900,
            .tag = spiderling_tag,
        });
    }
    d.u[0] = wanted;
    c.summon.killOldest(g, e, spiderling_tag, cap);
}

fn recallSpiderlings(g: *Game, e: Entity, h: *comp.Hero) void {
    const alive_count = c.summon.countOwned(g, e, spiderling_tag);
    c.dyn(h).u[0] = @min(maxSpiderlings(h.level), @max(c.dyn(h).u[0], alive_count));
    c.summon.killOldest(g, e, spiderling_tag, 0);
}

fn clampRappelPoint(origin: Vec2, target_p: Vec2) Vec2 {
    const delta = target_p.sub(origin);
    const dist = delta.len();
    if (dist <= rappel_range) return target_p;
    return origin.add(delta.norm().mul(rappel_range));
}

fn beginRappelDescent(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[4] >= 4) return;
    var dest = d.pt[0];
    if (!d.ent[0].isNone() and g.aliveUnit(d.ent[0]) != null) {
        const ep = c.posOf(g, d.ent[0]);
        if (ep.dist(d.pt[1]) <= rappel_range + 80.0) {
            dest = ep;
        }
    }
    dest = g.nav.snap(clampRappelPoint(d.pt[1], dest));
    d.pt[0] = dest;
    if (g.w.get(e, .pos)) |pos| {
        pos.p = dest;
        pos.prev = dest;
        if (dest.dist(d.pt[1]) > 1.0) pos.face = dest.sub(d.pt[1]).angle();
    }
    if (g.w.get(e, .mover)) |m| c.movement.stop(m);
    d.u[6] = 0;
    d.u[4] = 4;
    d.f[2] = rappel_descent_dur;
    const face = if (g.w.get(e, .pos)) |ps| ps.face else 0;
    g.emit(.{ .area = .{ .p = dest, .dir = face, .radius = 120.0, .a = &def.alt_abilities.?[2], .src = e, .variant = 2 } });
}

fn finishRappel(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    if (d.f[2] <= 0) return;
    d.f[2] = 0;
    d.u[4] = 0;
    d.u[6] = 0;

    var dest = d.pt[0];
    if (!d.ent[0].isNone() and g.aliveUnit(d.ent[0]) != null) {
        const ep = c.posOf(g, d.ent[0]);
        if (ep.dist(d.pt[1]) <= rappel_range + 80.0) {
            dest = ep;
        }
    }
    dest = g.nav.snap(clampRappelPoint(d.pt[1], dest));
    d.ent[0] = .none;

    if (g.w.get(e, .pos)) |pos| {
        pos.p = dest;
        pos.prev = dest;
    }
    if (g.w.get(e, .mover)) |m| c.movement.stop(m);
    d.f[3] = rappel_amp_dur;

    // Bring spiderlings down with Elise.
    var sq = g.w.query(&.{ .summon, .unit, .pos });
    while (sq.next()) |sr| {
        const s = sr.get(.summon);
        if (!sr.get(.unit).alive or !s.owner.eql(e) or s.tag != spiderling_tag) continue;
        const sp = sr.get(.pos);
        sp.p = dest;
        sp.prev = dest;
    }
    const face = if (g.w.get(e, .pos)) |ps| ps.face else 0;
    g.emit(.{ .area = .{ .p = dest, .dir = face, .radius = 150.0, .a = &def.alt_abilities.?[2], .src = e, .variant = 1 } });
}

fn resolveSpiderQ(g: *Game, e: Entity, tgt: Entity, rank: u8, ap: f32) void {
    if (tgt.isNone() or g.aliveUnit(tgt) == null) return;
    const thp = g.w.get(tgt, .health) orelse return;
    const tu = g.w.get(tgt, .unit) orelse return;
    const r: f32 = @floatFromInt(@max(@as(u8, 1), rank) - 1);
    const base = 60.0 + 30.0 * r;
    const missing = @max(0.0, thp.max - thp.hp);
    var bonus = missing * (0.08 + 0.0003 * ap);
    if (tu.kind.wild()) {
        bonus = @min(bonus, 150.0 + 50.0 * r);
    }
    const tp = c.posOf(g, tgt);
    const pos = c.posOf(g, e);
    const dir = c.dirTo(pos, tp).angle();
    const fx_p = tp.add(c.dirTo(tp, pos).mul(25.0));
    g.hit(.{ .src = e, .dst = tgt, .amount = base + bonus, .dtype = .magic, .flags = .{ .ability = true }, .style = def.alt_abilities.?[0].style, .variant = 1 });
    g.emit(.{ .area = .{ .p = fx_p, .dir = dir, .radius = 120.0, .a = &def.alt_abilities.?[0], .src = e, .variant = 1 } });
    // Focus spiderlings onto the bitten target.
    var sq = g.w.query(&.{ .summon, .unit, .order });
    while (sq.next()) |sr| {
        const s = sr.get(.summon);
        if (!sr.get(.unit).alive or !s.owner.eql(e) or s.tag != spiderling_tag) continue;
        sr.get(.order).* = .{ .kind = .attack, .target = tgt };
    }
}

/// Routes VFX variant by form: 0 = Human, 1 = Spider.
pub fn castVariant(h: *const comp.Hero, slot: u8) u8 {
    _ = slot;
    return h.spell.form;
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    // Elise begins with R available from level 1.
    if (h.rank[3] == 0) h.rank[3] = 1;
    const d = c.dyn(h);
    d.u[3] = h.spell.form;

    if (d.f[1] > 0) d.f[1] = @max(0.0, d.f[1] - c.dt);
    if (d.f[3] > 0) d.f[3] = @max(0.0, d.f[3] - c.dt);

    // Spider Q (Venomous Bite) dash landing resolution.
    if (d.u[5] != 0) {
        const dash_done = if (g.w.get(e, .mover)) |m| m.dash_t <= 0 else true;
        if (dash_done) {
            d.u[5] = 0;
            const tgt = d.ent[1];
            d.ent[1] = .none;
            if (g.aliveUnit(e) != null) resolveSpiderQ(g, e, tgt, d.u[7], d.f[4]);
        }
    }

    // Rappel airborne countdown + ascent/descent phases.
    if (d.f[2] > 0) {
        d.f[2] -= c.dt;
        if (d.f[2] <= 0) {
            d.f[2] = 0.001;
            finishRappel(g, e, h);
        } else if (d.u[4] < 4) {
            const elapsed = rappel_air_dur - d.f[2];
            if (d.f[2] <= rappel_descent_dur) {
                beginRappelDescent(g, e, h);
            } else if (elapsed < rappel_ascent_dur * 0.5) {
                d.u[4] = 1;
            } else if (elapsed < rappel_ascent_dur) {
                d.u[4] = 2;
            } else {
                d.u[4] = 3;
            }
        } else {
            const rem = d.f[2];
            d.u[4] = if (rem > rappel_descent_dur * 0.75) 4 else if (rem > rappel_descent_dur * 0.50) 5 else if (rem > rappel_descent_dur * 0.25) 6 else 7;
        }
    }

    // Volatile Spiderling (tag = 2) proximity or expiry detonation.
    const team = c.teamOf(g, e);
    var sq = g.w.query(&.{ .summon, .unit, .pos });
    while (sq.next()) |sr| {
        const s = sr.get(.summon);
        const su = sr.get(.unit);
        if (!su.alive or !s.owner.eql(e) or s.tag != human_w_tag) continue;
        const sp = sr.get(.pos).p;
        const near = c.effect.nearestTarget(g, e, team, sp, 105.0, .{});
        if (!near.isNone() or s.ttl <= c.dt * 1.5) {
            const dmg = s.explode_dmg;
            const rad = s.explode_radius;
            const dtype = s.explode_dtype;
            s.explode_dmg = 0;
            if (dmg > 0 and rad > 0) {
                const hits = c.effect.queryCircle(g, sr.e, team, sp, rad, .{});
                for (hits.slice()) |dst| {
                    g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = dtype, .flags = .{ .ability = true }, .style = def.abilities[1].style, .variant = 0 });
                }
                g.emit(.{ .area = .{ .p = sp, .dir = sr.get(.pos).face, .radius = human_w_radius, .a = &def.abilities[1], .src = e, .variant = 0 } });
            }
            su.alive = false;
            g.w.kill(sr.e);
        }
    }
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const d = c.dynConst(h);
    if (h.spell.form == 1 and d.f[1] > 0) {
        const w_rank = @max(@as(u8, 1), d.u[1]);
        s.as_pct += 0.60 + 0.20 * @as(f32, @floatFromInt(w_rank - 1));
    }
}

pub fn untargetable(_: *const Game, _: Entity, h: *const comp.Hero) bool {
    return c.dynConst(h).f[2] > 0;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    if (h.spell.form != 1) return .{};
    const tu = g.w.get(target, .unit) orelse return .{};
    if (tu.kind.structure()) return .{};
    const st = g.w.get(e, .stats).?.*;
    const frenzy = c.dynConst(h).f[1] > 0;
    return .{
        .magic_bonus = spiderOnHitMagic(h, st),
        .hit_style = if (frenzy) def.alt_abilities.?[1].style else .arc_slash,
        .vfx_variant = if (frenzy) 1 else 0,
    };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (h.spell.form != 1) return;
    const tu = g.w.get(target, .unit) orelse return;
    if (tu.kind.structure()) return;
    const st = g.w.get(e, .stats).?.*;

    var heal_amt = spiderOnHitHeal(h, st);
    const d = c.dynConst(h);
    if (d.f[1] > 0) {
        const w_rank = @max(@as(u8, 1), d.u[1]);
        heal_amt += 4.0 + 2.0 * @as(f32, @floatFromInt(w_rank - 1)) + 0.08 * st.ap;
        const pos = c.posOf(g, e);
        const tp = c.posOf(g, target);
        g.emit(.{ .area = .{ .p = pos, .dir = c.dirTo(pos, tp).angle(), .radius = 120.0, .a = &def.alt_abilities.?[1], .src = e, .variant = 2 } });
    }
    _ = c.effect.healUnit(g, e, e, heal_amt);
}

pub fn onDamageDealt(_: *Game, _: Entity, _: Entity, h: *comp.Hero, tu: *const comp.Unit, _: f32, flags: comp.DamageFlags) void {
    if (h.spell.form == 0 and flags.ability and !tu.kind.structure()) {
        const d = c.dyn(h);
        const cap = maxSpiderlings(h.level);
        if (d.u[0] < cap) d.u[0] += 1;
    }
}

pub fn canCast(_: *Game, _: Entity, h: *const comp.Hero, _: u8, _: ?Vec2) bool {
    return c.dynConst(h).f[2] <= 0;
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    const d = c.dyn(h);
    if (h.spell.form == 1 and slot == 2 and d.f[2] > 0) {
        if (d.u[4] >= 4) return true;
        const enemy = c.nearestEnemy(g, e, cursor, 200);
        if (!enemy.isNone() and c.posOf(g, enemy).dist(d.pt[1]) <= rappel_range + 80.0) {
            d.ent[0] = enemy;
            d.pt[0] = c.posOf(g, enemy);
        } else {
            d.ent[0] = .none;
            d.pt[0] = clampRappelPoint(d.pt[1], cursor);
        }
        beginRappelDescent(g, e, h);
        return true;
    }
    return false;
}

pub fn onMoveOrder(g: *Game, e: Entity, p: Vec2) bool {
    const h = g.w.get(e, .hero) orelse return false;
    const d = c.dyn(h);
    if (d.f[2] <= 0) return false;
    d.ent[0] = .none;
    d.pt[0] = clampRappelPoint(d.pt[1], p);
    return true;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const face = if (g.w.get(e, .pos)) |ps| ps.face else 0;
    const team = c.teamOf(g, e);

    // Slot 3 (R): Toggle between Human (0) and Spider (1).
    if (ctx.slot == 3) {
        c.spellbook.toggleForm(g, e);
        d.u[3] = h.spell.form;
        const r_cd = ctx.spell.def.cooldown(ctx.spell.rank, ctx.stats);
        h.cd[3] = r_cd;
        h.cd_max[3] = r_cd;
        if (h.spell.form == 1) {
            spawnSpiderlingSwarm(g, e, h);
        } else {
            recallSpiderlings(g, e, h);
        }
        g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = 140.0, .a = &def.abilities[3], .src = e, .variant = h.spell.form } });
        return;
    }

    if (h.spell.form == 0) {
        // Form 0: Human
        switch (ctx.slot) {
            0 => {
                // Q: Neurotoxin (current-HP magic bolt)
                var tgt = c.nearestEnemy(g, e, ctx.cursor, 200);
                if (tgt.isNone() or c.posOf(g, tgt).dist(pos) > human_q_range + 40.0) {
                    tgt = c.nearestEnemy(g, e, pos, human_q_range);
                }
                if (!tgt.isNone()) {
                    const thp = g.w.get(tgt, .health) orelse return;
                    const tu = g.w.get(tgt, .unit) orelse return;
                    const base = 40.0 + 30.0 * @as(f32, @floatFromInt(ctx.spell.rank - 1));
                    var pct_dmg = thp.hp * (0.04 + 0.0003 * ctx.stats.ap);
                    if (tu.kind.wild()) {
                        pct_dmg = @min(pct_dmg, 75.0 + 25.0 * @as(f32, @floatFromInt(ctx.spell.rank - 1)));
                    }
                    _ = c.projectile.spawnHoming(g, .{
                        .src = e,
                        .team = team,
                        .start = pos,
                        .target = tgt,
                        .speed = human_q_speed,
                        .dmg = base + pct_dmg,
                        .dtype = .magic,
                        .flags = .{ .ability = true },
                        .ability = ctx.spell.def,
                        .color = ctx.spell.def.color,
                        .size = 24,
                        .vfx_slot = 0,
                        .vfx_variant = 0,
                        .hit_style = ctx.spell.def.style,
                    });
                } else {
                    const base = 40.0 + 30.0 * @as(f32, @floatFromInt(ctx.spell.rank - 1));
                    _ = c.fireBolt(g, e, ctx.cursor, ctx.spell.def, base, human_q_speed, human_q_range, 40, false);
                }
            },
            1 => {
                // W: Volatile Spiderling (seeking exploding pet)
                const dir = c.dirTo(pos, ctx.cursor);
                const spawn_p = pos.add(dir.mul(@min(pos.dist(ctx.cursor), 100.0)));
                const exp_dmg = 60.0 + 45.0 * @as(f32, @floatFromInt(ctx.spell.rank - 1)) + 0.95 * ctx.stats.ap;
                c.summon.killOldest(g, e, human_w_tag, 0);
                _ = c.summon.spawn(g, .{
                    .owner = e,
                    .team = team,
                    .kind = .pet,
                    .p = spawn_p,
                    .hp = 200,
                    .ad = 0,
                    .ms = 450,
                    .range = 80,
                    .attack_speed = 1.0,
                    .radius = 28,
                    .ttl = human_w_ttl,
                    .leash = human_w_range,
                    .explode_dmg = exp_dmg,
                    .explode_radius = human_w_radius,
                    .explode_dtype = .magic,
                    .untargetable = true,
                    .tag = human_w_tag,
                });
                g.emit(.{ .area = .{ .p = spawn_p, .dir = dir.angle(), .radius = 90.0, .a = ctx.spell.def, .src = e, .variant = 3 } });
            },
            2 => {
                // E: Cocoon (linear skillshot applying 1.6s stun)
                _ = c.fireBolt(g, e, ctx.cursor, ctx.spell.def, 0, human_e_speed, human_e_range, human_e_width, false);
            },
            else => {},
        }
    } else {
        // Form 1: Spider
        switch (ctx.slot) {
            0 => {
                // Q: Venomous Bite (gap-close dash + missing-HP magic bite on landing)
                var tgt = c.nearestEnemy(g, e, ctx.cursor, 200);
                if (tgt.isNone() or c.posOf(g, tgt).dist(pos) > spider_q_range + 50.0) {
                    tgt = c.nearestEnemy(g, e, pos, spider_q_range);
                }
                const dest = if (!tgt.isNone()) blk: {
                    const tp = c.posOf(g, tgt);
                    break :blk if (pos.dist(tp) > 45.0) tp.sub(c.dirTo(pos, tp).mul(42.0)) else tp;
                } else ctx.cursor;
                const dashed = c.effect.dashUnit(g, e, .{
                    .cursor = dest,
                    .range = spider_q_range,
                    .speed = spider_q_speed,
                    .slot = 255,
                    .wall_mode = .cross_if_landable,
                    .arc_h = spider_q_arc_h,
                });
                if (!tgt.isNone()) {
                    if (dashed) {
                        d.u[5] = 1;
                        d.u[7] = ctx.spell.rank;
                        d.f[4] = ctx.stats.ap;
                        d.ent[1] = tgt;
                    } else {
                        resolveSpiderQ(g, e, tgt, ctx.spell.rank, ctx.stats.ap);
                    }
                }
            },
            1 => {
                // W: Skittering Frenzy (burst AS + heal on-hit for Elise & spiderlings)
                d.u[1] = ctx.spell.rank;
                d.f[1] = spider_w_dur;
                const as_bonus = 0.60 + 0.20 * @as(f32, @floatFromInt(ctx.spell.rank - 1));
                var sq = g.w.query(&.{ .summon, .unit, .buffs });
                while (sq.next()) |sr| {
                    const s = sr.get(.summon);
                    if (!sr.get(.unit).alive or !s.owner.eql(e) or s.tag != spiderling_tag) continue;
                    sr.get(.buffs).add(.{ .kind = .stats, .stats = .{ .as_pct = as_bonus }, .time = spider_w_dur });
                }
                if (g.w.get(e, .attack)) |at| at.cd = 0;
                g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = 150.0, .a = ctx.spell.def, .src = e, .variant = 1 } });
            },
            2 => {
                // E: Rappel (1.5s untargetable airborne -> descend onto enemy or point)
                const enemy = c.nearestEnemy(g, e, ctx.cursor, 200);
                d.u[2] = ctx.spell.rank;
                d.pt[1] = pos;
                if (!enemy.isNone() and c.posOf(g, enemy).dist(pos) <= rappel_range + 80.0) {
                    d.ent[0] = enemy;
                    d.pt[0] = c.posOf(g, enemy);
                } else {
                    d.ent[0] = .none;
                    d.pt[0] = clampRappelPoint(pos, ctx.cursor);
                }
                d.f[2] = rappel_air_dur;
                d.u[4] = 1;
                d.u[6] = 1;
                if (g.w.get(e, .mover)) |m| c.movement.stop(m);
            },
            else => {},
        }
    }
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const g = ctx.g;
    const e = ctx.e;
    const p = ctx.p;
    const slot = ctx.slot;
    const tp = ctx.tp;
    const dist = ctx.dist;
    const aim_p = tp.add(ctx.vel.mul(0.2));
    if (ctx.h.spell.form == 0) {
        if (slot == 2 and dist <= human_e_range * 0.9) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = aim_p } });
            return true;
        }
        if (slot == 0 and dist <= human_q_range) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
            return true;
        }
        if (slot == 1 and dist <= human_w_range * 0.85) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = aim_p } });
            return true;
        }
        if (slot == 3 and dist <= spider_q_range and (ctx.ehp.hp < ctx.ehp.max * 0.85 or ctx.h.cd[0] > 0)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
            return true;
        }
    } else {
        if (slot == 0 and dist <= spider_q_range) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
            return true;
        }
        if (slot == 1 and dist <= ctx.st.range + 100) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
            return true;
        }
        if (slot == 2 and dist > ctx.st.range + 150 and dist <= rappel_range) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            return true;
        }
        if (slot == 3 and dist > spider_q_range + 120) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
            return true;
        }
    }
    return false;
}

test "elise kit" {
    if (!@hasField(data.HeroKind, "elise")) {
        try std.testing.expect(def.alt_abilities != null);
        try std.testing.expect(def.alt_form != null);
        try std.testing.expectEqual(@as(f32, 1600), def.projectile_speed);
        try std.testing.expectEqual(@as(f32, -425), def.alt_form.?.range_delta);
        try std.testing.expectEqual(@as(f32, 0), def.alt_form.?.proj_speed);
        return;
    }

    const g = try c.testDuel(@field(data.HeroKind, "elise"));
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    const hp_foe = g.w.get(foe, .health).?;
    const h = g.w.get(p, .hero).?;

    // Starts in Human form (ranged 550).
    try std.testing.expectEqual(@as(u8, 0), h.spell.form);
    try std.testing.expectEqual(@as(u8, 0), castVariant(h, 0));
    try std.testing.expectEqual(@as(f32, 550), g.w.get(p, .stats).?.range);

    // Human E (Cocoon) stuns + Human Q (Neurotoxin) damages + Human W (Volatile Spiderling) explodes, building spiderling stacks.
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6850, .y = 7000 });
    const start_hp = hp_foe.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6850, .y = 7000 } } });
    c.runSim(g, 0.6);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));

    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6850, .y = 7000 } } });
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6850, .y = 7000 } } });
    c.runSim(g, 1.5);
    try std.testing.expect(hp_foe.hp < start_hp);
    try std.testing.expect(h.kit.dyn.u[0] >= 1);

    // Transform to Spider via R: melee 125, bonus MS, spawns spiderling pets, syncs form variant.
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, p) } });
    c.runSim(g, 0.2);
    try std.testing.expectEqual(@as(u8, 1), h.spell.form);
    try std.testing.expectEqual(@as(u8, 1), h.kit.dyn.u[3]);
    try std.testing.expectEqual(@as(u8, 1), castVariant(h, 0));
    try std.testing.expectEqual(@as(f32, 125), g.w.get(p, .stats).?.range);
    try std.testing.expect(c.summon.countOwned(g, p, spiderling_tag) >= 1);

    // Spider E (Rappel): untargetable for 1.5s, cycles ascent/hover/descent phases, then lands onto target.
    g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.5);
    try std.testing.expect(untargetable(g, p, h));
    try std.testing.expectEqual(@as(u8, 3), h.kit.dyn.u[4]);
    try std.testing.expectEqual(@as(u8, 1), h.kit.dyn.u[6]);
    c.runSim(g, 1.2);
    try std.testing.expect(!untargetable(g, p, h));
    try std.testing.expectEqual(@as(u8, 0), h.kit.dyn.u[4]);

    // Spider W (Skittering Frenzy) + Spider Q (Venomous Bite dash + bite on landing).
    g.teleport(p, .{ .x = 6550, .y = 7000 });
    const pre_q_hp = hp_foe.hp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, p) } });
    c.runSim(g, 0.05);
    try std.testing.expectEqual(@as(u8, 1), modifyBasicAttack(g, p, h, foe).vfx_variant);
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.5);
    try std.testing.expect(hp_foe.hp < pre_q_hp);
    try std.testing.expectEqual(@as(u8, 0), h.kit.dyn.u[5]);
}
