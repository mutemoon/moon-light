//! Nami — The Tidecaller (潮灵)
const std = @import("std");
const c = @import("common.zig");
const style = @import("../../style.zig");

const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const tag_q_bubble: u8 = 21;
const tag_e_bless: u8 = 22;

const q_flight_time: f32 = 0.726;
const q_arc_h: f32 = 3.2;
const q_radius: f32 = 190;
const w_bounce_range: f32 = 725;
const w_bounce_speed: f32 = 1550;
const w_arc_h: f32 = 0.0;
const w_curve: f32 = 85.0;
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
        g.fx(p.p, .{ .kind = .ring, .dur = 0.35, .radius = 85, .color = style.vfx_pal.aqua });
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

fn clearEBlessingBuff(g: *Game, nami: Entity, carrier: Entity) void {
    const b = g.w.get(carrier, .buffs) orelse return;
    for (&b.list) |*x| {
        if (x.kind == .empower and x.src.eql(nami)) {
            x.* = .{};
        }
    }
    b.settle();
}

fn syncECharges(g: *Game, nami: Entity, count: u8) void {
    if (g.w.get(nami, .hero)) |nh| {
        nh.kit.dyn.u[0] = count;
    }
}

fn consumeEBlessing(g: *Game, nami: Entity, carrier: Entity, dst: Entity, _: [3]f32) void {
    const f = findEBlessing(g, nami, carrier) orelse return;
    if (f.hp_ticks == 0) return;
    f.hp_ticks -= 1;
    const rem = f.hp_ticks;
    const bonus = f.heal;
    const slow_amt = f.cc_amt;
    if (rem == 0) {
        f.* = .{};
        clearEBlessingBuff(g, nami, carrier);
    }
    syncECharges(g, nami, rem);

    if (bonus > 0) {
        g.hit(.{ .src = nami, .dst = dst, .amount = bonus, .dtype = .magic, .flags = .{ .proc = true }, .style = .buff_haste });
    }
    _ = c.effect.applyCc(g, nami, dst, .slow, e_slow_dur, slow_amt);
    g.emit(.{ .area = .{ .p = c.posOf(g, dst), .dir = 0, .radius = 85, .a = &def.abilities[2], .src = nami, .variant = 2 } });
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

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *c.comp.Hero, _: Entity) c.kit_api.BasicAttackMod {
    if (!empoweredAttack(g, e, h)) return .{};
    return .{ .vfx_slot = 2, .vfx_variant = 1 };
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

pub fn onAbilityCast(g: *Game, e: Entity, _: *c.comp.Hero, slot: u8) void {
    if (slot == 3) {
        const p = c.posOf(g, e);
        const face = if (g.w.get(e, .pos)) |ps| ps.face else 0;
        const dir = Vec2.fromAngle(face);
        g.fx(p, .{
            .kind = .telegraph_rect,
            .dur = 0.5,
            .radius = 1200,
            .width = r_half_width,
            .dir = face,
            .to = p.add(dir.mul(1200)),
            .team = c.teamOf(g, e),
            .color = style.vfx_pal.aqua,
        });
    }
}

fn startWBounce(
    g: *Game,
    e: Entity,
    h: *c.comp.Hero,
    from_ent: Entity,
    to_ent: Entity,
    is_enemy: bool,
    mult: f32,
    base_heal: f32,
    base_dmg: f32,
    ap: f32,
    rem_bounces: u8,
) void {
    const team = c.teamOf(g, e);
    const from_p = c.posOf(g, from_ent);
    const to_p = c.posOf(g, to_ent);
    const dist = @max(from_p.dist(to_p), 10.0);
    const travel = std.math.clamp(dist / w_bounce_speed, 0.14, 0.30);
    const d = c.dyn(h);
    d.u[1] = 1;
    d.u[2] = if (is_enemy) 1 else 0;
    d.u[3] = rem_bounces;
    d.f[0] = travel;
    d.f[1] = mult;
    d.f[2] = base_heal;
    d.f[3] = base_dmg;
    d.f[4] = ap;
    d.ent[0] = from_ent;
    d.ent[1] = to_ent;

    const curve_amt: f32 = if (is_enemy) w_curve else -w_curve;
    const chord = to_p.sub(from_p);
    const clen = chord.len();
    const perp = if (clen > 1e-4) Vec2.init(-chord.y / clen, chord.x / clen) else Vec2.init(0, 1);
    const mid_arc = from_p.lerp(to_p, 0.5).add(perp.mul(2.0 * curve_amt));

    if (g.fields.spawnTether(e, to_ent, team, from_p, 0, travel, 0, .magic)) |ti| {
        g.fields.list[ti].slot = 1;
        g.fields.list[ti].anchor_ent = from_ent;
        g.fields.list[ti].resolve_pull = false;
        g.fields.list[ti].no_vfx = true;
    }
    g.fx(from_p, .{
        .kind = .bezier_arc,
        .dur = travel * 1.12,
        .radius = dist,
        .width = 82.0,
        .up = 0.95,
        .mid = mid_arc,
        .to = to_p,
        .color = if (is_enemy) style.vfx_pal.ice else style.vfx_pal.venom,
    });
    _ = c.projectile.spawnHoming(g, .{
        .src = e,
        .team = team,
        .start = from_p,
        .target = to_ent,
        .speed = dist / travel,
        .dmg = 0,
        .ability = &def.abilities[1],
        .color = if (is_enemy) style.vfx_pal.ice else style.vfx_pal.venom,
        .size = 36,
        .blockable = false,
        .reflectable = false,
        .no_collide = true,
        .arc_h = w_arc_h,
        .curve = curve_amt,
        .vfx_slot = 1,
        .vfx_variant = if (is_enemy) 2 else 1,
    });
}

fn stepWBounce(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[1] == 0) return;
    d.f[0] -= c.dt;
    if (d.f[0] > 0) return;

    const cur = d.ent[1];
    const team = c.teamOf(g, e);
    if (g.aliveUnit(cur) == null) {
        d.u[1] = 0;
        return;
    }
    const is_enemy = d.u[2] == 1;
    const mult = d.f[1];
    const base_heal = d.f[2];
    const base_dmg = d.f[3];
    const ap = d.f[4];
    const cp = c.posOf(g, cur);
    const from_p = c.posOf(g, d.ent[0]);
    const dir = c.dirTo(from_p, cp).angle();

    if (is_enemy) {
        g.hit(.{ .src = e, .dst = cur, .amount = base_dmg * mult, .dtype = .magic, .flags = .{ .ability = true }, .style = def.abilities[1].style });
        g.emit(.{ .area = .{ .p = cp, .dir = dir, .radius = 115, .a = &def.abilities[1], .src = e, .variant = 2 } });
    } else {
        _ = c.effect.healUnit(g, e, cur, base_heal * mult);
        grantSurgingTides(g, e, cur, ap, false);
        g.emit(.{ .area = .{ .p = cp, .dir = dir, .radius = 115, .a = &def.abilities[1], .src = e, .variant = 1 } });
    }

    if (d.u[3] == 0) {
        d.u[1] = 0;
        return;
    }
    if (d.ent[2].isNone()) {
        d.ent[2] = cur;
    } else {
        d.ent[3] = cur;
    }
    const seen = [_]Entity{ d.ent[2], d.ent[3] };
    const next_is_enemy = !is_enemy;
    const next_cur = if (next_is_enemy)
        bestEnemyNear(g, e, team, cp, cp, w_bounce_range, &seen)
    else
        bestAllyNear(g, e, team, cp, cp, w_bounce_range, &seen);
    if (next_cur.isNone()) {
        d.u[1] = 0;
        return;
    }
    startWBounce(g, e, h, cur, next_cur, next_is_enemy, mult * 0.80, base_heal, base_dmg, ap, d.u[3] - 1);
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const team = c.teamOf(g, e);
    const ap: f32 = if (g.w.get(e, .stats)) |st| st.ap else 0;
    stepWBounce(g, e, h);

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
    var has_active_e = false;
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or !f.owner.eql(e) or f.left <= 0) continue;

        if (f.tag == tag_q_bubble and f.left <= c.dt + 1e-4) {
            const center = f.p;
            const dmg = f.heal;
            const q_ap = f.cc_amt;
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
            g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = q_radius, .a = &def.abilities[0], .src = e } });
        } else if (f.tag == tag_e_bless and f.hp_ticks > 0) {
            if (f.left <= c.dt + 1e-4) {
                const carrier = f.target;
                f.* = .{};
                clearEBlessingBuff(g, e, carrier);
                syncECharges(g, e, 0);
                continue;
            }
            has_active_e = true;
            if (!f.target.eql(e)) {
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
    if (!has_active_e and h.kit.dyn.u[0] != 0) syncECharges(g, e, 0);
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
            // Q: Aqua Prison — lobbed arcing orb + telegraph_ring landing after 0.726s
            const delta = ctx.cursor.sub(origin);
            const dist = @min(ctx.spell.def.range, delta.len());
            const dir = if (delta.len() > 1e-4) delta.norm() else Vec2.init(1, 0);
            const target_p = origin.add(dir.mul(dist));
            const fly_dist = @max(dist, 12.0);
            if (g.fields.spawnGroundZone(e, team, target_p, q_radius, q_flight_time + 2.0 * c.dt, 999.0, 0, .magic)) |idx| {
                g.fields.list[idx].tag = tag_q_bubble;
                g.fields.list[idx].slot = 0;
                g.fields.list[idx].no_vfx = true;
                g.fields.list[idx].heal = ctx.dmg;
                g.fields.list[idx].cc_amt = ap;
            }
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = team,
                .start = origin,
                .dir = dir,
                .speed = fly_dist / q_flight_time,
                .range = fly_dist,
                .width = 40,
                .dmg = 0,
                .ability = ctx.spell.def,
                .color = style.vfx_pal.aqua,
                .size = 45,
                .blockable = false,
                .reflectable = false,
                .no_collide = true,
                .arc_h = q_arc_h,
                .vfx_slot = 0,
            });
            g.fx(target_p, .{ .kind = .telegraph_ring, .dur = q_flight_time, .radius = q_radius, .team = team, .color = style.vfx_pal.aqua });
        },
        1 => {
            // W: Ebb and Flow — sequential bouncing water streams alternating allies <-> enemies, -20% each bounce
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

            const d = c.dyn(ctx.h);
            d.ent[2] = .none;
            d.ent[3] = .none;
            if (cur.eql(e)) {
                d.ent[2] = e;
                _ = c.effect.healUnit(g, e, e, base_heal);
                grantSurgingTides(g, e, e, ap, false);
                g.emit(.{ .area = .{ .p = origin, .dir = 0, .radius = 115, .a = ctx.spell.def, .src = e, .variant = 1 } });
                const next_cur = bestEnemyNear(g, e, team, origin, origin, w_bounce_range, &.{e});
                if (!next_cur.isNone()) {
                    startWBounce(g, e, ctx.h, e, next_cur, true, 0.80, base_heal, base_dmg, ap, 1);
                } else {
                    d.u[1] = 0;
                }
            } else {
                startWBounce(g, e, ctx.h, e, cur, start_enemy, 1.0, base_heal, base_dmg, ap, 2);
            }
        },
        2 => {
            // E: Tidecaller's Blessing — 3 empowered attacks/abilities over 6s + Surging Tides + 3 orbiting spheres
            const ally = bestAllyNear(g, e, team, ctx.cursor, origin, ctx.spell.def.range, &.{});
            const tgt = if (!ally.isNone() and c.posOf(g, ally).dist(ctx.cursor) <= 220) ally else e;
            const slow_amt = 0.15 + 0.05 * @as(f32, @floatFromInt(r_idx)) + 0.05 * (ap / 100.0);

            for (&g.fields.list) |*f| {
                if (f.kind == .ground_zone and f.tag == tag_e_bless and f.owner.eql(e)) {
                    clearEBlessingBuff(g, e, f.target);
                    f.* = .{};
                }
            }
            if (g.fields.spawnGroundZone(e, team, c.posOf(g, tgt), 0, e_duration, 999.0, 0, .magic)) |idx| {
                g.fields.list[idx].tag = tag_e_bless;
                g.fields.list[idx].slot = 2;
                g.fields.list[idx].no_vfx = true;
                g.fields.list[idx].target = tgt;
                g.fields.list[idx].heal = ctx.dmg;
                g.fields.list[idx].cc_amt = std.math.clamp(slow_amt, 0.0, 0.90);
                g.fields.list[idx].hp_ticks = 3;
            }
            if (g.w.get(tgt, .buffs)) |tb| {
                tb.add(.{ .kind = .empower, .value = 3.0, .time = e_duration, .dur = e_duration, .src = e });
            }
            syncECharges(g, e, 3);
            grantSurgingTides(g, e, tgt, ap, false);
            g.emit(.{ .area = .{ .p = c.posOf(g, tgt), .dir = 0, .radius = 110, .a = ctx.spell.def, .src = e, .variant = 1 } });
        },
        3 => {
            // R: Tidal Wave — huge piercing wave, knockup 0.5s, 70% slow (2-4s), double Surging Tides
            const dir = c.dirTo(origin, ctx.cursor);
            const wave_start = origin.sub(dir.mul(60.0));
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = team,
                .start = wave_start,
                .dir = dir,
                .speed = r_speed,
                .range = r_range,
                .width = r_half_width,
                .dmg = ctx.dmg,
                .dtype = .magic,
                .pierce = true,
                .ability = ctx.spell.def,
                .color = style.vfx_pal.aqua,
                .size = 120,
                .vfx_slot = 3,
                .vfx_variant = 0,
            });
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = team,
                .start = wave_start.sub(dir.mul(48.0)),
                .dir = dir,
                .speed = r_speed,
                .range = r_range,
                .width = r_half_width,
                .dmg = 0,
                .ability = ctx.spell.def,
                .color = style.vfx_pal.ice,
                .size = 120,
                .blockable = false,
                .reflectable = false,
                .no_collide = true,
                .vfx_slot = 3,
                .vfx_variant = 1,
            });
            for (g.heroes[team]) |ally| {
                const au = g.aliveUnit(ally) orelse continue;
                if (c.posOf(g, ally).dist(origin) <= r_half_width + au.radius) {
                    grantSurgingTides(g, e, ally, ap, true);
                }
            }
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
    var saw_q_ring = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == q_radius) {
        saw_q_ring = true;
    };
    try std.testing.expect(saw_q_ring);
    var saw_q_orb = false;
    var pq_q = g.w.query(&.{.proj});
    while (pq_q.next()) |pr| if (pr.get(.proj).src.eql(e) and pr.get(.proj).vfx_slot == 0 and pr.get(.proj).arc_h > 2.0) {
        saw_q_orb = true;
    };
    try std.testing.expect(saw_q_orb);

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
    try std.testing.expectEqual(@as(u8, 3), h.kit.dyn.u[0]);
    try std.testing.expect(g.w.get(e, .buffs).?.has(.empower));

    g.command(e, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.32);
    var saw_w_tether = false;
    for (g.fields.list) |f| if (f.kind == .tether and f.owner.eql(e) and f.slot == 1) {
        saw_w_tether = true;
    };
    try std.testing.expect(saw_w_tether);
    c.runSim(g, 0.30);
    try std.testing.expect(g.w.get(e, .health).?.hp > hp_injured);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_before);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
    try std.testing.expectEqual(@as(u8, 2), h.kit.dyn.u[0]);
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
    c.runSim(g, 0.20);
    var saw_r_telegraph = false;
    var fq_r = g.w.query(&.{.fx});
    while (fq_r.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect and fr.get(.fx).width == r_half_width) {
        saw_r_telegraph = true;
    };
    try std.testing.expect(saw_r_telegraph);
    c.runSim(g, 1.20);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_before);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
}
