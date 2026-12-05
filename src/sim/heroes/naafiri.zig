const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const pack_tag: u8 = 1;
const bleed_dur: f32 = 4.0;
const q_recast_window: f32 = 4.0;
const w_dash_speed: f32 = 1650;
const e_dash_range: f32 = 350;
const e_dash_speed: f32 = 1150;
const r_dur: f32 = 15.0;

pub const def: data.HeroDef = .{
    .name = "Naafiri",
    .title = "The Hound of a Hundred Bites",
    .role = "Assassin",
    .lore = "A Darkin blade reborn in a pack of dune hounds, hunting together as one mind.",
    .passive = .{ "We Are More", "Periodically spawns Packmates that dash onto targets hit by Naafiri's attacks and abilities." },
    .base = .{ .hp = 635, .mp = 400, .hp_regen = 1.6, .mp_regen = 1.5, .ad = 55, .armor = 30, .mr = 32, .attack_speed = 0.66, .ms = 340, .range = 125 },
    .per = .{ .hp = 120, .mp = 55, .hp_regen = 0.18, .mp_regen = 0.12, .ad = 2.1, .armor = 4.7, .mr = 2.05, .as_pct = 0.021 },
    .projectile_speed = 0,
    .visual_base = .brawl,
    .resource = .mana,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .ionian_boots, .eclipse, .black_cleaver, .deaths_dance, .spear_shojin },
    .abilities = .{
        .{
            .name = "Darkin Daggers",
            .desc = "Hurls a piercing dagger that inflicts bleed; recast to heal and burst remaining bleed plus missing-health bonus.",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 9,
            .cd_per = 1,
            .mana = 55,
            .dmg = 45,
            .dmg_per = 15,
            .ad = 0.4,
            .dtype = .physical,
            .range = 900,
            .radius = 45,
            .speed = 1700,
            .pierce = true,
            .windup = 0.2,
            .recover = 0.1,
        },
        .{
            .name = "Hounds' Pursuit",
            .desc = "After a brief windup, dashes onto an enemy hero as Packmates leap in to damage and slow.",
            .kind = .special,
            .style = .dash_strike,
            .cd = 22,
            .cd_per = 2,
            .mana = 60,
            .dmg = 50,
            .dmg_per = 40,
            .ad = 0.8,
            .dtype = .physical,
            .range = 700,
            .radius = 140,
            .speed = w_dash_speed,
            .windup = 0.35,
            .recover = 0.1,
        },
        .{
            .name = "Eviscerate",
            .desc = "Dashes and slashes, recalling and healing Packmates before unleashing a second blade ring.",
            .kind = .special,
            .style = .arc_slash,
            .cd = 11,
            .cd_per = 0.5,
            .mana = 35,
            .dmg = 35,
            .dmg_per = 15,
            .ad = 0.4,
            .dtype = .physical,
            .range = e_dash_range,
            .radius = 220,
            .speed = e_dash_speed,
            .windup = 0.05,
            .recover = 0.1,
        },
        .{
            .name = "The Call of the Pack",
            .desc = "Empowers the pack with bonus Packmates, AD, MS, and a shield on hit; resets on first hero takedown.",
            .kind = .special,
            .style = .ult_burst,
            .cd = 110,
            .cd_per = 15,
            .mana = 100,
            .range = 500,
            .radius = 400,
            .windup = 0.25,
            .recover = 0.1,
            .buff_dur = r_dur,
        },
    },
};

fn bonusAd(h: *const comp.Hero, st: data.Stats) f32 {
    const d = data.hero(h.kind);
    return @max(0.0, st.ad - (d.base.ad + d.per.ad * @as(f32, @floatFromInt(h.level - 1))));
}

fn maxPackmates(h: *const comp.Hero) u8 {
    const base_cap: u8 = if (h.level >= 16) 5 else if (h.level >= 11) 4 else if (h.level >= 6) 3 else 2;
    return if (c.dynConst(h).f[7] > 0) base_cap + 2 else base_cap;
}

fn packSpawnInterval(level: u8) f32 {
    return @max(11.0, 20.0 - 0.5 * @as(f32, @floatFromInt(level - 1)));
}

fn spawnPackmate(g: *Game, owner: Entity, h: *const comp.Hero, st: data.Stats) void {
    const u = g.w.get(owner, .unit) orelse return;
    const op = c.posOf(g, owner);
    const angle = @as(f32, @floatFromInt(c.summon.countOwned(g, owner, pack_tag))) * 1.4 + 0.6;
    const offset = Vec2.fromAngle(angle).mul(70);
    const bad = bonusAd(h, st);
    const lv = @as(f32, @floatFromInt(h.level));
    _ = c.summon.spawn(g, .{
        .owner = owner,
        .team = u.team,
        .kind = .pet,
        .p = op.add(offset),
        .hp = 100 + 20 * lv,
        .ad = 12 + 3 * lv + 0.08 * bad,
        .armor = 15 + lv,
        .mr = 15 + lv,
        .ms = st.ms * 1.05,
        .range = 115,
        .attack_speed = 1.0,
        .radius = 26,
        .ttl = 999,
        .leash = 1100,
        .tag = pack_tag,
    });
}

fn packmatesEngage(g: *Game, owner: Entity, dst: Entity, dash_closer: bool) void {
    if (g.aliveUnit(dst) == null) return;
    const tp = c.posOf(g, dst);
    var q = g.w.query(&.{ .summon, .unit, .pos, .order, .mover });
    while (q.next()) |r| {
        const s = r.get(.summon);
        if (!r.get(.unit).alive or !s.owner.eql(owner) or s.tag != pack_tag) continue;
        r.get(.order).* = .{ .kind = .attack, .target = dst };
        if (dash_closer) {
            const sp = r.get(.pos).p;
            const d = sp.dist(tp);
            if (d > 125 and d <= 650) {
                _ = c.effect.dashUnit(g, r.e, .{ .cursor = tp, .range = @min(380, d - 60), .speed = 1150, .wall_mode = .cross_if_landable });
            }
        }
    }
}

fn recallAndHealPackmates(g: *Game, owner: Entity) void {
    const op = c.posOf(g, owner);
    var q = g.w.query(&.{ .summon, .unit, .pos, .health, .mover });
    while (q.next()) |r| {
        const s = r.get(.summon);
        if (!r.get(.unit).alive or !s.owner.eql(owner) or s.tag != pack_tag) continue;
        const hp = r.get(.health);
        hp.hp = hp.max;
        const sp = r.get(.pos).p;
        if (sp.dist(op) > 80) {
            _ = c.effect.dashUnit(g, r.e, .{ .cursor = op, .range = @min(450, sp.dist(op)), .speed = 1400, .wall_mode = .cross_if_landable });
        }
    }
}

fn applyBleed(h: *comp.Hero, dst: Entity, dps: f32) void {
    const d = c.dyn(h);
    d.f[4] = @max(d.f[4], dps);
    var free_idx: ?usize = null;
    var min_idx: usize = 0;
    var min_t: f32 = 1e9;
    for (0..3) |i| {
        if (d.ent[i].eql(dst)) {
            d.f[i] = bleed_dur;
            return;
        }
        if (d.ent[i].isNone() or d.f[i] <= 0) {
            if (free_idx == null) free_idx = i;
        } else if (d.f[i] < min_t) {
            min_t = d.f[i];
            min_idx = i;
        }
    }
    const idx = free_idx orelse min_idx;
    d.ent[idx] = dst;
    d.f[idx] = bleed_dur;
}

fn consumeBleed(h: *comp.Hero, dst: Entity) f32 {
    const d = c.dyn(h);
    for (0..3) |i| {
        if (d.ent[i].eql(dst) and d.f[i] > 0) {
            const rem = d.f[i] * d.f[4];
            d.ent[i] = .none;
            d.f[i] = 0;
            return rem;
        }
    }
    return 0;
}

fn fireDagger(g: *Game, e: Entity, h: *comp.Hero, cursor: Vec2, a: *const data.Ability, st: data.Stats, is_second: bool) void {
    const rank = h.rank[0];
    const bad = bonusAd(h, st);
    const rk = @as(f32, @floatFromInt(rank -| 1));
    const dmg = if (is_second) 30.0 + 15.0 * rk + 0.40 * bad else 45.0 + 15.0 * rk + 0.40 * bad;
    const d = c.dyn(h);
    d.u[0] = if (is_second) 2 else 1;
    d.f[4] = (30.0 + 15.0 * rk + 0.80 * bad) / bleed_dur;
    _ = c.fireBolt(g, e, cursor, a, dmg, 1700, 900, 45, true);
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    if (slot == 0 and c.dynConst(h).recast.active()) return 0;
    return data.hero(h.kind).abilities[slot].mana;
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[7] > 0 and h.rank[3] > 0) {
        const rk = @as(f32, @floatFromInt(h.rank[3] -| 1));
        const base_d = data.hero(h.kind);
        const base_ad = base_d.base.ad + base_d.per.ad * @as(f32, @floatFromInt(h.level - 1));
        s.ad += 15.0 + 10.0 * rk + (0.10 + 0.05 * rk) * base_ad;
        s.ms *= 1.0 + 0.25 + 0.05 * rk;
    }
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    if (slot != 0) return false;
    const d = c.dyn(h);
    if (!d.recast.active() or h.cd[0] > 0 or h.cast_lock > 0 or h.rank[0] == 0) return false;
    if (g.w.get(e, .buffs)) |b| if (c.effect.blocksCast(b)) return false;

    const full_cd = d.recast.full_cd;
    d.recast.reset();
    h.cd[0] = full_cd;
    h.cd_max[0] = @max(1.0, full_cd);
    h.cast_lock = 0.15;
    const pos = g.w.get(e, .pos).?;
    pos.face = c.dirTo(pos.p, cursor).angle();
    const st = g.w.get(e, .stats).?.*;
    const a = &data.hero(h.kind).abilities[0];
    fireDagger(g, e, h, cursor, a, st, true);
    g.emit(.{ .release = .{ .src = e, .slot = 0, .p = pos.p, .dir = pos.face, .a = a } });
    return true;
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const st = g.w.get(e, .stats).?.*;
    const cap = maxPackmates(h);

    if (d.f[7] > 0) {
        d.f[7] = @max(0.0, d.f[7] - c.dt);
        if (d.f[7] <= 0) {
            d.u[3] = 0;
            d.u[4] = 0;
            c.summon.killOldest(g, e, pack_tag, maxPackmates(h));
        }
    }

    const cur_pack = c.summon.countOwned(g, e, pack_tag);
    if (cur_pack < cap) {
        d.f[5] -= c.dt;
        if (d.f[5] <= 0) {
            spawnPackmate(g, e, h, st);
            d.f[5] = packSpawnInterval(h.level);
        }
    } else {
        d.f[5] = @min(d.f[5], packSpawnInterval(h.level));
    }

    if (d.recast.tick(c.dt)) |cd| {
        h.cd[0] = cd;
        h.cd_max[0] = @max(1.0, cd);
        d.u[0] = 0;
    }

    for (0..3) |i| {
        if (d.f[i] <= 0 or d.ent[i].isNone()) continue;
        if (g.aliveUnit(d.ent[i]) == null) {
            d.ent[i] = .none;
            d.f[i] = 0;
            continue;
        }
        d.f[i] -= c.dt;
        g.hit(.{ .src = e, .dst = d.ent[i], .amount = d.f[4] * c.dt, .dtype = .physical, .flags = .{ .ability = true, .proc = true } });
        if (d.f[i] <= 0) {
            d.ent[i] = .none;
            d.f[i] = 0;
        }
    }

    const m = g.w.get(e, .mover).?;
    if (d.u[2] == 1 and m.dash_t <= 0) {
        d.u[2] = 0;
        const tgt = d.ent[3];
        d.ent[3] = .none;
        const pos = c.posOf(g, e);
        const a = &data.hero(h.kind).abilities[1];
        const rk = @as(f32, @floatFromInt(h.rank[1] -| 1));
        const bad = bonusAd(h, st);
        const pack_cnt: f32 = @floatFromInt(c.summon.countOwned(g, e, pack_tag));
        const base_dmg = (50.0 + 40.0 * rk + 0.80 * bad) * (1.0 + 0.10 * pack_cnt);
        if (!tgt.isNone() and g.aliveUnit(tgt) != null and c.posOf(g, tgt).dist(pos) <= 260) {
            g.hit(.{ .src = e, .dst = tgt, .amount = base_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = a.style });
            _ = c.effect.applyCc(g, e, tgt, .slow, 1.5, 0.50);
            _ = c.effect.applyCc(g, e, tgt, .stun, 0.5, 1);
            packmatesEngage(g, e, tgt, true);
        } else {
            _ = c.circleHit(g, e, pos, 160, a, base_dmg, .slow, 1.2, 0.45, .{});
        }
        g.emit(.{ .area = .{ .p = pos, .dir = g.w.get(e, .pos).?.face, .radius = 160, .a = a, .src = e } });
    }

    if (d.u[5] == 1 and m.dash_t <= 0) {
        d.u[5] = 0;
        const pos = c.posOf(g, e);
        const a = &data.hero(h.kind).abilities[2];
        const rk = @as(f32, @floatFromInt(h.rank[2] -| 1));
        const ring_dmg = 65.0 + 35.0 * rk + 0.80 * bonusAd(h, st);
        _ = c.circleHit(g, e, pos, 220, a, ring_dmg, .none, 0, 0, .{});
        g.emit(.{ .area = .{ .p = pos, .dir = g.w.get(e, .pos).?.face, .radius = 220, .a = a, .src = e } });
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const a = ctx.spell.def;
    const rk = @as(f32, @floatFromInt(ctx.spell.rank -| 1));
    const bad = bonusAd(h, ctx.stats);

    switch (ctx.slot) {
        0 => {
            const full_cd = a.cooldown(ctx.spell.rank, ctx.stats);
            d.recast.arm(full_cd, q_recast_window, 2);
            h.cd[0] = 0.25;
            fireDagger(g, e, h, ctx.cursor, a, ctx.stats, false);
        },
        1 => {
            const raw_tgt = c.nearestHero(g, e, ctx.cursor, 280);
            const tgt = if (!raw_tgt.isNone() and c.posOf(g, raw_tgt).dist(c.posOf(g, e)) <= 760)
                raw_tgt
            else blk: {
                const near_e = c.nearestEnemy(g, e, ctx.cursor, 280);
                break :blk if (!near_e.isNone() and c.posOf(g, near_e).dist(c.posOf(g, e)) <= 760) near_e else Entity.none;
            };
            const dest = if (!tgt.isNone()) c.posOf(g, tgt) else ctx.cursor;
            if (c.effect.dashUnit(g, e, .{ .cursor = dest, .range = 750, .speed = w_dash_speed, .wall_mode = .cross_if_landable })) {
                d.u[2] = 1;
                d.ent[3] = tgt;
                if (!tgt.isNone()) packmatesEngage(g, e, tgt, true);
            }
        },
        2 => {
            const slash_dmg = 35.0 + 15.0 * rk + 0.40 * bad;
            _ = c.dashHit(g, e, ctx.cursor, e_dash_range, e_dash_speed, 130, a, slash_dmg, .none, 0, 0, .cross_if_landable);
            recallAndHealPackmates(g, e);
            d.u[5] = 1;
        },
        3 => {
            d.f[7] = r_dur;
            d.u[3] = 1;
            d.u[4] = 0;
            var to_spawn: u8 = 2;
            const cap = maxPackmates(h);
            while (to_spawn > 0 and c.summon.countOwned(g, e, pack_tag) < cap) : (to_spawn -= 1) {
                spawnPackmate(g, e, h, ctx.stats);
            }
            c.effect.shieldUnit(g, e, 125.0 + 125.0 * rk + 0.50 * bad, 3.0);
            g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = g.w.get(e, .pos).?.face, .radius = 400, .a = a, .src = e } });
        },
        else => {},
    }
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const d = c.dyn(h);
    if (d.f[7] > 0 and d.u[3] == 1 and g.w.has(target, .hero)) {
        d.u[3] = 0;
        const st = g.w.get(e, .stats).?.*;
        const rk = @as(f32, @floatFromInt(h.rank[3] -| 1));
        c.effect.shieldUnit(g, e, 125.0 + 125.0 * rk + 0.50 * bonusAd(h, st), 3.0);
    }
    packmatesEngage(g, e, target, true);
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (flags.proc or !flags.ability or tu.kind.structure()) return;
    const d = c.dyn(h);
    d.f[5] = @max(0.0, d.f[5] - 1.0);
    packmatesEngage(g, src, dst, true);

    if (d.f[7] > 0 and d.u[3] == 1 and tu.kind == .hero) {
        d.u[3] = 0;
        const st = g.w.get(src, .stats).?.*;
        const rk = @as(f32, @floatFromInt(h.rank[3] -| 1));
        c.effect.shieldUnit(g, src, 125.0 + 125.0 * rk + 0.50 * bonusAd(h, st), 3.0);
    }

    if (d.u[0] == 2) {
        const rem_bleed = consumeBleed(h, dst);
        if (rem_bleed > 0) {
            const hp = g.w.get(dst, .health) orelse return;
            const miss = 1.0 - std.math.clamp(hp.hp / @max(1.0, hp.max), 0.0, 1.0);
            const bonus = rem_bleed * (1.0 + miss * 0.70);
            g.hit(.{ .src = src, .dst = dst, .amount = bonus, .dtype = .physical, .flags = .{ .ability = true, .proc = true } });
            const st = g.w.get(src, .stats).?.*;
            const rk = @as(f32, @floatFromInt(h.rank[0] -| 1));
            const heal_base = 40.0 + 15.0 * rk + 0.35 * bonusAd(h, st);
            const heal_amt = if (tu.kind == .hero) heal_base else heal_base * 0.5;
            _ = c.effect.healUnit(g, src, src, heal_amt);
            return;
        }
    }
    if (d.u[0] == 1 or d.u[0] == 2) {
        applyBleed(h, dst, d.f[4]);
    }
}

pub fn onHeroTakedown(g: *Game, killer: Entity, victim: Entity) void {
    _ = victim;
    const h = g.w.get(killer, .hero) orelse return;
    const d = c.dyn(h);
    if (d.f[7] > 0 and d.u[4] == 0) {
        d.u[4] = 1;
        d.f[7] = r_dur;
        d.u[3] = 1;
        const st = g.w.get(killer, .stats).?.*;
        const rk = @as(f32, @floatFromInt(h.rank[3] -| 1));
        c.effect.shieldUnit(g, killer, 150.0 + 125.0 * rk + 0.60 * bonusAd(h, st), 3.0);
        const cap = maxPackmates(h);
        if (c.summon.countOwned(g, killer, pack_tag) < cap) spawnPackmate(g, killer, h, st);
    }
}

const std = c.std;

test "naafiri spawns packmates, Q1+Q2 bleeds and bursts, R grants AD and shield" {
    const g = try c.testDuel(.naafiri);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.tick();

    const hp0 = g.w.get(foe, .health).?.hp;
    const ad0 = g.w.get(p, .stats).?.ad;
    c.runSim(g, 2.0);
    try std.testing.expect(c.summon.countOwned(g, p, pack_tag) >= 1);

    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, p) } });
    c.runSim(g, 0.4);
    try std.testing.expect(g.w.get(p, .stats).?.ad > ad0);
    try std.testing.expect(g.w.get(p, .health).?.shield > 0);

    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.6);
    const hp1 = g.w.get(foe, .health).?.hp;
    try std.testing.expect(hp1 < hp0);

    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.6);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp1);
}
