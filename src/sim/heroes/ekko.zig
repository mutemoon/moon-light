//! Ekko, the Boy Who Shattered Time — mobile AP skirmisher/assassin with time-rewind ultimate.
const c = @import("common.zig");
const style = @import("../../style.zig");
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
const r_sample_dt: f32 = 0.90;
const r_radius: f32 = 375;
const ring_slots: usize = 4;
const w_clone_tag: u8 = 1;
const w_orb_cast_t: f32 = 0.65;
const w_orb_flight_t: f32 = 1.10;
const w_dome_ignite_t: f32 = 1.75;
const w_orb_arc_h: f32 = 2.8;
const flag_init: u8 = 0x80;
const flag_w_orb: u8 = 0x40;
const flag_q_tele: u8 = 0x20;
const flag_w_dome: u8 = 0x10;
const ring_idx_mask: u8 = 0x03;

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
        0 => d.pt[2],
        1 => d.pt[3],
        2 => Vec2.init(d.f[8], d.f[9]),
        3 => Vec2.init(d.f[10], d.f[11]),
        else => unreachable,
    };
}

fn setRing(d: *c.kits.DynState, idx: usize, p: Vec2) void {
    switch (idx % ring_slots) {
        0 => d.pt[2] = p,
        1 => d.pt[3] = p,
        2 => {
            d.f[8] = p.x;
            d.f[9] = p.y;
        },
        3 => {
            d.f[10] = p.x;
            d.f[11] = p.y;
        },
        else => unreachable,
    }
}

fn ensureRingInit(d: *c.kits.DynState, p: Vec2) void {
    if ((d.u[7] & flag_init) != 0) return;
    for (0..ring_slots) |i| setRing(d, i, p);
    d.u[7] = flag_init;
    d.stacks.timer = r_sample_dt;
    d.recast.full_cd = 0;
}

fn ghostDest(d: *const c.kits.DynState) Vec2 {
    const idx: usize = d.u[7] & ring_idx_mask;
    const p0 = getRing(d, idx);
    const p1 = getRing(d, (idx + 1) % ring_slots);
    const frac = c.std.math.clamp(1.0 - d.stacks.timer / r_sample_dt, 0.0, 1.0);
    return p0.lerp(p1, frac);
}

fn setPassiveMark(g: *Game, src: Entity, dst: Entity, stacks: u8) void {
    const bf = g.w.get(dst, .buffs) orelse return;
    var found: ?*comp.Buff = null;
    for (&bf.list) |*x| {
        if (x.kind == .stats and x.src.eql(src)) {
            found = x;
            break;
        }
    }
    if (stacks > 0 and stacks < 3) {
        const val: f32 = @floatFromInt(stacks);
        if (found) |x| {
            x.value = val;
            x.time = 4.0;
        } else {
            bf.add(.{ .kind = .stats, .value = val, .time = 4.0, .src = src });
        }
    } else if (found) |x| {
        x.* = .{};
        bf.settle();
    }
}

fn releasePendingQ(g: *Game, e: Entity, d: *c.kits.DynState) void {
    var q = g.w.query(&.{ .proj, .pos });
    while (q.next()) |r| {
        const p = r.get(.proj);
        if (!p.src.eql(e) or p.mode != .boomerang_back or p.speed > 0) continue;
        p.no_collide = false;
        p.speed = q_snap_speed;
        p.width = 75;
        p.dmg = d.f[5];
        p.nhits = 0;
        p.hits = @splat(.none);
        p.vfx_variant = 1;
    }
    g.fields.clearSlot(g, e, 0);
    d.u[4] = 0;
    d.f[4] = 0;
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const pos = g.w.get(e, .pos).?;

    // Maintain 4s Chronobreak position ring buffer & live interpolated timeline ghost at d.pt[1].
    ensureRingInit(d, pos.p);
    d.recast.full_cd = @max(0.0, d.recast.full_cd * (1.0 - c.dt * 0.25));
    d.stacks.timer -= c.dt;
    if (d.stacks.timer <= 0) {
        d.stacks.timer += r_sample_dt;
        const idx: usize = d.u[7] & ring_idx_mask;
        setRing(d, idx, pos.p);
        d.u[7] = (d.u[7] & ~ring_idx_mask) | @as(u8, @intCast((idx + 1) % ring_slots));
    }
    d.pt[1] = if (h.rank[3] > 0 and h.cd[3] <= 0) ghostDest(d) else .{};

    // Emit short linear skillshot telegraph during Q windup.
    if (h.cast.slot == 0 and h.cast.t > 0) {
        if ((d.u[7] & flag_q_tele) == 0) {
            d.u[7] |= flag_q_tele;
            const q_abi = &data.hero(h.kind).abilities[0];
            const dir = c.dirTo(pos.p, h.cast.at);
            g.fx(pos.p, .{
                .kind = .telegraph_rect,
                .dur = h.cast.t + c.dt,
                .radius = q_abi.range,
                .width = q_abi.radius,
                .dir = dir.angle(),
                .to = pos.p.add(dir.mul(q_abi.range)),
                .team = c.teamOf(g, e),
                .color = style.vfx_pal.ice,
            });
        }
    } else {
        d.u[7] &= ~flag_q_tele;
    }

    // Cancel pending W hologram clone if W windup was interrupted.
    if (h.cast.slot != 1 and d.u[6] == 0) {
        c.summon.killOldest(g, e, w_clone_tag, 0);
    }

    // Decay passive stack / lockout timers.
    for (0..4) |i| {
        if (d.u[i] > 0) {
            d.f[i] -= c.dt;
            if (d.f[i] <= 0 or g.aliveUnit(d.ent[i]) == null) {
                if (g.aliveUnit(d.ent[i]) != null) setPassiveMark(g, e, d.ent[i], 0);
                d.ent[i] = .none;
                d.u[i] = 0;
                d.f[i] = 0;
            }
        }
    }

    // Decay E empowered attack window.
    if (d.f[7] > 0) d.f[7] = @max(0.0, d.f[7] - c.dt);

    // Handle Q Timewinder max-range 1.5s slowing field before snap-back & catch.
    if (d.u[4] >= 1 and d.u[4] <= 3) {
        var found_proj = false;
        var q = g.w.query(&.{ .proj, .pos });
        const q_abi = &data.hero(h.kind).abilities[0];
        while (q.next()) |r| {
            const p = r.get(.proj);
            if (!p.src.eql(e) or p.vfx_slot == 1) continue;
            if (p.mode == .boomerang_out) {
                found_proj = true;
                break;
            }
            if (p.mode == .boomerang_back) {
                found_proj = true;
                if (d.u[4] == 3) break;
                const proj_p = r.get(.pos).p;
                if (d.u[4] == 1) {
                    d.u[4] = 2;
                    d.f[4] = q_field_dur;
                    p.speed = 0;
                    p.dmg = 0;
                    p.no_collide = true;
                    p.nhits = @intCast(p.hits.len);
                    g.fields.clearSlot(g, e, 0);
                    if (g.fields.spawnGroundZone(e, c.teamOf(g, e), proj_p, q_field_radius, q_field_dur, 0, 0, .magic)) |fidx| {
                        g.fields.list[fidx].slot = 0;
                        g.fields.list[fidx].charge_dur = q_field_dur;
                    }
                    g.emit(.{ .area = .{ .p = proj_p, .dir = p.dir.angle(), .radius = q_field_radius, .a = q_abi, .src = e, .variant = 0 } });
                } else {
                    const slow_amt = 0.40 + 0.05 * @as(f32, @floatFromInt(d.u[5] -| 1));
                    const targets = c.effect.queryCircle(g, e, c.teamOf(g, e), proj_p, q_field_radius, .{});
                    for (targets.slice()) |tgt| {
                        _ = c.effect.applyCc(g, e, tgt, .slow, 0.25, slow_amt);
                    }
                    d.f[4] -= c.dt;
                    if (d.f[4] <= 0) {
                        p.no_collide = false;
                        p.speed = q_snap_speed;
                        p.width = 75;
                        p.dmg = d.f[5];
                        p.nhits = 0;
                        p.hits = @splat(.none);
                        p.vfx_variant = 1;
                        g.fields.clearSlot(g, e, 0);
                        g.emit(.{ .area = .{ .p = proj_p, .dir = p.dir.angle(), .radius = q_field_radius, .a = q_abi, .src = e, .variant = 1 } });
                        d.u[4] = 3;
                        d.f[4] = 0;
                    }
                }
                break;
            }
        }
        if (!found_proj) {
            if (d.u[4] == 3) {
                g.emit(.{ .area = .{ .p = pos.p, .dir = pos.face, .radius = 95, .a = q_abi, .src = e, .variant = 2 } });
            }
            g.fields.clearSlot(g, e, 0);
            d.u[4] = 0;
            d.f[4] = 0;
        }
    }

    // Handle W Parallel Convergence: hologram orb lob, 1.75s dome convergence, and 3s detonation.
    if (d.u[6] > 0) {
        d.f[6] -= c.dt;
        const team = c.teamOf(g, e);
        const w_abi = &data.hero(h.kind).abilities[1];

        var clone_pos: ?Vec2 = null;
        if (c.summon.findOwned(g, e, w_clone_tag)) |clone_e| {
            if (g.w.get(clone_e, .order)) |ord| ord.* = .{};
            if (g.w.get(clone_e, .pos)) |cp| {
                clone_pos = cp.p;
                cp.face = c.dirTo(cp.p, d.pt[0]).angle();
            }
        }

        if ((d.u[7] & flag_w_orb) == 0 and d.f[6] <= w_delay - w_orb_cast_t) {
            d.u[7] |= flag_w_orb;
            const orb_start = clone_pos orelse pos.p.sub(Vec2.fromAngle(pos.face).mul(40.0));
            const orb_dir = c.dirTo(orb_start, d.pt[0]);
            const orb_dist = @max(20.0, orb_start.dist(d.pt[0]));
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = team,
                .start = orb_start,
                .dir = orb_dir,
                .speed = orb_dist / w_orb_flight_t,
                .range = orb_dist,
                .width = 30,
                .dmg = 0,
                .blockable = false,
                .reflectable = false,
                .no_collide = true,
                .arc_h = w_orb_arc_h,
                .vfx_slot = 1,
                .ability = w_abi,
                .color = style.vfx_pal.ice,
            });
        }

        if ((d.u[7] & flag_w_dome) == 0 and d.f[6] <= w_delay - w_dome_ignite_t) {
            d.u[7] |= flag_w_dome;
            g.emit(.{ .area = .{ .p = d.pt[0], .dir = 0, .radius = w_radius, .a = w_abi, .src = e, .variant = 2 } });
        }

        const targets = c.effect.queryCircle(g, e, team, d.pt[0], w_radius, .{});
        for (targets.slice()) |tgt| {
            _ = c.effect.applyCc(g, e, tgt, .slow, 0.25, w_slow_amt);
        }
        if (d.f[6] <= 0) {
            const w_rank = d.u[6];
            d.u[6] = 0;
            d.f[6] = 0;
            g.fields.clearSlot(g, e, 1);
            c.summon.killOldest(g, e, w_clone_tag, 0);
            const u = g.w.get(e, .unit).?;
            const st = g.w.get(e, .stats).?.*;
            const inside = pos.p.dist(d.pt[0]) <= w_radius + u.radius;
            g.emit(.{ .area = .{ .p = d.pt[0], .dir = 0, .radius = w_radius, .a = w_abi, .src = e, .variant = if (inside) 1 else 0 } });
            if (inside) {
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
    const e_abi = &data.hero(h.kind).abilities[2];
    const gap = u.radius + tu.radius + 20.0;
    if (pos.p.dist(tp.p) > gap + 20.0) {
        const origin = pos.p;
        const from_target = c.dirTo(tp.p, origin);
        const dest = c.kits.clampPos(g, e, g.nav.snap(tp.p.add(from_target.mul(gap))));
        const blink_dir = c.dirTo(origin, tp.p).angle();
        pos.p = dest;
        pos.prev = dest;
        pos.face = c.dirTo(dest, tp.p).angle();
        if (g.w.get(e, .mover)) |m| c.movement.stop(m);
        g.emit(.{ .area = .{ .p = origin, .dir = blink_dir, .radius = @max(60.0, origin.dist(dest)), .a = e_abi, .src = e, .variant = 1 } });
    } else {
        pos.face = c.dirTo(pos.p, tp.p).angle();
    }
    g.emit(.{ .area = .{ .p = tp.p, .dir = pos.face, .radius = 155, .a = e_abi, .src = e, .variant = 0 } });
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
        if (g.aliveUnit(d.ent[idx]) != null) setPassiveMark(g, src, d.ent[idx], 0);
        d.ent[idx] = dst;
        d.u[idx] = 0;
        d.f[idx] = 0;
    }
    if (d.u[idx] >= 3) return;
    d.u[idx] += 1;
    if (d.u[idx] < 3) {
        d.f[idx] = 4.0;
        setPassiveMark(g, src, dst, d.u[idx]);
        return;
    }

    // 3rd Resonance stack triggered!
    d.f[idx] = 5.0;
    setPassiveMark(g, src, dst, 0);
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

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    const d = c.dyn(h);
    const p = c.posOf(g, e);
    if (slot == 1) {
        c.summon.killOldest(g, e, w_clone_tag, 0);
        const face = if (g.w.get(e, .pos)) |ps| ps.face else 0;
        const fwd = Vec2.fromAngle(face);
        const perp = Vec2.init(-fwd.y, fwd.x);
        const ghost_p = c.kits.clampPos(g, e, p.sub(fwd.mul(42.0)).add(perp.mul(36.0)));
        const clone = c.summon.spawn(g, .{
            .owner = e,
            .team = c.teamOf(g, e),
            .kind = .clone,
            .p = ghost_p,
            .hp = 1000,
            .ad = 0,
            .armor = 0,
            .mr = 0,
            .ms = 0,
            .range = 0,
            .attack_speed = 0.01,
            .radius = 40,
            .ttl = 1.9,
            .leash = 0,
            .untargetable = true,
            .tag = w_clone_tag,
        });
        if (g.w.get(clone, .pos)) |cp| cp.face = face;
        return;
    }
    if (slot != 3) return;
    ensureRingInit(d, p);
    const raw_dst = ghostDest(d);
    const dest = c.kits.clampPos(g, e, g.nav.snap(raw_dst));
    const a = &data.hero(h.kind).abilities[3];
    g.fx(dest, .{ .kind = .telegraph_ring, .dur = a.windup, .radius = r_radius, .inner = 0, .team = c.teamOf(g, e), .color = style.vfx_pal.ice });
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
            d.u[7] &= ~(flag_w_orb | flag_w_dome);
            const team = c.teamOf(g, e);
            if (c.summon.findOwned(g, e, w_clone_tag)) |clone_e| {
                const perp = Vec2.init(-dir.y, dir.x);
                const gp = c.kits.clampPos(g, e, g.nav.snap(p.sub(dir.mul(45.0)).add(perp.mul(36.0))));
                if (g.w.get(clone_e, .pos)) |cp| {
                    cp.p = gp;
                    cp.prev = gp;
                    cp.face = c.dirTo(gp, target_p).angle();
                }
            }
            g.fx(target_p, .{ .kind = .telegraph_ring, .dur = w_delay, .radius = w_radius, .inner = 0, .team = team, .color = style.ui.sprout });
            g.fields.clearSlot(g, e, 1);
            if (g.fields.spawnGroundZone(e, team, target_p, w_radius, w_delay, 0, 0, .magic)) |fidx| {
                g.fields.list[fidx].slot = 1;
                g.fields.list[fidx].charge_dur = w_dome_ignite_t;
            }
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
            const raw_dst = ghostDest(d);
            const dest = c.kits.clampPos(g, e, g.nav.snap(raw_dst));
            const pos = g.w.get(e, .pos).?;
            const origin = pos.p;
            pos.p = dest;
            pos.prev = dest;
            if (g.w.get(e, .mover)) |m| c.movement.stop(m);
            if (origin.dist(dest) > 25.0) {
                g.emit(.{ .area = .{ .p = origin, .dir = c.dirTo(origin, dest).angle(), .radius = origin.dist(dest), .a = a, .src = e, .variant = 1 } });
            }

            const base_heal = 100.0 + 50.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + 0.60 * ctx.stats.ap;
            const hp_max = if (g.w.get(e, .health)) |hp| hp.max else 1000.0;
            const dmg_scale = 1.0 + 3.0 * @min(1.0, d.recast.full_cd / @max(1.0, hp_max));
            _ = c.effect.healUnit(g, e, e, base_heal * dmg_scale);

            g.emit(.{ .area = .{ .p = dest, .dir = 0, .radius = r_radius, .a = a, .src = e, .variant = 0 } });
            _ = c.circleHit(g, e, dest, r_radius, a, ctx.dmg, .none, 0, 0, .{});
        },
        else => {},
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    if (slot == 3) {
        const my_hp = g.w.get(e, .health) orelse return false;
        const d = c.dynConst(h);
        const ghost = ghostDest(d);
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

    // Cast Q toward foe -> emits telegraph_rect during windup, hits outbound, expands at max range slowing, snaps back for return dmg.
    g.command(p, .{ .cast = .{ .slot = 0, .at = spot.add(.{ .x = 400, .y = 0 }) } });
    c.runSim(g, 0.10);
    var saw_q_rect = false;
    var fq_q = g.w.query(&.{.fx});
    while (fq_q.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect) {
        saw_q_rect = true;
    };
    try c.std.testing.expect(saw_q_rect);
    c.runSim(g, 0.90);
    const hp_after_q_out = foe_hp.hp;
    try c.std.testing.expect(hp_after_q_out < hp0);

    // Move foe to max range of Q (1000 units) to verify 1.5s slowing field (slot 0) and snapback return dmg.
    g.teleport(foe, spot.add(.{ .x = 1000, .y = 0 }));
    c.runSim(g, 0.3);
    try c.std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
    var has_q_field = false;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.owner.eql(p) and f.slot == 0 and f.left > 0) has_q_field = true;
    }
    try c.std.testing.expect(has_q_field);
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

    // Test W delayed zone (telegraph_ring + clone + arc_h orb + slot 1 field) + Ekko inside -> shield + 2.25s stun!
    const w_spot = c.posOf(g, p);
    g.teleport(foe, w_spot.add(.{ .x = 120, .y = 0 }));
    g.command(p, .{ .cast = .{ .slot = 1, .at = w_spot } });
    c.runSim(g, 0.5);
    try c.std.testing.expectEqual(@as(u8, 1), c.summon.countOwned(g, p, w_clone_tag));
    var saw_w_ring = false;
    var fq_w = g.w.query(&.{.fx});
    while (fq_w.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == w_radius) {
        saw_w_ring = true;
    };
    try c.std.testing.expect(saw_w_ring);
    var saw_w_field = false;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.owner.eql(p) and f.slot == 1 and f.left > 0) saw_w_field = true;
    }
    try c.std.testing.expect(saw_w_field);
    c.runSim(g, 0.5);
    var saw_w_orb = false;
    var pq_w = g.w.query(&.{.proj});
    while (pq_w.next()) |pr| if (pr.get(.proj).src.eql(p) and pr.get(.proj).vfx_slot == 1 and pr.get(.proj).arc_h > 0) {
        saw_w_orb = true;
    };
    try c.std.testing.expect(saw_w_orb);
    c.runSim(g, 2.5);
    try c.std.testing.expect(g.w.get(p, .buffs).?.has(.shield));
    try c.std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));

    // Test R Chronobreak live ghost pt[1], rewind (telegraph_ring during windup) + heal + AoE blast!
    const anchor = c.posOf(g, p);
    c.runSim(g, 0.5);
    const pt1 = g.w.get(p, .hero).?.kit.dyn.pt[1];
    try c.std.testing.expect(pt1.x != 0 or pt1.y != 0);
    g.teleport(foe, anchor.add(.{ .x = 80, .y = 0 }));
    g.teleport(p, anchor.add(.{ .x = 900, .y = 0 }));
    const php = g.w.get(p, .health).?;
    g.hit(.{ .src = foe, .dst = p, .amount = 600, .dtype = .magic, .flags = .{ .ability = true } });
    g.tick();
    const hp_hurt = php.hp;
    const foe_before_r = foe_hp.hp;

    g.command(p, .{ .cast = .{ .slot = 3, .at = anchor } });
    c.runSim(g, 0.10);
    var saw_r_ring = false;
    var fq_r = g.w.query(&.{.fx});
    while (fq_r.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == r_radius) {
        saw_r_ring = true;
    };
    try c.std.testing.expect(saw_r_ring);
    c.runSim(g, 0.35);
    try c.std.testing.expect(c.posOf(g, p).dist(anchor) < 120);
    try c.std.testing.expect(php.hp > hp_hurt);
    try c.std.testing.expect(foe_hp.hp < foe_before_r);
    const pt1_after = g.w.get(p, .hero).?.kit.dyn.pt[1];
    try c.std.testing.expect(pt1_after.x == 0 and pt1_after.y == 0);
}
