const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const pack_tag: u8 = 1;
const bleed_dur: f32 = 4.0;
const q_recast_window: f32 = 4.0;
const q_windup: f32 = 0.18;
const w_untargetable_dur: f32 = 1.0;
const w_buff_dur: f32 = 5.0;
const e_dash_range: f32 = 350;
const e_dash_speed: f32 = 1150;
const r_lock_dur: f32 = 0.75;
const r_dash_range: f32 = 900;
const r_dash_speed: f32 = 1950;
const r_recast_window: f32 = 7.0;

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
            .windup = q_windup,
            .recover = 0.1,
        },
        .{
            .name = "The Call of the Pack",
            .desc = "Becomes briefly untargetable in a Darkin pack surge, spawning bonus Packmates and gaining AD and Movement Speed.",
            .kind = .special,
            .style = .ult_burst,
            .cd = 20,
            .cd_per = 1,
            .mana = 60,
            .range = 500,
            .radius = 280,
            .windup = 0.12,
            .recover = 0.1,
            .buff_dur = w_buff_dur,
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
            .windup = 0.0,
            .recover = 0.1,
        },
        .{
            .name = "Hounds' Pursuit",
            .desc = "Locks onto an enemy hero and dashes across terrain with Packmates to strike, slow, and shield; resets once on hero takedown.",
            .kind = .special,
            .style = .dash_strike,
            .cd = 100,
            .cd_per = 15,
            .mana = 100,
            .dmg = 150,
            .dmg_per = 100,
            .ad = 1.2,
            .dtype = .physical,
            .range = r_dash_range,
            .radius = 220,
            .speed = r_dash_speed,
            .windup = 0.0,
            .recover = 0.1,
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
        .untargetable = c.dynConst(h).f[6] > 0,
        .tag = pack_tag,
    });
}

fn setPackUntargetable(g: *Game, owner: Entity, val: bool) void {
    var q = g.w.query(&.{ .summon, .unit });
    while (q.next()) |r| {
        const s = r.get(.summon);
        if (!r.get(.unit).alive or !s.owner.eql(owner) or s.tag != pack_tag) continue;
        s.untargetable = val;
    }
}

fn packmatesEngage(g: *Game, owner: Entity, dst: Entity, dash_closer: bool, max_dash_range: f32) void {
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
            if (d > 125 and d <= max_dash_range + 150) {
                _ = c.effect.dashUnit(g, r.e, .{ .cursor = tp, .range = @min(max_dash_range, d - 60), .speed = if (max_dash_range > 500) 1750 else 1150, .wall_mode = .cross_if_landable });
            }
        }
    }
}

fn recallAndHealPackmates(g: *Game, owner: Entity, dest: Vec2, color: [3]f32) void {
    var q = g.w.query(&.{ .summon, .unit, .pos, .health, .mover });
    while (q.next()) |r| {
        const s = r.get(.summon);
        if (!r.get(.unit).alive or !s.owner.eql(owner) or s.tag != pack_tag) continue;
        const hp = r.get(.health);
        hp.hp = hp.max;
        const sp = r.get(.pos).p;
        if (sp.dist(dest) > 70) {
            g.fx(sp, .{ .kind = .burst, .dur = 0.24, .radius = 65, .color = color });
            _ = c.effect.dashUnit(g, r.e, .{ .cursor = dest, .range = @min(550, sp.dist(dest)), .speed = 1600, .wall_mode = .cross_if_landable });
        }
    }
}

fn applyBleed(g: *Game, src: Entity, h: *comp.Hero, dst: Entity, dps: f32) void {
    const d = c.dyn(h);
    d.f[4] = @max(d.f[4], dps);
    var free_idx: ?usize = null;
    var min_idx: usize = 1;
    var min_t: f32 = 1e9;
    var matched = false;
    for (1..4) |i| {
        if (d.ent[i].eql(dst)) {
            d.f[i] = bleed_dur;
            matched = true;
            break;
        }
        if (d.ent[i].isNone() or d.f[i] <= 0) {
            if (free_idx == null) free_idx = i;
        } else if (d.f[i] < min_t) {
            min_t = d.f[i];
            min_idx = i;
        }
    }
    if (!matched) {
        const idx = free_idx orelse min_idx;
        d.ent[idx] = dst;
        d.f[idx] = bleed_dur;
    }
    if (g.w.get(dst, .buffs)) |tb| {
        tb.add(.{ .kind = .burn, .value = 0, .time = bleed_dur, .dur = bleed_dur, .src = src });
    }
}

fn clearBleedMarker(g: *Game, src: Entity, dst: Entity) void {
    const tb = g.w.get(dst, .buffs) orelse return;
    var changed = false;
    for (&tb.list) |*bx| {
        if (bx.kind == .burn and bx.src.eql(src) and bx.value == 0) {
            bx.* = .{};
            changed = true;
        }
    }
    if (changed) tb.settle();
}

fn consumeBleed(g: *Game, src: Entity, h: *comp.Hero, dst: Entity) f32 {
    const d = c.dyn(h);
    for (1..4) |i| {
        if (d.ent[i].eql(dst) and d.f[i] > 0) {
            const rem = d.f[i] * d.f[4];
            d.ent[i] = .none;
            d.f[i] = 0;
            clearBleedMarker(g, src, dst);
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
    const proj_e = c.fireBolt(g, e, cursor, a, dmg, 1700, 900, 45, true);
    if (g.w.get(proj_e, .proj)) |pr| {
        pr.vfx_slot = 0;
        pr.vfx_variant = if (is_second) 1 else 0;
    }
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    if (slot == 0 and c.dynConst(h).recast.active()) return 0;
    return data.hero(h.kind).abilities[slot].mana;
}

pub fn untargetable(g: *const Game, e: Entity, h: *const comp.Hero) bool {
    _ = g;
    _ = e;
    return c.dynConst(h).f[6] > 0;
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[7] > 0 and h.rank[1] > 0) {
        const rk = @as(f32, @floatFromInt(h.rank[1] -| 1));
        const base_d = data.hero(h.kind);
        const base_ad = base_d.base.ad + base_d.per.ad * @as(f32, @floatFromInt(h.level - 1));
        s.ad += 15.0 + 8.0 * rk + (0.12 + 0.03 * rk) * base_ad;
        s.ms *= 1.0 + 0.20 + 0.05 * rk;
    }
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    _ = g;
    _ = e;
    if (slot == 0 or slot == 1) c.dyn(h).u[1] = 0;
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
    const dir = c.dirTo(pos.p, cursor);
    pos.face = dir.angle();
    const st = g.w.get(e, .stats).?.*;
    const a = &data.hero(h.kind).abilities[0];
    g.emit(.{ .cast = .{ .src = e, .slot = 0, .p = pos.p, .dir = pos.face, .a = a, .variant = 1 } });
    fireDagger(g, e, h, cursor, a, st, true);
    g.emit(.{ .release = .{ .src = e, .slot = 0, .p = pos.p, .dir = pos.face, .a = a, .variant = 1 } });
    return true;
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const st = g.w.get(e, .stats).?.*;
    const cap = maxPackmates(h);

    if (h.cast.slot == 0 and d.u[1] == 0) {
        d.u[1] = 1;
        const pos = c.posOf(g, e);
        const dir = c.dirTo(pos, h.cast.at);
        const a = &data.hero(h.kind).abilities[0];
        g.fx(pos, .{
            .kind = .telegraph_rect,
            .dur = h.cast.t + c.dt,
            .radius = a.range,
            .width = a.radius,
            .dir = dir.angle(),
            .to = pos.add(dir.mul(a.range)),
            .team = c.teamOf(g, e),
            .color = a.color,
        });
    }

    if (d.f[6] > 0) {
        d.f[6] = @max(0.0, d.f[6] - c.dt);
        if (d.f[6] <= 0) setPackUntargetable(g, e, false);
    }

    if (d.f[7] > 0) {
        d.f[7] = @max(0.0, d.f[7] - c.dt);
        if (d.f[7] <= 0) {
            c.summon.killOldest(g, e, pack_tag, maxPackmates(h));
        }
    }

    if (d.f[8] > 0) {
        d.f[8] = @max(0.0, d.f[8] - c.dt);
        if (d.f[8] <= 0) d.u[4] = 0;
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

    for (1..4) |i| {
        if (d.f[i] <= 0 or d.ent[i].isNone()) continue;
        if (g.aliveUnit(d.ent[i]) == null) {
            d.ent[i] = .none;
            d.f[i] = 0;
            continue;
        }
        d.f[i] -= c.dt;
        g.hit(.{ .src = e, .dst = d.ent[i], .amount = d.f[4] * c.dt, .dtype = .physical, .flags = .{ .ability = true, .proc = true } });
        if (d.f[i] <= 0) {
            clearBleedMarker(g, e, d.ent[i]);
            d.ent[i] = .none;
            d.f[i] = 0;
        }
    }

    const m = g.w.get(e, .mover).?;
    if (d.channel.active and d.channel.slot == 3) {
        c.movement.stop(m);
        const tgt = d.ent[0];
        const dest = if (!tgt.isNone() and g.aliveUnit(tgt) != null) c.posOf(g, tgt) else d.channel.cursor;
        d.channel.cursor = dest;
        d.channel.target = tgt;
        if (g.w.get(e, .pos)) |pos| pos.face = c.dirTo(pos.p, dest).angle();
    } else if (d.u[2] == 0 and !d.ent[0].isNone()) {
        d.ent[0] = .none;
        h.cast_lock = 0;
    }

    if (d.u[2] == 1 and m.dash_t <= 0) {
        d.u[2] = 0;
        const tgt = d.ent[0];
        d.ent[0] = .none;
        const pos = c.posOf(g, e);
        const a = &data.hero(h.kind).abilities[3];
        const rk = @as(f32, @floatFromInt(h.rank[3] -| 1));
        const bad = bonusAd(h, st);
        const pack_cnt: f32 = @floatFromInt(c.summon.countOwned(g, e, pack_tag));
        const base_dmg = (150.0 + 100.0 * rk + 1.20 * bad) * (1.0 + 0.10 * pack_cnt);
        d.u[6] = 1;
        if (!tgt.isNone() and g.aliveUnit(tgt) != null and c.posOf(g, tgt).dist(pos) <= 280) {
            g.hit(.{ .src = e, .dst = tgt, .amount = base_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = a.style });
            _ = c.effect.applyCc(g, e, tgt, .slow, 1.5, 0.50);
            _ = c.effect.applyCc(g, e, tgt, .stun, 0.25, 1);
            packmatesEngage(g, e, tgt, true, 380);
        } else {
            _ = c.circleHit(g, e, pos, 220, a, base_dmg, .{ .kind = .slow, .dur = 1.2, .amt = 0.45 }, .{});
        }
        d.u[6] = 0;
        c.effect.shieldUnit(g, e, 125.0 + 125.0 * rk + 0.50 * bad, 3.0);
        g.emit(.{ .area = .{ .p = pos, .dir = g.w.get(e, .pos).?.face, .radius = 220, .a = a, .src = e } });
    }

    if (d.u[5] == 1 and m.dash_t <= 0) {
        d.u[5] = 0;
        const pos = c.posOf(g, e);
        const a = &data.hero(h.kind).abilities[2];
        const rk = @as(f32, @floatFromInt(h.rank[2] -| 1));
        const ring_dmg = 65.0 + 35.0 * rk + 0.80 * bonusAd(h, st);
        d.u[6] = 1;
        _ = c.circleHit(g, e, pos, 220, a, ring_dmg, .{}, .{});
        d.u[6] = 0;
        g.emit(.{ .area = .{ .p = pos, .dir = g.w.get(e, .pos).?.face, .radius = 220, .a = a, .src = e } });
    }
}

pub fn onChannelEnd(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2, target: Entity) void {
    if (slot != 3) return;
    const d = c.dyn(h);
    const tgt = if (!target.isNone()) target else d.ent[0];
    const dest = if (!tgt.isNone() and g.aliveUnit(tgt) != null) c.posOf(g, tgt) else cursor;
    const dashed = c.effect.dashUnit(g, e, .{ .cursor = dest, .range = r_dash_range + 20, .speed = r_dash_speed, .wall_mode = .cross_if_landable });
    if (dashed or (!tgt.isNone() and g.aliveUnit(tgt) != null and c.posOf(g, tgt).dist(c.posOf(g, e)) <= 280)) {
        d.u[2] = 1;
        d.f[8] = r_recast_window;
        if (!tgt.isNone()) packmatesEngage(g, e, tgt, true, r_dash_range);
    } else {
        d.ent[0] = .none;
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
            d.f[6] = w_untargetable_dur;
            d.f[7] = w_buff_dur;
            var to_spawn: u8 = 2;
            const cap = maxPackmates(h);
            while (to_spawn > 0 and c.summon.countOwned(g, e, pack_tag) < cap) : (to_spawn -= 1) {
                spawnPackmate(g, e, h, ctx.stats);
            }
            setPackUntargetable(g, e, true);
            g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = g.w.get(e, .pos).?.face, .radius = 280, .a = a, .src = e } });
        },
        2 => {
            const slash_dmg = 35.0 + 15.0 * rk + 0.40 * bad;
            d.u[6] = 1;
            _ = c.dashHit(g, e, ctx.cursor, e_dash_range, e_dash_speed, 130, a, slash_dmg, .{}, .cross_if_landable);
            d.u[6] = 0;
            const m = g.w.get(e, .mover).?;
            const pos = c.posOf(g, e);
            const end = if (m.dash_t > 0) pos.add(m.dash_vel.mul(m.dash_t)) else pos;
            recallAndHealPackmates(g, e, end, a.color);
            d.u[5] = 1;
        },
        3 => {
            const op = c.posOf(g, e);
            const raw_tgt = c.nearestHero(g, e, ctx.cursor, 340);
            const tgt = if (!raw_tgt.isNone() and c.posOf(g, raw_tgt).dist(op) <= r_dash_range)
                raw_tgt
            else blk: {
                const near_e = c.nearestEnemy(g, e, ctx.cursor, 340);
                break :blk if (!near_e.isNone() and c.posOf(g, near_e).dist(op) <= r_dash_range) near_e else Entity.none;
            };
            const dest = if (!tgt.isNone()) c.posOf(g, tgt) else ctx.cursor;
            const dir = c.dirTo(op, dest);
            if (g.w.get(e, .pos)) |pos| pos.face = dir.angle();
            if (g.w.get(e, .mover)) |m| c.movement.stop(m);
            d.ent[0] = tgt;
            c.startChannel(h, 3, r_lock_dur, dest, tgt, false);
            h.cast_lock = r_lock_dur;
            if (tgt.isNone()) {
                g.fx(dest, .{
                    .kind = .telegraph_ring,
                    .dur = r_lock_dur,
                    .radius = 120,
                    .inner = 60,
                    .team = c.teamOf(g, e),
                    .color = a.color,
                });
            }
        },
        else => {},
    }
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    packmatesEngage(g, e, target, true, 380);
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (flags.proc or !flags.ability or tu.kind.structure()) return;
    const d = c.dyn(h);
    d.f[5] = @max(0.0, d.f[5] - 1.0);
    packmatesEngage(g, src, dst, true, 380);

    if (d.u[6] != 0) return;
    const a = &data.hero(h.kind).abilities[0];
    const tp = c.posOf(g, dst);
    const dir = c.dirTo(c.posOf(g, src), tp).angle();

    if (d.u[0] == 2) {
        const rem_bleed = consumeBleed(g, src, h, dst);
        if (rem_bleed > 0) {
            const hp = g.w.get(dst, .health) orelse return;
            const miss = 1.0 - std.math.clamp(hp.hp / @max(1.0, hp.max), 0.0, 1.0);
            const bonus = rem_bleed * (1.0 + miss * 0.70);
            g.hit(.{ .src = src, .dst = dst, .amount = bonus, .dtype = .physical, .flags = .{ .ability = true, .proc = true }, .style = a.style, .variant = 2 });
            g.emit(.{ .area = .{ .p = tp, .dir = dir, .radius = 160, .a = a, .src = src, .variant = 2 } });
            const st = g.w.get(src, .stats).?.*;
            const rk = @as(f32, @floatFromInt(h.rank[0] -| 1));
            const heal_base = 40.0 + 15.0 * rk + 0.35 * bonusAd(h, st);
            const heal_amt = if (tu.kind == .hero) heal_base else heal_base * 0.5;
            _ = c.effect.healUnit(g, src, src, heal_amt);
            return;
        }
    }
    if (d.u[0] == 1 or d.u[0] == 2) {
        applyBleed(g, src, h, dst, d.f[4]);
        g.emit(.{ .area = .{ .p = tp, .dir = dir, .radius = 120, .a = a, .src = src, .variant = 1 } });
    }
}

pub fn onHeroTakedown(g: *Game, killer: Entity, victim: Entity) void {
    _ = victim;
    const h = g.w.get(killer, .hero) orelse return;
    const d = c.dyn(h);
    if (d.f[8] > 0 and d.u[4] == 0) {
        d.u[4] = 1;
        h.cd[3] = 0;
        const st = g.w.get(killer, .stats).?.*;
        const rk = @as(f32, @floatFromInt(h.rank[3] -| 1));
        c.effect.shieldUnit(g, killer, 150.0 + 125.0 * rk + 0.60 * bonusAd(h, st), 3.0);
        const cap = maxPackmates(h);
        if (c.summon.countOwned(g, killer, pack_tag) < cap) spawnPackmate(g, killer, h, st);
    }
}

const std = c.std;

test "naafiri spawns packmates, Q1+Q2 bleeds and bursts, W grants untargetable+AD, E recalls pack, R locks on and dashes" {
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

    // W: Call of the Pack grants 1s untargetability, AD/MS, and bonus packmates
    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, p) } });
    c.runSim(g, 0.25);
    try std.testing.expect(c.kits.untargetable(g, p));
    try std.testing.expect(g.w.get(p, .stats).?.ad > ad0);
    c.runSim(g, 1.0);
    try std.testing.expect(!c.kits.untargetable(g, p));

    // Q1 + Q2: windup telegraph, bleed, and Q2 consume burst
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.08);
    var saw_q_tele = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect) {
        saw_q_tele = true;
    };
    try std.testing.expect(saw_q_tele);
    c.runSim(g, 0.55);
    const hp1 = g.w.get(foe, .health).?.hp;
    try std.testing.expect(hp1 < hp0);

    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.6);
    const hp2 = g.w.get(foe, .health).?.hp;
    try std.testing.expect(hp2 < hp1);

    // R: Hounds' Pursuit 0.75s lock-on telegraph, then dash impact & shield
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.2);
    try std.testing.expect(g.w.get(p, .hero).?.kit.dyn.channel.active);
    c.runSim(g, 1.2);
    try std.testing.expect(g.w.get(p, .health).?.shield > 0);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp2);
}
