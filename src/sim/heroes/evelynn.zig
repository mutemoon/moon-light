//! Evelynn, Agony's Embrace — camouflaged AP assassin with Allure charm and Last Caress execute.
const c = @import("common.zig");
const style = @import("../../style.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const shade_delay: f32 = 4.0;
const q_dart_range: f32 = 800;
const q_dart_speed: f32 = 1800;
const q_spike_range: f32 = 550;
const q_recast_win: f32 = 4.0;
const q_mark_dur: f32 = 4.0;
const w_range: f32 = 1400;
const w_cook_time: f32 = 2.5;
const w_total_dur: f32 = 5.0;
const w_shred_dur: f32 = 4.0;
const e_range: f32 = 210;
const e_emp_range: f32 = 300;
const r_range: f32 = 500;
const r_half_angle: f32 = 1.15;
const r_back_blink: f32 = 400;

pub const def: data.HeroDef = .{
    .name = "Evelynn",
    .title = "Agony's Embrace",
    .role = "Assassin",
    .lore = "A nocturnal shadow demon that stalks from out-of-combat camouflage before shattering charmed prey.",
    .passive = .{
        "Demon Shade",
        "After 4s out of combat, regenerates rapidly below a health threshold; from level 6+, also gains camouflage stealth and empowers Whiplash.",
    },
    .base = .{
        .hp = 642,
        .mp = 315,
        .hp_regen = 8.5,
        .mp_regen = 1.6,
        .ad = 61,
        .armor = 37,
        .mr = 32,
        .attack_speed = 0.667,
        .ms = 335,
        .range = 125,
    },
    .per = .{
        .hp = 98,
        .mp = 42,
        .hp_regen = 0.75,
        .mp_regen = 0.6,
        .ad = 3.0,
        .armor = 4.7,
        .mr = 2.05,
        .as_pct = 0.021,
    },
    .projectile_speed = 0,
    .visual_base = .soot,
    .abilities = .{
        .{
            .name = "Hate Spike",
            .desc = "Fires a lasher dart that marks the first enemy hit, then grants up to 3 free recast spikes onto the nearest enemy, dealing bonus magic damage to the marked target.",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 4,
            .mana = 40,
            .dmg = 25,
            .dmg_per = 5,
            .ap = 0.25,
            .dtype = .magic,
            .range = q_dart_range,
            .radius = 55,
            .speed = q_dart_speed,
            .windup = 0.2,
            .recover = 0.05,
        },
        .{
            .name = "Allure",
            .desc = "Curses a target enemy for 5s. Detonating the curse before 2.5s slows by 45%; detonating at 2.5s or later charms the target and shreds magic resist.",
            .kind = .special,
            .style = .ult_control,
            .cd = 15,
            .cd_per = 1,
            .mana = 60,
            .dtype = .magic,
            .range = w_range,
            .windup = 0.2,
            .recover = 0.05,
        },
        .{
            .name = "Whiplash",
            .desc = "Dashes to strike a nearby enemy for magic damage plus target max-HP damage and gains a burst of movement speed. Demon Shade empowers the strike and its dash.",
            .kind = .special,
            .style = .dash_strike,
            .cd = 8,
            .mana = 40,
            .dmg = 60,
            .dmg_per = 30,
            .dtype = .magic,
            .range = e_range,
            .speed = 1400,
            .windup = 0.15,
            .recover = 0.05,
        },
        .{
            .name = "Last Caress",
            .desc = "Briefly becomes untargetable, unleashes a frontal crescent dealing massive magic damage (2.4x to enemies below 30% HP), and blinks backward 400 units.",
            .kind = .special,
            .style = .ult_burst,
            .cd = 120,
            .cd_per = 20,
            .mana = 100,
            .dmg = 125,
            .dmg_per = 125,
            .ap = 0.75,
            .dtype = .magic,
            .range = r_range,
            .radius = r_half_angle,
            .windup = 0.35,
            .recover = 0.1,
        },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .rabadons, .zhonyas, .riftmaker, .void_staff },
};

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    const r: f32 = @floatFromInt(h.rank[slot] -| 1);
    return switch (slot) {
        0 => 40.0 + 5.0 * r,
        1 => 60.0 + 10.0 * r,
        2 => 40.0 + 5.0 * r,
        3 => 100.0,
        else => 0.0,
    };
}

pub fn untargetable(g: *const Game, e: Entity, h: *const comp.Hero) bool {
    if (!g.w.get(e, .unit).?.alive) return false;
    return h.cast.slot == 3 or c.dynConst(h).f[3] > 0;
}

pub fn onIncomingCc(g: *const Game, dst: Entity, h: *comp.Hero, cc: data.Cc) bool {
    _ = g;
    _ = dst;
    _ = cc;
    return h.cast.slot == 3 or c.dynConst(h).f[3] > 0;
}

fn breakShade(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    d.f[4] = shade_delay;
    if (g.w.get(e, .unit)) |u| u.stealth = .none;
}

pub fn onHurt(g: *Game, e: Entity, h: *comp.Hero, max_hp: f32, dealt: f32, dtype: data.DamageType) void {
    _ = max_hp;
    _ = dealt;
    _ = dtype;
    breakShade(g, e, h);
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    _ = slot;
    breakShade(g, e, h);
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    _ = target;
    const h = g.w.get(e, .hero) orelse return;
    breakShade(g, e, h);
}

const q_spike_speed: f32 = 2600;
const q_mark_val_min: f32 = 0.5;
const q_mark_val_max: f32 = 3.5;
const w_mark_val_min: f32 = 9.5;
const w_mark_val_max: f32 = 20.5;
const w_mark_cooking: f32 = 10.0;
const w_mark_cooked: f32 = 20.0;
const r_exec_val_min: f32 = 29.5;
const r_exec_val_max: f32 = 30.5;
const r_exec_val: f32 = 30.0;

fn syncMarkerBuff(g: *Game, src: Entity, dst: Entity, val_min: f32, val_max: f32, new_val: f32, time_rem: f32, fill_dur: f32) void {
    if (dst.isNone()) return;
    const b = g.w.get(dst, .buffs) orelse return;
    var updated = false;
    var cleared = false;
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.value >= val_min and x.value <= val_max) {
            if (new_val <= 0 or time_rem <= 0) {
                x.* = .{};
                cleared = true;
            } else if (!updated) {
                x.value = new_val;
                x.time = time_rem;
                x.dur = fill_dur;
                updated = true;
            } else {
                x.* = .{};
                cleared = true;
            }
        }
    }
    if (cleared) b.settle();
    if (new_val > 0 and time_rem > 0 and !updated) {
        b.add(.{ .kind = .stats, .value = new_val, .time = time_rem, .dur = fill_dur, .src = src });
    }
}

fn computeBackBlinkDest(g: *Game, e: Entity, p: Vec2, dir: Vec2) Vec2 {
    const back_dir = dir.mul(-1.0);
    var dist = r_back_blink;
    while (dist > 0 and !g.nav.walkable(p.add(back_dir.mul(dist)))) dist -= 25.0;
    const raw = if (dist > 0) p.add(back_dir.mul(dist)) else p;
    return c.kits.clampPos(g, e, g.nav.snap(raw));
}

fn resolveWhiplashImpact(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[5] == 0) return;
    const empowered = d.u[5] == 2;
    const tgt = d.ent[1];
    const rank = @max(1, d.u[6]);
    d.u[5] = 0;
    d.ent[1] = .none;
    d.f[5] = 0;

    const p = c.posOf(g, e);
    const e_abi = &data.hero(h.kind).abilities[2];
    const st = g.w.get(e, .stats).?.*;
    const face = if (g.w.get(e, .pos)) |pos| pos.face else 0.0;
    const alive_tgt = g.aliveUnit(tgt);
    const hit_p = if (alive_tgt != null) c.posOf(g, tgt) else p.add(Vec2.fromAngle(face).mul(70.0));
    const dir = if (alive_tgt != null and hit_p.dist(p) > 1.0) c.dirTo(p, hit_p) else Vec2.fromAngle(face);

    const r_idx: f32 = @floatFromInt(rank -| 1);
    const base = if (empowered) (85.0 + 35.0 * r_idx) else (60.0 + 30.0 * r_idx);
    const pct = if (empowered)
        (0.04 + 0.025 * (st.ap / 100.0))
    else
        (0.03 + 0.015 * (st.ap / 100.0));

    g.emit(.{ .area = .{ .p = hit_p, .dir = dir.angle(), .radius = 160, .a = e_abi, .src = e, .variant = if (empowered) 2 else 1 } });

    if (alive_tgt) |tu| {
        if (!tu.kind.structure() and !c.kits.realmIsolated(g, e, tgt)) {
            const thp = g.w.get(tgt, .health).?;
            var hp_dmg = thp.max * pct;
            if (tu.kind.wild()) hp_dmg = @min(hp_dmg, 450.0);
            g.hit(.{ .src = e, .dst = tgt, .amount = base + hp_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = e_abi.style });
        }
    }
    if (empowered) {
        const swept = c.effect.queryRect(g, e, c.teamOf(g, e), p, dir.angle(), e_emp_range, 75.0, .{ .exclude = tgt });
        for (swept.slice()) |dst| {
            if (c.kits.realmIsolated(g, e, dst)) continue;
            const dhp = g.w.get(dst, .health).?;
            const du = g.w.get(dst, .unit).?;
            var hp_dmg = dhp.max * pct;
            if (du.kind.wild()) hp_dmg = @min(hp_dmg, 450.0);
            g.hit(.{ .src = e, .dst = dst, .amount = base + hp_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = e_abi.style });
        }
    }
}

pub fn onDeath(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    syncMarkerBuff(g, e, d.ent[0], q_mark_val_min, q_mark_val_max, 0, 0, 0);
    syncMarkerBuff(g, e, d.ent[2], w_mark_val_min, w_mark_val_max, 0, 0, 0);
    d.* = .{};
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const u = g.w.get(e, .unit).?;
    const hp = g.w.get(e, .health).?;
    const st = g.w.get(e, .stats).?.*;
    const p = c.posOf(g, e);

    // Initialize out-of-combat timer once on spawn.
    if (d.u[7] == 0) {
        d.u[7] = 1;
        d.f[4] = shade_delay;
    }

    // Emit windup telegraphs on the first active windup tick for Q, E, and R.
    if (h.cast.slot < 4 and h.cast.t > 0) {
        if (d.u[4] != h.cast.slot + 1) {
            d.u[4] = h.cast.slot + 1;
            const dir = c.dirTo(p, h.cast.at);
            const ang = dir.angle();
            const dur = h.cast.t + c.dt;
            switch (h.cast.slot) {
                0 => {
                    const q_abi = &def.abilities[0];
                    const start = p.add(dir.mul(u.radius));
                    g.fx(start, .{
                        .kind = .telegraph_rect,
                        .dur = dur,
                        .radius = q_dart_range,
                        .width = q_abi.radius,
                        .dir = ang,
                        .to = start.add(dir.mul(q_dart_range)),
                        .team = u.team,
                        .color = style.vfx_pal.rose,
                    });
                },
                2 => {
                    const reach_r: f32 = if (d.u[3] != 0) e_emp_range else e_range;
                    const half_w: f32 = if (d.u[3] != 0) 75.0 else 50.0;
                    g.fx(p, .{
                        .kind = .telegraph_rect,
                        .dur = dur,
                        .radius = reach_r,
                        .width = half_w,
                        .dir = ang,
                        .to = p.add(dir.mul(reach_r)),
                        .team = u.team,
                        .color = style.vfx_pal.shadow,
                    });
                },
                3 => {
                    g.fx(p, .{
                        .kind = .telegraph_cone,
                        .dur = dur,
                        .radius = r_range,
                        .width = r_half_angle,
                        .dir = ang,
                        .team = u.team,
                        .color = style.vfx_pal.shadow,
                    });
                    const dest = computeBackBlinkDest(g, e, p, dir);
                    g.emit(.{ .area = .{ .p = dest, .dir = ang, .radius = 85.0, .a = &def.abilities[3], .src = e, .variant = 3 } });
                    d.f[6] = dur;
                },
                else => {},
            }
        }
    } else {
        d.u[4] = 0;
    }

    // Decay R shadow windup and post-R untargetable tail.
    if (d.f[6] > 0) d.f[6] = @max(0.0, d.f[6] - c.dt);
    if (d.f[3] > 0) d.f[3] = @max(0.0, d.f[3] - c.dt);

    // Resolve E Whiplash impact on dash arrival.
    if (d.u[5] > 0) {
        d.f[5] -= c.dt;
        const mv = g.w.get(e, .mover).?;
        if (mv.dash_t <= 0 or d.f[5] <= 0) {
            resolveWhiplashImpact(g, e, h);
        }
    }

    // Tick Q recast window and mark timer.
    _ = d.recast.tick(c.dt);
    if (d.f[0] > 0) {
        d.f[0] -= c.dt;
        if (d.f[0] <= 0 or g.aliveUnit(d.ent[0]) == null) {
            syncMarkerBuff(g, e, d.ent[0], q_mark_val_min, q_mark_val_max, 0, 0, 0);
            d.ent[0] = .none;
            d.u[0] = 0;
            d.f[0] = 0;
        }
    }
    if (d.f[1] > 0) {
        d.f[1] -= c.dt;
        if (d.f[1] <= 0) {
            d.u[1] = 0;
            d.f[1] = 0;
        }
    }

    // Tick W Allure curse timer.
    if (d.u[2] > 0) {
        if (g.aliveUnit(d.ent[2]) == null) {
            syncMarkerBuff(g, e, d.ent[2], w_mark_val_min, w_mark_val_max, 0, 0, 0);
            d.ent[2] = .none;
            d.u[2] = 0;
            d.f[2] = 0;
        } else {
            const prev_t = d.f[2];
            d.f[2] += c.dt;
            if (prev_t < w_cook_time and d.f[2] >= w_cook_time) {
                const rem = @max(0.1, w_total_dur - d.f[2]);
                syncMarkerBuff(g, e, d.ent[2], w_mark_val_min, w_mark_val_max, w_mark_cooked, rem, 0);
                const tp = c.posOf(g, d.ent[2]);
                const w_abi = &data.hero(h.kind).abilities[1];
                g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(tp, p).angle(), .radius = 95.0, .a = w_abi, .src = e, .variant = 1 } });
            }
            if (d.f[2] >= w_total_dur) {
                syncMarkerBuff(g, e, d.ent[2], w_mark_val_min, w_mark_val_max, 0, 0, 0);
                d.ent[2] = .none;
                d.u[2] = 0;
                d.f[2] = 0;
            }
        }
    }

    // R Last Caress execute indicator (<30% HP enemy heroes while R is learned and ready).
    if (h.rank[3] > 0 and h.cd[3] <= 0) {
        var eq = g.w.query(&.{ .unit, .pos, .health, .buffs });
        while (eq.next()) |row| {
            const eu = row.get(.unit);
            if (!eu.alive or eu.kind != .hero or eu.team == u.team or c.kits.realmIsolated(g, e, row.e)) continue;
            const ehp = row.get(.health);
            const in_exec = ehp.hp < ehp.max * 0.30 and row.get(.pos).p.dist(p) <= r_range * 2.5;
            syncMarkerBuff(g, e, row.e, r_exec_val_min, r_exec_val_max, if (in_exec) r_exec_val else 0, 0.25, 0);
        }
    }

    // Demon Shade passive: 4s out of combat -> rapid regen below threshold + camouflage at lvl 6+.
    if (d.f[4] > 0) {
        d.f[4] = @max(0.0, d.f[4] - c.dt);
        if (u.stealth == .camouflage) u.stealth = .none;
    } else {
        if (d.u[3] == 0) {
            d.u[3] = 1; // Empowered Whiplash armed upon entering Demon Shade
            h.cd[2] = 0;
        }
        if (h.level >= 6 and u.reveal <= 0) {
            u.stealth = .camouflage;
        }
        const threshold = c.effect.levelLerp(h.level, 250.0, 630.0) + 2.50 * st.ap;
        if (hp.hp < threshold) {
            const regen_rate = c.effect.levelLerp(h.level, 15.0, 165.0);
            const before = hp.hp;
            hp.hp = @min(threshold, hp.hp + regen_rate * c.dt);
            h.healing_done += @max(0.0, hp.hp - before);
        }
    }
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    _ = cursor;
    if (slot != 0) return false;
    const d = c.dyn(h);
    if (!d.recast.active()) return false;
    if (g.w.get(e, .buffs)) |b| if (c.effect.blocksCast(b)) return false;

    const p = c.posOf(g, e);
    var target = c.nearestHero(g, e, p, q_spike_range);
    if (target.isNone()) target = c.nearestEnemy(g, e, p, q_spike_range);
    if (target.isNone()) return false;

    _ = d.recast.advance(q_recast_win);
    breakShade(g, e, h);
    if (g.w.get(e, .unit)) |u| u.reveal = 1.2;
    h.recall = 0;

    const tp = c.posOf(g, target);
    const dir = c.dirTo(p, tp);
    if (g.w.get(e, .pos)) |pos| pos.face = dir.angle();

    const st = g.w.get(e, .stats).?.*;
    const q_abi = &data.hero(h.kind).abilities[0];
    const dmg = q_abi.damage(h.rank[0], st);
    const rad: f32 = if (g.w.get(e, .unit)) |u| u.radius else 0;
    g.emit(.{ .area = .{ .p = p, .dir = dir.angle(), .radius = q_spike_range, .a = q_abi, .src = e, .variant = 1 } });
    _ = c.projectile.spawnLinear(g, .{
        .src = e,
        .team = c.teamOf(g, e),
        .start = p.add(dir.mul(rad * 0.4)),
        .dir = dir,
        .speed = q_spike_speed,
        .range = q_spike_range,
        .width = 55.0,
        .dmg = dmg,
        .dtype = q_abi.dtype,
        .pierce = true,
        .ability = q_abi,
        .color = style.vfx_pal.rose,
        .vfx_slot = 0,
        .vfx_variant = 1,
    });
    return true;
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    const d = c.dyn(h);
    breakShade(g, src, h);
    if (flags.proc or tu.kind.structure()) return;

    const st = g.w.get(src, .stats).?.*;

    // Detonate W Allure curse on any basic attack or ability hit.
    if (d.u[2] > 0 and d.ent[2].eql(dst)) {
        const cooked = d.f[2] >= w_cook_time;
        const w_rank = d.u[2];
        syncMarkerBuff(g, src, dst, w_mark_val_min, w_mark_val_max, 0, 0, 0);
        d.ent[2] = .none;
        d.u[2] = 0;
        d.f[2] = 0;
        const w_abi = &data.hero(h.kind).abilities[1];
        g.emit(.{ .area = .{ .p = c.posOf(g, dst), .dir = 0, .radius = 120.0, .a = w_abi, .src = src, .variant = if (cooked) 2 else 3 } });
        if (cooked) {
            const charm_dur = 1.25 + 0.25 * @as(f32, @floatFromInt(w_rank -| 1));
            _ = c.effect.applyCc(g, src, dst, .charm, charm_dur, 0);
            const shred_pct = 0.35 + 0.025 * @as(f32, @floatFromInt(w_rank -| 1));
            if (g.w.get(dst, .hero) != null) {
                if (g.w.get(dst, .buffs)) |tb| {
                    if (g.w.get(dst, .stats)) |ts| {
                        tb.add(.{ .kind = .stats, .stats = .{ .mr = -ts.mr * shred_pct }, .time = w_shred_dur, .src = src });
                    }
                }
            } else if (g.w.get(dst, .stats)) |ts| {
                ts.mr = @max(0.0, ts.mr * (1.0 - shred_pct));
            }
        } else {
            _ = c.effect.applyCc(g, src, dst, .slow, 0.75, 0.45);
        }
    }

    // Q Hate Spike mark proc or initial dart marking.
    if (d.u[0] > 0 and d.ent[0].eql(dst) and d.f[0] > 0) {
        d.u[0] -= 1;
        syncMarkerBuff(g, src, dst, q_mark_val_min, q_mark_val_max, @floatFromInt(d.u[0]), d.f[0], 0);
        if (d.u[0] == 0) {
            d.ent[0] = .none;
            d.f[0] = 0;
        }
        const bonus = 15.0 + 10.0 * @as(f32, @floatFromInt(h.rank[0] -| 1)) + 0.25 * st.ap;
        g.hit(.{ .src = src, .dst = dst, .amount = bonus, .dtype = .magic, .flags = .{ .proc = true }, .style = .bolt_magic });
    } else if (d.u[1] > 0 and flags.ability) {
        d.u[1] = 0;
        d.f[1] = 0;
        d.ent[0] = dst;
        d.u[0] = 3;
        d.f[0] = q_mark_dur;
        syncMarkerBuff(g, src, dst, q_mark_val_min, q_mark_val_max, 3.0, q_mark_dur, 0);
        const q_abi = &data.hero(h.kind).abilities[0];
        const sp = c.posOf(g, src);
        const dp = c.posOf(g, dst);
        g.emit(.{ .area = .{ .p = dp, .dir = c.dirTo(sp, dp).angle(), .radius = 95.0, .a = q_abi, .src = src, .variant = 2 } });
    }
}

fn findAllureTarget(g: *Game, e: Entity, p: Vec2, cursor: Vec2) Entity {
    const team = c.teamOf(g, e);
    var best_hero: Entity = .none;
    var best_hero_d: f32 = 380;
    var best_any: Entity = .none;
    var best_any_d: f32 = 380;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.aimable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(p) > w_range + tu.radius) continue;
        const cd = tp.dist(cursor);
        if (tu.kind == .hero) {
            if (cd < best_hero_d) {
                best_hero_d = cd;
                best_hero = r.e;
            }
        } else if (cd < best_any_d) {
            best_any_d = cd;
            best_any = r.e;
        }
    }
    if (!best_hero.isNone()) return best_hero;
    if (!best_any.isNone()) return best_any;
    const fh = c.nearestHero(g, e, p, w_range);
    return if (!fh.isNone()) fh else c.nearestEnemy(g, e, p, w_range);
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
            d.u[1] = 1;
            d.f[1] = 0.6;
            d.recast.arm(0, q_recast_win, 4);
            const dir = c.dirTo(p, ctx.cursor);
            const rad: f32 = if (g.w.get(e, .unit)) |u| u.radius else 0;
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = c.teamOf(g, e),
                .start = p.add(dir.mul(rad)),
                .dir = dir,
                .speed = q_dart_speed,
                .range = q_dart_range,
                .width = a.radius,
                .dmg = ctx.dmg,
                .dtype = a.dtype,
                .pierce = false,
                .ability = a,
                .color = style.vfx_pal.rose,
                .vfx_slot = 0,
                .vfx_variant = 0,
            });
        },
        1 => {
            const tgt = findAllureTarget(g, e, p, ctx.cursor);
            if (tgt.isNone()) {
                h.cd[1] = 0;
                h.mp = @min(ctx.stats.mp, h.mp + manaCost(h, 1));
                return;
            }
            if (!d.ent[2].isNone() and !d.ent[2].eql(tgt)) {
                syncMarkerBuff(g, e, d.ent[2], w_mark_val_min, w_mark_val_max, 0, 0, 0);
            }
            d.ent[2] = tgt;
            d.f[2] = 0;
            d.u[2] = ctx.spell.rank;
            syncMarkerBuff(g, e, tgt, w_mark_val_min, w_mark_val_max, w_mark_cooking, w_cook_time + 0.05, w_cook_time + 0.05);
            g.fx(c.posOf(g, tgt), .{ .kind = .telegraph_ring, .dur = w_cook_time, .radius = 95, .team = c.teamOf(g, e), .color = style.vfx_pal.shadow });
        },
        2 => {
            const empowered = d.u[3] != 0;
            d.u[3] = 0;
            const reach_r: f32 = if (empowered) e_emp_range else e_range;
            var tgt = c.nearestHero(g, e, p, reach_r);
            if (tgt.isNone()) tgt = c.nearestEnemy(g, e, p, reach_r);
            const dash_to = if (!tgt.isNone()) c.posOf(g, tgt) else ctx.cursor;
            const dashed = c.effect.dashUnit(g, e, .{
                .cursor = dash_to,
                .range = reach_r,
                .speed = 1600,
                .wall_mode = .cross_if_landable,
            });
            if (g.w.get(e, .buffs)) |b| {
                const ms_amt = 0.30 + 0.05 * @as(f32, @floatFromInt(ctx.spell.rank -| 1));
                b.add(.{ .kind = .ms, .value = ms_amt, .time = 2.0 });
            }
            d.u[5] = if (empowered) 2 else 1;
            d.ent[1] = tgt;
            d.u[6] = ctx.spell.rank;
            d.f[5] = 0.35;
            if (!dashed) {
                resolveWhiplashImpact(g, e, h);
            }
        },
        3 => {
            d.f[6] = 0;
            const dir = c.dirTo(p, ctx.cursor);
            const angle = dir.angle();
            const targets = c.effect.queryCone(g, e, c.teamOf(g, e), p, angle, r_range, r_half_angle, .{});
            g.emit(.{ .area = .{ .p = p, .dir = angle, .radius = r_range, .a = a, .src = e, .variant = 1 } });
            for (targets.slice()) |dst| {
                if (c.kits.realmIsolated(g, e, dst)) continue;
                syncMarkerBuff(g, e, dst, r_exec_val_min, r_exec_val_max, 0, 0, 0);
                const thp = g.w.get(dst, .health).?;
                const mult: f32 = if (thp.hp < thp.max * 0.30) 2.4 else 1.0;
                g.hit(.{ .src = e, .dst = dst, .amount = ctx.dmg * mult, .dtype = .magic, .flags = .{ .ability = true }, .style = a.style });
            }

            // Blink backward 400 units away from cast direction.
            const dest = computeBackBlinkDest(g, e, p, dir);
            const pos = g.w.get(e, .pos).?;
            pos.p = dest;
            pos.prev = dest;
            if (g.w.get(e, .mover)) |m| c.movement.stop(m);
            g.emit(.{ .area = .{ .p = dest, .dir = angle, .radius = 120.0, .a = a, .src = e, .variant = 2 } });
            d.f[3] = 0.22;
        },
        else => {},
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    const d = c.dynConst(h);
    if (slot == 1 and dist <= w_range * 0.9) {
        g.command(e, .{ .cast = .{ .slot = 1, .at = tp } });
        return true;
    }
    if (slot == 0 and d.recast.active() and dist <= q_spike_range) {
        g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
        return true;
    }
    // Hold burst slightly if Allure is still cooking nearby unless target is very low.
    if (d.u[2] > 0 and d.f[2] < w_cook_time and ehp.hp > ehp.max * 0.30 and slot != 1) {
        return false;
    }
    if (slot == 3) {
        const my_hp = g.w.get(e, .health) orelse return false;
        if (dist <= r_range * 0.9 and (ehp.hp < ehp.max * 0.45 or my_hp.hp < my_hp.max * 0.35)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
            return true;
        }
        return false;
    }
    return c.standardAiCombo(g, e, h, st, p, slot, a, tp, vel, dist, ehp);
}

test "evelynn kit mechanics: Demon Shade camouflage/regen, Q dart+3 spikes, W charm/MR shred, E %HP, R 2.4x execute+blink" {
    const g = try c.testDuel(.evelynn);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);

    const spot = c.posOf(g, p);
    g.teleport(foe, spot.add(.{ .x = 400, .y = 0 }));
    g.tick();

    // Test P Demon Shade: 4s out of combat -> camouflage + regen below threshold.
    const php = g.w.get(p, .health).?;
    php.hp = 200;
    c.dyn(g.w.get(p, .hero).?).f[4] = 0.05;
    c.runSim(g, 0.5);
    try c.std.testing.expectEqual(comp.Stealth.camouflage, g.w.get(p, .unit).?.stealth);
    try c.std.testing.expect(php.hp > 200);

    // Test W Allure: cook >= 2.5s then hit with Q dart + 3 spikes -> charm + MR shred + telegraphs!
    const foe_hp = g.w.get(foe, .health).?;
    const foe_mr0 = g.w.get(foe, .stats).?.mr;
    const hp0 = foe_hp.hp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = spot.add(.{ .x = 400, .y = 0 }) } });
    c.runSim(g, 0.25);
    var saw_w_ring = false;
    var fq_w = g.w.query(&.{.fx});
    while (fq_w.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring) {
        saw_w_ring = true;
    };
    try c.std.testing.expect(saw_w_ring);
    var saw_w_fill_dur = false;
    for (g.w.get(foe, .buffs).?.list) |bx| {
        if (bx.kind == .stats and @abs(bx.value - w_mark_cooking) < 0.05 and bx.dur > 2.4 and bx.dur < 2.7) {
            saw_w_fill_dur = true;
        }
    }
    try c.std.testing.expect(saw_w_fill_dur);
    c.runSim(g, 2.55);
    g.command(p, .{ .cast = .{ .slot = 0, .at = spot.add(.{ .x = 400, .y = 0 }) } });
    c.runSim(g, 0.05);
    var saw_q_rect = false;
    var fq_q = g.w.query(&.{.fx});
    while (fq_q.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect) {
        saw_q_rect = true;
    };
    try c.std.testing.expect(saw_q_rect);
    c.runSim(g, 0.4);
    try c.std.testing.expect(g.w.get(foe, .buffs).?.has(.charm));
    try c.std.testing.expect(g.w.get(foe, .stats).?.mr < foe_mr0);
    // Fire 3 free Q recasts and verify piercing spikes consume mark stacks.
    g.command(p, .{ .cast = .{ .slot = 0, .at = spot.add(.{ .x = 400, .y = 0 }) } });
    g.command(p, .{ .cast = .{ .slot = 0, .at = spot.add(.{ .x = 400, .y = 0 }) } });
    g.command(p, .{ .cast = .{ .slot = 0, .at = spot.add(.{ .x = 400, .y = 0 }) } });
    c.runSim(g, 0.25);
    try c.std.testing.expect(foe_hp.hp < hp0);
    try c.std.testing.expectEqual(@as(u8, 0), c.dyn(g.w.get(p, .hero).?).u[0]);

    // Test E Whiplash dash strike + MS burst.
    g.teleport(foe, c.posOf(g, p).add(.{ .x = 180, .y = 0 }));
    g.tick();
    const hp_before_e = foe_hp.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.3);
    try c.std.testing.expect(foe_hp.hp < hp_before_e);
    try c.std.testing.expect(g.w.get(p, .buffs).?.has(.ms));

    // Test R Last Caress telegraph_cone + execute (<30% HP -> 2.4x damage) + backward 400 blink.
    foe_hp.hp = foe_hp.max * 0.25;
    const r_start = c.posOf(g, p);
    const foe_pos = r_start.add(.{ .x = 250, .y = 0 });
    g.teleport(foe, foe_pos);
    g.tick();
    g.command(p, .{ .cast = .{ .slot = 3, .at = foe_pos } });
    g.tick();
    try c.std.testing.expect(c.kits.untargetable(g, p));
    var saw_r_cone = false;
    var fq_r = g.w.query(&.{.fx});
    while (fq_r.next()) |fr| if (fr.get(.fx).kind == .telegraph_cone) {
        saw_r_cone = true;
    };
    try c.std.testing.expect(saw_r_cone);
    c.runSim(g, 0.5);
    try c.std.testing.expect(c.posOf(g, p).x < r_start.x - 300);
    try c.std.testing.expect(!g.w.get(foe, .unit).?.alive or foe_hp.hp < foe_hp.max * 0.15);
}
