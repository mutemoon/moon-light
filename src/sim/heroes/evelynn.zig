//! Evelynn, Agony's Embrace — camouflaged AP assassin with Allure charm and Last Caress execute.
const c = @import("common.zig");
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

pub fn onDeath(g: *Game, e: Entity, h: *comp.Hero) void {
    _ = g;
    _ = e;
    c.dyn(h).* = .{};
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const u = g.w.get(e, .unit).?;
    const hp = g.w.get(e, .health).?;
    const st = g.w.get(e, .stats).?.*;

    // Initialize out-of-combat timer once on spawn.
    if (d.u[7] == 0) {
        d.u[7] = 1;
        d.f[4] = shade_delay;
    }

    // Decay post-R untargetable tail.
    if (d.f[3] > 0) d.f[3] = @max(0.0, d.f[3] - c.dt);

    // Tick Q recast window and mark timer.
    _ = d.recast.tick(c.dt);
    if (d.f[0] > 0) {
        d.f[0] -= c.dt;
        if (d.f[0] <= 0 or g.aliveUnit(d.ent[0]) == null) {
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
            d.ent[2] = .none;
            d.u[2] = 0;
            d.f[2] = 0;
        } else {
            d.f[2] += c.dt;
            if (d.f[2] >= w_total_dur) {
                d.ent[2] = .none;
                d.u[2] = 0;
                d.f[2] = 0;
            }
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
    g.emit(.{ .area = .{ .p = p, .dir = dir.angle(), .radius = q_spike_range, .a = q_abi, .src = e } });
    _ = c.rectHit(g, e, p, dir.angle(), q_spike_range, 55, q_abi, dmg, .none, 0, 0);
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
        d.ent[2] = .none;
        d.u[2] = 0;
        d.f[2] = 0;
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
            _ = c.fireBolt(g, e, ctx.cursor, a, ctx.dmg, q_dart_speed, q_dart_range, a.radius, false);
        },
        1 => {
            const tgt = findAllureTarget(g, e, p, ctx.cursor);
            if (tgt.isNone()) {
                h.cd[1] = 0;
                h.mp = @min(ctx.stats.mp, h.mp + manaCost(h, 1));
                return;
            }
            d.ent[2] = tgt;
            d.f[2] = 0;
            d.u[2] = ctx.spell.rank;
            g.fx(c.posOf(g, tgt), .{ .kind = .ring, .dur = w_cook_time, .radius = 90, .color = a.color });
        },
        2 => {
            const empowered = d.u[3] != 0;
            d.u[3] = 0;
            const reach_r: f32 = if (empowered) e_emp_range else e_range;
            var tgt = c.nearestHero(g, e, p, reach_r);
            if (tgt.isNone()) tgt = c.nearestEnemy(g, e, p, reach_r);
            const dash_to = if (!tgt.isNone()) c.posOf(g, tgt) else ctx.cursor;
            _ = c.effect.dashUnit(g, e, .{
                .cursor = dash_to,
                .range = reach_r,
                .speed = 1500,
                .wall_mode = .cross_if_landable,
            });
            if (!tgt.isNone()) {
                const thp = g.w.get(tgt, .health).?;
                const tu = g.w.get(tgt, .unit).?;
                const r_idx: f32 = @floatFromInt(ctx.spell.rank -| 1);
                const base = if (empowered) (85.0 + 35.0 * r_idx) else (60.0 + 30.0 * r_idx);
                const pct = if (empowered)
                    (0.04 + 0.025 * (ctx.stats.ap / 100.0))
                else
                    (0.03 + 0.015 * (ctx.stats.ap / 100.0));
                var hp_dmg = thp.max * pct;
                if (tu.kind.wild()) hp_dmg = @min(hp_dmg, 450.0);
                g.hit(.{ .src = e, .dst = tgt, .amount = base + hp_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = a.style });
            }
            if (g.w.get(e, .buffs)) |b| {
                const ms_amt = 0.30 + 0.05 * @as(f32, @floatFromInt(ctx.spell.rank -| 1));
                b.add(.{ .kind = .ms, .value = ms_amt, .time = 2.0 });
            }
        },
        3 => {
            const dir = c.dirTo(p, ctx.cursor);
            const angle = dir.angle();
            const targets = c.effect.queryCone(g, e, c.teamOf(g, e), p, angle, r_range, r_half_angle, .{});
            g.emit(.{ .area = .{ .p = p, .dir = angle, .radius = r_range, .a = a, .src = e } });
            for (targets.slice()) |dst| {
                if (c.kits.realmIsolated(g, e, dst)) continue;
                const thp = g.w.get(dst, .health).?;
                const mult: f32 = if (thp.hp < thp.max * 0.30) 2.4 else 1.0;
                g.hit(.{ .src = e, .dst = dst, .amount = ctx.dmg * mult, .dtype = .magic, .flags = .{ .ability = true }, .style = a.style });
            }

            // Blink backward 400 units away from cast direction.
            const back_dir = dir.mul(-1.0);
            var dist = r_back_blink;
            while (dist > 0 and !g.nav.walkable(p.add(back_dir.mul(dist)))) dist -= 25.0;
            const raw = if (dist > 0) p.add(back_dir.mul(dist)) else p;
            const dest = c.kits.clampPos(g, e, g.nav.snap(raw));
            const pos = g.w.get(e, .pos).?;
            g.flash(pos.p, e, .blink);
            pos.p = dest;
            pos.prev = dest;
            if (g.w.get(e, .mover)) |m| c.movement.stop(m);
            g.flash(dest, e, .blink);
            d.f[3] = 0.15;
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

    // Test W Allure: cook >= 2.5s then hit with Q dart + 3 spikes -> charm + MR shred!
    const foe_hp = g.w.get(foe, .health).?;
    const foe_mr0 = g.w.get(foe, .stats).?.mr;
    const hp0 = foe_hp.hp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = spot.add(.{ .x = 400, .y = 0 }) } });
    c.runSim(g, 2.8);
    g.command(p, .{ .cast = .{ .slot = 0, .at = spot.add(.{ .x = 400, .y = 0 }) } });
    c.runSim(g, 0.4);
    try c.std.testing.expect(g.w.get(foe, .buffs).?.has(.charm));
    try c.std.testing.expect(g.w.get(foe, .stats).?.mr < foe_mr0);
    // Fire 3 free Q recasts.
    g.command(p, .{ .cast = .{ .slot = 0, .at = spot.add(.{ .x = 400, .y = 0 }) } });
    g.command(p, .{ .cast = .{ .slot = 0, .at = spot.add(.{ .x = 400, .y = 0 }) } });
    g.command(p, .{ .cast = .{ .slot = 0, .at = spot.add(.{ .x = 400, .y = 0 }) } });
    g.tick();
    try c.std.testing.expect(foe_hp.hp < hp0);

    // Test E Whiplash dash strike + MS burst.
    g.teleport(foe, c.posOf(g, p).add(.{ .x = 180, .y = 0 }));
    g.tick();
    const hp_before_e = foe_hp.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.3);
    try c.std.testing.expect(foe_hp.hp < hp_before_e);
    try c.std.testing.expect(g.w.get(p, .buffs).?.has(.ms));

    // Test R Last Caress execute (<30% HP -> 2.4x damage) + backward 400 blink.
    foe_hp.hp = foe_hp.max * 0.25;
    const r_start = c.posOf(g, p);
    const foe_pos = r_start.add(.{ .x = 250, .y = 0 });
    g.teleport(foe, foe_pos);
    g.tick();
    g.command(p, .{ .cast = .{ .slot = 3, .at = foe_pos } });
    g.tick();
    try c.std.testing.expect(c.kits.untargetable(g, p));
    c.runSim(g, 0.5);
    try c.std.testing.expect(c.posOf(g, p).x < r_start.x - 300);
    try c.std.testing.expect(!g.w.get(foe, .unit).?.alive or foe_hp.hp < foe_hp.max * 0.15);
}
