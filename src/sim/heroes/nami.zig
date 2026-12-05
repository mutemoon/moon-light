//! Nami — The Tidecaller (潮灵)
const std = @import("std");
const c = @import("common.zig");

const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const tag_q_bubble: u8 = 21;
const tag_e_bless: u8 = 22;

const q_flight_time: f32 = 0.726;
const q_radius: f32 = 190;
const w_bounce_range: f32 = 725;
const e_duration: f32 = 6.0;
const e_slow_dur: f32 = 1.0;
const r_speed: f32 = 850;
const r_range: f32 = 2750;
const r_half_width: f32 = 250;
const passive_dur: f32 = 1.5;

pub const def: c.data.HeroDef = .{
    .name = "娜美",
    .title = "潮灵",
    .role = "辅助 / 法师",
    .lore = "潮汐的呼唤者，以海浪治癒友军并控制战场。",
    .passive = .{ "潮涌", "技能命中友军时为其提供 100 (+25% AP) 移速（1.5 秒内衰减），R 翻倍。" },
    .base = .{
        .hp = 560,
        .mp = 365,
        .hp_regen = 5.5,
        .mp_regen = 11.5,
        .ad = 52,
        .armor = 29,
        .mr = 30,
        .attack_speed = 0.644,
        .ms = 335,
        .range = 550,
    },
    .per = .{
        .hp = 88,
        .mp = 43,
        .hp_regen = 0.55,
        .mp_regen = 0.4,
        .ad = 3.1,
        .armor = 4.9,
        .mr = 1.3,
        .as_pct = 0.0261,
    },
    .projectile_speed = 1500,
    .visual_base = .plume,
    .skill_order = .{ 1, 2, 0 },
    .build = &.{ .dorans_ring, .ionian_boots, .rylais, .liandrys, .zhonyas, .rabadons },
    .abilities = .{
        .{
            .name = "泡泡",
            .desc = "投掷泡泡，0.726 秒后落地对敌人造成 90/145/200/255/310 (+50% AP) 魔法伤害、禁锢并暴露 1.5 秒。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 12,
            .cd_per = 1,
            .mana = 60,
            .dmg = 90,
            .dmg_per = 55,
            .ap = 0.50,
            .dtype = .magic,
            .range = 850,
            .radius = q_radius,
            .windup = 0.25,
            .recover = 0.15,
            .cc = .root,
            .cc_dur = 1.5,
        },
        .{
            .name = "潮流",
            .desc = "水流在友军与敌人间交替弹跳最多 2 次（每次降低 20%），治疗友军 55–155 (+40% AP) 并伤害敌人 60–200 (+50% AP)。",
            .kind = .special,
            .style = .mend,
            .cd = 10,
            .mana = 70,
            .dmg = 60,
            .dmg_per = 35,
            .ap = 0.50,
            .dtype = .magic,
            .range = 725,
            .radius = w_bounce_range,
            .windup = 0.25,
            .recover = 0.15,
        },
        .{
            .name = "守护",
            .desc = "祝福自己或友军 6 秒，强化下 3 次攻击或技能，附带 20/30/40/50/60 (+20% AP) 魔法伤害并减速 15–35% (+5%/100 AP)。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 11,
            .mana = 55,
            .dmg = 20,
            .dmg_per = 10,
            .ap = 0.20,
            .dtype = .magic,
            .range = 800,
            .radius = 800,
            .buff_dur = e_duration,
            .windup = 0.05,
            .recover = 0.05,
        },
        .{
            .name = "海浪潮汐",
            .desc = "召唤巨浪向前推进，造成 150/250/350 (+60% AP) 魔法伤害、击飞 0.5 秒并减速 70%（2–4 秒）；友军获双倍潮涌。",
            .kind = .special,
            .style = .ult_control,
            .cd = 120,
            .cd_per = 10,
            .mana = 100,
            .dmg = 150,
            .dmg_per = 100,
            .ap = 0.60,
            .dtype = .magic,
            .range = r_range,
            .radius = r_half_width,
            .speed = r_speed,
            .pierce = true,
            .windup = 0.5,
            .recover = 0.2,
            .cc = .knockup,
            .cc_dur = 0.5,
        },
    },
};

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    const sp = c.spellbook.resolveSlot(h, slot);
    if (sp.is_override) return c.spellbook.effectiveManaCost(sp);
    const r = c.rankIdx(h.rank[slot], 5);
    return switch (slot) {
        0 => 60,
        1 => 70 + 5 * @as(f32, @floatFromInt(r)),
        2 => 55 + 5 * @as(f32, @floatFromInt(r)),
        3 => 100,
        else => 0,
    };
}

fn grantSurgingTides(g: *Game, src: Entity, dst: Entity, ap: f32, double: bool) void {
    const u = g.aliveUnit(dst) orelse return;
    if (u.kind.structure() or u.team != c.teamOf(g, src)) return;
    const b = g.w.get(dst, .buffs) orelse return;
    const mult: f32 = if (double) 2.0 else 1.0;
    const ms_bonus = (100.0 + 0.25 * ap) * mult;

    var updated = false;
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.value > 0) {
            if (ms_bonus >= x.stats.ms) {
                x.value = ms_bonus;
                x.stats.ms = ms_bonus;
                x.time = passive_dur;
                x.dur = 0;
            }
            updated = true;
            break;
        }
    }
    if (!updated) {
        b.add(.{
            .kind = .stats,
            .value = ms_bonus,
            .time = passive_dur,
            .dur = 0,
            .stats = .{ .ms = ms_bonus },
            .src = src,
        });
    }
    if (g.w.get(dst, .pos)) |p| {
        g.fx(p.p, .{ .kind = .ring, .dur = 0.35, .radius = 85, .color = c.data.hero(.nami).color });
    }
}

fn findEBlessing(g: *Game, nami: Entity, target: Entity) ?*c.field.Field {
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.left > 0 and f.tag == tag_e_bless and
            f.owner.eql(nami) and f.target.eql(target) and f.hp_ticks > 0)
        {
            return f;
        }
    }
    return null;
}

fn consumeEBlessing(g: *Game, nami: Entity, carrier: Entity, dst: Entity, style_color: [3]f32) void {
    const f = findEBlessing(g, nami, carrier) orelse return;
    if (f.hp_ticks == 0) return;
    f.hp_ticks -= 1;
    const bonus = f.heal;
    const slow_amt = f.cc_amt;
    if (f.hp_ticks == 0) f.* = .{};

    if (bonus > 0) {
        g.hit(.{ .src = nami, .dst = dst, .amount = bonus, .dtype = .magic, .flags = .{ .proc = true } });
    }
    _ = c.effect.applyCc(g, nami, dst, .slow, e_slow_dur, slow_amt);
    g.fx(c.posOf(g, dst), .{ .kind = .burst, .dur = 0.25, .radius = 70, .color = style_color });
}

fn bestAllyNear(g: *Game, src: Entity, team: u8, cursor: Vec2, cast_pos: Vec2, range: f32, exclude: []const Entity) Entity {
    var best: Entity = .none;
    var best_dist: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health, .hero });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != team) continue;
        if (!src.isNone() and c.kits.realmIsolated(g, src, r.e)) continue;
        const skip = for (exclude) |ex| {
            if (ex.eql(r.e)) break true;
        } else false;
        if (skip) continue;
        const p = r.get(.pos).p;
        if (p.dist(cast_pos) - u.radius > range) continue;
        const d = p.dist(cursor);
        if (d < best_dist) {
            best_dist = d;
            best = r.e;
        }
    }
    return best;
}

fn bestEnemyNear(g: *Game, src: Entity, team: u8, cursor: Vec2, cast_pos: Vec2, range: f32, exclude: []const Entity) Entity {
    var best_hero: Entity = .none;
    var best_hero_d: f32 = std.math.floatMax(f32);
    var best_unit: Entity = .none;
    var best_unit_d: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.targetable(r.e, team)) continue;
        if (!src.isNone() and c.kits.realmIsolated(g, src, r.e)) continue;
        const skip = for (exclude) |ex| {
            if (ex.eql(r.e)) break true;
        } else false;
        if (skip) continue;
        const p = r.get(.pos).p;
        if (p.dist(cast_pos) - u.radius > range) continue;
        const d = p.dist(cursor);
        if (u.kind == .hero) {
            if (d < best_hero_d) {
                best_hero_d = d;
                best_hero = r.e;
            }
        } else if (d < best_unit_d) {
            best_unit_d = d;
            best_unit = r.e;
        }
    }
    return if (!best_hero.isNone()) best_hero else best_unit;
}

pub fn empoweredAttack(g: *const Game, e: Entity, _: *const c.comp.Hero) bool {
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.left > 0 and f.tag == tag_e_bless and
            f.owner.eql(e) and f.target.eql(e) and f.hp_ticks > 0)
        {
            return true;
        }
    }
    return false;
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (flags.proc or tu.kind.structure()) return;
    if (!flags.basic and !flags.ability) return;

    // R Tidal Wave distance-scaled 70% slow (2-4s) when knockup from R landed
    if (flags.ability) {
        if (g.w.get(dst, .buffs)) |b| {
            const has_our_knockup = for (b.list) |x| {
                if (x.kind == .knockup and x.src.eql(src) and x.time > 0) break true;
            } else false;
            if (has_our_knockup) {
                var frac: f32 = std.math.clamp(c.posOf(g, dst).dist(c.posOf(g, src)) / r_range, 0.0, 1.0);
                var pq = g.w.query(&.{ .proj, .pos });
                while (pq.next()) |pr| {
                    const proj = pr.get(.proj);
                    if (proj.src.eql(src) and proj.max_range == r_range and proj.pierce) {
                        const hit_match = for (proj.hits[0..proj.nhits]) |he| {
                            if (he.eql(dst)) break true;
                        } else false;
                        if (hit_match) {
                            frac = std.math.clamp((proj.max_range - proj.left) / proj.max_range, 0.0, 1.0);
                            break;
                        }
                    }
                }
                _ = c.effect.applyCc(g, src, dst, .slow, 2.0 + 2.0 * frac, 0.70);
            }
        }
    }

    // E Tidecaller's Blessing proc on Nami's own attacks or abilities
    consumeEBlessing(g, src, src, dst, c.data.hero(h.kind).color);
}

pub fn tick(g: *Game, e: Entity, _: *c.comp.Hero) void {
    const team = c.teamOf(g, e);
    const ap: f32 = if (g.w.get(e, .stats)) |st| st.ap else 0;

    // Decay Surging Tides MS linearly over 1.5s on all allies
    for (g.heroes[team]) |ally| {
        if (g.aliveUnit(ally) == null) continue;
        const b = g.w.get(ally, .buffs) orelse continue;
        for (&b.list) |*x| {
            if (x.kind == .stats and x.src.eql(e) and x.value > 0) {
                x.stats.ms = x.value * std.math.clamp(x.time / passive_dur, 0.0, 1.0);
            }
        }
    }

    // Check R Tidal Wave projectiles touching allies -> double Surging Tides
    var pq = g.w.query(&.{ .proj, .pos });
    while (pq.next()) |pr| {
        const proj = pr.get(.proj);
        if (!proj.src.eql(e) or proj.max_range != r_range or !proj.pierce) continue;
        const wp = pr.get(.pos).p;
        for (g.heroes[team]) |ally| {
            const au = g.aliveUnit(ally) orelse continue;
            if (c.posOf(g, ally).dist(wp) <= proj.width + au.radius) {
                grantSurgingTides(g, e, ally, ap, true);
            }
        }
    }

    // Process Q bubble landings & ally E blessing procs
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or !f.owner.eql(e) or f.left <= 0) continue;

        if (f.tag == tag_q_bubble and f.left <= c.dt + 1e-4) {
            const center = f.p;
            const dmg = f.heal;
            const q_ap = f.cc_amt;
            const color = c.data.hero(.nami).color;
            f.* = .{};

            const enemies = c.effect.queryCircle(g, e, team, center, q_radius, .{});
            for (enemies.slice()) |dst| {
                g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
                _ = c.effect.applyCc(g, e, dst, .root, 1.5, 0);
                if (g.w.get(dst, .unit)) |du| du.reveal = @max(du.reveal, 1.5);
            }
            for (g.heroes[team]) |ally| {
                const au = g.aliveUnit(ally) orelse continue;
                if (c.posOf(g, ally).dist(center) <= q_radius + au.radius) {
                    grantSurgingTides(g, e, ally, q_ap, false);
                }
            }
            g.fx(center, .{ .kind = .burst, .dur = 0.4, .radius = q_radius, .color = color });
        } else if (f.tag == tag_e_bless and !f.target.eql(e) and f.hp_ticks > 0) {
            // Track ally E blessing procs via enemy last_hit/last_src
            const carrier = f.target;
            var q = g.w.query(&.{ .unit, .health, .pos });
            while (q.next()) |r| {
                const u = r.get(.unit);
                if (u.kind.structure() or !g.targetable(r.e, team)) continue;
                const hp = r.get(.health);
                if (hp.last_src.eql(carrier) and hp.last_hit >= g.time - c.dt * 0.5) {
                    consumeEBlessing(g, e, carrier, r.e, c.data.hero(.nami).color);
                    if (f.kind == .none or f.hp_ticks == 0) break;
                }
            }
        }
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const team = c.teamOf(g, e);
    const origin = c.posOf(g, e);
    const r_idx = c.rankIdx(ctx.spell.rank, 5);
    const ap = ctx.stats.ap;

    switch (ctx.spell.origin_slot) {
        0 => {
            // Q: Aqua Prison — delayed 0.726s landing
            const delta = ctx.cursor.sub(origin);
            const dist = @min(ctx.spell.def.range, delta.len());
            const target_p = if (delta.len() > 1e-4) origin.add(delta.norm().mul(dist)) else origin;
            if (g.fields.spawnGroundZone(e, team, target_p, q_radius, q_flight_time + 2.0 * c.dt, 999.0, 0, .magic)) |idx| {
                g.fields.list[idx].tag = tag_q_bubble;
                g.fields.list[idx].heal = ctx.dmg;
                g.fields.list[idx].cc_amt = ap;
            }
            g.fx(target_p, .{ .kind = .ring, .dur = q_flight_time, .radius = q_radius, .color = ctx.spell.def.color });
        },
        1 => {
            // W: Ebb and Flow — up to 2 bounces alternating allies <-> enemies, -20% each bounce
            const base_heal = 55.0 + 25.0 * @as(f32, @floatFromInt(r_idx)) + 0.40 * ap;
            const base_dmg = ctx.dmg;
            const range = ctx.spell.def.range;

            const ally_cand = bestAllyNear(g, e, team, ctx.cursor, origin, range, &.{});
            const enemy_cand = bestEnemyNear(g, e, team, ctx.cursor, origin, range, &.{});

            var start_enemy = false;
            var cur: Entity = .none;
            if (!enemy_cand.isNone()) {
                const ed = c.posOf(g, enemy_cand).dist(ctx.cursor);
                const ad = if (!ally_cand.isNone()) c.posOf(g, ally_cand).dist(ctx.cursor) else std.math.floatMax(f32);
                if (ed < ad and ed <= 180) {
                    start_enemy = true;
                    cur = enemy_cand;
                }
            }
            if (cur.isNone()) {
                cur = if (!ally_cand.isNone()) ally_cand else e;
                start_enemy = false;
            }

            var seen: [3]Entity = .{ .none, .none, .none };
            var is_enemy = start_enemy;
            var prev_p = origin;
            var mult: f32 = 1.0;

            for (0..3) |bounce| {
                if (cur.isNone()) break;
                seen[bounce] = cur;
                const cp = c.posOf(g, cur);
                g.fx(prev_p, .{ .kind = .beam, .dur = 0.25, .radius = 30, .color = ctx.spell.def.color, .to = cp });

                if (is_enemy) {
                    g.hit(.{ .src = e, .dst = cur, .amount = base_dmg * mult, .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style });
                } else {
                    _ = c.effect.healUnit(g, e, cur, base_heal * mult);
                    grantSurgingTides(g, e, cur, ap, false);
                }

                prev_p = cp;
                mult *= 0.80;
                is_enemy = !is_enemy;
                cur = if (is_enemy)
                    bestEnemyNear(g, e, team, cp, cp, w_bounce_range, seen[0 .. bounce + 1])
                else
                    bestAllyNear(g, e, team, cp, cp, w_bounce_range, seen[0 .. bounce + 1]);
            }
        },
        2 => {
            // E: Tidecaller's Blessing — 3 empowered attacks/abilities over 6s + Surging Tides
            const ally = bestAllyNear(g, e, team, ctx.cursor, origin, ctx.spell.def.range, &.{});
            const tgt = if (!ally.isNone() and c.posOf(g, ally).dist(ctx.cursor) <= 220) ally else e;
            const slow_amt = 0.15 + 0.05 * @as(f32, @floatFromInt(r_idx)) + 0.05 * (ap / 100.0);

            for (&g.fields.list) |*f| {
                if (f.kind == .ground_zone and f.tag == tag_e_bless and f.owner.eql(e) and f.target.eql(tgt)) {
                    f.* = .{};
                }
            }
            if (g.fields.spawnGroundZone(e, team, c.posOf(g, tgt), 0, e_duration, 999.0, 0, .magic)) |idx| {
                g.fields.list[idx].tag = tag_e_bless;
                g.fields.list[idx].target = tgt;
                g.fields.list[idx].heal = ctx.dmg;
                g.fields.list[idx].cc_amt = std.math.clamp(slow_amt, 0.0, 0.90);
                g.fields.list[idx].hp_ticks = 3;
            }
            grantSurgingTides(g, e, tgt, ap, false);
        },
        3 => {
            // R: Tidal Wave — huge piercing wave, knockup 0.5s, 70% slow (2-4s), double Surging Tides
            const dir = c.dirTo(origin, ctx.cursor);
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = team,
                .start = origin,
                .dir = dir,
                .speed = r_speed,
                .range = r_range,
                .width = r_half_width,
                .dmg = ctx.dmg,
                .dtype = .magic,
                .pierce = true,
                .ability = ctx.spell.def,
                .color = ctx.spell.def.color,
                .size = 120,
            });
            for (g.heroes[team]) |ally| {
                const au = g.aliveUnit(ally) orelse continue;
                if (c.posOf(g, ally).dist(origin) <= r_half_width + au.radius) {
                    grantSurgingTides(g, e, ally, ap, true);
                }
            }
            g.fx(origin, .{ .kind = .arrow, .dur = 0.6, .radius = 400, .dir = dir.angle(), .width = r_half_width, .color = ctx.spell.def.color });
        },
        else => {},
    }
}

pub fn aiCombo(g: *Game, e: Entity, _: *c.comp.Hero, st: *c.data.Stats, p: Vec2, slot: u8, a: *const c.data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        3 => {
            if (dist <= 1100 and (ehp.hp < ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.85)) {
                g.command(e, .{ .cast = .{ .slot = slot, .at = tp.add(vel.mul(0.25)) } });
                return true;
            }
        },
        0 => {
            if (dist <= a.range * 0.92) {
                g.command(e, .{ .cast = .{ .slot = slot, .at = tp.add(vel.mul(q_flight_time)) } });
                return true;
            }
        },
        2 => {
            if (dist <= st.range + 220) {
                const ally = c.nearestAlly(g, e, c.teamOf(g, e), p, a.range, false);
                const target_p = if (!ally.isNone() and c.posOf(g, ally).dist(tp) <= st.range + 150) c.posOf(g, ally) else p;
                g.command(e, .{ .cast = .{ .slot = slot, .at = target_p } });
                return true;
            }
        },
        1 => {
            if (my_hp.hp < my_hp.max * 0.75 and dist <= a.range) {
                g.command(e, .{ .cast = .{ .slot = slot, .at = p } });
                return true;
            }
            if (dist <= a.range * 0.95) {
                g.command(e, .{ .cast = .{ .slot = slot, .at = tp } });
                return true;
            }
        },
        else => {},
    }
    return false;
}

test "nami passive surging tides grants decaying MS and R doubles it" {
    const g = try c.testDuel(.nami);
    defer g.destroy();
    const e = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    const h = g.w.get(e, .hero).?;
    h.mp = g.w.get(e, .stats).?.mp;

    const base_ms = g.w.get(e, .stats).?.ms;
    g.command(e, .{ .cast = .{ .slot = 2, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.2);
    const peak_ms = g.w.get(e, .stats).?.ms;
    try std.testing.expect(peak_ms > base_ms + 75);

    c.runSim(g, 0.7);
    const mid_ms = g.w.get(e, .stats).?.ms;
    try std.testing.expect(mid_ms < peak_ms and mid_ms > base_ms);

    c.runSim(g, 1.0);
    try std.testing.expectApproxEqAbs(base_ms, g.w.get(e, .stats).?.ms, 0.5);

    g.command(e, .{ .cast = .{ .slot = 3, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.65);
    const ult_ms = g.w.get(e, .stats).?.ms;
    try std.testing.expect(ult_ms > base_ms + 140);
}

test "nami Q delays 0.726s then roots, reveals, and damages" {
    const g = try c.testDuel(.nami);
    defer g.destroy();
    const e = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6800, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    const h = g.w.get(e, .hero).?;
    h.mp = g.w.get(e, .stats).?.mp;

    const hp_before = g.w.get(foe, .health).?.hp;
    g.command(e, .{ .cast = .{ .slot = 0, .at = .{ .x = 6800, .y = 7000 } } });
    c.runSim(g, 0.45);
    try std.testing.expect(!g.w.get(foe, .buffs).?.has(.root));

    c.runSim(g, 0.7);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.root));
    try std.testing.expect(g.w.get(foe, .unit).?.reveal > 0);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before);
}

test "nami W heals self and bounces to enemy; E empowers abilities" {
    const g = try c.testDuel(.nami);
    defer g.destroy();
    const e = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    const h = g.w.get(e, .hero).?;
    h.mp = g.w.get(e, .stats).?.mp;

    const my_hp = g.w.get(e, .health).?;
    my_hp.hp = @max(100, my_hp.hp - 250);
    const hp_injured = my_hp.hp;
    const foe_hp_before = g.w.get(foe, .health).?.hp;

    g.command(e, .{ .cast = .{ .slot = 2, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.2);
    try std.testing.expect(empoweredAttack(g, e, h));

    g.command(e, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.6);
    try std.testing.expect(g.w.get(e, .health).?.hp > hp_injured);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_before);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
}

test "nami R knocks up and slows enemy" {
    const g = try c.testDuel(.nami);
    defer g.destroy();
    const e = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 7000, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    const h = g.w.get(e, .hero).?;
    h.mp = g.w.get(e, .stats).?.mp;

    const foe_hp_before = g.w.get(foe, .health).?.hp;
    g.command(e, .{ .cast = .{ .slot = 3, .at = .{ .x = 7000, .y = 7000 } } });
    c.runSim(g, 1.35);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_before);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
}
