//! Renekton (雷克顿) — melee AD bruiser with Fury empowerment, AoE sustain Q, shield-breaking stun W, double dash E, and Dominus R.
const c = @import("common.zig");
const std = c.std;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const data = c.data;
const comp = c.comp;

pub const def: data.HeroDef = .{
    .name = "雷克顿",
    .title = "沙漠巨鳄",
    .role = "近战 · 物理战士",
    .lore = "黄沙掩不住昔日飞升者的怒火，巨刃所向，血肉与护盾皆碎。",
    .passive = .{ "怒之领域", "普攻与技能命中积攒怒气（上限100，半血以下翻倍）；50怒气以上施放基础技能消耗50怒气获得强化" },
    .base = .{
        .hp = 660,
        .mp = 100,
        .hp_regen = 1.6,
        .mp_regen = 0,
        .ad = 69,
        .armor = 35,
        .mr = 32,
        .attack_speed = 0.665,
        .ms = 345,
        .range = 150,
    },
    .per = .{
        .hp = 111,
        .mp = 0,
        .hp_regen = 0.15,
        .mp_regen = 0,
        .ad = 4.15,
        .armor = 5.2,
        .mr = 2.05,
        .as_pct = 0.0275,
    },
    .projectile_speed = 0,
    .visual_base = .grit,
    .resource = .fury,
    .abilities = .{
        .{
            .name = "冷酷猎杀",
            .desc = "挥动巨刃造成范围物理伤害并回复生命；50+怒气强化伤害、范围与治疗量",
            .kind = .special,
            .style = .arc_slash,
            .cd = 7,
            .cd_per = 0,
            .mana = 0,
            .dmg = 65,
            .dmg_per = 30,
            .ad = 0.60,
            .dtype = .physical,
            .range = 325,
            .radius = 325,
            .windup = 0.12,
            .recover = 0.16,
        },
        .{
            .name = "残暴猛击",
            .desc = "重置普攻并打击两次且眩晕0.25秒；50+怒气改为三次打击、碎盾并眩晕0.75秒",
            .kind = .special,
            .style = .buff_haste,
            .cd = 16,
            .cd_per = 2,
            .mana = 0,
            .dmg = 120,
            .dmg_per = 40,
            .ad = 1.50,
            .dtype = .physical,
            .range = 300,
            .radius = 300,
            .windup = 0,
            .recover = 0,
            .cc = .stun,
            .cc_amt = 1,
            .cc_dur = 0.25,
        },
        .{
            .name = "横冲直撞",
            .desc = "向前冲刺，命中敌人可在6秒内再次冲刺；50+怒气强化二段伤害并削减目标25%护甲4秒",
            .kind = .special,
            .style = .dash_strike,
            .cd = 16,
            .cd_per = 1.5,
            .mana = 0,
            .dmg = 50,
            .dmg_per = 20,
            .ad = 0.90,
            .dtype = .physical,
            .range = 450,
            .radius = 90,
            .speed = 1450,
            .windup = 0,
            .recover = 0.10,
        },
        .{
            .name = "统治",
            .desc = "化身黑暗能量形态12秒，获额外最大生命、立即怒气及每秒怒气与范围魔法伤害",
            .kind = .special,
            .style = .ult_burst,
            .cd = 120,
            .cd_per = 20,
            .mana = 0,
            .dmg = 40,
            .dmg_per = 40,
            .ap = 0.10,
            .dtype = .magic,
            .range = 325,
            .radius = 325,
            .windup = 0.25,
            .recover = 0.10,
        },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .boots, .eclipse, .steelcaps, .black_cleaver, .sundered_sky, .steraks_gage, .deaths_dance },
};

const fury_cap: f32 = 100.0;
const fury_cost: f32 = 50.0;
const q_radius: f32 = 325.0;
const q_emp_radius: f32 = 375.0;
const w_prime_dur: f32 = 4.0;
const w_extra_range: f32 = 50.0;
const e_range: f32 = 450.0;
const e_speed: f32 = 1450.0;
const e_width: f32 = 90.0;
const e_recast_win: f32 = 6.0;
const e_shred_frac: f32 = 0.25;
const e_shred_dur: f32 = 4.0;
const r_dur: f32 = 12.0;
const r_radius: f32 = 325.0;
const r_tick_interval: f32 = 0.5;
const r_cast_fury: f32 = 20.0;

const q_base_dmg = [5]f32{ 65, 95, 125, 155, 185 };
const q_emp_dmg = [5]f32{ 95, 135, 175, 215, 255 };
const q_minion_heal = [5]f32{ 2.5, 4.0, 5.5, 7.0, 8.5 };
const q_emp_minion_heal = [5]f32{ 7.0, 10.0, 13.0, 16.0, 19.0 };
const w_base_dmg = [5]f32{ 120, 160, 200, 240, 280 };
const w_emp_dmg = [5]f32{ 180, 240, 300, 360, 420 };
const e_base_dmg = [5]f32{ 50, 70, 90, 110, 130 };
const e_emp_dmg = [5]f32{ 70, 95, 120, 145, 170 };
const r_bonus_hp = [3]f32{ 250, 450, 650 };
const r_magic_dps = [3]f32{ 40, 80, 120 };
const r_fury_ps = [3]f32{ 5, 10, 15 };

// dyn.u[0]: 0 until first tick initializes fury to 0
// dyn.u[1]: active R rank (1..3)
// dyn.u[2]: 1 while R Dominus is active (gates dark shadow orb signature VFX)
// dyn.f[1]: W primed timer
// dyn.f[2]: R active timer
// dyn.f[3]: R damage tick accumulator

fn gainFury(g: *const Game, e: Entity, h: *comp.Hero, base_amt: f32) void {
    if (base_amt <= 0) return;
    var amt = base_amt;
    if (g.w.get(e, .health)) |hp| {
        if (hp.hp < hp.max * 0.5) amt *= 2.0;
    }
    h.mp = @min(fury_cap, h.mp + amt);
}

fn isMinion(kind: data.UnitKind) bool {
    return kind == .melee or kind == .ranged or kind == .siege;
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[0] == 0) {
        d.u[0] = 1;
        h.mp = 0;
    }

    if (d.f[1] > 0) d.f[1] = @max(0, d.f[1] - c.dt);
    _ = d.recast.tick(c.dt);

    if (d.f[2] > 0) {
        d.f[2] = @max(0, d.f[2] - c.dt);
        const ri = c.rankIdx(@max(1, d.u[1]), 3);
        h.mp = @min(fury_cap, h.mp + r_fury_ps[ri] * c.dt);
        d.f[3] += c.dt;
        if (d.f[3] >= r_tick_interval) {
            d.f[3] -= r_tick_interval;
            const st = g.w.get(e, .stats).?.*;
            const tick_dmg = (r_magic_dps[ri] + 0.10 * st.ap) * r_tick_interval;
            const p = c.posOf(g, e);
            const r_def = &data.hero(h.kind).abilities[3];
            _ = c.circleHit(g, e, p, r_radius, r_def, tick_dmg, .none, 0, 0, .{});
        }
        if (d.f[2] <= 0) {
            d.u[1] = 0;
            d.u[2] = 0;
            d.f[3] = 0;
            g.fields.clearSlot(g, e, 3);
        }
    }
}

pub fn castVariant(h: *const comp.Hero, slot: u8) u8 {
    return switch (slot) {
        0 => if (h.mp >= fury_cost) 1 else 0,
        2 => if (c.dynConst(h).recast.active() and h.mp >= fury_cost) 1 else 0,
        else => 0,
    };
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[2] > 0 and d.u[1] > 0) {
        s.hp += r_bonus_hp[c.rankIdx(d.u[1], 3)];
    }
}

pub fn extraRange(h: *const comp.Hero) f32 {
    return if (c.dynConst(h).f[1] > 0) w_extra_range else 0;
}

pub fn empoweredAttack(_: *const Game, _: Entity, h: *const comp.Hero) bool {
    return c.dynConst(h).f[1] > 0;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    if (c.dynConst(h).f[1] <= 0) return .{};
    const tu = g.w.get(target, .unit) orelse return .{};
    if (tu.kind.structure()) return .{};
    const st = g.w.get(e, .stats).?.*;
    const ri = c.rankIdx(@max(1, h.rank[1]), 5);
    const emp = h.mp >= fury_cost;
    const total = if (emp) w_emp_dmg[ri] + 2.25 * st.ad else w_base_dmg[ri] + 1.50 * st.ad;
    return .{
        .extra_phys = @max(0.0, total - st.ad),
        .hit_style = .buff_haste,
        .instant = true,
        .vfx_slot = 1,
        .vfx_variant = if (emp) 1 else 0,
    };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const tu = g.w.get(target, .unit) orelse return;
    const d = c.dyn(h);

    if (d.f[1] > 0 and !tu.kind.structure()) {
        d.f[1] = 0;
        const emp = h.mp >= fury_cost;
        if (emp) {
            h.mp -= fury_cost;
            if (g.w.get(target, .buffs)) |tb| tb.remove(.shield);
            if (g.w.get(target, .health)) |thp| thp.shield = 0;
            _ = c.effect.applyCc(g, e, target, .stun, 0.75, 1);
        } else {
            _ = c.effect.applyCc(g, e, target, .stun, 0.25, 1);
            gainFury(g, e, h, if (tu.kind == .hero) 10.0 else 5.0);
        }
        return;
    }

    if (!tu.kind.structure()) {
        gainFury(g, e, h, 5.0);
    }
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    if (slot != 2) return false;
    const d = c.dyn(h);
    if (!d.recast.active()) return false;
    const b = g.w.get(e, .buffs) orelse return false;
    const m = g.w.get(e, .mover) orelse return false;
    if (c.effect.blocksCast(b) or c.effect.blocksDash(b)) return false;
    if (h.cast_lock > 0 or m.dash_t > 0) return false;

    const pos = g.w.get(e, .pos) orelse return false;
    const st = g.w.get(e, .stats).?.*;
    const a = &data.hero(h.kind).abilities[2];
    const ri = c.rankIdx(@max(1, h.rank[2]), 5);

    _ = d.recast.advance(0);
    const emp = h.mp >= fury_cost;
    if (emp) h.mp -= fury_cost;

    const e2_dmg = if (emp) e_emp_dmg[ri] + 1.35 * st.ad else e_base_dmg[ri] + 0.90 * st.ad;
    const start = pos.p;
    if (c.effect.dashUnit(g, e, .{ .cursor = cursor, .range = e_range, .speed = e_speed, .wall_mode = .cross_if_landable })) {
        const end = start.add(m.dash_vel.mul(m.dash_t));
        const delta = end.sub(start);
        const targets = c.effect.queryRect(g, e, c.teamOf(g, e), start, delta.angle(), delta.len(), e_width, .{});
        var fury_gain: f32 = 0;
        for (targets.slice()) |dst| {
            if (emp) {
                if (g.w.get(dst, .stats)) |dst_st| {
                    if (g.w.get(dst, .buffs)) |db| {
                        db.add(.{ .kind = .stats, .stats = .{ .armor = -dst_st.armor * e_shred_frac }, .time = e_shred_dur, .src = e });
                    }
                }
            } else {
                const tu = g.w.get(dst, .unit);
                fury_gain += if (tu != null and tu.?.kind == .hero) 5.0 else 2.0;
            }
            g.hit(.{ .src = e, .dst = dst, .amount = e2_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = a.style, .variant = if (emp) 1 else 0 });
        }
        if (!emp and fury_gain > 0) gainFury(g, e, h, @min(30.0, fury_gain));
    }

    pos.face = c.dirTo(pos.p, cursor).angle();
    h.cast_lock = a.recover;
    g.emit(.{ .release = .{ .src = e, .slot = 2, .p = pos.p, .dir = pos.face, .a = a, .variant = if (emp) 1 else 0 } });
    return true;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const pos = g.w.get(e, .pos) orelse return;
    const rank = @max(1, ctx.spell.rank);

    switch (ctx.spell.origin_slot) {
        0 => {
            // Q: Cull the Meek
            const ri = c.rankIdx(rank, 5);
            const emp = h.mp >= fury_cost;
            if (emp) h.mp -= fury_cost;
            const vfx_var: u8 = if (emp) 1 else 0;
            const rad = if (emp) q_emp_radius else q_radius;
            const base_dmg = if (emp) q_emp_dmg[ri] + 0.90 * ctx.stats.ad else q_base_dmg[ri] + 0.60 * ctx.stats.ad;
            const targets = c.effect.queryCircle(g, e, c.teamOf(g, e), pos.p, rad, .{});
            g.emit(.{ .area = .{ .p = pos.p, .dir = pos.face, .radius = rad, .a = ctx.spell.def, .src = e, .variant = vfx_var } });

            var heal_total: f32 = 0;
            var fury_gain: f32 = 0;
            for (targets.slice()) |dst| {
                const tu = g.w.get(dst, .unit) orelse continue;
                const minion = isMinion(tu.kind);
                const dealt_dmg = if (minion) base_dmg * 0.5 else base_dmg;
                g.hit(.{ .src = e, .dst = dst, .amount = dealt_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = ctx.spell.def.style, .variant = vfx_var });

                if (tu.kind == .hero or tu.kind.wild()) {
                    const h_amt = if (emp) q_emp_minion_heal[ri] * 4.0 else q_minion_heal[ri] * 4.0;
                    heal_total += h_amt;
                    if (!emp) fury_gain += if (tu.kind == .hero) 10.0 else 2.5;
                } else if (minion) {
                    heal_total += if (emp) q_emp_minion_heal[ri] else q_minion_heal[ri];
                    if (!emp) fury_gain += 2.5;
                }
            }
            if (heal_total > 0) _ = c.effect.healUnit(g, e, e, heal_total);
            if (!emp and fury_gain > 0) gainFury(g, e, h, @min(30.0, fury_gain));
        },
        1 => {
            // W: Ruthless Predator — primes empowered next attack and resets basic attack CD.
            d.f[1] = w_prime_dur;
            if (g.w.get(e, .attack)) |at| {
                at.cd = 0;
                at.windup = 0;
            }
        },
        2 => {
            // E1: Slice
            const ri = c.rankIdx(rank, 5);
            const e1_dmg = e_base_dmg[ri] + 0.90 * ctx.stats.ad;
            const start = pos.p;
            if (c.effect.dashUnit(g, e, .{ .cursor = ctx.cursor, .range = e_range, .speed = e_speed, .wall_mode = .cross_if_landable })) {
                const m = g.w.get(e, .mover) orelse return;
                const end = start.add(m.dash_vel.mul(m.dash_t));
                const delta = end.sub(start);
                const targets = c.effect.queryRect(g, e, c.teamOf(g, e), start, delta.angle(), delta.len(), e_width, .{});
                var fury_gain: f32 = 0;
                for (targets.slice()) |dst| {
                    const tu = g.w.get(dst, .unit);
                    fury_gain += if (tu != null and tu.?.kind == .hero) 5.0 else 2.0;
                    g.hit(.{ .src = e, .dst = dst, .amount = e1_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = ctx.spell.def.style });
                }
                if (fury_gain > 0) gainFury(g, e, h, @min(30.0, fury_gain));
                if (targets.len > 0) {
                    d.recast.arm(h.cd_max[2], e_recast_win, 2);
                }
            }
        },
        3 => {
            // R: Dominus
            d.u[1] = @min(3, rank);
            d.u[2] = 1;
            d.f[2] = r_dur;
            d.f[3] = r_tick_interval * 0.5;
            gainFury(g, e, h, r_cast_fury);
            g.fields.clearSlot(g, e, 3);
            if (g.fields.spawnGroundZone(e, c.teamOf(g, e), pos.p, r_radius, r_dur, 0, 0, .magic)) |fi| {
                g.fields.list[fi].follow_owner = true;
                g.fields.list[fi].slot = 3;
            }
            g.emit(.{ .area = .{ .p = pos.p, .dir = pos.face, .radius = r_radius, .a = ctx.spell.def, .src = e } });
        },
        else => {},
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    _ = a;
    _ = p;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        3 => if (dist < 450 and (my_hp.hp < my_hp.max * 0.85 or ehp.hp > my_hp.max * 0.30)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
            return true;
        },
        2 => if (c.dynConst(h).recast.active()) {
            if (dist < e_range + 80) {
                g.command(e, .{ .cast = .{ .slot = 2, .at = tp.add(vel.mul(0.1)) } });
                return true;
            }
        } else if (dist > st.range + 40 and dist <= e_range + 80) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            return true;
        },
        1 => if (dist <= st.range + 120) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp } });
            return true;
        },
        0 => if (dist <= q_radius) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
            return true;
        },
        else => {},
    }
    return false;
}

// ----------------------------------------------------------------------- tests

test "renekton passive fury gain and low-hp doubling" {
    const g = try c.testDuel(.renekton);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const spot = c.posOf(g, p);
    g.teleport(foe, spot.add(.{ .x = 120, .y = 0 }));
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    try std.testing.expectEqual(@as(f32, 0), h.mp);

    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.45);
    g.command(p, .stop);
    try std.testing.expect(h.mp >= 4.9 and h.mp <= 5.5);

    // Below 50% HP doubles fury gain on basic attack (+10 instead of +5).
    const hp = g.w.get(p, .health).?;
    hp.hp = hp.max * 0.4;
    h.mp = 0;
    c.runSim(g, 1.5);
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.45);
    g.command(p, .stop);
    try std.testing.expect(h.mp >= 9.9 and h.mp <= 10.5);
}

test "renekton Q damages, heals, and empowers at 50 fury" {
    const g = try c.testDuel(.renekton);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const spot = c.posOf(g, p);
    g.teleport(foe, spot.add(.{ .x = 220, .y = 0 }));
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    const php = g.w.get(p, .health).?;
    const fhp = g.w.get(foe, .health).?;
    php.hp = php.max * 0.6;
    const hp_before = php.hp;
    const foe_before = fhp.hp;

    // Normal Q (0 fury)
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.35);
    try std.testing.expect(fhp.hp < foe_before);
    try std.testing.expect(php.hp > hp_before);
    try std.testing.expect(h.mp >= 9.9);

    // Empowered Q (60 fury -> consumes 50, deals more damage, heals more)
    h.cd[0] = 0;
    h.mp = 60;
    try std.testing.expectEqual(@as(u8, 1), castVariant(h, 0));
    php.hp = php.max * 0.5;
    const hp_before_emp = php.hp;
    const foe_before_emp = fhp.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.35);
    try std.testing.expect(h.mp <= 10.1);
    try std.testing.expect(fhp.hp < foe_before_emp);
    try std.testing.expect(php.hp - hp_before_emp > 45);
}

test "renekton W stuns and empowered W breaks shields" {
    const g = try c.testDuel(.renekton);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const spot = c.posOf(g, p);
    g.teleport(foe, spot.add(.{ .x = 120, .y = 0 }));
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    const fhp = g.w.get(foe, .health).?;
    const fb = g.w.get(foe, .buffs).?;

    // Give foe a huge shield and empower W with 60 fury.
    c.effect.shieldUnit(g, foe, 2000, 5.0);
    try std.testing.expect(fhp.shield > 1500);
    h.mp = 60;

    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, foe) } });
    const w_mod = modifyBasicAttack(g, p, h, foe);
    try std.testing.expect(w_mod.instant);
    try std.testing.expectEqual(@as(u8, 1), w_mod.vfx_slot);
    try std.testing.expectEqual(@as(u8, 1), w_mod.vfx_variant);
    try std.testing.expectEqual(c.data.Style.buff_haste, w_mod.hit_style.?);
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.40);
    g.command(p, .stop);

    try std.testing.expect(h.mp <= 10.1);
    try std.testing.expectEqual(@as(f32, 0), fhp.shield);
    try std.testing.expect(fb.has(.stun));
}

test "renekton E dashes, unlocks recast on hit, and empowered E2 shreds armor" {
    const g = try c.testDuel(.renekton);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const spot = c.posOf(g, p);
    g.teleport(foe, spot.add(.{ .x = 160, .y = 160 }));
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    const armor_before = g.w.get(foe, .stats).?.armor;

    // E1 through foe along mid lane
    g.command(p, .{ .cast = .{ .slot = 2, .at = spot.add(.{ .x = 320, .y = 320 }) } });
    c.runSim(g, 0.45);
    try std.testing.expect(c.dynConst(h).recast.active());
    try std.testing.expect(h.mp >= 4.9);

    // Empowered E2 back through foe
    h.mp = 60;
    g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.45);
    try std.testing.expect(!c.dynConst(h).recast.active());
    try std.testing.expect(h.mp <= 10.1);

    const armor_after = g.w.get(foe, .stats).?.armor;
    try std.testing.expect(armor_after < armor_before * 0.80);
}

test "renekton R grants bonus max HP, fury, and magic aura damage" {
    const g = try c.testDuel(.renekton);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const spot = c.posOf(g, p);
    g.teleport(foe, spot.add(.{ .x = 180, .y = 0 }));
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    const php = g.w.get(p, .health).?;
    const fhp = g.w.get(foe, .health).?;
    const max_before = php.max;
    const foe_before = fhp.hp;

    g.command(p, .{ .cast = .{ .slot = 3, .at = spot } });
    c.runSim(g, 1.2);

    try std.testing.expect(php.max > max_before + 600);
    try std.testing.expect(h.mp > 30);
    try std.testing.expect(fhp.hp < foe_before);

    var saw_r_field = false;
    for (g.fields.list) |fld| {
        if (fld.kind == .ground_zone and fld.owner.eql(p) and fld.slot == 3 and fld.follow_owner and fld.left > 0) {
            saw_r_field = true;
        }
    }
    try std.testing.expect(saw_r_field);
}
