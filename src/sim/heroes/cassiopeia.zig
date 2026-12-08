//! Cassiopeia (The Serpent's Embrace) — Poison battle mage with scaling MS, Grounding Miasma, Twin Fang spam, and Petrifying Gaze.
const c = @import("common.zig");
const style = @import("../../style.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const q_radius: f32 = 170;
const q_delay: f32 = 0.40;
const q_poison_dur: f32 = 3.0;
const w_radius: f32 = 210;
const w_pool_radius: f32 = 150;
const w_flight_t: f32 = 0.24;
const w_dur: f32 = 5.0;
const w_tick: f32 = 0.5;
const w_tag: u8 = 41;
const e_range: f32 = 700;
const e_speed: f32 = 2500;
const e_mana: f32 = 40;
const r_range: f32 = 850;
const r_half_angle: f32 = 0.70;
const r_cc_dur: f32 = 2.0;
const r_slow_amt: f32 = 0.40;

pub const def: data.HeroDef = .{
    .name = "Cassiopeia",
    .title = "The Serpent's Embrace",
    .role = "Mage",
    .lore = "A deadly serpent sorceress who melts enemies with lingering venom and twin fangs.",
    .passive = .{ "Serpentine Grace", "Gains 4 movement speed per level." },
    .base = .{
        .hp = 590,
        .mp = 400,
        .hp_regen = 5.5,
        .mp_regen = 8.0,
        .ad = 53,
        .armor = 18,
        .mr = 32,
        .attack_speed = 0.647,
        .ms = 328,
        .range = 550,
    },
    .per = .{
        .hp = 104,
        .mp = 60,
        .hp_regen = 0.5,
        .mp_regen = 0.8,
        .ad = 3.0,
        .armor = 4.7,
        .mr = 1.3,
        .as_pct = 0.015,
    },
    .projectile_speed = 1200,
    .visual_base = .pyre,
    .abilities = .{
        .{
            .name = "Noxious Blast",
            .desc = "Blasts an area after a short delay, poisoning enemies for 3s and granting MS on hero hit.",
            .kind = .special,
            .style = .zone_magic,
            .cd = 3.5,
            .mana = 50,
            .dmg = 75,
            .dmg_per = 35,
            .ap = 0.65,
            .dtype = .magic,
            .range = 850,
            .radius = q_radius,
            .windup = 0.25,
            .recover = 0.10,
        },
        .{
            .name = "Miasma",
            .desc = "Launches a poison cloud that damages, slows, and grounds enemies inside.",
            .kind = .special,
            .style = .wall_field,
            .cd = 24,
            .cd_per = 2,
            .mana = 70,
            .dmg = 20,
            .dmg_per = 5,
            .ap = 0.10,
            .dtype = .magic,
            .range = 700,
            .radius = w_radius,
            .windup = 0.25,
            .recover = 0.10,
        },
        .{
            .name = "Twin Fang",
            .desc = "Fires homing fangs dealing bonus magic damage and healing vs Poisoned targets; refunds mana on kill.",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 0.75,
            .mana = e_mana,
            .dmg = 20,
            .dmg_per = 25,
            .ap = 0.55,
            .dtype = .magic,
            .range = e_range,
            .speed = e_speed,
            .windup = 0.10,
            .recover = 0.05,
        },
        .{
            .name = "Petrifying Gaze",
            .desc = "Emits a cone blast that stuns enemies facing Cassiopeia for 2s and slows others by 40%.",
            .kind = .special,
            .style = .ult_control,
            .cd = 120,
            .cd_per = 20,
            .mana = 100,
            .dmg = 150,
            .dmg_per = 100,
            .ap = 0.50,
            .dtype = .magic,
            .range = r_range,
            .radius = r_half_angle,
            .windup = 0.50,
            .recover = 0.15,
        },
    },
    .skill_order = .{ 2, 0, 1 },
    .build = &.{ .dorans_ring, .liandrys, .rylais, .rabadons, .zhonyas, .void_staff, .riftmaker },
};

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    s.ms += 4.0 * @as(f32, @floatFromInt(h.level));
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    const cost: f32 = switch (slot) {
        0 => 50.0 + 5.0 * @as(f32, @floatFromInt(h.rank[0] -| 1)),
        1 => 70.0 + 5.0 * @as(f32, @floatFromInt(h.rank[1] -| 1)),
        2 => e_mana,
        3 => 100.0,
        else => 0,
    };
    return cost;
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = h;
    if (slot != 2) return true;
    const tgt = findETarget(g, e, cursor orelse c.posOf(g, e));
    return !tgt.isNone();
}

fn findETarget(g: *Game, src: Entity, cursor: Vec2) Entity {
    const pos = c.posOf(g, src);
    const team = c.teamOf(g, src);
    var best: Entity = .none;
    var best_cursor_d: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.targetable(r.e, team)) continue;
        if (c.kits.realmIsolated(g, src, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(pos) - u.radius > e_range) continue;
        const cd = tp.dist(cursor);
        if (cd < best_cursor_d) {
            best_cursor_d = cd;
            best = r.e;
        }
    }
    return best;
}

fn markPoisoned(dyn: *c.kits.DynState, dst: Entity, is_hero: bool) void {
    for (0..2) |i| {
        if (dyn.ent[i].eql(dst)) {
            dyn.f[i] = q_poison_dur;
            return;
        }
    }
    for (0..2) |i| {
        if (dyn.ent[i].isNone() or dyn.f[i] <= 0) {
            dyn.ent[i] = dst;
            dyn.f[i] = q_poison_dur;
            return;
        }
    }
    if (is_hero) {
        dyn.ent[0] = dst;
        dyn.f[0] = q_poison_dur;
    }
}

fn inMiasma(g: *Game, caster: Entity, dst: Entity) bool {
    const dp = g.w.get(dst, .pos) orelse return false;
    const du = g.w.get(dst, .unit) orelse return false;
    for (g.fields.list) |f| {
        if (f.kind != .ground_zone or f.left <= 0 or f.tag != w_tag) continue;
        if (!f.owner.eql(caster)) continue;
        if (dp.p.dist(f.p) <= f.radius + du.radius) return true;
    }
    return false;
}

fn isPoisoned(g: *Game, caster: Entity, h: *const comp.Hero, dst: Entity) bool {
    const dyn = c.dynConst(h);
    for (0..2) |i| {
        if (dyn.f[i] > 0 and dyn.ent[i].eql(dst)) return true;
    }
    if (inMiasma(g, caster, dst)) return true;
    if (g.w.get(dst, .buffs)) |b| {
        for (b.list) |x| {
            if (x.kind == .burn and x.time > 0 and x.src.eql(caster)) return true;
        }
    }
    return false;
}

fn wPoolPos(center: Vec2, dir: Vec2, idx: usize) Vec2 {
    const lat_offs = [5]f32{ -195.0, -98.0, 0.0, 98.0, 195.0 };
    const fwd_offs = [5]f32{ -52.0, -16.0, 0.0, -16.0, -52.0 };
    const perp = Vec2.init(-dir.y, dir.x);
    return center.add(perp.mul(lat_offs[idx])).add(dir.mul(fwd_offs[idx]));
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const pos = c.posOf(g, e);
    const u = g.w.get(e, .unit) orelse return;
    const dyn = c.dyn(h);

    switch (ctx.slot) {
        0 => {
            const to = ctx.cursor.sub(pos);
            const at = pos.add(to.norm().mul(@min(to.len(), 850.0)));
            dyn.u[0] = 1;
            dyn.u[1] = ctx.spell.rank;
            dyn.pt[0] = at;
            dyn.f[4] = q_delay;
            dyn.f[5] = ctx.dmg;
            g.fx(at, .{ .kind = .telegraph_ring, .dur = q_delay, .radius = q_radius, .team = u.team, .color = style.vfx_pal.venom });
            g.emit(.{ .area = .{ .p = at, .dir = 0, .radius = q_radius, .a = ctx.spell.def, .src = e, .variant = 1 } });
        },
        1 => {
            const to = ctx.cursor.sub(pos);
            const at = pos.add(to.norm().mul(@min(to.len(), 700.0)));
            const dir_v = c.dirTo(pos, at);
            const start_p = pos.add(dir_v.mul(u.radius));
            const slow_amt: f32 = 0.40 + 0.10 * @as(f32, @floatFromInt(c.rankIdx(ctx.spell.rank, 5)));
            for (0..5) |i| {
                const pool_p = wPoolPos(at, dir_v, i);
                const seg = pool_p.sub(start_p);
                const dist = @max(seg.len(), 40.0);
                _ = c.projectile.spawnLinear(g, .{
                    .src = e,
                    .team = u.team,
                    .start = start_p,
                    .dir = seg.norm(),
                    .speed = dist / w_flight_t,
                    .range = dist,
                    .width = 40,
                    .dmg = 0,
                    .ability = ctx.spell.def,
                    .color = style.vfx_pal.violet,
                    .size = 24,
                    .blockable = false,
                    .reflectable = false,
                    .arc_h = 0.85,
                    .no_collide = true,
                });
            }
            dyn.u[3] = 1;
            dyn.f[8] = w_flight_t;
            dyn.pt[1] = at;
            dyn.pt[2] = dir_v;
            dyn.f[9] = slow_amt;
            dyn.f[10] = ctx.dmg * w_tick;
            dyn.f[11] = 0.0;
        },
        2 => {
            const tgt = findETarget(g, e, ctx.cursor);
            if (tgt.isNone()) return;
            const rank_idx = c.rankIdx(ctx.spell.rank, 5);
            const base_dmg = c.effect.levelLerp(h.level, 52.0, 128.0) + 0.10 * ctx.stats.ap;
            const poisoned = isPoisoned(g, e, h, tgt);
            const bonus_dmg = if (poisoned) ctx.dmg else 0.0;
            const base_heal = c.effect.levelLerp(h.level, 10.0, 22.0);
            const heal_ratio = 0.10 + 0.015 * @as(f32, @floatFromInt(rank_idx));
            const heal_amt = if (poisoned) base_heal + heal_ratio * ctx.stats.ap else 0.0;

            const start = pos.add(c.dirTo(pos, c.posOf(g, tgt)).mul(u.radius));
            const proj = c.projectile.spawnHoming(g, .{
                .src = e,
                .team = u.team,
                .start = start,
                .target = tgt,
                .speed = e_speed,
                .dmg = base_dmg + bonus_dmg,
                .dtype = .magic,
                .flags = .{ .ability = true },
                .ability = ctx.spell.def,
                .color = style.vfx_pal.venom,
                .size = 24,
                .vfx_variant = if (poisoned) @as(u8, 1) else 0,
            });
            dyn.ent[2] = proj;
            dyn.ent[3] = tgt;
            dyn.u[2] = if (heal_amt > 0) 1 else 0;
            dyn.f[6] = heal_amt;
            dyn.f[7] = 0.5;
        },
        3 => {
            const dir = c.dirTo(pos, ctx.cursor).angle();
            const targets = c.effect.queryCone(g, e, u.team, pos, dir, r_range, r_half_angle, .{});
            g.emit(.{ .area = .{ .p = pos, .dir = dir, .radius = r_range, .a = ctx.spell.def, .src = e } });
            for (targets.slice()) |dst| {
                if (c.kits.realmIsolated(g, e, dst)) continue;
                g.hit(.{ .src = e, .dst = dst, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style });
                const dp = g.w.get(dst, .pos) orelse continue;
                const to_cass = pos.sub(dp.p);
                const facing = if (to_cass.len() < 1e-3)
                    true
                else
                    Vec2.fromAngle(dp.face).dot(to_cass.norm()) > 0.0;
                if (facing) {
                    _ = c.effect.applyCc(g, e, dst, .stun, r_cc_dur, 1.0);
                } else {
                    _ = c.effect.applyCc(g, e, dst, .slow, r_cc_dur, r_slow_amt);
                }
            }
        },
        else => {},
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const dyn = c.dyn(h);
    const u = g.w.get(e, .unit) orelse return;

    // R Petrifying Gaze windup telegraph cone
    if (h.cast.slot == 3 and h.cast.t > def.abilities[3].windup - 1.5 * c.dt) {
        const pos = c.posOf(g, e);
        const dir = c.dirTo(pos, h.cast.at).angle();
        g.fx(pos, .{
            .kind = .telegraph_cone,
            .dur = def.abilities[3].windup,
            .radius = r_range,
            .width = r_half_angle,
            .dir = dir,
            .team = u.team,
            .color = style.vfx_pal.venom,
        });
    }

    for (0..2) |i| {
        if (dyn.f[i] > 0) {
            dyn.f[i] -= c.dt;
            if (dyn.f[i] <= 0) {
                dyn.f[i] = 0;
                dyn.ent[i] = .none;
            }
        }
    }
    if (dyn.f[7] > 0) {
        dyn.f[7] -= c.dt;
        if (dyn.f[7] <= 0) {
            dyn.f[7] = 0;
            if (dyn.u[2] == 0) dyn.ent[3] = .none;
        }
    }

    // Delayed Q Noxious Blast detonation
    if (dyn.u[0] == 1) {
        dyn.f[4] -= c.dt;
        if (dyn.f[4] <= 0) {
            dyn.u[0] = 0;
            dyn.f[4] = 0;
            const at = dyn.pt[0];
            const total_dmg = dyn.f[5];
            const dps = total_dmg / q_poison_dur;
            const q_rank = dyn.u[1];
            const targets = c.effect.queryCircle(g, e, u.team, at, q_radius, .{});
            const q_def = &data.hero(h.kind).abilities[0];
            g.emit(.{ .area = .{ .p = at, .dir = 0, .radius = q_radius, .a = q_def, .src = e } });
            var hit_hero = false;
            for (targets.slice()) |dst| {
                if (c.kits.realmIsolated(g, e, dst)) continue;
                const du = g.w.get(dst, .unit) orelse continue;
                if (du.kind == .hero) hit_hero = true;
                markPoisoned(dyn, dst, du.kind == .hero);
                g.hit(.{ .src = e, .dst = dst, .amount = dps * c.dt, .dtype = .magic, .flags = .{ .ability = true }, .style = q_def.style });
                if (g.w.get(dst, .buffs)) |db| {
                    db.add(.{ .kind = .burn, .value = dps, .time = q_poison_dur + c.dt * 0.5, .src = e });
                }
            }
            if (hit_hero) {
                const ms_pct: f32 = 0.30 + 0.05 * @as(f32, @floatFromInt(c.rankIdx(q_rank, 5)));
                if (g.w.get(e, .buffs)) |sb| {
                    sb.add(.{ .kind = .ms, .value = ms_pct, .time = q_poison_dur, .dur = q_poison_dur });
                }
            }
        }
    }

    // Delayed W Miasma landing -> spawn 5-pool curved arc
    if (dyn.u[3] == 1) {
        dyn.f[8] -= c.dt;
        if (dyn.f[8] <= 0) {
            dyn.u[3] = 0;
            dyn.f[8] = 0;
            g.fields.clearSlot(g, e, 1);
            const w_def = &data.hero(h.kind).abilities[1];
            for (0..5) |i| {
                const pp = wPoolPos(dyn.pt[1], dyn.pt[2], i);
                if (g.fields.spawnGroundZone(e, u.team, pp, w_pool_radius, w_dur, 0, 0, .magic)) |idx| {
                    g.fields.list[idx].tag = w_tag;
                    g.fields.list[idx].slot = 1;
                    g.fields.list[idx].cc_amt = dyn.f[9];
                }
                g.emit(.{ .area = .{ .p = pp, .dir = dyn.pt[2].angle(), .radius = w_pool_radius, .a = w_def, .src = e, .variant = 1 } });
            }
            g.emit(.{ .area = .{ .p = dyn.pt[1], .dir = dyn.pt[2].angle(), .radius = w_radius, .a = w_def, .src = e } });
        }
    }

    // R Petrifying Gaze stone shatter when petrify stun expires
    const r_def = &data.hero(h.kind).abilities[3];
    var pq = g.w.query(&.{ .unit, .pos, .buffs });
    while (pq.next()) |pr| {
        const pu = pr.get(.unit);
        if (!pu.alive or pu.kind.structure() or pu.team == u.team) continue;
        const pbf = pr.get(.buffs);
        for (pbf.list) |bx| {
            if (bx.kind == .stun and bx.src.eql(e) and bx.time > 0.0001 and bx.time <= c.dt + 0.0001) {
                g.emit(.{ .area = .{ .p = pr.get(.pos).p, .dir = 0, .radius = 120, .a = r_def, .src = e, .variant = 1 } });
                break;
            }
        }
    }

    // W Miasma continuous slow + grounded + single-instance 0.5s DoT across all pools
    var w_active = false;
    var w_slow_amt: f32 = 0.40;
    for (g.fields.list) |f| {
        if (f.kind != .ground_zone or f.left <= 0 or f.tag != w_tag) continue;
        if (!f.owner.eql(e)) continue;
        w_active = true;
        if (f.cc_amt > 0) w_slow_amt = f.cc_amt;
        break;
    }
    if (w_active) {
        dyn.f[11] += c.dt;
        const do_dmg = dyn.f[11] >= w_tick;
        if (do_dmg) dyn.f[11] -= w_tick;
        const w_style = data.hero(h.kind).abilities[1].style;
        var eq = g.w.query(&.{ .unit, .pos, .health });
        while (eq.next()) |er| {
            const eu = er.get(.unit);
            if (eu.kind.structure() or !g.targetable(er.e, u.team)) continue;
            if (c.kits.realmIsolated(g, e, er.e)) continue;
            if (!inMiasma(g, e, er.e)) continue;
            _ = c.effect.applyCc(g, e, er.e, .slow, 0.20, w_slow_amt);
            _ = c.effect.applyCc(g, e, er.e, .grounded, 0.20, 1.0);
            if (do_dmg and dyn.f[10] > 0) {
                g.hit(.{ .src = e, .dst = er.e, .amount = dyn.f[10], .dtype = .magic, .flags = .{ .ability = true }, .style = w_style });
            }
        }
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = tu;
    _ = dealt;
    if (!flags.ability or flags.proc) return;
    const dyn = c.dyn(h);
    if (dyn.u[2] == 1 and dst.eql(dyn.ent[3])) {
        if (!dyn.ent[2].isNone()) {
            if (g.w.get(dyn.ent[2], .pos)) |pp| {
                if (pp.p.dist(c.posOf(g, dst)) > e_speed * c.dt + 40.0) return;
            }
        }
        _ = c.effect.healUnit(g, src, src, dyn.f[6]);
        g.emit(.{ .area = .{ .p = c.posOf(g, src), .dir = 0, .radius = 80, .a = &data.hero(h.kind).abilities[2], .src = src, .variant = 1 } });
        dyn.u[2] = 0;
        dyn.f[6] = 0;
        dyn.ent[2] = .none;
    }
}

pub fn onKill(g: *Game, killer: Entity, kh: *comp.Hero, victim: Entity, victim_kind: data.UnitKind) void {
    _ = victim_kind;
    const dyn = c.dyn(kh);
    if (dyn.f[7] > 0 and victim.eql(dyn.ent[3])) {
        if (g.w.get(killer, .stats)) |st| {
            kh.mp = @min(st.mp, kh.mp + e_mana);
        }
        dyn.f[7] = 0;
        dyn.u[2] = 0;
        dyn.ent[2] = .none;
        dyn.ent[3] = .none;
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    _ = st;
    _ = a;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        3 => if (dist <= 800 and (ehp.hp < ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.85)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
            return true;
        },
        0 => if (dist <= 820) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.35)) } });
            return true;
        },
        1 => if (dist <= 680) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp.add(vel.mul(0.20)) } });
            return true;
        },
        2 => if (dist <= e_range and !findETarget(g, e, tp).isNone()) {
            _ = h;
            _ = p;
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            return true;
        },
        else => {},
    }
    return false;
}

test "cassiopeia passive grants 4 ms per level" {
    const g = try c.testDuel(.cassiopeia);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const st = g.w.get(g.player, .stats).?;
    const expected_ms = def.base.ms + 4.0 * @as(f32, @floatFromInt(h.level));
    try c.std.testing.expectApproxEqAbs(expected_ms, st.ms, 0.5);
}

test "cassiopeia Q emits telegraph_ring, boosts E damage, and grants MS on hero hit" {
    const g = try c.testDuel(.cassiopeia);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();

    const base_ms = g.w.get(p, .stats).?.ms;
    const hp_before_raw_e = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.4);
    const dmg_unpoisoned = hp_before_raw_e - g.w.get(foe, .health).?.hp;

    // Cast Q -> emits telegraph_ring during 0.4s delay, then poisons enemy hero and grants MS
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.40);
    var saw_q_ring = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == q_radius) {
        saw_q_ring = true;
    };
    try c.std.testing.expect(saw_q_ring);

    c.runSim(g, 0.45);
    try c.std.testing.expect(g.w.get(p, .stats).?.ms > base_ms + 30.0);

    const hp_before_pois_e = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.4);
    const dmg_poisoned = hp_before_pois_e - g.w.get(foe, .health).?.hp;
    try c.std.testing.expect(dmg_poisoned > dmg_unpoisoned + 40.0);
}

test "cassiopeia W launches arcing bolts into grounded pools and R telegraphs cone" {
    const g = try c.testDuel(.cassiopeia);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();
    const hp0 = g.w.get(foe, .health).?.hp;

    // Cast W at foe -> launches 5 arcing projectiles, then spawns 5 slot-1 pools that slow and ground
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.35);
    var arc_count: usize = 0;
    var pq = g.w.query(&.{.proj});
    while (pq.next()) |pr| if (pr.get(.proj).src.eql(p) and pr.get(.proj).arc_h > 0) {
        arc_count += 1;
    };
    try c.std.testing.expectEqual(@as(usize, 5), arc_count);

    c.runSim(g, 0.30);
    var pool_count: usize = 0;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.owner.eql(p) and f.slot == 1 and f.left > 0) pool_count += 1;
    }
    try c.std.testing.expectEqual(@as(usize, 5), pool_count);

    const fb = g.w.get(foe, .buffs).?;
    try c.std.testing.expect(fb.has(.grounded));
    try c.std.testing.expect(fb.has(.slow));
    try c.std.testing.expect(c.effect.blocksDash(fb));

    // Clear foe buffs and test R telegraph_cone during windup, then facing stun
    fb.* = .{};
    g.w.get(foe, .pos).?.face = c.std.math.pi;
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.15);
    var saw_r_cone = false;
    var rfq = g.w.query(&.{.fx});
    while (rfq.next()) |fr| if (fr.get(.fx).kind == .telegraph_cone and fr.get(.fx).radius == r_range) {
        saw_r_cone = true;
    };
    try c.std.testing.expect(saw_r_cone);

    c.runSim(g, 0.55);
    try c.std.testing.expect(g.w.get(foe, .health).?.hp < hp0);
    try c.std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));

    // Reset CD & buffs, face foe away (face = 0) -> R should slow instead of stun
    g.w.get(foe, .buffs).?.* = .{};
    g.w.get(p, .hero).?.cd[3] = 0;
    g.w.get(foe, .pos).?.face = 0;
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.7);
    try c.std.testing.expect(!g.w.get(foe, .buffs).?.has(.stun));
    try c.std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
}
