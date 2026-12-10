const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const illum_tag: f32 = 7101.0;
const illum_dur: f32 = 6.0;
const q_width: f32 = 70.0;
const w_width: f32 = 110.0;
const e_radius: f32 = 310.0;
const e_dur: f32 = 5.0;
const r_half_width: f32 = 100.0;
const r_fire_delay: f32 = 0.95;

pub const def: data.HeroDef = .{
    .name = "拉克丝",
    .title = "光芒四射",
    .role = "法师 / 辅助",
    .lore = "以光束缚、棱光屏障与透光奇点掌控战局，并在远距离以终极闪光收割。",
    .passive = .{ "照明", "技能命中的敌人被光芒标记6秒；普攻与终极闪光可引爆标记造成额外魔法伤害。" },
    .base = .{
        .hp = 580,
        .mp = 480,
        .hp_regen = 5.5,
        .mp_regen = 8.0,
        .ad = 54,
        .armor = 21,
        .mr = 30,
        .attack_speed = 0.669,
        .ms = 330,
        .range = 550,
    },
    .per = .{
        .hp = 99,
        .mp = 23.5,
        .hp_regen = 0.55,
        .mp_regen = 0.8,
        .ad = 3.3,
        .armor = 4.7,
        .mr = 1.3,
        .as_pct = 0.02,
    },
    .projectile_speed = 1600,
    .visual_base = .aatrox,
    .skill_order = .{ 2, 0, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .rabadons, .zhonyas, .void_staff },
    .abilities = .{
        .{
            .name = "光之束缚",
            .desc = "发射光球，禁锢前两名命中的敌人2秒并造成魔法伤害。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 10,
            .mana = 50,
            .dmg = 80,
            .dmg_per = 40,
            .ap = 0.75,
            .dtype = .magic,
            .range = 1300,
            .radius = q_width,
            .speed = 1200,
            .pierce = true,
            .windup = 0.25,
            .recover = 0.15,
            .cc = .root,
            .cc_dur = 2.0,
        },
        .{
            .name = "曲光屏障",
            .desc = "掷出魔杖往返飞行，为拉克丝与沿途友军提供最多叠加两次的护盾。",
            .kind = .special,
            .style = .buff_shield,
            .cd = 12,
            .cd_per = 0.5,
            .mana = 60,
            .ap = 0.40,
            .dtype = .magic,
            .range = 1175,
            .radius = w_width,
            .speed = 2400,
            .windup = 0.25,
            .recover = 0.15,
            .shield = 40,
            .shield_per = 15,
            .buff_dur = 2.5,
        },
        .{
            .name = "透光奇点",
            .desc = "创造持续最多5秒的减速光域，再次施放或到期时引爆造成范围魔法伤害。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 10,
            .cd_per = 0.5,
            .mana = 70,
            .dmg = 65,
            .dmg_per = 50,
            .ap = 0.80,
            .dtype = .magic,
            .range = 1100,
            .radius = e_radius,
            .windup = 0.25,
            .recover = 0.15,
            .cc = .slow,
            .cc_amt = 0.25,
            .cc_dur = 1.0,
        },
        .{
            .name = "最终闪光",
            .desc = "短暂蓄力后向远方发射巨大光束，造成高额魔法伤害、暴露目标1.5秒并引爆且重新施加照明。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 60,
            .cd_per = 10,
            .mana = 100,
            .dmg = 300,
            .dmg_per = 100,
            .ap = 1.20,
            .dtype = .magic,
            .range = 3400,
            .radius = r_half_width,
            .windup = 0,
            .recover = 0,
        },
    },
};

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    const rank = @max(@as(u8, 1), h.rank[slot]);
    const k: f32 = @floatFromInt(rank - 1);
    const cost: f32 = switch (slot) {
        0 => 50.0,
        1 => 60.0 + 5.0 * k,
        2 => 70.0 + 10.0 * k,
        3 => 100.0,
        else => 0.0,
    };
    return cost;
}

fn illumDmg(h: *const comp.Hero, st: data.Stats) f32 {
    return c.effect.levelLerp(h.level, 20.0, 190.0) + 0.30 * st.ap;
}

fn markIllumination(g: *Game, src: Entity, dst: Entity) void {
    const tu = g.w.get(dst, .unit) orelse return;
    if (!tu.alive or tu.kind.structure()) return;
    const b = g.w.get(dst, .buffs) orelse return;
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.value == illum_tag) {
            x.time = illum_dur;
            return;
        }
    }
    b.add(.{ .kind = .stats, .value = illum_tag, .time = illum_dur, .src = src });
}

fn consumeIllumination(g: *Game, src: Entity, dst: Entity) bool {
    const b = g.w.get(dst, .buffs) orelse return false;
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.value == illum_tag and x.time > 0) {
            x.* = .{};
            b.settle();
            return true;
        }
    }
    return false;
}

fn shieldAmount(h: *const comp.Hero, st: data.Stats) f32 {
    const rank = @max(@as(u8, 1), h.rank[1]);
    const k: f32 = @floatFromInt(rank - 1);
    return 40.0 + 15.0 * k + 0.40 * st.ap;
}

fn detonateE(g: *Game, e: Entity, h: *comp.Hero) void {
    const center = h.kit.dyn.pt[0];
    const dmg = h.kit.dyn.f[1];
    const slow_amt = h.kit.dyn.f[2];
    const a = &data.hero(h.kind).abilities[2];
    if (h.kit.dyn.u[2] > 0) {
        const fidx: usize = h.kit.dyn.u[2] - 1;
        if (fidx < g.fields.list.len and g.fields.list[fidx].kind == .ground_zone and g.fields.list[fidx].owner.eql(e)) {
            g.fields.list[fidx] = .{};
        }
        h.kit.dyn.u[2] = 0;
    }
    h.kit.dyn.recast.reset();
    h.kit.dyn.f[1] = 0;
    h.kit.dyn.f[2] = 0;
    h.kit.dyn.f[3] = 0;
    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = e_radius, .a = a, .src = e } });
    _ = c.circleHit(g, e, center, e_radius, a, dmg, .{ .kind = .slow, .dur = 1.0, .amt = slow_amt }, .{});
}

fn detonateR(g: *Game, e: Entity, h: *comp.Hero) void {
    const origin = h.kit.dyn.pt[1];
    const angle = h.kit.dyn.f[4];
    const dmg = h.kit.dyn.f[6];
    const bonus = h.kit.dyn.f[7];
    const a = &data.hero(h.kind).abilities[3];
    const my_team = c.teamOf(g, e);
    h.kit.dyn.u[3] = 0;
    h.kit.dyn.f[5] = 0;
    g.emit(.{ .area = .{ .p = origin, .dir = angle, .radius = a.range, .a = a, .src = e } });
    const targets = c.effect.queryRect(g, e, my_team, origin, angle, a.range, r_half_width, .{});
    for (targets.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        if (g.w.get(dst, .unit)) |du| du.reveal = @max(du.reveal, 1.5);
        const had_mark = consumeIllumination(g, e, dst);
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = a.style });
        if (had_mark) {
            g.hit(.{ .src = e, .dst = dst, .amount = bonus, .dtype = .magic, .flags = .{ .proc = true }, .style = a.style });
        }
    }
}

fn shieldAlliesOnSegment(g: *Game, e: Entity, h: *comp.Hero, from: Vec2, to: Vec2, amt: f32) void {
    const my_team = c.teamOf(g, e);
    const wa = &data.hero(h.kind).abilities[1];
    for (g.heroes[my_team], 0..) |ally, idx| {
        const bit: u8 = @as(u8, 1) << @intCast(idx);
        if ((h.kit.dyn.u[1] & bit) != 0) continue;
        const au = g.w.get(ally, .unit) orelse continue;
        if (!au.alive) continue;
        if (c.kits.realmIsolated(g, e, ally)) continue;
        const ap = c.posOf(g, ally);
        if (Vec2.segDist(ap, from, to) <= w_width + au.radius) {
            h.kit.dyn.u[1] |= bit;
            c.effect.shieldUnit(g, ally, amt, 2.5);
            g.emit(.{ .area = .{ .p = ap, .dir = 0, .radius = w_width, .a = wa, .src = e } });
        }
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const a = ctx.spell.def;
    const pos = c.posOf(g, e);
    const dir = c.dirTo(pos, ctx.cursor);
    const my_team = c.teamOf(g, e);

    switch (ctx.spell.origin_slot) {
        0 => {
            const rad = if (g.w.get(e, .unit)) |u| u.radius else 0;
            const proj = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = my_team,
                .start = pos.add(dir.mul(rad)),
                .dir = dir,
                .speed = a.speed,
                .range = a.range,
                .width = q_width,
                .dmg = ctx.dmg,
                .dtype = .magic,
                .pierce = true,
                .ability = a,
                .color = a.color,
                .size = 44,
            });
            if (g.w.get(proj, .proj)) |p| {
                p.nhits = @intCast(p.hits.len - 2);
            }
            h.kit.dyn.ent[0] = proj;
        },
        1 => {
            const sh = shieldAmount(h, ctx.stats);
            h.kit.dyn.u[0] = 0;
            h.kit.dyn.u[1] = @as(u8, 1) << @as(u3, @intCast(@min(h.slot, 7)));
            h.kit.dyn.f[0] = sh;
            c.effect.shieldUnit(g, e, sh, 2.5);

            const proj = c.projectile.spawnBoomerang(g, .{
                .src = e,
                .team = my_team,
                .start = pos,
                .dir = dir,
                .speed = a.speed,
                .range = a.range,
                .width = w_width,
                .dmg = 0,
                .dtype = .magic,
                .flags = .{ .proc = true },
                .pierce = true,
                .ability = a,
                .color = a.color,
                .size = 40,
            });
            if (g.w.get(proj, .proj)) |p| {
                p.nhits = @intCast(p.hits.len);
            }
            h.kit.dyn.ent[1] = proj;
        },
        2 => {
            const dist = @min(pos.dist(ctx.cursor), a.range);
            const center = pos.add(dir.mul(dist));
            const rank = @max(@as(u8, 1), ctx.spell.rank);
            const slow_amt: f32 = 0.25 + 0.05 * @as(f32, @floatFromInt(rank - 1));
            h.kit.dyn.pt[0] = center;
            h.kit.dyn.f[1] = ctx.dmg;
            h.kit.dyn.f[2] = slow_amt;
            h.kit.dyn.f[3] = 0.0;
            h.kit.dyn.recast.arm(a.cooldown(ctx.spell.rank, ctx.stats), e_dur, 2);
            if (g.fields.spawnGroundZone(e, my_team, center, e_radius, e_dur, 0, 0, .magic)) |fidx| {
                h.kit.dyn.u[2] = @intCast(fidx + 1);
            } else {
                h.kit.dyn.u[2] = 0;
            }
            const hits = c.effect.queryCircle(g, e, my_team, center, e_radius, .{});
            for (hits.slice()) |dst| {
                _ = c.effect.applyCc(g, e, dst, .slow, 0.35, slow_amt);
            }
            g.fx(center, .{ .kind = .telegraph_ring, .dur = 0.35, .radius = e_radius, .team = my_team, .color = a.color });
        },
        3 => {
            const angle = dir.angle();
            const end_pt = pos.add(dir.mul(a.range));
            if (g.w.get(e, .pos)) |pcomp| pcomp.face = angle;
            if (g.w.get(e, .mover)) |m| c.movement.stop(m);
            h.cast_lock = r_fire_delay + 0.20;
            h.kit.dyn.u[3] = 1;
            h.kit.dyn.pt[1] = pos;
            h.kit.dyn.f[4] = angle;
            h.kit.dyn.f[5] = r_fire_delay;
            h.kit.dyn.f[6] = ctx.dmg;
            h.kit.dyn.f[7] = illumDmg(h, ctx.stats);
            g.fx(pos, .{
                .kind = .telegraph_rect,
                .dur = r_fire_delay,
                .radius = a.range,
                .width = r_half_width,
                .dir = angle,
                .to = end_pt,
                .team = my_team,
                .color = a.color,
            });
        },
        else => {},
    }
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    _ = cursor;
    if (slot != 2 or !h.kit.dyn.recast.active()) return false;
    if (g.w.get(e, .buffs)) |b| if (c.effect.blocksCast(b)) return false;
    detonateE(g, e, h);
    return true;
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    // Q 2-target cap visual cleanup
    const q_proj = h.kit.dyn.ent[0];
    if (!q_proj.isNone()) {
        if (g.w.get(q_proj, .proj)) |p| {
            if (p.nhits >= p.hits.len) {
                g.w.kill(q_proj);
                h.kit.dyn.ent[0] = .none;
            }
        } else {
            h.kit.dyn.ent[0] = .none;
        }
    }

    // W boomerang ally shielding (out & back)
    const w_proj = h.kit.dyn.ent[1];
    if (!w_proj.isNone()) {
        if (g.w.get(w_proj, .proj)) |p| {
            if (!p.src.eql(e) or p.team != c.teamOf(g, e)) {
                h.kit.dyn.ent[1] = .none;
            } else {
                const wpos = g.w.get(w_proj, .pos).?;
                if (p.mode == .boomerang_back) {
                    p.nhits = @intCast(p.hits.len);
                    if (h.kit.dyn.u[0] == 0) {
                        h.kit.dyn.u[0] = 1;
                        h.kit.dyn.u[1] = 0;
                    }
                }
                if (wpos.p.dist(wpos.prev) >= 0.5) {
                    shieldAlliesOnSegment(g, e, h, wpos.prev, wpos.p, h.kit.dyn.f[0]);
                } else if (p.mode == .boomerang_out) {
                    h.kit.dyn.ent[1] = .none;
                }
                if (p.mode == .boomerang_back and wpos.p.dist(c.posOf(g, e)) <= 45.0) {
                    const self_bit: u8 = @as(u8, 1) << @as(u3, @intCast(@min(h.slot, 7)));
                    if ((h.kit.dyn.u[1] & self_bit) == 0) {
                        h.kit.dyn.u[1] |= self_bit;
                        c.effect.shieldUnit(g, e, h.kit.dyn.f[0], 2.5);
                        const wa = &data.hero(h.kind).abilities[1];
                        g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = 0, .radius = w_width, .a = wa, .src = e } });
                    }
                    h.kit.dyn.ent[1] = .none;
                }
            }
        } else {
            h.kit.dyn.ent[1] = .none;
        }
    }

    // E active slowing zone and expiry auto-detonation
    if (h.kit.dyn.recast.active()) {
        const center = h.kit.dyn.pt[0];
        const slow_amt = h.kit.dyn.f[2];
        h.kit.dyn.f[3] += c.dt;
        if (h.kit.dyn.f[3] >= 0.2) {
            h.kit.dyn.f[3] -= 0.2;
            const hits = c.effect.queryCircle(g, e, c.teamOf(g, e), center, e_radius, .{});
            for (hits.slice()) |dst| {
                _ = c.effect.applyCc(g, e, dst, .slow, 0.35, slow_amt);
            }
        }
        if (h.kit.dyn.recast.tick(c.dt) != null) {
            detonateE(g, e, h);
        }
    }

    // R delayed Final Spark detonation
    if (h.kit.dyn.u[3] == 1) {
        if (g.aliveUnit(e) == null) {
            h.kit.dyn.u[3] = 0;
            h.kit.dyn.f[5] = 0;
        } else {
            h.kit.dyn.f[5] -= c.dt;
            if (h.kit.dyn.f[5] <= 0) {
                detonateR(g, e, h);
            }
        }
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (flags.proc or tu.kind.structure()) return;
    if (flags.basic) {
        if (consumeIllumination(g, src, dst)) {
            const st = g.w.get(src, .stats).?.*;
            const a = &data.hero(h.kind).abilities[3];
            g.hit(.{ .src = src, .dst = dst, .amount = illumDmg(h, st), .dtype = .magic, .flags = .{ .proc = true }, .style = a.style });
        }
    } else if (flags.ability) {
        markIllumination(g, src, dst);
    }
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const a = ctx.a;
    const tp = ctx.tp;
    const vel = ctx.vel;
    const dist = ctx.dist;
    const ehp = ctx.ehp;
    if (ctx.slot == 2 and h.kit.dyn.recast.active()) {
        if (tp.dist(h.kit.dyn.pt[0]) <= e_radius * 0.95) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = h.kit.dyn.pt[0] } });
            return true;
        }
        return false;
    }
    switch (ctx.slot) {
        0 => if (dist <= a.range * 0.9) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.25)) } });
            return true;
        },
        1 => {
            const my_hp = g.w.get(e, .health) orelse return false;
            if (dist <= 950 and (my_hp.hp < my_hp.max * 0.85 or ehp.hp > 0)) {
                g.command(e, .{ .cast = .{ .slot = 1, .at = tp } });
                return true;
            }
        },
        2 => if (dist <= a.range * 0.95) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp.add(vel.mul(0.2)) } });
            return true;
        },
        3 => if (dist <= a.range * 0.9 and (ehp.hp < ehp.max * 0.7 or dist > 600)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp.add(vel.mul(0.15)) } });
            return true;
        },
        else => {},
    }
    return false;
}

test "lux Q roots up to 2 targets and applies Illumination" {
    const g = try c.testDuel(.lux);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);

    const m1 = g.spawnMinion(.melee, 1, 1, .{ .x = 6600, .y = 7000 }, false);
    g.teleport(foe, .{ .x = 6800, .y = 7000 });
    const m2 = g.spawnMinion(.ranged, 1, 1, .{ .x = 7100, .y = 7000 }, false);
    g.tick();

    const hp_foe_0 = g.w.get(foe, .health).?.hp;
    const hp_m2_0 = g.w.get(m2, .health).?.hp;

    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 7200, .y = 7000 } } });
    c.runSim(g, 1.1);

    try c.std.testing.expect(g.w.get(m1, .buffs).?.has(.root));
    try c.std.testing.expect(g.w.get(foe, .buffs).?.has(.root));
    try c.std.testing.expect(g.w.get(foe, .health).?.hp < hp_foe_0);
    try c.std.testing.expect(!g.w.get(m2, .buffs).?.has(.root));
    try c.std.testing.expectEqual(hp_m2_0, g.w.get(m2, .health).?.hp);
}

test "lux P Illumination detonates on basic attack and R reapplies mark" {
    const g = try c.testDuel(.lux);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.tick();

    // Mark via Q
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6750, .y = 7000 } } });
    c.runSim(g, 0.7);
    const hp_after_q = g.w.get(foe, .health).?.hp;

    // Basic attack should ignite Illumination (> AD alone)
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.6);
    const hp_after_aa = g.w.get(foe, .health).?.hp;
    try c.std.testing.expect(hp_after_q - hp_after_aa > 150.0);

    // Re-mark via Q, then fire R from long range to detonate + reapply mark
    g.w.get(p, .hero).?.cd[0] = 0;
    g.teleport(foe, .{ .x = 8400, .y = 7000 });
    g.tick();
    markIllumination(g, p, foe);

    const hp_before_r = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 8400, .y = 7000 } } });
    // Still charging/telegraphing at 0.5s: damage should not land before r_fire_delay
    c.runSim(g, 0.5);
    try c.std.testing.expectEqual(@as(u8, 1), g.w.get(p, .hero).?.kit.dyn.u[3]);
    try c.std.testing.expect(g.w.get(foe, .health).?.hp >= hp_before_r);
    // Detonates after r_fire_delay (0.95s)
    c.runSim(g, 0.65);
    const hp_after_r = g.w.get(foe, .health).?.hp;
    // R base 500 + Illumination 190 mitigated against lvl 18 MR
    try c.std.testing.expect(hp_before_r - hp_after_r > 400.0);
    // R should have reapplied Illumination mark
    try c.std.testing.expect(consumeIllumination(g, p, foe));
}

test "lux W shields Lux and ally twice out and back" {
    const g = try c.testDuel(.lux);
    defer g.destroy();

    const p = g.player;
    const ally = g.heroes[0][1];
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(ally, .{ .x = 6900, .y = 7000 });
    g.tick();

    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 7400, .y = 7000 } } });
    c.runSim(g, 0.55);
    const sh_out = g.w.get(ally, .health).?.shield;
    try c.std.testing.expect(sh_out >= 95.0);

    c.runSim(g, 0.85);
    const sh_back = g.w.get(ally, .health).?.shield;
    try c.std.testing.expect(sh_back > sh_out * 1.8);
    try c.std.testing.expect(g.w.get(p, .health).?.shield > sh_out * 1.8);
}

test "lux E slows in zone and E2 intercept detonates" {
    const g = try c.testDuel(.lux);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6900, .y = 7000 });
    g.tick();

    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6900, .y = 7000 } } });
    c.runSim(g, 0.5);

    try c.std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
    try c.std.testing.expectEqual(hp0, g.w.get(foe, .health).?.hp);

    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6900, .y = 7000 } } });
    c.runSim(g, 0.1);

    try c.std.testing.expect(g.w.get(foe, .health).?.hp < hp0 - 150.0);
}
