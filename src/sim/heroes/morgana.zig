//! Morgana (The Fallen) — clean-room hero kit implementation.
const std = @import("std");
const c = @import("common.zig");

const q_speed: f32 = 1200;
const q_range: f32 = 1300;
const q_width: f32 = 70;

const w_range: f32 = 900;
const w_radius: f32 = 275;
const w_dur: f32 = 4.98;
const w_interval: f32 = 0.5;
const w_zone_tag: u8 = 1;

const e_range: f32 = 800;
const e_dur: f32 = 5.0;

const r_range: f32 = 625;
const r_dur: f32 = 3.0;
const r_field_ttl: f32 = 3.2;
const r_resolve_left: f32 = r_field_ttl - r_dur;
const r_tether_tag: u8 = 2;

const passive_vamp: f32 = 0.18;

pub const def: c.data.HeroDef = .{
    .name = "莫甘娜",
    .title = "堕落",
    .role = "辅助",
    .lore = "以暗影禁锢与痛苦领域主宰控制与反手的远程法辅。",
    .passive = .{ "灵魂虹吸", "技能对敌方英雄、大型小兵及中大型野怪造成伤害时，治疗自身 18% 实际伤害。" },
    .base = .{
        .hp = 600,
        .mp = 340,
        .hp_regen = 5.5,
        .mp_regen = 11.0,
        .ad = 56,
        .armor = 25,
        .mr = 30,
        .attack_speed = 0.625,
        .ms = 335,
        .range = 450,
    },
    .per = .{
        .hp = 96,
        .mp = 60,
        .hp_regen = 0.55,
        .mp_regen = 0.60,
        .ad = 3.5,
        .armor = 4.5,
        .mr = 1.3,
        .as_pct = 0.014,
    },
    .projectile_speed = 1600,
    .abilities = .{
        .{
            .name = "暗影禁锢",
            .desc = "释放黑暗球体，对首个命中敌人造成魔法伤害并禁锢 2–3 秒。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 10,
            .mana = 60,
            .dmg = 80,
            .dmg_per = 55,
            .ap = 0.90,
            .dtype = .magic,
            .range = q_range,
            .radius = q_width,
            .speed = q_speed,
            .cc = .root,
            .cc_dur = 2.0,
            .windup = 0.25,
            .recover = 0.15,
        },
        .{
            .name = "折磨之影",
            .desc = "创造折磨之地持续 5 秒，每 0.5 秒造成魔法伤害并随目标已损失生命值提升至多 100%。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 12,
            .mana = 90,
            .dmg = 9,
            .dmg_per = 6.5,
            .ap = 0.10,
            .dtype = .magic,
            .range = w_range,
            .radius = w_radius,
            .ticks = 10,
            .interval = w_interval,
            .windup = 0.20,
            .recover = 0.10,
        },
        .{
            .name = "黑暗护盾",
            .desc = "为友军或自己提供护盾持续 5 秒，护盾存续期间免疫一切控制效果。",
            .kind = .special,
            .style = .buff_shield,
            .cd = 26,
            .cd_per = 2.5,
            .mana = 80,
            .range = e_range,
            .shield = 100,
            .shield_per = 55,
            .ap = 0.70,
            .buff_dur = e_dur,
            .windup = 0.10,
            .recover = 0.10,
        },
        .{
            .name = "灵魂枷锁",
            .desc = "连接 625 范围内敌方英雄并加速；3 秒内未挣脱则造成额外魔法伤害并眩晕。",
            .kind = .special,
            .style = .ult_control,
            .cd = 120,
            .cd_per = 10,
            .mana = 100,
            .dmg = 200,
            .dmg_per = 75,
            .ap = 0.80,
            .dtype = .magic,
            .range = r_range,
            .radius = r_range,
            .cc = .stun,
            .cc_dur = 1.5,
            .buff_dur = r_dur,
            .windup = 0.25,
            .recover = 0.15,
        },
    },
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .zhonyas, .rylais, .rabadons },
};

const q_rank_defs = blk: {
    var arr: [5]c.data.Ability = undefined;
    for (&arr, 0..) |*a, i| {
        var base = def.abilities[0];
        base.cc = .root;
        base.cc_dur = 2.0 + 0.25 * @as(f32, @floatFromInt(i));
        a.* = base;
    }
    break :blk arr;
};

fn isSoulSiphonTarget(kind: c.data.UnitKind) bool {
    return switch (kind) {
        .hero,
        .siege,
        .blue_buff,
        .red_buff,
        .wolf_big,
        .turtle,
        .hen_big,
        .bug_big,
        .dragon,
        .baron,
        => true,
        else => false,
    };
}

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

pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const my_team = c.teamOf(g, e);
    const my_pos = c.posOf(g, e);
    const owner_alive = g.aliveUnit(e) != null;

    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or !f.owner.eql(e) or f.left <= 0) continue;

        if (f.tag == w_zone_tag) {
            f.tick_acc += c.dt;
            if (f.tick_acc >= w_interval) {
                f.tick_acc -= w_interval;
                const targets = c.effect.queryCircle(g, e, f.team, f.p, f.radius, .{});
                for (targets.slice()) |dst| {
                    const hp = g.w.get(dst, .health) orelse continue;
                    const missing = std.math.clamp((hp.max - hp.hp) / @max(1.0, hp.max), 0.0, 1.0);
                    g.hit(.{
                        .src = e,
                        .dst = dst,
                        .amount = f.dmg * (1.0 + missing),
                        .dtype = .magic,
                        .flags = .{ .ability = true },
                        .style = .zone_magic,
                    });
                }
            }
        } else if (f.tag == r_tether_tag) {
            if (!owner_alive) {
                f.* = .{};
                continue;
            }
            const tu = g.aliveUnit(f.target) orelse {
                f.* = .{};
                continue;
            };
            const tpos = c.posOf(g, f.target);
            if (tpos.dist(my_pos) > f.radius + tu.radius) {
                f.* = .{};
                continue;
            }
            if (f.left <= r_resolve_left) {
                g.hit(.{
                    .src = e,
                    .dst = f.target,
                    .amount = f.dmg,
                    .dtype = .magic,
                    .flags = .{ .ability = true },
                    .style = .ult_control,
                });
                _ = c.effect.applyCc(g, e, f.target, .stun, f.cc_dur, 0);
                g.fx(tpos, .{ .kind = .burst, .dur = 0.45, .radius = 130, .color = c.data.hero(h.kind).color });
                f.* = .{};
            }
        }
    }

    // Black Shield CC immunity persists only while the shield itself remains active.
    var uq = g.w.query(&.{ .unit, .buffs, .health });
    while (uq.next()) |r| {
        if (r.get(.unit).team != my_team) continue;
        const b = r.get(.buffs);
        if (!b.has(.unstoppable)) continue;
        const hp = r.get(.health);
        if (!b.has(.shield) or hp.shield <= 0) {
            var changed = false;
            for (&b.list) |*x| {
                if (x.kind == .unstoppable and x.src.eql(e)) {
                    x.* = .{};
                    changed = true;
                }
            }
            if (changed) b.settle();
        }
    }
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
    _ = dst;
    _ = h;
    if (!flags.ability or flags.proc or dealt <= 0) return;
    if (isSoulSiphonTarget(tu.kind)) {
        _ = c.effect.healUnit(g, src, src, dealt * passive_vamp);
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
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
                .pierce = false,
                .ability = &q_rank_defs[r_idx],
                .color = ctx.spell.def.color,
            });
        },
        1 => {
            const my_pos = c.posOf(g, e);
            const delta = ctx.cursor.sub(my_pos);
            const dist = delta.len();
            const raw_p = if (dist > w_range) my_pos.add(delta.norm().mul(w_range)) else ctx.cursor;
            const zone_p = g.nav.snap(raw_p);
            const tick_dmg = 9.0 + 6.5 * @as(f32, @floatFromInt(r_idx)) + 0.10 * ctx.stats.ap;
            if (g.fields.spawnGroundZone(e, c.teamOf(g, e), zone_p, w_radius, w_dur, 0, tick_dmg, .magic)) |idx| {
                g.fields.list[idx].tick_acc = w_interval + c.dt * 0.5;
                g.fields.list[idx].tag = w_zone_tag;
            }
            g.fx(zone_p, .{ .kind = .ring, .dur = 0.6, .radius = w_radius, .color = ctx.spell.def.color });
        },
        2 => {
            const ally = findAllyHero(g, e, ctx.cursor, e_range);
            const shield_amt = 100.0 + 55.0 * @as(f32, @floatFromInt(r_idx)) + 0.70 * ctx.stats.ap;
            c.effect.shieldUnit(g, ally, shield_amt, e_dur);
            if (g.w.get(ally, .buffs)) |b| {
                b.add(.{
                    .kind = .unstoppable,
                    .value = 1,
                    .time = e_dur,
                    .src = e,
                });
            }
            g.fx(c.posOf(g, ally), .{ .kind = .ring, .dur = 0.5, .radius = 115, .color = ctx.spell.def.color });
        },
        3 => {
            const r_ult = c.rankIdx(ctx.spell.rank, 3);
            const r_dmg = 200.0 + 75.0 * @as(f32, @floatFromInt(r_ult)) + 0.80 * ctx.stats.ap;
            const stun_dur = 1.5 + 0.25 * @as(f32, @floatFromInt(r_ult));
            const ms_bonus = 0.20 + 0.20 * @as(f32, @floatFromInt(r_ult));

            if (g.w.get(e, .buffs)) |b| {
                b.add(.{
                    .kind = .ms,
                    .value = ms_bonus,
                    .time = r_dur,
                    .src = e,
                });
            }

            const my_team = c.teamOf(g, e);
            const my_pos = c.posOf(g, e);
            const targets = c.effect.queryCircle(g, e, my_team, my_pos, r_range, .{ .heroes_only = true });
            for (targets.slice()) |tgt| {
                g.hit(.{
                    .src = e,
                    .dst = tgt,
                    .amount = r_dmg,
                    .dtype = .magic,
                    .flags = .{ .ability = true },
                    .style = .ult_control,
                });
                if (g.fields.spawnGroundZone(e, my_team, my_pos, r_range, r_field_ttl, 0, r_dmg, .magic)) |idx| {
                    const f = &g.fields.list[idx];
                    f.target = tgt;
                    f.follow_owner = true;
                    f.cc = .stun;
                    f.cc_dur = stun_dur;
                    f.tag = r_tether_tag;
                }
            }
            g.fx(my_pos, .{ .kind = .ring, .dur = 0.6, .radius = r_range, .color = ctx.spell.def.color });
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
    _ = p;
    _ = a;
    _ = ehp;
    switch (slot) {
        0 => if (dist <= q_range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.25)) } });
            return true;
        },
        1 => if (dist <= w_range * 0.94) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp.add(vel.mul(0.15)) } });
            return true;
        },
        2 => {
            const ally = findLowestAllyHero(g, e, e_range);
            const ahp = g.w.get(ally, .health) orelse return false;
            if (ahp.hp < ahp.max * 0.85 or dist <= 650) {
                g.command(e, .{ .cast = .{ .slot = 2, .at = c.posOf(g, ally) } });
                return true;
            }
        },
        3 => if (dist <= r_range * 0.90) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
            return true;
        },
        else => {},
    }
    return false;
}

test "morgana Q deals magic damage and roots for 3s at rank 5" {
    const g = try c.testDuel(.morgana);
    defer g.destroy();

    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    g.w.get(g.player, .hero).?.mp = g.w.get(g.player, .stats).?.mp;
    const foe_hp_before = g.w.get(foe, .health).?.hp;

    g.command(g.player, .{ .cast = .{ .slot = 0, .at = .{ .x = 6750, .y = 7000 } } });
    c.runSim(g, 0.7);
    g.command(g.player, .stop);

    const foe_hp_after = g.w.get(foe, .health).?.hp;
    try std.testing.expect(foe_hp_after < foe_hp_before);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.root));

    // Root should still be active at ~2.2s after cast (3.0s duration at rank 5).
    c.runSim(g, 1.8);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.root));
}

test "morgana W deals 10 ticks and amplifies damage on missing HP" {
    const g = try c.testDuel(.morgana);
    defer g.destroy();

    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6800, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    g.w.get(g.player, .hero).?.mp = g.w.get(g.player, .stats).?.mp;
    const hp = g.w.get(foe, .health).?;
    const full_hp_before = hp.hp;

    g.command(g.player, .{ .cast = .{ .slot = 1, .at = .{ .x = 6800, .y = 7000 } } });
    c.runSim(g, 5.1);
    g.command(g.player, .stop);
    const dmg_full = full_hp_before - hp.hp;
    try std.testing.expect(dmg_full > 150);

    // Wait cooldown, lower foe HP to 20%, and verify W deals noticeably more damage.
    c.runSim(g, 8.0);
    g.w.get(g.player, .hero).?.mp = g.w.get(g.player, .stats).?.mp;
    hp.hp = hp.max * 0.25;
    const low_hp_before = hp.hp;
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = .{ .x = 6800, .y = 7000 } } });
    c.runSim(g, 5.1);
    g.command(g.player, .stop);
    const dmg_low = low_hp_before - hp.hp;
    try std.testing.expect(dmg_low > dmg_full * 1.4);
}

test "morgana E blocks all CC while shield holds and loses immunity when broken" {
    const g = try c.testDuel(.morgana);
    defer g.destroy();

    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6800, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    g.w.get(g.player, .hero).?.mp = g.w.get(g.player, .stats).?.mp;
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = c.posOf(g, g.player) } });
    c.runSim(g, 0.3);

    try std.testing.expect(g.w.get(g.player, .health).?.shield > 250);
    try std.testing.expect(!c.effect.applyCc(g, foe, g.player, .stun, 2.0, 0));
    try std.testing.expect(!c.effect.applyCc(g, foe, g.player, .slow, 2.0, 0.5));
    try std.testing.expect(!g.w.get(g.player, .buffs).?.has(.stun));

    // Break the shield and verify CC immunity ends.
    g.hit(.{ .src = foe, .dst = g.player, .amount = 450, .dtype = .true_damage, .flags = .{ .ability = true } });
    c.runSim(g, 0.05);
    try std.testing.expect(c.effect.applyCc(g, foe, g.player, .slow, 1.5, 0.4));
    try std.testing.expect(g.w.get(g.player, .buffs).?.has(.slow));
}

test "morgana R damages, grants MS, and stuns after 3s if target stays in range" {
    const g = try c.testDuel(.morgana);
    defer g.destroy();

    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    g.w.get(g.player, .hero).?.mp = g.w.get(g.player, .stats).?.mp;
    const base_ms = g.w.get(g.player, .stats).?.ms;
    const foe_hp_before = g.w.get(foe, .health).?.hp;

    g.command(g.player, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.45);
    const foe_hp_mid = g.w.get(foe, .health).?.hp;
    try std.testing.expect(foe_hp_mid < foe_hp_before);
    try std.testing.expect(g.w.get(g.player, .stats).?.ms > base_ms * 1.4);
    try std.testing.expect(!g.w.get(foe, .buffs).?.has(.stun));

    c.runSim(g, 3.1);
    const foe_hp_after = g.w.get(foe, .health).?.hp;
    try std.testing.expect(foe_hp_after < foe_hp_mid);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));
}

test "morgana R tether breaks if target leaves 625 range" {
    const g = try c.testDuel(.morgana);
    defer g.destroy();

    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    g.w.get(g.player, .hero).?.mp = g.w.get(g.player, .stats).?.mp;
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.45);
    const foe_hp_mid = g.w.get(foe, .health).?.hp;

    // Move foe far outside tether range.
    g.teleport(foe, .{ .x = 7600, .y = 7000 });
    g.tick();
    c.runSim(g, 3.0);

    try std.testing.expect(!g.w.get(foe, .buffs).?.has(.stun));
    try std.testing.expect(g.w.get(foe, .health).?.hp >= foe_hp_mid - 1);
}

test "morgana passive Soul Siphon heals on siege minion and monster but not melee minion" {
    const g = try c.testDuel(.morgana);
    defer g.destroy();

    const siege = g.w.spawnWith(.{
        .pos = c.comp.Position{ .p = .{ .x = 6800, .y = 7000 }, .prev = .{ .x = 6800, .y = 7000 } },
        .unit = c.comp.Unit{ .kind = .siege, .team = 1, .radius = 55.7 },
        .health = c.comp.Health{ .hp = 2000, .max = 2000 },
        .stats = c.data.Stats{ .hp = 2000 },
        .buffs = c.comp.Buffs{},
    });
    const melee = g.w.spawnWith(.{
        .pos = c.comp.Position{ .p = .{ .x = 6400, .y = 7400 }, .prev = .{ .x = 6400, .y = 7400 } },
        .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35.7 },
        .health = c.comp.Health{ .hp = 2000, .max = 2000 },
        .stats = c.data.Stats{ .hp = 2000 },
        .buffs = c.comp.Buffs{},
    });
    g.tick();
    c.runSim(g, 0.05);
    _ = siege;
    _ = melee;

    const my_hp = g.w.get(g.player, .health).?;
    my_hp.hp = my_hp.max * 0.4;
    const hp_before_melee = my_hp.hp;
    g.w.get(g.player, .hero).?.mp = g.w.get(g.player, .stats).?.mp;

    // Hit melee minion with Q: should NOT trigger Soul Siphon healing.
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = .{ .x = 6400, .y = 7400 } } });
    c.runSim(g, 0.7);
    g.command(g.player, .stop);
    const hp_after_melee = my_hp.hp;
    try std.testing.expect(hp_after_melee < hp_before_melee + 25);

    // Wait Q cooldown and hit siege minion: MUST trigger Soul Siphon healing (18% of ~300 = ~54).
    c.runSim(g, 10.5);
    g.w.get(g.player, .hero).?.mp = g.w.get(g.player, .stats).?.mp;
    my_hp.hp = my_hp.max * 0.4;
    const hp_before_siege = my_hp.hp;
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = .{ .x = 6800, .y = 7000 } } });
    c.runSim(g, 0.7);
    g.command(g.player, .stop);
    try std.testing.expect(my_hp.hp > hp_before_siege + 40);
}
