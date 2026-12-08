//! Corki (The Daring Bombardier): hextech true-damage autos, delayed revealing mortar, burning dash, shredding cone, 7-charge missile bank.
const c = @import("common.zig");
const std = c.std;
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const q_radius: f32 = 275;
const q_delay: f32 = 0.45;
const q_reveal_dur: f32 = 6.0;
const q_reveal_mark_val: f32 = 10.0;
const q_arc_h: f32 = 2.6;
const w_zone_radius: f32 = 130;
const w_zone_dur: f32 = 2.5;
const w_tick_interval: f32 = 0.5;
const w_zone_fracs = [_]f32{ 0.18, 0.50, 0.82 };
const e_dur: f32 = 4.0;
const e_tick_interval: f32 = 0.25;
const e_half_angle: f32 = 0.45;
const e_shred_dur: f32 = 2.0;
const r_max_charges: u8 = 7;
const r_big_explode: f32 = 300.0;

pub const def: data.HeroDef = .{
    .name = "库奇",
    .title = "英勇投弹手",
    .role = "射手",
    .lore = "驾驭海克斯武装飞行器的神射手，擅长以燃烧弹幕与磷光炮火撕裂前排。",
    .passive = .{
        "海克斯武装",
        "普攻额外造成 20% 攻击力的真实伤害，每次命中缩短 R 导弹充能冷却时间。",
    },
    .base = .{
        .hp = 610,
        .mp = 350,
        .hp_regen = 1.1,
        .mp_regen = 1.5,
        .ad = 52,
        .armor = 28,
        .mr = 30,
        .attack_speed = 0.644,
        .ms = 325,
        .range = 550,
    },
    .per = .{
        .hp = 103,
        .mp = 40,
        .hp_regen = 0.12,
        .mp_regen = 0.12,
        .ad = 2.5,
        .armor = 4.5,
        .mr = 1.3,
        .as_pct = 0.023,
    },
    .projectile_speed = 2000,
    .visual_base = .pyre,
    .resource = .mana,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .trinity_force, .berserkers, .infinity_edge, .bloodthirster, .eclipse, .bastionbreaker },
    .abilities = .{
        .{
            .name = "磷光炸弹",
            .desc = "向目标区域投掷炸弹，0.45 秒后爆炸造成魔法伤害并暴露命中敌人 6 秒。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 9,
            .cd_per = 0.5,
            .mana = 60,
            .dmg = 60,
            .dmg_per = 45,
            .ap = 1.0,
            .dtype = .magic,
            .range = 825,
            .radius = q_radius,
            .delay = q_delay,
            .windup = 0.25,
            .recover = 0.1,
        },
        .{
            .name = "瓦尔基里俯冲",
            .desc = "向目标方向冲锋并在路径上留下燃烧区域，持续造成魔法伤害。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 20,
            .cd_per = 2,
            .mana = 80,
            .dmg = 30,
            .dmg_per = 15,
            .ap = 0.3,
            .dtype = .magic,
            .range = 600,
            .radius = w_zone_radius,
            .speed = 1100,
            .windup = 0,
            .recover = 0.05,
        },
        .{
            .name = "格林机枪",
            .desc = "持续朝面朝方向扫射 4 秒，每 0.25 秒造成物理与魔法混合伤害并削减敌方双抗。",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 12,
            .cd_per = 0,
            .mana = 50,
            .dmg = 5,
            .dmg_per = 3.125,
            .dtype = .physical,
            .range = 690,
            .radius = e_half_angle,
            .windup = 0.1,
            .recover = 0.05,
        },
        .{
            .name = "火箭轰击",
            .desc = "最多储存 7 发导弹，每第 3 发为超级导弹，造成双倍伤害且射程与爆炸范围更大。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 2,
            .cd_per = 0,
            .mana = 35,
            .dmg = 90,
            .dmg_per = 80,
            .dtype = .magic,
            .range = 1300,
            .radius = 40,
            .speed = 2000,
            .explode = 150,
            .windup = 0.175,
            .recover = 0.05,
        },
    },
};

fn bonusAd(h: *const comp.Hero, st: data.Stats) f32 {
    const base_ad = def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1));
    return @max(0.0, st.ad - base_ad);
}

fn rRechargeTime(rank: u8) f32 {
    const r: f32 = @floatFromInt(@max(1, rank) - 1);
    return 20.0 - 2.0 * r;
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    const r: f32 = @floatFromInt(if (slot < 4 and h.rank[slot] > 0) h.rank[slot] - 1 else 0);
    return switch (slot) {
        0 => 60.0 + 5.0 * r,
        1 => 80.0 + 5.0 * r,
        2 => 50.0 + 5.0 * r,
        3 => 35.0,
        else => 0,
    };
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    _ = g;
    _ = e;
    _ = h;
    _ = target;
    return .{ .true_frac = 0.20 };
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (!flags.basic or flags.proc) return;
    if (!tu.kind.structure()) {
        if (g.w.get(src, .attack)) |at| {
            if (at.proj_speed > 0) {
                const st = g.w.get(src, .stats).?;
                const bonus_true = st.ad * 0.20;
                if (bonus_true > 0) {
                    g.hit(.{ .src = src, .dst = dst, .amount = bonus_true, .dtype = .true_damage, .flags = .{ .basic = true, .proc = true } });
                }
            }
        }
    }
    const ch = &h.spell.charges[3];
    if (h.rank[3] > 0 and ch.max > 1 and ch.charges < ch.max) {
        const refund: f32 = if (tu.kind == .hero) 4.0 else 2.0;
        ch.timer -= refund;
        while (ch.timer <= 0 and ch.charges < ch.max) {
            ch.charges += 1;
            ch.timer = if (ch.charges < ch.max) ch.timer + ch.recharge else 0;
        }
    }
}

fn applyRevealMark(g: *Game, src: Entity, dst: Entity, dur: f32) void {
    const b = g.w.get(dst, .buffs) orelse return;
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and @abs(x.value - q_reveal_mark_val) < 0.02) {
            x.time = @max(x.time, dur);
            return;
        }
    }
    b.add(.{
        .kind = .stats,
        .value = q_reveal_mark_val,
        .time = dur,
        .src = src,
    });
}

fn resolveQ(g: *Game, e: Entity, p: Vec2, dmg: f32) void {
    const team = c.teamOf(g, e);
    const a = &def.abilities[0];
    g.emit(.{ .area = .{ .p = p, .dir = 0, .radius = q_radius, .a = a, .src = e } });
    const targets = c.effect.queryCircle(g, e, team, p, q_radius, .{});
    for (targets.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = a.style });
        if (g.w.get(dst, .unit)) |du| du.reveal = @max(du.reveal, q_reveal_dur);
        applyRevealMark(g, e, dst, q_reveal_dur);
    }
}

fn spawnWZone(g: *Game, e: Entity, team: u8, zp: Vec2, dir: f32, tick_dmg: f32) void {
    const a = &def.abilities[1];
    if (g.fields.spawnGroundZone(e, team, zp, w_zone_radius, w_zone_dur, w_tick_interval, tick_dmg, .magic)) |idx| {
        g.fields.list[idx].slot = 1;
    }
    g.emit(.{ .area = .{ .p = zp, .dir = dir, .radius = w_zone_radius, .a = a, .src = e } });
}

fn stepWDash(g: *Game, e: Entity, h: *comp.Hero) void {
    if (h.kit.dyn.f[4] <= 0) return;
    h.kit.dyn.f[5] += c.dt;
    const prog = std.math.clamp(h.kit.dyn.f[5] / h.kit.dyn.f[4], 0.0, 1.0);
    const team = c.teamOf(g, e);
    const dir = h.kit.dyn.pt[3].sub(h.kit.dyn.pt[2]).angle();
    while (h.kit.dyn.u[1] < w_zone_fracs.len and prog >= w_zone_fracs[h.kit.dyn.u[1]]) {
        const zp = h.kit.dyn.pt[2].lerp(h.kit.dyn.pt[3], w_zone_fracs[h.kit.dyn.u[1]]);
        spawnWZone(g, e, team, zp, dir, h.kit.dyn.f[6]);
        h.kit.dyn.u[1] += 1;
    }
    const dash_active = if (g.w.get(e, .mover)) |m| m.dash_t > 0 else false;
    if (prog >= 1.0 or !dash_active) {
        h.kit.dyn.f[4] = 0;
        h.kit.dyn.f[5] = 0;
    }
}

fn stepBigOneVfx(g: *Game, e: Entity, h: *comp.Hero) void {
    const proj_e = h.kit.dyn.ent[1];
    if (proj_e.isNone()) return;
    if (g.w.get(proj_e, .proj) != null) {
        if (g.w.get(proj_e, .pos)) |pp| h.kit.dyn.pt[1] = pp.p;
        return;
    }
    const dir = h.kit.dyn.f[7];
    var impact_p = h.kit.dyn.pt[1].add(Vec2.fromAngle(dir).mul(2000.0 * c.dt));
    const team = c.teamOf(g, e);
    var best_d: f32 = std.math.floatMax(f32);
    var uq = g.w.query(&.{ .unit, .pos, .health });
    while (uq.next()) |ur| {
        const u = ur.get(.unit);
        if (u.kind.structure() or !g.targetable(ur.e, team)) continue;
        const hp = ur.get(.health);
        if (hp.last_hit < g.time - c.dt * 1.5) continue;
        const dp = ur.get(.pos).p;
        const d = dp.dist(impact_p);
        if (d <= r_big_explode + u.radius + 80.0 and d < best_d) {
            best_d = d;
            impact_p = dp;
        }
    }
    g.emit(.{ .area = .{ .p = impact_p, .dir = dir, .radius = r_big_explode, .a = &def.abilities[3], .src = e, .variant = 1 } });
    h.kit.dyn.ent[1] = .none;
}

fn applyShred(g: *Game, src: Entity, dst: Entity, per_stack: f32) void {
    const b = g.w.get(dst, .buffs) orelse return;
    const max_shred = per_stack * 4.0;
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.stats.armor < 0) {
            const next = @min(max_shred, -x.stats.armor + per_stack);
            x.stats.armor = -next;
            x.stats.mr = -next;
            x.time = e_shred_dur;
            return;
        }
    }
    b.add(.{
        .kind = .stats,
        .stats = .{ .armor = -per_stack, .mr = -per_stack },
        .time = e_shred_dur,
        .src = src,
    });
}

fn tickGatling(g: *Game, e: Entity, h: *comp.Hero) void {
    const pos = g.w.get(e, .pos) orelse return;
    const u = g.aliveUnit(e) orelse return;
    const st = g.w.get(e, .stats).?.*;
    const rank = @max(1, h.kit.dyn.u[2]);
    const rk: f32 = @floatFromInt(rank - 1);
    const tick_dmg = 5.0 + 3.125 * rk + 0.15 * bonusAd(h, st);
    const shred = 3.0 + 0.5 * rk;
    const a = &def.abilities[2];
    const targets = c.effect.queryCone(g, e, u.team, pos.p, pos.face, a.range, e_half_angle, .{});
    g.emit(.{ .area = .{ .p = pos.p, .dir = pos.face, .radius = a.range, .a = a, .src = e } });
    for (targets.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = tick_dmg * 0.5, .dtype = .physical, .flags = .{ .ability = true }, .style = .bolt_phys });
        g.hit(.{ .src = e, .dst = dst, .amount = tick_dmg * 0.5, .dtype = .magic, .flags = .{ .ability = true }, .style = .bolt_magic });
        applyShred(g, e, dst, shred);
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    if (h.rank[3] > 0) {
        const recharge = rRechargeTime(h.rank[3]);
        if (h.spell.charges[3].max <= 1) {
            c.spellbook.initCharges(h, 3, r_max_charges, recharge, r_max_charges);
        } else {
            h.spell.charges[3].recharge = recharge;
        }
    }

    if (g.aliveUnit(e) == null) {
        h.kit.dyn.f[2] = 0;
        h.kit.dyn.f[3] = 0;
        h.kit.dyn.f[4] = 0;
        h.kit.dyn.f[5] = 0;
        h.kit.dyn.u[1] = 0;
        h.kit.dyn.ent[1] = .none;
        return;
    }

    stepWDash(g, e, h);
    stepBigOneVfx(g, e, h);

    if (h.kit.dyn.f[0] > 0) {
        h.kit.dyn.f[0] -= c.dt;
        if (h.kit.dyn.f[0] <= 0) {
            resolveQ(g, e, h.kit.dyn.pt[0], h.kit.dyn.f[1]);
            h.kit.dyn.f[0] = 0;
            h.kit.dyn.f[1] = 0;
        }
    }

    if (h.kit.dyn.f[2] > 0) {
        h.kit.dyn.f[2] -= c.dt;
        h.kit.dyn.f[3] += c.dt;
        if (h.kit.dyn.f[3] >= e_tick_interval) {
            h.kit.dyn.f[3] -= e_tick_interval;
            tickGatling(g, e, h);
        }
        if (h.kit.dyn.f[2] <= 0) {
            h.kit.dyn.f[2] = 0;
            h.kit.dyn.f[3] = 0;
        }
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const rank = @max(1, ctx.spell.rank);
    const rk: f32 = @floatFromInt(rank - 1);
    const b_ad = bonusAd(h, ctx.stats);

    switch (ctx.slot) {
        0 => {
            if (h.kit.dyn.f[0] > 0) resolveQ(g, e, h.kit.dyn.pt[0], h.kit.dyn.f[1]);
            const to = ctx.cursor.sub(pos);
            const dist = @min(to.len(), def.abilities[0].range);
            const target_p = pos.add(to.norm().mul(dist));
            const q_dmg = 60.0 + 45.0 * rk + 1.25 * b_ad + 1.0 * ctx.stats.ap;
            h.kit.dyn.pt[0] = target_p;
            h.kit.dyn.f[0] = q_delay;
            h.kit.dyn.f[1] = q_dmg;
            h.kit.dyn.u[0] = rank;
            g.fx(target_p, .{ .kind = .telegraph_ring, .dur = q_delay, .radius = q_radius, .team = team, .color = ctx.spell.def.color });
            const dist_p = target_p.dist(pos);
            if (dist_p > 15.0) {
                _ = c.projectile.spawnLinear(g, .{
                    .src = e,
                    .team = team,
                    .start = pos,
                    .dir = target_p.sub(pos).norm(),
                    .speed = dist_p / q_delay,
                    .range = dist_p,
                    .width = 30,
                    .dmg = 0,
                    .dtype = .magic,
                    .ability = ctx.spell.def,
                    .color = ctx.spell.def.color,
                    .size = 42,
                    .blockable = false,
                    .reflectable = false,
                    .arc_h = q_arc_h,
                    .no_collide = true,
                    .vfx_variant = 0,
                });
            }
        },
        1 => {
            const start = pos;
            if (!c.effect.dashUnit(g, e, .{ .cursor = ctx.cursor, .range = 600, .speed = 1100, .wall_mode = .cross_if_landable })) return;
            const m = g.w.get(e, .mover) orelse return;
            const end = start.add(m.dash_vel.mul(m.dash_t));
            const tick_dmg = 30.0 + 15.0 * rk + 0.40 * b_ad + 0.30 * ctx.stats.ap;
            h.kit.dyn.pt[2] = start;
            h.kit.dyn.pt[3] = end;
            h.kit.dyn.f[4] = @max(m.dash_t, c.dt);
            h.kit.dyn.f[5] = 0;
            h.kit.dyn.f[6] = tick_dmg;
            h.kit.dyn.u[1] = 0;
            stepWDash(g, e, h);
        },
        2 => {
            h.kit.dyn.u[2] = rank;
            h.kit.dyn.f[2] = e_dur;
            h.kit.dyn.f[3] = 0;
            tickGatling(g, e, h);
        },
        3 => {
            const recharge = rRechargeTime(rank);
            if (h.spell.charges[3].max <= 1) {
                c.spellbook.initCharges(h, 3, r_max_charges, recharge, r_max_charges - 1);
            }
            h.kit.dyn.u[3] += 1;
            const is_big = h.kit.dyn.u[3] >= 3;
            if (is_big) h.kit.dyn.u[3] = 0;

            const base_dmg = 90.0 + 80.0 * rk + 0.85 * b_ad;
            const mult: f32 = if (is_big) 2.0 else 1.0;
            const r_range: f32 = if (is_big) 1500.0 else 1300.0;
            const r_explode: f32 = if (is_big) r_big_explode else 150.0;
            const r_width: f32 = if (is_big) 55.0 else 40.0;
            const r_size: f32 = if (is_big) 56.0 else 40.0;
            const u = g.w.get(e, .unit);
            const rad: f32 = if (u) |unit| unit.radius else 0;
            const dir = c.dirTo(pos, ctx.cursor);
            const start = pos.add(dir.mul(rad));
            const proj_e = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = team,
                .start = start,
                .dir = dir,
                .speed = 2000,
                .range = r_range,
                .width = r_width,
                .dmg = base_dmg * mult,
                .dtype = .magic,
                .pierce = false,
                .explode = r_explode,
                .ability = ctx.spell.def,
                .color = ctx.spell.def.color,
                .size = r_size,
                .vfx_variant = if (is_big) 1 else 0,
            });
            if (is_big) {
                h.kit.dyn.ent[1] = proj_e;
                h.kit.dyn.pt[1] = start;
                h.kit.dyn.f[7] = dir.angle();
            }
        },
        else => {},
    }
}

pub fn aiCombo(
    g: *Game,
    e: Entity,
    h: *comp.Hero,
    st: *data.Stats,
    p: Vec2,
    slot: u8,
    a: *const data.Ability,
    tp: Vec2,
    vel: Vec2,
    dist: f32,
    ehp: *const comp.Health,
) bool {
    _ = h;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        0 => if (dist <= a.range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.35)) } });
            return true;
        },
        1 => if (my_hp.hp < my_hp.max * 0.35) {
            const away = p.add(c.dirTo(tp, p).mul(a.range));
            g.command(e, .{ .cast = .{ .slot = 1, .at = away } });
            return true;
        } else if (dist > st.range + 120 and dist <= a.range + st.range * 0.7 and ehp.hp < ehp.max * 0.35 and my_hp.hp > my_hp.max * 0.6) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp } });
            return true;
        },
        2 => if (dist <= a.range * 0.9) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            return true;
        },
        3 => if (dist <= a.range * 0.95) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp.add(vel.mul(0.25)) } });
            return true;
        },
        else => {},
    }
    return false;
}

test "corki kit: passive true damage, Q reveal, W ground zone, E shred, R 7 charges and Big One" {
    if (comptime !@hasField(data.HeroKind, "corki")) return;
    const g = try c.testDuel(@field(data.HeroKind, "corki"));
    defer g.destroy();

    const enemy = g.heroes[1][0];
    while (g.w.get(enemy, .hero).?.level < 18) g.giveXp(enemy, 1000);
    g.teleport(enemy, .{ .x = 6700, .y = 7000 });
    g.tick();

    const hp0 = g.w.get(enemy, .health).?.hp;
    g.command(g.player, .{ .attack = enemy });
    c.runSim(g, 1.0);
    try std.testing.expect(g.w.get(enemy, .health).?.hp < hp0);

    // Q telegraph ring + arcing bomb + delayed mortar + reveal mark
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.30);
    var saw_q_telegraph = false;
    var fq = g.w.query(&.{ .fx });
    while (fq.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_ring) saw_q_telegraph = true;
    }
    try std.testing.expect(saw_q_telegraph);
    var saw_q_arc = false;
    var pq = g.w.query(&.{ .proj });
    while (pq.next()) |pr| {
        if (pr.get(.proj).src.eql(g.player) and pr.get(.proj).arc_h > 0) saw_q_arc = true;
    }
    try std.testing.expect(saw_q_arc);

    c.runSim(g, 0.6);
    try std.testing.expect(g.w.get(enemy, .unit).?.reveal > 0);
    var saw_reveal_mark = false;
    for (g.w.get(enemy, .buffs).?.list) |bx| {
        if (bx.kind == .stats and bx.src.eql(g.player) and @abs(bx.value - q_reveal_mark_val) < 0.02) {
            saw_reveal_mark = true;
        }
    }
    try std.testing.expect(saw_reveal_mark);

    // E armor/MR shred
    const armor0 = g.w.get(enemy, .stats).?.armor;
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.8);
    try std.testing.expect(g.w.get(enemy, .stats).?.armor < armor0);

    // W dash leaves progressive slot-1 ground zones
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = .{ .x = 7300, .y = 7000 } } });
    c.runSim(g, 0.7);
    var w_zones: u8 = 0;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.owner.eql(g.player) and f.slot == 1) w_zones += 1;
    }
    try std.testing.expectEqual(@as(u8, 3), w_zones);

    // R 7-charge missile bank and Big One on 3rd shot
    const ph = g.w.get(g.player, .hero).?;
    try std.testing.expectEqual(@as(u8, 7), ph.spell.charges[3].max);
    g.teleport(enemy, .{ .x = 7900, .y = 7000 });
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = .{ .x = 7900, .y = 7000 } } });
    c.runSim(g, 2.1);
    try std.testing.expect(ph.spell.charges[3].charges < 7);
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = .{ .x = 7900, .y = 7000 } } });
    c.runSim(g, 2.1);
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = .{ .x = 7900, .y = 7000 } } });
    c.runSim(g, 0.22);
    var saw_big_one = false;
    var pq3 = g.w.query(&.{ .proj });
    while (pq3.next()) |pr| {
        if (pr.get(.proj).src.eql(g.player) and pr.get(.proj).vfx_variant == 1) saw_big_one = true;
    }
    try std.testing.expect(saw_big_one);
    c.runSim(g, 0.6);
    try std.testing.expect(ph.kit.dyn.ent[1].isNone());
}
