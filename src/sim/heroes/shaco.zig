const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const q_range: f32 = 400.0;
const w_range: f32 = 500.0;
const w_trap_radius: f32 = 260.0;
const w_arm_time: f32 = 2.0;
const w_trap_dur: f32 = 40.0;
const w_turret_dur: f32 = 5.0;
const w_turret_range: f32 = 350.0;
const e_range: f32 = 625.0;
const e_speed: f32 = 1600.0;
const r_clone_dur: f32 = 18.0;
const r_untargetable_dur: f32 = 0.5;
const r_explode_radius: f32 = 250.0;

const w_trap_tag: u8 = 77;
const w_turret_tag: u8 = 78;
const r_trap_tag: u8 = 79;
const r_clone_tag: u8 = 80;
const r_turret_tag: u8 = 81;
const r_tether_tag: u8 = 82;

const e_hit_abilities = [5]data.Ability{
    makeEHit(0.20),
    makeEHit(0.225),
    makeEHit(0.25),
    makeEHit(0.275),
    makeEHit(0.30),
};

fn makeEHit(slow_amt: f32) data.Ability {
    return .{
        .name = "Two-Shiv Poison",
        .desc = "Applies magic damage and slow.",
        .kind = .special,
        .style = .bolt_magic,
        .cd = 0,
        .mana = 0,
        .dtype = .magic,
        .cc = .slow,
        .cc_amt = slow_amt,
        .cc_dur = 3.0,
    };
}

pub const def: data.HeroDef = .{
    .name = "Shaco",
    .title = "the Demon Jester",
    .role = "Assassin",
    .lore = "A mischievous shadow jester who strikes from behind with traps, decoys, and poisoned blades.",
    .passive = .{
        "Backstab",
        "Basic attacks and Two-Shiv Poison deal bonus damage when striking enemies from behind.",
    },
    .base = .{
        .hp = 630,
        .mp = 297,
        .hp_regen = 8.5,
        .mp_regen = 7.15,
        .ad = 63,
        .armor = 30,
        .mr = 32,
        .attack_speed = 0.694,
        .ms = 345,
        .range = 125,
    },
    .per = .{
        .hp = 99,
        .mp = 40,
        .hp_regen = 0.55,
        .mp_regen = 0.45,
        .ad = 3,
        .armor = 4,
        .mr = 2.05,
        .as_pct = 0.03,
    },
    .projectile_speed = 0,
    .visual_base = .glint,
    .resource = .mana,
    .skill_order = .{ 2, 0, 1 },
    .build = &.{ .dorans_blade, .berserkers, .eclipse, .bastionbreaker, .infinity_edge, .deaths_dance },
    .abilities = .{
        .{
            .name = "Deceive",
            .desc = "Blinks to a location and turns invisible, guaranteeing a critical strike on the next basic attack.",
            .kind = .special,
            .style = .buff_haste,
            .cd = 13.0,
            .cd_per = 0.5,
            .mana = 40,
            .range = q_range,
            .windup = 0,
            .recover = 0.05,
        },
        .{
            .name = "Jack In The Box",
            .desc = "Places a stealth box that arms, fears nearby enemies, and fires rapid magic bolts.",
            .kind = .special,
            .style = .summon_cast,
            .cd = 15.0,
            .mana = 70,
            .dmg = 10,
            .dmg_per = 5,
            .ap = 0.12,
            .dtype = .magic,
            .range = w_range,
            .radius = w_trap_radius,
            .windup = 0.25,
            .recover = 0.1,
        },
        .{
            .name = "Two-Shiv Poison",
            .desc = "Passively slows on basic attack while off cooldown. Active throws a homing dagger dealing magic execute damage.",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 8.0,
            .mana = 75,
            .dmg = 70,
            .dmg_per = 25,
            .ad = 0.80,
            .ap = 0.60,
            .dtype = .magic,
            .range = e_range,
            .windup = 0.25,
            .recover = 0.1,
        },
        .{
            .name = "Hallucinate",
            .desc = "Vanishes briefly and spawns a clone that explodes on death into three mini fear boxes.",
            .kind = .special,
            .style = .summon_cast,
            .cd = 100.0,
            .cd_per = 10.0,
            .mana = 100,
            .dmg = 150,
            .dmg_per = 75,
            .ap = 0.70,
            .dtype = .magic,
            .range = 250,
            .radius = r_explode_radius,
            .windup = 0,
            .recover = 0.05,
        },
    },
};

fn bonusAd(h: *const comp.Hero, st: data.Stats) f32 {
    const base_ad = 63.0 + 3.0 * @as(f32, @floatFromInt(h.level -| 1));
    return @max(0.0, st.ad - base_ad);
}

fn isBehind(g: *const Game, attacker: Entity, target: Entity) bool {
    const ap = g.w.get(attacker, .pos) orelse return false;
    const tp = g.w.get(target, .pos) orelse return false;
    const d = ap.p.sub(tp.p);
    if (d.len() < 1.0) return false;
    const fwd = Vec2.fromAngle(tp.face);
    return d.norm().dot(fwd) < 0.0;
}

fn findETarget(g: *Game, src: Entity, cursor: ?Vec2, range: f32) Entity {
    const pos = g.w.get(src, .pos).?.p;
    const u = g.w.get(src, .unit).?;
    var best: Entity = .none;
    var best_score: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.aimable(r.e, u.team) or c.kits.realmIsolated(g, src, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(pos) > range + u.radius + tu.radius) continue;
        const score = if (cursor) |cur| tp.dist(cur) else tp.dist(pos);
        if (score < best_score) {
            best_score = score;
            best = r.e;
        }
    }
    return best;
}

fn hasActiveTrapNear(g: *const Game, owner: Entity, tag: u8, p: Vec2) bool {
    for (g.fields.list) |f| {
        if (f.kind == .trap and f.left > 0 and f.tag == tag and f.owner.eql(owner) and f.p.dist(p) < 20.0) {
            return true;
        }
    }
    return false;
}

fn countActiveTraps(g: *const Game, owner: Entity, tag: u8) u8 {
    var n: u8 = 0;
    for (g.fields.list) |f| {
        if (f.kind == .trap and f.left > 0 and f.tag == tag and f.owner.eql(owner)) n += 1;
    }
    return n;
}

fn spawnBoxTurret(g: *Game, owner: Entity, team: u8, p: Vec2, hp: f32, dmg: f32, tag: u8) void {
    _ = c.summon.spawn(g, .{
        .owner = owner,
        .team = team,
        .kind = .turret,
        .p = p,
        .hp = hp,
        .ad = dmg,
        .armor = 20,
        .mr = 20,
        .ms = 0,
        .range = 0,
        .attack_speed = 2.0,
        .radius = 30,
        .ttl = w_turret_dur,
        .leash = 0.01,
        .tag = tag,
    });
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const u = g.w.get(e, .unit).?;
    const st = g.w.get(e, .stats).?.*;
    const hd = c.data.hero(h.kind);

    if (d.u[0] == 1) {
        d.f[0] -= c.dt;
        if (d.f[0] <= 0) {
            d.u[0] = 0;
            d.f[0] = 0;
            u.stealth = .none;
        } else {
            u.stealth = .invisible;
            u.reveal = 0;
        }
    }

    if (d.u[2] == 1) {
        d.f[1] -= c.dt;
        if (d.f[1] <= 0) {
            d.u[2] = 0;
            d.f[1] = 0;
        }
    }

    if (d.f[2] > 0) {
        d.f[2] = @max(0.0, d.f[2] - c.dt);
        if (d.f[2] <= 0 and d.u[6] == 1) {
            d.u[6] = 0;
            const pos = g.w.get(e, .pos).?;
            const blink_p = Vec2.init(d.f[3], d.f[4]);
            const clone_p = Vec2.init(d.f[5], d.f[6]);
            pos.p = blink_p;
            pos.prev = blink_p;
            d.u[7] = 0;
            d.f[8] = 0;
            g.fields.clearSlot(g, e, 3);
            c.summon.killOldest(g, e, r_clone_tag, 0);
            const hp = g.w.get(e, .health).?;
            const clone = c.summon.spawn(g, .{
                .owner = e,
                .team = u.team,
                .kind = .clone,
                .p = clone_p,
                .hp = hp.max,
                .ad = st.ad * 0.60,
                .armor = st.armor,
                .mr = st.mr,
                .ms = st.ms,
                .range = st.range,
                .attack_speed = st.attack_speed * (1.0 + st.as_pct),
                .radius = u.radius,
                .ttl = r_clone_dur,
                .leash = 1500.0,
                .explode_dmg = d.f[7],
                .explode_radius = r_explode_radius,
                .explode_dtype = .magic,
                .tag = r_clone_tag,
            });
            d.ent[0] = clone;
            d.pt[3] = clone_p;
            g.emit(.{ .area = .{ .p = blink_p, .dir = pos.face, .radius = 120, .a = &hd.abilities[3], .src = e, .variant = 2 } });
            g.emit(.{ .area = .{ .p = clone_p, .dir = pos.face, .radius = 120, .a = &hd.abilities[3], .src = e, .variant = 2 } });
        }
    }

    // Check W boxes: when a tracked trap pops near an enemy, emit fear pop burst and spawn turret summon
    for (0..3) |i| {
        const bit: u8 = @as(u8, 1) << @intCast(i);
        if ((d.u[3] & bit) == 0) continue;
        if (!hasActiveTrapNear(g, e, w_trap_tag, d.pt[i])) {
            d.u[3] &= ~bit;
            const near = c.effect.nearestTarget(g, e, u.team, d.pt[i], w_trap_radius + 40.0, .{});
            if (!near.isNone()) {
                g.emit(.{ .area = .{ .p = d.pt[i], .dir = 0, .radius = w_trap_radius, .a = &hd.abilities[1], .src = e, .variant = 2 } });
                const w_idx = c.rankIdx(@max(1, h.rank[1]), 5);
                const bolt_dmg = 10.0 + 5.0 * @as(f32, @floatFromInt(w_idx)) + 0.12 * st.ap;
                const box_hp = 150.0 + 30.0 * @as(f32, @floatFromInt(h.level));
                spawnBoxTurret(g, e, u.team, d.pt[i], box_hp, bolt_dmg, w_turret_tag);
            }
        }
    }

    // Check R mini-boxes: when any mini-trap pops, trigger all 3 into turrets while keeping triangle tethers alive
    if (d.u[7] == 1) {
        d.f[8] = @max(0.0, d.f[8] - c.dt);
        const n_r = countActiveTraps(g, e, r_trap_tag);
        if (n_r < 3) {
            const w_idx = c.rankIdx(@max(1, h.rank[1]), 5);
            const bolt_dmg = 10.0 + 5.0 * @as(f32, @floatFromInt(w_idx)) + 0.12 * st.ap;
            const box_hp = 120.0 + 25.0 * @as(f32, @floatFromInt(h.level));
            for (&g.fields.list) |*f| {
                if (f.owner.eql(e) and f.kind == .trap and f.tag == r_trap_tag) {
                    f.* = .{};
                } else if (f.owner.eql(e) and f.kind == .tether and f.tag == r_tether_tag) {
                    f.left = w_turret_dur;
                }
            }
            g.emit(.{ .area = .{ .p = d.pt[3], .dir = 0, .radius = 200.0, .a = &hd.abilities[1], .src = e, .variant = 2 } });
            for (0..3) |ti| {
                const ang = @as(f32, @floatFromInt(ti)) * (2.0 * c.std.math.pi / 3.0);
                const tp = g.nav.snap(d.pt[3].add(Vec2.fromAngle(ang).mul(175.0)));
                spawnBoxTurret(g, e, u.team, tp, box_hp, bolt_dmg, r_turret_tag);
            }
            d.u[7] = 2;
            d.f[8] = w_turret_dur;
        } else if (d.f[8] <= 0) {
            g.fields.clearSlot(g, e, 3);
            d.u[7] = 0;
            d.f[8] = 0;
        }
    } else if (d.u[7] == 2) {
        d.f[8] = @max(0.0, d.f[8] - c.dt);
        if (d.f[8] <= 0) {
            g.fields.clearSlot(g, e, 3);
            d.u[7] = 0;
            d.f[8] = 0;
        }
    }

    // Drive active Jack In The Box turrets (W and R) to shoot rapid magic bolts
    const BoltShot = struct { p: Vec2, tgt: Entity, dmg: f32 };
    var shots: [8]BoltShot = undefined;
    var n_shots: usize = 0;
    var tq = g.w.query(&.{ .summon, .unit, .pos, .stats });
    while (tq.next()) |r| {
        const s = r.get(.summon);
        const su = r.get(.unit);
        if (!su.alive or s.kind != .turret or !s.owner.eql(e) or (s.tag != w_turret_tag and s.tag != r_turret_tag)) continue;
        if (g.w.get(r.e, .attack)) |at| at.cd = 999.0;
        s.leash -= c.dt;
        if (s.leash <= 0) {
            const spos = r.get(.pos);
            const tgt = c.effect.nearestTarget(g, e, u.team, spos.p, w_turret_range, .{});
            if (!tgt.isNone()) {
                s.leash = 0.5;
                spos.face = c.dirTo(spos.p, c.posOf(g, tgt)).angle();
                if (n_shots < shots.len) {
                    shots[n_shots] = .{ .p = spos.p, .tgt = tgt, .dmg = r.get(.stats).ad };
                    n_shots += 1;
                }
            }
        }
    }
    for (shots[0..n_shots]) |sh| {
        _ = c.projectile.spawnHoming(g, .{
            .src = e,
            .team = u.team,
            .start = sh.p,
            .target = sh.tgt,
            .speed = 1200.0,
            .dmg = sh.dmg,
            .dtype = .magic,
            .flags = .{ .ability = true },
            .ability = &hd.abilities[1],
            .vfx_slot = 1,
            .color = hd.color,
            .size = 18,
        });
    }

    // Track R clone; on death/expiry emit detonation burst and spawn 3 mini fear traps + triangle tethers
    if (!d.ent[0].isNone()) {
        if (g.aliveUnit(d.ent[0]) != null) {
            d.pt[3] = c.posOf(g, d.ent[0]);
        } else {
            g.emit(.{ .area = .{ .p = d.pt[3], .dir = 0, .radius = r_explode_radius, .a = &hd.abilities[3], .src = e, .variant = 3 } });
            g.fields.clearSlot(g, e, 3);
            const trap_dmg = 10.0 + 5.0 * @as(f32, @floatFromInt(c.rankIdx(@max(1, h.rank[1]), 5))) + 0.12 * st.ap;
            var tps: [3]Vec2 = undefined;
            for (0..3) |ti| {
                const ang = @as(f32, @floatFromInt(ti)) * (2.0 * c.std.math.pi / 3.0);
                tps[ti] = g.nav.snap(d.pt[3].add(Vec2.fromAngle(ang).mul(175.0)));
                if (g.fields.spawnTrap(e, u.team, tps[ti], 200.0, 0.25, 5.0, trap_dmg, .magic, .fear, 1.0, 0, r_trap_tag)) |f_idx| {
                    g.fields.list[f_idx].slot = 3;
                }
            }
            for (0..3) |ti| {
                const next_ti = (ti + 1) % 3;
                if (g.fields.spawnTether(e, .none, u.team, tps[ti], 0, 5.0, 0, .magic)) |t_idx| {
                    g.fields.list[t_idx].p2 = tps[next_ti];
                    g.fields.list[t_idx].slot = 3;
                    g.fields.list[t_idx].static_target = true;
                    g.fields.list[t_idx].resolve_pull = false;
                    g.fields.list[t_idx].tag = r_tether_tag;
                }
            }
            d.u[7] = 1;
            d.f[8] = 5.0;
            d.ent[0] = .none;
        }
    }
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    if (slot == 1) {
        const r_idx = c.rankIdx(h.rank[1], 5);
        return 70.0 - 5.0 * @as(f32, @floatFromInt(r_idx));
    }
    return c.data.hero(h.kind).abilities[slot].mana;
}

pub fn untargetable(g: *const Game, e: Entity, h: *const comp.Hero) bool {
    return g.w.get(e, .unit).?.alive and c.dynConst(h).f[2] > 0;
}

pub fn canCast(g: *Game, e: Entity, _: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    if (slot == 2) return !findETarget(g, e, cursor, e_range).isNone();
    return true;
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    const d = c.dyn(h);
    const u = g.w.get(e, .unit) orelse return;
    if (slot == 0) {
        u.reveal = 0;
    } else if (d.u[0] == 1) {
        d.u[0] = 0;
        d.f[0] = 0;
        u.stealth = .none;
    }
}

pub fn empoweredAttack(_: *const Game, _: Entity, h: *const comp.Hero) bool {
    return c.dynConst(h).u[2] == 1;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    const d = c.dyn(h);
    const st = g.w.get(e, .stats).?.*;
    const bad = bonusAd(h, st);
    const behind = isBehind(g, e, target);
    const bs_dmg = 20.0 + 0.65 * @as(f32, @floatFromInt(h.level -| 1)) + 0.25 * bad;
    var mod: c.kit_api.BasicAttackMod = .{};

    if (d.u[2] == 1 and d.f[1] > 0) {
        const q_idx = c.rankIdx(d.u[1], 5);
        const q_dmg = 25.0 + 10.0 * @as(f32, @floatFromInt(q_idx)) + 0.60 * bad;
        mod.bonus += q_dmg;
        mod.force_crit = true;
        mod.hit_style = .buff_haste;
        if (behind) {
            mod.bonus += bs_dmg;
            mod.crit_mult = 1.60 + 0.10 * @as(f32, @floatFromInt(q_idx)) + st.crit_dmg;
        } else {
            mod.crit_mult = 1.60 + st.crit_dmg;
        }
        d.u[2] = 0;
        d.f[1] = 0;
        d.u[0] = 0;
        d.f[0] = 0;
    } else if (behind) {
        mod.bonus += bs_dmg;
    }
    return mod;
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const d = c.dyn(h);
    d.u[0] = 0;
    d.f[0] = 0;
    d.u[2] = 0;
    d.f[1] = 0;
    if (g.w.get(e, .unit)) |u| u.stealth = .none;

    if (h.rank[2] > 0 and h.cd[2] <= 0) {
        const e_idx = c.rankIdx(h.rank[2], 5);
        const slow_amt = 0.20 + 0.025 * @as(f32, @floatFromInt(e_idx));
        _ = c.effect.applyCc(g, e, target, .slow, 2.0, slow_amt);
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const pos = g.w.get(e, .pos).?;
    const u = g.w.get(e, .unit).?;
    const hd = c.data.hero(h.kind);

    switch (ctx.slot) {
        0 => {
            const origin_p = pos.p;
            const origin_face = pos.face;
            _ = c.effect.dashUnit(g, e, .{
                .cursor = ctx.cursor,
                .range = q_range,
                .speed = 24000.0,
                .wall_mode = .free,
            });
            g.emit(.{ .area = .{ .p = origin_p, .dir = origin_face, .radius = 120.0, .a = ctx.spell.def, .src = e } });
            const q_idx = c.rankIdx(ctx.spell.rank, 5);
            const dur = 2.5 + 0.25 * @as(f32, @floatFromInt(q_idx));
            u.reveal = 0;
            u.stealth = .invisible;
            d.u[0] = 1;
            d.u[1] = ctx.spell.rank;
            d.f[0] = dur;
            d.u[2] = 1;
            d.f[1] = dur + 0.5;
        },
        1 => {
            const delta = ctx.cursor.sub(pos.p);
            const dist = @min(w_range, delta.len());
            const raw_p = pos.p.add(c.dirTo(pos.p, ctx.cursor).mul(dist));
            const place_p = c.kits.clampPos(g, e, g.nav.snap(raw_p));
            const w_idx = c.rankIdx(ctx.spell.rank, 5);
            const fear_dur = 0.50 + 0.25 * @as(f32, @floatFromInt(w_idx));
            if (g.fields.spawnTrap(e, u.team, place_p, w_trap_radius, w_arm_time, w_trap_dur, 0, .magic, .fear, fear_dur, 0, w_trap_tag)) |f_idx| {
                g.fields.list[f_idx].slot = 1;
                g.fx(place_p, .{ .kind = .telegraph_ring, .dur = w_arm_time, .radius = w_trap_radius, .team = u.team, .color = hd.color });
                g.emit(.{ .area = .{ .p = place_p, .dir = pos.face, .radius = 80.0, .a = ctx.spell.def, .src = e, .variant = 1 } });
                const slot_i = d.u[5] % 3;
                d.u[5] = (slot_i + 1) % 3;
                d.pt[slot_i] = place_p;
                d.u[3] |= @as(u8, 1) << @intCast(slot_i);
            }
        },
        2 => {
            const tgt = findETarget(g, e, ctx.cursor, e_range);
            if (tgt.isNone()) return;
            const e_idx = c.rankIdx(ctx.spell.rank, 5);
            const bad = bonusAd(h, ctx.stats);
            var dmg = 70.0 + 25.0 * @as(f32, @floatFromInt(e_idx)) + 0.80 * bad + 0.60 * ctx.stats.ap;
            if (isBehind(g, e, tgt)) {
                dmg += 15.0 + @as(f32, @floatFromInt(h.level)) + 0.10 * ctx.stats.ap;
            }
            if (g.w.get(tgt, .health)) |thp| {
                if (thp.hp < thp.max * 0.30) dmg *= 1.50;
            }
            _ = c.projectile.spawnHoming(g, .{
                .src = e,
                .team = u.team,
                .start = pos.p,
                .target = tgt,
                .speed = e_speed,
                .dmg = dmg,
                .dtype = .magic,
                .flags = .{ .ability = true },
                .ability = &e_hit_abilities[e_idx],
                .vfx_slot = 2,
                .hit_style = .bolt_magic,
                .color = hd.color,
                .size = 24,
            });
        },
        3 => {
            d.f[2] = r_untargetable_dur;
            const origin_p = pos.p;
            const dir = c.dirTo(pos.p, ctx.cursor);
            const blink_p = c.kits.clampPos(g, e, g.nav.snap(pos.p.add(dir.mul(150.0))));
            const clone_p = c.kits.clampPos(g, e, g.nav.snap(pos.p.sub(dir.mul(150.0))));
            const r_idx = c.rankIdx(ctx.spell.rank, 3);
            const explode_dmg = 150.0 + 75.0 * @as(f32, @floatFromInt(r_idx)) + 0.70 * ctx.stats.ap;
            d.f[3] = blink_p.x;
            d.f[4] = blink_p.y;
            d.f[5] = clone_p.x;
            d.f[6] = clone_p.y;
            d.f[7] = explode_dmg;
            d.u[6] = 1;
            d.u[4] = ctx.spell.rank;
            g.emit(.{ .area = .{ .p = origin_p, .dir = pos.face, .radius = 140.0, .a = ctx.spell.def, .src = e, .variant = 1 } });
        },
        else => {},
    }
}

pub fn aiCombo(
    g: *Game,
    e: Entity,
    h: *comp.Hero,
    st: *data.Stats,
    p: Vec2,
    slot: u8,
    a: *const data.Ability,
    tp: Vec2,
    vel: Vec2,
    dist: f32,
    ehp: *const comp.Health,
) bool {
    _ = h;
    _ = st;
    _ = a;
    _ = vel;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        0 => if (dist <= 650.0 and dist > 160.0) {
            const behind = tp.add(tp.sub(p).norm().mul(80.0));
            g.command(e, .{ .cast = .{ .slot = 0, .at = behind } });
            return true;
        },
        1 => if (dist <= w_range * 0.9) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp } });
            return true;
        },
        2 => if (dist <= e_range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            return true;
        },
        3 => if (dist <= 450.0 and (ehp.hp < ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.85)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
            return true;
        },
        else => {},
    }
    return false;
}

test "shaco kit" {
    if (@hasField(data.HeroKind, "shaco")) {
        const g = try c.testDuel(@field(data.HeroKind, "shaco"));
        defer g.destroy();
        const p = g.player;
        const foe = g.heroes[1][0];
        while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
        g.teleport(foe, .{ .x = 6560, .y = 7000 });
        g.tick();

        // Q blinks behind enemy, grants invisible stealth, and guarantees crit on exit
        const hp0 = g.w.get(foe, .health).?.hp;
        g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6700, .y = 7000 } } });
        c.runSim(g, 0.2);
        try c.std.testing.expectEqual(comp.Stealth.invisible, g.w.get(p, .unit).?.stealth);
        try c.std.testing.expect(c.posOf(g, p).x > c.posOf(g, foe).x);
        g.command(p, .{ .attack = foe });
        c.runSim(g, 0.8);
        try c.std.testing.expect(g.w.get(foe, .health).?.hp < hp0);
        try c.std.testing.expectEqual(comp.Stealth.none, g.w.get(p, .unit).?.stealth);

        // E passive slows on basic attack (E off CD), then active E throws homing dagger
        try c.std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
        const hp_before_e = g.w.get(foe, .health).?.hp;
        g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, foe) } });
        c.runSim(g, 0.8);
        try c.std.testing.expect(g.w.get(foe, .health).?.hp < hp_before_e);

        // W places Jack In The Box with telegraph_ring, arms, fears nearby enemy, emits area burst, and shoots magic bolts
        const hp_before_w = g.w.get(foe, .health).?.hp;
        g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, foe) } });
        c.runSim(g, 0.35);
        var saw_w_ring = false;
        var wfq = g.w.query(&.{.fx});
        while (wfq.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == w_trap_radius) {
            saw_w_ring = true;
        };
        try c.std.testing.expect(saw_w_ring);
        c.runSim(g, 3.0);
        try c.std.testing.expect(g.w.get(foe, .health).?.hp < hp_before_w);

        // R grants 0.5s untargetable vanish, then spawns clone that explodes into 3 mini fear traps + triangle tethers on death
        g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
        g.tick();
        try c.std.testing.expect(c.kits.untargetable(g, p));
        c.runSim(g, r_untargetable_dur + 0.05);
        try c.std.testing.expect(!c.kits.untargetable(g, p));
        const clone = g.w.get(p, .hero).?.kit.dyn.ent[0];
        try c.std.testing.expect(g.aliveUnit(clone) != null);
        g.teleport(foe, g.nav.snap(c.posOf(g, clone).add(.{ .x = 40, .y = 0 })));
        const hp_before_r = g.w.get(foe, .health).?.hp;
        g.hit(.{ .src = foe, .dst = clone, .amount = 99999, .dtype = .true_damage });
        c.runSim(g, 0.1);
        var n_tethers: usize = 0;
        for (g.fields.list) |f| {
            if (f.kind == .tether and f.tag == r_tether_tag and f.left > 0) n_tethers += 1;
        }
        try c.std.testing.expectEqual(@as(usize, 3), n_tethers);
        c.runSim(g, 0.6);
        try c.std.testing.expect(g.aliveUnit(clone) == null);
        try c.std.testing.expectEqual(@as(u8, 3), c.summon.countOwned(g, p, r_turret_tag));
        var n_tethers_post: usize = 0;
        for (g.fields.list) |f| {
            if (f.kind == .tether and f.tag == r_tether_tag and f.left > 0) n_tethers_post += 1;
        }
        try c.std.testing.expectEqual(@as(usize, 3), n_tethers_post);
        try c.std.testing.expect(g.w.get(foe, .health).?.hp < hp_before_r);
    }
}
