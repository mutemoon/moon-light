//! Stats, attack orders, projectiles, buffs, and the damage pipeline.
const std = @import("std");
const math = @import("math");
const data = @import("data.zig");
const style = @import("../style.zig");
const comp = @import("components.zig");
const map = @import("map.zig");
const game = @import("game.zig");
const types = @import("types.zig");
const movement = @import("movement.zig");
const abilities = @import("abilities.zig");
const kits = @import("kits.zig");
const items = @import("items.zig");
const jungle = @import("jungle.zig");
const effect = @import("effect.zig");
const spellbook = @import("spellbook.zig");
const summon = @import("summon.zig");
const Vec2 = math.Vec2;
const Game = game.Game;
const Entity = types.Entity;
const dt = types.dt;

/// Final hero stats = base + level growth + items + buffs.
pub fn heroStats(h: *const comp.Hero, b: *const comp.Buffs) data.Stats {
    const d = data.hero(h.kind);
    var s = d.base;
    s.addScaled(d.per, @floatFromInt(h.level - 1));
    for (h.items) |it| s.addScaled(data.item(it).stats, 1);
    var ms: f32 = 0;
    var slow: f32 = 0;
    for (b.list) |x| switch (x.kind) {
        .stats, .lunar, .ember => s.addScaled(x.stats, 1),
        .ms => ms = @max(ms, if (x.dur > 0) x.value * (x.time / x.dur) else x.value),
        .slow => slow = @max(slow, x.value),
        else => {},
    };
    items.stats(h, &s);
    kits.stats(h, &s);
    s.addScaled(spellbook.activeFormStats(h), 1);
    s.range += spellbook.activeRangeDelta(h);
    s.ms *= (1 + ms) * (1 - slow);
    s.crit = @min(s.crit, 1);
    return s;
}

pub fn statsSystem(g: *Game) void {
    var q = g.w.query(&.{ .hero, .stats, .health, .buffs, .unit });
    while (q.next()) |r| {
        const h = r.get(.hero);
        const hp = r.get(.health);
        var s = heroStats(h, r.get(.buffs));
        g.objectives.heroBonus(r.get(.unit).team, &s);
        r.get(.stats).* = s;
        // Max-hp gains also grant current hp.
        if (s.hp > hp.max and r.get(.unit).alive) hp.hp += s.hp - hp.max;
        hp.max = s.hp;
        hp.hp = @min(hp.hp, s.hp);
        h.mp = @min(h.mp, s.mp);
        if (r.get(.unit).alive) {
            hp.hp = @min(hp.max, hp.hp + s.hp_regen * dt);
            h.mp = @min(s.mp, h.mp + s.mp_regen * dt);
        }
    }
    // Structures regenerate slowly out of combat (core only has regen).
    var q2 = g.w.query(&.{ .tower, .health, .stats, .unit });
    while (q2.next()) |r| {
        const hp = r.get(.health);
        if (r.get(.unit).alive and g.time - hp.last_hit > 8) hp.hp = @min(hp.max, hp.hp + r.get(.stats).hp_regen * dt);
    }
}

/// Per lane: outer -> inner -> high -> barracks. Guards open while any barracks is broken; core once both guards fell.
pub fn vulnerabilitySystem(g: *Game) void {
    var alive: [2][4][map.lane_count]bool = @splat(@splat(@splat(false)));
    var guards: [2]u8 = .{ 0, 0 };
    var q = g.w.query(&.{ .tower, .unit });
    while (q.next()) |r| {
        const t = r.get(.tower);
        const u = r.get(.unit);
        if (!u.alive or u.kind != .tower) continue;
        if (t.tier == map.tier_guard) guards[u.team] += 1 else alive[u.team][t.tier][t.lane] = true;
    }
    var q2 = g.w.query(&.{ .tower, .unit });
    while (q2.next()) |r| {
        const t = r.get(.tower);
        const u = r.get(.unit);
        t.vulnerable = if (u.kind == .core) guards[u.team] == 0 else if (u.kind == .barracks) !alive[u.team][map.tier_high][t.lane] else switch (t.tier) {
            map.tier_outer => true,
            map.tier_inner => !alive[u.team][map.tier_outer][t.lane],
            map.tier_high => !alive[u.team][map.tier_inner][t.lane],
            else => std.mem.indexOfScalar(bool, &g.lane_open[u.team], true) != null,
        };
    }
}

/// Broken barracks count down while no enemy hero stands on their high ground.
pub fn relightSystem(g: *Game) void {
    var held: [2]bool = @splat(false);
    for (g.heroes, 0..) |team, t| for (team) |h| {
        if (g.aliveUnit(h) == null) continue;
        if (map.terrain.plateau(g.w.get(h, .pos).?.p.mul(1 / map.unit_per_m)) == 2 - t) held[1 - t] = true;
    };
    var q = g.w.query(&.{ .tower, .unit, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        const t = r.get(.tower);
        if (u.kind != .barracks or u.alive or held[u.team]) continue;
        t.relight -= dt;
        if (t.relight > 0) continue;
        u.alive = true;
        const hp = r.get(.health);
        hp.hp = hp.max * data.relight_hp;
        g.lane_open[u.team][t.lane] = false;
    }
}

pub fn reach(g: *Game, e: Entity, t: Entity) f32 {
    return g.w.get(e, .stats).?.range + g.w.get(e, .unit).?.radius + g.w.get(t, .unit).?.radius + kits.extraRange(g.w.get(e, .hero));
}

/// Closest enemy within `range` (edge to edge); jungle monsters only when `wild`.
pub fn nearestEnemy(g: *Game, p: Vec2, team: u8, range: f32, wild: bool) Entity {
    return nearestEnemyTo(g, p, p, team, range, wild);
}

/// Enemy within `range` of `p` that is closest to `to` (edge to edge); jungle monsters only when `wild`.
fn nearestEnemyTo(g: *Game, p: Vec2, to: Vec2, team: u8, range: f32, wild: bool) Entity {
    var best: Entity = .none;
    var bd: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        if (!g.aimable(r.e, team) or (!wild and r.get(.unit).team == jungle.neutral)) continue;
        const ep = r.get(.pos).p;
        const rad = r.get(.unit).radius;
        if (ep.dist(p) - rad > range) continue;
        const d = ep.dist(to) - rad;
        if (d < bd) {
            bd = d;
            best = r.e;
        }
    }
    return best;
}

/// True while an empowered basic attack (开刃 / 魔力强化 / 技能强化普攻) is mid-swing and cannot be cancelled.
pub fn unstoppableWindup(g: *const Game, e: Entity) bool {
    const at = g.w.get(e, .attack) orelse return false;
    const b = g.w.get(e, .buffs) orelse return false;
    return at.windup > 0 and (b.has(.whet) or b.has(.empower) or kits.empoweredAttack(g, e));
}

/// Turn orders into movement and attacks.
pub fn controlSystem(g: *Game) void {
    var q = g.w.query(&.{ .order, .attack, .mover, .pos, .unit, .stats, .buffs });
    while (q.next()) |r| {
        const at = r.get(.attack);
        at.anim = @max(0, at.anim - dt * 4);
        const u = r.get(.unit);
        if (!u.alive) continue;
        const o = r.get(.order);
        const m = r.get(.mover);
        const pos = r.get(.pos);
        const st = r.get(.stats);
        const b = r.get(.buffs);
        at.cd -= dt;
        const hero = g.w.get(r.e, .hero);
        const move_cast = hero != null and kits.canMoveDuringCast(hero.?);
        const hard_cc = b.has(.stasis) or b.has(.stun) or b.has(.knockup) or b.has(.suppress) or b.has(.fear) or b.has(.charm);
        const unstoppable = at.windup > 0 and (b.has(.whet) or b.has(.empower) or kits.empoweredAttack(g, r.e)) and g.aimable(at.target, u.team) and !b.has(.stasis) and !b.has(.knockup) and !b.has(.suppress);
        const locked = b.has(.stasis) or (!unstoppable and (hard_cc or m.dash_t > 0 or (if (hero) |h| (h.cast_lock > 0 and !move_cast) or h.recall > 0 else false)));
        if (locked) {
            at.windup = 0;
            movement.stop(m);
            continue;
        }
        var target: Entity = .none;
        if (unstoppable) {
            target = at.target;
        } else if (b.has(.taunt)) {
            const taunter = findBuffSrc(b, .taunt);
            if (!taunter.isNone() and g.aimable(taunter, u.team)) {
                target = taunter;
            } else movement.stop(m);
        } else switch (o.kind) {
            .idle => movement.stop(m),
            .move => {
                movement.moveTo(g, m, pos.p, o.point);
                if (pos.p.dist(g.nav.snap(o.point)) < 15) {
                    o.* = .{};
                    movement.stop(m);
                }
            },
            .attack => {
                if (g.aimable(o.target, u.team)) {
                    target = o.target;
                } else {
                    o.* = .{};
                    movement.stop(m);
                }
            },
            .attack_move => {
                target = nearestEnemyTo(g, pos.p, o.point, u.team, @max(st.range + u.radius, 700), true);
                if (target.isNone()) {
                    movement.moveTo(g, m, pos.p, o.point);
                    if (pos.p.dist(g.nav.snap(o.point)) < 40) o.* = .{};
                }
            },
        }
        if (target.isNone()) {
            at.windup = 0;
            continue;
        }
        const tp = g.w.get(target, .pos).?.p;
        const inside = pos.p.dist(tp) <= reach(g, r.e, target);
        if (move_cast or (!unstoppable and effect.blocksAttack(b))) {
            at.windup = 0;
            if (!inside and (o.kind != .idle or b.has(.taunt))) movement.moveTo(g, m, pos.p, tp) else movement.stop(m);
            continue;
        }
        // Once a swing starts it completes unless cancelled or the target escapes far away.
        const wu_pct: f32 = if (hero) |h| data.hero(h.kind).attack_windup_pct else 0.22;
        if (at.windup > 0 and at.target.eql(target) and (unstoppable or pos.p.dist(tp) <= reach(g, r.e, target) + 150)) {
            movement.stop(m);
            pos.face = tp.sub(pos.p).angle();
            at.windup -= dt;
            if (at.windup <= 0) {
                at.windup = 0;
                at.anim = 1;
                at.cd = st.attackPeriod() * (1 - wu_pct);
                launch(g, r.e, target);
            }
        } else if (inside) {
            movement.stop(m);
            pos.face = tp.sub(pos.p).angle();
            if (at.cd <= 0) {
                if (wu_pct <= 0) {
                    const reloading = if (hero) |h| blk: {
                        const hd = data.hero(h.kind);
                        break :blk hd.resource == .ammo and hd.ammo_max > 0 and h.kit.dyn.f[11] > 0;
                    } else false;
                    if (!reloading) { at.target = target; at.windup = 0; at.anim = 1; at.cd = st.attackPeriod(); launch(g, r.e, target); }
                } else { at.target = target; at.windup = st.attackPeriod() * wu_pct; }
            }
        } else {
            at.windup = 0;
            if (o.kind != .idle) movement.moveTo(g, m, pos.p, tp) else movement.stop(m);
        }
    }
}

pub const Swing = struct { dmg: f32, flags: comp.DamageFlags };

/// One basic attack's damage; `bonus` (隙's 开刃) is added before the crit roll so a crit multiplies it too.
pub fn swing(g: *Game, e: Entity, bonus: f32) Swing {
    return swingMod(g, e, bonus, false, 0);
}

pub fn swingMod(g: *Game, e: Entity, bonus: f32, force_crit: bool, crit_mult: f32) Swing {
    const st = g.w.get(e, .stats).?;
    var s: Swing = .{ .dmg = st.ad + bonus, .flags = .{ .basic = true } };
    if (force_crit) {
        s.dmg *= if (crit_mult > 0) crit_mult else (1.75 + st.crit_dmg);
        s.flags.crit = true;
    } else if (st.crit > 0 and g.prng.random().float(f32) < st.crit) {
        s.dmg *= 1.75 + st.crit_dmg;
        s.flags.crit = true;
    }
    return s;
}

fn findBuffSrc(b: *const comp.Buffs, k: comp.BuffKind) Entity {
    for (b.list) |x| if (x.kind == k and !x.src.isNone()) return x.src;
    return .none;
}

/// Fire a basic attack (instant for melee, homing projectile otherwise).
pub fn launch(g: *Game, e: Entity, target: Entity) void {
    const u = g.w.get(e, .unit).?;
    const at = g.w.get(e, .attack).?;
    u.reveal = 1.2;
    u.stealth = .none;
    if (g.w.get(e, .buffs)) |b| if (b.has(.blind)) return;
    if (g.w.get(e, .hero)) |h| {
        const hd = data.hero(h.kind);
        if (hd.resource == .ammo and hd.ammo_max > 0) {
            if (h.kit.dyn.f[11] > 0) return;
            if (h.kit.dyn.u[7] > 0) h.kit.dyn.u[7] -= 1;
            if (h.kit.dyn.u[7] == 0) h.kit.dyn.f[11] = hd.reload_time;
        }
    }
    const mod = if (u.kind == .hero) kits.modifyBasicAttack(g, e, target) else kits.BasicAttackMod{};
    const sw = swingMod(g, e, mod.bonus, mod.force_crit, mod.crit_mult);
    var dmg = sw.dmg;
    const flags = sw.flags;
    const hit_style: ?data.Style = mod.hit_style;
    const tu = g.w.get(target, .unit).?;
    if (u.kind == .tower) {
        dmg = towerShot(g, e, target);
    } else if (u.kind == .siege and (tu.kind == .tower or tu.kind == .barracks)) {
        dmg *= 1.6;
    }
    if (at.proj_speed <= 0 or mod.instant) {
        if (mod.true_frac > 0 and !tu.kind.structure()) {
            g.hit(.{ .src = e, .dst = target, .amount = dmg * (1 - mod.true_frac), .dtype = .physical, .flags = flags, .style = hit_style, .variant = mod.vfx_variant });
            g.hit(.{ .src = e, .dst = target, .amount = dmg * mod.true_frac, .dtype = .true_damage, .flags = .{ .basic = true, .proc = true }, .style = hit_style, .variant = mod.vfx_variant });
        } else {
            g.hit(.{ .src = e, .dst = target, .amount = dmg, .dtype = .physical, .flags = flags, .style = hit_style, .variant = mod.vfx_variant });
        }
        if (mod.extra_phys > 0) g.hit(.{ .src = e, .dst = target, .amount = mod.extra_phys, .dtype = .physical, .flags = .{ .proc = true }, .style = hit_style, .variant = mod.vfx_variant });
        if (mod.magic_bonus > 0 and !tu.kind.structure()) g.hit(.{ .src = e, .dst = target, .amount = mod.magic_bonus, .dtype = .magic, .flags = .{ .proc = true }, .style = hit_style, .variant = mod.vfx_variant });
        if (mod.instant and mod.vfx_slot < 4) {
            const mp = g.w.get(e, .pos).?.p;
            const tp = g.w.get(target, .pos).?.p;
            g.emit(.{ .area = .{ .p = mp, .dir = tp.sub(mp).angle(), .radius = tp.dist(mp), .a = &data.hero(g.w.get(e, .hero).?.kind).abilities[mod.vfx_slot], .src = e, .variant = mod.vfx_variant } });
        }
        if (u.kind == .hero) kits.onBasicAttack(g, e, target);
        return;
    }
    const p = g.w.get(e, .pos).?.p;
    g.emit(.{ .shot = .{ .src = e, .p = p, .dir = g.w.get(target, .pos).?.p.sub(p).angle() } });
    const color = if (g.w.get(e, .hero)) |h| data.hero(h.kind).color else if (u.team == jungle.neutral) style.moon else style.team[u.team];
    const proj_dmg = if (mod.true_frac > 0 and !tu.kind.structure()) dmg * (1 - mod.true_frac) else dmg;
    if (u.kind == .summon) if (g.w.get(e, .summon)) |sm| if (sm.attack_vfx_slot < 4) { @import("projectile.zig").spawnSummonShot(g, e, u, sm, target, at.proj_speed, proj_dmg, flags); return; };
    _ = g.w.spawnWith(.{
        .pos = comp.Position{ .p = p, .prev = p },
        .proj = comp.Projectile{ .src = e, .team = u.team, .speed = at.proj_speed, .dmg = proj_dmg, .dtype = .physical, .flags = flags, .target = target, .color = color, .size = if (u.kind == .tower) 45 else 20, .vfx_slot = mod.vfx_slot, .vfx_variant = mod.vfx_variant, .start_p = p, .hit_style = hit_style },
    });
    if (mod.extra_visual_shots > 0) @import("projectile.zig").spawnBasicFlurry(g, e, u.team, p, target, at.proj_speed, color, mod.vfx_slot, mod.vfx_variant, mod.extra_visual_shots);
    if (mod.true_frac > 0 and !tu.kind.structure()) {
        g.hit(.{ .src = e, .dst = target, .amount = dmg * mod.true_frac, .dtype = .true_damage, .flags = .{ .basic = true, .proc = true }, .style = hit_style, .variant = mod.vfx_variant });
    }
    if (mod.extra_phys > 0) g.hit(.{ .src = e, .dst = target, .amount = mod.extra_phys, .dtype = .physical, .flags = .{ .proc = true }, .style = hit_style, .variant = mod.vfx_variant });
    if (mod.magic_bonus > 0 and !tu.kind.structure()) g.hit(.{ .src = e, .dst = target, .amount = mod.magic_bonus, .dtype = .magic, .flags = .{ .proc = true }, .style = hit_style, .variant = mod.vfx_variant });
    if (u.kind == .hero) kits.onBasicAttack(g, e, target);
}

/// Towers take fixed shares of minion health; consecutive hero hits ramp up.
fn towerShot(g: *Game, e: Entity, target: Entity) f32 {
    const t = g.w.get(e, .tower).?;
    const ad = g.w.get(e, .stats).?.ad + g.time / 60 * 5;
    const tu = g.w.get(target, .unit).?;
    const max = g.w.get(target, .health).?.max;
    switch (tu.kind) {
        .melee => return max * 0.45,
        .ranged => return max * 0.70,
        .siege => return max * 0.14,
        else => {
            const d = ad * (1 + t.ramp);
            t.ramp = @min(1.2, t.ramp + 0.4);
            return d;
        },
    }
}

pub fn buffSystem(g: *Game) void {
    var q = g.w.query(&.{ .buffs, .health, .unit });
    while (q.next()) |r| {
        const hp = r.get(.health);
        var shield: f32 = 0;
        const bs = r.get(.buffs);
        defer bs.settle(); // entries may have run out
        for (&bs.list) |*b| {
            if (b.kind == .none) continue;
            b.time -= dt;
            if (b.time <= 0 or (b.kind == .shield and b.value <= 0)) {
                b.* = .{};
                continue;
            }
            switch (b.kind) {
                .shield => shield += b.value,
                .regen => if (r.get(.unit).alive) {
                    const amp: f32 = if (g.w.get(r.e, .hero)) |h| items.healAmp(h, bs) else 1.0;
                    hp.hp = @min(hp.max, hp.hp + b.value * amp * dt);
                },
                .burn => g.hit(.{ .src = b.src, .dst = r.e, .amount = b.value * dt, .dtype = .magic, .flags = .{ .proc = true } }),
                else => {},
            }
        }
        hp.shield = shield;
    }
    // Slows on non-hero units are applied here; heroes fold them into statsSystem.
    var q2 = g.w.query(&.{ .lane, .buffs, .stats, .unit });
    while (q2.next()) |r| {
        var slow: f32 = 0;
        for (r.get(.buffs).list) |b| if (b.kind == .slow) {
            slow = @max(slow, b.value);
        };
        r.get(.stats).ms = data.minion(r.get(.unit).kind).stats.ms * (1 - slow);
    }
    var q3 = g.w.query(&.{ .wild, .buffs, .stats, .unit });
    while (q3.next()) |r| {
        var slow: f32 = 0;
        for (r.get(.buffs).list) |b| if (b.kind == .slow) {
            slow = @max(slow, b.value);
        };
        r.get(.stats).ms = data.wild(r.get(.unit).kind).stats.ms * (1 - slow);
    }
}

pub fn fountainSystem(g: *Game) void {
    var q = g.w.query(&.{ .unit, .pos, .health, .buffs });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team == jungle.neutral) continue;
        const hp = r.get(.health);
        const p = r.get(.pos).p;
        if (p.dist(map.forTeam(map.fountain, u.team)) < map.fountain_radius) {
            if (g.w.get(r.e, .hero)) |h| {
                hp.hp = @min(hp.max, hp.hp + hp.max * 0.12 * dt);
                h.mp = @min(g.w.get(r.e, .stats).?.mp, h.mp + g.w.get(r.e, .stats).?.mp * 0.12 * dt);
            }
        } else if (p.dist(map.forTeam(map.fountain, 1 - u.team)) < map.fountain_radius) {
            g.hit(.{ .src = .none, .dst = r.e, .amount = 600 * dt, .dtype = .true_damage, .flags = .{ .proc = true } });
        }
    }
}

// --------------------------------------------------------------- damage

/// Post-mitigation damage.
pub fn mitigate(amount: f32, dtype: data.DamageType, src: data.Stats, dst: data.Stats) f32 {
    const resist = switch (dtype) {
        .physical => @max(0, dst.armor * (1 - src.armor_pen) - src.lethality),
        .magic => @max(0, dst.mr * (1 - src.magic_pen)),
        .true_damage => return amount,
    };
    return amount * 100 / (100 + resist);
}

pub fn damageSystem(g: *Game) void {
    // Indexed: procs append while we iterate.
    var i: usize = 0;
    while (i < g.damage.items.len) : (i += 1) apply(g, g.damage.items[i]);
    g.damage.clearRetainingCapacity();
}

fn apply(g: *Game, d: types.DamageEvent) void {
    const u = g.aliveUnit(d.dst) orelse return;
    if (kits.untargetable(g, d.dst) or kits.blocksDamage(g, d.dst, d.src) or kits.realmIsolated(g, d.src, d.dst)) return;
    if (g.w.get(d.dst, .tower)) |t| if (!t.vulnerable) return;
    const wild = g.w.get(d.dst, .wild);
    if (wild) |w| if (w.back) return; // a monster walking home shrugs everything off
    const hp = g.w.get(d.dst, .health).?;
    const ss: data.Stats = if (g.w.get(d.src, .stats)) |s| s.* else .{};
    const su = g.w.get(d.src, .unit);
    const sh = g.w.get(d.src, .hero);
    var raw = d.amount;
    var flags = d.flags;
    const sb = g.w.get(d.src, .buffs);

    if (sh) |h| {
        if (flags.basic) {
            items.onBasicBeforeMitigate(g, d.src, d.dst, h, &raw, &flags);
            if (u.kind.structure()) raw = @max(raw, ss.ad * 0.6 + ss.ap * 0.5);
        }
        if (!flags.proc) raw *= items.damageAmp(h, flags.ability);
    }
    if (flags.basic and sh != null and sb != null and sb.?.has(.ember)) if (g.w.get(d.dst, .buffs)) |b| {
        b.add(.{ .kind = .burn, .value = data.emberBurn(sh.?.level), .time = 3, .src = d.src });
        if (!u.kind.structure()) b.add(.{ .kind = .slow, .value = data.ember_slow, .time = 1.5 });
    };
    if (su) |s| {
        if (u.kind == .hero and (s.kind == .melee or s.kind == .ranged)) raw *= 0.8;
        if ((s.kind == .melee or s.kind == .ranged or s.kind == .siege) and g.objectives.baronMinionBoost(g, s.team, g.w.get(d.src, .pos).?.p)) raw *= 1.35;
    }
    if ((u.kind == .melee or u.kind == .ranged or u.kind == .siege) and g.objectives.baronMinionBoost(g, u.team, g.w.get(d.dst, .pos).?.p)) raw *= 0.75;

    var dst_st = g.w.get(d.dst, .stats).?.*;
    if (d.dtype == .magic) dst_st.mr = @max(0, dst_st.mr - items.flatMagicPen(sh));
    var amt = mitigate(raw, d.dtype, ss, dst_st) * kits.damageMult(g, d.dst, d.dtype);
    const shown = amt;

    if (g.w.get(d.dst, .buffs)) |b| {
        for (&b.list) |*x| {
            if (x.kind != .shield or amt <= 0) continue;
            const a = @min(x.value, amt);
            x.value -= a;
            amt -= a;
            hp.shield = @max(0, hp.shield - a);
        }
    }

    if (g.w.get(d.dst, .hero)) |h| {
        items.onIncomingDamage(g, d.dst, d.src, h, hp, &amt, d.dtype, flags);
        h.recall = 0;
    }

    const dealt = @min(amt, hp.hp);
    hp.hp -= amt;
    hp.last_hit = g.time;
    hp.last_src = d.src;
    if (g.w.get(d.dst, .hero)) |h| {
        h.damage_taken += dealt;
        kits.onHurt(g, d.dst, h, hp.max, dealt, d.dtype);
    }
    if (wild) |w| jungle.provoke(g, w, d.src);

    if (sh) |h| {
        if (u.kind == .hero) {
            h.damage_done += dealt;
            h.aggro_until = g.time + 2.5;
            credit(hp, d.src, g.time);
        }
        items.onHit(g, d.src, d.dst, h, u, ss, d.dtype, flags);
        kits.onDamageDealt(g, d.src, d.dst, h, u, dealt, flags);
        const vamp = if (flags.basic) ss.lifesteal else if (flags.ability) ss.omnivamp else 0;
        if (vamp > 0 and su.?.alive) {
            const shp = g.w.get(d.src, .health).?;
            const heal = dealt * vamp * kits.healAmp(h) * items.healAmp(h, sb);
            const overflow = shp.hp + heal - shp.max;
            shp.hp = @min(shp.max, shp.hp + heal);
            h.healing_done += heal;
            if (flags.basic and overflow > 0) items.onLifestealOverflow(g, d.src, h, overflow);
        }
    }
    if (shown >= 1) g.emit(.{ .damage = .{ .p = g.w.get(d.dst, .pos).?.p, .amount = shown, .dtype = d.dtype, .crit = flags.crit, .basic = flags.basic, .style = d.style, .variant = d.variant, .src = d.src, .dst = d.dst } });
    if (hp.hp <= 0) die(g, d.dst, d.src);
}

fn credit(hp: *comp.Health, src: Entity, time: f32) void {
    var oldest = &hp.credits[0];
    for (&hp.credits) |*c| {
        if (c.hero.eql(src)) {
            c.time = time;
            return;
        }
        if (c.time < oldest.time) oldest = c;
    }
    oldest.* = .{ .hero = src, .time = time };
}

fn die(g: *Game, e: Entity, killer_in: Entity) void {
    const u = g.w.get(e, .unit).?;
    const pos = g.w.get(e, .pos).?.p;
    const hp = g.w.get(e, .health).?;
    hp.hp = 0;
    u.alive = false;
    var killer = killer_in;
    // A hero executed by minions/towers still credits the last enemy hero involved.
    if (u.kind == .hero and !g.w.has(killer, .hero)) {
        var t: f32 = g.time - 10;
        for (hp.credits) |c| if (c.time > t) {
            t = c.time;
            killer = c.hero;
        };
    }
    g.emit(.{ .kill = .{ .killer = killer, .victim = e, .victim_kind = u.kind, .team = u.team, .p = pos, .face = g.w.get(e, .pos).?.face, .hero = if (g.w.get(e, .hero)) |h| h.kind else .warden, .tier = if (g.w.get(e, .tower)) |t| t.tier else 0 } });
    if (g.w.get(killer, .hero)) |kh| kits.onKill(g, killer, kh, e, u.kind);
    if (u.kind.wild()) return jungle.slain(g, e, killer, pos);
    const enemy = 1 - u.team;
    switch (u.kind) {
        .melee, .ranged, .siege => {
            if (g.w.get(killer, .hero)) |h| {
                h.cs += 1;
                g.giveGold(killer, u.gold, pos);
            }
            shareXp(g, pos, enemy, u.xp);
            g.w.kill(e);
        },
        .summon => {
            summon.explode(g, e);
            g.w.kill(e);
        },
        .tower => {
            g.towers_lost[u.team] += 1;
            g.nav.circle(pos, map.tower_radius, false);
            for (g.heroes[enemy]) |h| g.giveGold(h, 130, null);
            g.giveGold(killer, u.gold, pos);
            shareXp(g, pos, enemy, u.xp);
            g.w.kill(e);
        },
        .barracks => {
            const t = g.w.get(e, .tower).?;
            t.relight = data.relight_time;
            g.lane_open[u.team][t.lane] = true;
            for (g.heroes[enemy]) |h| g.giveGold(h, 60, null);
            g.giveGold(killer, u.gold, pos);
            shareXp(g, pos, enemy, u.xp);
        },
        .core => {
            g.winner = enemy;
        },
        .hero => heroDeath(g, e, killer),
        .blue_buff, .wolf_big, .wolf, .turtle, .red_buff, .hen_big, .hen, .bug_big, .bug, .dragon, .baron => unreachable,
    }
}

pub fn shareXp(g: *Game, p: Vec2, team: u8, xp: f32) void {
    var near: [types.team_size]Entity = undefined;
    var n: usize = 0;
    for (g.heroes[team]) |h| {
        if (g.aliveUnit(h) == null or g.w.get(h, .pos).?.p.dist(p) > 1400) continue;
        near[n] = h;
        n += 1;
    }
    if (n == 0) return;
    const each = xp * (1 + 0.25 * @as(f32, @floatFromInt(n - 1))) / @as(f32, @floatFromInt(n));
    for (near[0..n]) |h| g.giveXp(h, each);
}

fn heroDeath(g: *Game, e: Entity, killer: Entity) void {
    const u = g.w.get(e, .unit).?;
    const h = g.w.get(e, .hero).?;
    const hp = g.w.get(e, .health).?;
    const pos = g.w.get(e, .pos).?.p;
    const enemy = 1 - u.team;
    h.deaths += 1;
    h.recall = 0;
    kits.onDeath(g, e, h);
    if (h.spell.morph.active) spellbook.endMorph(g, e);
    items.onDeath(h);
    h.respawn = 5 + 2 * @as(f32, @floatFromInt(h.level)) + @min(15, g.time / 120);
    g.team_kills[enemy] += 1;
    const bounty = 260 + 60 * @as(f32, @floatFromInt(@min(h.streak, 6)));
    h.streak = 0;
    if (g.w.get(killer, .hero)) |kh| {
        kh.kills += 1;
        kh.streak +|= 1;
        g.giveGold(killer, bounty, pos);
        kits.onHeroTakedown(g, killer, e);
        items.onHeroTakedown(g, killer, kh);
    }
    for (hp.credits) |c| {
        if (c.hero.eql(killer) or g.time - c.time > 10) continue;
        if (g.w.get(c.hero, .hero)) |ah| {
            ah.assists += 1;
            g.giveGold(c.hero, 110, pos);
            kits.onHeroTakedown(g, c.hero, e);
            items.onHeroTakedown(g, c.hero, ah);
        }
    }
    hp.credits = @splat(.{});
    shareXp(g, pos, enemy, 110 + 45 * @as(f32, @floatFromInt(h.level)));
    // Boons pass to the hero who took them off you.
    if (g.w.get(killer, .buffs)) |kb| if (g.w.has(killer, .hero)) for (g.w.get(e, .buffs).?.list) |x| if (x.kind == .lunar or x.kind == .ember) kb.add(x);
    if (!u.alive) g.w.get(e, .buffs).?.* = .{};
    g.w.get(e, .order).?.* = .{};
    g.w.get(e, .attack).?.windup = 0;
    const m = g.w.get(e, .mover).?;
    m.dash_t = 0;
    m.dash_slot = 255;
    movement.stop(m);
}

test "attack_move targets enemy closest to cursor within acquisition range" {
    const g = try Game.create(std.testing.allocator, .{ .sandbox = true });
    defer g.destroy();

    const p = g.player;
    const hpos = g.w.get(p, .pos).?;
    hpos.p = .{ .x = 5000, .y = 5000 };
    hpos.prev = hpos.p;

    const near_hero = g.w.spawnWith(.{
        .pos = comp.Position{ .p = .{ .x = 5120, .y = 5000 }, .prev = .{ .x = 5120, .y = 5000 } },
        .unit = comp.Unit{ .kind = .melee, .team = 1, .radius = 24 },
        .health = comp.Health{ .hp = 500, .max = 500 },
        .stats = data.Stats{ .hp = 500 },
    });
    const near_cursor = g.w.spawnWith(.{
        .pos = comp.Position{ .p = .{ .x = 5480, .y = 5000 }, .prev = .{ .x = 5480, .y = 5000 } },
        .unit = comp.Unit{ .kind = .melee, .team = 1, .radius = 24 },
        .health = comp.Health{ .hp = 500, .max = 500 },
        .stats = data.Stats{ .hp = 500 },
    });
    const far_cursor = g.w.spawnWith(.{
        .pos = comp.Position{ .p = .{ .x = 6500, .y = 5000 }, .prev = .{ .x = 6500, .y = 5000 } },
        .unit = comp.Unit{ .kind = .melee, .team = 1, .radius = 24 },
        .health = comp.Health{ .hp = 500, .max = 500 },
        .stats = data.Stats{ .hp = 500 },
    });

    // Idle picks the enemy closest to the hero.
    try std.testing.expect(nearestEnemy(g, hpos.p, 0, 700, true).eql(near_hero));
    // Attack-move to (5500, 5000) picks near_cursor (within 700 of hero, closest to cursor).
    try std.testing.expect(nearestEnemyTo(g, hpos.p, .{ .x = 5500, .y = 5000 }, 0, 700, true).eql(near_cursor));
    // Attack-move far away at (6500, 5000) still ignores far_cursor (out of hero's 700 range) and engages near_cursor on the way.
    try std.testing.expect(!nearestEnemyTo(g, hpos.p, .{ .x = 6500, .y = 5000 }, 0, 700, true).eql(far_cursor));
    try std.testing.expect(nearestEnemyTo(g, hpos.p, .{ .x = 6500, .y = 5000 }, 0, 700, true).eql(near_cursor));
}

test "idle hero does not auto-attack enemies in range" {
    const g = try Game.create(std.testing.allocator, .{ .sandbox = true });
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    const spot: Vec2 = .{ .x = 7000, .y = 7000 };
    g.teleport(p, spot);
    g.teleport(foe, spot.add(.{ .x = 120, .y = 0 }));
    const hp0 = g.w.get(foe, .health).?.hp;
    for (0..60) |_| g.tick();
    try std.testing.expectEqual(hp0, g.w.get(foe, .health).?.hp);
    try std.testing.expectEqual(@as(f32, 0), g.w.get(p, .attack).?.windup);
    try std.testing.expect(g.w.get(p, .attack).?.cd <= 0);
}
