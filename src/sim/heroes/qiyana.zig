const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const std = c.std;

const elem_none: u8 = 0;
const elem_ice: u8 = 1;
const elem_rock: u8 = 2;
const elem_brush: u8 = 3;

const passive_cd: f32 = 25.0;
const q_base_range: f32 = 525;
const q_elem_range: f32 = 750;
const w_grab_range: f32 = 1100;
const w_dash_range: f32 = 300;
const e_dash_range: f32 = 650;
const r_range: f32 = 875;

pub const def: data.HeroDef = .{
    .name = "Qiyana",
    .title = "Empress of the Elements",
    .role = "Assassin",
    .lore = "Master of Ixtal's elemental arts, bending river, stone, and brush to her imperial will.",
    .passive = .{ "Royal Privilege", "First attack or ability against each enemy deals bonus physical damage; grabbing a new element resets this cooldown." },
    .base = .{ .hp = 590, .mp = 375, .hp_regen = 1.2, .mp_regen = 1.6, .ad = 66, .armor = 31, .mr = 32, .attack_speed = 0.688, .ms = 335, .range = 150 },
    .per = .{ .hp = 124, .mp = 50, .hp_regen = 0.18, .mp_regen = 0.14, .ad = 3.1, .armor = 4.7, .mr = 2.05, .as_pct = 0.021 },
    .projectile_speed = 0,
    .visual_base = .ash,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .ionian_boots, .eclipse, .bastionbreaker, .black_cleaver, .deaths_dance },
    .abilities = .{
        .{
            .name = "Edge of Ixtal",
            .desc = "Slashes forward, unleashing held Element: Ice roots, Rock executes below 50% HP, Brush grants invisible stealth.",
            .kind = .special,
            .style = .arc_slash,
            .cd = 7,
            .mana = 35,
            .dmg = 70,
            .dmg_per = 30,
            .ad = 0.85,
            .dtype = .physical,
            .range = q_elem_range,
            .radius = 80,
            .windup = 0.18,
            .recover = 0.08,
        },
        .{
            .name = "Terrashape",
            .desc = "Dashes and draws an Element from River (Ice), Wall (Rock), or Brush (Grass), resetting Q and granting AS, MS, and magic on-hit.",
            .kind = .special,
            .style = .dash_strike,
            .cd = 7,
            .mana = 25,
            .range = w_grab_range,
            .speed = 1350,
            .windup = 0.05,
            .recover = 0.05,
        },
        .{
            .name = "Audacity",
            .desc = "Dashes a fixed distance through an enemy for physical damage; Q cast during the dash auto-aims at the target.",
            .kind = .special,
            .style = .dash_strike,
            .cd = 11,
            .cd_per = 1,
            .mana = 40,
            .dmg = 50,
            .dmg_per = 40,
            .ad = 0.50,
            .dtype = .physical,
            .range = e_dash_range,
            .speed = 1650,
            .windup = 0.05,
            .recover = 0.05,
        },
        .{
            .name = "Supreme Display of Talent",
            .desc = "Launches a wind blast knocking enemies back; detonates along wall, river, or brush for % max HP burst and stun.",
            .kind = .special,
            .style = .ult_control,
            .cd = 120,
            .mana = 100,
            .dmg = 100,
            .dmg_per = 100,
            .ad = 1.25,
            .dtype = .physical,
            .range = r_range,
            .radius = 280,
            .windup = 0.25,
            .recover = 0.1,
        },
    },
};

fn bonusAd(h: *const comp.Hero, st: data.Stats) f32 {
    const d = data.hero(h.kind);
    return @max(0.0, st.ad - (d.base.ad + d.per.ad * @as(f32, @floatFromInt(h.level - 1))));
}

fn passiveDmg(h: *const comp.Hero, st: data.Stats) f32 {
    return c.effect.levelLerp(h.level, 15, 91) + 0.30 * bonusAd(h, st) + 0.30 * st.ap;
}

fn isPassiveReady(h: *const comp.Hero, dst: Entity) bool {
    const d = c.dynConst(h);
    for (0..3) |i| {
        if (d.ent[i].eql(dst) and d.f[i] > 0) return false;
    }
    return true;
}

fn markPassiveUsed(h: *comp.Hero, dst: Entity) void {
    const d = c.dyn(h);
    var free_idx: ?usize = null;
    var min_idx: usize = 0;
    var min_t: f32 = 1e9;
    for (0..3) |i| {
        if (d.ent[i].eql(dst)) {
            d.f[i] = passive_cd;
            return;
        }
        if (d.ent[i].isNone() or d.f[i] <= 0) {
            if (free_idx == null) free_idx = i;
        } else if (d.f[i] < min_t) {
            min_t = d.f[i];
            min_idx = i;
        }
    }
    const idx = free_idx orelse min_idx;
    d.ent[idx] = dst;
    d.f[idx] = passive_cd;
}

fn resetPassiveAll(h: *comp.Hero) void {
    const d = c.dyn(h);
    for (0..3) |i| {
        d.ent[i] = .none;
        d.f[i] = 0;
    }
}

fn classifyPoint(p: Vec2) ?u8 {
    const pm = p.mul(1.0 / c.game.map.unit_per_m);
    if (c.game.map.terrain.brushAt(pm) != 0 or c.game.map.terrain.brush(pm) <= 0.35) return elem_brush;
    if (c.game.map.terrain.water(pm) <= 0.35) return elem_ice;
    if (c.game.map.terrain.wall(pm) <= 0.85) return elem_rock;
    return null;
}

fn nearMatchingTerrain(p: Vec2, elem: u8) bool {
    const pm = p.mul(1.0 / c.game.map.unit_per_m);
    return switch (elem) {
        elem_ice => c.game.map.terrain.water(pm) <= 1.8,
        elem_rock => c.game.map.terrain.wall(pm) <= 2.2,
        elem_brush => c.game.map.terrain.brushAt(pm) != 0 or c.game.map.terrain.brush(pm) <= 1.8,
        else => false,
    };
}

fn pickElement(from: Vec2, cursor: Vec2) u8 {
    const delta = cursor.sub(from);
    const len = @min(delta.len(), w_grab_range);
    const target_p = from.add(c.dirTo(from, cursor).mul(len));
    if (classifyPoint(target_p)) |el| return el;

    for ([2]f32{ 180, 360 }) |rad| {
        for (0..8) |i| {
            const ang = @as(f32, @floatFromInt(i)) * (std.math.pi * 0.25);
            if (classifyPoint(target_p.add(Vec2.fromAngle(ang).mul(rad)))) |el| return el;
        }
    }
    if (classifyPoint(from)) |el| return el;
    return elem_rock;
}

pub fn canCastDuringDash(h: *const comp.Hero, slot: u8) bool {
    return slot == 0 and c.dynConst(h).u[1] == 1;
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const d = c.dynConst(h);
    if (d.u[0] != elem_none and h.rank[1] > 0) {
        const rk = @as(f32, @floatFromInt(h.rank[1] -| 1));
        s.as_pct += 0.05 + 0.05 * rk;
        s.ms *= 1.0 + 0.03 + 0.02 * rk;
    }
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    const d = c.dyn(h);
    if (slot != 0 and d.f[5] > 0) {
        d.f[5] = 0;
        if (g.w.get(e, .unit)) |u| u.stealth = .none;
        if (g.w.get(e, .buffs)) |b| b.remove(.ms);
    }
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    const d = c.dynConst(h);
    const st = g.w.get(e, .stats).?.*;
    var mod: c.kit_api.BasicAttackMod = .{};
    if (d.u[0] != elem_none and h.rank[1] > 0) {
        const rk = @as(f32, @floatFromInt(h.rank[1] -| 1));
        mod.magic_bonus = 8.0 + 14.0 * rk + 0.10 * bonusAd(h, st) + 0.45 * st.ap;
    }
    if (g.w.get(target, .unit)) |tu| {
        if (!tu.kind.structure() and isPassiveReady(h, target)) {
            mod.extra_phys = passiveDmg(h, st);
        }
    }
    return mod;
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const d = c.dyn(h);
    d.f[5] = 0;
    if (g.w.get(target, .unit)) |tu| {
        if (!tu.kind.structure() and isPassiveReady(h, target)) {
            markPassiveUsed(h, target);
        }
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (flags.proc or !flags.ability or tu.kind.structure()) return;
    if (isPassiveReady(h, dst)) {
        markPassiveUsed(h, dst);
        const st = g.w.get(src, .stats).?.*;
        g.hit(.{ .src = src, .dst = dst, .amount = passiveDmg(h, st), .dtype = .physical, .flags = .{ .ability = true, .proc = true } });
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const u = g.w.get(e, .unit).?;
    const pos = c.posOf(g, e);

    for (d.f[0..3]) |*t| {
        if (t.* > 0) t.* = @max(0.0, t.* - c.dt);
    }

    if (d.f[5] > 0) {
        d.f[5] = @max(0.0, d.f[5] - c.dt);
        if (d.f[5] <= 0 or u.stealth != .invisible) {
            d.f[5] = 0;
            if (u.stealth == .invisible) u.stealth = .none;
        }
    }

    if (d.f[6] > 0) {
        d.f[6] = @max(0.0, d.f[6] - c.dt);
        if (d.f[6] <= 0) {
            d.u[1] = 0;
            d.ent[3] = .none;
        }
    }

    if (d.u[0] != elem_none and nearMatchingTerrain(pos, d.u[0])) {
        if (g.w.get(e, .buffs)) |b| {
            const rk = @as(f32, @floatFromInt(h.rank[1] -| 1));
            b.add(.{ .kind = .ms, .value = 0.05 + 0.02 * rk, .time = 0.25 });
        }
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const u = g.w.get(e, .unit).?;
    const pos = g.w.get(e, .pos).?;
    const a = ctx.spell.def;
    const rk = @as(f32, @floatFromInt(ctx.spell.rank -| 1));
    const bad = bonusAd(h, ctx.stats);

    switch (ctx.slot) {
        0 => {
            var aim_p = ctx.cursor;
            if (d.u[1] == 1 and !d.ent[3].isNone() and g.aliveUnit(d.ent[3]) != null) {
                aim_p = c.posOf(g, d.ent[3]);
            }
            const dir = c.dirTo(pos.p, aim_p);
            pos.face = dir.angle();
            const elem = d.u[0];
            d.u[0] = elem_none;
            const q_dmg = 70.0 + 30.0 * rk + 0.85 * bad;
            const range: f32 = if (elem == elem_none) q_base_range else q_elem_range;
            const half_w: f32 = if (elem == elem_none) 75.0 else 85.0;

            const targets = c.effect.queryRect(g, e, u.team, pos.p, dir.angle(), range, half_w, .{});
            for (targets.slice()) |tgt| {
                if (c.kits.realmIsolated(g, e, tgt)) continue;
                var hit_dmg = q_dmg;
                if (elem == elem_rock) {
                    if (g.w.get(tgt, .health)) |thp| {
                        if (thp.hp < thp.max * 0.50) hit_dmg *= 1.60;
                    }
                }
                g.hit(.{ .src = e, .dst = tgt, .amount = hit_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = a.style });
                if (elem == elem_ice) {
                    _ = c.effect.applyCc(g, e, tgt, .root, 0.5, 1);
                    _ = c.effect.applyCc(g, e, tgt, .slow, 1.0, 0.20);
                }
            }
            if (elem == elem_ice) {
                const zone_p = pos.p.add(dir.mul(range * 0.65));
                _ = g.fields.spawnGroundZone(e, u.team, zone_p, 150, 1.2, 0.6, 15.0 + 5.0 * rk, .magic);
            } else if (elem == elem_brush) {
                u.stealth = .invisible;
                u.reveal = 0;
                d.f[5] = 3.0;
                if (g.w.get(e, .buffs)) |b| b.add(.{ .kind = .ms, .value = 0.20, .time = 3.0 });
                const trail_p = pos.p.add(dir.mul(220));
                _ = g.fields.spawnGroundZone(e, u.team, trail_p, 180, 3.0, 1.0, 0, .physical);
            }
            g.emit(.{ .area = .{ .p = pos.p.add(dir.mul(range * 0.5)), .dir = dir.angle(), .radius = 160, .a = a, .src = e } });
        },
        1 => {
            const new_elem = pickElement(pos.p, ctx.cursor);
            if (new_elem != d.u[0]) resetPassiveAll(h);
            d.u[0] = new_elem;
            h.cd[0] = 0;
            _ = c.effect.dashUnit(g, e, .{ .cursor = ctx.cursor, .range = w_dash_range, .speed = 1350, .wall_mode = .cross_if_landable });
        },
        2 => {
            const hero_t = c.nearestHero(g, e, ctx.cursor, 400);
            const tgt = if (!hero_t.isNone() and c.posOf(g, hero_t).dist(pos.p) <= e_dash_range)
                hero_t
            else blk: {
                const any_t = c.nearestEnemy(g, e, ctx.cursor, 400);
                if (!any_t.isNone() and c.posOf(g, any_t).dist(pos.p) <= e_dash_range) break :blk any_t;
                break :blk c.nearestEnemy(g, e, pos.p, e_dash_range);
            };
            const dest = if (!tgt.isNone()) c.posOf(g, tgt) else ctx.cursor;
            const dir = c.dirTo(pos.p, dest);
            const dash_end = pos.p.add(dir.mul(e_dash_range));
            d.ent[3] = tgt;
            d.u[1] = 1;
            d.f[6] = 0.55;
            _ = c.effect.dashUnit(g, e, .{ .cursor = dash_end, .range = e_dash_range, .speed = 1650, .wall_mode = .cross_if_landable });
            if (!tgt.isNone()) {
                const e_dmg = 50.0 + 40.0 * rk + 0.50 * bad;
                g.hit(.{ .src = e, .dst = tgt, .amount = e_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = a.style });
            }
        },
        3 => {
            const dir = c.dirTo(pos.p, ctx.cursor);
            const blast = c.effect.queryRect(g, e, u.team, pos.p, dir.angle(), r_range, 130, .{});
            var detonate_at: ?Vec2 = null;

            for (blast.slice()) |tgt| {
                if (c.kits.realmIsolated(g, e, tgt)) continue;
                c.effect.displaceUnit(g, tgt, pos.p, 300);
                const tp = c.posOf(g, tgt);
                if (detonate_at == null and classifyPoint(tp.add(dir.mul(220))) != null) {
                    detonate_at = tp.add(dir.mul(220));
                }
            }

            if (detonate_at == null) {
                var dist_step: f32 = 120;
                while (dist_step <= r_range) : (dist_step += 80) {
                    const sample_p = pos.p.add(dir.mul(dist_step));
                    if (classifyPoint(sample_p) != null) {
                        detonate_at = sample_p;
                        break;
                    }
                }
            }

            if (detonate_at) |dp| {
                const stun_dur = 0.50 + 0.25 * rk;
                const base_r_dmg = 100.0 + 100.0 * rk + 1.25 * bad;
                var hit_list: [32]Entity = @splat(.none);
                var hit_n: usize = 0;

                const shock = c.effect.queryCircle(g, e, u.team, dp, 380, .{});
                for (shock.slice()) |tgt| {
                    hit_list[hit_n] = tgt;
                    hit_n += 1;
                }
                for (blast.slice()) |tgt| {
                    const seen = for (hit_list[0..hit_n]) |prev| {
                        if (prev.eql(tgt)) break true;
                    } else false;
                    if (!seen and hit_n < hit_list.len) {
                        hit_list[hit_n] = tgt;
                        hit_n += 1;
                    }
                }

                for (hit_list[0..hit_n]) |tgt| {
                    if (c.kits.realmIsolated(g, e, tgt)) continue;
                    const max_hp = if (g.w.get(tgt, .health)) |thp| thp.max else 0;
                    const dmg = base_r_dmg + max_hp * 0.10;
                    g.hit(.{ .src = e, .dst = tgt, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = a.style });
                    _ = c.effect.applyCc(g, e, tgt, .stun, stun_dur, 1);
                }
                g.emit(.{ .area = .{ .p = dp, .dir = dir.angle(), .radius = 380, .a = a, .src = e } });
            } else {
                g.emit(.{ .area = .{ .p = pos.p.add(dir.mul(r_range * 0.5)), .dir = dir.angle(), .radius = 220, .a = a, .src = e } });
            }
        },
        else => {},
    }
}

test "qiyana W grabs element and resets passive/Q, Q applies element effect, R detonates on terrain" {
    const g = try c.testDuel(.qiyana);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();

    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.35);
    const hp1 = g.w.get(foe, .health).?.hp;
    try std.testing.expect(hp1 < hp0);
    try std.testing.expect(g.w.get(p, .hero).?.cd[0] > 0);

    // River point near mid-top river (~6200, 8200) -> Ice element resets Q CD
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6200, .y = 8200 } } });
    c.runSim(g, 0.3);
    try std.testing.expectEqual(@as(f32, 0), g.w.get(p, .hero).?.cd[0]);
    try std.testing.expect(c.dyn(g.w.get(p, .hero).?).u[0] != elem_none);

    g.teleport(foe, .{ .x = 6800, .y = 7000 });
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.35);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp1);

    // R near mid-lane wall (~7000, 6200) detonates shockwave
    g.teleport(p, .{ .x = 6900, .y = 6600 });
    g.teleport(foe, .{ .x = 7000, .y = 6350 });
    const hp2 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 7100, .y = 6050 } } });
    c.runSim(g, 0.4);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp2);
}
