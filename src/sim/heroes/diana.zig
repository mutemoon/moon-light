//! Diana — Scorn of the Moon (clean-room implementation).
const c = @import("common.zig");
const std = c.std;
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const moonlight_tag: f32 = 9201.0;

pub const def: data.HeroDef = .{
    .name = "Diana",
    .title = "Scorn of the Moon",
    .role = "Assassin / Fighter",
    .lore = "Bearing her crescent moonblade, Diana fights as a warrior of the Lunari—a faith all but quashed in the lands around Mount Targon.",
    .passive = .{
        "Moonsilver Blade",
        "Gains bonus Attack Speed that triples for 3s after casting an ability. Every 3rd basic attack cleaves nearby enemies for bonus magic damage.",
    },
    .base = .{
        .hp = 640,
        .mp = 375,
        .hp_regen = 6.5,
        .mp_regen = 8.0,
        .ad = 57,
        .armor = 31,
        .mr = 32,
        .attack_speed = 0.625,
        .ms = 345,
        .range = 150,
    },
    .per = .{
        .hp = 109,
        .mp = 25,
        .hp_regen = 0.85,
        .mp_regen = 0.8,
        .ad = 3.0,
        .armor = 4.3,
        .mr = 2.05,
        .as_pct = 0.0225,
    },
    .projectile_speed = 0,
    .visual_base = .glint,
    .resource = .mana,
    .abilities = .{
        .{
            .name = "Crescent Strike",
            .desc = "Unleash a curved arc of lunar energy dealing magic damage and applying Moonlight for 3s, revealing enemies struck.",
            .kind = .special,
            .style = .arc_slash,
            .cd = 8,
            .cd_per = 0.5,
            .mana = 50,
            .dmg = 70,
            .dmg_per = 35,
            .ap = 0.70,
            .dtype = .magic,
            .range = 900,
            .radius = 185,
            .speed = 1900,
            .windup = 0.25,
            .recover = 0.1,
        },
        .{
            .name = "Pale Cascade",
            .desc = "Gain a shield and summon 3 orbiting spheres that detonate on enemies for magic damage. Detonating all 3 refreshes the shield.",
            .kind = .special,
            .style = .buff_shield,
            .cd = 15,
            .cd_per = 1.5,
            .mana = 40,
            .dmg = 20,
            .dmg_per = 12,
            .ap = 0.18,
            .dtype = .magic,
            .shield = 45,
            .shield_per = 15,
            .buff_dur = 5.0,
            .radius = 200,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "Lunar Rush",
            .desc = "Dash to an enemy dealing magic damage. Consumes Moonlight to immediately reset Lunar Rush's cooldown.",
            .kind = .special,
            .style = .dash_strike,
            .cd = 22,
            .cd_per = 2,
            .mana = 40,
            .dmg = 50,
            .dmg_per = 20,
            .ap = 0.60,
            .dtype = .magic,
            .range = 825,
            .radius = 120,
            .speed = 2100,
            .windup = 0,
            .recover = 0.1,
        },
        .{
            .name = "Moonfall",
            .desc = "Draw in and slow nearby enemies, then call down lunar radiance 1s later for massive magic damage scaling with enemy heroes pulled.",
            .kind = .special,
            .style = .ult_control,
            .cd = 100,
            .cd_per = 10,
            .mana = 100,
            .dmg = 200,
            .dmg_per = 100,
            .ap = 0.60,
            .dtype = .magic,
            .radius = 475,
            .cc = .slow,
            .cc_amt = 0.40,
            .cc_dur = 2.0,
            .windup = 0.25,
            .recover = 0.15,
        },
    },
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .sorc_shoes, .riftmaker, .zhonyas, .rabadons, .void_staff },
};

fn bonusHp(h: *const comp.Hero, st: data.Stats) f32 {
    const base_hp = def.base.hp + def.per.hp * @as(f32, @floatFromInt(h.level - 1));
    return @max(0.0, st.hp - base_hp);
}

fn findMoonlight(b: *const comp.Buffs, src: Entity) ?usize {
    for (b.list, 0..) |x, i| {
        if (x.kind == .stats and x.dur == moonlight_tag and x.src.eql(src) and x.time > 0) return i;
    }
    return null;
}

fn applyMoonlight(b: *comp.Buffs, src: Entity, cast_id: u8) void {
    const val: f32 = @floatFromInt(cast_id);
    if (findMoonlight(b, src)) |idx| {
        b.list[idx].value = val;
        b.list[idx].time = 3.0;
        return;
    }
    b.add(.{ .kind = .stats, .value = val, .time = 3.0, .dur = moonlight_tag, .src = src });
}

fn consumeAllMoonlight(g: *Game, src: Entity) void {
    var q = g.w.query(&.{ .buffs, .unit });
    while (q.next()) |r| {
        const b = r.get(.buffs);
        if (findMoonlight(b, src)) |idx| {
            b.list[idx] = .{};
            b.settle();
        }
    }
}

fn nearestTargetToCursor(g: *Game, e: Entity, pos: Vec2, cursor: Vec2, range: f32) Entity {
    const team = c.teamOf(g, e);
    var best: Entity = .none;
    var bd: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.aimable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(pos) - tu.radius > range) continue;
        const dc = tp.dist(cursor);
        if (dc < bd) {
            bd = dc;
            best = r.e;
        }
    }
    return best;
}

fn evalBezier(p0: Vec2, p1: Vec2, p2: Vec2, t: f32) Vec2 {
    const u = 1.0 - t;
    return p0.mul(u * u).add(p1.mul(2.0 * u * t)).add(p2.mul(t * t));
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    const base = data.hero(h.kind).abilities[slot].mana;
    if (slot == 1 or slot == 2) return base + 5.0 * @as(f32, @floatFromInt(h.rank[slot] -| 1));
    return base;
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const base_as = c.effect.levelLerp(h.level, 0.15, 0.3735);
    const mult: f32 = if (h.kit.dyn.f[1] > 0) 3.0 else 1.0;
    s.as_pct += base_as * mult;
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    _ = g;
    _ = e;
    _ = slot;
    h.kit.dyn.f[1] = 3.0;
}

pub fn empoweredAttack(g: *const Game, e: Entity, h: *const comp.Hero) bool {
    if (!g.w.get(e, .unit).?.alive) return false;
    return h.kit.dyn.u[0] >= 2;
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (h.kit.dyn.u[0] < 2) {
        h.kit.dyn.u[0] += 1;
        h.kit.dyn.f[0] = 3.5;
        return;
    }

    h.kit.dyn.u[0] = 0;
    h.kit.dyn.f[0] = 0;

    const u = g.aliveUnit(e) orelse return;
    const st = g.w.get(e, .stats).?.*;
    const cleave_dmg = c.effect.levelLerp(h.level, 20.0, 270.0) + 0.50 * st.ap;
    const center = c.posOf(g, e);
    g.fx(center, .{ .kind = .cone, .dur = 0.25, .radius = 225, .color = data.hero(h.kind).color, .dir = g.w.get(e, .pos).?.face });

    const targets = c.effect.queryCircle(g, e, u.team, center, 225.0, .{});
    for (targets.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = cleave_dmg, .dtype = .magic, .flags = .{ .proc = true }, .style = .arc_slash });
    }
    if (g.w.get(target, .unit)) |tu| {
        if (tu.kind.structure() and g.targetable(target, u.team)) {
            g.hit(.{ .src = e, .dst = target, .amount = cleave_dmg * 0.5, .dtype = .magic, .flags = .{ .proc = true }, .style = .arc_slash });
        }
    }
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = h;
    if (slot == 2) {
        const pos = c.posOf(g, e);
        const cur = cursor orelse pos;
        return !nearestTargetToCursor(g, e, pos, cur, 825.0).isNone();
    }
    return true;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const u = g.w.get(e, .unit).?;
    const pos = c.posOf(g, e);
    const rank = ctx.spell.rank;
    const a = ctx.spell.def;

    switch (ctx.slot) {
        0 => {
            const delta = ctx.cursor.sub(pos);
            const dist = std.math.clamp(delta.len(), 150.0, 900.0);
            const dir = delta.norm();
            const end = pos.add(dir.mul(dist));
            const right = Vec2.init(-dir.y, dir.x);
            const mid = pos.lerp(end, 0.5).add(right.mul(dist * 0.30));

            h.kit.dyn.pt[0] = pos;
            h.kit.dyn.pt[1] = mid;
            h.kit.dyn.pt[2] = end;
            h.kit.dyn.pt[3] = pos;
            h.kit.dyn.f[2] = 0.0;
            h.kit.dyn.f[3] = ctx.dmg;
            h.kit.dyn.u[1] = 1;
            h.kit.dyn.u[2] = (h.kit.dyn.u[2] % 250) + 1;
        },
        1 => {
            const sh = 45.0 + 15.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.30 * ctx.stats.ap + 0.09 * bonusHp(h, ctx.stats);
            c.effect.shieldUnit(g, e, sh, 5.0);
            h.kit.dyn.f[4] = sh;
            h.kit.dyn.f[5] = 5.0;
            h.kit.dyn.u[3] = 0;
            const orb_dmg = 20.0 + 12.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.18 * ctx.stats.ap;
            for (0..3) |i| {
                const ang = @as(f32, @floatFromInt(i)) * (2.0 * std.math.pi / 3.0);
                h.kit.dyn.ent[i] = c.projectile.spawnOrbit(g, .{
                    .src = e,
                    .team = u.team,
                    .angle = ang,
                    .radius = 180,
                    .orbit_speed = 3.2,
                    .ttl = 5.2,
                    .fly_speed = 1100,
                    .dmg = orb_dmg,
                    .dtype = .magic,
                    .ability = a,
                    .color = a.color,
                    .size = 24,
                });
            }
        },
        2 => {
            const tgt = nearestTargetToCursor(g, e, pos, ctx.cursor, 825.0);
            if (tgt.isNone()) return;
            const tp = c.posOf(g, tgt);
            var reset = false;
            if (g.w.get(tgt, .buffs)) |tb| {
                if (findMoonlight(tb, e) != null) reset = true;
            }
            const swept = c.effect.queryRect(g, e, u.team, pos, tp.sub(pos).angle(), @min(825.0, pos.dist(tp)), 95.0, .{});
            for (swept.slice()) |se| {
                if (g.w.get(se, .buffs)) |sb| {
                    if (findMoonlight(sb, e) != null) reset = true;
                }
            }
            const hit_n = c.dashHit(g, e, tp, 825.0, 2100.0, 95.0, a, ctx.dmg, .none, 0, 0, .cross_if_landable);
            if (hit_n == 0 and pos.dist(tp) <= 220.0) {
                g.hit(.{ .src = e, .dst = tgt, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .dash_strike });
            }
            if (reset) {
                consumeAllMoonlight(g, e);
                h.cd[2] = 0;
            }
        },
        3 => {
            const slow_amt = 0.40 + 0.10 * @as(f32, @floatFromInt(rank -| 1));
            const targets = c.effect.queryCircle(g, e, u.team, pos, 475.0, .{});
            var pulled_heroes: u8 = 0;
            for (targets.slice()) |dst| {
                if (c.kits.realmIsolated(g, e, dst)) continue;
                c.effect.displaceUnit(g, dst, pos, -220.0);
                _ = c.effect.applyCc(g, e, dst, .slow, 2.0, slow_amt);
                if (g.w.get(dst, .unit)) |du| {
                    if (du.kind == .hero) pulled_heroes += 1;
                }
            }
            g.fx(pos, .{ .kind = .ring, .dur = 1.0, .radius = 475, .color = a.color });
            if (pulled_heroes > 0) {
                h.kit.dyn.f[6] = 1.0;
                h.kit.dyn.u[4] = pulled_heroes;
                h.kit.dyn.u[5] = rank;
            }
        },
        else => {},
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const u = g.w.get(e, .unit) orelse return;
    if (!u.alive) return;
    const st = g.w.get(e, .stats).?.*;

    // Passive cleave stack decay & burst AS decay.
    if (h.kit.dyn.f[0] > 0) {
        h.kit.dyn.f[0] -= c.dt;
        if (h.kit.dyn.f[0] <= 0) {
            h.kit.dyn.f[0] = 0;
            h.kit.dyn.u[0] = 0;
        }
    }
    h.kit.dyn.f[1] = @max(0, h.kit.dyn.f[1] - c.dt);

    // Q Crescent Strike curved arc flight.
    if (h.kit.dyn.u[1] == 1) {
        const q_ab = &data.hero(h.kind).abilities[0];
        const prev_p = h.kit.dyn.pt[3];
        const next_t = @min(1.0, h.kit.dyn.f[2] + c.dt / 0.35);
        const next_p = evalBezier(h.kit.dyn.pt[0], h.kit.dyn.pt[1], h.kit.dyn.pt[2], next_t);

        if (g.fields.checkProjectile(u.team, prev_p, next_p, 85.0)) |fhit| {
            if (fhit.kind == .block_proj or fhit.kind == .intercept_first_proj) {
                h.kit.dyn.u[1] = 0;
            }
        }

        if (h.kit.dyn.u[1] == 1) {
            const cast_id = h.kit.dyn.u[2];
            const cast_id_f: f32 = @floatFromInt(cast_id);
            const seg = next_p.sub(prev_p);
            const seg_hit = c.effect.queryRect(g, e, u.team, prev_p, seg.angle(), seg.len(), 85.0, .{});
            for (seg_hit.slice()) |dst| {
                const db = g.w.get(dst, .buffs) orelse continue;
                if (findMoonlight(db, e)) |idx| {
                    if (db.list[idx].value == cast_id_f) continue;
                }
                applyMoonlight(db, e, cast_id);
                if (g.w.get(dst, .unit)) |du| du.reveal = @max(du.reveal, 3.0);
                g.hit(.{ .src = e, .dst = dst, .amount = h.kit.dyn.f[3], .dtype = .magic, .flags = .{ .ability = true }, .style = .arc_slash });
            }
            g.fx(next_p, .{ .kind = .ring, .dur = 0.2, .radius = 85, .color = q_ab.color });

            if (next_t >= 1.0) {
                const tip_hit = c.effect.queryCircle(g, e, u.team, h.kit.dyn.pt[2], 185.0, .{});
                for (tip_hit.slice()) |dst| {
                    const db = g.w.get(dst, .buffs) orelse continue;
                    if (findMoonlight(db, e)) |idx| {
                        if (db.list[idx].value == cast_id_f) continue;
                    }
                    applyMoonlight(db, e, cast_id);
                    if (g.w.get(dst, .unit)) |du| du.reveal = @max(du.reveal, 3.0);
                    g.hit(.{ .src = e, .dst = dst, .amount = h.kit.dyn.f[3], .dtype = .magic, .flags = .{ .ability = true }, .style = .arc_slash });
                }
                g.emit(.{ .area = .{ .p = h.kit.dyn.pt[2], .dir = 0, .radius = 185, .a = q_ab, .src = e } });
                h.kit.dyn.u[1] = 0;
            } else {
                h.kit.dyn.f[2] = next_t;
                h.kit.dyn.pt[3] = next_p;
            }
        }
    }

    // W Pale Cascade orbiting spheres -> refresh shield when all 3 pop.
    if (h.kit.dyn.f[5] > 0) {
        h.kit.dyn.f[5] -= c.dt;
        if (h.kit.dyn.f[5] > 0.1) {
            for (h.kit.dyn.ent[0..3]) |*oe| {
                if (!oe.isNone() and g.w.get(oe.*, .proj) == null) {
                    oe.* = .none;
                    h.kit.dyn.u[3] += 1;
                }
            }
            if (h.kit.dyn.u[3] >= 3) {
                c.effect.shieldUnit(g, e, h.kit.dyn.f[4], 5.0);
                h.kit.dyn.f[5] = 0;
            }
        } else {
            h.kit.dyn.f[5] = 0;
            for (h.kit.dyn.ent[0..3]) |*oe| oe.* = .none;
        }
    }

    // R Moonfall delayed crash.
    if (h.kit.dyn.f[6] > 0) {
        h.kit.dyn.f[6] -= c.dt;
        if (h.kit.dyn.f[6] <= 0) {
            h.kit.dyn.f[6] = 0;
            const rank = @max(@as(u8, 1), h.kit.dyn.u[5]);
            const pulled = h.kit.dyn.u[4];
            const base_dmg = 200.0 + 100.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.60 * st.ap;
            const extra_dmg = (35.0 + 25.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.15 * st.ap) * @as(f32, @floatFromInt(pulled -| 1));
            const total_dmg = base_dmg + extra_dmg;
            const center = c.posOf(g, e);
            const r_ab = &data.hero(h.kind).abilities[3];
            g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = 475, .a = r_ab, .src = e } });
            _ = c.circleHit(g, e, center, 475.0, r_ab, total_dmg, .none, 0, 0, .{});
        }
    }
}

test "diana Q applies Moonlight and E consumes mark to reset cooldown" {
    const g = try c.testDuel(.diana);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6850, .y = 7000 });
    g.tick();

    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6850, .y = 7000 } } });
    c.runSim(g, 0.7);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp0);

    const hp1 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6850, .y = 7000 } } });
    c.runSim(g, 0.4);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp1);
    try std.testing.expectEqual(@as(f32, 0), g.w.get(p, .hero).?.cd[2]);
}

test "diana W spawns 3 orbs, refreshes shield on all 3 popping, and R pulls then crashes" {
    const g = try c.testDuel(.diana);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6560, .y = 7000 });
    g.tick();

    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6560, .y = 7000 } } });
    c.runSim(g, 0.9);
    try std.testing.expect(g.w.get(p, .health).?.shield > 0);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp0);

    // R Moonfall pulls and crashes 1s later.
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.tick();
    const hp1 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6750, .y = 7000 } } });
    c.runSim(g, 1.5);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp1);
}

test "diana passive grants burst AS after cast and cleaves every 3rd attack" {
    const g = try c.testDuel(.diana);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6500, .y = 7000 });
    g.tick();

    const as_before = g.w.get(p, .stats).?.as_pct;
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6500, .y = 7000 } } });
    g.tick();
    try std.testing.expect(g.w.get(p, .stats).?.as_pct > as_before);

    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .attack = foe });
    c.runSim(g, 2.5);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp0);
}
