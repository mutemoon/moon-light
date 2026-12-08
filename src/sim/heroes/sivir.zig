//! Sivir (希维尔) — 战争女神：轻装上阵、回旋之刃、弹射、法术护盾、狩猎。
const c = @import("common.zig");
const std = c.std;
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const f_passive_ms_t: usize = 0;
const f_w_t: usize = 1;
const f_e_t: usize = 2;
const f_r_t: usize = 3;
const f_w_dmg: usize = 4;

const u_w_rank: usize = 0;
const u_e_armed: usize = 1;
const u_e_rank: usize = 2;
const u_r_rank: usize = 3;
const u_w_bounces: usize = 4;
const u_w_crit: usize = 5;

const passive_dur: f32 = 1.5;
const w_dur: f32 = 4.0;
const w_bounce_range: f32 = 500.0;
const w_max_bounces: usize = 6;
const e_dur: f32 = 1.5;
const r_dur: f32 = 8.0;
const r_aura_range: f32 = 1000.0;
const r_cd_refund: f32 = 0.5;

pub const def: data.HeroDef = .{
    .name = "希维尔",
    .title = "战争女神",
    .role = "射手",
    .lore = "驾驭十字回旋刃与群体疾风号令的沙漠雇佣兵统领，在密集阵型中用弹射横扫战场。",
    .passive = .{ "轻装上阵", "对敌方英雄造成伤害时，获得35–55点固定移速，持续1.5秒。" },
    .base = .{
        .hp = 600,
        .mp = 340,
        .hp_regen = 3.25,
        .mp_regen = 6.0,
        .ad = 58,
        .armor = 26,
        .mr = 30,
        .attack_speed = 0.658,
        .ms = 335,
        .range = 500,
    },
    .per = .{
        .hp = 104,
        .mp = 45,
        .hp_regen = 0.55,
        .mp_regen = 0.8,
        .ad = 2.5,
        .armor = 4.45,
        .mr = 1.3,
        .as_pct = 0.02,
    },
    .projectile_speed = 1750,
    .visual_base = .glint,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .berserkers, .infinity_edge, .bloodthirster, .trinity_force, .bastionbreaker },
    .abilities = .{
        .{
            .name = "回旋之刃",
            .desc = "向目标方向掷出回旋十字刃，去程与回程均造成物理伤害并受暴击加成。",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 10,
            .cd_per = 0.5,
            .mana = 55,
            .dmg = 60,
            .dmg_per = 25,
            .ad = 0.85,
            .ap = 0.60,
            .dtype = .physical,
            .range = 1250,
            .radius = 90,
            .speed = 1450,
            .pierce = true,
            .windup = 0.25,
            .recover = 0.10,
        },
        .{
            .name = "弹射",
            .desc = "获得4秒攻速提升，期间普攻在命中后最多向附近6名敌人弹射物理伤害。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 12,
            .mana = 60,
            .dtype = .physical,
            .range = 500,
            .buff_dur = 4.0,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "法术护盾",
            .desc = "张开1.5秒法术护盾，抵挡下一次敌方技能或控制效果，成功抵挡后回复生命并触发轻装上阵。",
            .kind = .special,
            .style = .buff_shield,
            .cd = 24,
            .cd_per = 1.5,
            .mana = 0,
            .buff_dur = 1.5,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "狩猎",
            .desc = "开启8秒号令光环，为自身与附近友军提供20–30%移速；期间自身每次普攻使Q/W/E冷却减少0.5秒。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 120,
            .cd_per = 20,
            .mana = 100,
            .range = 1000,
            .radius = 1000,
            .ms_pct = 0.20,
            .buff_dur = 8.0,
            .windup = 0,
            .recover = 0,
        },
    },
};

fn hasHostileAbilityDamage(g: *const Game, dst: Entity) bool {
    for (g.damage.items) |ev| {
        if (ev.dst.eql(dst) and !ev.src.eql(dst) and ev.flags.ability) return true;
    }
    return false;
}

fn popSpellShield(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    d.u[u_e_armed] = 0;
    d.f[f_e_t] = 0;
    if (g.w.get(e, .buffs)) |b| b.remove(.spell_shield);
    const st = g.w.get(e, .stats).?.*;
    const rank = d.u[u_e_rank];
    const ad_ratio = 0.60 + 0.05 * @as(f32, @floatFromInt(rank -| 1));
    const heal_amt = 40.0 + ad_ratio * st.ad + 0.50 * st.ap;
    _ = c.effect.healUnit(g, e, e, heal_amt);
    d.f[f_passive_ms_t] = passive_dur;
    g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = 0, .radius = 180, .a = &def.abilities[2], .src = e } });
}

fn findNextRicochet(g: *Game, src: Entity, team: u8, from: Vec2, ex1: Entity, ex2: Entity, ex3: Entity) Entity {
    var best: Entity = .none;
    var best_d: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const eu = r.get(.unit);
        if (eu.kind.structure() or !g.targetable(r.e, team)) continue;
        if (c.kits.realmIsolated(g, src, r.e)) continue;
        if (r.e.eql(ex1) or r.e.eql(ex2) or r.e.eql(ex3)) continue;
        const dist = r.get(.pos).p.dist(from) - eu.radius;
        if (dist <= w_bounce_range and dist < best_d) {
            best_d = dist;
            best = r.e;
        }
    }
    return best;
}

fn spawnRicochetHop(g: *Game, src: Entity, team: u8, from: Vec2, target: Entity, dmg: f32, is_crit: bool) Entity {
    return c.projectile.spawnHoming(g, .{
        .src = src,
        .team = team,
        .start = from,
        .target = target,
        .speed = 1600,
        .dmg = dmg,
        .dtype = .physical,
        .flags = .{ .proc = true, .crit = is_crit },
        .ability = &def.abilities[1],
        .color = data.hero(.sivir).color,
        .size = 36,
    });
}

fn applyHuntAura(g: *Game, e: Entity, h: *const comp.Hero, emit_burst: bool) void {
    const u = g.w.get(e, .unit) orelse return;
    if (!u.alive) return;
    const p = c.posOf(g, e);
    const rank = c.dynConst(h).u[u_r_rank];
    const ms_pct = 0.20 + 0.05 * @as(f32, @floatFromInt(rank -| 1));
    var q = g.w.query(&.{ .unit, .pos, .buffs });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (!tu.alive or tu.team != u.team or tu.kind.structure()) continue;
        if (!r.e.eql(e) and c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(p) <= r_aura_range + tu.radius) {
            r.get(.buffs).add(.{ .kind = .ms, .value = ms_pct, .time = 0.25, .src = e });
            if (emit_burst and !r.e.eql(e) and tu.kind == .hero) {
                g.emit(.{ .area = .{ .p = tp, .dir = 0, .radius = 160, .a = &def.abilities[3], .src = e } });
            }
        }
    }
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[f_passive_ms_t] > 0) {
        s.ms += c.effect.levelLerp(h.level, 35, 55);
    }
    if (d.f[f_w_t] > 0) {
        const rank = d.u[u_w_rank];
        s.as_pct += 0.20 + 0.05 * @as(f32, @floatFromInt(rank -| 1));
    }
}

pub fn empoweredAttack(h: *const comp.Hero) bool {
    return c.dynConst(h).f[f_w_t] > 0;
}

pub fn modifyBasicAttack(_: *Game, _: Entity, h: *comp.Hero, _: Entity) c.kit_api.BasicAttackMod {
    if (empoweredAttack(h)) return .{ .vfx_slot = 1 };
    return .{};
}

pub fn damageMult(g: *const Game, dst: Entity, h: *const comp.Hero, dtype: data.DamageType) f32 {
    _ = dtype;
    const u = g.w.get(dst, .unit) orelse return 1.0;
    if (!u.alive) return 1.0;
    const d = c.dynConst(h);
    if (d.u[u_e_armed] == 0) return 1.0;
    const b = g.w.get(dst, .buffs) orelse return 1.0;
    // Block if spell_shield is active OR was popped earlier this tick by applyCc.
    if ((b.has(.spell_shield) or d.f[f_e_t] > 0) and hasHostileAbilityDamage(g, dst)) {
        return 0.0;
    }
    return 1.0;
}

pub fn onHurt(g: *Game, e: Entity, h: *comp.Hero, max_hp: f32, dealt: f32, dtype: data.DamageType) void {
    _ = max_hp;
    _ = dtype;
    const d = c.dyn(h);
    if (d.u[u_e_armed] == 1 and dealt == 0 and hasHostileAbilityDamage(g, e)) {
        popSpellShield(g, e, h);
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    if (d.f[f_passive_ms_t] > 0) d.f[f_passive_ms_t] = @max(0, d.f[f_passive_ms_t] - c.dt);
    if (d.f[f_w_t] > 0) d.f[f_w_t] = @max(0, d.f[f_w_t] - c.dt);

    if (d.u[u_e_armed] == 1) {
        d.f[f_e_t] -= c.dt;
        const has_buff = if (g.w.get(e, .buffs)) |b| b.has(.spell_shield) else false;
        if (d.f[f_e_t] <= 0) {
            d.u[u_e_armed] = 0;
            d.f[f_e_t] = 0;
        } else if (!has_buff) {
            // Buff was consumed by CC during applyCc.
            popSpellShield(g, e, h);
        }
    }

    if (d.f[f_r_t] > 0) {
        d.f[f_r_t] = @max(0, d.f[f_r_t] - c.dt);
        applyHuntAura(g, e, h, false);
    }

    if (!d.ent[1].isNone()) {
        if (g.w.get(d.ent[1], .pos)) |tp| d.pt[0] = tp.p;
    }
    if (!d.ent[0].isNone() and g.w.get(d.ent[0], .proj) == null) {
        d.ent[0] = .none;
        if (d.u[u_w_bounces] > 0) {
            const su = g.w.get(e, .unit) orelse return;
            const next = findNextRicochet(g, e, su.team, d.pt[0], d.ent[1], d.ent[2], d.ent[3]);
            if (!next.isNone()) {
                const from_pos = d.pt[0];
                d.ent[3] = d.ent[2];
                d.ent[2] = d.ent[1];
                d.ent[1] = next;
                d.pt[0] = c.posOf(g, next);
                d.u[u_w_bounces] -= 1;
                d.ent[0] = spawnRicochetHop(g, e, su.team, from_pos, next, d.f[f_w_dmg], d.u[u_w_crit] != 0);
            } else {
                d.u[u_w_bounces] = 0;
            }
        }
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const a = ctx.spell.def;
    const u = g.w.get(e, .unit) orelse return;
    const p = c.posOf(g, e);

    switch (ctx.slot) {
        0 => {
            const dir = c.dirTo(p, ctx.cursor);
            const q_dmg = ctx.dmg * (1.0 + 0.5 * ctx.stats.crit);
            _ = c.projectile.spawnBoomerang(g, .{
                .src = e,
                .team = u.team,
                .start = p.add(dir.mul(u.radius)),
                .dir = dir,
                .speed = a.speed,
                .range = a.range,
                .width = a.radius,
                .dmg = q_dmg,
                .return_dmg = q_dmg,
                .dtype = .physical,
                .return_dtype = .physical,
                .pierce = true,
                .ability = a,
                .color = a.color,
                .size = 48,
            });
        },
        1 => {
            d.f[f_w_t] = w_dur;
            d.u[u_w_rank] = ctx.spell.rank;
            if (g.w.get(e, .attack)) |at| at.cd = @min(at.cd, 0.05);
        },
        2 => {
            d.u[u_e_armed] = 1;
            d.u[u_e_rank] = ctx.spell.rank;
            d.f[f_e_t] = e_dur;
            if (g.w.get(e, .buffs)) |b| {
                b.add(.{ .kind = .spell_shield, .value = 1, .time = e_dur, .src = e });
            }
        },
        3 => {
            d.f[f_r_t] = r_dur;
            d.u[u_r_rank] = ctx.spell.rank;
            applyHuntAura(g, e, h, true);
        },
        else => {},
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    const d = c.dyn(h);
    if (dealt > 0 and tu.kind == .hero and !dst.eql(src)) {
        d.f[f_passive_ms_t] = passive_dur;
    }

    if (flags.basic and !flags.proc) {
        if (d.f[f_r_t] > 0) {
            for (0..3) |i| h.cd[i] = @max(0, h.cd[i] - r_cd_refund);
        }

        if (d.f[f_w_t] > 0) {
            const su = g.w.get(src, .unit) orelse return;
            const st = g.w.get(src, .stats).?.*;
            const rank = d.u[u_w_rank];
            var bounce_dmg = st.ad * (0.40 + 0.025 * @as(f32, @floatFromInt(rank -| 1)));
            if (flags.crit) bounce_dmg *= (1.75 + st.crit_dmg);

            const start_pos = c.posOf(g, dst);
            const next = findNextRicochet(g, src, su.team, start_pos, dst, .none, .none);
            if (!next.isNone()) {
                d.f[f_w_dmg] = bounce_dmg;
                d.u[u_w_bounces] = w_max_bounces - 1;
                d.u[u_w_crit] = @intFromBool(flags.crit);
                d.ent[3] = .none;
                d.ent[2] = dst;
                d.ent[1] = next;
                d.pt[0] = c.posOf(g, next);
                d.ent[0] = spawnRicochetHop(g, src, su.team, start_pos, next, bounce_dmg, flags.crit);
            } else {
                d.u[u_w_bounces] = 0;
                d.ent[0] = .none;
            }
        }
    }
}

pub fn onHeroTakedown(g: *Game, killer: Entity, victim: Entity) void {
    _ = victim;
    const h = g.w.get(killer, .hero) orelse return;
    const d = c.dyn(h);
    if (d.f[f_r_t] > 0) d.f[f_r_t] = r_dur;
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    _ = h;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        0 => if (dist <= a.range * 0.90) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.25)) } });
            return true;
        },
        1 => if (dist <= st.range + 150) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp } });
            return true;
        },
        2 => if (dist <= 650 and my_hp.hp < my_hp.max * 0.70) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = p } });
            return true;
        },
        3 => if (dist <= 850 and (ehp.hp < ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.80)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
            return true;
        },
        else => {},
    }
    return false;
}

test "sivir boomerang Q, ricochet W, spell shield E, and hunt R" {
    if (comptime !@hasField(data.HeroKind, "sivir")) return;
    const g = try c.testDuel(@field(data.HeroKind, "sivir"));
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6900, .y = 7000 });
    g.tick();

    const foe_hp0 = g.w.get(foe, .health).?.hp;
    const base_ms = g.w.get(p, .stats).?.ms;

    // Q out & back hits foe and triggers Fleet of Foot MS
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6900, .y = 7000 } } });
    c.runSim(g, 1.8);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp0);
    try std.testing.expect(g.w.get(p, .stats).?.ms > base_ms);

    // W Ricochet buffs AS, routes primary basic attack through slot 1 VFX, and bounces sequentially
    const m = g.spawnMinion(.melee, 1, 1, .{ .x = 7050, .y = 7050 }, false);
    const m2 = g.spawnMinion(.melee, 1, 1, .{ .x = 7200, .y = 7050 }, false);
    const m_hp0 = g.w.get(m, .health).?.hp;
    const m2_hp0 = g.w.get(m2, .health).?.hp;
    try std.testing.expectEqual(@as(u8, 255), modifyBasicAttack(g, p, g.w.get(p, .hero).?, foe).vfx_slot);
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6900, .y = 7000 } } });
    g.tick();
    try std.testing.expectEqual(@as(u8, 1), modifyBasicAttack(g, p, g.w.get(p, .hero).?, foe).vfx_slot);
    g.command(p, .{ .attack = foe });
    c.runSim(g, 1.2);
    try std.testing.expect(g.w.get(m, .health).?.hp < m_hp0);
    try std.testing.expect(g.w.get(m2, .health).?.hp < m2_hp0);

    // E Spell Shield blocks hostile CC & ability damage and heals Sivir
    const ph = g.w.get(p, .health).?;
    ph.hp = ph.max * 0.6;
    const hp_before_e = ph.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6400, .y = 7000 } } });
    g.tick();
    try std.testing.expect(g.w.get(p, .buffs).?.has(.spell_shield));
    g.hit(.{ .src = foe, .dst = p, .amount = 300, .dtype = .magic, .flags = .{ .ability = true } });
    _ = c.effect.applyCc(g, foe, p, .stun, 1.5, 0);
    c.runSim(g, 0.2);
    try std.testing.expect(!g.w.get(p, .buffs).?.has(.stun));
    try std.testing.expect(g.w.get(p, .health).?.hp > hp_before_e);

    // R On The Hunt grants MS and reduces Q/W/E CDs on attack
    g.w.get(p, .hero).?.cd[0] = 5.0;
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6400, .y = 7000 } } });
    g.command(p, .{ .attack = foe });
    c.runSim(g, 1.0);
    try std.testing.expect(g.w.get(p, .hero).?.cd[0] < 4.0);
}
