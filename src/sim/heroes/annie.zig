const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const std = c.std;

const pyro_max: u8 = 4;
const w_cone_half: f32 = 24.76 * std.math.pi / 180.0;
const e_dur: f32 = 3.0;
const e_ms_dur: f32 = 1.0;

const tibbers_tag: u8 = 1;
const tibbers_ttl: f32 = 45.0;
const tibbers_blast_r: f32 = 250.0;
const tibbers_aura_r: f32 = 350.0;
const tibbers_aura_interval: f32 = 0.5;
const tibbers_enrage_dur: f32 = 3.0;
const tibbers_base_ms: f32 = 350.0;
const tibbers_base_as: f32 = 0.625;

pub const def: data.HeroDef = .{
    .name = "安妮",
    .title = "黑暗之子",
    .role = "远程 · 爆发法师",
    .lore = "火苗跃动于小熊怀中，童声未落，烈焰已吞没战局。",
    .passive = .{ "嗜火", "每施放 4 次技能，下一次伤害技能将眩晕命中目标 1.25–1.75 秒" },
    .base = .{
        .hp = 560,
        .mp = 418,
        .hp_regen = 1.1,
        .mp_regen = 1.6,
        .ad = 50,
        .armor = 23,
        .mr = 30,
        .attack_speed = 0.61,
        .ms = 335,
        .range = 625,
    },
    .per = .{
        .hp = 99.33,
        .mp = 26.25,
        .hp_regen = 0.114,
        .mp_regen = 0.168,
        .ad = 2.75,
        .armor = 4.15,
        .mr = 1.35,
        .as_pct = 0.0136,
    },
    .projectile_speed = 1500,
    .abilities = .{
        .{
            .name = "碎裂之火",
            .desc = "投掷跟踪火球造成魔法伤害；击杀目标返还全部法力与 50% 冷却",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 4,
            .mana = 60,
            .dmg = 80,
            .dmg_per = 45,
            .ap = 0.80,
            .dtype = .magic,
            .range = 625,
            .speed = 1400,
            .windup = 0.25,
            .recover = 0.10,
        },
        .{
            .name = "焚烧",
            .desc = "向锥形区域喷吐烈焰，对范围内敌人造成魔法伤害",
            .kind = .special,
            .style = .arc_slash,
            .cd = 8,
            .mana = 70,
            .dmg = 70,
            .dmg_per = 40,
            .ap = 0.80,
            .dtype = .magic,
            .range = 600,
            .radius = w_cone_half,
            .windup = 0.25,
            .recover = 0.10,
        },
        .{
            .name = "熔岩护盾",
            .desc = "为自身或友军及提伯斯提供护盾与衰减移速；受击时对攻击者反弹魔法伤害",
            .kind = .special,
            .style = .buff_shield,
            .cd = 10,
            .mana = 60,
            .ap = 0.40,
            .dtype = .magic,
            .range = 800,
            .shield = 60,
            .shield_per = 35,
            .buff_dur = e_dur,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "召唤：提伯斯",
            .desc = "被动提供法术穿透；主动爆裂召唤提伯斯，带灼烧光环且安妮眩晕敌人或阵亡时狂暴",
            .kind = .special,
            .style = .ult_burst,
            .cd = 130,
            .cd_per = 15,
            .mana = 100,
            .dmg = 150,
            .dmg_per = 125,
            .ap = 0.75,
            .dtype = .magic,
            .range = 600,
            .radius = tibbers_blast_r,
            .windup = 0.25,
            .recover = 0,
        },
    },
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .sorc_shoes, .rabadons, .liandrys, .zhonyas, .void_staff, .rylais },
};

fn stunDur(level: u8) f32 {
    if (level >= 11) return 1.75;
    if (level >= 6) return 1.50;
    return 1.25;
}

fn consumeOrStack(h: *comp.Hero) bool {
    if (h.kit.dyn.u[0] >= pyro_max) {
        h.kit.dyn.u[0] = 0;
        return true;
    }
    h.kit.dyn.u[0] += 1;
    return false;
}

fn enrageTibbers(g: *Game, e: Entity, h: *comp.Hero) void {
    const tib = c.summon.findOwned(g, e, tibbers_tag) orelse return;
    h.kit.dyn.f[4] = tibbers_enrage_dur;
    if (g.w.get(tib, .buffs)) |tb| {
        tb.add(.{ .kind = .ms, .value = 1.0, .time = tibbers_enrage_dur, .dur = tibbers_enrage_dur, .src = e });
    }
    if (g.w.get(tib, .stats)) |tst| {
        tst.as_pct = 1.75;
        tst.ms = tibbers_base_ms * 2.0;
    }
}

fn pickEnemyNearCursor(g: *Game, src: Entity, origin: Vec2, cursor: Vec2, range: f32) Entity {
    const team = c.teamOf(g, src);
    var best: Entity = .none;
    var best_cur_d: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.aimable(r.e, team) or c.kits.realmIsolated(g, src, r.e)) continue;
        const p = r.get(.pos).p;
        if (p.dist(origin) - u.radius > range) continue;
        const cd = p.dist(cursor);
        if (cd < best_cur_d) {
            best_cur_d = cd;
            best = r.e;
        }
    }
    return best;
}

fn pickShieldTarget(g: *Game, src: Entity, origin: Vec2, cursor: Vec2, range: f32) Entity {
    const u = g.w.get(src, .unit) orelse return src;
    if (cursor.dist(origin) <= 220.0) return src;
    var best: Entity = src;
    var best_d: f32 = 250.0;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (!tu.alive or tu.team != u.team) continue;
        if (tu.kind != .hero and tu.kind != .summon) continue;
        if (r.e.eql(src)) continue;
        const p = r.get(.pos).p;
        if (p.dist(origin) > range + tu.radius) continue;
        const cd = p.dist(cursor);
        if (cd < best_d) {
            best_d = cd;
            best = r.e;
        }
    }
    return best;
}

fn applyMoltenShield(g: *Game, src: Entity, dst: Entity, amount: f32, dur: f32) void {
    c.effect.shieldUnit(g, dst, amount, dur);
    const b = g.w.get(dst, .buffs) orelse return;
    for (&b.list) |*bx| {
        if (bx.kind == .shield and bx.src.isNone() and bx.time > 0 and bx.value > 0) {
            bx.src = src;
        }
    }
}

fn tryReflectThorns(g: *Game, e: Entity, h: *comp.Hero, attacker: Entity) void {
    if (h.kit.dyn.f[0] <= 0 or h.kit.dyn.f[1] <= 0) return;
    if (attacker.isNone() or attacker.eql(e)) return;
    const u = g.w.get(e, .unit) orelse return;
    const au = g.w.get(attacker, .unit) orelse return;
    if (!au.alive or au.team == u.team or au.kind.structure()) return;
    if (c.kits.realmIsolated(g, e, attacker)) return;

    if (g.w.get(attacker, .hero)) |ah| {
        const bit: u8 = @as(u8, 1) << @intCast(ah.slot % 8);
        if (h.kit.dyn.u[3] & bit != 0) return;
        h.kit.dyn.u[3] |= bit;
    } else {
        if (h.kit.dyn.ent[2].eql(attacker)) return;
        h.kit.dyn.ent[2] = attacker;
    }

    const ea = &data.hero(h.kind).abilities[2];
    g.hit(.{ .src = e, .dst = attacker, .amount = h.kit.dyn.f[1], .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = ea.style });
}

fn qArrivedHit(g: *const Game, q_proj: Entity, dst: Entity) bool {
    if (q_proj.isNone()) return false;
    const qp = g.w.get(q_proj, .proj) orelse return false;
    const qpos = g.w.get(q_proj, .pos) orelse return false;
    return qp.target.eql(dst) and qpos.p.dist(qpos.prev) < 0.01;
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    const base = data.hero(h.kind).abilities[slot].mana;
    const r: f32 = @floatFromInt(h.rank[slot] -| 1);
    return switch (slot) {
        0, 1, 2 => base + 5.0 * r,
        else => base,
    };
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    if (h.rank[3] > 0) {
        s.magic_pen += 0.05 + 0.05 * @as(f32, @floatFromInt(h.rank[3]));
    }
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    if (slot == 0) {
        const my_pos = c.posOf(g, e);
        const a = &data.hero(h.kind).abilities[0];
        if (cursor) |cur| {
            return !pickEnemyNearCursor(g, e, my_pos, cur, a.range + 60.0).isNone();
        }
        return !c.nearestEnemy(g, e, my_pos, a.range).isNone();
    }
    return true;
}

pub fn intercept(g: *Game, e: Entity, _: *comp.Hero, slot: u8, cursor: Vec2) bool {
    if (slot != 3) return false;
    if (g.w.get(e, .buffs)) |b| if (c.effect.blocksCast(b)) return false;
    const tib = c.summon.findOwned(g, e, tibbers_tag) orelse return false;
    const u = g.w.get(e, .unit) orelse return false;
    const order = g.w.get(tib, .order) orelse return false;
    const tgt = pickEnemyNearCursor(g, e, cursor, cursor, 160.0);
    if (!tgt.isNone() and g.aimable(tgt, u.team)) {
        order.* = .{ .kind = .attack, .target = tgt };
    } else {
        order.* = .{ .kind = .move, .point = g.nav.snap(cursor) };
    }
    return true;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const u = g.w.get(e, .unit) orelse return;
    const my_pos = c.posOf(g, e);
    const a = ctx.spell.def;

    switch (ctx.spell.origin_slot) {
        0 => {
            var target = pickEnemyNearCursor(g, e, my_pos, ctx.cursor, a.range + 60.0);
            if (target.isNone()) target = c.nearestEnemy(g, e, my_pos, a.range);
            if (target.isNone()) return;
            const proj = c.projectile.spawnHoming(g, .{
                .src = e,
                .team = u.team,
                .start = my_pos,
                .target = target,
                .speed = a.speed,
                .dmg = ctx.dmg,
                .dtype = .magic,
                .flags = .{ .ability = true },
                .ability = a,
                .color = a.color,
                .size = 24,
            });
            const stun = consumeOrStack(h);
            h.kit.dyn.ent[1] = proj;
            h.kit.dyn.u[1] = if (stun) 1 else 0;
            h.kit.dyn.u[2] = ctx.spell.rank;
        },
        1 => {
            const stun = consumeOrStack(h);
            const dir = c.dirTo(my_pos, ctx.cursor);
            g.emit(.{ .area = .{ .p = my_pos, .dir = dir.angle(), .radius = a.range, .a = a, .src = e } });
            const targets = c.effect.queryCone(g, e, u.team, my_pos, dir.angle(), a.range, a.radius, .{});
            const cc: data.Cc = if (stun) .stun else .none;
            const sd: f32 = if (stun) stunDur(h.level) else 0;
            const hit_n = c.strikeList(g, e, targets, a, ctx.dmg, cc, sd, 1.0);
            if (stun and hit_n > 0) enrageTibbers(g, e, h);
        },
        2 => {
            if (h.kit.dyn.u[0] < pyro_max) h.kit.dyn.u[0] += 1;
            const tgt = pickShieldTarget(g, e, my_pos, ctx.cursor, a.range);
            const r_f: f32 = @floatFromInt(ctx.spell.rank -| 1);
            const sh_val = a.shield + a.shield_per * r_f + a.ap * ctx.stats.ap;
            const ms_val = c.effect.levelLerp(h.level, 0.20, 0.5353);
            const thorns = 25.0 + 10.0 * r_f + 0.40 * ctx.stats.ap;

            applyMoltenShield(g, e, tgt, sh_val, e_dur);
            if (g.w.get(tgt, .buffs)) |tb| {
                tb.add(.{ .kind = .ms, .value = ms_val, .time = e_ms_dur, .dur = e_ms_dur, .src = e });
            }
            g.emit(.{ .area = .{ .p = c.posOf(g, tgt), .dir = 0, .radius = 120, .a = a, .src = e } });
            if (c.summon.findOwned(g, e, tibbers_tag)) |tib| {
                if (!tgt.eql(tib)) {
                    applyMoltenShield(g, e, tib, sh_val, e_dur);
                    if (g.w.get(tib, .buffs)) |tb| {
                        tb.add(.{ .kind = .ms, .value = ms_val, .time = e_ms_dur, .dur = e_ms_dur, .src = e });
                    }
                }
            }

            h.kit.dyn.ent[3] = tgt;
            h.kit.dyn.f[0] = e_dur;
            h.kit.dyn.f[1] = thorns;
            h.kit.dyn.f[2] = g.time;
            h.kit.dyn.u[3] = 0;
            h.kit.dyn.ent[2] = .none;
        },
        3 => {
            const stun = consumeOrStack(h);
            const to = ctx.cursor.sub(my_pos);
            const dir = c.dirTo(my_pos, ctx.cursor);
            const cast_pos = g.nav.snap(my_pos.add(dir.mul(@min(to.len(), a.range))));

            g.fields.clearSlot(g, e, 3);
            c.summon.killOldest(g, e, tibbers_tag, 0);

            const r_idx = c.rankIdx(ctx.spell.rank, 3);
            const r_f: f32 = @floatFromInt(r_idx);
            const tib_hp = 1300.0 + 900.0 * r_f + 0.75 * ctx.stats.ap;
            const tib_ad = 50.0 + 25.0 * r_f + 0.15 * ctx.stats.ap;
            const tib_def = 30.0 + 20.0 * r_f;

            const tib = c.summon.spawn(g, .{
                .owner = e,
                .team = u.team,
                .kind = .pet,
                .p = cast_pos,
                .hp = tib_hp,
                .ad = tib_ad,
                .armor = tib_def,
                .mr = tib_def,
                .ms = tibbers_base_ms,
                .range = 150,
                .attack_speed = tibbers_base_as,
                .radius = 55,
                .ttl = tibbers_ttl,
                .leash = 2000,
                .tag = tibbers_tag,
            });
            h.kit.dyn.ent[0] = tib;
            h.kit.dyn.u[4] = ctx.spell.rank;
            h.kit.dyn.f[3] = 0;

            if (g.fields.allocSlot()) |idx| {
                g.fields.list[idx] = .{
                    .kind = .ground_zone,
                    .owner = e,
                    .target = tib,
                    .team = u.team,
                    .p = cast_pos,
                    .radius = tibbers_aura_r,
                    .left = tibbers_ttl,
                    .dur = tibbers_ttl,
                    .follow_target = true,
                    .slot = 3,
                };
            }

            g.emit(.{ .area = .{ .p = cast_pos, .dir = 0, .radius = tibbers_blast_r, .a = a, .src = e } });
            const targets = c.effect.queryCircle(g, e, u.team, cast_pos, tibbers_blast_r, .{});
            const cc: data.Cc = if (stun) .stun else .none;
            const sd: f32 = if (stun) stunDur(h.level) else 0;
            const hit_n = c.strikeList(g, e, targets, a, ctx.dmg, cc, sd, 1.0);
            if (stun and hit_n > 0) enrageTibbers(g, e, h);
        },
        else => {},
    }
}

pub fn onHurt(g: *Game, e: Entity, h: *comp.Hero, _: f32, _: f32, _: data.DamageType) void {
    if (h.kit.dyn.f[0] <= 0 or !h.kit.dyn.ent[3].eql(e)) return;
    const hp = g.w.get(e, .health) orelse return;
    tryReflectThorns(g, e, h, hp.last_src);
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, _: f32, flags: comp.DamageFlags) void {
    if (flags.proc or !flags.ability or tu.kind.structure()) return;
    if (h.kit.dyn.u[1] != 1) return;
    if (!qArrivedHit(g, h.kit.dyn.ent[1], dst)) return;

    h.kit.dyn.u[1] = 0;
    if (c.effect.applyCc(g, src, dst, .stun, stunDur(h.level), 1.0)) {
        enrageTibbers(g, src, h);
    }
}

pub fn onKill(g: *Game, killer: Entity, kh: *comp.Hero, victim: Entity, _: data.UnitKind) void {
    if (!qArrivedHit(g, kh.kit.dyn.ent[1], victim)) return;
    const q_rank = @max(@as(u8, 1), kh.kit.dyn.u[2]);
    const mana_refund = 60.0 + 5.0 * @as(f32, @floatFromInt(q_rank - 1));
    const max_mp = if (g.w.get(killer, .stats)) |st| st.mp else kh.mp + mana_refund;
    kh.mp = @min(max_mp, kh.mp + mana_refund);
    kh.cd[0] *= 0.5;
    kh.kit.dyn.ent[1] = .none;
    kh.kit.dyn.u[1] = 0;
}

pub fn onDeath(g: *Game, e: Entity, h: *comp.Hero) void {
    h.kit.dyn.u[0] = 0;
    h.kit.dyn.u[1] = 0;
    enrageTibbers(g, e, h);
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    // Clean up resolved/expired Q projectile tracking after damage/kill hooks
    const q_proj = h.kit.dyn.ent[1];
    if (!q_proj.isNone()) {
        const keep = if (g.w.get(q_proj, .proj)) |qp| blk: {
            if (qp.reflected or !qp.src.eql(e)) break :blk false;
            const qpos = g.w.get(q_proj, .pos) orelse break :blk false;
            break :blk qpos.p.dist(qpos.prev) >= 0.01;
        } else false;
        if (!keep) {
            h.kit.dyn.ent[1] = .none;
            h.kit.dyn.u[1] = 0;
        }
    }

    // E Molten Shield timer & ally-target thorns monitoring
    if (h.kit.dyn.f[0] > 0) {
        const tgt = h.kit.dyn.ent[3];
        if (!tgt.isNone() and !tgt.eql(e)) {
            if (g.w.get(tgt, .health)) |thp| {
                if (thp.last_hit >= g.time - c.dt * 0.5 and thp.last_hit > h.kit.dyn.f[2]) {
                    h.kit.dyn.f[2] = thp.last_hit;
                    tryReflectThorns(g, e, h, thp.last_src);
                }
            }
        }
        h.kit.dyn.f[0] = @max(0.0, h.kit.dyn.f[0] - c.dt);
        if (h.kit.dyn.f[0] <= 0) {
            h.kit.dyn.ent[3] = .none;
            h.kit.dyn.u[3] = 0;
            h.kit.dyn.ent[2] = .none;
        }
    }

    // Tibbers burning aura & enrage stats
    if (c.summon.findOwned(g, e, tibbers_tag)) |tib| {
        h.kit.dyn.ent[0] = tib;
        if (h.kit.dyn.f[4] > 0) h.kit.dyn.f[4] = @max(0.0, h.kit.dyn.f[4] - c.dt);
        if (g.w.get(tib, .stats)) |tst| {
            var ms_bonus: f32 = 0;
            var slow: f32 = 0;
            if (g.w.get(tib, .buffs)) |tb| {
                for (tb.list) |bx| switch (bx.kind) {
                    .ms => ms_bonus = @max(ms_bonus, if (bx.dur > 0) bx.value * (bx.time / bx.dur) else bx.value),
                    .slow => slow = @max(slow, bx.value),
                    else => {},
                };
            }
            tst.as_pct = if (h.kit.dyn.f[4] > 0) 1.75 else 0.0;
            tst.ms = tibbers_base_ms * (1.0 + ms_bonus) * (1.0 - slow);
        }

        h.kit.dyn.f[3] += c.dt;
        if (h.kit.dyn.f[3] >= tibbers_aura_interval) {
            h.kit.dyn.f[3] -= tibbers_aura_interval;
            const u = g.w.get(e, .unit) orelse return;
            const st = g.w.get(e, .stats).?.*;
            const ra = &data.hero(h.kind).abilities[3];
            const r_f: f32 = @floatFromInt(@max(@as(u8, 1), h.kit.dyn.u[4]) - 1);
            const aura_dmg = (10.0 + 5.0 * r_f + 0.06 * st.ap);
            const tpos = c.posOf(g, tib);
            const hits = c.effect.queryCircle(g, e, u.team, tpos, tibbers_aura_r, .{});
            for (hits.slice()) |dst| {
                g.hit(.{ .src = e, .dst = dst, .amount = aura_dmg, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = ra.style });
            }
        }
    } else {
        h.kit.dyn.ent[0] = .none;
        h.kit.dyn.f[4] = 0;
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    _ = vel;
    if (slot == 3 and c.summon.findOwned(g, e, tibbers_tag) != null) return false;
    if (slot == 2) {
        if (dist <= 650.0 and (h.kit.dyn.u[0] == 3 or g.w.get(e, .health).?.hp < g.w.get(e, .health).?.max * 0.9)) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = p } });
            return true;
        }
        return false;
    }
    if (dist <= a.range * 0.95) {
        if (slot == 3 and ehp.hp > ehp.max * 0.92 and h.kit.dyn.u[0] < pyro_max) return false;
        _ = st;
        g.command(e, .{ .cast = .{ .slot = slot, .at = tp } });
        return true;
    }
    return false;
}

test "annie pyromania stuns every 4th cast and Q refunds mana and half CD on kill" {
    const g = try c.testDuel(.annie);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();

    // Cast 4 spells (Q, W, E, Q) to reach 4 Pyromania stacks
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.5);
    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.4);
    g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, p) } });
    c.runSim(g, 0.1);
    c.runSim(g, 4.0);
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.6);

    const h = g.w.get(p, .hero).?;
    try std.testing.expectEqual(@as(u8, 4), h.kit.dyn.u[0]);
    try std.testing.expect(!g.w.get(foe, .buffs).?.has(.stun));

    // Next damaging W consumes stacks and stuns foe
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();
    c.runSim(g, 5.0);
    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.45);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));
    try std.testing.expectEqual(@as(u8, 0), h.kit.dyn.u[0]);

    // Q kill refund: spawn low-HP enemy minion in range
    const creep = g.w.spawnWith(.{
        .pos = comp.Position{ .p = .{ .x = 6650, .y = 7000 }, .prev = .{ .x = 6650, .y = 7000 } },
        .unit = comp.Unit{ .kind = .melee, .team = 1, .radius = 35 },
        .health = comp.Health{ .hp = 20, .max = 400 },
        .stats = data.Stats{ .hp = 400 },
        .buffs = comp.Buffs{},
    });
    g.tick();
    h.mp = 500;
    const mp_before = h.mp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, creep) } });
    c.runSim(g, 0.6);
    try std.testing.expect(g.aliveUnit(creep) == null);
    try std.testing.expect(h.mp >= mp_before - 5.0);
    try std.testing.expect(h.cd[0] < 2.2);
}

test "annie E shields, hastes, and reflects magic thorns once per attacker" {
    const g = try c.testDuel(.annie);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();

    const foe_hp0 = g.w.get(foe, .health).?.hp;
    const base_ms = g.w.get(p, .stats).?.ms;
    g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, p) } });
    g.tick();
    try std.testing.expect(g.w.get(p, .health).?.shield > 100);
    try std.testing.expect(g.w.get(p, .stats).?.ms > base_ms * 1.3);
    var has_src_shield = false;
    for (g.w.get(p, .buffs).?.list) |bx| {
        if (bx.kind == .shield and bx.src.eql(p) and bx.time > 0) has_src_shield = true;
    }
    try std.testing.expect(has_src_shield);

    g.hit(.{ .src = foe, .dst = p, .amount = 50, .dtype = .physical, .flags = .{ .basic = true } });
    g.tick();
    const foe_hp1 = g.w.get(foe, .health).?.hp;
    try std.testing.expect(foe_hp1 < foe_hp0 - 30);

    // Second hit from same attacker does not trigger thorns again
    g.hit(.{ .src = foe, .dst = p, .amount = 50, .dtype = .physical, .flags = .{ .basic = true } });
    g.tick();
    try std.testing.expect(g.w.get(foe, .health).?.hp >= foe_hp1 - 1.0);
}

test "annie R summons Tibbers pet with burn aura and enrage on stun" {
    const g = try c.testDuel(.annie);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();

    const h = g.w.get(p, .hero).?;
    h.kit.dyn.u[0] = 4; // primed Pyromania
    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.35);

    const tib = c.summon.findOwned(g, p, 1);
    try std.testing.expect(tib != null);
    var has_aura_field = false;
    for (g.fields.list) |fx| {
        if (fx.kind == .ground_zone and fx.owner.eql(p) and fx.slot == 3 and fx.target.eql(tib.?)) has_aura_field = true;
    }
    try std.testing.expect(has_aura_field);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));
    try std.testing.expect(h.kit.dyn.f[4] > 2.0);
    try std.testing.expect(g.w.get(tib.?, .stats).?.as_pct > 1.0);

    const hp_after_blast = g.w.get(foe, .health).?.hp;
    try std.testing.expect(hp0 - hp_after_blast > 200);
    c.runSim(g, 1.5);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_after_blast - 20);
}
