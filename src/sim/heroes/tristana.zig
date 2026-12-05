//! Tristana (崔丝塔娜) — 麦林炮手：瞄准、快速射击、火箭跳跃、爆炸射击、毁灭射击。
const c = @import("common.zig");
const std = c.std;
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const f_e_timer: usize = 0;

const u_e_stacks: usize = 0;
const u_e_rank: usize = 1;

const e_base_range: f32 = 550.0;
const e_fuse_dur: f32 = 4.0;
const e_max_stacks: u8 = 4;
const e_unit_radius: f32 = 300.0;
const e_tower_radius: f32 = 450.0;
const e_passive_radius: f32 = 250.0;
const r_blast_radius: f32 = 200.0;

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

fn detonateE(g: *Game, src: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const tgt = d.ent[0];
    if (tgt.isNone()) return;
    const stacks = d.u[u_e_stacks];
    const rank = d.u[u_e_rank];
    d.ent[0] = .none;
    d.f[f_e_timer] = 0;
    d.u[u_e_stacks] = 0;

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
    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = blast_rad, .a = &data.hero(h.kind).abilities[2], .src = src } });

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

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    if (!d.ent[0].isNone()) {
        d.f[f_e_timer] -= c.dt;
        if (g.aliveUnit(d.ent[0]) == null or d.f[f_e_timer] <= 0) {
            detonateE(g, e, h);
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
            _ = c.effect.dashUnit(g, e, .{
                .cursor = ctx.cursor,
                .range = a.range,
                .speed = a.speed,
                .slot = ctx.slot,
                .wall_mode = .cross_if_landable,
            });
        },
        2 => {
            const tgt = pickTarget(g, e, ctx.cursor, castRange(h), true);
            if (tgt.isNone()) return;
            if (!d.ent[0].isNone() and !d.ent[0].eql(tgt)) {
                detonateE(g, e, h);
            }
            d.ent[0] = tgt;
            d.f[f_e_timer] = e_fuse_dur;
            d.u[u_e_stacks] = 0;
            d.u[u_e_rank] = ctx.spell.rank;
        },
        3 => {
            const tgt = pickTarget(g, e, ctx.cursor, castRange(h), false);
            if (tgt.isNone()) return;
            const tp = c.posOf(g, tgt);
            const kb: f32 = 600.0 + 200.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1));
            const stun_dur: f32 = 0.40 + 0.15 * @as(f32, @floatFromInt(ctx.spell.rank -| 1));
            const list = c.effect.queryCircle(g, e, u.team, tp, r_blast_radius, .{});
            for (list.slice()) |dst| {
                g.hit(.{
                    .src = e,
                    .dst = dst,
                    .amount = ctx.dmg,
                    .dtype = .magic,
                    .flags = .{ .ability = true },
                    .style = .ult_burst,
                });
                _ = c.effect.applyCc(g, e, dst, .stun, stun_dur, 0);
                c.effect.displaceUnit(g, dst, p, kb);
            }
            g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(p, tp).angle(), .radius = r_blast_radius, .a = a, .src = e } });
        },
        else => {},
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = tu;
    _ = dealt;
    const d = c.dyn(h);
    if (!flags.proc and !d.ent[0].isNone() and dst.eql(d.ent[0]) and d.f[f_e_timer] > 0) {
        d.u[u_e_stacks] +|= 1;
        if (d.u[u_e_stacks] >= e_max_stacks) {
            detonateE(g, src, h);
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

    // Q Rapid Fire AS boost
    const as0 = g.w.get(p, .stats).?.as_pct;
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6400, .y = 7000 } } });
    g.tick();
    try std.testing.expect(g.w.get(p, .stats).?.as_pct >= as0 + 1.24);

    // Put W on cooldown, then stack E to 4 charges -> detonation + W reset
    ph.cd[1] = 10.0;
    const foe_hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6950, .y = 7000 } } });
    g.command(p, .{ .attack = foe });
    c.runSim(g, 3.0);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp0);
    try std.testing.expectEqual(@as(f32, 0), ph.cd[1]);

    // W Rocket Jump leaps and damages/slows landing circle
    const foe_hp1 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, foe) } });
    c.runSim(g, 1.2);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp1);

    // R Buster Shot damages and knocks back foe
    g.command(p, .stop);
    const before_r_pos = c.posOf(g, foe);
    const foe_hp2 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = before_r_pos } });
    c.runSim(g, 0.8);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp2);
    try std.testing.expect(c.posOf(g, foe).dist(c.posOf(g, p)) > before_r_pos.dist(c.posOf(g, p)) + 200);
}
