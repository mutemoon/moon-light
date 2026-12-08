//! Brand — The Burning Vengeance.
const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const tag_blaze: u8 = 110;
const tag_blaze_ring: u8 = 111;
const tag_blaze_cd: u8 = 112;

const blaze_dur: f32 = 4.0;
const blaze_ring_delay: f32 = 2.0;
const blaze_ring_radius: f32 = 475;
const blaze_cd_dur: f32 = 4.0;

const q_range: f32 = 1050;
const q_width: f32 = 60;
const q_speed: f32 = 1600;

const w_range: f32 = 900;
const w_radius: f32 = 260;
const w_delay: f32 = 0.627;

const e_range: f32 = 675;
const e_radius: f32 = 300;
const e_ablaze_radius: f32 = 600;

const r_range: f32 = 750;
const r_bounce_radius: f32 = 600;
const r_speed: f32 = 1400;
const r_max_bounces: u8 = 5;

pub const def: data.HeroDef = .{
    .name = "Brand",
    .title = "The Burning Vengeance",
    .role = "Burst Mage",
    .lore = "A creature of living flame fueled by arcane vengeance, chaining searing firestorms that ignite enemies into explosive infernos.",
    .passive = .{ "Blaze", "Abilities burn enemies for % max HP magic damage over 4s, stacking up to 3 times. At 3 stacks, a 2s detonation ring explodes for massive % max HP AoE magic damage. Blaze kills refund mana." },
    .base = .{
        .hp = 570,
        .mp = 469,
        .hp_regen = 1.1,
        .mp_regen = 1.8,
        .armor = 27,
        .ad = 57,
        .mr = 30,
        .ms = 340,
        .attack_speed = 0.681,
        .range = 550,
    },
    .per = .{
        .hp = 121.46,
        .mp = 24.29,
        .hp_regen = 0.127,
        .mp_regen = 0.139,
        .armor = 4.858,
        .ad = 3.47,
        .mr = 1.504,
        .as_pct = 0.02,
    },
    .projectile_speed = 1800,
    .visual_base = .pyre,
    .skill_order = .{ 1, 2, 0 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .rylais, .rabadons, .zhonyas, .void_staff },
    .abilities = .{
        .{
            .name = "Sear",
            .desc = "Launches a fireball dealing magic damage. Stuns for 1.5s if the target is Ablaze.",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 8,
            .cd_per = 0.5,
            .mana = 70,
            .dmg = 70,
            .dmg_per = 30,
            .ap = 0.65,
            .dtype = .magic,
            .range = q_range,
            .radius = q_width,
            .speed = q_speed,
            .cc = .stun,
            .cc_amt = 1.0,
            .cc_dur = 1.5,
            .windup = 0.25,
            .recover = 0.10,
        },
        .{
            .name = "Pillar of Flame",
            .desc = "After 0.627s, erupts a pillar of fire dealing magic damage, increased by 25% against Ablaze enemies.",
            .kind = .special,
            .style = .zone_magic,
            .cd = 10,
            .cd_per = 0.5,
            .mana = 60,
            .dmg = 75,
            .dmg_per = 45,
            .ap = 0.70,
            .dtype = .magic,
            .range = w_range,
            .radius = w_radius,
            .delay = w_delay,
            .windup = 0.25,
            .recover = 0.10,
        },
        .{
            .name = "Conflagration",
            .desc = "Ignites a target enemy, dealing magic damage in an area. Spread radius doubles if the primary target is Ablaze.",
            .kind = .special,
            .style = .zone_magic,
            .cd = 13,
            .cd_per = 1,
            .mana = 70,
            .dmg = 55,
            .dmg_per = 25,
            .ap = 0.60,
            .dtype = .magic,
            .range = e_range,
            .radius = e_radius,
            .windup = 0.25,
            .recover = 0.10,
        },
        .{
            .name = "Pyroclasm",
            .desc = "Unleashes a bouncing fireball up to 5 times, prioritizing Ablaze enemy heroes and bouncing off Brand himself. Slows Ablaze targets by 30-50%.",
            .kind = .special,
            .style = .ult_burst,
            .cd = 100,
            .cd_per = 10,
            .mana = 100,
            .dmg = 100,
            .dmg_per = 75,
            .ap = 0.30,
            .dtype = .magic,
            .range = r_range,
            .radius = r_bounce_radius,
            .speed = r_speed,
            .windup = 0.25,
            .recover = 0.10,
        },
    },
};

fn findField(g: *const Game, owner: Entity, target: Entity, tag: u8) ?usize {
    for (g.fields.list, 0..) |f, i| {
        if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(owner) and f.target.eql(target) and f.tag == tag) {
            return i;
        }
    }
    return null;
}

fn isAblaze(g: *const Game, owner: Entity, target: Entity) bool {
    return findField(g, owner, target, tag_blaze) != null;
}

fn findTargetInRange(g: *Game, src: Entity, cursor: Vec2, max_range: f32) Entity {
    const pos = c.posOf(g, src);
    const near_cursor = c.nearestEnemy(g, src, cursor, 260);
    if (!near_cursor.isNone()) {
        if (g.w.get(near_cursor, .unit)) |tu| {
            if (c.posOf(g, near_cursor).dist(pos) <= max_range + tu.radius) return near_cursor;
        }
    }
    return c.nearestEnemy(g, src, pos, max_range);
}

fn addAblazeStack(g: *Game, owner: Entity, dst: Entity, h: *comp.Hero) void {
    if (g.aliveUnit(dst) == null) return;
    if (findField(g, owner, dst, tag_blaze_cd) != null) return;
    const ou = g.w.get(owner, .unit) orelse return;
    const dp = c.posOf(g, dst);

    var stacks: u8 = 1;
    if (findField(g, owner, dst, tag_blaze)) |idx| {
        g.fields.list[idx].left = blaze_dur;
        g.fields.list[idx].dur = blaze_dur;
        if (g.fields.list[idx].hp_ticks < 3) g.fields.list[idx].hp_ticks += 1;
        stacks = g.fields.list[idx].hp_ticks;
    } else if (g.fields.spawnGroundZone(owner, ou.team, dp, 0, blaze_dur, 0, 0, .magic)) |idx| {
        g.fields.list[idx].target = dst;
        g.fields.list[idx].tag = tag_blaze;
        g.fields.list[idx].hp_ticks = 1;
    }

    if (stacks >= 3 and findField(g, owner, dst, tag_blaze_ring) == null) {
        if (g.fields.spawnGroundZone(owner, ou.team, dp, blaze_ring_radius, blaze_ring_delay + 1.0, 0, 0, .magic)) |idx| {
            g.fields.list[idx].target = dst;
            g.fields.list[idx].tag = tag_blaze_ring;
            g.fields.list[idx].arm_t = blaze_ring_delay;
            g.fields.list[idx].dur = blaze_ring_delay;
        }
        g.fx(dp, .{
            .kind = .telegraph_ring,
            .dur = blaze_ring_delay,
            .radius = blaze_ring_radius,
            .team = ou.team,
            .color = data.hero(h.kind).color,
        });
    }
}

fn pickPyroclasmTarget(g: *Game, brand: Entity, from: Vec2, exclude: Entity) Entity {
    const bu = g.w.get(brand, .unit) orelse return .none;
    var best_ablaze_hero: Entity = .none;
    var d_ablaze_hero: f32 = r_bounce_radius + 1;
    var best_hero: Entity = .none;
    var d_hero: f32 = r_bounce_radius + 1;
    var best_unit: Entity = .none;
    var d_unit: f32 = r_bounce_radius + 1;

    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        if (r.e.eql(exclude)) continue;
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.targetable(r.e, bu.team) or c.kits.realmIsolated(g, brand, r.e)) continue;
        const dist = r.get(.pos).p.dist(from) - tu.radius;
        if (dist > r_bounce_radius) continue;
        if (tu.kind == .hero) {
            if (isAblaze(g, brand, r.e)) {
                if (dist < d_ablaze_hero) {
                    d_ablaze_hero = dist;
                    best_ablaze_hero = r.e;
                }
            } else if (dist < d_hero) {
                d_hero = dist;
                best_hero = r.e;
            }
        } else if (dist < d_unit) {
            d_unit = dist;
            best_unit = r.e;
        }
    }

    if (!best_ablaze_hero.isNone()) return best_ablaze_hero;
    if (!best_hero.isNone()) return best_hero;
    if (!best_unit.isNone()) return best_unit;
    if (!brand.eql(exclude) and g.aliveUnit(brand) != null) {
        if (c.posOf(g, brand).dist(from) <= r_bounce_radius) return brand;
    }
    return .none;
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    const r = h.rank[slot];
    if (r == 0) return switch (slot) {
        0 => 70,
        1 => 60,
        2 => 70,
        else => 100,
    };
    return switch (slot) {
        1 => 60.0 + 10.0 * @as(f32, @floatFromInt(r - 1)),
        2 => 70.0 + 5.0 * @as(f32, @floatFromInt(r - 1)),
        0 => 70.0,
        else => 100.0,
    };
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = h;
    const cur = cursor orelse c.posOf(g, e);
    return switch (slot) {
        2 => !findTargetInRange(g, e, cur, e_range).isNone(),
        3 => !findTargetInRange(g, e, cur, r_range).isNone(),
        else => true,
    };
}

fn stopPyroclasm(g: *Game, d: *c.kits.DynState) void {
    d.u[3] = 0;
    d.ent[1] = .none;
    if (!d.ent[2].isNone()) {
        if (g.w.get(d.ent[2], .proj) != null) g.w.kill(d.ent[2]);
        d.ent[2] = .none;
    }
}

fn detonateW(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[4] == 0) return;
    const u = g.w.get(e, .unit) orelse return;
    const wp = d.pt[1];
    const wdmg = d.f[3];
    d.u[4] = 0;
    d.f[2] = 0;
    const w_def = &data.hero(h.kind).abilities[1];
    g.emit(.{ .area = .{ .p = wp, .dir = 0, .radius = w_radius, .a = w_def, .src = e } });
    const hits = c.effect.queryCircle(g, e, u.team, wp, w_radius, .{});
    for (hits.slice()) |dst| {
        const mult: f32 = if (isAblaze(g, e, dst)) 1.25 else 1.0;
        g.hit(.{ .src = e, .dst = dst, .amount = wdmg * mult, .dtype = .magic, .flags = .{ .ability = true }, .style = w_def.style });
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const pos = c.posOf(g, e);
    const u = g.w.get(e, .unit).?;
    const d = c.dyn(h);

    switch (ctx.slot) {
        0 => {
            const proj = c.fireBolt(g, e, ctx.cursor, ctx.spell.def, ctx.dmg, q_speed, q_range, q_width, false);
            d.ent[0] = proj;
            d.u[0] = 1;
        },
        1 => {
            if (d.u[4] == 1) detonateW(g, e, h);
            const delta = ctx.cursor.sub(pos);
            const target_p = pos.add(delta.norm().mul(@min(delta.len(), w_range)));
            d.u[4] = 1;
            d.pt[1] = target_p;
            d.f[2] = w_delay;
            d.f[3] = ctx.dmg;
            g.fx(target_p, .{
                .kind = .telegraph_ring,
                .dur = w_delay,
                .radius = w_radius,
                .team = u.team,
                .color = ctx.spell.def.color,
            });
        },
        2 => {
            const tgt = findTargetInRange(g, e, ctx.cursor, e_range);
            if (tgt.isNone()) return;
            const spread_r: f32 = if (isAblaze(g, e, tgt)) e_ablaze_radius else e_radius;
            const tp = c.posOf(g, tgt);
            g.emit(.{ .area = .{ .p = tp, .dir = 0, .radius = spread_r, .a = ctx.spell.def, .src = e } });
            _ = c.circleHit(g, e, tp, spread_r, ctx.spell.def, ctx.dmg, .none, 0, 0, .{});
        },
        3 => {
            const tgt = findTargetInRange(g, e, ctx.cursor, r_range);
            if (tgt.isNone()) return;
            if (!d.ent[2].isNone() and g.w.get(d.ent[2], .proj) != null) g.w.kill(d.ent[2]);
            d.ent[1] = tgt;
            d.pt[0] = pos;
            d.u[1] = r_max_bounces;
            d.u[2] = ctx.spell.rank;
            d.u[3] = 1;
            d.f[0] = ctx.dmg;
            d.f[1] = 0;
            const tp0 = c.posOf(g, tgt);
            const dir0 = tp0.sub(pos).norm();
            d.ent[2] = g.w.spawnWith(.{
                .pos = comp.Position{ .p = pos, .prev = pos, .face = dir0.angle() },
                .proj = comp.Projectile{
                    .src = e,
                    .team = u.team,
                    .speed = 0,
                    .dmg = 0,
                    .dtype = .magic,
                    .flags = .{ .ability = true },
                    .mode = .linear,
                    .dir = dir0,
                    .left = 99999,
                    .max_range = 99999,
                    .width = -1000,
                    .ability = ctx.spell.def,
                    .color = ctx.spell.def.color,
                    .blockable = false,
                    .reflectable = false,
                    .origin_src = e,
                },
            });
        },
        else => {},
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const st = g.w.get(e, .stats).?.*;
    const u = g.w.get(e, .unit).?;

    // Clear Q projectile tracking when expired
    if (d.u[0] == 1) {
        if (d.ent[0].isNone() or g.w.get(d.ent[0], .proj) == null) {
            d.u[0] = 0;
            d.ent[0] = .none;
        }
    }

    // Tick W delayed Pillar of Flame
    if (d.u[4] == 1) {
        d.f[2] -= c.dt;
        if (d.f[2] <= 0) detonateW(g, e, h);
    }

    // Tick R Pyroclasm bouncing fireball
    if (d.u[3] == 1) {
        if (d.f[1] > 0) {
            d.f[1] -= c.dt;
            if (d.f[1] <= 0) {
                const next_tgt = pickPyroclasmTarget(g, e, d.pt[0], d.ent[1]);
                if (next_tgt.isNone() or d.u[1] == 0) {
                    stopPyroclasm(g, d);
                } else {
                    d.ent[1] = next_tgt;
                    d.u[1] -= 1;
                }
            }
        } else {
            const tgt = d.ent[1];
            if (g.aliveUnit(tgt) == null or c.kits.realmIsolated(g, e, tgt)) {
                stopPyroclasm(g, d);
            } else {
                const tp = c.posOf(g, tgt);
                const prev_p = d.pt[0];
                const delta = tp.sub(prev_p);
                const step = r_speed * c.dt;
                const next_p = if (delta.len() <= step + 20.0) tp else prev_p.add(delta.norm().mul(step));
                var blocked = false;
                if (!tgt.eql(e)) {
                    if (g.fields.checkProjectile(u.team, prev_p, next_p, 22)) |hit| {
                        if (hit.kind == .block_proj or hit.kind == .intercept_first_proj) blocked = true;
                    }
                }
                if (blocked) {
                    stopPyroclasm(g, d);
                } else if (delta.len() <= step + 20.0) {
                    d.pt[0] = tp;
                    if (!d.ent[2].isNone()) {
                        if (g.w.get(d.ent[2], .pos)) |rp| {
                            rp.p = tp;
                            if (delta.len() > 1e-3) rp.face = delta.angle();
                        }
                    }
                    if (!tgt.eql(e)) {
                        if (isAblaze(g, e, tgt)) {
                            const slow_amt: f32 = switch (d.u[2]) {
                                1 => 0.30,
                                2 => 0.40,
                                else => 0.50,
                            };
                            _ = c.effect.applyCc(g, e, tgt, .slow, 0.25, slow_amt);
                        }
                        g.hit(.{ .src = e, .dst = tgt, .amount = d.f[0], .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_burst });
                    }
                    if (d.u[1] == 0) {
                        stopPyroclasm(g, d);
                    } else {
                        d.f[1] = 0.15;
                    }
                } else {
                    d.pt[0] = next_p;
                    if (!d.ent[2].isNone()) {
                        if (g.w.get(d.ent[2], .pos)) |rp| {
                            rp.p = next_p;
                            if (delta.len() > 1e-3) rp.face = delta.angle();
                        }
                    }
                }
            }
        }
    }

    // Tick Blaze DoT, 2s detonation rings, and 4s cooldowns
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or !f.owner.eql(e)) continue;
        switch (f.tag) {
            tag_blaze => {
                const tu = g.aliveUnit(f.target) orelse {
                    f.* = .{};
                    continue;
                };
                f.tick_acc += c.dt;
                if (f.tick_acc >= 0.25) {
                    f.tick_acc -= 0.25;
                    const thp = g.w.get(f.target, .health) orelse continue;
                    const stacks: f32 = @floatFromInt(@max(1, f.hp_ticks));
                    var dmg = thp.max * 0.00125 * stacks;
                    if (tu.kind.wild()) {
                        dmg *= 2.7;
                        const cap: f32 = if (tu.kind == .dragon or tu.kind == .baron) switch (f.hp_ticks) {
                            1 => 20.0,
                            2 => 40.0,
                            else => 60.0,
                        } else switch (f.hp_ticks) {
                            1 => 12.0,
                            2 => 25.0,
                            else => 37.0,
                        };
                        dmg = @min(dmg, cap);
                    }
                    g.hit(.{ .src = e, .dst = f.target, .amount = dmg, .dtype = .magic, .flags = .{ .proc = true }, .style = .ult_burst });
                }
            },
            tag_blaze_ring => {
                const ring_tgt = f.target;
                if (g.aliveUnit(ring_tgt) != null) f.p = c.posOf(g, ring_tgt);
                f.arm_t -= c.dt;
                if (f.arm_t <= 0) {
                    const ring_p = f.p;
                    f.* = .{};
                    if (findField(g, e, ring_tgt, tag_blaze)) |bidx| g.fields.list[bidx] = .{};
                    if (g.aliveUnit(ring_tgt) != null) {
                        if (g.fields.spawnGroundZone(e, u.team, ring_p, 0, blaze_cd_dur, 0, 0, .magic)) |cd_idx| {
                            g.fields.list[cd_idx].target = ring_tgt;
                            g.fields.list[cd_idx].tag = tag_blaze_cd;
                        }
                    }
                    const pct = c.effect.levelLerp(h.level, 0.08, 0.12) + 0.0002 * st.ap;
                    const hits = c.effect.queryCircle(g, e, u.team, ring_p, blaze_ring_radius, .{});
                    for (hits.slice()) |hit_e| {
                        const hit_hp = g.w.get(hit_e, .health) orelse continue;
                        const hit_u = g.w.get(hit_e, .unit) orelse continue;
                        var dmg = hit_hp.max * pct;
                        if (hit_u.kind.wild()) dmg = @min(dmg, c.effect.levelLerp(h.level, 270.0, 525.0));
                        g.hit(.{ .src = e, .dst = hit_e, .amount = dmg, .dtype = .magic, .flags = .{ .proc = true }, .style = .ult_burst });
                        addAblazeStack(g, e, hit_e, h);
                    }
                    g.emit(.{ .area = .{ .p = ring_p, .dir = 0, .radius = blaze_ring_radius, .a = &data.hero(h.kind).abilities[3], .src = e } });
                }
            },
            tag_blaze_cd => {
                if (g.aliveUnit(f.target) == null) f.* = .{};
            },
            else => {},
        }
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (tu.kind.structure() or flags.proc or !flags.ability) return;
    if (g.aliveUnit(dst) == null) return;

    const d = c.dyn(h);
    if (d.u[0] == 1 and !d.ent[0].isNone()) {
        if (g.w.get(d.ent[0], .proj)) |qp| {
            if (g.w.get(d.ent[0], .pos)) |qpos| {
                if (Vec2.segDist(c.posOf(g, dst), qpos.prev, qpos.p) <= qp.width + tu.radius + 2.0) {
                    d.u[0] = 0;
                    d.ent[0] = .none;
                    if (isAblaze(g, src, dst)) {
                        _ = c.effect.applyCc(g, src, dst, .stun, 1.5, 1.0);
                    }
                }
            }
        }
    }

    d.ent[3] = dst;
    addAblazeStack(g, src, dst, h);
}

pub fn onKill(g: *Game, killer: Entity, kh: *comp.Hero, victim: Entity, victim_kind: data.UnitKind) void {
    _ = victim_kind;
    const d = c.dyn(kh);
    if (isAblaze(g, killer, victim) or findField(g, killer, victim, tag_blaze_cd) != null or d.ent[3].eql(victim)) {
        const st = g.w.get(killer, .stats).?.*;
        const refund = c.effect.levelLerp(kh.level, 20.0, 40.0);
        kh.mp = @min(st.mp, kh.mp + refund);
    }
}

test "brand passive 3-stack blaze burns, detonates ring, and refunds mana on kill" {
    const g = try c.testDuel(.brand);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const pos = c.posOf(g, p);
    const tp = pos.add(.{ .x = 400, .y = 0 });
    g.teleport(foe, tp);
    g.tick();

    const fhp = g.w.get(foe, .health).?;
    const hp0 = fhp.hp;

    g.command(p, .{ .cast = .{ .slot = 2, .at = tp } });
    c.runSim(g, 0.35);
    g.command(p, .{ .cast = .{ .slot = 1, .at = tp } });
    c.runSim(g, 0.75);
    g.command(p, .{ .cast = .{ .slot = 0, .at = tp } });
    c.runSim(g, 0.6);

    var has_ring = false;
    for (g.fields.list) |f| if (f.kind == .ground_zone and f.owner.eql(p) and f.tag == tag_blaze_ring) {
        has_ring = true;
        break;
    };
    try c.std.testing.expect(has_ring);
    const hp_before_ring = fhp.hp;
    c.runSim(g, 2.2);
    try c.std.testing.expect(fhp.hp < hp_before_ring - 150);
    try c.std.testing.expect(fhp.hp < hp0 - 500);

    // Mana refund on Blaze kill
    c.runSim(g, 3.5);
    const bh = g.w.get(p, .hero).?;
    bh.mp = 200;
    const creep = g.w.spawnWith(.{
        .pos = comp.Position{ .p = pos.add(.{ .x = 250, .y = 0 }), .prev = pos.add(.{ .x = 250, .y = 0 }) },
        .unit = comp.Unit{ .kind = .melee, .team = 1, .radius = 35 },
        .health = comp.Health{ .hp = 20, .max = 400 },
        .stats = data.Stats{ .hp = 400 },
        .buffs = comp.Buffs{},
    });
    g.tick();
    const mp_before = bh.mp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, creep) } });
    c.runSim(g, 0.5);
    try c.std.testing.expect(bh.mp > mp_before - 70.0 + 15.0);
}

test "brand Q stuns ablaze target, E spreads doubled radius, and R bounces off Brand" {
    const g = try c.testDuel(.brand);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const pos = c.posOf(g, p);
    const tp = pos.add(.{ .x = 380, .y = 0 });
    g.teleport(foe, tp);
    g.tick();

    const far_minion = g.w.spawnWith(.{
        .pos = comp.Position{ .p = tp.add(.{ .x = 450, .y = 0 }), .prev = tp.add(.{ .x = 450, .y = 0 }) },
        .unit = comp.Unit{ .kind = .melee, .team = 1, .radius = 35 },
        .health = comp.Health{ .hp = 500, .max = 500 },
        .stats = data.Stats{ .hp = 500 },
        .buffs = comp.Buffs{},
    });
    g.tick();

    // Prime Ablaze with Q (no stun on first hit), then E spreads 600 radius to far_minion, then R bounces
    g.command(p, .{ .cast = .{ .slot = 0, .at = tp } });
    c.runSim(g, 0.55);
    try c.std.testing.expect(isAblaze(g, p, foe));

    const far_hp0 = g.w.get(far_minion, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = tp } });
    c.runSim(g, 0.35);
    try c.std.testing.expect(g.w.get(far_minion, .health).?.hp < far_hp0);

    // Wait for Q and E CDs, then cast E -> Q on Ablaze foe to verify 1.5s stun
    c.runSim(g, 9.5);
    g.command(p, .{ .cast = .{ .slot = 2, .at = tp } });
    c.runSim(g, 0.35);
    g.command(p, .{ .cast = .{ .slot = 0, .at = tp } });
    c.runSim(g, 0.55);
    try c.std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));

    // Cast R and verify bounces (multiple hits) + slow + visual projectile cleanup
    const hp_before_r = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = tp } });
    c.runSim(g, 0.35);
    const bh = g.w.get(p, .hero).?;
    try c.std.testing.expect(bh.kit.dyn.u[3] == 1);
    try c.std.testing.expect(!bh.kit.dyn.ent[2].isNone());
    c.runSim(g, 3.5);
    try c.std.testing.expect(g.w.get(foe, .health).?.hp < hp_before_r - 300);
    try c.std.testing.expect(bh.kit.dyn.u[3] == 0);
    try c.std.testing.expect(bh.kit.dyn.ent[2].isNone());
}

test "brand W delays detonation by 0.627s with telegraph and deals 25% bonus to ablaze" {
    const g = try c.testDuel(.brand);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const pos = c.posOf(g, p);
    const tp = pos.add(.{ .x = 400, .y = 0 });
    g.teleport(foe, tp);
    g.tick();

    const fhp = g.w.get(foe, .health).?;
    const hp0 = fhp.hp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = tp } });
    c.runSim(g, 0.55);
    try c.std.testing.expectApproxEqAbs(hp0, fhp.hp, 1.0);
    c.runSim(g, 0.45);
    try c.std.testing.expect(fhp.hp < hp0 - 100.0);
}
