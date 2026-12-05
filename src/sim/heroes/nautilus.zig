//! Nautilus — The Titan of the Depths (诺提勒斯)
const std = @import("std");
const c = @import("common.zig");

const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const tag_passive_cd: u8 = 31;
const tag_q_anchor: u8 = 32;
const tag_w_active: u8 = 33;
const tag_w_dot: u8 = 34;
const tag_e_wave2: u8 = 35;
const tag_e_wave3: u8 = 36;
const tag_e_mark: u8 = 37;
const tag_r_charge: u8 = 38;
const tag_r_mark: u8 = 39;

const passive_cd_dur: f32 = 6.0;
const q_range: f32 = 1122;
const q_speed: f32 = 1800;
const q_width: f32 = 80;
const q_stun_dur: f32 = 1.0;
const w_dur: f32 = 6.0;
const w_radius: f32 = 250;
const w_dot_dur: f32 = 2.0;
const e_radius: f32 = 350;
const e_slow_dur: f32 = 1.5;
const r_range: f32 = 825;
const r_speed: f32 = 800;
const r_width: f32 = 120;

pub const def: c.data.HeroDef = .{
    .name = "诺提勒斯",
    .title = "深海泰坦",
    .role = "坦克 / 辅助",
    .lore = "沉入深海的重装巨人，挥舞巨锚拖拽并击飞敌人。",
    .passive = .{ "猛冲重击", "普攻造成 14–128 额外物理伤害并击飞 0.75–1.5 秒（对同一目标 6 秒冷却）。" },
    .base = .{
        .hp = 646,
        .mp = 400,
        .hp_regen = 8.5,
        .mp_regen = 8.6,
        .ad = 61,
        .armor = 39,
        .mr = 32,
        .attack_speed = 0.706,
        .ms = 325,
        .range = 175,
    },
    .per = .{
        .hp = 100,
        .mp = 47,
        .hp_regen = 0.55,
        .mp_regen = 0.5,
        .ad = 3.3,
        .armor = 4.95,
        .mr = 2.05,
        .as_pct = 0.01,
    },
    .projectile_speed = 0,
    .visual_base = .warden,
    .skill_order = .{ 2, 1, 0 },
    .build = &.{ .dorans_shield, .merc_treads, .heartsteel, .sunfire_aegis, .thornmail, .jaksho },
    .abilities = .{
        .{
            .name = "疏浚之线",
            .desc = "投掷巨锚，命中敌人造成 85/130/175/220/265 (+90% AP) 魔法伤害、眩晕 1 秒并双向拖拽；命中地形返还 50% 冷却与法力。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 14,
            .cd_per = 1,
            .mana = 60,
            .dmg = 85,
            .dmg_per = 45,
            .ap = 0.90,
            .dtype = .magic,
            .range = q_range,
            .radius = q_width,
            .speed = q_speed,
            .windup = 0.25,
            .recover = 0.15,
            .cc = .stun,
            .cc_dur = q_stun_dur,
        },
        .{
            .name = "泰坦的愤怒",
            .desc = "获得 50–90 (+8–12% 最大生命) 护盾，持续期间普攻对目标周围 250 造成 30–70 (+40% AP) 持续魔法伤害。",
            .kind = .special,
            .style = .buff_shield,
            .cd = 12,
            .mana = 60,
            .dmg = 30,
            .dmg_per = 10,
            .ap = 0.40,
            .dtype = .magic,
            .range = w_radius,
            .radius = w_radius,
            .shield = 50,
            .shield_per = 10,
            .buff_dur = w_dur,
            .windup = 0.1,
            .recover = 0.05,
        },
        .{
            .name = "潮汐",
            .desc = "发出三波水浪爆炸，造成 55/90/125/160/195 (+50% AP) 魔法伤害并减速 30–50%，持续 1.5 秒。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 7,
            .cd_per = 0.5,
            .mana = 50,
            .dmg = 55,
            .dmg_per = 35,
            .ap = 0.50,
            .dtype = .magic,
            .range = e_radius,
            .radius = e_radius,
            .windup = 0.25,
            .recover = 0.15,
            .cc = .slow,
            .cc_amt = 0.30,
            .cc_dur = e_slow_dur,
        },
        .{
            .name = "深渊处刑",
            .desc = "发射深渊导弹追踪敌方目标，沿途造成 125/175/225 (+40% AP) 魔法伤害，命中主目标造成 150/275/400 (+80% AP) 魔法伤害并击飞 1/1.5/2 秒。",
            .kind = .special,
            .style = .ult_control,
            .cd = 120,
            .cd_per = 20,
            .mana = 100,
            .dmg = 150,
            .dmg_per = 125,
            .ap = 0.80,
            .dtype = .magic,
            .range = r_range,
            .radius = r_width,
            .speed = r_speed,
            .windup = 0.25,
            .recover = 0.15,
            .cc = .knockup,
            .cc_dur = 1.0,
        },
    },
};

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    const sp = c.spellbook.resolveSlot(h, slot);
    if (sp.is_override) return c.spellbook.effectiveManaCost(sp);
    const r = c.rankIdx(h.rank[slot], 5);
    return switch (slot) {
        0 => 60,
        1 => 60,
        2 => 50 + 10 * @as(f32, @floatFromInt(r)),
        3 => 100,
        else => 0,
    };
}

fn findFieldTarget(g: *const Game, owner: Entity, tag: u8, target: Entity) bool {
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.left > 0 and f.tag == tag and
            f.owner.eql(owner) and f.target.eql(target))
        {
            return true;
        }
    }
    return false;
}

fn findWActive(g: *const Game, e: Entity) ?f32 {
    const hp = g.w.get(e, .health) orelse return null;
    if (hp.shield <= 0) return null;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.left > 0 and f.tag == tag_w_active and f.owner.eql(e)) {
            return f.heal;
        }
    }
    return null;
}

fn findRTarget(g: *Game, src: Entity, cursor: ?Vec2, range: f32) Entity {
    const origin = c.posOf(g, src);
    const team = c.teamOf(g, src);
    const ref_p = cursor orelse origin;

    var best_hero: Entity = .none;
    var best_hero_d: f32 = std.math.floatMax(f32);
    var best_unit: Entity = .none;
    var best_unit_d: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.targetable(r.e, team)) continue;
        if (c.kits.realmIsolated(g, src, r.e)) continue;
        const p = r.get(.pos).p;
        if (p.dist(origin) - u.radius > range) continue;
        const d = p.dist(ref_p);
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

pub fn canCast(g: *Game, e: Entity, h: *const c.comp.Hero, slot: u8, cursor: ?Vec2) bool {
    if (slot == 3 and !c.spellbook.resolveSlot(h, slot).is_override) {
        return !findRTarget(g, e, cursor, r_range).isNone();
    }
    return true;
}

pub fn empoweredAttack(g: *const Game, e: Entity, _: *const c.comp.Hero) bool {
    if (findWActive(g, e) != null) return true;
    if (g.w.get(e, .attack)) |at| {
        if (!at.target.isNone() and !findFieldTarget(g, e, tag_passive_cd, at.target)) return true;
    }
    return false;
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (flags.proc or !flags.basic or tu.kind.structure()) return;
    const team = c.teamOf(g, src);

    // Passive: Staggering Blow (bonus physical dmg + knockup, 6s per-target CD)
    if (!findFieldTarget(g, src, tag_passive_cd, dst)) {
        const bonus_dmg = c.effect.levelLerp(h.level, 14.0, 128.0);
        const knock_dur = c.effect.levelLerp(h.level, 0.75, 1.5);
        g.hit(.{ .src = src, .dst = dst, .amount = bonus_dmg, .dtype = .physical, .flags = .{ .proc = true } });
        _ = c.effect.applyCc(g, src, dst, .knockup, knock_dur, 0);
        if (g.fields.spawnGroundZone(src, team, c.posOf(g, dst), 0, passive_cd_dur, 999.0, 0, .physical)) |idx| {
            g.fields.list[idx].tag = tag_passive_cd;
            g.fields.list[idx].target = dst;
        }
        g.fx(c.posOf(g, dst), .{ .kind = .burst, .dur = 0.3, .radius = 85, .color = c.data.hero(.nautilus).color });
    }

    // W: Titan's Wrath AoE DoT while shield is active
    if (findWActive(g, src)) |dot_total| {
        const center = c.posOf(g, dst);
        const hits = c.effect.queryCircle(g, src, team, center, w_radius, .{});
        for (hits.slice()) |t| {
            g.hit(.{ .src = src, .dst = t, .amount = dot_total * 0.5, .dtype = .magic, .flags = .{ .proc = true } });
            // Clear any existing W DoT on this target before refreshing
            for (&g.fields.list) |*f| {
                if (f.kind == .ground_zone and f.tag == tag_w_dot and f.owner.eql(src) and f.target.eql(t)) {
                    f.* = .{};
                }
            }
            if (g.fields.spawnGroundZone(src, team, c.posOf(g, t), 0, 1.0 + 2.0 * c.dt, 999.0, 0, .magic)) |idx| {
                g.fields.list[idx].tag = tag_w_dot;
                g.fields.list[idx].target = t;
                g.fields.list[idx].heal = dot_total * 0.5;
            }
        }
        g.fx(center, .{ .kind = .ring, .dur = 0.3, .radius = w_radius, .color = c.data.hero(.nautilus).color });
    }
}

fn triggerEWave(g: *Game, e: Entity, team: u8, center: Vec2, inner_r: f32, outer_r: f32, dmg: f32, slow_amt: f32, color: [3]f32) void {
    const hits = c.effect.queryRing(g, e, team, center, inner_r, outer_r, .{});
    for (hits.slice()) |dst| {
        const repeat = findFieldTarget(g, e, tag_e_mark, dst);
        const dealt = if (repeat) dmg * 0.5 else dmg;
        g.hit(.{ .src = e, .dst = dst, .amount = dealt, .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
        _ = c.effect.applyCc(g, e, dst, .slow, e_slow_dur, slow_amt);
        if (!repeat) {
            if (g.fields.spawnGroundZone(e, team, center, 0, 0.75, 999.0, 0, .magic)) |idx| {
                g.fields.list[idx].tag = tag_e_mark;
                g.fields.list[idx].target = dst;
            }
        }
    }
    g.fx(center, .{ .kind = .ring, .dur = 0.25, .radius = outer_r, .color = color });
}

fn hitsStructure(g: *Game, p: Vec2) bool {
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or !u.kind.structure()) continue;
        if (r.get(.pos).p.dist(p) <= u.radius + 30.0) return true;
    }
    return false;
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const team = c.teamOf(g, e);
    const color = c.data.hero(.nautilus).color;
    const my_hp = g.w.get(e, .health);

    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or !f.owner.eql(e) or f.left <= 0) continue;

        switch (f.tag) {
            tag_w_active => {
                if (my_hp == null or my_hp.?.shield <= 0) {
                    f.* = .{};
                }
            },
            tag_w_dot => {
                if (f.left <= c.dt + 1e-4) {
                    const tgt = f.target;
                    const rem = f.heal;
                    f.* = .{};
                    if (g.aliveUnit(tgt) != null and rem > 0) {
                        g.hit(.{ .src = e, .dst = tgt, .amount = rem, .dtype = .magic, .flags = .{ .proc = true } });
                    }
                }
            },
            tag_e_wave2 => {
                if (f.left <= c.dt + 1e-4) {
                    const center = f.p;
                    const dmg = f.heal;
                    const slow_amt = f.cc_amt;
                    f.* = .{};
                    triggerEWave(g, e, team, center, 150, 265, dmg, slow_amt, color);
                }
            },
            tag_e_wave3 => {
                if (f.left <= c.dt + 1e-4) {
                    const center = f.p;
                    const dmg = f.heal;
                    const slow_amt = f.cc_amt;
                    f.* = .{};
                    triggerEWave(g, e, team, center, 240, e_radius, dmg, slow_amt, color);
                }
            },
            tag_q_anchor => {
                const from = f.p;
                const dir = f.p2;
                const step = q_speed * c.dt;
                const to = from.add(dir.mul(step));
                const dmg = f.heal;

                // 1. Check enemy unit collision first along [from, to]
                var first_enemy: Entity = .none;
                var first_d: f32 = std.math.floatMax(f32);
                var uq = g.w.query(&.{ .unit, .pos, .health });
                while (uq.next()) |ur| {
                    const u = ur.get(.unit);
                    if (u.kind.structure() or !g.targetable(ur.e, team)) continue;
                    if (c.kits.realmIsolated(g, e, ur.e)) continue;
                    const up = ur.get(.pos).p;
                    if (Vec2.segDist(up, from, to) <= q_width + u.radius) {
                        const along = up.sub(from).dot(dir);
                        if (along < first_d) {
                            first_d = along;
                            first_enemy = ur.e;
                        }
                    }
                }

                if (!first_enemy.isNone()) {
                    f.* = .{};
                    const np = c.posOf(g, e);
                    const tp = c.posOf(g, first_enemy);
                    g.hit(.{ .src = e, .dst = first_enemy, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .bolt_magic });
                    _ = c.effect.applyCc(g, e, first_enemy, .stun, q_stun_dur, 0);

                    const dist = np.dist(tp);
                    const half = dist * 0.5;
                    const speed = @max(600.0, half / 0.45);
                    if (half > 30.0) {
                        c.effect.displaceUnit(g, first_enemy, np, -half);
                        _ = c.effect.dashUnit(g, e, .{ .cursor = tp, .range = half, .speed = speed, .wall_mode = .stop_at_wall });
                    }
                    g.fx(tp, .{ .kind = .burst, .dur = 0.35, .radius = 100, .color = color });
                    continue;
                }

                // 2. Check terrain/wall/structure collision
                var hit_wall = false;
                var last_walkable = from;
                var s_dist: f32 = 20.0;
                while (s_dist <= step + 0.1) : (s_dist += 20.0) {
                    const sample = from.add(dir.mul(@min(s_dist, step)));
                    const travelled = f.tick_acc + @min(s_dist, step);
                    if (travelled >= 75.0 and (!g.nav.walkable(sample) or hitsStructure(g, sample))) {
                        hit_wall = true;
                        break;
                    }
                    last_walkable = sample;
                }

                if (hit_wall) {
                    f.* = .{};
                    const np = c.posOf(g, e);
                    const pull_d = np.dist(last_walkable);
                    if (pull_d > 30.0) {
                        _ = c.effect.dashUnit(g, e, .{
                            .cursor = last_walkable,
                            .range = pull_d,
                            .speed = 1600.0,
                            .wall_mode = .stop_at_wall,
                        });
                    }
                    h.cd[0] *= 0.5;
                    const max_mp: f32 = if (g.w.get(e, .stats)) |st| st.mp else h.mp + 30.0;
                    h.mp = @min(max_mp, h.mp + 30.0);
                    g.fx(last_walkable, .{ .kind = .burst, .dur = 0.35, .radius = 90, .color = color });
                    continue;
                }

                f.p = to;
                f.tick_acc += step;
                if (f.tick_acc >= q_range or f.left <= c.dt + 1e-4) {
                    f.* = .{};
                }
            },
            tag_r_charge => {
                const tgt = f.target;
                if (g.aliveUnit(tgt) == null) {
                    f.* = .{};
                    continue;
                }
                const tp = c.posOf(g, tgt);
                const dir = c.dirTo(f.p, tp);
                const step = r_speed * c.dt;
                const d_rem = f.p.dist(tp);
                const next_p = if (d_rem <= step) tp else f.p.add(dir.mul(step));
                const pass_dmg = f.dmg;
                const main_dmg = f.heal;
                const knock_dur = f.cc_dur;

                // Knockup & damage pass-through enemies along segment
                var uq = g.w.query(&.{ .unit, .pos, .health });
                while (uq.next()) |ur| {
                    const u = ur.get(.unit);
                    if (ur.e.eql(tgt) or u.kind.structure() or !g.targetable(ur.e, team)) continue;
                    if (c.kits.realmIsolated(g, e, ur.e)) continue;
                    const up = ur.get(.pos).p;
                    if (Vec2.segDist(up, f.p, next_p) <= r_width + u.radius) {
                        if (!findFieldTarget(g, e, tag_r_mark, ur.e)) {
                            g.hit(.{ .src = e, .dst = ur.e, .amount = pass_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
                            _ = c.effect.applyCc(g, e, ur.e, .knockup, knock_dur, 0);
                            if (g.fields.spawnGroundZone(e, team, up, 0, 2.5, 999.0, 0, .magic)) |midx| {
                                g.fields.list[midx].tag = tag_r_mark;
                                g.fields.list[midx].target = ur.e;
                            }
                            g.fx(up, .{ .kind = .ring, .dur = 0.35, .radius = 110, .color = color });
                        }
                    }
                }

                f.p = next_p;
                g.fx(f.p, .{ .kind = .ring, .dur = 0.2, .radius = 85, .color = color });

                if (f.p.dist(tp) <= 70.0) {
                    f.* = .{};
                    g.hit(.{ .src = e, .dst = tgt, .amount = main_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
                    _ = c.effect.applyCc(g, e, tgt, .knockup, knock_dur, 0);

                    const splash = c.effect.queryCircle(g, e, team, tp, 200.0, .{ .exclude = tgt });
                    for (splash.slice()) |stgt| {
                        if (!findFieldTarget(g, e, tag_r_mark, stgt)) {
                            g.hit(.{ .src = e, .dst = stgt, .amount = pass_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
                            _ = c.effect.applyCc(g, e, stgt, .knockup, knock_dur, 0);
                        }
                    }
                    g.fx(tp, .{ .kind = .burst, .dur = 0.5, .radius = 200, .color = color });
                }
            },
            else => {},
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
            // Q: Dredge Line
            const dir = c.dirTo(origin, ctx.cursor);
            if (g.fields.spawnGroundZone(e, team, origin, q_width, (q_range / q_speed) + 2.0 * c.dt, 999.0, 0, .magic)) |idx| {
                g.fields.list[idx].tag = tag_q_anchor;
                g.fields.list[idx].p2 = dir;
                g.fields.list[idx].heal = ctx.dmg;
            }
            g.fx(origin, .{ .kind = .arrow, .dur = 0.35, .radius = q_range, .dir = dir.angle(), .width = q_width, .color = ctx.spell.def.color });
        },
        1 => {
            // W: Titan's Wrath — Max-HP shield + 6s AoE DoT buff on basic attacks
            const max_hp = if (g.w.get(e, .health)) |hp| hp.max else ctx.stats.hp;
            const shield_base = 50.0 + 10.0 * @as(f32, @floatFromInt(r_idx));
            const shield_pct = 0.08 + 0.01 * @as(f32, @floatFromInt(r_idx));
            const shield_amt = shield_base + shield_pct * max_hp;
            const dot_dmg = ctx.dmg;

            c.effect.shieldUnit(g, e, shield_amt, w_dur);
            for (&g.fields.list) |*f| {
                if (f.kind == .ground_zone and f.tag == tag_w_active and f.owner.eql(e)) {
                    f.* = .{};
                }
            }
            if (g.fields.spawnGroundZone(e, team, origin, 0, w_dur, 999.0, 0, .magic)) |idx| {
                g.fields.list[idx].tag = tag_w_active;
                g.fields.list[idx].heal = dot_dmg;
            }
            if (g.w.get(e, .attack)) |at| at.cd = 0;
            g.fx(origin, .{ .kind = .ring, .dur = 0.4, .radius = 120, .color = ctx.spell.def.color });
        },
        2 => {
            // E: Riptide — 3 waves of explosions + 30-50% slow for 1.5s
            const slow_amt = 0.30 + 0.05 * @as(f32, @floatFromInt(r_idx));
            const dmg = ctx.dmg;
            triggerEWave(g, e, team, origin, 0, 175, dmg, slow_amt, ctx.spell.def.color);

            if (g.fields.spawnGroundZone(e, team, origin, 265, 0.25 + 2.0 * c.dt, 999.0, 0, .magic)) |idx| {
                g.fields.list[idx].tag = tag_e_wave2;
                g.fields.list[idx].heal = dmg;
                g.fields.list[idx].cc_amt = slow_amt;
            }
            if (g.fields.spawnGroundZone(e, team, origin, e_radius, 0.50 + 2.0 * c.dt, 999.0, 0, .magic)) |idx| {
                g.fields.list[idx].tag = tag_e_wave3;
                g.fields.list[idx].heal = dmg;
                g.fields.list[idx].cc_amt = slow_amt;
            }
        },
        3 => {
            // R: Depth Charge — homing missile knocking up pass-through and primary target
            const tgt = findRTarget(g, e, ctx.cursor, r_range + 200.0);
            if (tgt.isNone()) return;
            const r3 = c.rankIdx(ctx.spell.rank, 3);
            const pass_dmg = 125.0 + 50.0 * @as(f32, @floatFromInt(r3)) + 0.40 * ap;
            const knock_dur = 1.0 + 0.5 * @as(f32, @floatFromInt(r3));

            if (g.fields.spawnGroundZone(e, team, origin, r_width, 8.0, 999.0, pass_dmg, .magic)) |idx| {
                g.fields.list[idx].tag = tag_r_charge;
                g.fields.list[idx].target = tgt;
                g.fields.list[idx].heal = ctx.dmg;
                g.fields.list[idx].cc_dur = knock_dur;
                g.fields.list[idx].dmg = pass_dmg;
                g.fields.list[idx].tick_interval = 999.0;
            }
            g.fx(origin, .{ .kind = .burst, .dur = 0.3, .radius = 100, .color = ctx.spell.def.color });
        },
        else => {},
    }
}

pub fn aiCombo(g: *Game, e: Entity, _: *c.comp.Hero, _: *c.data.Stats, p: Vec2, slot: u8, a: *const c.data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        3 => {
            if (dist <= a.range * 0.95 and (ehp.hp < ehp.max * 0.9 or my_hp.hp < my_hp.max * 0.7)) {
                g.command(e, .{ .cast = .{ .slot = slot, .at = tp } });
                return true;
            }
        },
        0 => {
            if (dist > 200 and dist <= a.range * 0.92) {
                g.command(e, .{ .cast = .{ .slot = slot, .at = tp.add(vel.mul(dist / q_speed)) } });
                return true;
            }
        },
        1 => {
            if (dist <= 350 or my_hp.hp < my_hp.max * 0.8) {
                g.command(e, .{ .cast = .{ .slot = slot, .at = p } });
                return true;
            }
        },
        2 => {
            if (dist <= a.range * 0.9) {
                g.command(e, .{ .cast = .{ .slot = slot, .at = p } });
                return true;
            }
        },
        else => {},
    }
    return false;
}

test "nautilus passive staggers with bonus dmg and knockup on 6s CD" {
    const g = try c.testDuel(.nautilus);
    defer g.destroy();
    const e = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6520, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    const h = g.w.get(e, .hero).?;
    h.mp = g.w.get(e, .stats).?.mp;

    const hp_before = g.w.get(foe, .health).?.hp;
    g.command(e, .{ .attack = foe });
    c.runSim(g, 0.6);
    g.command(e, .stop);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.knockup));

    c.runSim(g, 1.7);
    try std.testing.expect(!g.w.get(foe, .buffs).?.has(.knockup));

    // Second attack before 6s passive CD expires should NOT knock up
    g.command(e, .{ .attack = foe });
    c.runSim(g, 0.6);
    g.command(e, .stop);
    try std.testing.expect(!g.w.get(foe, .buffs).?.has(.knockup));

    // Wait past 6s cooldown and attack again -> knockup triggers
    c.runSim(g, 4.2);
    g.command(e, .{ .attack = foe });
    c.runSim(g, 0.6);
    g.command(e, .stop);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.knockup));
}

test "nautilus Q hooks enemy with stun and pull; terrain hit refunds 50% CD and mana" {
    const g = try c.testDuel(.nautilus);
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
    g.command(e, .{ .cast = .{ .slot = 0, .at = .{ .x = 7000, .y = 7000 } } });
    c.runSim(g, 1.0);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_before);
    try std.testing.expect(c.posOf(g, e).x > 6450);
    try std.testing.expect(c.posOf(g, foe).x < 6950);

    // Wait for Q cooldown then test terrain hook 50% refund
    c.runSim(g, 10.5);
    h.mp = g.w.get(e, .stats).?.mp;
    var stand_p = Vec2.init(6400, 7000);
    var wall_p = Vec2.init(6400, 7000);
    var found = false;
    var ang: usize = 0;
    while (ang < 16 and !found) : (ang += 1) {
        const dir = Vec2.fromAngle(@as(f32, @floatFromInt(ang)) * std.math.pi * 0.125);
        var d: f32 = 150;
        while (d < 3000) : (d += 60) {
            const p_test = Vec2.init(6400, 7000).add(dir.mul(d));
            const s_cand = p_test.sub(dir.mul(240));
            const m_cand = p_test.sub(dir.mul(120));
            if (!g.nav.walkable(p_test) and g.nav.walkable(s_cand) and g.nav.walkable(m_cand)) {
                stand_p = s_cand;
                wall_p = p_test;
                found = true;
                break;
            }
        }
    }
    try std.testing.expect(found);

    g.teleport(e, stand_p);
    g.tick();
    const mp_before = h.mp;
    g.command(e, .{ .cast = .{ .slot = 0, .at = wall_p } });
    c.runSim(g, 0.8);
    // 60 mana spent, 30 refunded -> net spent ~30 (plus tiny regen)
    try std.testing.expect(h.mp > mp_before - 45.0);
    try std.testing.expect(h.cd[0] < 6.0);
}

test "nautilus W grants shield and AoE DoT; E slows with 3 waves; R knocks up" {
    const g = try c.testDuel(.nautilus);
    defer g.destroy();
    const e = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6520, .y = 7000 });
    const dummy = g.w.spawnWith(.{
        .pos = c.comp.Position{ .p = .{ .x = 6580, .y = 7080 }, .prev = .{ .x = 6580, .y = 7080 } },
        .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35.7 },
        .health = c.comp.Health{ .hp = 2000, .max = 2000 },
        .stats = c.data.Stats{ .hp = 2000, .ms = 0 },
        .buffs = c.comp.Buffs{},
    });
    g.tick();
    c.runSim(g, 0.05);
    const h = g.w.get(e, .hero).?;
    h.mp = g.w.get(e, .stats).?.mp;

    const dummy_hp0 = g.w.get(dummy, .health).?.hp;
    g.command(e, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.25);
    try std.testing.expect(g.w.get(e, .health).?.shield > 150);

    g.command(e, .{ .attack = foe });
    c.runSim(g, 1.25);
    g.command(e, .stop);
    try std.testing.expect(g.w.get(dummy, .health).?.hp < dummy_hp0);

    // E: 3 waves & slow
    g.teleport(foe, .{ .x = 6650, .y = 7000 });
    g.tick();
    const foe_hp_e = g.w.get(foe, .health).?.hp;
    g.command(e, .{ .cast = .{ .slot = 2, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.95);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_e);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));

    // R: Depth Charge tracking & knockup
    c.runSim(g, 2.0);
    g.teleport(foe, .{ .x = 7000, .y = 7000 });
    g.tick();
    const foe_hp_r = g.w.get(foe, .health).?.hp;
    g.command(e, .{ .cast = .{ .slot = 3, .at = .{ .x = 7000, .y = 7000 } } });
    c.runSim(g, 1.3);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_r);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.knockup));
}
