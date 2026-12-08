//! Veigar (维迦) — The Tiny Master of Evil.
const c = @import("common.zig");
const style = @import("../../style.zig");
const std = c.std;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

const q_proj_speed: f32 = 2200.0;
const q_proj_width: f32 = 70.0;
const w_delay_sec: f32 = 1.221;
const w_radius: f32 = 240.0;
const e_arm_sec: f32 = 0.5;
const e_active_sec: f32 = 3.0;
const e_radius: f32 = 411.0;
const e_wall_half: f32 = 35.0;
const r_proj_speed: f32 = 1400.0;

pub const def = c.data.HeroDef{
    .name = "维迦",
    .title = "邪恶小法师",
    .role = "法师 · 爆发",
    .lore = "执着于暗影奥术的矮小大法师，将每一次命中化作无穷积累的邪恶法力。",
    .passive = .{ "现象级邪恶力量", "技能命中敌方英雄获得 1 层法强，参与击杀获得 5 层。" },
    .base = .{
        .hp = 580,
        .mp = 490,
        .hp_regen = 1.3,
        .mp_regen = 1.6,
        .ad = 52,
        .armor = 18,
        .mr = 32,
        .attack_speed = 0.625,
        .ms = 340,
        .range = 550,
    },
    .per = .{
        .hp = 108,
        .mp = 26,
        .hp_regen = 0.12,
        .mp_regen = 0.16,
        .ad = 2.7,
        .armor = 5.2,
        .mr = 1.3,
        .as_pct = 0.0224,
    },
    .projectile_speed = 1100,
    .visual_base = .soot,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .sorc_shoes, .rabadons, .void_staff, .zhonyas, .liandrys },
    .abilities = .{
        .{
            .name = "邪恶冲击",
            .desc = "发射邪恶能量，造成 80/120/160/200/240 (+50–70% AP) 魔法伤害；击杀单位额外获得层数。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 6.0,
            .cd_per = 0.5,
            .mana = 30,
            .dmg = 80,
            .dmg_per = 40,
            .ap = 0.50,
            .dtype = .magic,
            .range = 1050,
            .radius = q_proj_width,
            .speed = q_proj_speed,
            .pierce = true,
            .windup = 0.25,
            .recover = 0.15,
        },
        .{
            .name = "黑暗物质",
            .desc = "1.221 秒后召唤黑暗物质坠落，造成 85/140/195/250/305 (+70–110% AP) 魔法伤害，冷却随层数减少。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 8.0,
            .mana = 60,
            .dmg = 85,
            .dmg_per = 55,
            .ap = 0.70,
            .dtype = .magic,
            .range = 950,
            .radius = w_radius,
            .delay = w_delay_sec,
            .windup = 0.25,
            .recover = 0.15,
        },
        .{
            .name = "事件视界",
            .desc = "0.5 秒后形成持续 3 秒的 411 范围禁锢结界，触碰边缘的敌人被阻挡并眩晕 1.5–2.5 秒。",
            .kind = .special,
            .style = .wall_field,
            .cd = 20.0,
            .cd_per = 1.5,
            .mana = 70,
            .range = 725,
            .radius = e_radius,
            .cc = .stun,
            .cc_dur = 1.5,
            .windup = 0.25,
            .recover = 0.15,
        },
        .{
            .name = "原始爆发",
            .desc = "向敌方英雄发射原始能量，造成 175/250/325 (+65–75% AP) 魔法伤害，对低生命敌人最高翻倍。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 120.0,
            .cd_per = 30.0,
            .mana = 100,
            .dmg = 175,
            .dmg_per = 75,
            .ap = 0.65,
            .dtype = .magic,
            .range = 650,
            .speed = r_proj_speed,
            .windup = 0.25,
            .recover = 0.15,
        },
    },
};

fn getStacks(h: *const c.comp.Hero) u16 {
    const d = c.dynConst(h);
    return @as(u16, @intCast(d.u[0])) + @as(u16, @intCast(d.u[1])) * 100;
}

fn addStacks(h: *c.comp.Hero, amount: u16) void {
    const total = @min(10099, getStacks(h) + amount);
    const d = c.dyn(h);
    d.u[0] = @intCast(total % 100);
    d.u[1] = @intCast(total / 100);
}

fn qApRatio(rank: u8) f32 {
    return 0.50 + 0.05 * @as(f32, @floatFromInt(@max(1, rank) - 1));
}

fn wApRatio(rank: u8) f32 {
    return 0.70 + 0.10 * @as(f32, @floatFromInt(@max(1, rank) - 1));
}

fn eStunDur(rank: u8) f32 {
    return 1.5 + 0.25 * @as(f32, @floatFromInt(@max(1, rank) - 1));
}

fn rApRatio(rank: u8) f32 {
    return 0.65 + 0.05 * @as(f32, @floatFromInt(@max(1, rank) - 1));
}

fn wCooldown(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    const steps = getStacks(h) / 50;
    const base_cd = 8.0 * std.math.pow(f32, 0.90, @floatFromInt(steps));
    return base_cd * 100.0 / (100.0 + st.haste);
}

fn clampCursor(origin: Vec2, cursor: Vec2, max_range: f32) Vec2 {
    const d = cursor.sub(origin);
    const len = d.len();
    if (len <= max_range or len < 1e-5) return cursor;
    return origin.add(d.mul(max_range / len));
}

fn findUltTarget(g: *Game, src: Entity, cursor: Vec2, max_range: f32) Entity {
    const origin = c.posOf(g, src);
    const team = c.teamOf(g, src);
    var best: Entity = .none;
    var best_cursor_d: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind != .hero or !g.aimable(r.e, team)) continue;
        if (c.kits.realmIsolated(g, src, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(origin) - u.radius > max_range) continue;
        const cd = tp.dist(cursor);
        if (cd < best_cursor_d) {
            best_cursor_d = cd;
            best = r.e;
        }
    }
    return best;
}

fn hitByActiveWZone(g: *const Game, owner: Entity, dst: Entity) bool {
    const dp = c.posOf(g, dst);
    const dr: f32 = if (g.w.get(dst, .unit)) |u| u.radius else 0;
    for (g.fields.list) |f| {
        if (f.kind != .ground_zone or !f.owner.eql(owner) or f.dmg <= 0) continue;
        if (f.tick_acc < c.dt * 1.5 and dp.dist(f.p) <= f.radius + dr + 5.0) return true;
    }
    return false;
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    const r = @as(f32, @floatFromInt(@max(1, h.rank[@min(slot, 3)]) - 1));
    return switch (slot) {
        0 => 30.0 + 5.0 * r,
        1 => 60.0 + 5.0 * r,
        2 => 70.0 + 5.0 * r,
        3 => 100.0,
        else => 0,
    };
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    s.ap += @floatFromInt(getStacks(h));
}

pub fn canCast(g: *Game, e: Entity, h: *const c.comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = h;
    if (slot != 3) return true;
    const at = cursor orelse c.posOf(g, e);
    return !findUltTarget(g, e, at, def.abilities[3].range).isNone();
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    if (!flags.ability or flags.proc or dealt <= 0) {
        c.dyn(h).u[2] = 0;
        return;
    }
    if (tu.kind == .hero) {
        addStacks(h, 1);
    }
    c.dyn(h).u[2] = if (hitByActiveWZone(g, src, dst)) 0 else 1;
}

pub fn onKill(g: *Game, killer: Entity, kh: *c.comp.Hero, victim: Entity, victim_kind: c.data.UnitKind) void {
    _ = g;
    _ = killer;
    _ = victim;
    if (victim_kind == .hero) return; // Hero takedowns grant +5 via onHeroTakedown.
    if (c.dynConst(kh).u[2] == 1) {
        const bonus: u16 = switch (victim_kind) {
            .siege, .blue_buff, .red_buff, .dragon, .baron => 2,
            else => 1,
        };
        addStacks(kh, bonus);
        c.dyn(kh).u[2] = 0;
    }
}

pub fn onHeroTakedown(g: *Game, killer: Entity, victim: Entity) void {
    _ = victim;
    if (g.w.get(killer, .hero)) |kh| addStacks(kh, 5);
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const pos = c.posOf(ctx.g, ctx.e);
    const team = c.teamOf(ctx.g, ctx.e);
    const r = @as(f32, @floatFromInt(@max(1, ctx.spell.rank) - 1));

    switch (ctx.slot) {
        0 => {
            // Q - Baleful Strike: piercing linear dark bolt.
            const dmg = 80.0 + 40.0 * r + qApRatio(ctx.spell.rank) * ctx.stats.ap;
            _ = c.fireBolt(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, dmg, q_proj_speed, ctx.spell.def.range, q_proj_width, true);
        },
        1 => {
            // W - Dark Matter: delayed meteor strike with stack-reduced cooldown.
            const target_p = clampCursor(pos, ctx.cursor, ctx.spell.def.range);
            const dmg = 85.0 + 55.0 * r + wApRatio(ctx.spell.rank) * ctx.stats.ap;
            const dur = w_delay_sec + c.dt * 3.0;
            if (ctx.g.fields.spawnGroundZone(ctx.e, team, target_p, w_radius, dur, 0, dmg, .magic)) |idx| {
                ctx.g.fields.list[idx].slot = 1;
                ctx.g.fields.list[idx].no_vfx = true;
                ctx.g.fields.list[idx].tag = 0;
            }
            ctx.g.fx(target_p, .{
                .kind = .telegraph_ring,
                .dur = w_delay_sec,
                .radius = w_radius,
                .team = team,
                .color = style.vfx_pal.violet,
            });
            ctx.g.emit(.{ .area = .{ .p = target_p, .dir = 0, .radius = w_radius, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });
            const cd_val = wCooldown(ctx.h, ctx.stats);
            ctx.h.cd[1] = cd_val;
            ctx.h.cd_max[1] = @max(0.1, cd_val);
        },
        2 => {
            // E - Event Horizon: circular stun cage after 0.5s arm delay.
            const center = clampCursor(pos, ctx.cursor, ctx.spell.def.range);
            const total_dur = e_arm_sec + e_active_sec;
            if (ctx.g.fields.spawnGroundZone(ctx.e, team, center, e_radius, total_dur, 0, 0, .magic)) |idx| {
                ctx.g.fields.list[idx].slot = 2;
                ctx.g.fields.list[idx].no_vfx = true;
                ctx.g.fields.list[idx].cc_dur = eStunDur(ctx.spell.rank);
                ctx.g.fields.list[idx].tag = 0;
            }
            ctx.g.fx(center, .{
                .kind = .telegraph_ring,
                .dur = e_arm_sec,
                .radius = e_radius,
                .inner = e_radius - e_wall_half * 2.0,
                .team = team,
                .color = style.vfx_pal.violet,
            });
            ctx.g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = e_radius, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });
        },
        3 => {
            // R - Primordial Burst: homing execute scaling up to 2x damage at <=33% HP.
            const tgt = findUltTarget(ctx.g, ctx.e, ctx.cursor, ctx.spell.def.range);
            if (tgt.isNone()) return;
            const base_dmg = 175.0 + 75.0 * r + rApRatio(ctx.spell.rank) * ctx.stats.ap;
            const mult: f32 = if (ctx.g.w.get(tgt, .health)) |thp| blk: {
                const missing_frac = std.math.clamp((thp.max - thp.hp) / @max(1.0, thp.max), 0.0, 1.0);
                break :blk 1.0 + @min(1.0, missing_frac / (2.0 / 3.0));
            } else 1.0;
            _ = c.projectile.spawnHoming(ctx.g, .{
                .src = ctx.e,
                .team = team,
                .start = pos,
                .target = tgt,
                .speed = r_proj_speed,
                .dmg = base_dmg * mult,
                .dtype = .magic,
                .flags = .{ .ability = true },
                .ability = ctx.spell.def,
                .color = ctx.spell.def.color,
                .size = 45,
            });
        },
        else => {},
    }
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d_dyn = c.dyn(h);
    if (h.cast.slot == 0 and h.cast.t > 0) {
        if (d_dyn.u[3] == 0) {
            d_dyn.u[3] = 1;
            const q_def = &def.abilities[0];
            const pos = c.posOf(g, e);
            const dir = c.dirTo(pos, h.cast.at);
            g.fx(pos, .{
                .kind = .telegraph_rect,
                .dur = h.cast.t + c.dt,
                .radius = q_def.range,
                .width = q_def.radius,
                .dir = dir.angle(),
                .to = pos.add(dir.mul(q_def.range)),
                .team = c.teamOf(g, e),
                .color = style.vfx_pal.violet,
            });
        }
    } else {
        d_dyn.u[3] = 0;
    }

    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or !f.owner.eql(e)) continue;
        if (f.slot == 1 and f.dmg > 0 and f.tag == 0) {
            if (f.dur - f.left >= w_delay_sec) {
                f.tag = 2;
                f.tick_acc = 0;
                f.left = c.dt * 2.0;
                const w_def = &def.abilities[1];
                _ = c.circleHit(g, e, f.p, f.radius, w_def, f.dmg, .none, 0, 0, .{});
                g.emit(.{ .area = .{ .p = f.p, .dir = 0, .radius = f.radius, .a = w_def, .src = e, .variant = 2 } });
            }
            continue;
        }
        if (f.dmg != 0 or f.cc_dur <= 0) continue;
        if (f.dur - f.left < e_arm_sec) continue;
        if (f.tag == 0) {
            f.tag = 1;
            f.no_vfx = false;
            g.emit(.{ .area = .{ .p = f.p, .dir = 0, .radius = f.radius, .a = &def.abilities[2], .src = e, .variant = 2 } });
        }

        var q = g.w.query(&.{ .unit, .pos, .health, .buffs });
        while (q.next()) |r| {
            const u = r.get(.unit);
            if (u.kind.structure() or !g.targetable(r.e, f.team)) continue;
            if (c.kits.realmIsolated(g, e, r.e)) continue;

            const dist = r.get(.pos).p.dist(f.p);
            if (dist < f.radius - u.radius - e_wall_half or dist > f.radius + u.radius + e_wall_half) continue;

            if (r.get(.buffs).has(.stun)) continue;
            var hero_bit: u16 = 0;
            if (u.kind == .hero) {
                if (g.w.get(r.e, .hero)) |eh| {
                    hero_bit = @as(u16, 1) << @intCast(@min(eh.slot, 15));
                    if ((f.intercepted & hero_bit) != 0) continue;
                }
            }
            if (c.effect.applyCc(g, e, r.e, .stun, f.cc_dur, 0)) {
                if (g.w.get(r.e, .mover)) |m| {
                    c.movement.stop(m);
                    m.dash_t = 0;
                }
                if (hero_bit != 0) {
                    f.intercepted |= hero_bit;
                    addStacks(h, 1);
                }
            }
        }
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *c.comp.Hero, st: *c.data.Stats, p: Vec2, slot: u8, a: *const c.data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    _ = h;
    _ = st;
    _ = p;
    switch (slot) {
        0 => if (dist <= a.range * 0.90) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.15)) } });
            return true;
        },
        1 => if (dist <= a.range * 0.88) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp.add(vel.mul(0.55)) } });
            return true;
        },
        2 => if (dist <= a.range + 150) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            return true;
        },
        3 => if (dist <= a.range and ehp.hp < ehp.max * 0.65) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
            return true;
        },
        else => {},
    }
    return false;
}

test "veigar passive stacks Q baleful strike and W dark matter" {
    const g = try c.testDuel(.veigar);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();

    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;
    const foe_hp = g.w.get(foe, .health).?;
    const before_hp = foe_hp.hp;

    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.12);
    var saw_q_tele = false;
    var fq_q = g.w.query(&.{.fx});
    while (fq_q.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect) {
        saw_q_tele = true;
    };
    try std.testing.expect(saw_q_tele);
    c.runSim(g, 0.6);
    try std.testing.expect(foe_hp.hp < before_hp);
    try std.testing.expect(getStacks(h) >= 1);

    // W hits after 1.221s delay and grants +1 stack.
    const stacks_before_w = getStacks(h);
    const hp_before_w = foe_hp.hp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.8);
    var saw_w_tele = false;
    var fq_w = g.w.query(&.{.fx});
    while (fq_w.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == w_radius) {
        saw_w_tele = true;
    };
    try std.testing.expect(saw_w_tele);
    try std.testing.expect(getStacks(h) == stacks_before_w);
    c.runSim(g, 0.9);
    try std.testing.expect(foe_hp.hp < hp_before_w);
    try std.testing.expect(getStacks(h) > stacks_before_w);

    // High stacks reduce W cooldown below base 8s.
    addStacks(h, 250);
    g.tick();
    const st = g.w.get(p, .stats).?.*;
    try std.testing.expect(st.ap >= 250);
    try std.testing.expect(wCooldown(h, st) < 5.5);
}

test "veigar E event horizon stuns and R primordial burst executes" {
    const g = try c.testDuel(.veigar);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    // Place foe right on the Event Horizon perimeter (radius 411 from center 6700, 7000).
    g.teleport(foe, .{ .x = 7111, .y = 7000 });
    g.tick();

    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;

    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.4);
    var saw_e_tele = false;
    var fq_e = g.w.query(&.{.fx});
    while (fq_e.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == e_radius) {
        saw_e_tele = true;
    };
    try std.testing.expect(saw_e_tele);
    c.runSim(g, 0.55);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));

    // Move foe inside R range (650), drop foe HP low, and verify R deals damage.
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.tick();
    const foe_hp = g.w.get(foe, .health).?;
    foe_hp.hp = foe_hp.max * 0.25;
    const hp_before_r = foe_hp.hp;

    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6750, .y = 7000 } } });
    c.runSim(g, 0.9);
    try std.testing.expect(foe_hp.hp < hp_before_r);
}
