//! Tryndamere (泰达米尔): Fury-based melee crit skirmisher with Battle Fury crit scaling,
//! Bloodlust missing-HP AD & fury heal, Mocking Shout AD/MS debuff, Spinning Slash dash, and Undying Rage.
const std = @import("std");
const c = @import("common.zig");

const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

const max_fury: f32 = 100;
const fury_decay_delay: f32 = 8.0;
const fury_decay_rate: f32 = 5.0;
const w_range: f32 = 850;
const w_duration: f32 = 4.0;
const w_rooster_dur: f32 = 1.8;
const q_glow_ticks: u8 = 27;
const e_range: f32 = 660;
const e_speed: f32 = 1300;
const e_width: f32 = 160;
const r_duration: f32 = 5.0;
const tag_w_debuff: f32 = 3.0;
const tag_w_burst: f32 = 3.5;

pub const def: c.data.HeroDef = .{
    .name = "泰达米尔",
    .title = "蛮族之王",
    .role = "战士 / 刺客",
    .lore = "弗雷尔卓德的蛮族之王，以无尽怒火驱动巨刃，哪怕濒死亦能凭借不朽狂怒屹立战场。",
    .passive = .{ "战斗愤怒", "攻击获得5点怒气（暴击10点），上限100；脱离伤害8秒后每秒流失5点。每点怒气提供0.5%暴击率。" },
    .base = .{
        .hp = 696,
        .mp = 100,
        .hp_regen = 1.7,
        .mp_regen = 0,
        .ad = 66,
        .armor = 33,
        .mr = 32,
        .attack_speed = 0.67,
        .ms = 345,
        .range = 175,
    },
    .per = .{
        .hp = 108,
        .mp = 0,
        .hp_regen = 0.18,
        .mp_regen = 0,
        .ad = 4.0,
        .armor = 4.3,
        .mr = 2.05,
        .as_pct = 0.034,
    },
    .projectile_speed = 0,
    .visual_base = .grit,
    .resource = .fury,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{
        .dorans_blade,
        .ravenous_hydra,
        .berserkers,
        .infinity_edge,
        .bloodthirster,
        .eclipse,
        .deaths_dance,
    },
    .abilities = .{
        .{
            .name = "嗜血",
            .desc = "被动：随已损生命获至多20/35/50/65/80额外AD。主动：消耗全部怒气回复30-70(+30%AP)及额外怒气治疗。",
            .kind = .special,
            .style = .buff_shield,
            .cd = 12,
            .mana = 0,
            .dtype = .physical,
            .range = 0,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "嘲弄",
            .desc = "降低附近850码内敌人20/35/50/65/80攻击力并减速30%-50%，持续4秒。",
            .kind = .special,
            .style = .zone_phys,
            .cd = 14,
            .mana = 0,
            .dtype = .physical,
            .range = 850,
            .radius = 850,
            .windup = 0.25,
            .recover = 0.1,
        },
        .{
            .name = "旋转劈砍",
            .desc = "向目标方向旋转冲刺（可穿墙），对沿途敌人造成80-240(+100%额外AD)物理伤害并获得怒气；暴击减少冷却0.75秒。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 12,
            .cd_per = 1,
            .mana = 0,
            .dtype = .physical,
            .range = 660,
            .radius = 160,
            .speed = 1300,
            .windup = 0,
            .recover = 0.1,
        },
        .{
            .name = "不朽",
            .desc = "5秒内变得不可阻挡且生命值不会低于30/50/70点，同时立即获得50/75/100点怒气。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 120,
            .cd_per = 20,
            .mana = 0,
            .dtype = .physical,
            .range = 0,
            .windup = 0,
            .recover = 0,
        },
    },
};

fn addFury(h: *c.comp.Hero, amount: f32) void {
    const d = c.dyn(h);
    if (d.u[0] == 0) {
        d.u[0] = 1;
        d.f[0] = 0;
    }
    d.f[0] = std.math.clamp(d.f[0] + amount, 0, max_fury);
    h.mp = d.f[0];
}

fn qMaxBonusAd(rank: u8) f32 {
    if (rank == 0) return 0;
    return 20.0 + 15.0 * @as(f32, @floatFromInt(c.rankIdx(rank, 5)));
}

fn rMinHp(rank: u8) f32 {
    return 30.0 + 20.0 * @as(f32, @floatFromInt(c.rankIdx(rank, 3)));
}

fn setUniqueStatDebuff(b: *c.comp.Buffs, src: Entity, tag: f32, stat_delta: c.data.Stats, dur: f32) void {
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.value == tag) {
            x.stats = stat_delta;
            x.time = dur;
            x.dur = 0;
            b.settle();
            return;
        }
    }
    b.add(.{ .kind = .stats, .value = tag, .time = dur, .stats = stat_delta, .src = src });
}

fn alreadyHitE(d: *const c.kits.DynState, dst: Entity) bool {
    const cnt: usize = d.u[1];
    const ent_n = @min(cnt, d.ent.len);
    for (d.ent[0..ent_n]) |he| {
        if (he.eql(dst)) return true;
    }
    if (cnt > d.ent.len) {
        const f_n = @min(cnt - d.ent.len, 4);
        const tag: f32 = @floatFromInt(dst.index + 1);
        for (d.f[7..][0..f_n]) |fv| {
            if (fv == tag) return true;
        }
    }
    return false;
}

fn recordHitE(d: *c.kits.DynState, dst: Entity) void {
    const cnt: usize = d.u[1];
    if (cnt < d.ent.len) {
        d.ent[cnt] = dst;
        d.u[1] += 1;
    } else if (cnt < d.ent.len + 4) {
        d.f[7 + (cnt - d.ent.len)] = @floatFromInt(dst.index + 1);
        d.u[1] += 1;
    }
}

fn sweepE(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const u = g.w.get(e, .unit) orelse return;
    const pos = c.posOf(g, e);
    const dmg = d.f[6];
    const targets = c.effect.queryCircle(g, e, u.team, pos, e_width, .{});
    for (targets.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        if (alreadyHitE(d, dst)) continue;
        recordHitE(d, dst);
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = def.abilities[2].style });
        if (g.w.get(dst, .unit)) |tu| {
            addFury(h, if (tu.kind == .hero) 5.0 else 2.0);
        }
        d.f[1] = 0;
    }
}

fn activateUndyingRage(g: *Game, e: Entity, h: *c.comp.Hero, rank: u8) void {
    const d = c.dyn(h);
    const r = c.rankIdx(rank, 3);
    const min_hp = rMinHp(rank);
    d.f[3] = r_duration;
    d.f[4] = min_hp;
    d.f[1] = 0;
    addFury(h, 50.0 + 25.0 * @as(f32, @floatFromInt(r)));
    if (g.w.get(e, .buffs)) |b| b.add(.{ .kind = .unstoppable, .time = r_duration });
    if (g.w.get(e, .health)) |hp| {
        if (hp.hp < min_hp) hp.hp = min_hp;
    }
    g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = 0, .radius = 220, .a = &def.abilities[3], .src = e } });
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[0] == 0) {
        d.u[0] = 1;
        d.f[0] = 0;
        d.f[1] = 0;
    }

    if (d.f[1] < fury_decay_delay) {
        d.f[1] += c.dt;
    } else if (d.f[0] > 0) {
        d.f[0] = @max(0, d.f[0] - fury_decay_rate * c.dt);
    }
    h.mp = d.f[0];

    if (d.f[5] > 0) {
        sweepE(g, e, h);
        if (g.w.get(e, .mover)) |mv| {
            d.f[5] = if (mv.dash_t > 0) @min(d.f[5] - c.dt, mv.dash_t) else 0;
        } else {
            d.f[5] = 0;
        }
    }
    if (d.f[11] > 0) d.f[11] = @max(0, d.f[11] - c.dt);
    if (d.u[2] > 0) d.u[2] -= 1;

    if (g.w.get(e, .health)) |hp| {
        d.f[2] = if (hp.max > 0) std.math.clamp((hp.max - hp.hp) / hp.max, 0, 1) else 0;
        if (d.f[3] > 0) {
            d.f[3] = @max(0, d.f[3] - c.dt);
            if (d.f[3] > 0 and hp.hp < d.f[4]) hp.hp = d.f[4];
        }
    }
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    const fury = std.math.clamp(d.f[0], 0, max_fury);
    s.crit += fury * 0.005;
    if (h.rank[0] > 0) {
        s.ad += qMaxBonusAd(h.rank[0]) * d.f[2];
    }
}

pub fn manaCost(_: *const c.comp.Hero, _: u8) f32 {
    return 0;
}

pub fn onHurt(g: *Game, e: Entity, h: *c.comp.Hero, max_hp: f32, dealt: f32, _: c.data.DamageType) void {
    _ = dealt;
    const d = c.dyn(h);
    d.f[1] = 0;
    if (g.w.get(e, .health)) |hp| {
        if (d.f[3] > 0 and hp.hp < d.f[4]) hp.hp = d.f[4];
        d.f[2] = if (max_hp > 0) std.math.clamp((max_hp - hp.hp) / max_hp, 0, 1) else 0;
    }
}

pub fn onDamageDealt(_: *Game, _: Entity, _: Entity, h: *c.comp.Hero, _: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    const d = c.dyn(h);
    if (dealt > 0) d.f[1] = 0;
    if (flags.basic and !flags.proc) {
        addFury(h, if (flags.crit) 10.0 else 5.0);
        if (flags.crit and h.cd[2] > 0) {
            h.cd[2] = @max(0, h.cd[2] - 0.75);
        }
    }
}

pub fn intercept(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8, _: Vec2) bool {
    if (slot != 3) return false;
    const b = g.w.get(e, .buffs) orelse return false;
    if (!b.has(.stun) or b.has(.stasis) or !c.abilities.ready(h, 3)) return false;
    const sp = c.spellbook.resolveSlot(h, 3);
    var st = (g.w.get(e, .stats) orelse return false).*;
    st.haste += c.items.extraAbilityHaste(h, 3);
    h.cd[3] = sp.def.cooldown(sp.rank, st);
    h.cd_max[3] = h.cd[3];
    activateUndyingRage(g, e, h, sp.rank);
    c.spellbook.consumeOverrideUse(g, e, h, 3);
    return true;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const d = c.dyn(ctx.h);
    const u = g.w.get(ctx.e, .unit) orelse return;
    const pos = c.posOf(g, ctx.e);

    switch (ctx.spell.origin_slot) {
        0 => {
            const r = c.rankIdx(ctx.spell.rank, 5);
            const rf: f32 = @floatFromInt(r);
            const fury = d.f[0];
            d.f[0] = 0;
            ctx.h.mp = 0;
            const base_heal = 30.0 + 10.0 * rf + 0.30 * ctx.stats.ap;
            const per_fury = 0.50 + 0.45 * rf + 0.012 * ctx.stats.ap;
            _ = c.effect.healUnit(g, ctx.e, ctx.e, base_heal + per_fury * fury);
            d.u[2] = q_glow_ticks;
        },
        1 => {
            const r = c.rankIdx(ctx.spell.rank, 5);
            const rf: f32 = @floatFromInt(r);
            const ad_cut = 20.0 + 15.0 * rf;
            const slow_amt = 0.30 + 0.05 * rf;
            const targets = c.effect.queryCircle(g, ctx.e, u.team, pos, w_range, .{});
            for (targets.slice()) |dst| {
                if (g.w.get(dst, .buffs)) |tb| {
                    setUniqueStatDebuff(tb, ctx.e, tag_w_debuff, .{ .ad = -ad_cut }, w_duration);
                    setUniqueStatDebuff(tb, ctx.e, tag_w_burst, .{}, 0.42);
                }
                _ = c.effect.applyCc(g, ctx.e, dst, .slow, w_duration, slow_amt);
            }
            d.f[11] = w_rooster_dur;
            g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = w_range, .a = ctx.spell.def, .src = ctx.e } });
        },
        2 => {
            const r = c.rankIdx(ctx.spell.rank, 5);
            const rf: f32 = @floatFromInt(r);
            const base_ad = def.base.ad + def.per.ad * @as(f32, @floatFromInt(ctx.h.level - 1));
            const bonus_ad = @max(0, ctx.stats.ad - base_ad);
            const dmg = 80.0 + 40.0 * rf + bonus_ad;
            if (!c.effect.dashUnit(g, ctx.e, .{ .cursor = ctx.cursor, .range = e_range, .speed = e_speed, .wall_mode = .cross_if_landable })) return;
            const m = g.w.get(ctx.e, .mover) orelse return;
            d.f[5] = @max(m.dash_t, c.dt);
            d.f[6] = dmg;
            d.u[1] = 0;
            d.ent = @splat(.none);
            for (7..11) |idx| d.f[idx] = 0;
            d.f[1] = 0;
            sweepE(g, ctx.e, ctx.h);
            if (m.dash_t <= 0) d.f[5] = 0;
        },
        3 => activateUndyingRage(g, ctx.e, ctx.h, ctx.spell.rank),
        else => {},
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *c.comp.Hero, st: *c.data.Stats, _: Vec2, slot: u8, a: *const c.data.Ability, tp: Vec2, vel: Vec2, dist: f32, _: *const c.comp.Health) bool {
    const my_hp = g.w.get(e, .health) orelse return false;
    const d = c.dynConst(h);
    switch (slot) {
        3 => if (dist <= 650 and my_hp.hp < my_hp.max * 0.30) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = tp } });
            return true;
        },
        2 => if (dist > st.range * 0.8 and dist <= a.range + 150) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = tp.add(vel.mul(0.15)) } });
            return true;
        },
        1 => if (dist <= w_range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = tp } });
            return true;
        },
        0 => if ((d.f[3] <= 0 and my_hp.hp < my_hp.max * 0.60 and d.f[0] >= 25) or (d.f[3] > 0 and d.f[3] <= 0.45)) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = tp } });
            return true;
        },
        else => {},
    }
    return false;
}

test "tryndamere passive builds fury on attack, grants crit, and decays after 8s" {
    const g = try c.testDuel(.tryndamere);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const spot = c.posOf(g, p);
    g.teleport(foe, spot.add(.{ .x = 140, .y = 0 }));
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    try std.testing.expectApproxEqAbs(@as(f32, 0), h.mp, 0.01);
    try std.testing.expectApproxEqAbs(@as(f32, 0), g.w.get(p, .stats).?.crit, 0.001);

    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.45);
    g.command(p, .stop);
    c.runSim(g, 0.05);

    try std.testing.expectApproxEqAbs(@as(f32, 5), h.mp, 0.1);
    try std.testing.expectApproxEqAbs(@as(f32, 0.025), g.w.get(p, .stats).?.crit, 0.002);

    c.runSim(g, 9.0);
    try std.testing.expect(h.mp < 4.0);
}

test "tryndamere Q grants missing-HP AD and consumes fury to heal" {
    const g = try c.testDuel(.tryndamere);
    defer g.destroy();

    const p = g.player;
    const hp = g.w.get(p, .health).?;
    const st0 = g.w.get(p, .stats).?.ad;

    hp.hp = hp.max * 0.25;
    c.runSim(g, 0.05);
    try std.testing.expect(g.w.get(p, .stats).?.ad > st0 + 50.0);

    addFury(g.w.get(p, .hero).?, 100);
    const hp_before = hp.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, p) } });
    c.runSim(g, 0.05);

    try std.testing.expectApproxEqAbs(@as(f32, 0), g.w.get(p, .hero).?.mp, 0.01);
    try std.testing.expect(hp.hp > hp_before + 150.0);
}

test "tryndamere W reduces nearby enemy AD and slows" {
    const g = try c.testDuel(.tryndamere);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const spot = c.posOf(g, p);
    g.teleport(foe, spot.add(.{ .x = 400, .y = 0 }));
    g.tick();
    c.runSim(g, 0.05);

    const f_ad0 = g.w.get(foe, .stats).?.ad;
    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.35);

    try std.testing.expectApproxEqAbs(f_ad0 - 80.0, g.w.get(foe, .stats).?.ad, 0.5);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
    try std.testing.expect(c.dynConst(g.w.get(p, .hero).?).f[11] > 1.5);
    c.runSim(g, 2.0);
    try std.testing.expectApproxEqAbs(@as(f32, 0), c.dynConst(g.w.get(p, .hero).?).f[11], 0.01);
}

test "tryndamere E dashes, deals damage, gains fury, and reduces CD on crit" {
    const g = try c.testDuel(.tryndamere);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const spot = c.posOf(g, p);
    g.teleport(foe, spot.add(.{ .x = 300, .y = 0 }));
    g.tick();
    c.runSim(g, 0.05);

    const f_hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = spot.add(.{ .x = 400, .y = 0 }) } });
    c.runSim(g, 0.45);

    try std.testing.expect(c.posOf(g, p).x > spot.x + 250);
    try std.testing.expect(g.w.get(foe, .health).?.hp < f_hp0);
    try std.testing.expectApproxEqAbs(@as(f32, 5), g.w.get(p, .hero).?.mp, 0.1);
    c.runSim(g, 0.15);
    try std.testing.expectApproxEqAbs(@as(f32, 0), c.dynConst(g.w.get(p, .hero).?).f[5], 0.01);

    // Crit CD reduction check: Infinity Edge + 5 Crit Cloaks -> 100% crit.
    const h = g.w.get(p, .hero).?;
    h.gold = 20000;
    g.command(p, .{ .buy = .infinity_edge });
    for (0..5) |_| g.command(p, .{ .buy = .crit_cloak });
    h.cd[2] = 6.0;
    g.teleport(foe, c.posOf(g, p).add(.{ .x = 140, .y = 0 }));
    g.tick();
    c.runSim(g, 0.05);

    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.45);
    g.command(p, .stop);
    try std.testing.expect(h.cd[2] < 4.9);
}

test "tryndamere R grants fury, unstoppable, and prevents death below minimum HP" {
    const g = try c.testDuel(.tryndamere);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    const hp = g.w.get(p, .health).?;
    hp.hp = 200;

    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, p) } });
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    try std.testing.expectApproxEqAbs(@as(f32, 100), h.mp, 0.1);
    try std.testing.expect(g.w.get(p, .buffs).?.has(.unstoppable));
    try std.testing.expect(!c.effect.applyCc(g, foe, p, .stun, 2.0, 0));

    g.hit(.{ .src = foe, .dst = p, .amount = 5000, .dtype = .true_damage });
    c.runSim(g, 0.1);

    try std.testing.expect(g.w.get(p, .unit).?.alive);
    try std.testing.expect(hp.hp >= 70.0);
}
