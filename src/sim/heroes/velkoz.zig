//! Vel'Koz — The Eye of the Void (维克兹). Clean-room implementation from docs/wiki/velkoz.md.
const c = @import("common.zig");
const std = c.std;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

const passive_dur: f32 = 7.0;
const research_dur: f32 = 7.0;
const q_primary_size: f32 = 42.0;
const q_split_size: f32 = 36.0;
const q_split_range: f32 = 1000.0;
const q_split_speed: f32 = 1900.0;
const w_detonate_delay: f32 = 0.75;
const w_half_width: f32 = 90.0;
const e_detonate_delay: f32 = 0.55;
const e_knockback_thresh: f32 = 420.0;
const e_knockback_dist: f32 = 220.0;
const r_dur: f32 = 2.5;
const r_tick_interval: f32 = 0.20;
const r_max_ticks: u8 = 13;
const r_half_width: f32 = 75.0;

pub const def: c.data.HeroDef = .{
    .name = "维克兹",
    .title = "虚空之眼",
    .role = "法师 / 辅助",
    .lore = "以虚空之眼凝视万物，将所见之物尽数分解并化为纯正的知识。",
    .passive = .{
        "有机分解",
        "技能命中叠加分解层数，满 3 层触发真实伤害并标记【研究】7 秒；普攻刷新层数持续时间。",
    },
    .base = .{
        .hp = 590,
        .mp = 469,
        .hp_regen = 5.5,
        .mp_regen = 8.0,
        .ad = 55,
        .armor = 22,
        .mr = 30,
        .attack_speed = 0.643,
        .ms = 340,
        .range = 525,
    },
    .per = .{
        .hp = 102,
        .mp = 28,
        .hp_regen = 0.55,
        .mp_regen = 0.8,
        .ad = 3.1,
        .armor = 4.7,
        .mr = 1.3,
        .as_pct = 0.015,
    },
    .projectile_speed = 1650,
    .visual_base = .soot,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .zhonyas, .rabadons, .void_staff },
    .abilities = .{
        .{
            .name = "等离子分裂",
            .desc = "发射等离子束，命中敌人、达最大距离或再次施放时垂直分裂为两道光束，造成魔法伤害并减速 70%。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 7,
            .mana = 40,
            .dmg = 80,
            .dmg_per = 40,
            .ap = 0.90,
            .dtype = .magic,
            .range = 1100,
            .radius = 52,
            .speed = 1300,
            .windup = 0.25,
            .recover = 0.05,
            .cc = .slow,
            .cc_amt = 0.70,
            .cc_dur = 1.4,
        },
        .{
            .name = "虚空裂缝",
            .desc = "开启一道虚空裂缝造成魔法伤害，短暂延迟后爆炸造成额外魔法伤害。最多储存 2 层充能。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 1.5,
            .mana = 50,
            .dmg = 30,
            .dmg_per = 20,
            .ap = 0.20,
            .dtype = .magic,
            .range = 1105,
            .radius = w_half_width,
            .windup = 0.05,
            .recover = 0.05,
        },
        .{
            .name = "地质破坏",
            .desc = "轰击目标区域，造成魔法伤害并击飞敌人 0.75 秒；近距离目标还会被击退。",
            .kind = .special,
            .style = .ult_control,
            .cd = 12,
            .cd_per = 0.5,
            .mana = 50,
            .dmg = 70,
            .dmg_per = 30,
            .ap = 0.30,
            .dtype = .magic,
            .range = 800,
            .radius = 225,
            .windup = 0.20,
            .recover = 0.10,
            .cc = .knockup,
            .cc_dur = 0.75,
        },
        .{
            .name = "生命形态瓦解射线",
            .desc = "引导 2.5 秒瓦解射线，随准星转向持续造成伤害并减速 20%；已被【研究】的敌人改为承受真实伤害。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 100,
            .cd_per = 10,
            .mana = 100,
            .dmg = 34.6,
            .dmg_per = 18.25,
            .ap = 0.0962,
            .dtype = .magic,
            .range = 1555,
            .radius = r_half_width,
            .windup = 0.25,
            .recover = 0.10,
            .cc = .slow,
            .cc_amt = 0.20,
            .cc_dur = 1.0,
        },
    },
};

// DynState layout:
// ent[0..3]: tracked targets for Organic Deconstruction
// u[0..3]:   Deconstruction stack count (0..3)
// f[0..3]:   stack decay timer
// f[4..7]:   Research mark remaining timer
// u[4]:      1 while Q primary bolt is in flight
// pt[0..1]:  last known Q primary bolt pos & dir
// f[8], f[9], pt[2], u[5]:   W rift slot A (timer, angle, origin, rank)
// f[10], f[11], pt[3], u[6]: W rift slot B (timer, angle, origin, rank)
// u[7]:      R channel ticks fired (0..13), or 255 while R telegraph is pending
// spell.charges[0].timer/recharge: E caster origin (x, y) for close knockback
// spell.charges[2].timer/recharge: E detonation delay timer & dmg
// spell.charges[3].timer/recharge: E target center (x, y)

pub fn onAbilityCast(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8) void {
    _ = g;
    _ = e;
    if (slot == 3) c.dyn(h).u[7] = 255;
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    const sp = c.spellbook.resolveSlot(h, slot);
    const r: f32 = @floatFromInt(sp.rank -| 1);
    return switch (slot) {
        0 => 40.0 + 5.0 * r,
        1 => 50.0 + 5.0 * r,
        2 => 50.0 + 5.0 * r,
        else => sp.def.mana,
    };
}

pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    _ = g;
    _ = e;
    _ = cursor;
    const ch = &c.dynConst(h).channel;
    if (ch.active and ch.slot == 3 and slot < 4) return false;
    return true;
}

pub fn aim(g: *c.Game, e: c.Entity, p: c.Vec2) void {
    const h = g.w.get(e, .hero) orelse return;
    const ch = &c.dyn(h).channel;
    if (!ch.active or ch.slot != 3) return;
    ch.cursor = p;
    if (g.w.get(e, .pos)) |pos| {
        pos.face = c.dirTo(pos.p, p).angle();
    }
}

pub fn onMoveOrder(g: *c.Game, e: c.Entity, p: c.Vec2) bool {
    _ = p;
    const h = g.w.get(e, .hero) orelse return false;
    const ch = &c.dyn(h).channel;
    return ch.active and ch.slot == 3 and !ch.can_move;
}

pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    _ = cursor;
    if (slot != 0) return false;
    const d = c.dyn(h);
    if (d.u[4] != 1 or !d.recast.active()) return false;

    const split_pos = findAndKillPrimaryQ(g, e) orelse d.pt[0];
    const dir = if (d.pt[1].len() > 1e-3) d.pt[1].norm() else Vec2.init(1, 0);
    spawnQSplitBolts(g, e, h, split_pos, dir, false);
    d.u[4] = 0;
    d.recast.reset();
    return true;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const pos = c.posOf(g, e);
    const dir = c.dirTo(pos, ctx.cursor);
    const d = c.dyn(h);

    switch (ctx.slot) {
        0 => {
            const u = g.w.get(e, .unit) orelse return;
            const start = pos.add(dir.mul(u.radius));
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = u.team,
                .start = start,
                .dir = dir,
                .speed = ctx.spell.def.speed,
                .range = ctx.spell.def.range,
                .width = ctx.spell.def.radius,
                .dmg = ctx.dmg,
                .dtype = ctx.spell.def.dtype,
                .pierce = false,
                .ability = &def.abilities[0],
                .size = q_primary_size,
            });
            d.u[4] = 1;
            d.pt[0] = start;
            d.pt[1] = dir;
            d.recast.arm(0, 1.15, 2);
        },
        1 => {
            const ang = dir.angle();
            const end_p = pos.add(dir.mul(ctx.spell.def.range));
            g.fx(pos, .{
                .kind = .telegraph_rect,
                .dur = w_detonate_delay,
                .radius = ctx.spell.def.range,
                .width = w_half_width,
                .dir = ang,
                .to = end_p,
                .team = c.teamOf(g, e),
                .color = c.data.hero(h.kind).color,
            });
            _ = c.rectHit(g, e, pos, ang, ctx.spell.def.range, w_half_width, &def.abilities[1], ctx.dmg, .none, 0, 0);

            if (d.f[8] <= 0) {
                d.f[8] = w_detonate_delay;
                d.f[9] = ang;
                d.pt[2] = pos;
                d.u[5] = ctx.spell.rank;
            } else {
                d.f[10] = w_detonate_delay;
                d.f[11] = ang;
                d.pt[3] = pos;
                d.u[6] = ctx.spell.rank;
            }
        },
        2 => {
            const dist = @min(pos.dist(ctx.cursor), ctx.spell.def.range);
            const target_p = pos.add(dir.mul(dist));
            g.fx(target_p, .{
                .kind = .telegraph_ring,
                .dur = e_detonate_delay,
                .radius = ctx.spell.def.radius,
                .team = c.teamOf(g, e),
                .color = c.data.hero(h.kind).color,
            });
            h.spell.charges[0].timer = pos.x;
            h.spell.charges[0].recharge = pos.y;
            h.spell.charges[2].timer = e_detonate_delay;
            h.spell.charges[2].recharge = ctx.dmg;
            h.spell.charges[3].timer = target_p.x;
            h.spell.charges[3].recharge = target_p.y;
        },
        3 => {
            d.u[7] = 0;
            c.startChannel(h, 3, r_dur, ctx.cursor, .none, false);
            if (g.w.get(e, .mover)) |m| c.movement.stop(m);
            if (g.w.get(e, .order)) |o| o.* = .{};
            fireBeamTick(g, e, h, ctx.cursor);
            d.u[7] = 1;
        },
        else => {},
    }
}

pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const st = g.w.get(e, .stats).?.*;

    // Maintain W 2-charge bank
    const w_rank = h.rank[1];
    const base_w_cd: f32 = if (w_rank > 0) 19.0 - @as(f32, @floatFromInt(w_rank - 1)) else 19.0;
    const w_recharge = @max(1.0, base_w_cd * 100.0 / (100.0 + st.haste));
    if (h.spell.charges[1].max != 2) {
        c.spellbook.initCharges(h, 1, 2, w_recharge, 2);
    } else {
        h.spell.charges[1].recharge = w_recharge;
    }

    // Decay passive stacks & research timers
    for (0..4) |i| {
        if (d.f[i] > 0) {
            d.f[i] -= c.dt;
            if (d.f[i] <= 0) {
                d.f[i] = 0;
                d.u[i] = 0;
            }
        }
        if (d.f[4 + i] > 0) {
            d.f[4 + i] -= c.dt;
            if (d.f[4 + i] <= 0) d.f[4 + i] = 0;
        }
        if (d.u[i] == 0 and d.f[4 + i] <= 0) d.ent[i] = .none;
    }

    // Tick Q recast window and split on impact or max range
    if (d.recast.tick(c.dt)) |_| {}
    if (d.u[4] == 1) {
        var found_q: Entity = .none;
        var q = g.w.query(&.{ .proj, .pos });
        while (q.next()) |r| {
            const p = r.get(.proj);
            if (p.src.eql(e) and p.size == q_primary_size and p.ability == &def.abilities[0]) {
                found_q = r.e;
                d.pt[0] = r.get(.pos).p;
                d.pt[1] = p.dir;
                if (p.left <= p.speed * c.dt * 1.05) {
                    g.w.kill(r.e);
                    spawnQSplitBolts(g, e, h, d.pt[0], d.pt[1], false);
                    d.u[4] = 0;
                    d.recast.reset();
                }
                break;
            }
        }
        if (found_q.isNone() and d.u[4] == 1) {
            // Primary bolt impacted an enemy and was removed by projectile.system
            const dir = if (d.pt[1].len() > 1e-3) d.pt[1].norm() else Vec2.init(1, 0);
            spawnQSplitBolts(g, e, h, d.pt[0], dir, true);
            d.u[4] = 0;
            d.recast.reset();
        }
    }

    // Tick W delayed detonations
    tickWRift(g, e, h, st, &d.f[8], d.f[9], d.pt[2], d.u[5]);
    tickWRift(g, e, h, st, &d.f[10], d.f[11], d.pt[3], d.u[6]);

    // Tick E delayed detonation
    if (h.spell.charges[2].timer > 0) {
        h.spell.charges[2].timer -= c.dt;
        if (h.spell.charges[2].timer <= 0) {
            detonateE(g, e, h);
        }
    }

    // Emit R windup telegraph line once windup begins
    if (h.cast.slot == 3 and h.cast.t > 0 and d.u[7] == 255) {
        const pos = c.posOf(g, e);
        const dir = c.dirTo(pos, h.cast.at);
        g.fx(pos, .{
            .kind = .telegraph_rect,
            .dur = h.cast.t + c.dt,
            .radius = def.abilities[3].range,
            .width = r_half_width,
            .dir = dir.angle(),
            .to = pos.add(dir.mul(def.abilities[3].range)),
            .team = c.teamOf(g, e),
            .color = c.data.hero(h.kind).color,
        });
        d.u[7] = 0;
    }

    // Tick R channel beam
    if (d.channel.active and d.channel.slot == 3) {
        if (g.w.get(e, .mover)) |m| c.movement.stop(m);
        if (g.w.get(e, .order)) |o| o.* = .{};
        if (g.w.get(e, .pos)) |pos| pos.face = c.dirTo(pos.p, d.channel.cursor).angle();
        const elapsed = d.channel.dur - d.channel.t;
        while (d.u[7] < r_max_ticks and @as(f32, @floatFromInt(d.u[7])) * r_tick_interval <= elapsed + 1e-4) {
            fireBeamTick(g, e, h, d.channel.cursor);
            d.u[7] += 1;
        }
    }
}

pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    _ = dealt;
    if (tu.kind.structure()) return;
    if (flags.basic and !flags.proc) {
        refreshPassive(c.dyn(h), dst);
        return;
    }
    if (flags.ability and !flags.proc) {
        addPassiveStack(g, src, dst, h);
    }
}

pub fn aiCombo(g: *c.Game, e: c.Entity, h: *c.comp.Hero, st: *c.data.Stats, p: c.Vec2, slot: u8, a: *const c.data.Ability, tp: c.Vec2, vel: c.Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    _ = st;
    if (c.dynConst(h).channel.active) return false;
    switch (slot) {
        0 => if (dist <= a.range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.20)) } });
            return true;
        },
        1 => if (dist <= a.range * 0.85) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp.add(vel.mul(0.15)) } });
            return true;
        },
        2 => if (dist <= a.range * 0.90) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp.add(vel.mul(0.22)) } });
            return true;
        },
        3 => {
            const my_hp = g.w.get(e, .health) orelse return false;
            if (dist <= a.range * 0.85 and (ehp.hp < ehp.max * 0.80 or my_hp.hp < my_hp.max * 0.60 or p.dist(tp) < 900)) {
                g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
                return true;
            }
        },
        else => {},
    }
    return false;
}

// ----------------------------------------------------------------- helpers

fn findAndKillPrimaryQ(g: *Game, e: Entity) ?Vec2 {
    var q = g.w.query(&.{ .proj, .pos });
    while (q.next()) |r| {
        const p = r.get(.proj);
        if (p.src.eql(e) and p.size == q_primary_size and p.ability == &def.abilities[0]) {
            const pos = r.get(.pos).p;
            g.w.kill(r.e);
            return pos;
        }
    }
    return null;
}

fn spawnQSplitBolts(g: *Game, e: Entity, h: *c.comp.Hero, origin: Vec2, dir: Vec2, skip_hit_core: bool) void {
    const u = g.w.get(e, .unit) orelse return;
    const st = g.w.get(e, .stats).?.*;
    const sp = c.spellbook.resolveSlot(h, 0);
    const dmg = c.spellbook.computeDamage(sp, st);
    g.emit(.{ .area = .{ .p = origin, .dir = dir.angle(), .radius = 130.0, .a = &def.abilities[0], .src = e } });
    const perp = Vec2.init(-dir.y, dir.x);
    const offset: f32 = if (skip_hit_core) 115.0 else 0.0;
    inline for (.{ 1.0, -1.0 }) |sign| {
        const sd = perp.mul(sign);
        _ = c.projectile.spawnLinear(g, .{
            .src = e,
            .team = u.team,
            .start = origin.add(sd.mul(offset)),
            .dir = sd,
            .speed = q_split_speed,
            .range = q_split_range,
            .width = def.abilities[0].radius,
            .dmg = dmg,
            .dtype = .magic,
            .pierce = false,
            .ability = &def.abilities[0],
            .size = q_split_size,
        });
    }
}

fn detonateE(g: *Game, e: Entity, h: *c.comp.Hero) void {
    h.spell.charges[2].timer = 0;
    const caster_p = Vec2.init(h.spell.charges[0].timer, h.spell.charges[0].recharge);
    const dmg = h.spell.charges[2].recharge;
    const target_p = Vec2.init(h.spell.charges[3].timer, h.spell.charges[3].recharge);
    const dir_ang = c.dirTo(caster_p, target_p).angle();

    g.emit(.{ .area = .{ .p = target_p, .dir = dir_ang, .radius = def.abilities[2].radius, .a = &def.abilities[2], .src = e } });
    const targets = c.effect.queryCircle(g, e, c.teamOf(g, e), target_p, def.abilities[2].radius, .{});
    for (targets.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
        _ = c.effect.applyCc(g, e, dst, .knockup, 0.75, 0);
        if (c.posOf(g, dst).dist(caster_p) <= e_knockback_thresh) {
            c.effect.displaceUnit(g, dst, caster_p, e_knockback_dist);
        }
    }
}

fn tickWRift(g: *Game, e: Entity, h: *c.comp.Hero, st: c.data.Stats, timer: *f32, ang: f32, origin: Vec2, rank_in: u8) void {
    if (timer.* <= 0) return;
    timer.* -= c.dt;
    if (timer.* > 0) return;
    timer.* = 0;

    const r = @as(f32, @floatFromInt(@max(1, rank_in) - 1));
    const dmg = 45.0 + 30.0 * r + 0.25 * st.ap;
    _ = h;
    g.emit(.{ .area = .{ .p = origin, .dir = ang, .radius = w_half_width, .a = &def.abilities[1], .src = e } });
    _ = c.rectHit(g, e, origin, ang, def.abilities[1].range, w_half_width, &def.abilities[1], dmg, .none, 0, 0);
}

fn fireBeamTick(g: *Game, e: Entity, h: *c.comp.Hero, cursor: Vec2) void {
    const st = g.w.get(e, .stats).?.*;
    const pos = c.posOf(g, e);
    const dir = c.dirTo(pos, cursor);
    const ang = dir.angle();
    const r_rank = @max(1, h.rank[3]);
    const dmg = def.abilities[3].damage(r_rank, st);
    const d = c.dyn(h);
    const add_stack = (d.u[7] % 3) == 0;

    const targets = c.effect.queryRect(g, e, c.teamOf(g, e), pos, ang, def.abilities[3].range, r_half_width, .{});
    for (targets.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        const researched = isResearched(d, dst);
        g.hit(.{
            .src = e,
            .dst = dst,
            .amount = dmg,
            .dtype = if (researched) .true_damage else .magic,
            .flags = .{ .ability = true, .proc = true },
            .style = .ult_burst,
        });
        _ = c.effect.applyCc(g, e, dst, .slow, 1.0, 0.20);
        if (add_stack) addPassiveStack(g, e, dst, h);
    }
    g.emit(.{ .area = .{ .p = pos, .dir = ang, .radius = def.abilities[3].range, .a = &def.abilities[3], .src = e } });
}

fn isResearched(d: *const c.kits.DynState, dst: Entity) bool {
    for (d.ent, 0..) |ent, i| {
        if (ent.eql(dst) and d.f[4 + i] > 0) return true;
    }
    return false;
}

fn refreshPassive(d: *c.kits.DynState, dst: Entity) void {
    for (d.ent, 0..) |ent, i| {
        if (ent.eql(dst)) {
            if (d.u[i] > 0) d.f[i] = passive_dur;
            if (d.f[4 + i] > 0) d.f[4 + i] = research_dur;
            return;
        }
    }
}

fn findOrAllocSlot(g: *Game, d: *c.kits.DynState, dst: Entity) usize {
    for (d.ent, 0..) |ent, i| {
        if (ent.eql(dst)) return i;
    }
    for (d.ent, 0..) |ent, i| {
        if (ent.isNone() or g.aliveUnit(ent) == null or (d.u[i] == 0 and d.f[4 + i] <= 0)) {
            d.ent[i] = dst;
            d.u[i] = 0;
            d.f[i] = 0;
            d.f[4 + i] = 0;
            return i;
        }
    }
    var best: usize = 0;
    var best_score: f32 = 1e9;
    for (d.ent, 0..) |ent, i| {
        const hero_weight: f32 = if (g.w.has(ent, .hero)) 100.0 else 0.0;
        const score = hero_weight + d.f[i] + d.f[4 + i];
        if (score < best_score) {
            best_score = score;
            best = i;
        }
    }
    d.ent[best] = dst;
    d.u[best] = 0;
    d.f[best] = 0;
    d.f[4 + best] = 0;
    return best;
}

fn addPassiveStack(g: *Game, src: Entity, dst: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const idx = findOrAllocSlot(g, d, dst);
    d.u[idx] +|= 1;
    d.f[idx] = passive_dur;
    if (d.u[idx] >= 3) {
        d.u[idx] = 0;
        d.f[idx] = 0;
        d.f[4 + idx] = research_dur;
        const st = g.w.get(src, .stats).?.*;
        const proc_dmg = c.effect.levelLerp(h.level, 35.0, 205.0) + 0.50 * st.ap;
        g.hit(.{
            .src = src,
            .dst = dst,
            .amount = proc_dmg,
            .dtype = .true_damage,
            .flags = .{ .ability = true, .proc = true },
            .style = .ult_burst,
        });
    }
}

test "velkoz passive 3 stacks trigger true damage and research R" {
    const g = try c.testDuel(.velkoz);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;

    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();

    const hp_before = g.w.get(foe, .health).?.hp;
    // W hits twice (initial + detonation) = 2 passive stacks
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.90);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before);

    // E hits for 3rd stack -> knockup + true damage + Research mark after detonation delay
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.85);
    try std.testing.expect(isResearched(c.dynConst(h), foe));

    // R deals true damage to researched foe and applies slow
    const hp_pre_r = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 1.0);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_pre_r);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
}

test "velkoz Q splits on recast and W uses 2 charges" {
    const g = try c.testDuel(.velkoz);
    defer g.destroy();
    const p = g.player;
    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;
    g.tick();

    try std.testing.expectEqual(@as(u8, 2), h.spell.charges[1].max);
    try std.testing.expectEqual(@as(u8, 2), h.spell.charges[1].charges);

    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6800, .y = 7000 } } });
    c.runSim(g, 1.65);
    try std.testing.expectEqual(@as(u8, 1), h.spell.charges[1].charges);

    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6800, .y = 7000 } } });
    c.runSim(g, 0.25);
    try std.testing.expectEqual(@as(u8, 0), h.spell.charges[1].charges);

    // Cast Q and recast mid-flight past cast_lock (0.30s)
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 7200, .y = 7000 } } });
    c.runSim(g, 0.35);
    try std.testing.expectEqual(@as(u8, 1), c.dynConst(h).u[4]);

    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 7200, .y = 7000 } } });
    g.tick();
    try std.testing.expectEqual(@as(u8, 0), c.dynConst(h).u[4]);

    var splits: usize = 0;
    var q = g.w.query(&.{.proj});
    while (q.next()) |r| {
        if (r.get(.proj).src.eql(p) and r.get(.proj).size == q_split_size) splits += 1;
    }
    try std.testing.expectEqual(@as(usize, 2), splits);
}

test "velkoz E knocks back close targets" {
    const g = try c.testDuel(.velkoz);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;

    g.teleport(foe, .{ .x = 6550, .y = 7000 });
    g.tick();

    const start_x = g.w.get(foe, .pos).?.p.x;
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6550, .y = 7000 } } });
    c.runSim(g, 0.35);
    try std.testing.expectApproxEqAbs(start_x, g.w.get(foe, .pos).?.p.x, 1.0);
    c.runSim(g, 0.55);
    try std.testing.expect(g.w.get(foe, .pos).?.p.x > start_x + 50.0);
}
