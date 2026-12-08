//! Alistar (The Minotaur): Tank / Vanguard with Triumphant Roar heal, Pulverize knockup, Headbutt dash/knockback, Trample aura+stun, and Unbreakable Will cleanse/DR.
const c = @import("common.zig");
const std = c.std;
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const passive_stack_max: u8 = 7;
const passive_minion_range: f32 = 1000;
const passive_heal_range: f32 = 950;
const passive_self_heal_pct: f32 = 0.05;
const passive_ally_heal_pct: f32 = 0.07;

const q_radius: f32 = 375;
const q_stun_dur: f32 = 1.0;

const w_range: f32 = 650;
const w_hit_radius: f32 = 400;
const w_dash_speed: f32 = 1500;
const w_knockback: f32 = 700;
const w_stun_dur: f32 = 0.75;

const e_radius: f32 = 350;
const e_intervals: u8 = 10; // 5.0s / 0.5s
const e_interval_sec: f32 = 0.5;
const e_empower_stacks: u8 = 5;
const e_empower_dur: f32 = 6.0;
const e_stun_dur: f32 = 1.0;

const r_dur: f32 = 7.0;

// dyn.u layout:
// u[0]: passive Triumph stacks (0..6)
// u[1]: E Trample stacks (0..5)
// u[2]: E remaining 0.5s intervals (0..10); >0 means Trample aura & ghost active
// u[3]: E tick countdown to next 0.5s pulse
// u[4]: W state: low nibble = rank (1..5), 0x10 = dashing, 0x20 = Q queued for W+Q combo
// u[5..6]: R remaining ticks (u16 big-endian)
// u[7]: E rank (1..5)
// f[0]: R remaining seconds
// f[1]: E 5-stack empower already triggered this cast (0 or 1)

pub const def: data.HeroDef = .{
    .name = "阿利斯塔",
    .title = "牛头酋长",
    .role = "坦克 / 辅助",
    .lore = "来自古老部族的强大战士，以坚不可摧的身躯冲阵护友。",
    .passive = .{ "胜利怒吼", "用技能眩晕或位移敌人、或附近小兵与野怪死亡时叠层；7 层时治疗自身 5% 最大生命值并治疗附近友军 7% 自身最大生命值。" },
    .base = .{
        .hp = 685,
        .mp = 350,
        .hp_regen = 1.7,
        .mp_regen = 1.7,
        .ad = 62,
        .armor = 47,
        .mr = 32,
        .attack_speed = 0.625,
        .ms = 330,
        .range = 125,
    },
    .per = .{
        .hp = 120,
        .mp = 40,
        .hp_regen = 0.17,
        .mp_regen = 0.16,
        .ad = 3.75,
        .armor = 4.7,
        .mr = 2.05,
        .as_pct = 0.02125,
    },
    .projectile_speed = 0,
    .visual_base = .warden,
    .resource = .mana,
    .abilities = .{
        .{
            .name = "大地粉碎",
            .desc = "锤击地面，对 375 范围内敌人造成魔法伤害并击飞与眩晕 1 秒。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 14,
            .cd_per = 1,
            .mana = 50,
            .dmg = 60,
            .dmg_per = 40,
            .ap = 0.80,
            .dtype = .magic,
            .radius = q_radius,
            .windup = 0.25,
            .recover = 0.15,
            .cc = .knockup,
            .cc_dur = q_stun_dur,
        },
        .{
            .name = "野蛮冲撞",
            .desc = "向目标方向冲刺，到达时若目标在 400 范围内则造成魔法伤害、击退 700 并眩晕 0.75 秒。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 14,
            .cd_per = 1,
            .mana = 50,
            .dmg = 55,
            .dmg_per = 55,
            .ap = 1.00,
            .dtype = .magic,
            .range = w_range,
            .radius = w_hit_radius,
            .speed = w_dash_speed,
            .windup = 0,
            .recover = 0.10,
            .cc = .stun,
            .cc_dur = w_stun_dur,
        },
        .{
            .name = "践踏",
            .desc = "每 0.5 秒对 350 范围内敌人造成魔法伤害并获幽灵状态（5 秒）；命中英雄叠层，5 层时下次对英雄普攻附额外魔伤并眩晕 1 秒。",
            .kind = .special,
            .style = .whirl,
            .cd = 12,
            .cd_per = 0.5,
            .mana = 50,
            .dmg = 8,
            .dmg_per = 3,
            .ap = 0.07,
            .dtype = .magic,
            .radius = e_radius,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "坚定意志",
            .desc = "清除所有控制效果并在 7 秒内获得 55/65/75% 伤害减免。",
            .kind = .special,
            .style = .ult_control,
            .cd = 120,
            .cd_per = 20,
            .mana = 100,
            .windup = 0,
            .recover = 0,
        },
    },
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_shield, .merc_treads, .sunfire_aegis, .heartsteel, .thornmail, .jaksho, .spirit_visage },
};

fn secToTicks(sec: f32) u16 {
    return @intFromFloat(@ceil(sec / c.dt));
}

fn ticksPerInterval() u8 {
    return @intFromFloat(@max(1.0, @round(e_interval_sec / c.dt)));
}

fn readU16(h: *const comp.Hero, idx: usize) u16 {
    const hi: u16 = @intCast(h.kit.dyn.u[idx] & 0xff);
    const lo: u16 = @intCast(h.kit.dyn.u[idx + 1] & 0xff);
    return (hi << 8) | lo;
}

fn writeU16(h: *comp.Hero, idx: usize, v: u16) void {
    h.kit.dyn.u[idx] = @intCast((v >> 8) & 0xff);
    h.kit.dyn.u[idx + 1] = @intCast(v & 0xff);
}

fn addPassiveStack(g: *Game, e: Entity, h: *comp.Hero, n: u8) void {
    if (n == 0 or g.aliveUnit(e) == null) return;
    const total = h.kit.dyn.u[0] +| n;
    if (total < passive_stack_max) {
        h.kit.dyn.u[0] = total;
        return;
    }
    h.kit.dyn.u[0] = total - passive_stack_max;
    const my_hp = g.w.get(e, .health) orelse return;
    const my_team = c.teamOf(g, e);
    const my_pos = c.posOf(g, e);
    _ = c.effect.healUnit(g, e, e, my_hp.max * passive_self_heal_pct);

    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != my_team or u.kind != .hero or r.e.eql(e)) continue;
        if (c.kits.realmIsolated(g, e, r.e)) continue;
        if (r.get(.pos).p.dist(my_pos) <= passive_heal_range) {
            _ = c.effect.healUnit(g, e, r.e, my_hp.max * passive_ally_heal_pct);
        }
    }
    g.fx(my_pos, .{ .kind = .ring, .dur = 0.5, .radius = passive_heal_range, .color = def.abilities[0].color });
}

fn clearTrampleTether(g: *Game, e: Entity) void {
    for (&g.fields.list) |*f| {
        if (f.kind == .tether and f.owner.eql(e) and f.slot == 2) f.* = .{};
    }
}

fn upsertTrampleTether(g: *Game, e: Entity, team: u8, pos: Vec2, target: Entity, dur: f32) void {
    for (&g.fields.list) |*f| {
        if (f.kind == .tether and f.owner.eql(e) and f.slot == 2) {
            f.target = target;
            f.p = pos;
            f.left = dur;
            f.dur = dur;
            return;
        }
    }
    if (g.fields.spawnTether(e, target, team, pos, e_radius * 1.6, dur, 0, .magic)) |ti| {
        g.fields.list[ti].slot = 2;
        g.fields.list[ti].anchor_ent = e;
        g.fields.list[ti].resolve_pull = false;
    }
}

fn fireQ(g: *Game, e: Entity, h: *comp.Hero, dmg: f32) void {
    const pos = c.posOf(g, e);
    const face = if (g.w.get(e, .pos)) |p| p.face else 0;
    const team = c.teamOf(g, e);
    const targets = c.effect.queryCircle(g, e, team, pos, q_radius, .{});
    var cc_any = false;
    for (targets.slice()) |dst| {
        if (dmg > 0) {
            g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = def.abilities[0].style });
        }
        if (c.effect.applyCc(g, e, dst, .knockup, q_stun_dur, 0)) {
            _ = c.effect.applyCc(g, e, dst, .stun, q_stun_dur, 0);
            cc_any = true;
        }
    }
    if (cc_any) addPassiveStack(g, e, h, 1);
    g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = q_radius, .a = &def.abilities[0], .src = e } });
}

fn tramplePulse(g: *Game, e: Entity, h: *comp.Hero) void {
    const pos = c.posOf(g, e);
    const face = if (g.w.get(e, .pos)) |p| p.face else 0;
    const team = c.teamOf(g, e);
    const st = c.combat.heroStats(h, g.w.get(e, .buffs).?);
    const rank = @max(@as(u8, 1), @min(@as(u8, 5), h.kit.dyn.u[7]));
    const tick_dmg = def.abilities[2].damage(rank, st);
    _ = c.circleHit(g, e, pos, e_radius, &def.abilities[2], tick_dmg, .none, 0, 0, .{});
    g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = e_radius, .a = &def.abilities[2], .src = e, .variant = 0 } });

    if (h.kit.dyn.f[1] == 0) {
        const heroes = c.effect.queryCircle(g, e, team, pos, e_radius, .{ .heroes_only = true });
        if (heroes.len > 0) {
            const stacks = h.kit.dyn.u[1] + 1;
            const tgt = heroes.slice()[0];
            if (stacks >= e_empower_stacks) {
                h.kit.dyn.u[1] = e_empower_stacks;
                h.kit.dyn.f[1] = 1;
                if (g.w.get(e, .buffs)) |b| {
                    b.add(.{ .kind = .empower, .value = 1, .time = e_empower_dur, .src = e });
                }
                upsertTrampleTether(g, e, team, pos, tgt, e_empower_dur);
            } else {
                h.kit.dyn.u[1] = stacks;
                upsertTrampleTether(g, e, team, pos, tgt, 1.25);
            }
        }
    }
}

fn cleanseAllCc(g: *Game, e: Entity) void {
    if (g.w.get(e, .buffs)) |b| {
        const cc_kinds = [_]comp.BuffKind{
            .slow, .root, .grounded, .silence, .disarm, .blind,
            .stun, .knockup, .fear, .charm, .taunt, .suppress, .polymorph,
        };
        for (cc_kinds) |k| b.remove(k);
    }
    if (g.w.get(e, .mover)) |m| {
        if (m.dash_t > 0 and m.dash_slot == 254) c.movement.stop(m);
    }
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    const sp = c.spellbook.resolveSlot(h, slot);
    if (sp.is_override) return c.spellbook.effectiveManaCost(sp);
    if (slot == 3) return 100;
    const rank = @max(@as(u8, 1), h.rank[slot]);
    return 50.0 + 5.0 * @as(f32, @floatFromInt(rank - 1));
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = h;
    _ = cursor;
    const b = g.w.get(e, .buffs) orelse return true;
    if (slot == 1 and c.effect.blocksDash(b)) return false;
    if (slot == 3) return !b.has(.stasis);
    return true;
}

pub fn canCastDuringDash(h: *const comp.Hero, slot: u8) bool {
    return slot == 0 and (h.kit.dyn.u[4] & 0x10) != 0;
}

pub fn ghost(h: *const comp.Hero) bool {
    return h.kit.dyn.u[2] > 0;
}

pub fn empoweredAttack(g: *const Game, e: Entity, h: *const comp.Hero) bool {
    _ = h;
    return if (g.w.get(e, .buffs)) |b| b.has(.empower) else false;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    const b = g.w.get(e, .buffs) orelse return .{};
    if (!b.has(.empower)) return .{};
    const tu = g.w.get(target, .unit) orelse return .{};
    if (tu.kind != .hero) return .{};
    return .{
        .magic_bonus = c.effect.levelLerp(h.level, 20, 305),
        .hit_style = def.abilities[2].style,
    };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const b = g.w.get(e, .buffs) orelse return;
    if (!b.has(.empower)) return;
    const tu = g.w.get(target, .unit) orelse return;
    if (tu.kind != .hero) return;
    b.remove(.empower);
    h.kit.dyn.u[1] = 0;
    clearTrampleTether(g, e);
    const face = if (g.w.get(e, .pos)) |p| p.face else 0;
    g.emit(.{ .area = .{ .p = c.posOf(g, target), .dir = face, .radius = 180, .a = &def.abilities[2], .src = e, .variant = 1 } });
    if (c.effect.applyCc(g, e, target, .stun, e_stun_dur, 0)) {
        addPassiveStack(g, e, h, 1);
    }
}

pub fn damageMult(g: *const Game, dst: Entity, h: *const comp.Hero, dtype: data.DamageType) f32 {
    _ = g;
    _ = dst;
    if (readU16(h, 5) == 0 or dtype == .true_damage) return 1.0;
    const rank = @max(@as(u8, 1), @min(@as(u8, 3), h.rank[3]));
    const dr = 0.55 + 0.10 * @as(f32, @floatFromInt(rank - 1));
    return 1.0 - dr;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    switch (ctx.slot) {
        0 => {
            if ((h.kit.dyn.u[4] & 0x10) != 0) {
                if (g.w.get(e, .mover)) |m| if (m.dash_t > 0) {
                    h.kit.dyn.u[4] |= 0x20;
                    return;
                };
            }
            fireQ(g, e, h, ctx.dmg);
        },
        1 => {
            const my_pos = c.posOf(g, e);
            const near_cursor = c.effect.nearestTarget(g, e, c.teamOf(g, e), ctx.cursor, 200, .{});
            var dest = ctx.cursor;
            if (!near_cursor.isNone()) {
                const tp = c.posOf(g, near_cursor);
                if (tp.dist(my_pos) <= w_range + 50) dest = tp;
            }
            const dir = c.dirTo(my_pos, dest);
            if (g.w.get(e, .pos)) |p| p.face = dir.angle();
            if (c.effect.dashUnit(g, e, .{
                .cursor = dest,
                .range = w_range,
                .speed = w_dash_speed,
                .slot = 1,
                .wall_mode = .cross_if_landable,
            })) {
                h.kit.dyn.u[4] = (ctx.spell.rank & 0x0f) | 0x10;
            }
        },
        2 => {
            h.kit.dyn.u[1] = 0;
            h.kit.dyn.f[1] = 0;
            h.kit.dyn.u[2] = e_intervals;
            h.kit.dyn.u[3] = ticksPerInterval();
            h.kit.dyn.u[7] = ctx.spell.rank;
            g.fields.clearSlot(g, e, 2);
            const my_pos = c.posOf(g, e);
            if (g.fields.spawnGroundZone(e, c.teamOf(g, e), my_pos, e_radius, @as(f32, e_intervals) * e_interval_sec, 0, 0, .magic)) |zi| {
                g.fields.list[zi].follow_owner = true;
                g.fields.list[zi].slot = 2;
            }
            tramplePulse(g, e, h);
        },
        3 => {
            cleanseAllCc(g, e);
            writeU16(h, 5, secToTicks(r_dur));
            h.kit.dyn.f[0] = r_dur;
            const pos = c.posOf(g, e);
            const face = if (g.w.get(e, .pos)) |p| p.face else 0;
            g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = 320, .a = &def.abilities[3], .src = e } });
        },
        else => {},
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    // R damage reduction countdown
    const r_ticks = readU16(h, 5);
    if (r_ticks > 0) {
        writeU16(h, 5, r_ticks - 1);
        h.kit.dyn.f[0] = if (r_ticks > 1) @max(0.0, h.kit.dyn.f[0] - c.dt) else 0;
    } else {
        h.kit.dyn.f[0] = 0;
    }

    if (g.aliveUnit(e) == null) {
        h.kit.dyn.u[1] = 0;
        h.kit.dyn.u[2] = 0;
        h.kit.dyn.u[4] = 0;
        h.kit.dyn.f[0] = 0;
        h.kit.dyn.f[1] = 0;
        g.fields.clearSlot(g, e, 2);
        return;
    }

    const my_pos = c.posOf(g, e);

    // Passive: gain stack when nearby minion or jungle monster dies this tick
    var dq = g.w.query(&.{ .unit, .pos, .health });
    while (dq.next()) |r| {
        const u = r.get(.unit);
        if (u.alive or u.kind == .hero or u.kind.structure() or u.kind == .summon) continue;
        if (r.get(.health).last_hit < g.time - c.dt * 0.5) continue;
        if (r.get(.pos).p.dist(my_pos) <= passive_minion_range) {
            addPassiveStack(g, e, h, 1);
        }
    }

    // W arrival resolution
    if ((h.kit.dyn.u[4] & 0x10) != 0) {
        const dashing = if (g.w.get(e, .mover)) |m| m.dash_t > 0 else false;
        if (!dashing) {
            const rank = @max(@as(u8, 1), @min(@as(u8, 5), h.kit.dyn.u[4] & 0x0f));
            const wq_combo = (h.kit.dyn.u[4] & 0x20) != 0;
            h.kit.dyn.u[4] = 0;

            const team = c.teamOf(g, e);
            const face = if (g.w.get(e, .pos)) |p| p.face else 0;
            var tgt = c.effect.nearestTarget(g, e, team, my_pos, w_hit_radius, .{ .heroes_only = true });
            if (tgt.isNone()) tgt = c.nearestEnemy(g, e, my_pos, w_hit_radius);
            const impact_p = if (!tgt.isNone()) c.posOf(g, tgt) else my_pos;
            if (!tgt.isNone()) {
                const st = c.combat.heroStats(h, g.w.get(e, .buffs).?);
                const w_dmg = def.abilities[1].damage(rank, st);
                g.hit(.{ .src = e, .dst = tgt, .amount = w_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = def.abilities[1].style });
                if (!wq_combo) {
                    const origin = my_pos.sub(Vec2.fromAngle(face).mul(80));
                    c.effect.displaceUnit(g, tgt, origin, w_knockback);
                }
                if (c.effect.applyCc(g, e, tgt, .stun, w_stun_dur, 0)) {
                    addPassiveStack(g, e, h, 1);
                }
            }
            g.emit(.{ .area = .{ .p = impact_p, .dir = face, .radius = w_hit_radius, .a = &def.abilities[1], .src = e, .variant = if (!tgt.isNone()) 1 else 0 } });
            if (wq_combo) {
                const st = c.combat.heroStats(h, g.w.get(e, .buffs).?);
                const q_rank = @max(@as(u8, 1), h.rank[0]);
                fireQ(g, e, h, def.abilities[0].damage(q_rank, st));
            }
        }
    }

    // E Trample periodic pulse
    if (h.kit.dyn.u[2] > 0) {
        if (h.kit.dyn.u[3] > 0) h.kit.dyn.u[3] -= 1;
        if (h.kit.dyn.u[3] == 0) {
            h.kit.dyn.u[2] -= 1;
            if (h.kit.dyn.u[2] > 0) {
                h.kit.dyn.u[3] = ticksPerInterval();
                tramplePulse(g, e, h);
            } else {
                h.kit.dyn.u[1] = 0;
                h.kit.dyn.f[1] = 0;
                if (!empoweredAttack(g, e, h)) clearTrampleTether(g, e);
            }
        }
    } else if (!empoweredAttack(g, e, h)) {
        clearTrampleTether(g, e);
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    _ = a;
    _ = vel;
    _ = ehp;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        3 => if (dist <= 550 and my_hp.hp < my_hp.max * 0.45) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
            return true;
        },
        2 => if (dist <= e_radius) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = p } });
            return true;
        },
        1 => if (dist > st.range + 60 and dist <= w_range) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp } });
            return true;
        },
        0 => if (dist <= q_radius * 0.9 or ((h.kit.dyn.u[4] & 0x10) != 0 and dist <= q_radius * 1.4)) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = p } });
            return true;
        },
        else => {},
    }
    return false;
}

// ===================================================================== tests

test "alistar Q pulverize damages, knocks up, stuns, and grants passive stack" {
    const g = try c.testDuel(.alistar);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const ph = g.w.get(p, .hero).?;
    ph.mp = g.w.get(p, .stats).?.mp;
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6600, .y = 7000 });
    g.tick();

    const foe_hp_before = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, p) } });
    c.runSim(g, 0.45); // past 0.25s windup + 0.15s recover

    const foe_hp_after = g.w.get(foe, .health).?.hp;
    const fb = g.w.get(foe, .buffs).?;
    try std.testing.expect(foe_hp_after < foe_hp_before);
    try std.testing.expect(fb.has(.knockup) or fb.has(.stun));
    try std.testing.expectEqual(@as(u8, 1), ph.kit.dyn.u[0]);
}

test "alistar passive heals self and nearby ally at 7 stacks" {
    const g = try c.testDuel(.alistar);
    defer g.destroy();
    const p = g.player;
    const ally = g.heroes[0][1];
    const ph = g.w.get(p, .hero).?;
    ph.kit.dyn.u[0] = 6;
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(ally, .{ .x = 6700, .y = 7000 });
    g.tick();

    const my_hp = g.w.get(p, .health).?;
    const ally_hp = g.w.get(ally, .health).?;
    my_hp.hp = my_hp.max * 0.5;
    ally_hp.hp = ally_hp.max * 0.5;
    const my_before = my_hp.hp;
    const ally_before = ally_hp.hp;

    // Spawn a static enemy creep dummy within 1000 and kill it
    const creep_p = Vec2{ .x = 6550, .y = 7000 };
    const creep = g.w.spawnWith(.{
        .pos = comp.Position{ .p = creep_p, .prev = creep_p },
        .unit = comp.Unit{ .kind = .melee, .team = 1, .radius = 35 },
        .health = comp.Health{ .hp = 50, .max = 50 },
        .stats = data.Stats{ .hp = 50 },
        .buffs = comp.Buffs{},
    });
    g.tick();
    g.hit(.{ .src = p, .dst = creep, .amount = 500, .dtype = .true_damage, .flags = .{ .ability = true } });
    c.runSim(g, 0.05);

    try std.testing.expectEqual(@as(u8, 0), ph.kit.dyn.u[0]);
    try std.testing.expect(my_hp.hp > my_before + my_hp.max * 0.04);
    try std.testing.expect(ally_hp.hp > ally_before + my_hp.max * 0.06);
}

test "alistar W dashes, knocks back, and stuns; W+Q cancels knockback" {
    const g = try c.testDuel(.alistar);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const ph = g.w.get(p, .hero).?;
    ph.mp = g.w.get(p, .stats).?.mp;
    g.teleport(p, .{ .x = 6000, .y = 7000 });
    g.teleport(foe, .{ .x = 6450, .y = 7000 });
    g.tick();

    const foe_hp_before = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.5);

    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_before);
    try std.testing.expect(c.posOf(g, foe).x > 6650);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));

    // Reset and verify W+Q mid-dash combo cancels knockback
    ph.cd = @splat(0);
    ph.mp = g.w.get(p, .stats).?.mp;
    g.teleport(p, .{ .x = 6000, .y = 7000 });
    g.teleport(foe, .{ .x = 6500, .y = 7000 });
    g.tick();
    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.1);
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, p) } });
    c.runSim(g, 0.7);
    try std.testing.expect(c.posOf(g, foe).x < 6700);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.knockup) or g.w.get(foe, .buffs).?.has(.stun));
}

test "alistar E trample ghosts, stacks 5 hits, and empowers next hero basic attack" {
    const g = try c.testDuel(.alistar);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const ph = g.w.get(p, .hero).?;
    ph.mp = g.w.get(p, .stats).?.mp;
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6490, .y = 7000 });
    g.tick();

    g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, p) } });
    c.runSim(g, 0.05);
    try std.testing.expect(ghost(ph));
    var has_e_zone = false;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.owner.eql(p) and f.slot == 2) has_e_zone = true;
    }
    try std.testing.expect(has_e_zone);
    c.runSim(g, 2.15); // 5 pulses (0.0, 0.5, 1.0, 1.5, 2.0)

    try std.testing.expect(empoweredAttack(g, p, ph));
    var has_e_tether = false;
    for (g.fields.list) |f| {
        if (f.kind == .tether and f.owner.eql(p) and f.slot == 2) has_e_tether = true;
    }
    try std.testing.expect(has_e_tether);
    const foe_hp_before = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .attack = foe });
    c.runSim(g, 1.2);
    g.command(p, .{ .move = c.posOf(g, p) });

    try std.testing.expect(!empoweredAttack(g, p, ph));
    for (g.fields.list) |f| {
        try std.testing.expect(!(f.kind == .tether and f.owner.eql(p) and f.slot == 2));
    }
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_before - 120);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));
}

test "alistar R cleanses CC and reduces incoming damage by 75%" {
    const g = try c.testDuel(.alistar);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const ph = g.w.get(p, .hero).?;
    ph.mp = g.w.get(p, .stats).?.mp;
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6800, .y = 7000 });
    g.tick();

    _ = c.effect.applyCc(g, foe, p, .root, 3.0, 0);
    _ = c.effect.applyCc(g, foe, p, .slow, 3.0, 0.5);
    try std.testing.expect(g.w.get(p, .buffs).?.has(.root));

    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, p) } });
    c.runSim(g, 0.05);

    const pb = g.w.get(p, .buffs).?;
    try std.testing.expect(!pb.has(.root));
    try std.testing.expect(!pb.has(.slow));
    try std.testing.expect(ph.kit.dyn.f[0] > 6.5);
    try std.testing.expectApproxEqAbs(@as(f32, 0.25), damageMult(g, p, ph, .magic), 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 1.0), damageMult(g, p, ph, .true_damage), 0.001);
}
