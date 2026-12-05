//! Milio (The Gentle Flame) — clean-room hero kit implementation.
const std = @import("std");
const c = @import("common.zig");

const q_speed: f32 = 1400;
const q_range: f32 = 1200;
const q_width: f32 = 85;
const q_knockback: f32 = 300;
const q_knockup_dur: f32 = 0.35;

const w_range: f32 = 600;
const w_dur: f32 = 4.0;
const e_range: f32 = 600;
const e_dur: f32 = 3.0;
const r_range: f32 = 1500;
const r_dur: f32 = 4.0;

const passive_ap_ratio: f32 = 0.15;
const passive_dur: f32 = 5.0;
const passive_max_stacks: u8 = 3;

const cc_kinds = [_]c.comp.BuffKind{
    .slow,
    .root,
    .grounded,
    .silence,
    .disarm,
    .blind,
    .stun,
    .knockup,
    .fear,
    .charm,
    .taunt,
    .suppress,
    .polymorph,
};

pub const def: c.data.HeroDef = .{
    .name = "米利奥",
    .title = "温煦之焰",
    .role = "辅助",
    .lore = "以温和之焰守护同伴、击退强敌的远程软辅。",
    .passive = .{ "火焰同行", "普攻与技能命中敌人积攒火焰之力，使普攻与技能附带额外 15% AP 魔法伤害。" },
    .base = .{
        .hp = 560,
        .mp = 380,
        .hp_regen = 5.0,
        .mp_regen = 11.5,
        .ad = 48,
        .armor = 26,
        .mr = 30,
        .attack_speed = 0.625,
        .ms = 330,
        .range = 550,
    },
    .per = .{
        .hp = 88,
        .mp = 45,
        .hp_regen = 0.55,
        .mp_regen = 0.45,
        .ad = 3.0,
        .armor = 4.2,
        .mr = 1.3,
        .as_pct = 0.02,
    },
    .projectile_speed = 1500,
    .abilities = .{
        .{
            .name = "超级巨焰",
            .desc = "发射大火球对路径上敌人造成魔法伤害并击退 300 码，打断敌方技能。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 12,
            .cd_per = 1,
            .mana = 80,
            .dmg = 70,
            .dmg_per = 45,
            .ap = 0.50,
            .dtype = .magic,
            .range = q_range,
            .radius = q_width,
            .speed = q_speed,
            .pierce = true,
            .push = q_knockback,
            .cc = .knockup,
            .cc_dur = q_knockup_dur,
            .windup = 0.25,
            .recover = 0.15,
        },
        .{
            .name = "温暖之手",
            .desc = "为一名友军提供护盾并提升攻速，持续 4 秒。",
            .kind = .special,
            .style = .buff_shield,
            .cd = 18,
            .cd_per = 1.5,
            .mana = 80,
            .range = w_range,
            .shield = 90,
            .shield_per = 40,
            .ap = 0.60,
            .buff_dur = w_dur,
            .windup = 0.15,
            .recover = 0.10,
        },
        .{
            .name = "加油！",
            .desc = "为一名友军提供移速加成与治疗，持续 3 秒。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 14,
            .cd_per = 1,
            .mana = 50,
            .range = e_range,
            .buff_dur = e_dur,
            .windup = 0.12,
            .recover = 0.10,
        },
        .{
            .name = "超级大团盾",
            .desc = "为 1500 范围内所有友军提供巨额护盾并净化控制效果。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 140,
            .cd_per = 20,
            .mana = 100,
            .range = r_range,
            .radius = r_range,
            .shield = 200,
            .shield_per = 100,
            .ap = 0.80,
            .buff_dur = r_dur,
            .windup = 0.20,
            .recover = 0.15,
        },
    },
    .skill_order = .{ 2, 1, 0 },
    .build = &.{ .dorans_ring, .ionian_boots, .rylais, .liandrys, .zhonyas, .rabadons },
};

fn findAllyHero(g: *c.Game, src: c.Entity, cursor: c.Vec2, range: f32) c.Entity {
    const my_team = c.teamOf(g, src);
    const my_pos = c.posOf(g, src);
    var best: c.Entity = src;
    var best_d: f32 = my_pos.dist(cursor);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != my_team or u.kind != .hero) continue;
        if (c.kits.realmIsolated(g, src, r.e)) continue;
        const p = r.get(.pos).p;
        if (p.dist(my_pos) > range + u.radius) continue;
        const d = p.dist(cursor);
        if (d < best_d) {
            best_d = d;
            best = r.e;
        }
    }
    return best;
}

fn findLowestAllyHero(g: *c.Game, src: c.Entity, range: f32) c.Entity {
    const my_team = c.teamOf(g, src);
    const my_pos = c.posOf(g, src);
    var best: c.Entity = src;
    var best_frac: f32 = 2.0;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != my_team or u.kind != .hero) continue;
        if (c.kits.realmIsolated(g, src, r.e)) continue;
        if (r.get(.pos).p.dist(my_pos) > range + u.radius) continue;
        const hp = r.get(.health);
        const frac = hp.hp / @max(1.0, hp.max);
        if (frac < best_frac) {
            best_frac = frac;
            best = r.e;
        }
    }
    return best;
}

fn cleanseUnit(b: *c.comp.Buffs) void {
    for (cc_kinds) |k| b.remove(k);
}

pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    if (h.kit.dyn.u[2] > 0) h.kit.dyn.u[2] -= 1;
    if (h.kit.dyn.u[0] > 0) {
        if (g.w.get(e, .buffs)) |b| {
            if (!b.has(.empower)) h.kit.dyn.u[0] = 0;
        }
    }
}

pub fn empoweredAttack(g: *const c.Game, e: c.Entity, h: *const c.comp.Hero) bool {
    _ = g;
    _ = e;
    return h.kit.dyn.u[0] > 0;
}

pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    _ = target;
    if (h.kit.dyn.u[0] == 0) return .{};
    const st = g.w.get(e, .stats) orelse return .{};
    return .{
        .magic_bonus = st.ap * passive_ap_ratio,
        .hit_style = .bolt_magic,
    };
}

pub fn onDamageDealt(
    g: *c.Game,
    src: c.Entity,
    dst: c.Entity,
    h: *c.comp.Hero,
    tu: *const c.comp.Unit,
    dealt: f32,
    flags: c.comp.DamageFlags,
) void {
    if (flags.proc or dealt <= 0) return;
    if (!flags.basic and !flags.ability) return;

    // Q knockback and cast/channel interrupt.
    if (flags.ability and h.kit.dyn.u[2] > 0 and !tu.kind.structure()) {
        c.effect.displaceUnit(g, dst, c.posOf(g, src), q_knockback);
        _ = c.effect.applyCc(g, src, dst, .knockup, q_knockup_dur, 0);
        if (g.w.get(dst, .hero)) |dh| {
            dh.cast = .{};
            dh.kit.dyn.channel.active = false;
        }
    }

    // Passive Firesmith bonus damage on abilities when already charged.
    if (flags.ability and h.kit.dyn.u[0] > 0) {
        if (g.w.get(src, .stats)) |st| {
            const bonus = st.ap * passive_ap_ratio;
            if (bonus > 0) {
                g.hit(.{
                    .src = src,
                    .dst = dst,
                    .amount = bonus,
                    .dtype = .magic,
                    .flags = .{ .ability = true, .proc = true },
                    .style = .ult_burst,
                });
            }
        }
    }

    // Stack / refresh Firesmith flame power.
    h.kit.dyn.u[0] = @min(passive_max_stacks, h.kit.dyn.u[0] + 1);
    if (g.w.get(src, .buffs)) |b| {
        b.add(.{
            .kind = .empower,
            .value = @floatFromInt(h.kit.dyn.u[0]),
            .time = passive_dur,
            .src = src,
        });
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const r_idx = c.rankIdx(ctx.spell.rank, 5);
    switch (ctx.spell.origin_slot) {
        0 => {
            const p = c.posOf(g, e);
            const u = g.w.get(e, .unit);
            const rad: f32 = if (u) |unit| unit.radius else 0;
            const dir = c.dirTo(p, ctx.cursor);
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = if (u) |unit| unit.team else 255,
                .start = p.add(dir.mul(rad)),
                .dir = dir,
                .speed = q_speed,
                .range = q_range,
                .width = q_width,
                .dmg = ctx.dmg,
                .dtype = .magic,
                .pierce = true,
                .ability = ctx.spell.def,
                .color = ctx.spell.def.color,
            });
            const window_ticks: f32 = @ceil(1.2 / c.dt);
            h.kit.dyn.u[2] = @intFromFloat(@min(255.0, window_ticks));
        },
        1 => {
            const ally = findAllyHero(g, e, ctx.cursor, w_range);
            const shield_amt = 90.0 + 40.0 * @as(f32, @floatFromInt(r_idx)) + 0.60 * ctx.stats.ap;
            const as_bonus = 0.25 + 0.05 * @as(f32, @floatFromInt(r_idx));
            c.effect.shieldUnit(g, ally, shield_amt, w_dur);
            if (g.w.get(ally, .buffs)) |b| {
                for (&b.list) |*x| {
                    if (x.kind == .stats and x.src.eql(e) and x.stats.as_pct > 0) x.* = .{};
                }
                b.settle();
                b.add(.{
                    .kind = .stats,
                    .time = w_dur,
                    .stats = .{ .as_pct = as_bonus },
                    .src = e,
                });
            }
            g.fx(c.posOf(g, ally), .{ .kind = .ring, .dur = 0.5, .radius = 110, .color = ctx.spell.def.color });
        },
        2 => {
            const ally = findAllyHero(g, e, ctx.cursor, e_range);
            const heal_amt = 50.0 + 20.0 * @as(f32, @floatFromInt(r_idx)) + 0.40 * ctx.stats.ap;
            const ms_bonus = 0.30 + 0.05 * @as(f32, @floatFromInt(r_idx));
            _ = c.effect.healUnit(g, e, ally, heal_amt);
            if (g.w.get(ally, .buffs)) |b| {
                b.add(.{
                    .kind = .ms,
                    .value = ms_bonus,
                    .time = e_dur,
                    .src = e,
                });
            }
            g.fx(c.posOf(g, ally), .{ .kind = .ring, .dur = 0.45, .radius = 100, .color = ctx.spell.def.color });
        },
        3 => {
            const r_ult = c.rankIdx(ctx.spell.rank, 3);
            const shield_amt = 200.0 + 100.0 * @as(f32, @floatFromInt(r_ult)) + 0.80 * ctx.stats.ap;
            const my_team = c.teamOf(g, e);
            const my_pos = c.posOf(g, e);
            var q = g.w.query(&.{ .unit, .pos, .health });
            while (q.next()) |r| {
                const u = r.get(.unit);
                if (!u.alive or u.team != my_team or u.kind.structure()) continue;
                if (c.kits.realmIsolated(g, e, r.e)) continue;
                if (r.get(.pos).p.dist(my_pos) > r_range + u.radius) continue;
                c.effect.shieldUnit(g, r.e, shield_amt, r_dur);
                if (g.w.get(r.e, .buffs)) |b| cleanseUnit(b);
                g.fx(r.get(.pos).p, .{ .kind = .ring, .dur = 0.55, .radius = 130, .color = ctx.spell.def.color });
            }
        },
        else => {},
    }
}

pub fn aiCombo(
    g: *c.Game,
    e: c.Entity,
    h: *c.comp.Hero,
    st: *c.data.Stats,
    p: c.Vec2,
    slot: u8,
    a: *const c.data.Ability,
    tp: c.Vec2,
    vel: c.Vec2,
    dist: f32,
    ehp: *const c.comp.Health,
) bool {
    _ = h;
    _ = st;
    _ = a;
    _ = ehp;
    switch (slot) {
        0 => if (dist <= q_range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.22)) } });
            return true;
        },
        1 => {
            const ally = findLowestAllyHero(g, e, w_range);
            const ahp = g.w.get(ally, .health) orelse return false;
            if (dist <= 750 or ahp.hp < ahp.max * 0.85) {
                g.command(e, .{ .cast = .{ .slot = 1, .at = c.posOf(g, ally) } });
                return true;
            }
        },
        2 => {
            const ally = findLowestAllyHero(g, e, e_range);
            const ahp = g.w.get(ally, .health) orelse return false;
            if (ahp.hp < ahp.max * 0.85 or dist <= 800) {
                g.command(e, .{ .cast = .{ .slot = 2, .at = c.posOf(g, ally) } });
                return true;
            }
        },
        3 => {
            const ally = findLowestAllyHero(g, e, r_range);
            const ahp = g.w.get(ally, .health) orelse return false;
            const my_hp = g.w.get(e, .health) orelse return false;
            if (dist <= 950 and (ahp.hp < ahp.max * 0.65 or my_hp.hp < my_hp.max * 0.65)) {
                g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
                return true;
            }
        },
        else => {},
    }
    return false;
}

test "milio Q damages, knocks back, and interrupts enemy cast" {
    const g = try c.testDuel(.milio);
    defer g.destroy();

    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    g.w.get(g.player, .hero).?.mp = g.w.get(g.player, .stats).?.mp;
    g.w.get(foe, .hero).?.mp = g.w.get(foe, .stats).?.mp;
    const foe_hp_before = g.w.get(foe, .health).?.hp;
    const foe_x_before = c.posOf(g, foe).x;

    // Simulate enemy winding up an ability cast to verify Q interrupts.
    g.w.get(foe, .hero).?.cast = .{ .slot = 0, .t = 1.0, .at = .{ .x = 6400, .y = 7000 } };

    g.command(g.player, .{ .cast = .{ .slot = 0, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.8);
    g.command(g.player, .stop);

    const foe_hp_after = g.w.get(foe, .health).?.hp;
    const foe_x_after = c.posOf(g, foe).x;
    try std.testing.expect(foe_hp_after < foe_hp_before);
    try std.testing.expect(foe_x_after > foe_x_before + 150);
    try std.testing.expectEqual(@as(u8, 255), g.w.get(foe, .hero).?.cast.slot);
}

test "milio W shields and grants attack speed; E heals and boosts movespeed" {
    const g = try c.testDuel(.milio);
    defer g.destroy();

    g.giveGold(g.player, 5000, null);
    g.command(g.player, .{ .buy = .rabadons });
    c.runSim(g, 0.05);

    const h = g.w.get(g.player, .hero).?;
    h.mp = g.w.get(g.player, .stats).?.mp;
    const base_as = g.w.get(g.player, .stats).?.as_pct;
    const base_ms = g.w.get(g.player, .stats).?.ms;

    // Cast W on self
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = c.posOf(g, g.player) } });
    c.runSim(g, 0.35);
    try std.testing.expect(g.w.get(g.player, .health).?.shield > 250);
    try std.testing.expect(g.w.get(g.player, .stats).?.as_pct > base_as + 0.40);

    // Damage self and cast E on self
    const hp = g.w.get(g.player, .health).?;
    hp.hp = hp.max * 0.5;
    const hp_before = hp.hp;
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = c.posOf(g, g.player) } });
    c.runSim(g, 0.35);
    try std.testing.expect(g.w.get(g.player, .health).?.hp > hp_before + 100);
    try std.testing.expect(g.w.get(g.player, .stats).?.ms > base_ms * 1.35);
}

test "milio R shields and cleanses CC and passive empowers attacks with AP" {
    const g = try c.testDuel(.milio);
    defer g.destroy();

    const foe = g.heroes[1][0];
    const ally = g.heroes[0][1];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.teleport(ally, .{ .x = 6600, .y = 7000 });
    g.tick();

    g.giveGold(g.player, 5000, null);
    g.command(g.player, .{ .buy = .rabadons });
    c.runSim(g, 0.05);

    g.w.get(g.player, .hero).?.mp = g.w.get(g.player, .stats).?.mp;
    // Apply root/slow to Milio and stun to ally, then cast R.
    _ = c.effect.applyCc(g, foe, g.player, .root, 3.0, 0);
    _ = c.effect.applyCc(g, foe, g.player, .slow, 3.0, 0.5);
    _ = c.effect.applyCc(g, foe, ally, .stun, 3.0, 0);
    try std.testing.expect(g.w.get(g.player, .buffs).?.has(.root));
    try std.testing.expect(g.w.get(ally, .buffs).?.has(.stun));

    g.command(g.player, .{ .cast = .{ .slot = 3, .at = c.posOf(g, g.player) } });
    c.runSim(g, 0.45);
    try std.testing.expect(!g.w.get(g.player, .buffs).?.has(.root));
    try std.testing.expect(!g.w.get(g.player, .buffs).?.has(.slow));
    try std.testing.expect(!g.w.get(ally, .buffs).?.has(.stun));
    try std.testing.expect(g.w.get(g.player, .health).?.shield > 400);
    try std.testing.expect(g.w.get(ally, .health).?.shield > 400);

    // Trigger Firesmith via Q hit, then verify empoweredAttack becomes active.
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.7);
    g.command(g.player, .stop);
    const h = g.w.get(g.player, .hero).?;
    try std.testing.expect(empoweredAttack(g, g.player, h));
    const mod = modifyBasicAttack(g, g.player, h, foe);
    try std.testing.expect(mod.magic_bonus > 10);
}
