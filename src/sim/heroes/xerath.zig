//! Xerath (泽拉斯) — long-range artillery mage with charged beam Q, delayed center-amplified W, distance-scaled stun E, and multi-shot R barrage.
const c = @import("common.zig");
const std = c.std;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;
const data = c.data;
const comp = c.comp;

const passive_cd: f32 = 16.0;
const q_min_range: f32 = 700.0;
const q_max_range: f32 = 1450.0;
const q_charge_full: f32 = 1.5;
const q_charge_max_hold: f32 = 3.0;
const q_half_width: f32 = 70.0;

const w_range: f32 = 1000.0;
const w_outer_radius: f32 = 275.0;
const w_inner_radius: f32 = 125.0;
const w_delay: f32 = 0.25;
const w_slow_dur: f32 = 2.5;
const w_outer_slow: f32 = 0.25;

const e_range: f32 = 1125.0;
const e_speed: f32 = 1400.0;
const e_width: f32 = 60.0;
const e_proj_tag_size: f32 = 61.0;

const r_range: f32 = 5000.0;
const r_radius: f32 = 200.0;
const r_window_dur: f32 = 10.0;
const r_shot_interval: f32 = 0.4;

pub const def: data.HeroDef = .{
    .name = "泽拉斯",
    .title = "远古巫灵",
    .role = "法师 · 炮台",
    .lore = "挣脱石棺枷锁的飞升巫师，以超远距离的奥术轰炸压制整片战场。",
    .passive = .{ "法力涌动", "每 16 秒强化下次普攻，命中回复 30–225 法力（命中英雄翻倍至 60–450）。" },
    .base = .{
        .hp = 596,
        .mp = 459,
        .hp_regen = 1.1,
        .mp_regen = 1.6,
        .ad = 55,
        .armor = 22,
        .mr = 30,
        .attack_speed = 0.658,
        .ms = 340,
        .range = 525,
    },
    .per = .{
        .hp = 104,
        .mp = 22,
        .hp_regen = 0.11,
        .mp_regen = 0.16,
        .ad = 3.0,
        .armor = 4.7,
        .mr = 1.3,
        .as_pct = 0.0136,
    },
    .projectile_speed = 2000,
    .visual_base = .glint,
    .abilities = .{
        .{
            .name = "奥术脉冲",
            .desc = "蓄力拉长射程（700–1450），释放奥术光束造成 75/115/155/195/235 (+90% AP) 魔法伤害。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 9,
            .cd_per = 1,
            .mana = 80,
            .dmg = 75,
            .dmg_per = 40,
            .ap = 0.90,
            .dtype = .magic,
            .range = q_max_range,
            .radius = q_half_width,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "毁灭之眼",
            .desc = "召唤奥术轰击（1000 范围），造成 50/85/120/155/190 (+65% AP) 魔法伤害并减速；中心伤害 +66.7% 且减速提升至 60–80%。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 14,
            .cd_per = 1,
            .mana = 80,
            .dmg = 50,
            .dmg_per = 35,
            .ap = 0.65,
            .dtype = .magic,
            .range = w_range,
            .radius = w_outer_radius,
            .delay = w_delay,
            .cc = .slow,
            .cc_amt = w_outer_slow,
            .cc_dur = w_slow_dur,
            .windup = 0.20,
            .recover = 0.15,
        },
        .{
            .name = "冲击之球",
            .desc = "发射冲击法球，造成 70/100/130/160/190 (+45% AP) 魔法伤害并眩晕 0.75–2.25 秒（随飞行距离提升）。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 13,
            .cd_per = 0.5,
            .mana = 60,
            .dmg = 70,
            .dmg_per = 30,
            .ap = 0.45,
            .dtype = .magic,
            .range = e_range,
            .radius = e_width,
            .speed = e_speed,
            .cc = .stun,
            .cc_dur = 2.25,
            .windup = 0.20,
            .recover = 0.15,
        },
        .{
            .name = "奥术风暴",
            .desc = "原地引导并获得 4/5/6 发超远奥术导弹（5000 范围），每发造成 170/220/270 (+45% AP) 魔法伤害；命中英雄会提升后续导弹伤害。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 130,
            .cd_per = 15,
            .mana = 100,
            .dmg = 170,
            .dmg_per = 50,
            .ap = 0.45,
            .dtype = .magic,
            .range = r_range,
            .radius = r_radius,
            .windup = 0.20,
            .recover = 0,
        },
    },
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .rabadons, .void_staff, .zhonyas },
};

fn clampToRange(origin: Vec2, cursor: Vec2, max_range: f32) Vec2 {
    const d = cursor.sub(origin);
    const len = d.len();
    if (len <= max_range) return cursor;
    return origin.add(d.mul(max_range / len));
}

fn endUltimate(h: *comp.Hero) void {
    h.kit.dyn.u[1] = 0;
    h.kit.dyn.u[3] = 0;
    h.spell.alt_cd[2] = 0;
    h.spell.alt_cd[3] = 0;
    const full_cd = h.spell.charges[3].timer;
    if (full_cd > 0) {
        h.cd[3] = full_cd;
        h.cd_max[3] = full_cd;
        h.spell.charges[3].timer = 0;
    }
}

fn fireQ(g: *Game, e: Entity, h: *comp.Hero, cursor: Vec2) void {
    const p = c.posOf(g, e);
    const st = if (g.w.get(e, .stats)) |s| s.* else data.Stats{};
    const rank = @max(@as(u8, 1), h.rank[0]);
    const charge_t = h.spell.charges[0].timer;
    const frac = std.math.clamp(charge_t / q_charge_full, 0.0, 1.0);
    const range = q_min_range + (q_max_range - q_min_range) * frac;
    const dir = c.dirTo(p, cursor);
    const q_def = &def.abilities[0];
    const dmg = q_def.damage(rank, st);

    _ = c.rectHit(g, e, p, dir.angle(), range, q_half_width, q_def, dmg, .none, 0, 0);
    g.fx(p, .{
        .kind = .beam,
        .dur = 0.25,
        .radius = range,
        .width = q_half_width,
        .dir = dir.angle(),
        .to = p.add(dir.mul(range)),
        .color = q_def.color,
    });

    const full_cd = if (h.spell.charges[0].recharge > 0) h.spell.charges[0].recharge else q_def.cooldown(rank, st);
    h.kit.dyn.u[0] = 0;
    h.spell.charges[0].timer = 0;
    h.spell.charges[0].recharge = 0;
    h.cd[0] = full_cd;
    h.cd_max[0] = full_cd;
    h.cast_lock = 0.20;
}

fn fireRShot(g: *Game, e: Entity, h: *comp.Hero, cursor: Vec2) void {
    if (h.spell.alt_cd[3] > 0 or h.kit.dyn.u[1] == 0) return;
    const p = c.posOf(g, e);
    const st = if (g.w.get(e, .stats)) |s| s.* else data.Stats{};
    const team = c.teamOf(g, e);
    const rank = @max(@as(u8, 1), h.rank[3]);
    const r_def = &def.abilities[3];
    const hit_p = clampToRange(p, cursor, r_range);

    const base_dmg = r_def.damage(rank, st);
    const per_stack = 20.0 + 5.0 * @as(f32, @floatFromInt(c.rankIdx(rank, 3))) + 0.05 * st.ap;
    const total_dmg = base_dmg + @as(f32, @floatFromInt(h.kit.dyn.u[3])) * per_stack;

    const targets = c.effect.queryCircle(g, e, team, hit_p, r_radius, .{});
    var hit_hero = false;
    for (targets.slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = total_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_burst });
        if (g.w.get(dst, .unit)) |tu| {
            if (tu.kind == .hero) hit_hero = true;
        }
    }
    if (hit_hero) h.kit.dyn.u[3] +|= 1;

    g.fx(hit_p, .{ .kind = .burst, .dur = 0.32, .radius = r_radius, .color = r_def.color });
    h.kit.dyn.u[1] -= 1;
    h.spell.alt_cd[3] = r_shot_interval;
    if (h.kit.dyn.u[1] == 0) endUltimate(h);
}

fn resolveW(g: *Game, e: Entity, h: *comp.Hero) void {
    const team = c.teamOf(g, e);
    const center = Vec2.init(h.spell.charges[1].timer, h.spell.charges[1].recharge);
    const dmg = h.spell.charges[2].timer;
    const rank: u8 = @intFromFloat(@max(1.0, h.spell.charges[2].recharge));
    const w_def = &def.abilities[1];
    const center_slow = 0.60 + 0.05 * @as(f32, @floatFromInt(c.rankIdx(rank, 5)));
    const center_dmg = dmg * (1.0 + 2.0 / 3.0);

    const targets = c.effect.queryCircle(g, e, team, center, w_outer_radius, .{});
    for (targets.slice()) |dst| {
        const dst_pos = c.posOf(g, dst);
        const dst_rad = if (g.w.get(dst, .unit)) |u| u.radius else 0;
        const in_center = dst_pos.dist(center) <= w_inner_radius + dst_rad;
        g.hit(.{
            .src = e,
            .dst = dst,
            .amount = if (in_center) center_dmg else dmg,
            .dtype = .magic,
            .flags = .{ .ability = true },
            .style = .zone_magic,
        });
        _ = c.effect.applyCc(g, e, dst, .slow, w_slow_dur, if (in_center) center_slow else w_outer_slow);
    }

    g.fx(center, .{ .kind = .burst, .dur = 0.35, .radius = w_outer_radius, .color = w_def.color });
    g.fx(center, .{ .kind = .ring, .dur = 0.35, .radius = w_inner_radius, .color = w_def.color });
    h.kit.dyn.u[2] = 0;
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    if (h.spell.overrides[slot].active) return c.spellbook.effectiveManaCost(c.spellbook.resolveSlot(h, slot));
    const r = c.rankIdx(h.rank[slot], 5);
    return switch (slot) {
        0 => if (h.kit.dyn.u[0] == 1) 0 else 80.0 + 10.0 * @as(f32, @floatFromInt(r)),
        1 => 80.0 + 10.0 * @as(f32, @floatFromInt(r)),
        2 => 60.0 + 5.0 * @as(f32, @floatFromInt(r)),
        3 => if (h.kit.dyn.u[1] > 0) 0 else 100.0,
        else => 0,
    };
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    if (h.kit.dyn.u[0] == 1) s.ms *= 0.65;
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = g;
    _ = e;
    _ = cursor;
    if (h.kit.dyn.u[0] == 1 and slot != 0) return false;
    if (h.kit.dyn.u[1] > 0 and slot != 3) return false;
    return true;
}

pub fn empoweredAttack(g: *const Game, e: Entity, h: *const comp.Hero) bool {
    _ = g;
    _ = e;
    return h.spell.alt_cd[0] <= 0;
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (h.spell.alt_cd[0] > 0) return;
    const tu = g.aliveUnit(target) orelse return;
    const st = if (g.w.get(e, .stats)) |s| s.* else data.Stats{};
    const base_restore = c.effect.levelLerp(h.level, 30.0, 225.0);
    const restore = if (tu.kind == .hero) base_restore * 2.0 else base_restore;
    const max_mp = @max(h.mp, st.mp);
    h.mp = @min(max_mp, h.mp + restore);
    h.spell.alt_cd[0] = passive_cd;
    h.spell.alt_cd_max[0] = passive_cd;
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    if (slot == 0 and h.kit.dyn.u[0] == 1) {
        fireQ(g, e, h, cursor);
        return true;
    }
    if (slot == 3 and h.kit.dyn.u[1] > 0) {
        fireRShot(g, e, h, cursor);
        return true;
    }
    return false;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const p = c.posOf(g, e);
    const team = c.teamOf(g, e);

    switch (ctx.slot) {
        0 => {
            const full_cd = ctx.spell.def.cooldown(ctx.spell.rank, ctx.stats);
            h.kit.dyn.u[0] = 1;
            h.spell.charges[0].timer = 0;
            h.spell.charges[0].recharge = full_cd;
            h.kit.dyn.channel.cursor = ctx.cursor;
            h.cd[0] = 0;
            h.cast_lock = 0;
        },
        1 => {
            const target_p = clampToRange(p, ctx.cursor, w_range);
            h.kit.dyn.u[2] = 1;
            h.spell.alt_cd[1] = w_delay;
            h.spell.charges[1].timer = target_p.x;
            h.spell.charges[1].recharge = target_p.y;
            h.spell.charges[2].timer = ctx.dmg;
            h.spell.charges[2].recharge = @floatFromInt(ctx.spell.rank);
            g.fx(target_p, .{ .kind = .ring, .dur = w_delay, .radius = w_outer_radius, .color = ctx.spell.def.color });
        },
        2 => {
            const rad: f32 = if (g.w.get(e, .unit)) |u| u.radius else 0;
            const dir = c.dirTo(p, ctx.cursor);
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = team,
                .start = p.add(dir.mul(rad)),
                .dir = dir,
                .speed = e_speed,
                .range = e_range,
                .width = e_width,
                .dmg = ctx.dmg,
                .dtype = .magic,
                .pierce = true,
                .ability = null,
                .color = ctx.spell.def.color,
                .size = e_proj_tag_size,
            });
        },
        3 => {
            const rank = @max(@as(u8, 1), ctx.spell.rank);
            const full_cd = ctx.spell.def.cooldown(rank, ctx.stats);
            h.kit.dyn.u[1] = 4 + @as(u8, @intCast(c.rankIdx(rank, 3)));
            h.kit.dyn.u[3] = 0;
            h.spell.alt_cd[2] = r_window_dur;
            h.spell.alt_cd[3] = 0;
            h.spell.charges[3].timer = full_cd;
            h.cd[3] = 0;
            h.cast_lock = 0;
            if (g.w.get(e, .mover)) |m| c.movement.stop(m);
        },
        else => {},
    }
}

pub fn onMoveOrder(g: *Game, e: Entity, p: Vec2) bool {
    _ = p;
    const h = g.w.get(e, .hero) orelse return false;
    if (h.kit.dyn.u[1] > 0) {
        endUltimate(h);
    }
    return false;
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const b = g.w.get(e, .buffs);
    const interrupted = if (b) |buffs| c.effect.blocksCast(buffs) else false;

    if (h.kit.dyn.u[0] == 1) {
        if (interrupted) {
            const full_cd = h.spell.charges[0].recharge;
            h.kit.dyn.u[0] = 0;
            h.spell.charges[0].timer = 0;
            h.spell.charges[0].recharge = 0;
            h.cd[0] = full_cd;
            h.cd_max[0] = full_cd;
        } else {
            h.cd[0] = 0;
            h.spell.charges[0].timer += c.dt;
            if (h.spell.charges[0].timer >= q_charge_max_hold) {
                fireQ(g, e, h, h.kit.dyn.channel.cursor);
            }
        }
    }

    if (h.kit.dyn.u[2] == 1 and h.spell.alt_cd[1] <= 0) {
        resolveW(g, e, h);
    }

    if (h.kit.dyn.u[1] > 0) {
        if (interrupted or h.spell.alt_cd[2] <= 0) {
            endUltimate(h);
        } else {
            h.cd[3] = 0;
            if (g.w.get(e, .mover)) |m| c.movement.stop(m);
        }
    }

    var pq = g.w.query(&.{ .proj });
    while (pq.next()) |pr| {
        const proj = pr.get(.proj);
        if (!proj.origin_src.eql(e) or proj.size != e_proj_tag_size or proj.nhits == 0) continue;
        const hit_tgt = proj.hits[0];
        const traveled = @max(0.0, proj.max_range - @max(0.0, proj.left));
        const frac = std.math.clamp(traveled / proj.max_range, 0.0, 1.0);
        _ = c.effect.applyCc(g, proj.src, hit_tgt, .stun, 0.75 + 1.50 * frac, 0);
        g.w.kill(pr.e);
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    _ = st;
    _ = p;
    _ = a;
    if (h.kit.dyn.u[0] == 1) {
        if (slot != 0) return false;
        const frac = std.math.clamp(h.spell.charges[0].timer / q_charge_full, 0.0, 1.0);
        const cur_range = q_min_range + (q_max_range - q_min_range) * frac;
        if (dist <= cur_range * 0.90 or h.spell.charges[0].timer >= q_charge_full) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.15)) } });
            return true;
        }
        return false;
    }
    if (h.kit.dyn.u[1] > 0) {
        if (slot == 3 and h.spell.alt_cd[3] <= 0 and dist <= r_range * 0.95) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp.add(vel.mul(0.20)) } });
            return true;
        }
        return false;
    }
    return switch (slot) {
        0 => if (dist <= q_max_range * 0.92) blk: {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.20)) } });
            break :blk true;
        } else false,
        1 => if (dist <= w_range * 0.92) blk: {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp.add(vel.mul(0.30)) } });
            break :blk true;
        } else false,
        2 => if (dist <= e_range * 0.90) blk: {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp.add(vel.mul(0.20)) } });
            break :blk true;
        } else false,
        3 => if (dist <= r_range * 0.90 and (ehp.hp < ehp.max * 0.65 or dist > q_max_range)) blk: {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp.add(vel.mul(0.25)) } });
            break :blk true;
        } else false,
        else => false,
    };
}

test "xerath passive restores double mana on hero attack and sets cooldown" {
    const g = try c.testDuel(.xerath);
    defer g.destroy();
    const me = g.player;
    const foe = g.heroes[1][0];
    const h = g.w.get(me, .hero).?;

    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.tick();
    h.mp = 100;
    try std.testing.expect(empoweredAttack(g, me, h));

    g.command(me, .{ .attack = foe });
    c.runSim(g, 0.8);

    try std.testing.expect(h.mp > 450);
    try std.testing.expect(h.spell.alt_cd[0] > 0);
    try std.testing.expect(!empoweredAttack(g, me, h));
}

test "xerath Q charge extends range beyond base 700" {
    const g = try c.testDuel(.xerath);
    defer g.destroy();
    const me = g.player;
    const foe = g.heroes[1][0];
    const h = g.w.get(me, .hero).?;

    g.teleport(foe, .{ .x = 7550, .y = 7000 }); // 1150 units away (> 700, < 1450)
    g.tick();
    h.mp = g.w.get(me, .stats).?.mp;

    const hp_before = g.w.get(foe, .health).?.hp;
    g.command(me, .{ .cast = .{ .slot = 0, .at = .{ .x = 7550, .y = 7000 } } });
    c.runSim(g, 1.3);
    try std.testing.expectEqual(@as(u8, 1), h.kit.dyn.u[0]);

    g.command(me, .{ .cast = .{ .slot = 0, .at = .{ .x = 7550, .y = 7000 } } });
    c.runSim(g, 0.4);

    try std.testing.expectEqual(@as(u8, 0), h.kit.dyn.u[0]);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before - 100);
    try std.testing.expect(h.cd[0] > 0);
}

test "xerath W deals amplified center damage and slows" {
    const g = try c.testDuel(.xerath);
    defer g.destroy();
    const me = g.player;
    const foe = g.heroes[1][0];
    const h = g.w.get(me, .hero).?;

    g.teleport(foe, .{ .x = 6900, .y = 7000 });
    g.tick();
    h.mp = g.w.get(me, .stats).?.mp;

    const hp_before = g.w.get(foe, .health).?.hp;
    g.command(me, .{ .cast = .{ .slot = 1, .at = .{ .x = 6900, .y = 7000 } } });
    c.runSim(g, 0.8);

    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before - 140);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
}

test "xerath E stuns longer at range and R fires 6 shots with hero-hit stacking" {
    const g = try c.testDuel(.xerath);
    defer g.destroy();
    const me = g.player;
    const foe = g.heroes[1][0];
    const h = g.w.get(me, .hero).?;

    g.teleport(foe, .{ .x = 7300, .y = 7000 }); // 900 units away
    g.tick();
    h.mp = g.w.get(me, .stats).?.mp;

    g.command(me, .{ .cast = .{ .slot = 2, .at = .{ .x = 7300, .y = 7000 } } });
    c.runSim(g, 1.1);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));

    // Wait out cast_lock and test R barrage (rank 3 = 6 shots)
    c.runSim(g, 0.5);
    g.teleport(foe, .{ .x = 8400, .y = 7000 });
    g.tick();
    h.mp = g.w.get(me, .stats).?.mp;

    g.command(me, .{ .cast = .{ .slot = 3, .at = .{ .x = 8400, .y = 7000 } } });
    c.runSim(g, 0.4);
    try std.testing.expectEqual(@as(u8, 6), h.kit.dyn.u[1]);

    const hp_before_r = g.w.get(foe, .health).?.hp;
    g.command(me, .{ .cast = .{ .slot = 3, .at = .{ .x = 8400, .y = 7000 } } });
    c.runSim(g, 0.5);
    try std.testing.expectEqual(@as(u8, 5), h.kit.dyn.u[1]);
    try std.testing.expectEqual(@as(u8, 1), h.kit.dyn.u[3]);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before_r - 120);
}
