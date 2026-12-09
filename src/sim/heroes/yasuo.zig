const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const std = c.std;

pub const def: data.HeroDef = .{
    .name = "亚索",
    .title = "疾风剑豪",
    .role = "战士 / 刺客",
    .lore = "御风而行的孤剑客，以随身之风化作利刃与障壁，在乱军中穿梭斩击。",
    .passive = .{
        "浪客之道",
        "暴击率翻倍（溢出的暴击率按每1%转化为0.5额外攻击力）。移动与突进积攒气流，满值受击时触发护盾。",
    },
    .base = .{
        .hp = 590,
        .mp = 100,
        .hp_regen = 6.5,
        .mp_regen = 0,
        .ad = 60,
        .armor = 30,
        .mr = 32,
        .attack_speed = 0.697,
        .ms = 345,
        .range = 175,
    },
    .per = .{
        .hp = 110,
        .hp_regen = 0.9,
        .ad = 3.0,
        .armor = 4.6,
        .mr = 2.05,
        .as_pct = 0.035,
    },
    .projectile_speed = 0,
    .visual_base = .ash,
    .resource = .flow,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .berserkers, .infinity_edge, .bloodthirster, .deaths_dance, .black_cleaver },
    .abilities = .{
        .{
            .name = "斩钢闪",
            .desc = "向前突刺造成物理伤害并积攒风暴层数（2层后化作击飞0.9秒的穿刺旋风）。冷却随额外攻速缩短；可在踏前斩途中施放圆形斩击。",
            .kind = .special,
            .style = .arc_slash,
            .cd = 4.0,
            .mana = 0,
            .dmg = 20,
            .dmg_per = 25,
            .ad = 1.05,
            .dtype = .physical,
            .range = 450,
            .radius = 75,
            .windup = 0.22,
            .recover = 0.08,
        },
        .{
            .name = "风之障壁",
            .desc = "在前方升起持续4秒的风墙，阻挡一切敌方飞行道具。",
            .kind = .special,
            .style = .wall_field,
            .cd = 25,
            .cd_per = 2,
            .mana = 0,
            .range = 400,
            .radius = 210,
            .windup = 0.05,
            .recover = 0.05,
        },
        .{
            .name = "踏前斩",
            .desc = "向目标敌人突进并造成魔法伤害，对同一目标有独立冷却。每次突进叠加伤害（最多2层）。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 0.5,
            .cd_per = 0.1,
            .mana = 0,
            .dmg = 70,
            .dmg_per = 15,
            .ad = 0.2,
            .ap = 0.6,
            .dtype = .magic,
            .range = 475,
            .radius = 260,
            .speed = 1100,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "狂风绝息斩",
            .desc = "闪烁至附近浮空敌方英雄身旁，延长1秒击飞并造成高额物理伤害，回满气流并在15秒内获得50%额外护甲穿透。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 70,
            .cd_per = 20,
            .mana = 0,
            .dmg = 200,
            .dmg_per = 150,
            .ad = 1.2,
            .dtype = .physical,
            .range = 1400,
            .radius = 400,
            .windup = 0.05,
            .recover = 0.15,
        },
    },
};

const q3_tornado_ability: data.Ability = .{
    .name = "斩钢闪·旋风",
    .desc = "释放穿刺旋风击飞沿途敌人。",
    .kind = .bolt,
    .style = .bolt_phys,
    .cd = 4.0,
    .mana = 0,
    .dtype = .physical,
    .range = 1150,
    .radius = 90,
    .speed = 1200,
    .pierce = true,
    .cc = .knockup,
    .cc_dur = 0.9,
};

const flow_max: f32 = 100.0;
const q_storm_dur: f32 = 6.0;
const e_stack_dur: f32 = 5.0;
const e_target_cd_base: f32 = 6.0;
const qe_radius: f32 = 260.0;
const wind_wall_half_width: f32 = 210.0;
const wind_wall_dur: f32 = 4.0;
const r_air_dur: f32 = 0.90;
const r_armor_pen_dur: f32 = 15.0;
const e_mark_val: f32 = 22.0;

pub fn manaCost(_: *const comp.Hero, _: u8) f32 {
    return 0;
}

pub fn canCastDuringDash(_: *const comp.Hero, slot: u8) bool {
    return slot == 0;
}

pub fn castWindup(h: *const comp.Hero, slot: u8) ?f32 {
    if (slot != 0) return null;
    const d = c.dynConst(h);
    if (d.u[1] == 1) return 0.04;
    return if (d.f[9] > 0) d.f[9] else null;
}

pub fn castVariant(h: *const comp.Hero, slot: u8) u8 {
    if (slot != 0) return 0;
    const d = c.dynConst(h);
    const qe = d.u[1] == 1;
    const storm = d.stacks.count >= 2;
    if (qe and storm) return 3;
    if (qe) return 2;
    if (storm) return 1;
    return 0;
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    s.crit *= 2.0;
    if (s.crit > 1.0) {
        s.ad += (s.crit - 1.0) * 50.0;
        s.crit = 1.0;
    }
    if (c.dynConst(h).f[2] > 0) {
        s.armor_pen = 1.0 - (1.0 - s.armor_pen) * 0.5;
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    d.stacks.tick(c.dt);
    d.u[4] = @intCast(@min(d.stacks.count, 2));

    if (d.f[1] > 0) d.f[1] = @max(0, d.f[1] - c.dt);
    if (d.f[2] > 0) d.f[2] = @max(0, d.f[2] - c.dt);

    for (0..4) |i| {
        if (d.f[4 + i] > 0) {
            d.f[4 + i] = @max(0, d.f[4 + i] - c.dt);
            if (d.f[4 + i] <= 0) d.ent[i] = .none;
        }
    }

    if (d.f[8] > 0) {
        d.f[8] = @max(0, d.f[8] - c.dt);
        if (d.f[8] <= 0) d.u[3] = 0;
    }

    const pos = c.posOf(g, e);
    if (h.cast.slot == 0 and h.cast.t > 0) {
        if (d.u[5] == 0) {
            d.u[5] = 1;
            const team = c.teamOf(g, e);
            if (d.u[1] == 1) {
                g.fx(pos, .{ .kind = .telegraph_ring, .dur = @max(0.12, h.cast.t + c.dt), .radius = qe_radius, .team = team, .color = def.abilities[0].color });
            } else if (d.stacks.count >= 2) {
                const dir = c.dirTo(pos, h.cast.at);
                g.fx(pos, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = q3_tornado_ability.range, .width = q3_tornado_ability.radius, .dir = dir.angle(), .to = pos.add(dir.mul(q3_tornado_ability.range)), .team = team, .color = def.abilities[0].color });
            } else {
                const dir = c.dirTo(pos, h.cast.at);
                g.fx(pos, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = def.abilities[0].range, .width = def.abilities[0].radius, .dir = dir.angle(), .to = pos.add(dir.mul(def.abilities[0].range)), .team = team, .color = def.abilities[0].color });
            }
        }
    } else {
        d.u[5] = 0;
    }

    if (d.f[10] > 0) {
        d.f[10] = @max(0, d.f[10] - c.dt);
        if (d.f[10] <= 0) resolveLastBreathSlam(g, e, h);
    }

    if (d.u[0] == 0) {
        d.u[0] = 1;
        d.pt[0] = pos;
    } else {
        const moved = pos.dist(d.pt[0]);
        d.pt[0] = pos;
        if (moved > 0 and moved < 600) {
            addFlow(h, moved * 0.025);
        }
    }
    h.mp = d.f[0];
}

pub fn onHurt(g: *Game, e: Entity, h: *comp.Hero, _: f32, dealt: f32, _: data.DamageType) void {
    const d = c.dyn(h);
    if (dealt <= 0 or d.f[0] < flow_max) return;
    d.f[0] = 0;
    h.mp = 0;
    const shield_amt = c.effect.levelLerp(h.level, 125.0, 674.0);
    c.effect.shieldUnit(g, e, shield_amt, 1.5);
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    const d = c.dyn(h);
    if (slot == 0) {
        const st = if (g.w.get(e, .stats)) |s| s.* else def.base;
        const t = std.math.clamp(st.as_pct / 1.11, 0.0, 1.0);
        const q_cd = 4.0 - (4.0 - 1.33) * t;
        h.cd[0] = q_cd;
        h.cd_max[0] = q_cd;
        d.f[9] = 0.26 - 0.12 * t;

        const dashing = if (g.w.get(e, .mover)) |m| m.dash_t > 0 else false;
        d.u[1] = if (dashing or d.f[1] > 0) 1 else 0;
        d.f[1] = 0;
        d.u[5] = 0;
    }
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    const pos = c.posOf(g, e);
    return switch (slot) {
        2 => !findDashTarget(g, e, h, pos, cursor, def.abilities[2].range).isNone(),
        3 => !findAirborneHero(g, e, pos, cursor, def.abilities[3].range).isNone(),
        else => true,
    };
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const a = ctx.spell.def;

    switch (ctx.slot) {
        0 => {
            const is_crit = ctx.stats.crit > 0 and g.prng.random().float(f32) < ctx.stats.crit;
            const q_dmg = if (is_crit) ctx.dmg * (1.80 + ctx.stats.crit_dmg) else ctx.dmg;
            const qe_active = d.u[1] == 1 or (if (g.w.get(e, .mover)) |m| m.dash_t > 0 else false);
            d.u[1] = 0;

            const is_tornado = d.stacks.count >= 2;
            const variant: u8 = if (qe_active and is_tornado) 3 else if (qe_active) 2 else if (is_tornado) 1 else 0;
            if (is_tornado) {
                _ = d.stacks.consume(2);
                if (qe_active) {
                    g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = qe_radius, .a = a, .src = e, .variant = variant } });
                    _ = strikeQCircle(g, e, pos, qe_radius, a, q_dmg, is_crit, .knockup, 0.9);
                } else {
                    const dir = c.dirTo(pos, ctx.cursor);
                    const rad = if (g.w.get(e, .unit)) |u| u.radius else 0;
                    _ = c.projectile.spawnLinear(g, .{
                        .src = e,
                        .team = team,
                        .start = pos.add(dir.mul(rad)),
                        .dir = dir,
                        .speed = 1200,
                        .range = 1150,
                        .width = 90,
                        .dmg = q_dmg,
                        .dtype = .physical,
                        .flags = .{ .ability = true, .crit = is_crit },
                        .pierce = true,
                        .ability = &q3_tornado_ability,
                        .color = a.color,
                        .size = 65,
                    });
                }
            } else if (qe_active) {
                g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = qe_radius, .a = a, .src = e, .variant = variant } });
                const hits = strikeQCircle(g, e, pos, qe_radius, a, q_dmg, is_crit, .none, 0);
                if (hits > 0) _ = d.stacks.add(2, q_storm_dur);
            } else {
                const dir = c.dirTo(pos, ctx.cursor);
                g.emit(.{ .area = .{ .p = pos.add(dir.mul(a.range * 0.5)), .dir = dir.angle(), .radius = 160, .a = a, .src = e, .variant = variant } });
                const list = c.effect.queryRect(g, e, team, pos, dir.angle(), a.range, a.radius, .{});
                const hits = strikeQList(g, e, list, a, q_dmg, is_crit, .none, 0);
                if (hits > 0) _ = d.stacks.add(2, q_storm_dur);
            }
            d.u[4] = @intCast(@min(d.stacks.count, 2));
        },
        1 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const center = pos.add(dir.mul(140.0));
            if (g.fields.spawnWindWall(e, team, center, dir.angle(), wind_wall_half_width, wind_wall_dur)) |idx| {
                g.fields.list[idx].slot = 1;
            }
            g.emit(.{ .area = .{ .p = center, .dir = dir.angle(), .radius = wind_wall_half_width, .a = a, .src = e } });
        },
        2 => {
            const tgt = findDashTarget(g, e, h, pos, ctx.cursor, a.range);
            if (tgt.isNone()) return;

            const rank_cd = @max(4.0, e_target_cd_base - 0.5 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)));
            markTargetCd(h, tgt, rank_cd);
            if (g.w.get(tgt, .buffs)) |bf| {
                bf.add(.{ .kind = .stats, .value = e_mark_val, .time = rank_cd, .dur = rank_cd, .src = e });
            }

            const tp = c.posOf(g, tgt);
            const dir = c.dirTo(pos, tp);
            const dash_dest = pos.add(dir.mul(a.range));
            _ = c.effect.dashUnit(g, e, .{
                .cursor = dash_dest,
                .range = a.range,
                .speed = a.speed,
                .min_dist = @min(a.range, tp.dist(pos) + 120.0),
                .wall_mode = .cross_if_landable,
            });
            d.f[1] = 0.25;

            const stack_mult = 1.0 + 0.25 * @as(f32, @floatFromInt(@min(d.u[3], 2)));
            g.hit(.{ .src = e, .dst = tgt, .amount = ctx.dmg * stack_mult, .dtype = .magic, .flags = .{ .ability = true }, .style = a.style });
            d.u[3] = @min(2, d.u[3] + 1);
            d.f[8] = e_stack_dur;
            addFlow(h, 5.0);
        },
        3 => {
            const tgt = findAirborneHero(g, e, pos, ctx.cursor, a.range);
            if (tgt.isNone()) return;
            const tp = c.posOf(g, tgt);
            const dir = c.dirTo(pos, tp);
            const blink_p = c.kits.clampPos(g, e, g.nav.snap(tp.add(dir.mul(75.0))));

            g.flash(pos, e, .blink);
            if (g.w.get(e, .pos)) |pcomp| {
                pcomp.p = blink_p;
                pcomp.prev = blink_p;
                pcomp.face = c.dirTo(blink_p, tp).angle();
            }
            if (g.w.get(e, .mover)) |m| c.movement.stop(m);
            g.flash(blink_p, e, .blink);

            const heroes = c.effect.queryCircle(g, e, team, tp, a.radius, .{ .heroes_only = true });
            for (heroes.slice()) |dst| {
                const airborne = if (g.w.get(dst, .buffs)) |b| b.has(.knockup) else false;
                if (!airborne and !dst.eql(tgt)) continue;
                _ = c.effect.applyCc(g, e, dst, .knockup, 1.05, 0);
            }

            const blink_dir = c.dirTo(blink_p, tp).angle();
            g.fx(tp, .{ .kind = .telegraph_ring, .dur = r_air_dur, .radius = a.radius, .team = team, .color = a.color });
            g.emit(.{ .area = .{ .p = tp, .dir = blink_dir, .radius = a.radius, .a = a, .src = e, .variant = 0 } });
            h.cast_lock = r_air_dur;
            d.f[10] = r_air_dur;
            d.f[11] = ctx.dmg;
            d.pt[1] = tp;

            d.f[0] = flow_max;
            h.mp = flow_max;
            d.f[2] = r_armor_pen_dur;
        },
        else => {},
    }
}

fn resolveLastBreathSlam(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const slam_dmg = d.f[11];
    d.f[11] = 0;
    if (slam_dmg <= 0) return;

    const a = &def.abilities[3];
    const tp = d.pt[1];
    const team = c.teamOf(g, e);
    const face = if (g.w.get(e, .pos)) |p| p.face else 0;
    const heroes = c.effect.queryCircle(g, e, team, tp, a.radius, .{ .heroes_only = true });
    for (heroes.slice()) |dst| {
        const airborne = if (g.w.get(dst, .buffs)) |b| b.has(.knockup) else false;
        if (!airborne) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = slam_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = a.style });
    }
    g.emit(.{ .area = .{ .p = tp, .dir = face, .radius = a.radius, .a = a, .src = e, .variant = 1 } });
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const g = ctx.g;
    const e = ctx.e;
    const p = ctx.p;
    const a = ctx.a;
    const tp = ctx.tp;
    const dist = ctx.dist;
    const d = c.dynConst(ctx.h);
    switch (ctx.slot) {
        3 => {
            const kb = findAirborneHero(g, e, p, tp, a.range);
            if (!kb.isNone()) {
                g.command(e, .{ .cast = .{ .slot = 3, .at = c.posOf(g, kb) } });
                return true;
            }
        },
        1 => {
            if (dist <= 850 and hasRangedThreat(g, e, p)) {
                g.command(e, .{ .cast = .{ .slot = 1, .at = tp } });
                return true;
            }
        },
        2 => {
            if (dist > ctx.st.range + 40 and dist <= a.range + 140) {
                const dtgt = findDashTarget(g, e, ctx.h, p, tp, a.range);
                if (!dtgt.isNone()) {
                    g.command(e, .{ .cast = .{ .slot = 2, .at = c.posOf(g, dtgt) } });
                    return true;
                }
            }
        },
        0 => {
            if (d.stacks.count >= 2) {
                if (dist <= 1050) {
                    g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(ctx.vel.mul(0.25)) } });
                    return true;
                }
            } else {
                const dashing = if (g.w.get(e, .mover)) |m| m.dash_t > 0 else false;
                const reach = if (dashing) qe_radius * 0.92 else a.range * 0.92;
                if (dist <= reach) {
                    g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(ctx.vel.mul(0.15)) } });
                    return true;
                }
            }
        },
        else => {},
    }
    return false;
}

fn addFlow(h: *comp.Hero, amt: f32) void {
    const d = c.dyn(h);
    d.f[0] = @min(flow_max, d.f[0] + amt);
    h.mp = d.f[0];
}

fn strikeQList(g: *Game, src: Entity, list: c.effect.TargetList, a: *const data.Ability, dmg: f32, is_crit: bool, cc: data.Cc, cc_dur: f32) u8 {
    var count: u8 = 0;
    for (list.slice()) |dst| {
        if (c.kits.realmIsolated(g, src, dst)) continue;
        g.hit(.{ .src = src, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true, .crit = is_crit }, .style = a.style });
        if (cc != .none and cc_dur > 0) _ = c.effect.applyCc(g, src, dst, cc, cc_dur, 0);
        count += 1;
    }
    return count;
}

fn strikeQCircle(g: *Game, src: Entity, center: Vec2, radius: f32, a: *const data.Ability, dmg: f32, is_crit: bool, cc: data.Cc, cc_dur: f32) u8 {
    return strikeQList(g, src, c.effect.queryCircle(g, src, c.teamOf(g, src), center, radius, .{}), a, dmg, is_crit, cc, cc_dur);
}

fn hasTargetCd(h: *const comp.Hero, tgt: Entity) bool {
    const d = c.dynConst(h);
    for (0..4) |i| {
        if (d.f[4 + i] > 0 and d.ent[i].eql(tgt)) return true;
    }
    return false;
}

fn markTargetCd(h: *comp.Hero, tgt: Entity, dur: f32) void {
    const d = c.dyn(h);
    for (0..4) |i| {
        if (d.ent[i].eql(tgt) or d.f[4 + i] <= 0) {
            d.ent[i] = tgt;
            d.f[4 + i] = dur;
            return;
        }
    }
    const slot = d.u[2] % 4;
    d.u[2] = d.u[2] +% 1;
    d.ent[slot] = tgt;
    d.f[4 + slot] = dur;
}

fn findDashTarget(g: *Game, e: Entity, h: *const comp.Hero, pos: Vec2, cursor: ?Vec2, max_range: f32) Entity {
    const team = c.teamOf(g, e);
    var best: Entity = .none;
    var best_score: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.targetable(r.e, team)) continue;
        if (c.kits.realmIsolated(g, e, r.e) or hasTargetCd(h, r.e)) continue;
        const ep = r.get(.pos).p;
        if (ep.dist(pos) > max_range + u.radius) continue;
        const score = if (cursor) |cur| ep.dist(cur) else ep.dist(pos);
        if (score < best_score) {
            best_score = score;
            best = r.e;
        }
    }
    return best;
}

fn findAirborneHero(g: *Game, e: Entity, pos: Vec2, cursor: ?Vec2, range: f32) Entity {
    const team = c.teamOf(g, e);
    const list = c.effect.queryCircle(g, e, team, pos, range, .{ .heroes_only = true });
    var best: Entity = .none;
    var best_score: f32 = std.math.floatMax(f32);
    for (list.slice()) |dst| {
        const b = g.w.get(dst, .buffs) orelse continue;
        if (!b.has(.knockup)) continue;
        const dp = c.posOf(g, dst);
        const score = if (cursor) |cur| dp.dist(cur) else dp.dist(pos);
        if (score < best_score) {
            best_score = score;
            best = dst;
        }
    }
    return best;
}

fn hasRangedThreat(g: *Game, e: Entity, pos: Vec2) bool {
    const team = c.teamOf(g, e);
    var pq = g.w.query(&.{ .proj, .pos });
    while (pq.next()) |r| {
        const pr = r.get(.proj);
        if (pr.team == team or !pr.blockable) continue;
        if (r.get(.pos).p.dist(pos) <= 550) return true;
    }
    const heroes = c.effect.queryCircle(g, e, team, pos, 850, .{ .heroes_only = true });
    for (heroes.slice()) |dst| {
        if (g.w.get(dst, .stats)) |est| {
            if (est.range > 260) return true;
        }
    }
    return false;
}

test "yasuo kit" {
    const g = try c.testDuel(.yasuo);
    defer g.destroy();
    const p = g.player;
    const pos = c.posOf(g, p);
    const enemy = g.heroes[1][0];
    g.teleport(enemy, pos.add(.{ .x = 260, .y = 0 }));

    // W Wind Wall spawns on field slot 1
    g.command(p, .{ .cast = .{ .slot = 1, .at = pos.add(.{ .x = 260, .y = 0 }) } });
    c.runSim(g, 0.2);
    var saw_wall_slot1 = false;
    for (g.fields.list) |f| {
        if (f.kind == .block_proj and f.owner.eql(p) and f.slot == 1) saw_wall_slot1 = true;
    }
    try std.testing.expect(saw_wall_slot1);

    // E dashes through enemy, applies target-cooldown marker buff, then E-Q emits telegraph_ring
    g.command(p, .{ .cast = .{ .slot = 2, .at = pos.add(.{ .x = 260, .y = 0 }) } });
    c.runSim(g, 0.05);
    var saw_e_mark = false;
    if (g.w.get(enemy, .buffs)) |bf| {
        for (bf.list) |bx| if (bx.kind == .stats and @abs(bx.value - e_mark_val) < 0.02) {
            saw_e_mark = true;
        };
    }
    try std.testing.expect(saw_e_mark);

    g.command(p, .{ .cast = .{ .slot = 0, .at = pos.add(.{ .x = 260, .y = 0 }) } });
    c.runSim(g, c.dt * 2);
    var saw_eq_ring = false;
    var fq0 = g.w.query(&.{ .fx });
    while (fq0.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring) {
        saw_eq_ring = true;
    };
    try std.testing.expect(saw_eq_ring);
    c.runSim(g, 0.5);

    const h = g.w.get(p, .hero).?;
    try std.testing.expect(c.dynConst(h).stacks.count >= 1);

    // Q2 emits telegraph_rect and reaches 2 Gathering Storm stacks
    h.cd[0] = 0;
    const ep = c.posOf(g, enemy);
    g.command(p, .{ .cast = .{ .slot = 0, .at = ep } });
    c.runSim(g, c.dt * 2);
    var saw_q_rect = false;
    var fq1 = g.w.query(&.{ .fx });
    while (fq1.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect) {
        saw_q_rect = true;
    };
    try std.testing.expect(saw_q_rect);
    c.runSim(g, 0.5);
    try std.testing.expectEqual(@as(u16, 2), c.dynConst(h).stacks.count);
    try std.testing.expectEqual(@as(u8, 2), c.dynConst(h).u[4]);

    // Q3 fires tornado and knocks up enemy, enabling R mid-air suspension + slam detonation
    h.cd[0] = 0;
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, enemy) } });
    c.runSim(g, 0.6);
    try std.testing.expect(g.w.get(enemy, .buffs).?.has(.knockup));

    const hp_before_r = g.w.get(enemy, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, enemy) } });
    c.runSim(g, 0.2);
    try std.testing.expect(c.dynConst(h).f[10] > 0);
    try std.testing.expect(c.dynConst(h).f[2] > 0);
    try std.testing.expectEqual(flow_max, c.dynConst(h).f[0]);
    var saw_r_ring = false;
    var fq2 = g.w.query(&.{ .fx });
    while (fq2.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == def.abilities[3].radius) {
        saw_r_ring = true;
    };
    try std.testing.expect(saw_r_ring);

    c.runSim(g, 0.9);
    try std.testing.expectEqual(@as(f32, 0), c.dynConst(h).f[10]);
    try std.testing.expect(g.w.get(enemy, .health).?.hp < hp_before_r);
}
