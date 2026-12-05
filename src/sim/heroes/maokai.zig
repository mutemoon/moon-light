//! Maokai (茂凯) — The Twisted Treant, tank with AoE heal passive, knockback Q, untargetable root W, patrolling E saplings, and advancing R wall.
const c = @import("common.zig");
const std = c.std;

const passive_cd: f32 = 12.0;
const passive_cast_refund: f32 = 4.0;
const passive_radius: f32 = 250.0;

const q_half_width: f32 = 110.0;
const q_close_radius: f32 = 220.0;
const q_knockback: f32 = 250.0;
const q_knockup_dur: f32 = 0.25;

const w_dash_speed: f32 = 1300.0;
const w_arrive_dist: f32 = 80.0;

const e_sapling_tag: u8 = 1;
const e_max_saplings: u8 = 5;
const e_aggro_range: f32 = 500.0;
const e_detonate_range: f32 = 75.0;
const e_explode_radius: f32 = 250.0;
const e_slow_amt: f32 = 0.35;
const e_slow_dur: f32 = 2.0;
const e_sapling_ttl: f32 = 30.0;

const r_wall_tag: u8 = 2;
const r_wall_speed: f32 = 750.0;
const r_wall_half_width: f32 = 350.0;
const r_knockup_dur: f32 = 0.5;
const r_side_push: f32 = 150.0;

pub const def: c.data.HeroDef = .{
    .name = "茂凯",
    .title = "扭曲树精",
    .role = "坦克",
    .lore = "受暗影侵蚀却依然守护生命之泉的古树精魄，以荆棘与树苗封锁战场。",
    .passive = .{ "吸元术", "每次施法缩减充能冷却4秒；就绪后下次普攻吸取周围敌人4-10%(+2%每100法强)最大生命值的生命" },
    .base = .{
        .hp = 635,
        .mp = 375,
        .hp_regen = 1.0,
        .mp_regen = 1.44,
        .ad = 64,
        .armor = 39,
        .mr = 32,
        .attack_speed = 0.80,
        .ms = 335,
        .range = 125,
    },
    .per = .{
        .hp = 109,
        .mp = 43,
        .hp_regen = 0.15,
        .mp_regen = 0.12,
        .ad = 3.3,
        .armor = 5.2,
        .mr = 2.05,
        .as_pct = 0.02125,
    },
    .projectile_speed = 0,
    .visual_base = .warden,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_shield, .steelcaps, .sunfire_aegis, .spirit_visage, .unending_despair, .thornmail, .jaksho },
    .abilities = .{
        .{
            .name = "荆棘缠绕",
            .desc = "向前挥拳砸地，对350范围内敌人造成65-185(+60%法强)魔法伤害、击退250单位并打断敌方技能",
            .kind = .special,
            .style = .grove,
            .cd = 7,
            .cd_per = 0.5,
            .mana = 50,
            .dmg = 65,
            .dmg_per = 30,
            .ap = 0.60,
            .dtype = .magic,
            .range = 350,
            .radius = 220,
            .windup = 0.25,
            .recover = 0.15,
        },
        .{
            .name = "扭曲突刺",
            .desc = "化作无法选中的荆棘突进至目标位置，落地对目标造成50-150(+40%法强)魔法伤害并禁锢1.2-2.0秒",
            .kind = .special,
            .style = .dash_strike,
            .cd = 13,
            .cd_per = 1,
            .mana = 40,
            .dmg = 50,
            .dmg_per = 25,
            .ap = 0.40,
            .dtype = .magic,
            .range = 525,
            .radius = 200,
            .speed = 1300,
            .windup = 0,
            .recover = 0.10,
        },
        .{
            .name = "滚动荆棘",
            .desc = "向目标位置投掷树苗，树苗在30秒内巡逻并追击附近敌人，接触爆炸造成50-150(+60%法强)魔法伤害并减速35%",
            .kind = .special,
            .style = .summon_cast,
            .cd = 12,
            .cd_per = 0,
            .mana = 60,
            .dmg = 50,
            .dmg_per = 25,
            .ap = 0.60,
            .dtype = .magic,
            .range = 1100,
            .radius = 250,
            .windup = 0.20,
            .recover = 0.10,
        },
        .{
            .name = "自然之力",
            .desc = "召唤宽阔的藤蔓墙壁向前推进至多3000单位，造成150/225/300(+80%法强)魔法伤害、击飞0.5秒并将敌人击向两侧",
            .kind = .special,
            .style = .ult_control,
            .cd = 120,
            .cd_per = 20,
            .mana = 100,
            .dmg = 150,
            .dmg_per = 75,
            .ap = 0.80,
            .dtype = .magic,
            .range = 3000,
            .radius = 350,
            .speed = 750,
            .windup = 0.25,
            .recover = 0.15,
        },
    },
};

fn sapDrainAmount(h: *const c.comp.Hero, max_hp: f32, ap: f32) f32 {
    const pct = c.effect.levelLerp(h.level, 0.04, 0.10) + 0.02 * (ap / 100.0);
    return max_hp * pct;
}

fn wRootDur(rank: u8) f32 {
    return 1.2 + 0.2 * @as(f32, @floatFromInt(c.rankIdx(rank, 5)));
}

fn applyWImpact(g: *c.Game, e: c.Entity, h: *c.comp.Hero, dst: c.Entity) void {
    const st = if (g.w.get(e, .stats)) |s| s.* else def.base;
    const rank = @max(1, h.kit.dyn.u[2]);
    const w_def = &def.abilities[1];
    const dmg = w_def.damage(rank, st);
    g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = w_def.style });
    _ = c.effect.applyCc(g, e, dst, .root, wRootDur(rank), 0);
    g.fx(c.posOf(g, dst), .{ .kind = .burst, .dur = 0.3, .radius = 140, .color = w_def.color });
}

fn pushLaterally(g: *c.Game, dst: c.Entity, line_origin: c.Vec2, dir: c.Vec2, amount: f32) void {
    const pos = g.w.get(dst, .pos) orelse return;
    const perp = c.Vec2.init(-dir.y, dir.x);
    const rel = pos.p.sub(line_origin);
    const side = rel.dot(perp);
    const sign: f32 = if (side >= 0) 1.0 else -1.0;
    const push_origin = pos.p.sub(perp.mul(sign * 40.0));
    c.effect.displaceUnit(g, dst, push_origin, amount);
}

pub fn untargetable(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return h.kit.dyn.u[1] != 0;
}

pub fn empoweredAttack(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return h.spell.alt_cd[0] <= 0;
}

pub fn onAbilityCast(_: *c.Game, _: c.Entity, h: *c.comp.Hero, _: u8) void {
    h.spell.alt_cd[0] = @max(0.0, h.spell.alt_cd[0] - passive_cast_refund);
}

pub fn onBasicAttack(g: *c.Game, e: c.Entity, _: c.Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (h.spell.alt_cd[0] > 0) return;
    h.spell.alt_cd[0] = passive_cd;

    const hp = g.w.get(e, .health) orelse return;
    const st = if (g.w.get(e, .stats)) |s| s.* else def.base;
    const p = c.posOf(g, e);
    const drain = sapDrainAmount(h, hp.max, st.ap);
    _ = c.effect.healUnit(g, e, e, drain);

    const hits = c.effect.queryCircle(g, e, c.teamOf(g, e), p, passive_radius, .{});
    for (hits.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = drain, .dtype = .magic, .flags = .{ .proc = true }, .style = .grove });
    }
    g.fx(p, .{ .kind = .ring, .dur = 0.3, .radius = passive_radius, .color = def.abilities[0].color });
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const p = c.posOf(g, e);
    const team = c.teamOf(g, e);

    switch (ctx.slot) {
        0 => {
            // Q - Bramble Smash: close knockback + frontal shockwave
            const dir = c.dirTo(p, ctx.cursor);
            const rect_hits = c.effect.queryRect(g, e, team, p, dir.angle(), ctx.spell.def.range, q_half_width, .{});
            const close_hits = c.effect.queryCircle(g, e, team, p, q_close_radius, .{});

            var seen: [32]c.Entity = @splat(.none);
            var nseen: usize = 0;

            for (rect_hits.slice()) |dst| {
                if (c.kits.realmIsolated(g, e, dst)) continue;
                if (nseen < seen.len) {
                    seen[nseen] = dst;
                    nseen += 1;
                }
                g.hit(.{ .src = e, .dst = dst, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style });
                _ = c.effect.applyCc(g, e, dst, .knockup, q_knockup_dur, 0);
                c.effect.displaceUnit(g, dst, p, q_knockback);
            }
            for (close_hits.slice()) |dst| {
                if (c.kits.realmIsolated(g, e, dst)) continue;
                var dup = false;
                for (seen[0..nseen]) |prev| {
                    if (prev.eql(dst)) {
                        dup = true;
                        break;
                    }
                }
                if (dup) continue;
                g.hit(.{ .src = e, .dst = dst, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style });
                _ = c.effect.applyCc(g, e, dst, .knockup, q_knockup_dur, 0);
                c.effect.displaceUnit(g, dst, p, q_knockback);
            }
            g.fx(p, .{ .kind = .cone, .dur = 0.25, .radius = ctx.spell.def.range, .dir = dir.angle(), .width = 0.7, .color = ctx.spell.def.color });
        },
        1 => {
            // W - Twisted Advance: dash untargetably to target enemy (or escape toward cursor) and root
            const dir = c.dirTo(p, ctx.cursor);
            const dist = @min(ctx.spell.def.range, ctx.cursor.dist(p));
            const clamped_cursor = p.add(dir.mul(dist));
            const tgt = c.nearestEnemy(g, e, clamped_cursor, 200.0);
            h.kit.dyn.u[2] = @max(1, ctx.spell.rank);
            if (!tgt.isNone()) {
                const tp = c.posOf(g, tgt);
                const tu = g.w.get(tgt, .unit);
                const rad = if (tu) |u| u.radius else 0;
                if (tp.dist(p) <= ctx.spell.def.range + rad) {
                    if (g.w.get(e, .attack)) |at| at.target = tgt;
                    h.kit.dyn.u[1] = 1;
                    _ = c.effect.dashUnit(g, e, .{
                        .cursor = tp,
                        .range = ctx.spell.def.range + rad,
                        .speed = w_dash_speed,
                        .wall_mode = .cross_if_landable,
                    });
                    return;
                }
            }
            // Escape / free dash
            if (c.effect.dashUnit(g, e, .{
                .cursor = ctx.cursor,
                .range = ctx.spell.def.range,
                .speed = w_dash_speed,
                .wall_mode = .cross_if_landable,
            })) {
                h.kit.dyn.u[1] = 2;
            }
        },
        2 => {
            // E - Sapling Toss: spawn patrolling chasing sapling
            const dir = c.dirTo(p, ctx.cursor);
            const dist = @min(ctx.spell.def.range, ctx.cursor.dist(p));
            const drop_p = g.nav.snap(p.add(dir.mul(dist)));
            c.summon.killOldest(g, e, e_sapling_tag, e_max_saplings - 1);
            _ = c.summon.spawn(g, .{
                .owner = e,
                .team = team,
                .kind = .soldier,
                .p = drop_p,
                .ms = 420,
                .radius = 30,
                .ttl = e_sapling_ttl,
                .leash = 99999.0,
                .explode_dmg = ctx.dmg,
                .explode_radius = e_explode_radius,
                .explode_dtype = .magic,
                .untargetable = true,
                .tag = e_sapling_tag,
            });
            g.fx(drop_p, .{ .kind = .ring, .dur = 0.3, .radius = 120, .color = ctx.spell.def.color });
        },
        3 => {
            // R - Nature's Grasp: advancing bramble wall up to 3000 range
            const dir = c.dirTo(p, ctx.cursor);
            const start_p = p.sub(dir.mul(40.0));
            const dur = (ctx.spell.def.range + 40.0) / r_wall_speed;
            if (g.fields.spawnGroundZone(e, team, start_p, r_wall_half_width, dur, 0, 0, .magic)) |idx| {
                const f = &g.fields.list[idx];
                f.tag = r_wall_tag;
                f.p2 = dir;
                f.cc_amt = ctx.dmg;
                f.half_width = r_wall_half_width;
                f.tick_acc = 0;
            }
        },
        else => {},
    }
}

pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    if (g.aliveUnit(e) == null) {
        h.kit.dyn.u[1] = 0;
        return;
    }
    const p = c.posOf(g, e);
    const team = c.teamOf(g, e);

    // W - Twisted Advance homing / landing
    if (h.kit.dyn.u[1] == 1) {
        const at = g.w.get(e, .attack);
        const m = g.w.get(e, .mover);
        if (at != null and m != null and g.aliveUnit(at.?.target) != null) {
            const tgt = at.?.target;
            const tp = c.posOf(g, tgt);
            const dist = p.dist(tp);
            if (dist <= w_arrive_dist) {
                c.movement.stop(m.?);
                h.kit.dyn.u[1] = 0;
                applyWImpact(g, e, h, tgt);
            } else {
                const d = c.dirTo(p, tp);
                m.?.dash_vel = d.mul(w_dash_speed);
                m.?.dash_t = @max(c.dt, dist / w_dash_speed);
            }
        } else {
            if (m) |mv| c.movement.stop(mv);
            h.kit.dyn.u[1] = 0;
        }
    } else if (h.kit.dyn.u[1] == 2) {
        if (g.w.get(e, .mover)) |m| {
            if (m.dash_t <= 0) {
                h.kit.dyn.u[1] = 0;
                const near = c.nearestEnemy(g, e, p, 120.0);
                if (!near.isNone()) applyWImpact(g, e, h, near);
            }
        } else {
            h.kit.dyn.u[1] = 0;
        }
    }

    // E - Sapling patrol & chase AI
    var sq = g.w.query(&.{ .summon, .unit, .pos, .order });
    while (sq.next()) |sr| {
        const s = sr.get(.summon);
        const su = sr.get(.unit);
        if (!su.alive or !s.owner.eql(e) or s.tag != e_sapling_tag) continue;
        const spos = sr.get(.pos);
        const sorder = sr.get(.order);
        const tgt = c.nearestEnemy(g, e, spos.p, e_aggro_range);
        if (tgt.isNone()) {
            sorder.* = .{};
            continue;
        }
        const tp = c.posOf(g, tgt);
        const tu = g.w.get(tgt, .unit) orelse continue;
        if (spos.p.dist(tp) <= e_detonate_range + tu.radius) {
            const det_p = spos.p;
            c.summon.explode(g, sr.e);
            _ = c.circleHit(g, e, det_p, e_explode_radius, &def.abilities[2], 0, .slow, e_slow_dur, e_slow_amt, .{});
            g.fx(det_p, .{ .kind = .burst, .dur = 0.3, .radius = e_explode_radius, .color = def.abilities[2].color });
            su.alive = false;
            g.w.kill(sr.e);
        } else {
            sorder.* = .{ .kind = .move, .point = tp };
        }
    }

    // R - Nature's Grasp advancing bramble wall
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or f.left <= 0 or !f.owner.eql(e) or f.tag != r_wall_tag) continue;
        const from = f.p;
        const dir = f.p2;
        const perp = c.Vec2.init(-dir.y, dir.x);
        const step = r_wall_speed * c.dt;
        f.p = from.add(dir.mul(step));

        f.tick_acc -= c.dt;
        if (f.tick_acc <= 0) {
            f.tick_acc = 0.25;
            g.fx(f.p, .{ .kind = .beam, .dur = 0.25, .radius = 40, .to = f.p.add(perp.mul(f.half_width)), .color = def.abilities[3].color });
            g.fx(f.p, .{ .kind = .beam, .dur = 0.25, .radius = 40, .to = f.p.sub(perp.mul(f.half_width)), .color = def.abilities[3].color });
        }

        var uq = g.w.query(&.{ .unit, .pos, .health });
        while (uq.next()) |ur| {
            const uu = ur.get(.unit);
            if (uu.kind.structure() or !g.targetable(ur.e, team)) continue;
            if (c.kits.realmIsolated(g, e, ur.e)) continue;
            const rel = ur.get(.pos).p.sub(from);
            const e_front = rel.dot(dir) - uu.radius;
            if (e_front < 0.0 or e_front >= step) continue;
            if (@abs(rel.dot(perp)) > f.half_width + uu.radius) continue;

            g.hit(.{ .src = e, .dst = ur.e, .amount = f.cc_amt, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
            _ = c.effect.applyCc(g, e, ur.e, .knockup, r_knockup_dur, 0);
            pushLaterally(g, ur.e, from, dir, r_side_push);
        }
    }
}

pub fn aiCombo(
    g: *c.Game,
    e: c.Entity,
    h: *c.comp.Hero,
    st: *c.data.Stats,
    p: c.Vec2,
    slot: u8,
    a: *const c.data.Ability,
    tp: c.Vec2,
    vel: c.Vec2,
    dist: f32,
    ehp: *const c.comp.Health,
) bool {
    _ = st;
    _ = p;
    if (h.kit.dyn.u[1] != 0) return false;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        3 => if (dist <= 1800.0 and (ehp.hp < ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.75)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp.add(vel.mul(0.30)) } });
            return true;
        },
        2 => if (dist <= a.range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp.add(vel.mul(0.25)) } });
            return true;
        },
        1 => if (dist <= a.range * 0.95) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp } });
            return true;
        },
        0 => if (dist <= a.range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
            return true;
        },
        else => {},
    }
    return false;
}

test "maokai passive sap magic heals and recharges faster on spell casts" {
    const g = try c.testDuel(.maokai);
    defer g.destroy();
    const hero = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6510, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(hero, .hero).?;
    const hp = g.w.get(hero, .health).?;
    h.mp = g.w.get(hero, .stats).?.mp;
    hp.hp = hp.max * 0.5;
    const before_hp = hp.hp;

    try std.testing.expect(h.spell.alt_cd[0] <= 0);
    g.command(hero, .{ .attack = foe });
    c.runSim(g, 1.0);
    g.command(hero, .stop);
    try std.testing.expect(h.spell.alt_cd[0] > 0);
    try std.testing.expect(hp.hp > before_hp);

    const cd_before_cast = h.spell.alt_cd[0];
    g.command(hero, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.5);
    try std.testing.expect(h.spell.alt_cd[0] < cd_before_cast - 3.5);
}

test "maokai Q knockback and W untargetable root" {
    const g = try c.testDuel(.maokai);
    defer g.destroy();
    const hero = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6550, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(hero, .hero).?;
    h.mp = g.w.get(hero, .stats).?.mp;
    const fhp = g.w.get(foe, .health).?;
    fhp.hp = fhp.max;
    const start_dist = c.posOf(g, hero).dist(c.posOf(g, foe));

    // Q knocks foe away and deals damage
    g.command(hero, .{ .cast = .{ .slot = 0, .at = .{ .x = 6550, .y = 7000 } } });
    c.runSim(g, 0.6);
    try std.testing.expect(fhp.hp < fhp.max);
    try std.testing.expect(c.posOf(g, hero).dist(c.posOf(g, foe)) > start_dist + 100.0);

    // W dashes untargetably to foe and roots
    g.teleport(foe, .{ .x = 6850, .y = 7000 });
    g.tick();
    fhp.hp = fhp.max;
    g.command(hero, .{ .cast = .{ .slot = 1, .at = .{ .x = 6850, .y = 7000 } } });
    c.runSim(g, 0.1);
    try std.testing.expect(untargetable(g, hero, h));
    c.runSim(g, 0.5);
    try std.testing.expect(!untargetable(g, hero, h));
    try std.testing.expect(fhp.hp < fhp.max);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.root));
}

test "maokai E sapling chases and slows and R bramble wall advances and knocks up" {
    const g = try c.testDuel(.maokai);
    defer g.destroy();
    const hero = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 7100, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(hero, .hero).?;
    h.mp = g.w.get(hero, .stats).?.mp;
    const fhp = g.w.get(foe, .health).?;
    fhp.hp = fhp.max;

    // E throws sapling nearby at 6900; sapling chases foe at 7100 and explodes
    g.command(hero, .{ .cast = .{ .slot = 2, .at = .{ .x = 6900, .y = 7000 } } });
    c.runSim(g, 1.2);
    try std.testing.expect(fhp.hp < fhp.max);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));

    // R advancing wall reaches foe at 7100, deals damage, knocks up, and pushes aside
    g.teleport(hero, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 7100, .y = 7020 });
    g.tick();
    fhp.hp = fhp.max;
    h.mp = g.w.get(hero, .stats).?.mp;

    g.command(hero, .{ .cast = .{ .slot = 3, .at = .{ .x = 7100, .y = 7000 } } });
    c.runSim(g, 1.4);
    try std.testing.expect(fhp.hp < fhp.max);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.knockup));
    try std.testing.expect(@abs(c.posOf(g, foe).y - 7000.0) > 60.0);
}
