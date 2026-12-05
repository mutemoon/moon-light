//! Ekko, the Boy Who Shattered Time — mobile AP skirmisher/assassin with time-rewind ultimate.
const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const q_speed: f32 = 1650;
const q_snap_speed: f32 = 1800;
const q_field_dur: f32 = 1.5;
const q_field_radius: f32 = 175;
const w_delay: f32 = 3.0;
const w_radius: f32 = 375;
const w_stun_dur: f32 = 2.25;
const w_slow_amt: f32 = 0.40;
const e_dash_range: f32 = 325;
const e_dash_speed: f32 = 1150;
const e_extra_range: f32 = 425;
const e_buff_dur: f32 = 3.0;
const r_sample_dt: f32 = 0.85;
const r_radius: f32 = 375;
const ring_slots: usize = 5;

pub const def: data.HeroDef = .{
    .name = "Ekko",
    .title = "The Boy Who Shattered Time",
    .role = "Assassin",
    .lore = "A prodigy from the fractured alleys who bends seconds back on themselves to turn every misstep into an opening.",
    .passive = .{
        "Z-Drive Resonance",
        "Every 3rd basic attack or ability hit on the same target deals bonus magic damage; triggering on a hero grants a massive burst of movement speed.",
    },
    .base = .{
        .hp = 655,
        .mp = 280,
        .hp_regen = 9.0,
        .mp_regen = 1.6,
        .ad = 58,
        .armor = 32,
        .mr = 32,
        .attack_speed = 0.688,
        .ms = 340,
        .range = 125,
    },
    .per = .{
        .hp = 99,
        .mp = 70,
        .hp_regen = 0.9,
        .mp_regen = 0.8,
        .ad = 3.0,
        .armor = 4.2,
        .mr = 2.05,
        .as_pct = 0.033,
    },
    .projectile_speed = 0,
    .visual_base = .glint,
    .abilities = .{
        .{
            .name = "Timewinder",
            .desc = "Throws a temporal device that deals magic damage, expands into a 1.5s slowing field at max range, then snaps back for higher return magic damage.",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 9,
            .cd_per = 0.5,
            .mana = 50,
            .dmg = 80,
            .dmg_per = 15,
            .ap = 0.30,
            .dtype = .magic,
            .range = 1000,
            .radius = 65,
            .speed = q_speed,
            .pierce = true,
            .windup = 0.25,
            .recover = 0.08,
        },
        .{
            .name = "Parallel Convergence",
            .desc = "Passive: basic attacks deal missing-health magic damage to targets below 30% HP. Active: opens a 3s delayed slowing sphere; stepping inside on detonation shields Ekko and stuns enemies for 2.25s.",
            .kind = .special,
            .style = .zone_magic,
            .cd = 22,
            .cd_per = 2,
            .mana = 30,
            .dtype = .magic,
            .range = 1600,
            .radius = w_radius,
            .delay = w_delay,
            .windup = 0.25,
            .recover = 0.08,
        },
        .{
            .name = "Phase Dive",
            .desc = "Dashes 325 units toward the cursor and empowers Ekko's next basic attack to blink onto a target within 425 extra range for bonus magic damage.",
            .kind = .special,
            .style = .dash_strike,
            .cd = 9,
            .cd_per = 0.5,
            .mana = 40,
            .dmg = 50,
            .dmg_per = 25,
            .ap = 0.40,
            .dtype = .magic,
            .range = e_dash_range,
            .speed = e_dash_speed,
            .windup = 0.05,
            .recover = 0.05,
        },
        .{
            .name = "Chronobreak",
            .desc = "Becomes briefly untargetable, rewinds 4 seconds back along his timeline, restores health scaling with recent damage taken, and blasts nearby enemies for massive magic damage.",
            .kind = .special,
            .style = .ult_burst,
            .cd = 110,
            .cd_per = 30,
            .mana = 100,
            .dmg = 200,
            .dmg_per = 150,
            .ap = 1.75,
            .dtype = .magic,
            .radius = r_radius,
            .windup = 0.25,
            .recover = 0.1,
        },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .rabadons, .zhonyas, .riftmaker, .void_staff },
};

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    const r: f32 = @floatFromInt(h.rank[slot] -| 1);
    return switch (slot) {
        0 => 50.0 + 10.0 * r,
        1 => 30.0 + 5.0 * r,
        2 => 40.0 + 5.0 * r,
        3 => 100.0,
        else => 0.0,
    };
}

pub fn extraRange(h: *const comp.Hero) f32 {
    return if (c.dynConst(h).f[7] > 0) e_extra_range else 0;
}

pub fn empoweredAttack(g: *const Game, e: Entity, h: *const comp.Hero) bool {
    _ = g;
    _ = e;
    return c.dynConst(h).f[7] > 0;
}

pub fn untargetable(g: *const Game, e: Entity, h: *const comp.Hero) bool {
    if (!g.w.get(e, .unit).?.alive) return false;
    return h.cast.slot == 3;
}

pub fn onIncomingCc(g: *const Game, dst: Entity, h: *comp.Hero, cc: data.Cc) bool {
    _ = g;
    _ = dst;
    _ = cc;
    return h.cast.slot == 3;
}

pub fn onHurt(g: *Game, e: Entity, h: *comp.Hero, max_hp: f32, dealt: f32, dtype: data.DamageType) void {
    _ = g;
    _ = e;
    _ = max_hp;
    _ = dtype;
    c.dyn(h).recast.full_cd += dealt;
}

pub fn onDeath(g: *Game, e: Entity, h: *comp.Hero) void {
    _ = g;
    _ = e;
    c.dyn(h).* = .{};
}

fn getRing(d: *const c.kits.DynState, idx: usize) Vec2 {
    return switch (idx % ring_slots) {
        0 => d.pt[1],
        1 => d.pt[2],
        2 => d.pt[3],
        3 => Vec2.init(d.f[8], d.f[9]),
        4 => Vec2.init(d.f[10], d.f[11]),
        else => unreachable,
    };
}

fn setRing(d: *c.kits.DynState, idx: usize, p: Vec2) void {
    switch (idx % ring_slots) {
        0 => d.pt[1] = p,
        1 => d.pt[2] = p,
        2 => d.pt[3] = p,
        3 => {
            d.f[8] = p.x;
            d.f[9] = p.y;
        },
        4 => {
            d.f[10] = p.x;
            d.f[11] = p.y;
        },
        else => unreachable,
    }
}

fn ensureRingInit(d: *c.kits.DynState, p: Vec2) void {
    if ((d.u[7] & 0x80) != 0) return;
    for (0..ring_slots) |i| setRing(d, i, p);
    d.u[7] = 0x80;
    d.stacks.timer = r_sample_dt;
    d.recast.full_cd = 0;
}

fn releasePendingQ(g: *Game, e: Entity, d: *c.kits.DynState) void {
    var q = g.w.query(&.{ .proj, .pos });
    while (q.next()) |r| {
        const p = r.get(.proj);
        if (!p.src.eql(e) or p.mode != .boomerang_back or p.speed > 0) continue;
        p.speed = q_snap_speed;
        p.width = 75;
        p.dmg = d.f[5];
        p.nhits = 0;
        p.hits = @splat(.none);
    }
    d.u[4] = 0;
    d.f[4] = 0;
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const pos = g.w.get(e, .pos).?;

    // Maintain 4s Chronobreak position ring buffer & recent damage decay.
    ensureRingInit(d, pos.p);
    d.recast.full_cd = @max(0.0, d.recast.full_cd * (1.0 - c.dt * 0.25));
    d.stacks.timer -= c.dt;
    if (d.stacks.timer <= 0) {
        d.stacks.timer += r_sample_dt;
        const idx: usize = d.u[7] & 0x07;
        setRing(d, idx, pos.p);
        d.u[7] = 0x80 | @as(u8, @intCast((idx + 1) % ring_slots));
    }

    // Decay passive stack / lockout timers.
    for (0..4) |i| {
        if (d.u[i] > 0) {
            d.f[i] -= c.dt;
            if (d.f[i] <= 0 or g.aliveUnit(d.ent[i]) == null) {
                d.ent[i] = .none;
                d.u[i] = 0;
                d.f[i] = 0;
            }
        }
    }

    // Decay E empowered attack window.
    if (d.f[7] > 0) d.f[7] = @max(0.0, d.f[7] - c.dt);

    // Handle Q Timewinder max-range 1.5s slowing field before snap-back.
    if (d.u[4] == 1 or d.u[4] == 2) {
        var found_proj = false;
        var q = g.w.query(&.{ .proj, .pos });
        while (q.next()) |r| {
            const p = r.get(.proj);
            if (!p.src.eql(e)) continue;
            if (p.mode == .boomerang_out) {
                found_proj = true;
                break;
            }
            if (p.mode == .boomerang_back) {
                found_proj = true;
                const proj_p = r.get(.pos).p;
                if (d.u[4] == 1) {
                    d.u[4] = 2;
                    d.f[4] = q_field_dur;
                    p.speed = 0;
                    p.dmg = 0;
                    p.nhits = @intCast(p.hits.len);
                    g.fx(proj_p, .{ .kind = .ring, .dur = q_field_dur, .radius = q_field_radius, .color = data.hero(h.kind).color });
                } else {
                    const slow_amt = 0.40 + 0.05 * @as(f32, @floatFromInt(d.u[5] -| 1));
                    const targets = c.effect.queryCircle(g, e, c.teamOf(g, e), proj_p, q_field_radius, .{});
                    for (targets.slice()) |tgt| {
                        _ = c.effect.applyCc(g, e, tgt, .slow, 0.25, slow_amt);
                    }
                    d.f[4] -= c.dt;
                    if (d.f[4] <= 0) {
                        p.speed = q_snap_speed;
                        p.width = 75;
                        p.dmg = d.f[5];
                        p.nhits = 0;
                        p.hits = @splat(.none);
                        d.u[4] = 0;
                        d.f[4] = 0;
                    }
                }
                break;
            }
        }
        if (!found_proj) {
            d.u[4] = 0;
            d.f[4] = 0;
        }
    }

    // Handle W Parallel Convergence delayed sphere.
    if (d.u[6] > 0) {
        d.f[6] -= c.dt;
        const targets = c.effect.queryCircle(g, e, c.teamOf(g, e), d.pt[0], w_radius, .{});
        for (targets.slice()) |tgt| {
            _ = c.effect.applyCc(g, e, tgt, .slow, 0.25, w_slow_amt);
        }
        if (d.f[6] <= 0) {
            const w_rank = d.u[6];
            d.u[6] = 0;
            d.f[6] = 0;
            const u = g.w.get(e, .unit).?;
            const st = g.w.get(e, .stats).?.*;
            const w_abi = &data.hero(h.kind).abilities[1];
            g.fx(d.pt[0], .{ .kind = .burst, .dur = 0.4, .radius = w_radius, .color = w_abi.color });
            if (pos.p.dist(d.pt[0]) <= w_radius + u.radius) {
                const sh = 100.0 + 20.0 * @as(f32, @floatFromInt(w_rank -| 1)) + 1.50 * st.ap;
                c.effect.shieldUnit(g, e, sh, 2.0);
                _ = c.circleHit(g, e, d.pt[0], w_radius, w_abi, 0, .stun, w_stun_dur, 0, .{});
            }
        }
    }
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    var mod: c.kit_api.BasicAttackMod = .{};
    const tu = g.w.get(target, .unit) orelse return mod;
    if (tu.kind.structure()) return mod;
    const st = g.w.get(e, .stats).?.*;
    const d = c.dynConst(h);

    // W passive: missing-HP bonus magic damage against targets below 30% HP.
    if (h.rank[1] > 0) {
        if (g.w.get(target, .health)) |thp| {
            if (thp.hp < thp.max * 0.30) {
                const pct = 0.03 + 0.03 * (st.ap / 100.0);
                var bonus = @max(15.0, (thp.max - thp.hp) * pct);
                if (tu.kind.wild()) bonus = @min(bonus, 150.0);
                mod.magic_bonus += bonus;
            }
        }
    }

    // E Phase Dive empowered attack.
    if (d.f[7] > 0) {
        const e_rank = h.rank[2];
        const e_dmg = 50.0 + 25.0 * @as(f32, @floatFromInt(e_rank -| 1)) + 0.40 * st.ap;
        mod.magic_bonus += e_dmg;
        mod.hit_style = .dash_strike;
    }

    return mod;
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const d = c.dyn(h);
    if (d.f[7] <= 0) return;
    d.f[7] = 0;

    const tp = g.w.get(target, .pos) orelse return;
    const pos = g.w.get(e, .pos) orelse return;
    const u = g.w.get(e, .unit) orelse return;
    const tu = g.w.get(target, .unit) orelse return;
    const gap = u.radius + tu.radius + 20.0;
    if (pos.p.dist(tp.p) > gap + 20.0) {
        const from_target = c.dirTo(tp.p, pos.p);
        const dest = c.kits.clampPos(g, e, g.nav.snap(tp.p.add(from_target.mul(gap))));
        g.flash(pos.p, e, .blink);
        pos.p = dest;
        pos.prev = dest;
        pos.face = c.dirTo(dest, tp.p).angle();
        if (g.w.get(e, .mover)) |m| c.movement.stop(m);
        g.flash(dest, e, .blink);
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (flags.proc or tu.kind.structure()) return;
    if (!flags.basic and !flags.ability) return;

    const d = c.dyn(h);
    var slot: ?usize = null;
    var free: ?usize = null;
    var non_hero: ?usize = null;
    for (0..4) |i| {
        if (d.ent[i].eql(dst)) {
            slot = i;
            break;
        }
        if (d.u[i] == 0 or d.ent[i].isNone()) {
            if (free == null) free = i;
        } else if (tu.kind == .hero) {
            if (g.w.get(d.ent[i], .unit)) |eu| {
                if (eu.kind != .hero and non_hero == null) non_hero = i;
            } else if (non_hero == null) {
                non_hero = i;
            }
        }
    }

    const idx = slot orelse free orelse (if (tu.kind == .hero) (non_hero orelse 0) else return);
    if (!d.ent[idx].eql(dst)) {
        d.ent[idx] = dst;
        d.u[idx] = 0;
        d.f[idx] = 0;
    }
    if (d.u[idx] >= 3) return;
    d.u[idx] += 1;
    if (d.u[idx] < 3) {
        d.f[idx] = 4.0;
        return;
    }

    // 3rd Resonance stack triggered!
    d.f[idx] = 5.0;
    const st = g.w.get(src, .stats).?.*;
    var bonus = c.effect.levelLerp(h.level, 30.0, 150.0) + 0.80 * st.ap;
    if (tu.kind.wild()) bonus = @min(bonus * 2.0, 600.0);
    g.hit(.{ .src = src, .dst = dst, .amount = bonus, .dtype = .magic, .flags = .{ .proc = true }, .style = .bolt_magic });

    if (tu.kind == .hero) {
        if (g.w.get(src, .buffs)) |sb| {
            const ms_pct = c.effect.levelLerp(h.level, 0.50, 0.80);
            const ms_dur = c.effect.levelLerp(h.level, 2.0, 3.0);
            sb.add(.{ .kind = .ms, .value = ms_pct, .time = ms_dur });
        }
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const p = c.posOf(g, e);
    const a = ctx.spell.def;

    switch (ctx.slot) {
        0 => {
            if (d.u[4] == 2) releasePendingQ(g, e, d);
            const dir = c.dirTo(p, ctx.cursor);
            const rad: f32 = if (g.w.get(e, .unit)) |u| u.radius else 0;
            const r = ctx.spell.rank;
            const ret_dmg = 40.0 + 25.0 * @as(f32, @floatFromInt(r -| 1)) + 0.60 * ctx.stats.ap;
            d.u[4] = 1;
            d.u[5] = r;
            d.f[5] = ret_dmg;
            _ = c.projectile.spawnBoomerang(g, .{
                .src = e,
                .team = c.teamOf(g, e),
                .start = p.add(dir.mul(rad)),
                .dir = dir,
                .speed = q_speed,
                .range = a.range,
                .width = a.radius,
                .dmg = ctx.dmg,
                .return_dmg = ret_dmg,
                .dtype = .magic,
                .return_dtype = .magic,
                .pierce = true,
                .ability = a,
                .color = a.color,
            });
        },
        1 => {
            const to = ctx.cursor.sub(p);
            const dir = to.norm();
            const target_p = c.kits.clampPos(g, e, p.add(dir.mul(@min(to.len(), a.range))));
            d.pt[0] = target_p;
            d.f[6] = w_delay;
            d.u[6] = ctx.spell.rank;
            g.fx(target_p, .{ .kind = .ring, .dur = w_delay, .radius = w_radius, .color = a.color });
        },
        2 => {
            _ = c.effect.dashUnit(g, e, .{
                .cursor = ctx.cursor,
                .range = e_dash_range,
                .speed = e_dash_speed,
                .wall_mode = .cross_if_landable,
            });
            d.f[7] = e_buff_dur;
            if (g.w.get(e, .attack)) |at| at.cd = 0;
        },
        3 => {
            ensureRingInit(d, p);
            const raw_dst = getRing(d, d.u[7] & 0x07);
            const dest = c.kits.clampPos(g, e, g.nav.snap(raw_dst));
            const pos = g.w.get(e, .pos).?;
            g.flash(pos.p, e, .teleport);
            pos.p = dest;
            pos.prev = dest;
            if (g.w.get(e, .mover)) |m| c.movement.stop(m);
            g.flash(dest, e, .teleport);

            const base_heal = 100.0 + 50.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + 0.60 * ctx.stats.ap;
            const hp_max = if (g.w.get(e, .health)) |hp| hp.max else 1000.0;
            const dmg_scale = 1.0 + 3.0 * @min(1.0, d.recast.full_cd / @max(1.0, hp_max));
            _ = c.effect.healUnit(g, e, e, base_heal * dmg_scale);

            g.emit(.{ .area = .{ .p = dest, .dir = 0, .radius = r_radius, .a = a, .src = e } });
            _ = c.circleHit(g, e, dest, r_radius, a, ctx.dmg, .none, 0, 0, .{});
        },
        else => {},
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    if (slot == 3) {
        const my_hp = g.w.get(e, .health) orelse return false;
        const d = c.dynConst(h);
        const ghost = getRing(d, d.u[7] & 0x07);
        const ghost_hit = tp.dist(ghost) <= r_radius * 0.9;
        if (my_hp.hp < my_hp.max * 0.45 or (ghost_hit and ehp.hp < ehp.max * 0.75)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
            return true;
        }
        return false;
    }
    return c.standardAiCombo(g, e, h, st, p, slot, a, tp, vel, dist, ehp);
}

test "ekko kit mechanics: passive resonance, Q boomerang field, W stun/shield, E blink, R rewind" {
    const g = try c.testDuel(.ekko);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);

    const spot = c.posOf(g, p);
    g.teleport(foe, spot.add(.{ .x = 400, .y = 0 }));
    g.tick();

    const foe_hp = g.w.get(foe, .health).?;
    const hp0 = foe_hp.hp;

    // Cast Q toward foe -> hits outbound, expands at max range slowing, snaps back for return dmg + passive 3rd hit?
    // Let's test Q outbound + linger slow + return damage.
    g.command(p, .{ .cast = .{ .slot = 0, .at = spot.add(.{ .x = 400, .y = 0 }) } });
    c.runSim(g, 1.0);
    const hp_after_q_out = foe_hp.hp;
    try c.std.testing.expect(hp_after_q_out < hp0);

    // Move foe to max range of Q (1000 units) to verify 1.5s slowing field and snapback return dmg.
    g.teleport(foe, spot.add(.{ .x = 1000, .y = 0 }));
    c.runSim(g, 0.3);
    try c.std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
    c.runSim(g, 1.8);
    try c.std.testing.expect(foe_hp.hp < hp_after_q_out);

    // Test E dash + blink attack + 3rd hit Passive Resonance MS burst!
    g.teleport(foe, spot.add(.{ .x = 550, .y = 0 }));
    g.tick();
    const hp_before_e = foe_hp.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = spot.add(.{ .x = 300, .y = 0 }) } });
    c.runSim(g, 0.4);
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.6);
    try c.std.testing.expect(foe_hp.hp < hp_before_e);
    try c.std.testing.expect(g.w.get(p, .buffs).?.has(.ms));

    // Test W delayed zone + Ekko inside -> shield + 2.25s stun!
    const w_spot = c.posOf(g, p);
    g.teleport(foe, w_spot.add(.{ .x = 120, .y = 0 }));
    g.command(p, .{ .cast = .{ .slot = 1, .at = w_spot } });
    c.runSim(g, 3.4);
    try c.std.testing.expect(g.w.get(p, .buffs).?.has(.shield));
    try c.std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));

    // Test R Chronobreak rewind + heal + AoE blast!
    const anchor = c.posOf(g, p);
    c.runSim(g, 0.5);
    g.teleport(foe, anchor.add(.{ .x = 80, .y = 0 }));
    g.teleport(p, anchor.add(.{ .x = 900, .y = 0 }));
    const php = g.w.get(p, .health).?;
    g.hit(.{ .src = foe, .dst = p, .amount = 600, .dtype = .magic, .flags = .{ .ability = true } });
    g.tick();
    const hp_hurt = php.hp;
    const foe_before_r = foe_hp.hp;

    g.command(p, .{ .cast = .{ .slot = 3, .at = anchor } });
    c.runSim(g, 0.4);
    try c.std.testing.expect(c.posOf(g, p).dist(anchor) < 120);
    try c.std.testing.expect(php.hp > hp_hurt);
    try c.std.testing.expect(foe_hp.hp < foe_before_r);
}
