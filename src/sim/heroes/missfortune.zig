//! Miss Fortune (厄运小姐), The Bounty Hunter: target-switching marksman with Double Up ricochet and Bullet Time.
const c = @import("common.zig");
const std = c.std;
const math = c.math;
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

pub const def: data.HeroDef = .{
    .name = "厄运小姐",
    .title = "赏金猎人",
    .role = "射手",
    .lore = "驾驭双管火铳的比尔吉沃特赏金猎人，以精准弹射与铺天盖地的弹幕主宰战场。",
    .passive = .{
        "轻挑",
        "攻击新目标时造成50-100%攻击力的额外物理伤害（对小兵和建筑减半），并缩短W技能冷却2秒。",
    },
    .base = .{
        .hp = 640,
        .mp = 300,
        .hp_regen = 3.75,
        .mp_regen = 8.0,
        .ad = 52,
        .armor = 28,
        .mr = 30,
        .attack_speed = 0.656,
        .ms = 325,
        .range = 550,
    },
    .per = .{
        .hp = 103,
        .mp = 40,
        .hp_regen = 0.65,
        .mp_regen = 0.65,
        .ad = 2.4,
        .armor = 4.2,
        .mr = 1.3,
        .as_pct = 0.030,
    },
    .projectile_speed = 2000,
    .visual_base = .pyre,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .berserkers, .eclipse, .infinity_edge, .bloodthirster, .bastionbreaker },
    .abilities = .{
        .{
            .name = "一箭双雕",
            .desc = "向敌人射击造成20/45/70/95/120（+100% AD）（+35% AP）物理伤害并弹射至其身后敌人；若击杀第一目标，弹射必定暴击。",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 7,
            .cd_per = 1,
            .mana = 40,
            .dmg = 20,
            .dmg_per = 25,
            .ad = 1.0,
            .ap = 0.35,
            .dtype = .physical,
            .range = 550,
            .speed = 1800,
            .windup = 0.20,
            .recover = 0.05,
        },
        .{
            .name = "大步流星",
            .desc = "被动：脱战4秒后获得30-50移速，3秒后翻倍至60-100。主动：立即获得最大移速并在4秒内提升40/55/70/85/100%攻速。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 12,
            .mana = 45,
            .range = 0,
            .radius = 550,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "枪林弹雨",
            .desc = "在目标区域降下持续2秒的弹雨，每跳造成8.75/12.5/16.25/20/23.75（+15% AP）魔法伤害并减速40%（+6%每100 AP）。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 18,
            .cd_per = 1,
            .mana = 80,
            .dmg = 8.75,
            .dmg_per = 3.75,
            .ap = 0.15,
            .dtype = .magic,
            .range = 1000,
            .radius = 240,
            .windup = 0.25,
            .recover = 0.05,
        },
        .{
            .name = "弹幕时间",
            .desc = "原地引导3秒向前方扇形倾泻14/16/18波弹幕，每波造成20/30/40（+60% AD）（+25% AP）物理伤害，可暴击造成额外伤害。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 120,
            .cd_per = 10,
            .mana = 100,
            .dmg = 20,
            .dmg_per = 10,
            .ad = 0.60,
            .ap = 0.25,
            .dtype = .physical,
            .range = 1450,
            .radius = 0.30,
            .windup = 0.15,
            .recover = 0.10,
        },
    },
};

const q_cast_range: f32 = 650;
const q_bounce_range: f32 = 500;
const q_bounce_half_angle: f32 = 1.05;
const q_speed: f32 = 1800;
const w_active_dur: f32 = 4.0;
const w_cd_shave: f32 = 2.0;
const e_range: f32 = 1000;
const e_radius: f32 = 240;
const e_dur: f32 = 2.0;
const e_tick_interval: f32 = 0.25;
const r_dur: f32 = 3.0;
const r_range: f32 = 1450;
const r_half_angle: f32 = 0.30;

// DynState layout:
// ent[0]: Love Tap last attacked target
// ent[1]: Q primary homing projectile
// ent[2]: Q primary target entity
// pt[0]: Q cast origin pos
// pt[1]: Q primary target last known pos
// pt[2]: E Make It Rain zone center
// pt[3]: R Bullet Time fixed forward dir
// f[0]: Q base damage
// f[1]: Q crit multiplier (1.75 + crit_dmg)
// f[3]: W passive flat MS bonus
// f[4]: W active AS burst remaining dur
// f[5]: E Make It Rain remaining dur
// f[6]: E slow fraction
// f[7]: R wave accumulator
// f[8]: R stored wave damage
// f[9]: R wave interval
// u[1]: Q primary hit confirmed flag
// u[2]: R remaining waves

fn findQTarget(g: *Game, e: Entity, cursor: ?Vec2) Entity {
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    var best_cursor: Entity = .none;
    var best_cursor_d: f32 = 260.0;
    var best_pos: Entity = .none;
    var best_pos_d: f32 = std.math.floatMax(f32);

    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.aimable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        const dist = tp.dist(pos) - u.radius;
        if (dist > q_cast_range) continue;
        if (cursor) |cur| {
            const cd = tp.dist(cur) - u.radius;
            if (cd < best_cursor_d) {
                best_cursor_d = cd;
                best_cursor = r.e;
            }
        }
        if (dist < best_pos_d) {
            best_pos_d = dist;
            best_pos = r.e;
        }
    }
    return if (!best_cursor.isNone()) best_cursor else best_pos;
}

fn findBounceTarget(g: *Game, e: Entity, primary: Entity, primary_pos: Vec2, dir_angle: f32) Entity {
    const team = c.teamOf(g, e);
    var best: Entity = .none;
    var best_score: f32 = std.math.floatMax(f32);

    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (r.e.eql(primary) or u.kind.structure() or !g.targetable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const rel = r.get(.pos).p.sub(primary_pos);
        const dist = rel.len() - u.radius;
        if (dist > q_bounce_range or rel.len() < 1e-3) continue;
        const ang_off = @abs(math.lerpAngle(0, rel.angle() - dir_angle, 1));
        if (ang_off > q_bounce_half_angle) continue;
        const hero_bias: f32 = if (u.kind == .hero) -120.0 else 0.0;
        const score = dist + ang_off * 180.0 + hero_bias;
        if (score < best_score) {
            best_score = score;
            best = r.e;
        }
    }
    return best;
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = h;
    if (slot == 0) return !findQTarget(g, e, cursor).isNone();
    return true;
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    s.ms += h.kit.dyn.f[3];
    if (h.kit.dyn.f[4] > 0 and h.rank[1] > 0) {
        s.as_pct += 0.40 + 0.15 * @as(f32, @floatFromInt(h.rank[1] - 1));
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const pos = c.posOf(g, e);
    const u = g.w.get(e, .unit) orelse return;
    const a = ctx.spell.def;

    switch (ctx.slot) {
        0 => {
            const tgt = findQTarget(g, e, ctx.cursor);
            if (tgt.isNone()) return;
            const tp = c.posOf(g, tgt);
            const dir = c.dirTo(pos, tp);
            const start = pos.add(dir.mul(u.radius));
            const proj = c.projectile.spawnHoming(g, .{
                .src = e,
                .team = u.team,
                .start = start,
                .target = tgt,
                .speed = q_speed,
                .dmg = ctx.dmg,
                .dtype = .physical,
                .flags = .{ .ability = true },
                .ability = null,
                .color = a.color,
                .size = 24,
            });
            h.kit.dyn.ent[1] = proj;
            h.kit.dyn.ent[2] = tgt;
            h.kit.dyn.pt[0] = pos;
            h.kit.dyn.pt[1] = tp;
            h.kit.dyn.f[0] = ctx.dmg;
            h.kit.dyn.f[1] = 1.75 + ctx.stats.crit_dmg;
            h.kit.dyn.u[1] = 0;
        },
        1 => {
            h.kit.dyn.f[4] = w_active_dur;
            if (ctx.spell.rank > 0) {
                h.kit.dyn.f[3] = 2.0 * (25.0 + 5.0 * @as(f32, @floatFromInt(ctx.spell.rank)));
            }
            g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = 120, .a = a, .src = e } });
        },
        2 => {
            const to = ctx.cursor.sub(pos);
            const target_p = pos.add(c.dirTo(pos, ctx.cursor).mul(@min(to.len(), e_range)));
            const tick_dmg = 8.75 + 3.75 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + 0.15 * ctx.stats.ap;
            _ = g.fields.spawnGroundZone(e, u.team, target_p, e_radius, e_dur, e_tick_interval, tick_dmg, .magic);
            h.kit.dyn.pt[2] = target_p;
            h.kit.dyn.f[5] = e_dur;
            h.kit.dyn.f[6] = @min(0.80, 0.40 + 0.06 * (ctx.stats.ap / 100.0));
            g.emit(.{ .area = .{ .p = target_p, .dir = 0, .radius = e_radius, .a = a, .src = e } });
            g.fx(target_p, .{ .kind = .ring, .dur = e_dur, .radius = e_radius, .color = a.color });
        },
        3 => {
            g.w.get(e, .order).?.* = .{};
            c.movement.stop(g.w.get(e, .mover).?);
            if (g.w.get(e, .attack)) |at| at.windup = 0;
            const dir = c.dirTo(pos, ctx.cursor);
            const waves: u8 = 14 + 2 * @as(u8, @intCast(ctx.spell.rank -| 1));
            const wave_dmg = 20.0 + 10.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + 0.60 * ctx.stats.ad + 0.25 * ctx.stats.ap;
            const interval = r_dur / @as(f32, @floatFromInt(waves));
            h.kit.dyn.pt[3] = dir;
            h.kit.dyn.f[7] = interval * 0.99;
            h.kit.dyn.f[8] = wave_dmg;
            h.kit.dyn.f[9] = interval;
            h.kit.dyn.u[2] = waves;
            c.startChannel(h, 3, r_dur, ctx.cursor, .none, false);
        },
        else => {},
    }
}

pub fn onHurt(g: *Game, e: Entity, h: *comp.Hero, max_hp: f32, dealt: f32, dtype: data.DamageType) void {
    _ = g;
    _ = e;
    _ = max_hp;
    _ = dtype;
    if (dealt > 0 and h.kit.dyn.f[4] <= 0) {
        h.kit.dyn.f[3] = 0;
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    const is_q_primary = !h.kit.dyn.ent[2].isNone() and dst.eql(h.kit.dyn.ent[2]) and flags.ability and !flags.basic and !flags.proc;
    if (is_q_primary) h.kit.dyn.u[1] = 1;
    const is_q_bounce = !h.kit.dyn.ent[3].isNone() and dst.eql(h.kit.dyn.ent[3]) and flags.ability and !flags.basic and !flags.proc;
    if (is_q_bounce) h.kit.dyn.ent[3] = .none;

    // Love Tap triggers on basic attacks and Double Up shots hitting a new target.
    if (!flags.proc and (flags.basic or is_q_primary or is_q_bounce) and !dst.eql(h.kit.dyn.ent[0])) {
        h.kit.dyn.ent[0] = dst;
        const st = g.w.get(src, .stats).?.*;
        const ratio = c.effect.levelLerp(h.level, 0.50, 1.00);
        const mult: f32 = if (tu.kind == .melee or tu.kind == .ranged or tu.kind == .siege or tu.kind.structure()) 0.5 else 1.0;
        const bonus_dmg = st.ad * ratio * mult;
        if (bonus_dmg > 0) {
            g.hit(.{ .src = src, .dst = dst, .amount = bonus_dmg, .dtype = .physical, .flags = .{ .proc = true } });
        }
        h.cd[1] = @max(0.0, h.cd[1] - w_cd_shave);
    }
}

pub fn onMoveOrder(g: *Game, e: Entity, p: Vec2) bool {
    _ = p;
    const h = g.w.get(e, .hero) orelse return false;
    if (h.kit.dyn.channel.active and h.kit.dyn.channel.slot == 3) {
        if (g.w.has(e, .bot)) return true;
        h.kit.dyn.channel = .{};
        h.kit.dyn.u[2] = 0;
        return false;
    }
    return false;
}

fn fireBulletTimeWave(g: *Game, e: Entity, h: *comp.Hero) void {
    const pos = c.posOf(g, e);
    const u = g.w.get(e, .unit) orelse return;
    const st = g.w.get(e, .stats).?.*;
    const angle = h.kit.dyn.pt[3].angle();
    const is_crit = st.crit > 0 and g.prng.random().float(f32) < st.crit;
    const dmg = if (is_crit) h.kit.dyn.f[8] * (1.30 + st.crit_dmg * 0.30) else h.kit.dyn.f[8];
    const targets = c.effect.queryCone(g, e, u.team, pos, angle, r_range, r_half_angle, .{});
    for (targets.slice()) |dst| {
        g.hit(.{
            .src = e,
            .dst = dst,
            .amount = dmg,
            .dtype = .physical,
            .flags = .{ .ability = true, .crit = is_crit },
            .style = def.abilities[3].style,
        });
    }
    g.emit(.{ .area = .{ .p = pos, .dir = angle, .radius = r_range, .a = &def.abilities[3], .src = e } });
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const hp = g.w.get(e, .health).?;
    const u = g.w.get(e, .unit).?;

    // W Strut active + passive MS progression.
    if (h.kit.dyn.f[4] > 0) h.kit.dyn.f[4] = @max(0.0, h.kit.dyn.f[4] - c.dt);
    if (h.rank[1] > 0) {
        const base_ms = 25.0 + 5.0 * @as(f32, @floatFromInt(h.rank[1]));
        const max_ms = base_ms * 2.0;
        const ooc = g.time - hp.last_hit;
        if (h.kit.dyn.f[4] > 0 or ooc >= 7.0) {
            h.kit.dyn.f[3] = max_ms;
        } else if (ooc >= 4.0) {
            h.kit.dyn.f[3] = base_ms;
        } else {
            h.kit.dyn.f[3] = 0;
        }
    } else {
        h.kit.dyn.f[3] = 0;
    }

    // Q Double Up bounce resolution once primary projectile finishes.
    if (!h.kit.dyn.ent[1].isNone()) {
        if (g.w.get(h.kit.dyn.ent[2], .pos)) |tp| h.kit.dyn.pt[1] = tp.p;
        if (g.w.get(h.kit.dyn.ent[1], .proj) == null) {
            h.kit.dyn.ent[1] = .none;
            const primary = h.kit.dyn.ent[2];
            h.kit.dyn.ent[2] = .none;
            if (h.kit.dyn.u[1] == 1) {
                h.kit.dyn.u[1] = 0;
                const primary_died = !(if (g.w.get(primary, .unit)) |tu| tu.alive else false);
                const dir_angle = c.dirTo(h.kit.dyn.pt[0], h.kit.dyn.pt[1]).angle();
                const bounce_tgt = findBounceTarget(g, e, primary, h.kit.dyn.pt[1], dir_angle);
                if (!bounce_tgt.isNone()) {
                    const st = g.w.get(e, .stats).?.*;
                    const crit = primary_died or (st.crit > 0 and g.prng.random().float(f32) < st.crit);
                    const dmg = if (crit) h.kit.dyn.f[0] * h.kit.dyn.f[1] else h.kit.dyn.f[0];
                    h.kit.dyn.ent[3] = bounce_tgt;
                    _ = c.projectile.spawnHoming(g, .{
                        .src = e,
                        .team = u.team,
                        .start = h.kit.dyn.pt[1],
                        .target = bounce_tgt,
                        .speed = q_speed,
                        .dmg = dmg,
                        .dtype = .physical,
                        .flags = .{ .ability = true, .crit = crit },
                        .ability = null,
                        .color = def.abilities[0].color,
                        .size = 24,
                    });
                }
            }
        }
    }

    // E Make It Rain slow ticks.
    if (h.kit.dyn.f[5] > 0) {
        h.kit.dyn.f[5] = @max(0.0, h.kit.dyn.f[5] - c.dt);
        const targets = c.effect.queryCircle(g, e, u.team, h.kit.dyn.pt[2], e_radius, .{});
        for (targets.slice()) |dst| {
            _ = c.effect.applyCc(g, e, dst, .slow, 0.35, h.kit.dyn.f[6]);
        }
    }

    // R Bullet Time stationary channel.
    const ch = &h.kit.dyn.channel;
    if (ch.active and ch.slot == 3) {
        g.w.get(e, .order).?.* = .{};
        c.movement.stop(g.w.get(e, .mover).?);
        if (g.w.get(e, .attack)) |at| at.windup = 0;
        if (g.w.get(e, .pos)) |p| p.face = h.kit.dyn.pt[3].angle();
        h.kit.dyn.f[7] += c.dt;
        while (h.kit.dyn.f[7] >= h.kit.dyn.f[9] and h.kit.dyn.u[2] > 0) {
            h.kit.dyn.f[7] -= h.kit.dyn.f[9];
            h.kit.dyn.u[2] -= 1;
            fireBulletTimeWave(g, e, h);
        }
    }
}

pub fn onChannelEnd(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2, target: Entity) void {
    _ = cursor;
    _ = target;
    if (slot == 3 and h.kit.dyn.u[2] > 0) {
        while (h.kit.dyn.u[2] > 0) {
            h.kit.dyn.u[2] -= 1;
            fireBulletTimeWave(g, e, h);
        }
    }
}

test "missfortune P love tap bonus damage on target switch and W cd shave" {
    if (!@hasField(data.HeroKind, "missfortune")) return;
    const g = try c.testDuel(.missfortune);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.tick();

    const p0 = c.posOf(g, p);
    const foe_pos = p0.add(.{ .x = 350, .y = 0 });
    g.teleport(foe, foe_pos);
    const minion = g.spawnMinion(.melee, 1, 1, p0.add(.{ .x = 300, .y = 120 }), false);
    g.tick();

    // Put W on CD
    g.command(p, .{ .cast = .{ .slot = 1, .at = p0 } });
    g.tick();
    const w_cd0 = g.w.get(p, .hero).?.cd[1];

    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.45);
    const first_hit = hp0 - g.w.get(foe, .health).?.hp;
    try std.testing.expect(first_hit > 0);
    try std.testing.expect(g.w.get(p, .hero).?.cd[1] < w_cd0 - 1.5);

    // Repeat hit on same target deals less than Love Tap hit
    const hp1 = g.w.get(foe, .health).?.hp;
    c.runSim(g, 0.65);
    const repeat_hit = hp1 - g.w.get(foe, .health).?.hp;
    try std.testing.expect(first_hit > repeat_hit);

    // Switching to minion triggers Love Tap again
    const mhp0 = g.w.get(minion, .health).?.hp;
    g.command(p, .{ .attack = minion });
    c.runSim(g, 0.6);
    try std.testing.expect(g.w.get(minion, .health).?.hp < mhp0);
}

test "missfortune Q double up bounces and crits when primary dies, E slows, R channels" {
    if (!@hasField(data.HeroKind, "missfortune")) return;
    const g = try c.testDuel(.missfortune);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.tick();

    const p0 = c.posOf(g, p);
    const m_pos = p0.add(.{ .x = 300, .y = 0 });
    const foe_pos = p0.add(.{ .x = 550, .y = 0 });
    const minion = g.spawnMinion(.ranged, 1, 1, m_pos, false);
    g.w.get(minion, .health).?.hp = 10;
    g.teleport(foe, foe_pos);
    g.tick();

    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = m_pos } });
    c.runSim(g, 0.9);
    if (g.w.get(minion, .unit)) |mu| try std.testing.expect(!mu.alive);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp0);

    // E Make It Rain
    const hp_before_e = g.w.get(foe, .health).?.hp;
    const ms_before_e = g.w.get(foe, .stats).?.ms;
    g.command(p, .{ .cast = .{ .slot = 2, .at = foe_pos } });
    c.runSim(g, 0.6);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before_e);
    try std.testing.expect(g.w.get(foe, .stats).?.ms < ms_before_e);

    // R Bullet Time stationary channel
    const hp_before_r = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = foe_pos } });
    c.runSim(g, 1.0);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before_r);
}
