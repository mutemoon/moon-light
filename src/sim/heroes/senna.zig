//! Senna (The Redeemer): Absolution Mist scaling, Piercing Darkness Q, Last Embrace W, Curse of the Black Mist E, Dawning Shadow R.
const c = @import("common.zig");
const std = c.std;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const data = c.data;
const comp = c.comp;
const effect = c.effect;
const dt = c.dt;

const q_range: f32 = 1300;
const q_half_w: f32 = 75;
const w_range: f32 = 1300;
const w_speed: f32 = 1200;
const w_width: f32 = 65;
const w_aoe_radius: f32 = 280;
const w_detonate_delay: f32 = 1.0;
const e_radius: f32 = 400;
const r_range: f32 = 20000;
const r_dmg_half_w: f32 = 140;
const r_shield_half_w: f32 = 450;
const r_shield_dur: f32 = 3.0;
const r_reveal_dur: f32 = 3.0;

pub const def: data.HeroDef = .{
    .name = "赛娜",
    .title = "涤魂圣枪",
    .role = "射手 / 辅助",
    .lore = "摆脱黑雾诅咒的圣枪游侠，以黑雾与圣光同时治愈盟友并贯穿敌人。",
    .passive = .{ "救赎", "收集黑雾层数：每层 +0.75 AD，每 20 层 +20 射程与 +10% 暴击，溢出暴击转化为生命偷取。" },
    .base = .{ .hp = 530, .mp = 350, .hp_regen = 0.7, .mp_regen = 2.3, .ad = 50, .armor = 25, .mr = 30, .attack_speed = 0.625, .ms = 330, .range = 600 },
    .per = .{ .hp = 89, .mp = 45, .hp_regen = 0.11, .mp_regen = 0.08, .ad = 0, .armor = 4.0, .mr = 1.3, .as_pct = 0.025 },
    .projectile_speed = 2500,
    .visual_base = .ash,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .berserkers, .infinity_edge, .eclipse, .black_cleaver, .bloodthirster, .bastionbreaker },
    .abilities = .{
        .{
            .name = "穿透黑暗",
            .desc = "发射光束治疗友军，同时对敌人造成物理伤害并减速 15%。",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 15,
            .mana = 70,
            .dmg = 30,
            .dmg_per = 25,
            .dtype = .physical,
            .range = q_range,
            .radius = q_half_w,
            .windup = 0.35,
            .recover = 0.10,
            .cc = .slow,
            .cc_amt = 0.15,
            .cc_dur = 1.5,
        },
        .{
            .name = "最后拥抱",
            .desc = "投掷黑雾对命中敌人造成物理伤害并在短暂延迟后爆发，禁锢目标及周围敌人 1.25–2.25 秒。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 11,
            .mana = 50,
            .dmg = 70,
            .dmg_per = 40,
            .dtype = .physical,
            .range = w_range,
            .radius = w_width,
            .speed = w_speed,
            .windup = 0.25,
            .recover = 0.10,
        },
        .{
            .name = "黑雾之咒",
            .desc = "自身与 400 范围内友军获得伪装与 20% (+5%/100 AP) 移速加成。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 26,
            .cd_per = 1.5,
            .mana = 70,
            .range = e_radius,
            .radius = e_radius,
            .windup = 0.25,
            .recover = 0.05,
        },
        .{
            .name = "黎明阴影",
            .desc = "发射全图光束伤害并揭示敌人 3 秒，同时为友军提供护盾。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 140,
            .cd_per = 20,
            .mana = 100,
            .dmg = 250,
            .dmg_per = 150,
            .ap = 0.70,
            .dtype = .physical,
            .range = r_range,
            .radius = r_dmg_half_w,
            .shield = 120,
            .shield_per = 40,
            .windup = 0.80,
            .recover = 0.25,
        },
    },
};

fn bonusAd(h: *const comp.Hero, st: data.Stats) f32 {
    const hd = data.hero(h.kind);
    const base_ad = hd.base.ad + hd.per.ad * @as(f32, @floatFromInt(@max(@as(u8, 1), h.level) - 1));
    return @max(0.0, st.ad - base_ad);
}

fn inRect(origin: Vec2, dir: Vec2, perp: Vec2, length: f32, half_width: f32, p: Vec2, radius: f32) bool {
    const rel = p.sub(origin);
    const along = rel.dot(dir);
    return along >= -radius and along <= length + radius and @abs(rel.dot(perp)) <= half_width + radius;
}

pub fn extraRange(h: *const comp.Hero) f32 {
    const tiers: f32 = @floor(@as(f32, @floatFromInt(h.kit.dyn.perm_u)) / 20.0);
    return tiers * 20.0;
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const mist: f32 = @floatFromInt(h.kit.dyn.perm_u);
    const tiers: f32 = @floor(mist / 20.0);
    s.ad += mist * 0.75;
    const total_crit = s.crit + tiers * 0.10;
    if (total_crit > 1.0) {
        s.lifesteal += (total_crit - 1.0) * 0.35;
        s.crit = 1.0;
    } else {
        s.crit = total_crit;
    }
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    if (slot == 0) {
        const r = c.rankIdx(h.rank[0], 5);
        return 70.0 + 10.0 * @as(f32, @floatFromInt(r));
    }
    if (slot == 1) {
        const r = c.rankIdx(h.rank[1], 5);
        return 50.0 + 5.0 * @as(f32, @floatFromInt(r));
    }
    return def.abilities[slot].mana;
}

pub fn onAbilityCast(_: *Game, _: Entity, h: *comp.Hero, slot: u8) void {
    if (slot == 0 or slot == 3) {
        h.kit.dyn.u[1] = slot + 1;
    }
}

fn detonateW(g: *Game, e: Entity, h: *comp.Hero, burst_p: Vec2) void {
    const root_dur = 1.25 + 0.25 * @as(f32, @floatFromInt(c.rankIdx(h.kit.dyn.u[4], 5)));
    const my_team = c.teamOf(g, e);
    const w_def = &data.hero(h.kind).abilities[1];
    const targets = effect.queryCircle(g, e, my_team, burst_p, w_aoe_radius, .{});
    for (targets.slice()) |tgt| {
        if (c.kits.realmIsolated(g, e, tgt)) continue;
        _ = effect.applyCc(g, e, tgt, .root, root_dur, 0);
    }
    g.emit(.{ .area = .{ .p = burst_p, .dir = 0, .radius = w_aoe_radius, .a = w_def, .src = e } });
    h.kit.dyn.u[3] = 0;
    h.kit.dyn.f[10] = 0;
    h.kit.dyn.ent[2] = .none;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const my_team = c.teamOf(g, e);
    const p = c.posOf(g, e);
    const bad = bonusAd(h, ctx.stats);

    switch (ctx.slot) {
        0 => {
            const r = c.rankIdx(ctx.spell.rank, 5);
            const dir = c.dirTo(p, ctx.cursor);
            const perp = Vec2.init(-dir.y, dir.x);
            const angle = dir.angle();
            const q_dmg = 30.0 + 25.0 * @as(f32, @floatFromInt(r)) + 0.60 * bad;
            const q_heal = 40.0 + 20.0 * @as(f32, @floatFromInt(r)) + 0.40 * bad + 0.50 * ctx.stats.ap;

            _ = c.rectHit(g, e, p, angle, q_range, q_half_w, ctx.spell.def, q_dmg, .{ .kind = .slow, .dur = 1.5, .amt = 0.15 });
            _ = effect.healUnit(g, e, e, q_heal);
            for (g.heroes[my_team]) |ally| {
                if (ally.eql(e) or g.aliveUnit(ally) == null or c.kits.realmIsolated(g, e, ally)) continue;
                const au = g.w.get(ally, .unit).?;
                if (inRect(p, dir, perp, q_range, q_half_w, c.posOf(g, ally), au.radius)) {
                    _ = effect.healUnit(g, e, ally, q_heal);
                }
            }
            g.emit(.{ .area = .{ .p = p, .dir = angle, .radius = q_range, .a = ctx.spell.def, .src = e } });
        },
        1 => {
            const r = c.rankIdx(ctx.spell.rank, 5);
            const w_dmg = 70.0 + 40.0 * @as(f32, @floatFromInt(r)) + 0.90 * bad;
            const dir = c.dirTo(p, ctx.cursor);
            const u = g.w.get(e, .unit);
            const rad: f32 = if (u) |unit| unit.radius else 0;
            const proj = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = my_team,
                .start = p.add(dir.mul(rad)),
                .dir = dir,
                .speed = w_speed,
                .range = w_range,
                .width = w_width,
                .dmg = w_dmg,
                .dtype = .physical,
                .flags = .{ .ability = true },
                .ability = ctx.spell.def,
                .color = ctx.spell.def.color,
            });
            h.kit.dyn.ent[1] = proj;
            h.kit.dyn.pt[0] = c.posOf(g, proj);
            h.kit.dyn.u[4] = ctx.spell.rank;
            h.kit.dyn.u[0] = 1;
        },
        2 => {
            const r = c.rankIdx(ctx.spell.rank, 5);
            const dur = 6.0 + 0.5 * @as(f32, @floatFromInt(r));
            h.kit.dyn.f[11] = dur;
            if (g.fields.spawnGroundZone(e, my_team, p, e_radius, dur, 0, 0, .magic)) |idx| {
                g.fields.list[idx].follow_owner = true;
                g.fields.list[idx].tag = 1;
            }
            g.emit(.{ .area = .{ .p = p, .dir = 0, .radius = e_radius, .a = ctx.spell.def, .src = e } });
            applyMistStealth(g, e, h, ctx.stats);
        },
        3 => {
            const r = c.rankIdx(ctx.spell.rank, 3);
            const dir = c.dirTo(p, ctx.cursor);
            const perp = Vec2.init(-dir.y, dir.x);
            const angle = dir.angle();
            const r_dmg = 250.0 + 150.0 * @as(f32, @floatFromInt(r)) + 1.15 * bad + 0.70 * ctx.stats.ap;
            const r_shield = 120.0 + 40.0 * @as(f32, @floatFromInt(r)) + 0.50 * ctx.stats.ap;

            _ = c.rectHit(g, e, p, angle, r_range, r_dmg_half_w, ctx.spell.def, r_dmg, .{});
            effect.shieldUnit(g, e, r_shield, r_shield_dur);
            for (g.heroes[my_team]) |ally| {
                if (ally.eql(e) or g.aliveUnit(ally) == null or c.kits.realmIsolated(g, e, ally)) continue;
                const au = g.w.get(ally, .unit).?;
                if (inRect(p, dir, perp, r_range, r_shield_half_w, c.posOf(g, ally), au.radius)) {
                    effect.shieldUnit(g, ally, r_shield, r_shield_dur);
                }
            }

            var eq = g.w.query(&.{ .unit, .pos, .health });
            while (eq.next()) |er| {
                const eu = er.get(.unit);
                if (!eu.alive or eu.team == my_team or eu.kind.structure()) continue;
                if (inRect(p, dir, perp, r_range, r_shield_half_w, er.get(.pos).p, eu.radius)) {
                    eu.reveal = @max(eu.reveal, r_reveal_dur);
                }
            }
            g.emit(.{ .area = .{ .p = p, .dir = angle, .radius = r_range, .a = ctx.spell.def, .src = e } });
        },
        else => {},
    }
}

fn applyMistStealth(g: *Game, e: Entity, h: *comp.Hero, st: data.Stats) void {
    const my_team = c.teamOf(g, e);
    const p = c.posOf(g, e);
    const ms_bonus = 0.20 + 0.05 * (st.ap / 100.0);
    for (g.heroes[my_team], 0..) |ally, idx| {
        const bit: u8 = @as(u8, 1) << @as(u3, @intCast(idx));
        const au = g.aliveUnit(ally) orelse {
            h.kit.dyn.u[2] &= ~bit;
            continue;
        };
        if (c.posOf(g, ally).dist(p) <= e_radius) {
            au.stealth = .camouflage;
            if (g.w.get(ally, .buffs)) |ab| {
                ab.add(.{ .kind = .ms, .value = ms_bonus, .time = 0.2, .src = e });
            }
            h.kit.dyn.u[2] |= bit;
        } else if ((h.kit.dyn.u[2] & bit) != 0) {
            au.stealth = .none;
            h.kit.dyn.u[2] &= ~bit;
        }
    }
}

fn clearMistStealth(g: *Game, e: Entity, h: *comp.Hero) void {
    const my_team = c.teamOf(g, e);
    for (g.heroes[my_team], 0..) |ally, idx| {
        const bit: u8 = @as(u8, 1) << @as(u3, @intCast(idx));
        if ((h.kit.dyn.u[2] & bit) == 0) continue;
        if (g.w.get(ally, .unit)) |au| au.stealth = .none;
        h.kit.dyn.u[2] &= ~bit;
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (tu.kind.structure()) return;

    // Passive: 2 hits on enemy hero extracts Mist
    if (tu.alive and tu.kind == .hero and (flags.basic or flags.ability)) {
        if (g.w.get(dst, .hero)) |dh| {
            const slot: usize = @min(@as(usize, dh.slot), 4);
            if (h.kit.dyn.f[5 + slot] <= 0) {
                if (h.kit.dyn.f[slot] > 0) {
                    h.kit.dyn.perm_u +|= 1;
                    h.kit.dyn.f[slot] = 0;
                    h.kit.dyn.f[5 + slot] = 6.0;
                    g.fx(c.posOf(g, dst), .{ .kind = .burst, .dur = 0.25, .radius = 80, .color = data.hero(h.kind).color });
                } else {
                    h.kit.dyn.f[slot] = 4.0;
                }
            }
        }
    }

    // W Last Embrace: latch on projectile hit and detonate AoE root after delay (or immediately if target died)
    if (flags.ability and h.kit.dyn.u[0] == 1) {
        if (c.posOf(g, dst).dist(h.kit.dyn.pt[0]) <= 220.0) {
            h.kit.dyn.u[0] = 0;
            h.kit.dyn.ent[1] = .none;
            const hit_p = c.posOf(g, dst);
            if (!tu.alive) {
                detonateW(g, src, h, hit_p);
            } else {
                h.kit.dyn.u[3] = 1;
                h.kit.dyn.ent[2] = dst;
                h.kit.dyn.pt[1] = hit_p;
                h.kit.dyn.f[10] = w_detonate_delay;
                g.fx(hit_p, .{
                    .kind = .telegraph_ring,
                    .dur = w_detonate_delay,
                    .radius = w_aoe_radius,
                    .team = c.teamOf(g, src),
                    .color = data.hero(h.kind).abilities[1].color,
                });
            }
        }
    }
}

pub fn onKill(g: *Game, killer: Entity, kh: *comp.Hero, victim: Entity, victim_kind: data.UnitKind) void {
    _ = g;
    _ = killer;
    _ = victim;
    if (victim_kind.structure()) return;
    const gain: u16 = switch (victim_kind) {
        .hero, .siege, .dragon, .baron => 2,
        else => 1,
    };
    kh.kit.dyn.perm_u +|= gain;
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    for (0..10) |i| {
        if (h.kit.dyn.f[i] > 0) h.kit.dyn.f[i] = @max(0.0, h.kit.dyn.f[i] - dt);
    }

    if (h.kit.dyn.u[1] != 0) {
        const slot = h.kit.dyn.u[1] - 1;
        h.kit.dyn.u[1] = 0;
        if (h.cast.slot == slot and h.cast.t > 0) {
            const p = c.posOf(g, e);
            const dir = c.dirTo(p, h.cast.at);
            const ang = dir.angle();
            const team = c.teamOf(g, e);
            const col = data.hero(h.kind).abilities[slot].color;
            if (slot == 0) {
                g.fx(p, .{
                    .kind = .telegraph_rect,
                    .dur = h.cast.t + dt,
                    .radius = q_range,
                    .width = q_half_w,
                    .dir = ang,
                    .to = p.add(dir.mul(q_range)),
                    .team = team,
                    .color = col,
                });
            } else if (slot == 3) {
                g.fx(p, .{
                    .kind = .telegraph_rect,
                    .dur = h.cast.t + dt,
                    .radius = r_range,
                    .width = r_dmg_half_w,
                    .dir = ang,
                    .to = p.add(dir.mul(r_range)),
                    .team = team,
                    .color = col,
                });
                g.fx(p, .{
                    .kind = .telegraph_rect,
                    .dur = h.cast.t + dt,
                    .radius = r_range,
                    .width = r_shield_half_w,
                    .dir = ang,
                    .to = p.add(dir.mul(r_range)),
                    .team = team,
                    .color = col,
                });
            }
        }
    }

    if (h.kit.dyn.u[0] == 1) {
        const pe = h.kit.dyn.ent[1];
        if (!pe.isNone() and g.w.get(pe, .proj) != null) {
            h.kit.dyn.pt[0] = c.posOf(g, pe);
        } else {
            h.kit.dyn.u[0] = 0;
            h.kit.dyn.ent[1] = .none;
        }
    }

    if (h.kit.dyn.u[3] == 1) {
        const tgt = h.kit.dyn.ent[2];
        if (!tgt.isNone() and g.aliveUnit(tgt) != null) {
            h.kit.dyn.pt[1] = c.posOf(g, tgt);
            h.kit.dyn.f[10] -= dt;
            if (h.kit.dyn.f[10] <= 0) {
                detonateW(g, e, h, h.kit.dyn.pt[1]);
            }
        } else {
            detonateW(g, e, h, h.kit.dyn.pt[1]);
        }
    }

    if (h.kit.dyn.f[11] > 0) {
        h.kit.dyn.f[11] = @max(0.0, h.kit.dyn.f[11] - dt);
        if (h.kit.dyn.f[11] > 0 and g.aliveUnit(e) != null) {
            const st = g.w.get(e, .stats).?.*;
            applyMistStealth(g, e, h, st);
        } else {
            h.kit.dyn.f[11] = 0;
            clearMistStealth(g, e, h);
        }
    }
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const g = ctx.g;
    const e = ctx.e;
    const tp = ctx.tp;
    const vel = ctx.vel;
    const dist = ctx.dist;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (ctx.slot) {
        0 => if (dist <= ctx.a.range * 0.92 or my_hp.hp < my_hp.max * 0.75) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.15)) } });
            return true;
        },
        1 => if (dist <= ctx.a.range * 0.90) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp.add(vel.mul(0.25)) } });
            return true;
        },
        2 => if (dist < ctx.st.range + 150.0 and my_hp.hp < my_hp.max * 0.65) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = ctx.p } });
            return true;
        },
        3 => if (dist <= 3000.0 and (ctx.ehp.hp < ctx.ehp.max * 0.65 or my_hp.hp < my_hp.max * 0.50)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp.add(vel.mul(0.3)) } });
            return true;
        },
        else => {},
    }
    return false;
}

test "senna passive mist scales AD, range, crit, and excess crit lifesteal" {
    const g = try c.testDuel(.senna);
    defer g.destroy();
    const e = g.player;
    const h = g.w.get(e, .hero).?;

    c.runSim(g, 0.05);
    const base_ad = g.w.get(e, .stats).?.ad;
    try std.testing.expectEqual(@as(f32, 0), extraRange(h));

    h.kit.dyn.perm_u = 40;
    c.runSim(g, 0.05);
    const st40 = g.w.get(e, .stats).?;
    try std.testing.expect(st40.ad >= base_ad + 29.9);
    try std.testing.expectEqual(@as(f32, 40), extraRange(h));
    try std.testing.expect(st40.crit >= 0.199);

    h.kit.dyn.perm_u = 220;
    c.runSim(g, 0.05);
    const st220 = g.w.get(e, .stats).?;
    try std.testing.expect(st220.crit <= 1.001);
    try std.testing.expect(st220.lifesteal > 0.03);
}

test "senna Q damages/slows enemy and heals ally in beam" {
    const g = try c.testDuel(.senna);
    defer g.destroy();
    const e = g.player;
    const ally = g.heroes[0][1];
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(ally, .{ .x = 6700, .y = 7000 });
    g.teleport(foe, .{ .x = 7000, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    const h = g.w.get(e, .hero).?;
    h.mp = g.w.get(e, .stats).?.mp;

    const ally_hp = g.w.get(ally, .health).?;
    ally_hp.hp = @max(50.0, ally_hp.max - 300.0);
    const before_ally = ally_hp.hp;
    const before_foe = g.w.get(foe, .health).?.hp;

    g.command(e, .{ .cast = .{ .slot = 0, .at = .{ .x = 7000, .y = 7000 } } });
    c.runSim(g, 0.2);
    try std.testing.expectEqual(before_foe, g.w.get(foe, .health).?.hp);
    c.runSim(g, 0.3);
    try std.testing.expect(ally_hp.hp > before_ally);
    try std.testing.expect(g.w.get(foe, .health).?.hp < before_foe);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
}

test "senna W damages on hit and roots AoE after delay" {
    const g = try c.testDuel(.senna);
    defer g.destroy();
    const e = g.player;
    const foe = g.heroes[1][0];
    const foe2 = g.heroes[1][1];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6850, .y = 7000 });
    g.teleport(foe2, .{ .x = 6950, .y = 7100 });
    g.tick();
    c.runSim(g, 0.05);
    const h = g.w.get(e, .hero).?;
    h.mp = g.w.get(e, .stats).?.mp;

    const before_hp = g.w.get(foe, .health).?.hp;
    g.command(e, .{ .cast = .{ .slot = 1, .at = .{ .x = 6850, .y = 7000 } } });
    c.runSim(g, 0.7);
    try std.testing.expect(g.w.get(foe, .health).?.hp < before_hp);
    try std.testing.expect(!g.w.get(foe, .buffs).?.has(.root));

    c.runSim(g, 1.2);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.root));
    try std.testing.expect(g.w.get(foe2, .buffs).?.has(.root));
}

test "senna E grants camouflage, MS, and spawns mist ground field" {
    const g = try c.testDuel(.senna);
    defer g.destroy();
    const e = g.player;
    const ally = g.heroes[0][1];
    g.teleport(ally, .{ .x = 6550, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    const h = g.w.get(e, .hero).?;
    h.mp = g.w.get(e, .stats).?.mp;

    const base_ms = g.w.get(e, .stats).?.ms;
    g.command(e, .{ .cast = .{ .slot = 2, .at = c.posOf(g, e) } });
    c.runSim(g, 0.35);
    try std.testing.expectEqual(comp.Stealth.camouflage, g.w.get(e, .unit).?.stealth);
    try std.testing.expectEqual(comp.Stealth.camouflage, g.w.get(ally, .unit).?.stealth);
    try std.testing.expect(g.w.get(e, .stats).?.ms > base_ms);
    var has_field = false;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.owner.eql(e) and f.left > 0) {
            has_field = true;
            break;
        }
    }
    try std.testing.expect(has_field);
}

test "senna R global beam damages/reveals enemies and shields allies after windup" {
    const g = try c.testDuel(.senna);
    defer g.destroy();
    const e = g.player;
    const ally = g.heroes[0][1];
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(ally, .{ .x = 8500, .y = 7000 });
    g.teleport(foe, .{ .x = 10000, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    const h = g.w.get(e, .hero).?;
    h.mp = g.w.get(e, .stats).?.mp;

    const before_foe = g.w.get(foe, .health).?.hp;
    g.command(e, .{ .cast = .{ .slot = 3, .at = .{ .x = 10000, .y = 7000 } } });
    c.runSim(g, 0.5);
    try std.testing.expectEqual(before_foe, g.w.get(foe, .health).?.hp);
    c.runSim(g, 0.4);
    try std.testing.expect(g.w.get(ally, .health).?.shield > 0);
    try std.testing.expect(g.w.get(foe, .health).?.hp < before_foe);
    try std.testing.expect(g.w.get(foe, .unit).?.reveal > 0);
}
