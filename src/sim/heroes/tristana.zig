//! Tristana (崔丝塔娜) — 麦林炮手：瞄准、快速射击、火箭跳跃、爆炸射击、毁灭射击。
const c = @import("common.zig");
const std = c.std;
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const f_e_timer: usize = 0;
const f_q_timer: usize = 1;
const f_r_dmg: usize = 2;
const f_r_kb: usize = 3;
const f_r_stun: usize = 4;

const u_e_stacks: usize = 0;
const u_e_rank: usize = 1;
const u_e_state: usize = 2;

const e_state_none: u8 = 0;
const e_state_flying: u8 = 1;
const e_state_attached: u8 = 2;

const e_base_range: f32 = 550.0;
const e_fuse_dur: f32 = 4.0;
const e_max_stacks: u8 = 4;
const e_unit_radius: f32 = 300.0;
const e_tower_radius: f32 = 450.0;
const e_passive_radius: f32 = 250.0;
const e_proj_speed: f32 = 2400.0;
const w_arc_h: f32 = 2.6;
const r_blast_radius: f32 = 200.0;
const r_proj_speed: f32 = 2100.0;

pub const def: data.HeroDef = .{
    .name = "崔丝塔娜",
    .title = "麦林炮手",
    .role = "射手",
    .lore = "随等级不断延伸射程的约德尔火炮手，以高攻速引爆电荷炸弹并借火箭跳跃连续追击。",
    .passive = .{ "瞄准", "随英雄等级提升获得0–136额外攻击距离，同时延长E与R的施法距离。" },
    .base = .{
        .hp = 640,
        .mp = 300,
        .hp_regen = 4.0,
        .mp_regen = 7.2,
        .ad = 60,
        .armor = 30,
        .mr = 28,
        .attack_speed = 0.656,
        .ms = 325,
        .range = 550,
    },
    .per = .{
        .hp = 102,
        .mp = 32,
        .hp_regen = 0.55,
        .mp_regen = 0.45,
        .ad = 2.9,
        .armor = 4.5,
        .mr = 1.3,
        .as_pct = 0.015,
    },
    .projectile_speed = 2250,
    .visual_base = .pyre,
    .resource = .mana,
    .skill_order = .{ 2, 0, 1 },
    .build = &.{ .dorans_blade, .berserkers, .infinity_edge, .bloodthirster, .trinity_force, .bastionbreaker },
    .abilities = .{
        .{
            .name = "快速射击",
            .desc = "7秒内大幅提升65–125%攻击速度。",
            .kind = .self_buff,
            .style = .buff_haste,
            .cd = 20,
            .cd_per = 1,
            .mana = 30,
            .buff = .{ .as_pct = 0.65 },
            .buff_per = .{ .as_pct = 0.15 },
            .buff_dur = 7.0,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "火箭跳跃",
            .desc = "远距离跃向目标位置，落地造成魔法伤害与减速；参与击杀英雄或4层E引爆后立即刷新冷却。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 22,
            .cd_per = 2,
            .mana = 50,
            .dmg = 95,
            .dmg_per = 50,
            .ap = 0.50,
            .dtype = .magic,
            .range = 900,
            .radius = 300,
            .speed = 1150,
            .cc = .slow,
            .cc_amt = 0.60,
            .cc_dur = 2.0,
            .windup = 0.25,
            .recover = 0.10,
        },
        .{
            .name = "爆炸射击",
            .desc = "被动：击杀小兵或野怪时引发魔法爆炸。主动：安放炸弹，普攻与技能最多叠至4层引爆高额物理伤害（受暴击加成）。",
            .kind = .special,
            .style = .zone_phys,
            .cd = 16,
            .cd_per = 0.5,
            .mana = 50,
            .dmg = 70,
            .dmg_per = 20,
            .ad = 0.85,
            .ap = 0.50,
            .dtype = .physical,
            .range = 550,
            .radius = 300,
            .windup = 0.15,
            .recover = 0.05,
        },
        .{
            .name = "毁灭射击",
            .desc = "轰出巨型魔法炮弹，造成高额魔法伤害并将目标及其附近敌人击退600–1000码。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 100,
            .mana = 100,
            .dmg = 275,
            .dmg_per = 50,
            .ap = 1.0,
            .dtype = .magic,
            .range = 550,
            .radius = 200,
            .cc = .stun,
            .cc_amt = 0,
            .cc_dur = 0.40,
            .windup = 0.25,
            .recover = 0.10,
        },
    },
};

pub fn extraRange(h: *const comp.Hero) f32 {
    return c.effect.levelLerp(h.level, 0, 136);
}

fn castRange(h: *const comp.Hero) f32 {
    return e_base_range + extraRange(h);
}

fn pickTarget(g: *Game, src: Entity, cursor: ?Vec2, max_range: f32, include_structures: bool) Entity {
    const u = g.w.get(src, .unit) orelse return .none;
    const p = c.posOf(g, src);
    if (cursor) |cur| {
        var best: Entity = .none;
        var best_cd: f32 = 250.0;
        var q = g.w.query(&.{ .unit, .pos, .health });
        while (q.next()) |r| {
            const eu = r.get(.unit);
            if (!include_structures and eu.kind.structure()) continue;
            if (!g.targetable(r.e, u.team) or c.kits.realmIsolated(g, src, r.e)) continue;
            const ep = r.get(.pos).p;
            if (ep.dist(p) - eu.radius > max_range) continue;
            const cd = ep.dist(cur);
            if (cd < best_cd) {
                best_cd = cd;
                best = r.e;
            }
        }
        if (!best.isNone()) return best;
    }
    return c.effect.nearestTarget(g, src, u.team, p, max_range, .{ .include_structures = include_structures });
}

fn syncEBombBuff(g: *Game, src: Entity, tgt: Entity, stacks: u8, rem_t: f32) void {
    const b = g.w.get(tgt, .buffs) orelse return;
    const val: f32 = @floatFromInt(@min(stacks + 1, e_max_stacks));
    for (&b.list) |*bx| {
        if (bx.kind == .stats and bx.src.eql(src)) {
            bx.value = val;
            bx.time = rem_t;
            bx.dur = e_fuse_dur;
            return;
        }
    }
    b.add(.{ .kind = .stats, .value = val, .time = rem_t, .dur = e_fuse_dur, .src = src });
}

fn clearEBombBuff(g: *Game, src: Entity, tgt: Entity) void {
    const b = g.w.get(tgt, .buffs) orelse return;
    var removed = false;
    for (&b.list) |*bx| {
        if (bx.kind == .stats and bx.src.eql(src)) {
            bx.* = .{};
            removed = true;
        }
    }
    if (removed) b.settle();
}

fn detonateE(g: *Game, src: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const tgt = d.ent[0];
    if (tgt.isNone()) return;
    const stacks = d.u[u_e_stacks];
    const rank = d.u[u_e_rank];
    d.ent[0] = .none;
    d.ent[3] = .none;
    d.u[u_e_state] = e_state_none;
    d.f[f_e_timer] = 0;
    d.u[u_e_stacks] = 0;
    clearEBombBuff(g, src, tgt);

    const su = g.w.get(src, .unit) orelse return;
    const st = g.w.get(src, .stats).?.*;
    const center = c.posOf(g, tgt);
    const is_struct = if (g.w.get(tgt, .unit)) |tu| tu.kind.structure() else false;
    const blast_rad: f32 = if (is_struct) e_tower_radius else e_unit_radius;

    const base_dmg = 70.0 + 20.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.85 * st.ad + 0.50 * st.ap;
    const stack_mult = 1.0 + 0.30 * @as(f32, @floatFromInt(stacks));
    const crit_mult = 1.0 + 0.333 * st.crit;
    const total_dmg = base_dmg * stack_mult * crit_mult;

    const targets = c.effect.queryCircle(g, src, su.team, center, blast_rad, .{ .include_structures = true });
    for (targets.slice()) |dst| {
        g.hit(.{
            .src = src,
            .dst = dst,
            .amount = total_dmg,
            .dtype = .physical,
            .flags = .{ .ability = true, .proc = true },
            .style = .zone_phys,
        });
    }
    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = blast_rad, .a = &data.hero(h.kind).abilities[2], .src = src, .variant = 0 } });

    if (stacks >= e_max_stacks) {
        h.cd[1] = 0;
    }
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    return switch (slot) {
        2 => !pickTarget(g, e, cursor, castRange(h), true).isNone(),
        3 => !pickTarget(g, e, cursor, castRange(h), false).isNone(),
        else => true,
    };
}

pub fn onAbilityCast(_: *Game, _: Entity, h: *comp.Hero, slot: u8) void {
    if (slot == 0) {
        c.dyn(h).f[f_q_timer] = data.hero(h.kind).abilities[0].buff_dur;
    }
}

pub fn modifyBasicAttack(_: *Game, _: Entity, h: *comp.Hero, _: Entity) c.kit_api.BasicAttackMod {
    if (c.dynConst(h).f[f_q_timer] > 0) {
        return .{ .vfx_slot = 0, .vfx_variant = 0 };
    }
    return .{};
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const u = g.w.get(e, .unit) orelse return;
    if (d.f[f_q_timer] > 0) {
        d.f[f_q_timer] = @max(0, d.f[f_q_timer] - c.dt);
    }

    if (d.u[u_e_state] == e_state_flying) {
        const tgt = d.ent[0];
        if (tgt.isNone() or g.aliveUnit(tgt) == null) {
            if (!d.ent[3].isNone() and g.w.get(d.ent[3], .proj) != null) g.w.kill(d.ent[3]);
            d.ent[0] = .none;
            d.ent[3] = .none;
            d.u[u_e_state] = e_state_none;
        } else if (!d.ent[3].isNone() and g.w.get(d.ent[3], .proj) != null) {
            const p_now = c.posOf(g, d.ent[3]);
            if (g.fields.checkProjectile(u.team, d.pt[2], p_now, 16.0)) |hit| {
                if (hit.kind == .block_proj or hit.kind == .intercept_first_proj) {
                    g.emit(.{ .proj_interact = .{ .p = p_now, .src = e, .dst = hit.field_owner, .kind = if (hit.kind == .block_proj) .block else .intercept } });
                    g.w.kill(d.ent[3]);
                    d.ent[0] = .none;
                    d.ent[3] = .none;
                    d.u[u_e_state] = e_state_none;
                } else {
                    d.pt[2] = p_now;
                }
            } else {
                d.pt[2] = p_now;
            }
        } else {
            d.ent[3] = .none;
            d.u[u_e_state] = e_state_attached;
            d.f[f_e_timer] = e_fuse_dur;
            syncEBombBuff(g, e, tgt, d.u[u_e_stacks], e_fuse_dur);
            g.emit(.{ .area = .{ .p = c.posOf(g, tgt), .dir = 0, .radius = 80.0, .a = &data.hero(h.kind).abilities[2], .src = e, .variant = 2 } });
        }
    } else if (d.u[u_e_state] == e_state_attached and !d.ent[0].isNone()) {
        d.f[f_e_timer] -= c.dt;
        if (g.aliveUnit(d.ent[0]) == null or d.f[f_e_timer] <= 0) {
            detonateE(g, e, h);
        }
    }

    if (!d.ent[1].isNone()) {
        if (g.w.get(d.ent[1], .proj) != null) {
            const p_now = c.posOf(g, d.ent[1]);
            if (g.fields.checkProjectile(u.team, d.pt[1], p_now, 22.0)) |hit| {
                if (hit.kind == .block_proj or hit.kind == .intercept_first_proj) {
                    g.emit(.{ .proj_interact = .{ .p = p_now, .src = e, .dst = hit.field_owner, .kind = if (hit.kind == .block_proj) .block else .intercept } });
                    g.w.kill(d.ent[1]);
                    d.ent[1] = .none;
                    d.ent[2] = .none;
                } else {
                    d.pt[1] = p_now;
                }
            } else {
                d.pt[1] = p_now;
            }
        } else {
            d.ent[1] = .none;
            const tgt = d.ent[2];
            d.ent[2] = .none;
            if (!tgt.isNone() and g.aliveUnit(tgt) != null) {
                const tp = c.posOf(g, tgt);
                const origin_p = d.pt[0];
                const list = c.effect.queryCircle(g, e, u.team, tp, r_blast_radius, .{});
                for (list.slice()) |dst| {
                    g.hit(.{
                        .src = e,
                        .dst = dst,
                        .amount = d.f[f_r_dmg],
                        .dtype = .magic,
                        .flags = .{ .ability = true },
                        .style = .ult_burst,
                    });
                    _ = c.effect.applyCc(g, e, dst, .stun, d.f[f_r_stun], 0);
                    c.effect.displaceUnit(g, dst, origin_p, d.f[f_r_kb]);
                }
                g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(origin_p, tp).angle(), .radius = r_blast_radius, .a = &data.hero(h.kind).abilities[3], .src = e } });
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
        1 => {
            if (c.effect.dashUnit(g, e, .{
                .cursor = ctx.cursor,
                .range = a.range,
                .speed = a.speed,
                .slot = ctx.slot,
                .wall_mode = .cross_if_landable,
                .arc_h = w_arc_h,
            })) {
                if (g.w.get(e, .mover)) |mv| {
                    const end_p = p.add(mv.dash_vel.mul(mv.dash_t));
                    g.fx(end_p, .{
                        .kind = .telegraph_ring,
                        .dur = mv.dash_t,
                        .radius = a.radius,
                        .team = u.team,
                        .color = a.color,
                    });
                }
            }
        },
        2 => {
            const tgt = pickTarget(g, e, ctx.cursor, castRange(h), true);
            if (tgt.isNone()) return;
            if (!d.ent[0].isNone() and d.u[u_e_state] == e_state_attached) {
                if (!d.ent[0].eql(tgt)) {
                    detonateE(g, e, h);
                } else {
                    clearEBombBuff(g, e, tgt);
                }
            }
            if (!d.ent[3].isNone() and g.w.get(d.ent[3], .proj) != null) {
                g.w.kill(d.ent[3]);
            }
            const dir = c.dirTo(p, c.posOf(g, tgt));
            const start_p = p.add(dir.mul(u.radius));
            const proj_e = c.projectile.spawnHoming(g, .{
                .src = e,
                .team = u.team,
                .start = start_p,
                .target = tgt,
                .speed = e_proj_speed,
                .dmg = 0,
                .flags = .{},
                .ability = a,
                .color = a.color,
                .size = 32,
                .no_collide = true,
                .vfx_slot = 2,
            });
            d.ent[0] = tgt;
            d.ent[3] = proj_e;
            d.pt[2] = start_p;
            d.u[u_e_state] = e_state_flying;
            d.u[u_e_stacks] = 0;
            d.u[u_e_rank] = ctx.spell.rank;
        },
        3 => {
            const tgt = pickTarget(g, e, ctx.cursor, castRange(h), false);
            if (tgt.isNone()) return;
            if (!d.ent[1].isNone() and g.w.get(d.ent[1], .proj) != null) {
                g.w.kill(d.ent[1]);
            }
            const kb: f32 = 600.0 + 200.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1));
            const stun_dur: f32 = 0.40 + 0.15 * @as(f32, @floatFromInt(ctx.spell.rank -| 1));
            const dir = c.dirTo(p, c.posOf(g, tgt));
            const start_p = p.add(dir.mul(u.radius));
            const proj_e = c.projectile.spawnHoming(g, .{
                .src = e,
                .team = u.team,
                .start = start_p,
                .target = tgt,
                .speed = r_proj_speed,
                .dmg = 0,
                .flags = .{},
                .ability = a,
                .color = a.color,
                .size = 45,
                .no_collide = true,
                .vfx_slot = 3,
            });
            d.ent[1] = proj_e;
            d.ent[2] = tgt;
            d.pt[0] = p;
            d.pt[1] = start_p;
            d.f[f_r_dmg] = ctx.dmg;
            d.f[f_r_kb] = kb;
            d.f[f_r_stun] = stun_dur;
        },
        else => {},
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = tu;
    _ = dealt;
    const d = c.dyn(h);
    if (d.u[u_e_state] == e_state_attached and !flags.proc and !d.ent[0].isNone() and dst.eql(d.ent[0]) and d.f[f_e_timer] > 0) {
        d.u[u_e_stacks] +|= 1;
        if (d.u[u_e_stacks] >= e_max_stacks) {
            detonateE(g, src, h);
        } else {
            syncEBombBuff(g, src, dst, d.u[u_e_stacks], d.f[f_e_timer]);
            g.emit(.{ .area = .{ .p = c.posOf(g, dst), .dir = 0, .radius = 85.0, .a = &data.hero(h.kind).abilities[2], .src = src, .variant = 3 } });
        }
    }
}

pub fn onKill(g: *Game, killer: Entity, kh: *comp.Hero, victim: Entity, victim_kind: data.UnitKind) void {
    if (kh.rank[2] == 0 or victim_kind == .hero or victim_kind.structure()) return;
    const ku = g.w.get(killer, .unit) orelse return;
    const st = g.w.get(killer, .stats).?.*;
    const passive_dmg = 55.0 + 25.0 * @as(f32, @floatFromInt(kh.rank[2] -| 1)) + 0.25 * st.ap;
    const vp = c.posOf(g, victim);
    const list = c.effect.queryCircle(g, killer, ku.team, vp, e_passive_radius, .{ .exclude = victim });
    for (list.slice()) |dst| {
        g.hit(.{
            .src = killer,
            .dst = dst,
            .amount = passive_dmg,
            .dtype = .magic,
            .flags = .{ .ability = true, .proc = true },
            .style = .zone_magic,
        });
    }
    g.emit(.{ .area = .{ .p = vp, .dir = 0, .radius = e_passive_radius, .a = &data.hero(kh.kind).abilities[2], .src = killer, .variant = 1 } });
}

pub fn onHeroTakedown(g: *Game, killer: Entity, victim: Entity) void {
    _ = victim;
    if (g.w.get(killer, .hero)) |h| {
        h.cd[1] = 0;
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    _ = vel;
    const my_hp = g.w.get(e, .health) orelse return false;
    const cr = castRange(h);
    switch (slot) {
        0 => if (dist <= cr + 100) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = p } });
            return true;
        },
        1 => if (dist > st.range + 150 and dist <= a.range and ehp.hp < ehp.max * 0.45 and my_hp.hp > my_hp.max * 0.55) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp } });
            return true;
        },
        2 => if (dist <= cr * 0.95) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            return true;
        },
        3 => if (dist <= cr * 0.95 and (ehp.hp < ehp.max * 0.45 or my_hp.hp < my_hp.max * 0.35 or dist < 240)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
            return true;
        },
        else => {},
    }
    return false;
}

test "tristana draw a bead range, rapid fire Q, rocket jump W reset, explosive charge E, buster shot R" {
    if (comptime !@hasField(data.HeroKind, "tristana")) return;
    const g = try c.testDuel(@field(data.HeroKind, "tristana"));
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6950, .y = 7000 });
    g.tick();

    const ph = g.w.get(p, .hero).?;
    try std.testing.expectApproxEqAbs(@as(f32, 136), extraRange(ph), 0.1);

    // Q Rapid Fire AS boost + Q muzzle/shot VFX flag
    const as0 = g.w.get(p, .stats).?.as_pct;
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6400, .y = 7000 } } });
    g.tick();
    try std.testing.expect(g.w.get(p, .stats).?.as_pct >= as0 + 1.24);
    try std.testing.expect(c.dynConst(ph).f[f_q_timer] > 6.5);
    try std.testing.expectEqual(@as(u8, 0), modifyBasicAttack(g, p, ph, foe).vfx_slot);

    // Put W on cooldown, then fire E bomb projectile -> attach marker buff -> stack to 4 -> detonation + W reset
    ph.cd[1] = 10.0;
    const foe_hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6950, .y = 7000 } } });
    c.runSim(g, 0.22);
    try std.testing.expectEqual(e_state_flying, c.dynConst(ph).u[u_e_state]);
    c.runSim(g, 0.30);
    try std.testing.expectEqual(e_state_attached, c.dynConst(ph).u[u_e_state]);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stats));
    g.command(p, .{ .attack = foe });
    c.runSim(g, 3.0);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp0);
    try std.testing.expectEqual(@as(f32, 0), ph.cd[1]);

    // W Rocket Jump leaps in high arc with landing telegraph_ring and damages/slows landing circle
    const foe_hp1 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.40);
    try std.testing.expect(g.w.get(p, .mover).?.dash_arc_h > 2.0);
    var saw_w_ring = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == 300.0) saw_w_ring = true;
    }
    try std.testing.expect(saw_w_ring);
    c.runSim(g, 0.8);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp1);

    // R Buster Shot launches homing cannonball, damages, stuns, and knocks back foe
    g.command(p, .stop);
    const before_r_pos = c.posOf(g, foe);
    const foe_hp2 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = before_r_pos } });
    c.runSim(g, 0.8);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp2);
    try std.testing.expect(c.posOf(g, foe).dist(c.posOf(g, p)) > before_r_pos.dist(c.posOf(g, p)) + 200);
}
