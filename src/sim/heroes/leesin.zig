//! Lee Sin (李青) — The Blind Monk: Melee Fighter / Assassin / Jungler. Spec: docs/wiki/leesin.md.
const std = @import("std");
const c = @import("common.zig");

const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;
const Hero = c.comp.Hero;
const Stats = c.data.Stats;
const Ability = c.data.Ability;
const dt = c.dt;

// DynState layout:
// - stacks: Flurry passive charges (0..2, 3.0s timer)
// - ent[0]: active Q1 Sonic Wave projectile
// - ent[1]: Q1 marked target
// - ent[2]: R kicked target in flight (for bowling collision detection)
// - f[0]: Q2 recast window remaining
// - f[1]: Q1 saved remaining CD
// - f[2]: Q2 window elapsed
// - f[3]: W2 recast window remaining
// - f[4]: W1 saved remaining CD
// - f[5]: W2 window elapsed
// - f[6]: E2 recast window remaining
// - f[7]: E1 saved remaining CD
// - f[8]: E2 window elapsed
// - f[9]: E1 cast timestamp
// - f[10]: Q2 dash safety timer
// - f[11]: W2 Iron Will active buff VFX timer
// - u[0]: Q2 dash in-flight flag (1 = dashing to ent[1])
// - u[1]: Q rank
// - u[2]: W rank
// - u[3]: E rank
// - u[4]: R rank

const mark_q_sonic: f32 = 101.0;
const mark_e_tempest: f32 = 203.0;
const mark_r_flight: f32 = 204.0;
const mark_r_collided: f32 = 205.0;

const flurry_dur: f32 = 3.0;
const flurry_as: f32 = 0.40;
const flurry_energy: f32 = 15.0;

const recast_win: f32 = 3.0;
const recast_energy: f32 = 25.0;

const q_range: f32 = 1100.0;
const q_speed: f32 = 1800.0;
const q_width: f32 = 65.0;
const q_recast_range: f32 = 1300.0;
const q_dash_speed: f32 = 2000.0;
const q_reveal_dur: f32 = 3.0;

const w_range: f32 = 700.0;
const w_dash_speed: f32 = 1800.0;
const w_shield_dur: f32 = 2.0;
const w2_dur: f32 = 4.0;

const e_radius: f32 = 425.0;
const e_cripple_radius: f32 = 550.0;
const e_reveal_dur: f32 = 4.0;
const e_slow_dur: f32 = 4.0;

const r_range: f32 = 375.0;
const r_kick_dist: f32 = 600.0;
const r_collide_width: f32 = 90.0;
const r_knockup_dur: f32 = 0.5;

pub const def: c.data.HeroDef = .{
    .name = "李青",
    .title = "盲僧",
    .role = "近战 · 战士刺杀",
    .lore = "心眼观万象，双拳破风雷；一脚定乾坤，进退皆从容。",
    .passive = .{ "疾风骤雨", "施放技能后下 2 次普攻获得 40% 攻速加成、额外物理伤害并回复能量" },
    .base = .{
        .hp = 645,
        .mp = 200,
        .hp_regen = 1.5,
        .mp_regen = 0,
        .ad = 66,
        .armor = 36,
        .mr = 32,
        .attack_speed = 0.651,
        .ms = 345,
        .range = 150,
    },
    .per = .{
        .hp = 108,
        .mp = 0,
        .hp_regen = 0.14,
        .mp_regen = 0,
        .ad = 3.7,
        .armor = 4.9,
        .mr = 2.05,
        .as_pct = 0.03,
    },
    .projectile_speed = 0,
    .visual_base = .brawl,
    .resource = .energy,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .boots, .eclipse, .steelcaps, .sundered_sky, .black_cleaver, .deaths_dance, .steraks_gage },
    .abilities = .{
        .{
            .name = "天音波 / 回音击",
            .desc = "一段发射音波定位并伤害敌人；二段冲向被标记敌人，附带目标已损失生命值物理伤害",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 10,
            .cd_per = 1,
            .mana = 50,
            .dmg = 55,
            .dmg_per = 20,
            .ad = 0.40,
            .dtype = .physical,
            .range = 1100,
            .radius = 65,
            .windup = 0.25,
            .recover = 0.08,
        },
        .{
            .name = "金钟罩 / 铁布衫",
            .desc = "一段冲向友军或眼位并提供护盾（目标为英雄时共同获盾）；二段获得生命偷取与法术吸血",
            .kind = .special,
            .style = .buff_shield,
            .cd = 12,
            .mana = 50,
            .shield = 40,
            .shield_per = 40,
            .ad = 0.80,
            .range = 700,
            .radius = 700,
            .windup = 0,
            .recover = 0.05,
        },
        .{
            .name = "天雷破 / 摧筋断骨",
            .desc = "一段震击周围造成魔法伤害并显露隐身；二段大幅减速命中敌人",
            .kind = .special,
            .style = .zone_magic,
            .cd = 9,
            .mana = 50,
            .dmg = 70,
            .dmg_per = 45,
            .ad = 1.0,
            .dtype = .magic,
            .range = 425,
            .radius = 425,
            .windup = 0.25,
            .recover = 0.08,
        },
        .{
            .name = "猛龙摆尾",
            .desc = "强力回旋踢击退敌方目标约 600 码造成高额物理伤害；被击退目标碰撞其他敌人造成伤害并击飞 0.5 秒",
            .kind = .special,
            .style = .ult_burst,
            .cd = 110,
            .cd_per = 25,
            .mana = 0,
            .dmg = 200,
            .dmg_per = 200,
            .ad = 2.0,
            .dtype = .physical,
            .range = 375,
            .radius = 375,
            .windup = 0.25,
            .recover = 0.12,
        },
    },
};

fn hasFlurry(h: *const Hero) bool {
    return h.kit.dyn.stacks.count > 0 and h.kit.dyn.stacks.timer > 0;
}

fn findRTarget(g: *Game, src: Entity, cursor: ?Vec2) Entity {
    const pos = c.posOf(g, src);
    const team = c.teamOf(g, src);
    var best_hero: Entity = .none;
    var hero_d: f32 = std.math.floatMax(f32);
    var best_unit: Entity = .none;
    var unit_d: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.targetable(r.e, team) or c.kits.realmIsolated(g, src, r.e)) continue;
        const ep = r.get(.pos).p;
        if (ep.dist(pos) - u.radius > r_range) continue;
        const score = if (cursor) |cur| ep.dist(cur) else ep.dist(pos);
        if (u.kind == .hero) {
            if (score < hero_d) {
                hero_d = score;
                best_hero = r.e;
            }
        } else if (score < unit_d) {
            unit_d = score;
            best_unit = r.e;
        }
    }
    return if (!best_hero.isNone()) best_hero else best_unit;
}

const WTarget = struct {
    dash: bool = false,
    p: Vec2 = .{},
    ally_hero: Entity = .none,
};

fn findWTarget(g: *Game, src: Entity, pos: Vec2, cursor: Vec2) WTarget {
    const team = c.teamOf(g, src);
    var best_d: f32 = 280.0;
    var out: WTarget = .{ .p = pos };

    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != team or u.kind.structure() or r.e.eql(src)) continue;
        const ep = r.get(.pos).p;
        if (ep.dist(pos) > w_range) continue;
        const cd = ep.dist(cursor);
        if (cd < best_d) {
            best_d = cd;
            out = .{ .dash = true, .p = ep, .ally_hero = if (u.kind == .hero) r.e else .none };
        }
    }
    for (g.wards.list) |w| {
        if (!w.active) continue;
        if (w.p.dist(pos) > w_range) continue;
        const cd = w.p.dist(cursor);
        if (cd < best_d) {
            best_d = cd;
            out = .{ .dash = true, .p = w.p, .ally_hero = .none };
        }
    }
    return out;
}

fn addMarkerBuff(g: *Game, src: Entity, dst: Entity, marker_val: f32, dur: f32) void {
    const bf = g.w.get(dst, .buffs) orelse return;
    for (&bf.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and @abs(x.value - marker_val) < 0.02) {
            x.time = dur;
            x.dur = dur;
            return;
        }
    }
    bf.add(.{ .kind = .stats, .value = marker_val, .time = dur, .dur = dur, .src = src });
}

fn hasMarkerBuff(g: *Game, src: Entity, dst: Entity, marker_val: f32) bool {
    const bf = g.w.get(dst, .buffs) orelse return false;
    for (bf.list) |x| {
        if (x.kind == .stats and x.src.eql(src) and @abs(x.value - marker_val) < 0.02) return true;
    }
    return false;
}

fn clearMarkerBuff(g: *Game, src: Entity, dst: Entity, marker_val: f32) void {
    const bf = g.w.get(dst, .buffs) orelse return;
    var changed = false;
    for (&bf.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and @abs(x.value - marker_val) < 0.02) {
            x.* = .{};
            changed = true;
        }
    }
    if (changed) bf.settle();
}

fn applyLeeShield(g: *Game, src: Entity, dst: Entity, amount: f32, dur: f32) void {
    c.effect.shieldUnit(g, dst, amount, dur);
    const bf = g.w.get(dst, .buffs) orelse return;
    for (&bf.list) |*x| {
        if (x.kind == .shield and x.src.isNone() and @abs(x.time - dur) < 0.02) {
            x.src = src;
            x.dur = dur;
            break;
        }
    }
}

fn resolveRKickCollisions(g: *Game, e: Entity, d: *c.kits.DynState) void {
    const tgt = d.ent[2];
    if (tgt.isNone()) return;
    if (g.aliveUnit(tgt) == null) {
        d.ent[2] = .none;
        return;
    }
    const tp = c.posOf(g, tgt);
    const team = c.teamOf(g, e);
    const rank = @max(@as(u8, 1), d.u[4]);
    const ad: f32 = if (g.w.get(e, .stats)) |st| st.ad else 0.0;
    const coll_dmg = 100.0 * @as(f32, @floatFromInt(rank)) + 1.0 * ad;
    const hits = c.effect.queryCircle(g, e, team, tp, r_collide_width, .{ .exclude = tgt });
    for (hits.slice()) |other| {
        if (hasMarkerBuff(g, e, other, mark_r_collided)) continue;
        addMarkerBuff(g, e, other, mark_r_collided, 0.8);
        g.hit(.{ .src = e, .dst = other, .amount = coll_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = def.abilities[3].style, .variant = 2 });
        _ = c.effect.applyCc(g, e, other, .knockup, r_knockup_dur, 1.0);
        g.emit(.{ .area = .{ .p = c.posOf(g, other), .dir = c.dirTo(tp, c.posOf(g, other)).angle(), .radius = 140, .a = &def.abilities[3], .src = e, .variant = 2 } });
    }
    const m_opt = g.w.get(tgt, .mover);
    if (m_opt == null or m_opt.?.dash_t <= 0) {
        clearMarkerBuff(g, e, tgt, mark_r_flight);
        d.ent[2] = .none;
    }
}

fn triggerQ2Impact(g: *Game, e: Entity, h: *Hero, target: Entity) void {
    const d = &h.kit.dyn;
    d.u[0] = 0;
    d.f[10] = 0;
    d.ent[1] = .none;
    if (g.aliveUnit(target) == null) return;
    clearMarkerBuff(g, e, target, mark_q_sonic);
    const st = g.w.get(e, .stats).?.*;
    const thp = g.w.get(target, .health) orelse return;
    const rank = @max(@as(u8, 1), d.u[1]);
    const missing = @max(0.0, thp.max - thp.hp);
    const missing_pct = 0.05 + 0.01 * @as(f32, @floatFromInt(rank));
    const base = 55.0 + 20.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.40 * st.ad;
    const dmg = base + missing * missing_pct;
    const tpos = c.posOf(g, target);
    g.hit(.{ .src = e, .dst = target, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = def.abilities[0].style, .variant = 2 });
    g.emit(.{ .area = .{ .p = tpos, .dir = c.dirTo(c.posOf(g, e), tpos).angle(), .radius = 130, .a = &def.abilities[0], .src = e, .variant = 2 } });
}

pub fn stats(h: *const Hero, s: *Stats) void {
    if (hasFlurry(h)) s.as_pct += flurry_as;
}

pub fn manaCost(h: *const Hero, slot: u8) f32 {
    const d = &h.kit.dyn;
    if (slot == 0 and d.f[0] > 0) return recast_energy;
    if (slot == 1 and d.f[3] > 0) return recast_energy;
    if (slot == 2 and d.f[6] > 0) return recast_energy;
    return c.spellbook.resolveSlot(h, slot).def.mana;
}

pub fn castWindup(h: *const Hero, slot: u8) ?f32 {
    const d = &h.kit.dyn;
    if (slot == 0 and d.f[0] > 0) return 0.0;
    if (slot == 2 and d.f[6] > 0) return 0.10;
    return null;
}

pub fn castVariant(h: *const Hero, slot: u8) u8 {
    const d = &h.kit.dyn;
    return switch (slot) {
        0 => if (d.f[0] > 0) 2 else 1,
        1 => if (d.f[3] > 0) 2 else 1,
        2 => if (d.f[6] > 0) 2 else 1,
        3 => 1,
        else => 0,
    };
}

pub fn canCastDuringDash(_: *const Hero, slot: u8) bool {
    return slot == 1 or slot == 3;
}

pub fn onAbilityCast(_: *Game, _: Entity, h: *Hero, _: u8) void {
    h.kit.dyn.stacks.count = 2;
    h.kit.dyn.stacks.timer = flurry_dur;
}

pub fn empoweredAttack(_: *const Game, _: Entity, h: *const Hero) bool {
    return hasFlurry(h);
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *Hero, _: Entity) c.kit_api.BasicAttackMod {
    if (!hasFlurry(h)) return .{};
    const st = g.w.get(e, .stats).?.*;
    return .{ .extra_phys = 12.0 + 0.15 * st.ad };
}

pub fn onBasicAttack(g: *Game, e: Entity, _: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (!hasFlurry(h)) return;
    _ = h.kit.dyn.stacks.consume(1);
    const st = g.w.get(e, .stats).?.*;
    h.mp = @min(st.mp, h.mp + flurry_energy);
}

pub fn canCast(g: *Game, e: Entity, h: *const Hero, slot: u8, cursor: ?Vec2) bool {
    const d = &h.kit.dyn;
    if (slot == 0 and d.f[0] > 0) {
        const tgt = d.ent[1];
        if (g.aliveUnit(tgt) == null) return false;
        return c.posOf(g, e).dist(c.posOf(g, tgt)) <= q_recast_range;
    }
    if (slot == 3) return !findRTarget(g, e, cursor).isNone();
    return true;
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    const d = &h.kit.dyn;
    if (!flags.ability or d.ent[0].isNone()) return;
    const qp = d.ent[0];
    const killed_this_tick = for (g.w.dead.items) |de| {
        if (de.eql(qp)) break true;
    } else false;
    if (!killed_this_tick) return;

    const proj = g.w.get(qp, .proj) orelse return;
    const ppos = g.w.get(qp, .pos) orelse return;
    const dpos = g.w.get(dst, .pos) orelse return;
    if (ppos.p.dist(dpos.p) > proj.width + tu.radius + proj.speed * dt + 4.0) return;

    d.ent[0] = .none;
    if (g.w.get(dst, .unit)) |dst_u| {
        dst_u.stealth = .none;
        dst_u.reveal = @max(dst_u.reveal, q_reveal_dur);
    }
    addMarkerBuff(g, src, dst, mark_q_sonic, q_reveal_dur);
    g.emit(.{ .area = .{ .p = dpos.p, .dir = c.dirTo(c.posOf(g, src), dpos.p).angle(), .radius = 120, .a = &def.abilities[0], .src = src, .variant = 1 } });
    d.ent[1] = dst;
    d.f[1] = h.cd[0];
    d.f[2] = 0;
    d.f[0] = recast_win;
    h.cd[0] = 0;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = &ctx.h.kit.dyn;
    const pos = c.posOf(ctx.g, ctx.e);
    const team = c.teamOf(ctx.g, ctx.e);

    switch (ctx.slot) {
        0 => {
            if (d.f[0] <= 0) { // Q1: Sonic Wave
                const q1_dmg = 55.0 + 20.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + 0.40 * ctx.stats.ad;
                d.u[1] = ctx.spell.rank;
                d.ent[0] = c.fireBolt(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, q1_dmg, q_speed, q_range, q_width, false);
            } else { // Q2: Resonating Strike
                const target = d.ent[1];
                d.f[0] = 0;
                d.f[1] = 0;
                d.f[2] = 0;
                d.u[1] = ctx.spell.rank;
                if (ctx.g.aliveUnit(target) == null) {
                    d.ent[1] = .none;
                    return;
                }
                const tpos = c.posOf(ctx.g, target);
                if (c.effect.dashUnit(ctx.g, ctx.e, .{ .cursor = tpos, .range = q_recast_range, .speed = q_dash_speed, .wall_mode = .free })) {
                    d.u[0] = 1;
                    d.f[10] = 0.85;
                } else {
                    triggerQ2Impact(ctx.g, ctx.e, ctx.h, target);
                }
            }
        },
        1 => {
            if (d.f[3] <= 0) { // W1: Safeguard
                const wt = findWTarget(ctx.g, ctx.e, pos, ctx.cursor);
                if (wt.dash) {
                    _ = c.effect.dashUnit(ctx.g, ctx.e, .{
                        .cursor = wt.p,
                        .range = w_range,
                        .speed = w_dash_speed,
                        .wall_mode = .cross_if_landable,
                    });
                }
                const shield_amt = 40.0 * @as(f32, @floatFromInt(ctx.spell.rank)) + 0.80 * ctx.stats.ad;
                applyLeeShield(ctx.g, ctx.e, ctx.e, shield_amt, w_shield_dur);
                if (!wt.ally_hero.isNone()) applyLeeShield(ctx.g, ctx.e, wt.ally_hero, shield_amt, w_shield_dur);
                ctx.g.emit(.{ .area = .{ .p = wt.p, .dir = c.dirTo(pos, wt.p).angle(), .radius = 140, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });

                d.f[4] = ctx.h.cd[1];
                d.f[5] = 0;
                d.f[3] = recast_win;
                d.u[2] = ctx.spell.rank;
                ctx.h.cd[1] = 0;
            } else { // W2: Iron Will
                d.f[3] = 0;
                d.f[4] = 0;
                d.f[5] = 0;
                d.f[11] = w2_dur;
                const rk: f32 = @floatFromInt(ctx.spell.rank -| 1);
                const ls = 0.10 + 0.04 * rk;
                const ov = 0.05 + 0.02 * rk;
                if (ctx.g.w.get(ctx.e, .buffs)) |b| {
                    b.add(.{ .kind = .stats, .stats = .{ .lifesteal = ls, .omnivamp = ov }, .time = w2_dur });
                }
                const face = if (ctx.g.w.get(ctx.e, .pos)) |ps| ps.face else 0;
                ctx.g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = 120, .a = ctx.spell.def, .src = ctx.e, .variant = 2 } });
            }
        },
        2 => {
            if (d.f[6] <= 0) { // E1: Tempest
                const e_dmg = 70.0 + 45.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + 1.0 * ctx.stats.ad;
                const hits = c.effect.queryCircle(ctx.g, ctx.e, team, pos, e_radius, .{});
                for (hits.slice()) |dst| {
                    ctx.g.hit(.{ .src = ctx.e, .dst = dst, .amount = e_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style, .variant = 1 });
                    if (ctx.g.w.get(dst, .unit)) |tu| {
                        tu.stealth = .none;
                        tu.reveal = @max(tu.reveal, e_reveal_dur);
                    }
                    addMarkerBuff(ctx.g, ctx.e, dst, mark_e_tempest, recast_win);
                }
                const face = if (ctx.g.w.get(ctx.e, .pos)) |ps| ps.face else 0;
                ctx.g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = e_radius, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });
                if (hits.len > 0) {
                    d.f[9] = ctx.g.time;
                    d.f[7] = ctx.h.cd[2];
                    d.f[8] = 0;
                    d.f[6] = recast_win;
                    d.u[3] = ctx.spell.rank;
                    ctx.h.cd[2] = 0;
                }
            } else { // E2: Cripple
                const e1_time = d.f[9];
                d.f[6] = 0;
                d.f[7] = 0;
                d.f[8] = 0;
                const slow_amt = 0.20 + 0.10 * @as(f32, @floatFromInt(ctx.spell.rank -| 1));
                const nearby = c.effect.queryCircle(ctx.g, ctx.e, team, pos, e_cripple_radius, .{});
                for (nearby.slice()) |dst| {
                    const marked = hasMarkerBuff(ctx.g, ctx.e, dst, mark_e_tempest);
                    const hit_recently = if (ctx.g.w.get(dst, .health)) |dhp| dhp.last_src.eql(ctx.e) and dhp.last_hit >= e1_time - 0.05 else false;
                    if (!marked and !hit_recently) continue;
                    clearMarkerBuff(ctx.g, ctx.e, dst, mark_e_tempest);
                    _ = c.effect.applyCc(ctx.g, ctx.e, dst, .slow, e_slow_dur, slow_amt);
                    const dp = c.posOf(ctx.g, dst);
                    ctx.g.emit(.{ .area = .{ .p = dp, .dir = c.dirTo(pos, dp).angle(), .radius = 140, .a = ctx.spell.def, .src = ctx.e, .variant = 2 } });
                }
            }
        },
        3 => { // R: Dragon's Rage
            const tgt = findRTarget(ctx.g, ctx.e, ctx.cursor);
            if (tgt.isNone()) return;
            const tpos = c.posOf(ctx.g, tgt);
            const kick_dir = c.dirTo(pos, tpos);
            const r_dmg = 200.0 * @as(f32, @floatFromInt(ctx.spell.rank)) + 2.0 * ctx.stats.ad;

            ctx.g.hit(.{ .src = ctx.e, .dst = tgt, .amount = r_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = ctx.spell.def.style, .variant = 1 });
            _ = c.effect.applyCc(ctx.g, ctx.e, tgt, .stun, 0.25, 1.0);
            c.effect.displaceUnit(ctx.g, tgt, pos, r_kick_dist);
            if (ctx.g.w.get(tgt, .mover)) |tm| {
                if (tm.dash_t > 0) {
                    tm.dash_arc_h = 1.5;
                    addMarkerBuff(ctx.g, ctx.e, tgt, mark_r_flight, tm.dash_t);
                }
            }
            ctx.g.emit(.{ .area = .{ .p = tpos, .dir = kick_dir.angle(), .radius = 180, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });
            d.ent[2] = tgt;
            d.u[4] = ctx.spell.rank;
            resolveRKickCollisions(ctx.g, ctx.e, d);
        },
        else => {},
    }
}

pub fn tick(g: *Game, e: Entity, h: *Hero) void {
    const d = &h.kit.dyn;
    d.stacks.tick(dt);
    if (d.f[11] > 0) d.f[11] = @max(0.0, d.f[11] - dt);

    if (!d.ent[0].isNone() and g.w.get(d.ent[0], .proj) == null) d.ent[0] = .none;

    // R knockback collision detection in flight
    if (!d.ent[2].isNone()) {
        resolveRKickCollisions(g, e, d);
    }

    // Q2 arrival dash resolution
    if (d.u[0] == 1) {
        d.f[10] -= dt;
        const m = g.w.get(e, .mover).?;
        const target = d.ent[1];
        const close = if (g.aliveUnit(target) != null) c.posOf(g, e).dist(c.posOf(g, target)) <= 130.0 else true;
        if (m.dash_t <= 0 or close or d.f[10] <= 0) {
            triggerQ2Impact(g, e, h, target);
        }
    }

    // Q2 recast window expiry
    if (d.f[0] > 0 and h.cast.slot != 0) {
        d.f[0] -= dt;
        d.f[2] += dt;
        if (d.f[0] <= 0 or g.aliveUnit(d.ent[1]) == null) {
            if (!d.ent[1].isNone()) clearMarkerBuff(g, e, d.ent[1], mark_q_sonic);
            d.f[0] = 0;
            h.cd[0] = @max(0.0, d.f[1] - d.f[2]);
            d.f[1] = 0;
            d.f[2] = 0;
            d.ent[1] = .none;
        }
    }

    // W2 recast window expiry
    if (d.f[3] > 0 and h.cast.slot != 1) {
        d.f[3] -= dt;
        d.f[5] += dt;
        if (d.f[3] <= 0) {
            d.f[3] = 0;
            h.cd[1] = @max(0.0, d.f[4] - d.f[5]);
            d.f[4] = 0;
            d.f[5] = 0;
        }
    }

    // E2 recast window expiry
    if (d.f[6] > 0 and h.cast.slot != 2) {
        d.f[6] -= dt;
        d.f[8] += dt;
        if (d.f[6] <= 0) {
            d.f[6] = 0;
            h.cd[2] = @max(0.0, d.f[7] - d.f[8]);
            d.f[7] = 0;
            d.f[8] = 0;
        }
    }
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const g = ctx.g;
    const e = ctx.e;
    const tp = ctx.tp;
    const dist = ctx.dist;
    const d = &ctx.h.kit.dyn;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (ctx.slot) {
        0 => {
            if (d.f[0] > 0 and dist <= q_recast_range - 50.0) {
                g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
                return true;
            }
            if (d.f[0] <= 0 and dist <= q_range * 0.9) {
                g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(ctx.vel.mul(dist / q_speed)) } });
                return true;
            }
        },
        3 => if (dist <= r_range - 15.0 and (ctx.ehp.hp < ctx.ehp.max * 0.55 or my_hp.hp < my_hp.max * 0.45)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
            return true;
        },
        2 => if (dist <= e_radius * 0.9 or d.f[6] > 0) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = ctx.p } });
            return true;
        },
        1 => if (dist <= 450.0 and (my_hp.hp < my_hp.max * 0.85 or d.f[3] > 0)) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = ctx.p } });
            return true;
        },
        else => {},
    }
    return false;
}

test "Lee Sin Passive: Flurry grants 2 AS charges and bonus damage after casting" {
    const g = try c.testDuel(.leesin);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6540, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;
    const base_as = g.w.get(p, .stats).?.as_pct;

    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.15);

    try std.testing.expectEqual(@as(u8, 2), h.kit.dyn.stacks.count);
    try std.testing.expect(empoweredAttack(g, p, h));
    try std.testing.expect(g.w.get(p, .stats).?.as_pct >= base_as + 0.39);

    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .attack = foe });
    c.runSim(g, 1.5);
    g.command(p, .stop);

    try std.testing.expectEqual(@as(u8, 0), h.kit.dyn.stacks.count);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp0 - 120.0);
}

test "Lee Sin Q: Sonic Wave marks target and Resonating Strike dashes with missing-HP damage" {
    const g = try c.testDuel(.leesin);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6950, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;
    const fhp = g.w.get(foe, .health).?;
    fhp.hp = fhp.max * 0.6;
    const hp0 = fhp.hp;

    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6950, .y = 7000 } } });
    c.runSim(g, 0.65);

    try std.testing.expect(fhp.hp < hp0);
    try std.testing.expect(h.kit.dyn.f[0] > 1.8);
    try std.testing.expect(h.kit.dyn.ent[1].eql(foe));
    try std.testing.expect(hasMarkerBuff(g, p, foe, mark_q_sonic));
    try std.testing.expectEqual(@as(f32, 0), h.cd[0]);

    const hp_before_q2 = fhp.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6950, .y = 7000 } } });
    c.runSim(g, 0.55);

    try std.testing.expect(g.w.get(p, .pos).?.p.dist(g.w.get(foe, .pos).?.p) < 200.0);
    try std.testing.expect(fhp.hp < hp_before_q2);
    try std.testing.expect(!hasMarkerBuff(g, p, foe, mark_q_sonic));
    try std.testing.expect(h.cd[0] > 0);
}

test "Lee Sin W: Safeguard ward-hops and shields, Iron Will grants lifesteal and omnivamp" {
    const g = try c.testDuel(.leesin);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 7600, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;

    g.command(p, .{ .place_ward = .{ .x = 6850, .y = 7000 } });
    g.tick();

    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6850, .y = 7000 } } });
    c.runSim(g, 0.40);

    try std.testing.expect(g.w.get(p, .pos).?.p.x > 6750.0);
    try std.testing.expect(g.w.get(p, .health).?.shield > 150.0);
    try std.testing.expect(h.kit.dyn.f[3] > 2.0);
    try std.testing.expectEqual(@as(f32, 0), h.cd[1]);

    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6850, .y = 7000 } } });
    c.runSim(g, 0.10);

    try std.testing.expect(g.w.get(p, .stats).?.lifesteal >= 0.25);
    try std.testing.expect(g.w.get(p, .stats).?.omnivamp >= 0.12);
    try std.testing.expect(h.kit.dyn.f[11] > 3.5);
    try std.testing.expect(h.cd[1] > 0);
}

test "Lee Sin E: Tempest damages and reveals stealth, Cripple slows" {
    const g = try c.testDuel(.leesin);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6620, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;
    g.w.get(foe, .unit).?.stealth = .invisible;
    const hp0 = g.w.get(foe, .health).?.hp;

    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6620, .y = 7000 } } });
    c.runSim(g, 0.35);

    try std.testing.expect(g.w.get(foe, .health).?.hp < hp0);
    try std.testing.expectEqual(c.comp.Stealth.none, g.w.get(foe, .unit).?.stealth);
    try std.testing.expect(hasMarkerBuff(g, p, foe, mark_e_tempest));
    try std.testing.expect(h.kit.dyn.f[6] > 2.0);

    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6620, .y = 7000 } } });
    c.runSim(g, 0.25);

    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
    try std.testing.expect(!hasMarkerBuff(g, p, foe, mark_e_tempest));
    try std.testing.expect(h.cd[2] > 0);
}

test "Lee Sin R: Dragon's Rage kicks target, bowls collided enemy, and knocks up" {
    const g = try c.testDuel(.leesin);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    const foe2 = g.heroes[1][1];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    while (g.w.get(foe2, .hero).?.level < 18) g.giveXp(foe2, 1000);
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6580, .y = 7000 });
    g.teleport(foe2, .{ .x = 6850, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;
    const hp1_0 = g.w.get(foe, .health).?.hp;
    const hp2_0 = g.w.get(foe2, .health).?.hp;

    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6580, .y = 7000 } } });
    c.runSim(g, 0.35);

    try std.testing.expect(g.w.get(foe, .mover).?.dash_arc_h > 1.0);
    try std.testing.expect(hasMarkerBuff(g, p, foe, mark_r_flight));

    c.runSim(g, 0.40);

    try std.testing.expect(g.w.get(foe, .pos).?.p.x > 6900.0);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp1_0 - 250.0);
    try std.testing.expect(g.w.get(foe2, .health).?.hp < hp2_0 - 120.0);
    try std.testing.expect(g.w.get(foe2, .buffs).?.has(.knockup));
    try std.testing.expect(h.cd[3] > 0);
}
