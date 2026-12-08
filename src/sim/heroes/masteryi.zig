//! Master Yi (易大师) — melee physical skirmisher/assassin with Double Strike, Alpha Strike, Meditate, Wuju Style, and Highlander.
const c = @import("common.zig");

const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

const q_mana_by_rank = [5]f32{ 70, 80, 90, 100, 110 };
const q_bounce_radius: f32 = 400;
const q_max_targets: usize = 4;
const q_vanish_dur: f32 = 0.72;
const q_bounce_step_dur: f32 = 0.18;
const q_visual_bounces: u8 = 4;

const w_heal_base = [5]f32{ 120, 180, 240, 300, 360 };
const w_ap_ratio: f32 = 0.60;
const w_duration: f32 = 4.0;
const w_tick_interval: f32 = 0.25;
const w_dmg_mult: f32 = 0.50;

const e_frac_by_rank = [5]f32{ 0.10, 0.15, 0.20, 0.25, 0.30 };
const e_ad_per_100: f32 = 0.10;
const e_duration: f32 = 5.0;

const r_as_by_rank = [3]f32{ 0.40, 0.60, 0.80 };
const r_ms_by_rank = [3]f32{ 0.25, 0.35, 0.45 };
const r_base_dur: f32 = 7.0;
const r_extend_dur: f32 = 7.0;

const p_double_ratio: f32 = 0.50;
const p_stack_decay: f32 = 4.0;

// DynState layout:
// f[0] = Q untargetable vanish timer
// f[1] = W meditate remaining duration
// f[2] = W heal tick accumulator
// f[3] = E wuju style active duration
// f[4] = R highlander active duration
// f[5] = P double strike stack decay timer
// f[6] = Q next bounce slash countdown
// f[7] = Q snapshotted damage
// u[0] = P attack counter (0..3; 3 = next attack is Double Strike)
// u[1] = W rank snapshot
// u[2] = E rank snapshot
// u[3] = Q unique target count (1..4)
// u[4] = Q completed visual bounce step (1..4)
// ent[0..3] = Q bounce targets (ent[0] = primary)
// pt[0] = Q last known primary target pos
// pt[1] = Q cast origin pos
// pt[2] = Q last bounce endpoint pos

pub const def: c.data.HeroDef = .{
    .name = "易大师",
    .title = "无极剑圣",
    .role = "刺客 / 战士",
    .lore = "无极之道的最后传人，以疾风骤雨般的剑术收割战场。",
    .passive = .{ "双重打击", "每第4次普攻进行双重打击，造成额外50%攻击力物理伤害。" },
    .base = .{
        .hp = 669,
        .mp = 251,
        .hp_regen = 7.5,
        .mp_regen = 7.25,
        .ad = 65,
        .armor = 33,
        .mr = 32,
        .attack_speed = 0.679,
        .ms = 355,
        .range = 125,
    },
    .per = .{
        .hp = 100,
        .mp = 42,
        .hp_regen = 0.65,
        .mp_regen = 0.45,
        .ad = 2.8,
        .armor = 4.7,
        .mr = 2.05,
        .as_pct = 0.025,
    },
    .projectile_speed = 0,
    .visual_base = .glint,
    .resource = .mana,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .berserkers, .botrk, .trinity_force, .deaths_dance, .infinity_edge, .bloodthirster },
    .abilities = .{
        .{
            .name = "阿尔法突袭",
            .desc = "化为剑影不可选中并突袭至多4名敌人，造成60/100/140/180/220(+100%攻击)物理伤害；击杀刷新冷却。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 7,
            .mana = 70,
            .dmg = 60,
            .dmg_per = 40,
            .ad = 1.0,
            .dtype = .physical,
            .range = 400,
            .radius = 400,
            .windup = 0.08,
            .recover = 0.05,
        },
        .{
            .name = "冥想",
            .desc = "原地引导4秒回复120/180/240/300/360(+60%法强)生命并获得50%伤害减免。",
            .kind = .special,
            .style = .mend,
            .cd = 28,
            .cd_per = 4,
            .mana = 50,
            .range = 0,
            .windup = 0.05,
            .recover = 0.05,
        },
        .{
            .name = "无双重伤",
            .desc = "5秒内普攻额外造成10/15/20/25/30%(+10%每100攻击力)攻击力的真实伤害。",
            .kind = .special,
            .style = .whet,
            .cd = 18,
            .mana = 40,
            .range = 0,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "高原血统",
            .desc = "7秒内提升40/60/80%攻速与25/35/45%移速并免疫减速；击杀或助攻延长7秒。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 85,
            .mana = 100,
            .range = 0,
            .windup = 0,
            .recover = 0,
        },
    },
};

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot == 0) return q_mana_by_rank[c.rankIdx(h.rank[0], 5)];
    return def.abilities[if (slot < 4) slot else 0].mana;
}

pub fn untargetable(h: *const c.comp.Hero) bool {
    return h.kit.dyn.f[0] > 0;
}

pub fn damageMult(h: *const c.comp.Hero, dtype: c.data.DamageType) f32 {
    const d = c.dynConst(h);
    if (d.channel.active and d.channel.slot == 1 and dtype != .true_damage) return w_dmg_mult;
    return 1.0;
}

pub fn onIncomingCc(h: *c.comp.Hero, cc: c.data.Cc) bool {
    return h.kit.dyn.f[4] > 0 and cc == .slow;
}

pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    const d = c.dynConst(h);
    return d.u[0] >= 3 or d.f[3] > 0;
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[4] > 0 and h.rank[3] > 0) {
        const idx = c.rankIdx(h.rank[3], 3);
        s.as_pct += r_as_by_rank[idx];
        s.ms *= 1.0 + r_ms_by_rank[idx];
    }
}

pub fn canCast(g: *Game, e: Entity, h: *const c.comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = h;
    if (slot == 0) {
        const pos = c.posOf(g, e);
        const search = if (cursor) |cur| cur else pos;
        const t1 = c.nearestEnemy(g, e, pos, def.abilities[0].range + 65);
        if (!t1.isNone()) return true;
        return !c.nearestEnemy(g, e, search, 200).isNone() and pos.dist(search) <= def.abilities[0].range;
    }
    return true;
}

pub fn onMoveOrder(g: *Game, e: Entity, p: Vec2) bool {
    _ = p;
    const h = g.w.get(e, .hero) orelse return false;
    if (h.kit.dyn.channel.active and h.kit.dyn.channel.slot == 1) {
        cancelMeditate(g, e, h);
    }
    return false;
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8) void {
    if (slot != 1 and h.kit.dyn.channel.active and h.kit.dyn.channel.slot == 1) {
        cancelMeditate(g, e, h);
    }
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *c.comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    _ = target;
    const d = c.dyn(h);
    const st = if (g.w.get(e, .stats)) |s| s.* else c.data.Stats{};
    const is_double = d.u[0] >= 3;
    const is_wuju = d.f[3] > 0;
    if (is_double and is_wuju) {
        return .{
            .extra_phys = st.ad * p_double_ratio,
            .hit_style = .whet,
            .instant = true,
            .vfx_slot = 2,
            .vfx_variant = 2,
        };
    }
    if (is_double) {
        return .{
            .extra_phys = st.ad * p_double_ratio,
            .hit_style = .whet,
            .instant = true,
            .vfx_slot = 2,
            .vfx_variant = 1,
        };
    }
    if (is_wuju) {
        return .{
            .hit_style = .whet,
            .instant = true,
            .vfx_slot = 2,
            .vfx_variant = 0,
        };
    }
    return .{};
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const tu = g.w.get(target, .unit) orelse return;
    const d = c.dyn(h);
    const is_double = d.u[0] >= 3;
    d.u[0] = if (is_double) 0 else d.u[0] + 1;
    d.f[5] = p_stack_decay;

    if (d.f[3] > 0 and !tu.kind.structure()) {
        const st = (g.w.get(e, .stats) orelse return).*;
        const e_rank = if (d.u[2] > 0) d.u[2] else @max(@as(u8, 1), h.rank[2]);
        const frac = e_frac_by_rank[c.rankIdx(e_rank, 5)] + e_ad_per_100 * (st.ad / 100.0);
        const true_dmg = st.ad * frac;
        const n_hits: usize = if (is_double) 2 else 1;
        for (0..n_hits) |_| {
            g.hit(.{ .src = e, .dst = target, .amount = true_dmg, .dtype = .true_damage, .flags = .{ .basic = true, .proc = true }, .style = .whet });
        }
    }
}

pub fn onKill(g: *Game, killer: Entity, kh: *c.comp.Hero, victim: Entity, victim_kind: c.data.UnitKind) void {
    _ = g;
    _ = killer;
    _ = victim;
    _ = victim_kind;
    kh.cd[0] = 0;
}

pub fn onHeroTakedown(g: *Game, killer: Entity, victim: Entity) void {
    _ = victim;
    const h = g.w.get(killer, .hero) orelse return;
    if (h.kit.dyn.f[4] > 0) {
        h.kit.dyn.f[4] += r_extend_dur;
    }
}

pub fn onChannelEnd(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8, cursor: Vec2, target: Entity) void {
    _ = cursor;
    _ = target;
    if (slot == 1) {
        h.kit.dyn.f[1] = 0;
        h.kit.dyn.f[2] = 0;
        g.fields.clearSlot(g, e, 1);
        if (g.w.get(e, .attack)) |at| at.cd = 0;
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);

    switch (ctx.slot) {
        0 => castAlphaStrike(ctx),
        1 => {
            d.f[1] = w_duration;
            d.f[2] = 0;
            d.u[1] = ctx.spell.rank;
            c.startChannel(h, ctx.slot, w_duration, ctx.cursor, Entity.none, false);
            g.fields.clearSlot(g, e, 1);
            if (g.fields.spawnGroundZone(e, c.teamOf(g, e), c.posOf(g, e), 150, w_duration, 0, 0, .physical)) |idx| {
                const f = &g.fields.list[idx];
                f.slot = 1;
                f.follow_owner = true;
            }
            if (g.w.get(e, .mover)) |m| c.movement.stop(m);
            if (g.w.get(e, .attack)) |at| at.windup = 0;
        },
        2 => {
            d.f[3] = e_duration;
            d.u[2] = ctx.spell.rank;
        },
        3 => {
            d.f[4] = r_base_dur;
            if (g.w.get(e, .buffs)) |b| b.remove(.slow);
            g.fields.clearSlot(g, e, 3);
            if (g.fields.spawnGroundZone(e, c.teamOf(g, e), c.posOf(g, e), 270, 1.4, 0, 0, .physical)) |idx| {
                g.fields.list[idx].slot = 3;
            }
        },
        else => {},
    }
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);

    if (d.f[0] > 0) {
        d.f[0] = @max(0, d.f[0] - c.dt);
        if (d.f[0] > 0 and d.u[3] > 0 and d.u[4] < q_visual_bounces) {
            d.f[6] -= c.dt;
            if (d.f[6] <= 0) {
                d.f[6] += q_bounce_step_dur;
                const step = d.u[4];
                d.u[4] += 1;
                const tgt = d.ent[step % d.u[3]];
                const from_p = d.pt[2];
                const to_p = if (g.aliveUnit(tgt) != null) c.posOf(g, tgt) else d.pt[0];
                d.pt[2] = to_p;
                if (tgt.eql(d.ent[0]) and g.aliveUnit(tgt) != null) d.pt[0] = to_p;
                if (from_p.dist(to_p) > 10) {
                    spawnAlphaStreak(g, e, from_p, to_p);
                }
                const ang = c.dirTo(from_p, to_p).angle() + @as(f32, @floatFromInt(step)) * 1.15;
                g.emit(.{ .area = .{ .p = to_p, .dir = ang, .radius = 120, .a = &def.abilities[0], .src = e, .variant = 1 } });
            }
        }
        if (d.f[0] <= 0) {
            g.fields.clearSlot(g, e, 0);
            const tp = if (!d.ent[0].isNone() and g.aliveUnit(d.ent[0]) != null) c.posOf(g, d.ent[0]) else d.pt[0];
            const land = c.kits.clampPos(g, e, g.nav.snap(tp.add(c.dirTo(tp, d.pt[1]).mul(65))));
            if (g.w.get(e, .pos)) |pos| {
                pos.p = land;
                pos.prev = land;
                pos.face = c.dirTo(land, tp).angle();
            }
            if (g.w.get(e, .mover)) |m| c.movement.stop(m);
            const n_tgt: usize = @min(d.u[3], q_max_targets);
            for (d.ent[0..n_tgt]) |tgt| {
                if (!tgt.isNone() and g.aliveUnit(tgt) != null) {
                    g.hit(.{ .src = e, .dst = tgt, .amount = d.f[7], .dtype = .physical, .flags = .{ .ability = true }, .style = .dash_strike });
                }
            }
            g.emit(.{ .area = .{ .p = land, .dir = c.dirTo(d.pt[1], land).angle(), .radius = 180, .a = &def.abilities[0], .src = e, .variant = 2 } });
            d.ent = @splat(.none);
            d.u[3] = 0;
            d.u[4] = 0;
            d.f[6] = 0;
            d.f[7] = 0;
        }
    }

    if (d.channel.active and d.channel.slot == 1) {
        d.f[1] = d.channel.t;
        if (g.w.get(e, .mover)) |m| c.movement.stop(m);
        if (g.w.get(e, .attack)) |at| at.windup = 0;
        d.f[2] += c.dt;
        while (d.f[2] >= w_tick_interval) {
            d.f[2] -= w_tick_interval;
            const st = if (g.w.get(e, .stats)) |s| s.* else c.data.Stats{};
            const base_heal = w_heal_base[c.rankIdx(d.u[1], 5)];
            const total_heal = base_heal + w_ap_ratio * st.ap;
            _ = c.effect.healUnit(g, e, e, total_heal * (w_tick_interval / w_duration));
        }
    } else if (d.f[1] > 0) {
        d.f[1] = 0;
        d.f[2] = 0;
        g.fields.clearSlot(g, e, 1);
    }

    if (d.f[3] > 0) d.f[3] = @max(0, d.f[3] - c.dt);
    if (d.f[4] > 0) d.f[4] = @max(0, d.f[4] - c.dt);

    if (d.f[5] > 0) {
        d.f[5] -= c.dt;
        if (d.f[5] <= 0) {
            d.f[5] = 0;
            d.u[0] = 0;
        }
    }
}

pub fn aiCombo(
    g: *Game,
    e: Entity,
    h: *c.comp.Hero,
    st: *c.data.Stats,
    p: Vec2,
    slot: u8,
    a: *const c.data.Ability,
    tp: Vec2,
    vel: Vec2,
    dist: f32,
    ehp: *const c.comp.Health,
) bool {
    _ = h;
    _ = vel;
    const my_hp = g.w.get(e, .health) orelse return false;
    return switch (slot) {
        3 => if (dist <= 750 and (ehp.hp < ehp.max * 0.9 or dist <= 450)) blk: {
            g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
            break :blk true;
        } else false,
        2 => if (dist <= st.range + 180) blk: {
            g.command(e, .{ .cast = .{ .slot = 2, .at = p } });
            break :blk true;
        } else false,
        0 => if (dist <= a.range and (dist > st.range + 60 or ehp.hp < ehp.max * 0.6)) blk: {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
            break :blk true;
        } else false,
        1 => if (my_hp.hp < my_hp.max * 0.35 and dist > st.range + 100) blk: {
            g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
            break :blk true;
        } else false,
        else => false,
    };
}

fn cancelMeditate(g: *Game, e: Entity, h: *c.comp.Hero) void {
    h.kit.dyn.channel = .{};
    h.kit.dyn.f[1] = 0;
    h.kit.dyn.f[2] = 0;
    g.fields.clearSlot(g, e, 1);
    if (g.w.get(e, .attack)) |at| at.cd = 0;
}

fn spawnAlphaStreak(g: *Game, e: Entity, from_p: Vec2, to_p: Vec2) void {
    if (g.fields.spawnGroundZone(e, c.teamOf(g, e), from_p, 24, 0.22, 0, 0, .physical)) |idx| {
        const f = &g.fields.list[idx];
        f.slot = 0;
        f.shape = .segment;
        f.p2 = to_p;
        f.half_width = 16;
    }
}

fn castAlphaStrike(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const u = g.w.get(e, .unit) orelse return;
    const pos = c.posOf(g, e);
    const range = ctx.spell.def.range;

    if (d.channel.active and d.channel.slot == 1) cancelMeditate(g, e, h);

    // Pick primary target within Q range closest to cursor.
    var primary: Entity = .none;
    var best_cursor_d: f32 = 1e9;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.targetable(r.e, u.team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(pos) > range + tu.radius + 65) continue;
        const cd = tp.dist(ctx.cursor);
        if (cd < best_cursor_d) {
            best_cursor_d = cd;
            primary = r.e;
        }
    }
    if (primary.isNone()) return;

    const p_pos = c.posOf(g, primary);
    var targets: [q_max_targets]Entity = @splat(.none);
    var count: usize = 1;
    targets[0] = primary;

    while (count < q_max_targets) {
        var next: Entity = .none;
        var next_d: f32 = 1e9;
        var q2 = g.w.query(&.{ .unit, .pos, .health });
        while (q2.next()) |r| {
            const tu = r.get(.unit);
            if (tu.kind.structure() or !g.targetable(r.e, u.team) or c.kits.realmIsolated(g, e, r.e)) continue;
            const seen = for (targets[0..count]) |prev| {
                if (prev.eql(r.e)) break true;
            } else false;
            if (seen) continue;
            const dist_p = r.get(.pos).p.dist(p_pos) - tu.radius;
            if (dist_p <= q_bounce_radius and dist_p < next_d) {
                next_d = dist_p;
                next = r.e;
            }
        }
        if (next.isNone()) break;
        targets[count] = next;
        count += 1;
    }

    g.fields.clearSlot(g, e, 0);
    d.f[0] = q_vanish_dur;
    d.f[6] = q_bounce_step_dur;
    d.f[7] = ctx.dmg;
    d.u[3] = @intCast(count);
    d.u[4] = 1;
    d.ent = targets;
    d.pt[0] = p_pos;
    d.pt[1] = pos;
    d.pt[2] = p_pos;

    if (pos.dist(p_pos) > 10) spawnAlphaStreak(g, e, pos, p_pos);
    g.emit(.{ .area = .{ .p = p_pos, .dir = c.dirTo(pos, p_pos).angle(), .radius = 120, .a = ctx.spell.def, .src = e, .variant = 1 } });

    if (g.w.get(e, .mover)) |m| c.movement.stop(m);
}

// ========================================================================= Tests

fn prepDuel(g: *Game) struct { p: Entity, foe: Entity } {
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6600, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    g.w.get(p, .hero).?.mp = g.w.get(p, .stats).?.mp;
    return .{ .p = p, .foe = foe };
}

test "masteryi: passive double strike triggers on 4th basic attack" {
    const g = try c.testDuel(.masteryi);
    defer g.destroy();
    const d = prepDuel(g);

    const foe_hp = g.w.get(d.foe, .health).?;
    foe_hp.hp = foe_hp.max;
    const ph = g.w.get(d.p, .hero).?;

    // Perform 3 basic attacks.
    g.command(d.p, .{ .attack = d.foe });
    while (ph.kit.dyn.u[0] < 3) {
        g.tick();
        if (g.time > 10.0) break;
    }
    g.command(d.p, .stop);
    try c.std.testing.expectEqual(@as(u8, 3), ph.kit.dyn.u[0]);
    try c.std.testing.expect(c.kits.empoweredAttack(g, d.p));

    // Refill foe HP and measure single normal vs 4th double-strike hit.
    foe_hp.hp = foe_hp.max;
    const hp_before_double = foe_hp.hp;
    g.command(d.p, .{ .attack = d.foe });
    while (ph.kit.dyn.u[0] != 0) {
        g.tick();
        if (g.time > 20.0) break;
    }
    g.command(d.p, .stop);
    const dmg_double = hp_before_double - foe_hp.hp;
    try c.std.testing.expectEqual(@as(u8, 0), ph.kit.dyn.u[0]);

    // Compare with a single non-empowered attack (1st stack).
    foe_hp.hp = foe_hp.max;
    const hp_before_single = foe_hp.hp;
    g.command(d.p, .{ .attack = d.foe });
    while (ph.kit.dyn.u[0] != 1) {
        g.tick();
        if (g.time > 30.0) break;
    }
    g.command(d.p, .stop);
    const dmg_single = hp_before_single - foe_hp.hp;
    try c.std.testing.expect(dmg_double > dmg_single * 1.35);
}

test "masteryi: Q alpha strike hits multiple targets, grants untargetable, and resets on kill" {
    const g = try c.testDuel(.masteryi);
    defer g.destroy();
    const d = prepDuel(g);

    const low_minion = g.w.spawnWith(.{
        .pos = c.comp.Position{ .p = .{ .x = 6650, .y = 7080 }, .prev = .{ .x = 6650, .y = 7080 } },
        .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35 },
        .health = c.comp.Health{ .hp = 40, .max = 40 },
        .stats = c.data.Stats{ .hp = 40 },
    });
    g.tick();

    const foe_hp0 = g.w.get(d.foe, .health).?.hp;
    const ph = g.w.get(d.p, .hero).?;

    g.command(d.p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6600, .y = 7000 } } });
    // Advance past Q windup (0.08s) + vanish check.
    c.runSim(g, 0.14);

    try c.std.testing.expect(c.kits.untargetable(g, d.p));
    var saw_q_streak = false;
    for (g.fields.list) |f| {
        if (f.kind != .none and f.owner.eql(d.p) and f.slot == 0 and f.shape == .segment) saw_q_streak = true;
    }
    try c.std.testing.expect(saw_q_streak);

    // After vanish duration ends (0.72s), Yi reappears, deals damage, resets Q on kill, and becomes targetable.
    c.runSim(g, 0.72);
    try c.std.testing.expect(!c.kits.untargetable(g, d.p));
    try c.std.testing.expect(g.w.get(d.foe, .health).?.hp < foe_hp0);
    try c.std.testing.expect(g.aliveUnit(low_minion) == null);
    // Kill reset refreshes Q cooldown to 0.
    try c.std.testing.expectEqual(@as(f32, 0), ph.cd[0]);
}

test "masteryi: W meditate heals and halves incoming damage" {
    const g = try c.testDuel(.masteryi);
    defer g.destroy();
    const d = prepDuel(g);

    const my_hp = g.w.get(d.p, .health).?;
    my_hp.hp = my_hp.max * 0.4;
    const hp_start = my_hp.hp;

    g.command(d.p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.1);
    const ph = g.w.get(d.p, .hero).?;
    try c.std.testing.expect(ph.kit.dyn.channel.active);
    try c.std.testing.expectEqual(@as(f32, 0.5), c.kits.damageMult(g, d.p, .physical));
    var saw_w_field = false;
    for (g.fields.list) |f| {
        if (f.kind != .none and f.owner.eql(d.p) and f.slot == 1) saw_w_field = true;
    }
    try c.std.testing.expect(saw_w_field);

    // Incoming damage is halved while meditating.
    const hp_before_hit = my_hp.hp;
    g.hit(.{ .src = d.foe, .dst = d.p, .amount = 200, .dtype = .magic, .flags = .{ .ability = true } });
    c.runSim(g, 0.5);
    const expected_unmitigated = c.combat.mitigate(200, .magic, g.w.get(d.foe, .stats).?.*, g.w.get(d.p, .stats).?.*);
    // Healed over 0.5s AND took at most 50% of mitigated damage.
    try c.std.testing.expect(my_hp.hp > hp_before_hit - expected_unmitigated * 0.6);
    try c.std.testing.expect(my_hp.hp > hp_start - expected_unmitigated * 0.55);

    // Move order cancels meditation and clears slot 1 field.
    g.command(d.p, .{ .move = .{ .x = 6500, .y = 7000 } });
    try c.std.testing.expect(!ph.kit.dyn.channel.active);
    var has_w_field_after = false;
    for (g.fields.list) |f| {
        if (f.kind != .none and f.owner.eql(d.p) and f.slot == 1) has_w_field_after = true;
    }
    try c.std.testing.expect(!has_w_field_after);
}

test "masteryi: E wuju style adds bonus true damage on attacks for 5s" {
    const g = try c.testDuel(.masteryi);
    defer g.destroy();
    const d = prepDuel(g);

    // Give foe very high armor so physical AA does minimal damage while true damage shines.
    const armored = g.w.spawnWith(.{
        .pos = c.comp.Position{ .p = .{ .x = 6500, .y = 7000 }, .prev = .{ .x = 6500, .y = 7000 } },
        .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 40 },
        .health = c.comp.Health{ .hp = 5000, .max = 5000 },
        .stats = c.data.Stats{ .hp = 5000, .armor = 900 },
    });
    g.tick();

    const ahp = g.w.get(armored, .health).?;
    const ph = g.w.get(d.p, .hero).?;

    // Baseline 1st hit without E.
    g.command(d.p, .{ .attack = armored });
    while (ph.kit.dyn.u[0] != 1) g.tick();
    g.command(d.p, .stop);
    const base_dmg = 5000 - ahp.hp;

    // Wait out attack cooldown, activate E, and strike again.
    c.runSim(g, 1.5);
    ahp.hp = 5000;
    g.command(d.p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6500, .y = 7000 } } });
    g.tick();
    try c.std.testing.expect(ph.kit.dyn.f[3] > 4.5);
    const wuju_mod = modifyBasicAttack(g, d.p, ph, armored);
    try c.std.testing.expect(wuju_mod.instant);
    try c.std.testing.expectEqual(@as(u8, 2), wuju_mod.vfx_slot);

    g.command(d.p, .{ .attack = armored });
    while (ph.kit.dyn.u[0] != 2) g.tick();
    g.command(d.p, .stop);
    const wuju_dmg = 5000 - ahp.hp;

    // E true damage bypasses 900 armor cleanly.
    try c.std.testing.expect(wuju_dmg > base_dmg + 35.0);

    // Expires after 5s.
    c.runSim(g, 5.1);
    try c.std.testing.expectEqual(@as(f32, 0), ph.kit.dyn.f[3]);
}

test "masteryi: R highlander boosts AS and MS, ignores slows, and extends on takedown" {
    const g = try c.testDuel(.masteryi);
    defer g.destroy();
    const d = prepDuel(g);

    const st_before = g.w.get(d.p, .stats).?.*;
    g.command(d.p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.05);

    const st_after = g.w.get(d.p, .stats).?.*;
    try c.std.testing.expect(st_after.ms > st_before.ms * 1.40);
    try c.std.testing.expect(st_after.as_pct >= st_before.as_pct + 0.79);
    var saw_r_field = false;
    for (g.fields.list) |f| {
        if (f.kind != .none and f.owner.eql(d.p) and f.slot == 3) saw_r_field = true;
    }
    try c.std.testing.expect(saw_r_field);

    // Slows are rejected while Highlander is active.
    const slow_applied = c.effect.applyCc(g, d.foe, d.p, .slow, 2.0, 0.5);
    try c.std.testing.expect(!slow_applied);
    try c.std.testing.expect(!g.w.get(d.p, .buffs).?.has(.slow));

    // Takedown extends R duration by 7s.
    const ph = g.w.get(d.p, .hero).?;
    const r_left_before = ph.kit.dyn.f[4];
    const foe_hp = g.w.get(d.foe, .health).?;
    foe_hp.hp = 10;
    g.hit(.{ .src = d.p, .dst = d.foe, .amount = 100, .dtype = .true_damage, .flags = .{ .ability = true } });
    g.tick();
    try c.std.testing.expect(ph.kit.dyn.f[4] > r_left_before + 6.0);
}
