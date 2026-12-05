//! Taliyah (The Stoneweaver) — clean-room kit implementation from `docs/wiki/taliyah.md`.
const c = @import("common.zig");
const std = c.std;
const math = c.math;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

const tag_worked_ground: u8 = 71;
const worked_ground_radius: f32 = 250;
const worked_ground_dur: f32 = 25.0;

const passive_linger_dur: f32 = 3.0;
const terrain_near_m: f32 = 2.4;
const terrain_wall_near: f32 = 240.0;

const q_shard_interval: f32 = 0.12;
const q_range: f32 = 1000;
const q_shard_speed: f32 = 1800;
const q_shard_width: f32 = 55;
const q_boulder_width: f32 = 75;
const q_boulder_explode: f32 = 150;
const q_boulder_slow_dur: f32 = 2.0;

const w_delay: f32 = 0.792;
const w_radius: f32 = 225;
const w_knockback: f32 = 400;
const w_knockup_dur: f32 = 0.5;

const e_dur: f32 = 4.0;
const e_range: f32 = 800;
const e_half_width: f32 = 220;
const e_max_rocks: u8 = 22;
const e_slow: f32 = 0.20;

const r_dur: f32 = 4.0;
const r_ride_window: f32 = 3.8;
const r_ride_range: f32 = 1200;
const r_ride_speed: f32 = 1800;

const boulder_abilities = blk: {
    var arr: [5]c.data.Ability = undefined;
    for (&arr, 0..) |*a, i| {
        a.* = .{
            .name = "巨石",
            .desc = "强化石穿巨石",
            .kind = .bolt,
            .style = .shard_q,
            .cd = 0,
            .mana = 0,
            .dtype = .magic,
            .cc = .slow,
            .cc_dur = q_boulder_slow_dur,
            .cc_amt = 0.20 + 0.05 * @as(f32, @floatFromInt(i)),
        };
    }
    break :blk arr;
};

pub const def: c.data.HeroDef = .{
    .name = "塔莉垭",
    .title = "岩雀",
    .role = "法师",
    .lore = "以意念编织岩石与大地、穿行山脊之间的织石者。",
    .passive = .{ "岩石滑行", "在地形附近获得 10–40% 移动速度加成，离开地形后在 3 秒内衰减。" },
    .base = .{
        .hp = 550,
        .mp = 470,
        .hp_regen = 1.4,
        .mp_regen = 1.6,
        .ad = 58,
        .armor = 21,
        .mr = 30,
        .attack_speed = 0.625,
        .ms = 335,
        .range = 525,
    },
    .per = .{
        .hp = 104,
        .mp = 30,
        .hp_regen = 0.14,
        .mp_regen = 0.16,
        .ad = 3.3,
        .armor = 4.7,
        .mr = 1.3,
        .as_pct = 0.0136,
    },
    .projectile_speed = 1400,
    .visual_base = .shard,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .rylais, .zhonyas, .rabadons, .void_staff },
    .abilities = .{
        .{
            .name = "石穿",
            .desc = "投掷 5 个石碎片各造成 50–120 (+50% AP) 魔法伤害并留下掘石场；在掘石场上施放变为巨石，造成 90–216 (+90% AP) 魔法伤害并减速 20–40%。",
            .kind = .special,
            .style = .shard_q,
            .cd = 7,
            .cd_per = 1,
            .mana = 55,
            .dmg = 50,
            .dmg_per = 17.5,
            .ap = 0.50,
            .dtype = .magic,
            .range = q_range,
            .radius = q_shard_width,
            .speed = q_shard_speed,
            .windup = 0.2,
            .recover = 0.1,
        },
        .{
            .name = "地震推",
            .desc = "延迟 0.792 秒后创造地震，将目标区域敌人击飞并击退 400 单位。",
            .kind = .special,
            .style = .shard_w,
            .cd = 14,
            .cd_per = 1.5,
            .mana = 40,
            .dtype = .magic,
            .range = 900,
            .radius = w_radius,
            .delay = w_delay,
            .push = w_knockback,
            .cc = .knockup,
            .cc_dur = w_knockup_dur,
            .windup = 0.2,
            .recover = 0.1,
        },
        .{
            .name = "破碎大地",
            .desc = "创造持续 4 秒、至多 22 颗碎石的岩石地带，造成 60–240 (+60% AP) 魔法伤害与 20% 减速；位移触碰岩石时引爆并眩晕 0.75–2 秒。",
            .kind = .special,
            .style = .shard_e,
            .cd = 14,
            .mana = 90,
            .dmg = 60,
            .dmg_per = 45,
            .ap = 0.60,
            .dtype = .magic,
            .range = e_range,
            .radius = e_half_width,
            .cc = .slow,
            .cc_amt = e_slow,
            .cc_dur = 2.0,
            .windup = 0.2,
            .recover = 0.1,
        },
        .{
            .name = "织墙者",
            .desc = "在 2500/4500/6500 范围内织出持续 4 秒的岩石墙，二段可骑墙飞跃并穿墙。",
            .kind = .special,
            .style = .shard_r,
            .cd = 180,
            .cd_per = 30,
            .mana = 100,
            .range = 2500,
            .radius = 140,
            .windup = 0.25,
            .recover = 0.1,
        },
    },
};

fn nearTerrain(g: *const Game, p: Vec2) bool {
    const pm = p.mul(1.0 / c.game.map.unit_per_m);
    if (c.game.map.terrain.wall(pm) <= terrain_near_m) return true;
    for (g.fields.list) |f| {
        if (f.kind != .terrain_wall or f.left <= 0) continue;
        if (p.dist(f.p) <= f.radius + terrain_wall_near) return true;
    }
    return false;
}

fn findWorkedGround(g: *Game, owner: Entity, p: Vec2) ?usize {
    for (g.fields.list, 0..) |f, i| {
        if (f.kind != .ground_zone or f.left <= 0 or f.tag != tag_worked_ground) continue;
        if (!f.owner.eql(owner)) continue;
        if (p.dist(f.p) <= f.radius) return i;
    }
    return null;
}

fn clampTarget(origin: Vec2, cursor: Vec2, max_range: f32) Vec2 {
    const d = cursor.sub(origin);
    const l = d.len();
    if (l <= max_range or l < 1e-5) return cursor;
    return origin.add(d.mul(max_range / l));
}

fn rRange(rank: u8) f32 {
    return 2500.0 + 2000.0 * @as(f32, @floatFromInt(c.rankIdx(rank, 3)));
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    const sp = c.spellbook.resolveSlot(h, slot);
    if (sp.is_override) return c.spellbook.effectiveManaCost(sp);
    const r: f32 = @floatFromInt(@max(@as(u8, 1), sp.rank) - 1);
    return switch (sp.origin_slot) {
        0 => 55.0 + 5.0 * r,
        1 => @max(0.0, 40.0 - 10.0 * r),
        2 => 90.0,
        3 => 100.0,
        else => sp.def.mana,
    };
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const ms_bonus = h.kit.dyn.f[1];
    if (ms_bonus > 0) s.ms *= (1.0 + ms_bonus);
}

pub fn intercept(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8, cursor: Vec2) bool {
    if (slot != 3 or !h.kit.dyn.recast.active()) return false;
    _ = h.kit.dyn.recast.advance(r_ride_window);
    if (c.effect.dashUnit(g, e, .{ .cursor = cursor, .range = r_ride_range, .speed = r_ride_speed, .wall_mode = .cross_if_landable })) {
        if (g.w.get(e, .unit)) |u| u.reveal = 1.2;
    }
    return true;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const team = c.teamOf(g, e);
    const pos = c.posOf(g, e);
    const rank = @max(@as(u8, 1), ctx.spell.rank);

    switch (ctx.spell.origin_slot) {
        0 => {
            if (findWorkedGround(g, e, pos)) |wg_idx| {
                g.fields.list[wg_idx] = .{};
                const r_idx = c.rankIdx(rank, 5);
                const b_dmg = 90.0 + 31.5 * @as(f32, @floatFromInt(r_idx)) + 0.90 * ctx.stats.ap;
                const dir = c.dirTo(pos, ctx.cursor);
                const rad: f32 = if (g.w.get(e, .unit)) |u| u.radius else 0;
                _ = c.projectile.spawnLinear(g, .{
                    .src = e,
                    .team = team,
                    .start = pos.add(dir.mul(rad)),
                    .dir = dir,
                    .speed = q_shard_speed,
                    .range = q_range,
                    .width = q_boulder_width,
                    .dmg = b_dmg,
                    .dtype = .magic,
                    .pierce = false,
                    .explode = q_boulder_explode,
                    .ability = &boulder_abilities[r_idx],
                    .color = ctx.spell.def.color,
                    .size = 56,
                });
                g.emit(.{ .area = .{ .p = pos, .dir = dir.angle(), .radius = q_boulder_explode, .a = ctx.spell.def, .src = e } });
            } else {
                if (g.fields.spawnGroundZone(e, team, pos, worked_ground_radius, worked_ground_dur, 0, 0, .magic)) |idx| {
                    g.fields.list[idx].tag = tag_worked_ground;
                }
                _ = c.fireBolt(g, e, ctx.cursor, ctx.spell.def, ctx.dmg, q_shard_speed, q_range, q_shard_width, false);
                d.u[0] = 4;
                d.f[2] = q_shard_interval;
                d.f[3] = ctx.dmg;
                d.pt[0] = ctx.cursor;
            }
        },
        1 => {
            const target = clampTarget(pos, ctx.cursor, ctx.spell.def.range);
            d.pt[1] = target;
            d.pt[2] = pos;
            d.f[4] = w_delay;
            d.u[3] = 1;
        },
        2 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const ang = dir.angle();
            d.pt[3] = pos;
            d.f[5] = e_dur;
            d.f[6] = ctx.dmg;
            d.f[7] = ang;
            d.u[1] = e_max_rocks;
            d.u[2] = rank;
            d.ent = @splat(.none);
            _ = c.rectHit(g, e, pos, ang, e_range, e_half_width, ctx.spell.def, ctx.dmg, .slow, 2.0, e_slow);
            g.emit(.{ .area = .{ .p = pos.add(dir.mul(e_range * 0.5)), .dir = ang, .radius = e_half_width, .a = ctx.spell.def, .src = e } });
        },
        3 => {
            const max_r = rRange(rank);
            const to = ctx.cursor.sub(pos);
            const dist = std.math.clamp(to.len(), 600.0, max_r);
            const dir = c.dirTo(pos, ctx.cursor);
            const segs: usize = @min(@as(usize, 16), @max(@as(usize, 3), @as(usize, @intFromFloat(dist / 220.0))));
            for (0..segs) |i| {
                const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(segs - 1));
                const wp = pos.add(dir.mul(240.0 + (dist - 240.0) * t));
                _ = g.fields.spawnTerrainWall(g, e, team, wp, 140.0, r_dur);
            }
            const full_cd = ctx.spell.def.cooldown(rank, ctx.stats);
            d.recast.arm(full_cd, r_ride_window, 2);
            g.emit(.{ .area = .{ .p = pos.add(dir.mul(dist * 0.5)), .dir = dir.angle(), .radius = 140.0, .a = ctx.spell.def, .src = e } });
        },
        else => {},
    }
}

fn eTriggeredContains(d: *const c.kits.DynState, dst: Entity) bool {
    for (d.ent) |seen| if (seen.eql(dst)) return true;
    return false;
}

fn eMarkTriggered(d: *c.kits.DynState, dst: Entity) void {
    for (&d.ent) |*slot| {
        if (slot.isNone()) {
            slot.* = dst;
            return;
        }
    }
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);

    // Passive: Rock Surfing (10-40% MS near terrain, decays over 3s after leaving).
    const max_ms = c.effect.levelLerp(h.level, 0.10, 0.40);
    if (nearTerrain(g, pos)) {
        d.f[0] = passive_linger_dur;
        d.f[1] = max_ms;
    } else if (d.f[0] > 0) {
        d.f[0] = @max(0.0, d.f[0] - c.dt);
        d.f[1] = max_ms * (d.f[0] / passive_linger_dur);
    } else {
        d.f[1] = 0;
    }

    // Q volley remaining shards.
    if (d.u[0] > 0) {
        d.f[2] -= c.dt;
        if (d.f[2] <= 0) {
            d.f[2] += q_shard_interval;
            d.u[0] -= 1;
            _ = c.fireBolt(g, e, d.pt[0], &def.abilities[0], d.f[3], q_shard_speed, q_range, q_shard_width, false);
        }
    }

    // W delayed seismic upheaval.
    if (d.u[3] != 0) {
        d.f[4] -= c.dt;
        if (d.f[4] <= 0) {
            d.u[3] = 0;
            d.f[4] = 0;
            const push_dir = c.dirTo(d.pt[2], d.pt[1]);
            const hits = c.effect.queryCircle(g, e, team, d.pt[1], w_radius, .{});
            for (hits.slice()) |dst| {
                _ = c.effect.applyCc(g, e, dst, .knockup, w_knockup_dur, 0);
                const dp = c.posOf(g, dst);
                c.effect.displaceUnit(g, dst, dp.sub(push_dir.mul(100.0)), w_knockback);
            }
            g.emit(.{ .area = .{ .p = d.pt[1], .dir = push_dir.angle(), .radius = w_radius, .a = &def.abilities[1], .src = e, .push = w_knockback } });
        }
    }

    // E Unraveled Earth active rock field & dash/displacement stun trigger.
    if (d.f[5] > 0) {
        d.f[5] = @max(0.0, d.f[5] - c.dt);
        const inside = c.effect.queryRect(g, e, team, d.pt[3], d.f[7], e_range, e_half_width, .{});
        const stun_dur = 0.75 + 0.3125 * @as(f32, @floatFromInt(c.rankIdx(d.u[2], 5)));
        for (inside.slice()) |dst| {
            _ = c.effect.applyCc(g, e, dst, .slow, 0.25, e_slow);
            if (d.u[1] == 0 or eTriggeredContains(d, dst)) continue;
            const m = g.w.get(dst, .mover) orelse continue;
            if (m.dash_t > 0) {
                eMarkTriggered(d, dst);
                d.u[1] -|= 4;
                g.hit(.{ .src = e, .dst = dst, .amount = d.f[6] * 0.5, .dtype = .magic, .flags = .{ .ability = true }, .style = .shard_e });
                _ = c.effect.applyCc(g, e, dst, .stun, stun_dur, 0);
            }
        }
        if (d.f[5] <= 0) {
            d.u[1] = 0;
            d.ent = @splat(.none);
        }
    }

    // R recast window decay (cooldown already started on R1).
    _ = d.recast.tick(c.dt);
}

pub fn aiCombo(g: *Game, e: Entity, h: *c.comp.Hero, st: *c.data.Stats, p: Vec2, slot: u8, a: *const c.data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    if (slot == 3) {
        if (h.kit.dyn.recast.active() and ehp.hp < ehp.max * 0.6) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
            return true;
        }
        return false;
    }
    return c.standardAiCombo(g, e, h, st, p, slot, a, tp, vel, dist, ehp);
}

test "taliyah passive rock surfing grants ms near terrain and decays over 3s" {
    const g = try c.testDuel(.taliyah);
    defer g.destroy();

    const p = g.player;
    const h = g.w.get(p, .hero).?;

    // Open mid-lane center is away from terrain.
    g.teleport(p, .{ .x = 7400, .y = 7400 });
    g.tick();
    c.runSim(g, 3.2);
    const base_ms = g.w.get(p, .stats).?.ms;

    // Place a terrain wall right beside Taliyah to trigger Rock Surfing.
    _ = g.fields.spawnTerrainWall(g, p, 0, .{ .x = 7550, .y = 7400 }, 100, 1.0);
    c.runSim(g, 0.05);
    const surf_ms = g.w.get(p, .stats).?.ms;
    try std.testing.expect(surf_ms > base_ms * 1.35);

    // Wait past wall expiry (1.0s) and part of 3s decay.
    c.runSim(g, 2.5);
    const mid_ms = g.w.get(p, .stats).?.ms;
    try std.testing.expect(mid_ms > base_ms and mid_ms < surf_ms);

    c.runSim(g, 2.0);
    try std.testing.expect(@abs(g.w.get(p, .stats).?.ms - base_ms) < 1.0);
    _ = h;
}

test "taliyah q creates worked ground and empowers second q into slowing boulder" {
    const g = try c.testDuel(.taliyah);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    const ppos = c.posOf(g, p);
    g.teleport(foe, .{ .x = ppos.x + 500, .y = ppos.y });
    g.tick();

    const h = g.w.get(p, .hero).?;
    h.mp = 1000;
    const hp0 = g.w.get(foe, .health).?.hp;

    // Cast 1: fires 5 shards and creates Worked Ground under Taliyah.
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 1.2);
    const hp1 = g.w.get(foe, .health).?.hp;
    try std.testing.expect(hp1 < hp0 - 150.0);
    try std.testing.expect(findWorkedGround(g, p, c.posOf(g, p)) != null);

    // Wait for Q CD (3s at rank 5) + cast lock, then cast Q2 from Worked Ground -> Boulder!
    c.runSim(g, 2.2);
    h.mp = 1000;
    const hp_before_boulder = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.7);
    const hp_after_boulder = g.w.get(foe, .health).?.hp;
    try std.testing.expect(hp_after_boulder < hp_before_boulder - 100.0);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
    try std.testing.expect(findWorkedGround(g, p, c.posOf(g, p)) == null);
}

test "taliyah w knocks back after delay and e stuns displaced enemy" {
    const g = try c.testDuel(.taliyah);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    const ppos = c.posOf(g, p);
    const diag = Vec2.init(1, 1).norm();
    const foe_start = ppos.add(diag.mul(350));
    g.teleport(foe, foe_start);
    g.tick();

    const h = g.w.get(p, .hero).?;
    h.mp = 1000;

    // Cast E diagonally along mid-lane covering the foe.
    g.command(p, .{ .cast = .{ .slot = 2, .at = foe_start } });
    c.runSim(g, 0.35);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));

    // Cast W on foe -> after 0.792s knocks back 400 units through E rocks, triggering E stun!
    g.command(p, .{ .cast = .{ .slot = 1, .at = foe_start } });
    c.runSim(g, 1.5);
    try std.testing.expect(c.posOf(g, foe).dist(foe_start) > 200.0);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));
}

test "taliyah r spawns terrain wall and r2 rides across" {
    const g = try c.testDuel(.taliyah);
    defer g.destroy();

    const p = g.player;
    const h = g.w.get(p, .hero).?;
    h.mp = 1000;
    g.teleport(p, .{ .x = 6500, .y = 6500 });
    g.tick();
    const start = c.posOf(g, p);
    const dest = Vec2.init(start.x + 650, start.y + 650);

    g.command(p, .{ .cast = .{ .slot = 3, .at = dest } });
    c.runSim(g, 0.4);

    var wall_count: usize = 0;
    for (g.fields.list) |f| if (f.kind == .terrain_wall and f.owner.eql(p)) {
        wall_count += 1;
    };
    try std.testing.expect(wall_count >= 3);
    try std.testing.expect(h.kit.dyn.recast.active());

    // R2: ride toward destination past wall.
    g.command(p, .{ .cast = .{ .slot = 3, .at = dest.add(.{ .x = 300, .y = 300 }) } });
    c.runSim(g, 0.8);
    try std.testing.expect(c.posOf(g, p).dist(start) > 400.0);
}
