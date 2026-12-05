//! Sona (琴女): Power Chord + Accelerando, Q Hymn of Valor, W Aria of Perseverance, E Song of Celerity, R Crescendo.
const c = @import("common.zig");
const std = c.std;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

const q_range: f32 = 825;
const q_speed: f32 = 1500;
const w_range: f32 = 1000;
const aura_radius: f32 = 400;
const r_range: f32 = 1000;
const r_speed: f32 = 2400;
const r_width: f32 = 140;
const max_accelerando: u8 = 60;

pub const def: c.data.HeroDef = .{
    .name = "娑娜",
    .title = "琴弦乐师",
    .role = "辅助 · 法师",
    .lore = "以三段旋律与能量和弦协奏，持续提供群体增益、治疗护盾与强力团控。",
    .passive = .{ "能量和弦", "技能命中敌人或保护队友可叠加节奏（每层 +0.5 急速，满 60 层改为缩减 R 冷却 1.5 秒）；施法 3 次后强化下次普攻，依据最近技能附加高额伤害、减伤或减速。" },
    .base = .{
        .hp = 550,
        .mp = 340,
        .hp_regen = 5.5,
        .mp_regen = 11.5,
        .ad = 49,
        .armor = 26,
        .mr = 30,
        .attack_speed = 0.644,
        .ms = 325,
        .range = 550,
    },
    .per = .{
        .hp = 91,
        .mp = 45,
        .hp_regen = 0.55,
        .mp_regen = 0.4,
        .ad = 3.0,
        .armor = 4.2,
        .mr = 1.3,
        .as_pct = 0.023,
    },
    .projectile_speed = 1500,
    .abilities = .{
        .{
            .name = "勇气",
            .desc = "向最近 2 名可见敌人发射音符造成 50/85/120/155/190 (+40% 法强) 魔法伤害，旋律强化光环内友军下次普攻。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 8,
            .mana = 50,
            .dmg = 50,
            .dmg_per = 35,
            .ap = 0.40,
            .dtype = .magic,
            .range = q_range,
            .radius = aura_radius,
            .speed = q_speed,
            .windup = 0.15,
            .recover = 0.10,
        },
        .{
            .name = "坚毅",
            .desc = "治疗自身与伤势最重友军 30/45/60/75/90 (+30% 法强) 生命，旋律为光环内友军提供 25/45/65/85/105 (+25% 法强) 护盾。",
            .kind = .special,
            .style = .buff_shield,
            .cd = 10,
            .mana = 80,
            .range = w_range,
            .radius = aura_radius,
            .shield = 25,
            .shield_per = 20,
            .buff_dur = 1.5,
            .windup = 0.15,
            .recover = 0.10,
        },
        .{
            .name = "加速",
            .desc = "获得 20% (+2%/100 法强) 移速持续 7 秒（受伤提前结束），旋律为周围友军提供 10/12/14/16/18% (+2%/100 法强) 移速。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 14,
            .mana = 65,
            .range = aura_radius,
            .radius = aura_radius,
            .buff_dur = 7,
            .windup = 0.15,
            .recover = 0.10,
        },
        .{
            .name = "狂舞之乐",
            .desc = "朝目标方向奏出强音造成 150/250/350 (+50% 法强) 魔法伤害并眩晕命中敌人 1.5 秒。",
            .kind = .special,
            .style = .ult_control,
            .cd = 140,
            .cd_per = 20,
            .mana = 100,
            .dmg = 150,
            .dmg_per = 100,
            .ap = 0.50,
            .dtype = .magic,
            .range = r_range,
            .radius = r_width,
            .speed = r_speed,
            .pierce = true,
            .cc = .stun,
            .cc_amt = 1.0,
            .cc_dur = 1.5,
            .windup = 0.25,
            .recover = 0.15,
        },
    },
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .ionian_boots, .rylais, .liandrys, .rabadons, .zhonyas, .spirit_visage },
};

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const stacks = @min(max_accelerando, c.dynConst(h).u[0]);
    s.haste += @as(f32, @floatFromInt(stacks)) * 0.5;
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return switch (slot) {
        0 => 50 + 5 * @as(f32, @floatFromInt(c.rankIdx(h.rank[0], 5))),
        1 => 80 + 5 * @as(f32, @floatFromInt(c.rankIdx(h.rank[1], 5))),
        2 => 65,
        3 => 100,
        else => 0,
    };
}

pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return c.dynConst(h).u[1] >= 3;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *c.comp.Hero, _: Entity) c.kit_api.BasicAttackMod {
    const d = c.dynConst(h);
    const st = if (g.w.get(e, .stats)) |s| s.* else c.data.Stats{};
    var bonus: f32 = 0;

    if (g.w.get(e, .buffs)) |b| {
        for (b.list) |x| {
            if (x.kind == .whet and x.time > 0) {
                bonus += x.value;
                break;
            }
        }
    }

    if (d.u[1] >= 3) {
        if (d.u[2] == 0) {
            bonus += c.effect.levelLerp(h.level, 30.0, 405.0) + 0.30 * st.ap;
        } else {
            bonus += c.effect.levelLerp(h.level, 20.0, 240.0) + 0.20 * st.ap;
        }
    }
    return .{ .magic_bonus = bonus };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (g.w.get(e, .buffs)) |b| b.remove(.whet);

    const d = c.dyn(h);
    if (d.u[1] < 3) return;
    const chord = d.u[2];
    d.u[1] = 0;

    if (g.aliveUnit(target) == null) return;
    switch (chord) {
        1 => {
            // W Diminendo: reduce target's damage output by 25% for 3s.
            if (g.w.get(target, .buffs)) |tb| {
                for (&tb.list) |*x| {
                    if (x.kind == .stats and x.src.eql(e)) x.* = .{};
                }
                tb.settle();
                const tst = if (g.w.get(target, .stats)) |ts| ts.* else c.data.Stats{};
                tb.add(.{
                    .kind = .stats,
                    .time = 3.0,
                    .src = e,
                    .stats = .{ .ad = -tst.ad * 0.25, .ap = -tst.ap * 0.25 },
                });
            }
        },
        2 => {
            // E Tempo: slow target by 50% for 2s.
            _ = c.effect.applyCc(g, e, target, .slow, 2.0, 0.50);
        },
        else => {},
    }
}

pub fn onHurt(g: *Game, e: Entity, h: *c.comp.Hero, _: f32, dealt: f32, _: c.data.DamageType) void {
    if (dealt <= 0) return;
    const d = c.dyn(h);
    if (d.u[3] != 0) {
        d.u[3] = 0;
        if (g.w.get(e, .buffs)) |b| b.remove(.ms);
    }
}

pub fn onDamageDealt(_: *Game, _: Entity, _: Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    if (dealt <= 0 or !flags.ability or flags.proc) return;
    if (tu.kind == .hero) grantAccelerando(h);
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[3] != 0) {
        if (g.w.get(e, .buffs)) |b| {
            if (!b.has(.ms)) d.u[3] = 0;
        }
    }

    // Deliver Q melody on-hit bonus for empowered allies.
    const team = c.teamOf(g, e);
    for (g.heroes[team]) |ally| {
        if (ally.eql(e) or g.aliveUnit(ally) == null) continue;
        const ab = g.w.get(ally, .buffs) orelse continue;
        if (!ab.has(.empower)) continue;
        const at = g.w.get(ally, .attack) orelse continue;
        if (at.anim < 0.90 or g.aliveUnit(at.target) == null) continue;
        var bonus: f32 = 0;
        for (&ab.list) |*x| {
            if (x.kind == .empower and x.src.eql(e) and x.time > 0) {
                bonus = x.value;
                x.* = .{};
                break;
            }
        }
        ab.settle();
        if (bonus > 0) {
            g.hit(.{ .src = ally, .dst = at.target, .amount = bonus, .dtype = .magic, .flags = .{ .proc = true } });
        }
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const slot = ctx.slot;
    const rank = @max(@as(u8, 1), ctx.spell.rank);
    const d = c.dyn(ctx.h);
    if (d.u[1] < 3) d.u[1] += 1;
    if (slot < 3) d.u[2] = slot;

    switch (slot) {
        0 => fireQ(ctx.g, ctx.e, ctx.h, rank, ctx.stats),
        1 => fireW(ctx.g, ctx.e, ctx.h, rank, ctx.stats),
        2 => fireE(ctx.g, ctx.e, rank, ctx.stats),
        3 => fireR(ctx.g, ctx.e, ctx.dmg, ctx.cursor),
        else => {},
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *c.comp.Hero, st: *c.data.Stats, p: Vec2, slot: u8, a: *const c.data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    _ = h;
    _ = st;
    _ = a;
    _ = ehp;
    const my_hp = g.w.get(e, .health) orelse return false;
    const team = c.teamOf(g, e);
    return switch (slot) {
        3 => blk: {
            if (dist <= r_range * 0.85) {
                g.command(e, .{ .cast = .{ .slot = 3, .at = tp.add(vel.mul(0.15)) } });
                break :blk true;
            }
            break :blk false;
        },
        0 => blk: {
            if (dist <= q_range * 0.95) {
                g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
                break :blk true;
            }
            break :blk false;
        },
        1 => blk: {
            var injured = my_hp.hp < my_hp.max * 0.85;
            if (!injured) {
                for (g.heroes[team]) |ally| {
                    if (ally.eql(e) or g.aliveUnit(ally) == null) continue;
                    if (c.posOf(g, ally).dist(p) <= w_range) {
                        if (g.w.get(ally, .health)) |ahp| {
                            if (ahp.hp < ahp.max * 0.85) {
                                injured = true;
                                break;
                            }
                        }
                    }
                }
            }
            if (injured and dist <= q_range + 250) {
                g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
                break :blk true;
            }
            break :blk false;
        },
        2 => blk: {
            if (dist > 450 and dist <= q_range + 250) {
                g.command(e, .{ .cast = .{ .slot = 2, .at = p } });
                break :blk true;
            }
            break :blk false;
        },
        else => false,
    };
}

fn grantAccelerando(h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[0] < max_accelerando) {
        d.u[0] += 1;
    } else {
        h.cd[3] = @max(0.0, h.cd[3] - 1.5);
    }
}

fn fireQ(g: *Game, e: Entity, h: *c.comp.Hero, rank: u8, st: c.data.Stats) void {
    const p = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const dmg = 50.0 + 35.0 * @as(f32, @floatFromInt(rank - 1)) + 0.40 * st.ap;

    var chosen: [2]Entity = .{ .none, .none };
    var chosen_d: [2]f32 = .{ std.math.floatMax(f32), std.math.floatMax(f32) };

    // Pass 1: prioritize closest 2 visible enemy heroes within range 825.
    var hq = g.w.query(&.{ .unit, .pos, .health });
    while (hq.next()) |r| {
        const u = r.get(.unit);
        if (u.kind != .hero or !g.aimable(r.e, team)) continue;
        const d = r.get(.pos).p.dist(p) - u.radius;
        if (d > q_range) continue;
        insertNearest(&chosen, &chosen_d, r.e, d);
    }

    // Pass 2: fill remaining slots with closest visible non-structure enemies.
    if (chosen[1].isNone()) {
        var nq = g.w.query(&.{ .unit, .pos, .health });
        while (nq.next()) |r| {
            const u = r.get(.unit);
            if (u.kind == .hero or u.kind.structure() or !g.aimable(r.e, team)) continue;
            if (r.e.eql(chosen[0])) continue;
            const d = r.get(.pos).p.dist(p) - u.radius;
            if (d > q_range) continue;
            insertNearest(&chosen, &chosen_d, r.e, d);
        }
    }

    for (chosen) |tgt| {
        if (tgt.isNone()) continue;
        _ = c.projectile.spawnHoming(g, .{
            .src = e,
            .team = team,
            .start = p,
            .target = tgt,
            .speed = q_speed,
            .dmg = dmg,
            .dtype = .magic,
            .flags = .{ .ability = true, .proc = true },
            .color = def.abilities[0].color,
        });
        if (g.w.get(tgt, .unit)) |tu| {
            if (tu.kind == .hero) grantAccelerando(h);
        }
    }

    // Q Melody: empower own and nearby allies' next basic attack for 5s.
    const melody_bonus = 10.0 + 5.0 * @as(f32, @floatFromInt(rank - 1)) + 0.20 * st.ap;
    if (g.w.get(e, .buffs)) |b| b.add(.{ .kind = .whet, .value = melody_bonus, .time = 5.0, .src = e });
    for (g.heroes[team]) |ally| {
        if (ally.eql(e) or g.aliveUnit(ally) == null) continue;
        if (c.posOf(g, ally).dist(p) <= aura_radius) {
            if (g.w.get(ally, .buffs)) |ab| ab.add(.{ .kind = .empower, .value = melody_bonus, .time = 5.0, .src = e });
        }
    }
    g.fx(p, .{ .kind = .ring, .dur = 0.35, .radius = aura_radius, .color = def.abilities[0].color });
}

fn insertNearest(best: *[2]Entity, best_d: *[2]f32, tgt: Entity, dist: f32) void {
    if (dist < best_d[0]) {
        best[1] = best[0];
        best_d[1] = best_d[0];
        best[0] = tgt;
        best_d[0] = dist;
    } else if (dist < best_d[1]) {
        best[1] = tgt;
        best_d[1] = dist;
    }
}

fn fireW(g: *Game, e: Entity, h: *c.comp.Hero, rank: u8, st: c.data.Stats) void {
    const p = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const heal_amt = 30.0 + 15.0 * @as(f32, @floatFromInt(rank - 1)) + 0.30 * st.ap;
    const shield_amt = 25.0 + 20.0 * @as(f32, @floatFromInt(rank - 1)) + 0.25 * st.ap;

    _ = c.effect.healUnit(g, e, e, heal_amt);

    var best_ally: Entity = .none;
    var best_ratio: f32 = 2.0;
    for (g.heroes[team]) |ally| {
        if (ally.eql(e) or g.aliveUnit(ally) == null) continue;
        if (c.posOf(g, ally).dist(p) > w_range) continue;
        const hp = g.w.get(ally, .health) orelse continue;
        const ratio = hp.hp / @max(1.0, hp.max);
        if (ratio < best_ratio) {
            best_ratio = ratio;
            best_ally = ally;
        }
    }

    var got_accel = false;
    if (!best_ally.isNone()) {
        if (c.effect.healUnit(g, e, best_ally, heal_amt) > 0) got_accel = true;
    }

    c.effect.shieldUnit(g, e, shield_amt, 1.5);
    for (g.heroes[team]) |ally| {
        if (ally.eql(e) or g.aliveUnit(ally) == null) continue;
        if (c.posOf(g, ally).dist(p) <= aura_radius) {
            c.effect.shieldUnit(g, ally, shield_amt, 1.5);
            got_accel = true;
        }
    }
    if (got_accel) grantAccelerando(h);
    g.fx(p, .{ .kind = .ring, .dur = 0.4, .radius = aura_radius, .color = def.abilities[1].color });
}

fn fireE(g: *Game, e: Entity, rank: u8, st: c.data.Stats) void {
    const p = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const h = g.w.get(e, .hero) orelse return;
    const self_ms = 0.20 + 0.02 * (st.ap / 100.0);
    const ally_ms = 0.10 + 0.02 * @as(f32, @floatFromInt(rank - 1)) + 0.02 * (st.ap / 100.0);

    if (g.w.get(e, .buffs)) |b| {
        b.add(.{ .kind = .ms, .value = self_ms, .time = 7.0, .src = e });
        c.dyn(h).u[3] = 1;
    }
    for (g.heroes[team]) |ally| {
        if (ally.eql(e) or g.aliveUnit(ally) == null) continue;
        if (c.posOf(g, ally).dist(p) <= aura_radius) {
            if (g.w.get(ally, .buffs)) |ab| ab.add(.{ .kind = .ms, .value = ally_ms, .time = 3.0, .src = e });
        }
    }
    g.fx(p, .{ .kind = .ring, .dur = 0.4, .radius = aura_radius, .color = def.abilities[2].color });
}

fn fireR(g: *Game, e: Entity, dmg: f32, cursor: Vec2) void {
    const p = c.posOf(g, e);
    const u = g.w.get(e, .unit) orelse return;
    const dir = c.dirTo(p, cursor);
    _ = c.projectile.spawnLinear(g, .{
        .src = e,
        .team = u.team,
        .start = p.add(dir.mul(u.radius)),
        .dir = dir,
        .speed = r_speed,
        .range = r_range,
        .width = r_width,
        .dmg = dmg,
        .dtype = .magic,
        .pierce = true,
        .ability = &def.abilities[3],
        .color = def.abilities[3].color,
    });
}

test "sona Q dual bolts, Accelerando haste, and Power Chord Staccato" {
    const g = try c.testDuel(.sona);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    h.mp = 9999;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6850, .y = 7000 });
    const dummy = g.w.spawnWith(.{
        .pos = c.comp.Position{ .p = .{ .x = 6800, .y = 7100 }, .prev = .{ .x = 6800, .y = 7100 } },
        .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 40 },
        .health = c.comp.Health{ .hp = 1000, .max = 1000 },
        .stats = c.data.Stats{ .hp = 1000 },
        .buffs = c.comp.Buffs{},
    });
    g.tick();

    const fhp = g.w.get(foe, .health).?;
    const dhp = g.w.get(dummy, .health).?;
    const foe_before = fhp.hp;
    const dummy_before = dhp.hp;
    const haste_before = g.w.get(g.player, .stats).?.haste;

    // Q hits both foe and dummy, grants 1 Accelerando (for hero) and 1 Power Chord
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = .{ .x = 6850, .y = 7000 } } });
    c.runSim(g, 0.7);
    try std.testing.expect(fhp.hp < foe_before);
    try std.testing.expect(dhp.hp < dummy_before);
    try std.testing.expectEqual(@as(u8, 1), c.dynConst(h).u[0]);
    try std.testing.expectEqual(@as(u8, 1), c.dynConst(h).u[1]);
    try std.testing.expect(g.w.get(g.player, .stats).?.haste > haste_before);

    // Cast E then Q to reach 3 Power Chord stacks with Q (Staccato) as latest chord
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.4);
    h.cd[0] = 0;
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = .{ .x = 6850, .y = 7000 } } });
    c.runSim(g, 0.5);
    try std.testing.expectEqual(@as(u8, 3), c.dynConst(h).u[1]);
    try std.testing.expect(empoweredAttack(h));

    // Basic attack consumes Staccato Power Chord
    const before_pc = fhp.hp;
    g.command(g.player, .{ .attack = foe });
    c.runSim(g, 0.8);
    g.command(g.player, .stop);
    try std.testing.expect(fhp.hp < before_pc);
    try std.testing.expectEqual(@as(u8, 0), c.dynConst(h).u[1]);
}

test "sona W heals most injured ally, E breaks on damage, R stuns and refunds when Accelerando full" {
    const g = try c.testDuel(.sona);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    h.mp = 9999;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6900, .y = 7000 });
    const ally = g.heroes[0][1];
    g.teleport(ally, .{ .x = 6550, .y = 7000 });
    g.tick();

    const ahp = g.w.get(ally, .health).?;
    ahp.hp = ahp.max * 0.4;
    const ally_before = ahp.hp;
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.4);
    try std.testing.expect(ahp.hp > ally_before);
    try std.testing.expect(ahp.shield > 0);

    // E grants MS and ends when damaged
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.4);
    try std.testing.expect(g.w.get(g.player, .buffs).?.has(.ms));
    g.hit(.{ .src = foe, .dst = g.player, .amount = 200, .dtype = .magic, .flags = .{ .ability = true } });
    c.runSim(g, 0.1);
    try std.testing.expect(!g.w.get(g.player, .buffs).?.has(.ms));

    // Max Accelerando (60) reduces R cooldown by 1.5s per hit
    c.dyn(h).u[0] = 60;
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = .{ .x = 6900, .y = 7000 } } });
    c.runSim(g, 0.8);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));
    try std.testing.expect(h.cd[3] < 99.0);
}
