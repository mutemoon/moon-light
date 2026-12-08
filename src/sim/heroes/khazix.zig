//! Clean-room implementation of Kha'Zix (the Voidreaver) for moon-moba-zig.
const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const isolation_radius: f32 = 425;
const q_base_range: f32 = 325;
const q_evolve_range: f32 = 50;
const w_range: f32 = 1000;
const w_speed: f32 = 1700;
const w_width: f32 = 70;
const w_explode: f32 = 275;
const w_cone_angle: f32 = 0.26;
const e_base_range: f32 = 700;
const e_evolve_range: f32 = 200;
const e_speed: f32 = 1200;
const e_radius: f32 = 225;
const e_leap_arc_h: f32 = 2.4;
const r_stealth_dur: f32 = 1.25;
const r_ms_pct: f32 = 0.40;
const r_recast_window: f32 = 10.0;
const iso_mark_val: f32 = 3.0;
const iso_mark_range: f32 = 1200;

pub const def: data.HeroDef = .{
    .name = "Kha'Zix",
    .title = "the Voidreaver",
    .role = "Assassin",
    .lore = "An evolving void predator who hunts isolated prey from the shadows.",
    .passive = .{
        "Unseen Threat",
        "When unseen by enemy heroes or entering Void Assault stealth, Kha'Zix's next basic attack against an enemy hero deals bonus magic damage and slows by 25% for 2s.",
    },
    .base = .{
        .hp = 643,
        .mp = 330,
        .hp_regen = 7.5,
        .mp_regen = 7.5,
        .ad = 63,
        .armor = 36,
        .mr = 32,
        .attack_speed = 0.668,
        .ms = 350,
        .range = 125,
    },
    .per = .{
        .hp = 99,
        .mp = 40,
        .hp_regen = 0.75,
        .mp_regen = 0.5,
        .ad = 3.1,
        .armor = 4.2,
        .mr = 2.05,
        .as_pct = 0.027,
    },
    .projectile_speed = 0,
    .visual_base = .shard,
    .resource = .mana,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .ionian_boots, .eclipse, .bastionbreaker, .deaths_dance },
    .abilities = .{
        .{
            .name = "Taste Their Fear",
            .desc = "Slashes target enemy for physical damage, dealing +110% bonus damage to Isolated targets. Evolved: +50 attack and Q range, 45% CD refund vs Isolated.",
            .kind = .special,
            .style = .arc_slash,
            .cd = 4.0,
            .mana = 20,
            .dmg = 70,
            .dmg_per = 20,
            .ad = 1.0,
            .dtype = .physical,
            .range = q_base_range,
            .radius = 120,
            .windup = 0.25,
            .recover = 0.05,
        },
        .{
            .name = "Void Spike",
            .desc = "Fires an exploding spike that damages and slows enemies, healing Kha'Zix if within the blast. Evolved: fires 3 spikes in a cone with a heavy slow.",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 8.0,
            .cd_per = 1.0,
            .mana = 55,
            .dmg = 80,
            .dmg_per = 30,
            .ad = 0.75,
            .dtype = .physical,
            .range = w_range,
            .radius = w_width,
            .speed = w_speed,
            .explode = w_explode,
            .cc = .slow,
            .cc_amt = 0.25,
            .cc_dur = 2.0,
            .windup = 0.25,
            .recover = 0.10,
        },
        .{
            .name = "Leap",
            .desc = "Leaps to a target location, dealing physical damage on impact. Evolved: +200 range and resets cooldown on champion takedown.",
            .kind = .special,
            .style = .dash_strike,
            .cd = 12.0,
            .cd_per = 2.0,
            .mana = 50,
            .dmg = 65,
            .dmg_per = 25,
            .ad = 0.4,
            .dtype = .physical,
            .range = e_base_range,
            .radius = e_radius,
            .speed = e_speed,
            .windup = 0.05,
            .recover = 0.05,
        },
        .{
            .name = "Void Assault",
            .desc = "Becomes invisible and gains 40% movement speed for 1.25s with 1 recast within 10s, priming Unseen Threat. Automatically evolves Q, W, E, R with rank.",
            .kind = .special,
            .style = .buff_haste,
            .cd = 80.0,
            .cd_per = 10.0,
            .mana = 80,
            .range = 400,
            .ms_pct = r_ms_pct,
            .buff_dur = r_stealth_dur,
            .windup = 0,
            .recover = 0,
        },
    },
};

// DynState mapping:
// dyn.u[0]: Unseen Threat ready (1 = armed, 0 = consumed)
// dyn.u[1]: W self-heal armed for current cast (1 = armed, 0 = consumed)
// dyn.u[2]: E leap active (1 while airborne, cleared in tick after landing)
// dyn.u[3]: R evolved state (1 when rank[3] >= 3)
// dyn.f[0]: R invisibility remaining time
// dyn.f[1]: W self-heal amount for current cast
// dyn.f[2]: W projectile active tracking window
// dyn.f[3]: g.time of last Q hit
// dyn.ent[3]: target of last Q hit

fn qEvolved(h: *const comp.Hero) bool {
    return h.rank[3] >= 1;
}

fn wEvolved(h: *const comp.Hero) bool {
    return h.rank[3] >= 2;
}

fn eEvolved(h: *const comp.Hero) bool {
    return h.rank[3] >= 2;
}

fn rEvolved(h: *const comp.Hero) bool {
    return h.rank[3] >= 3;
}

fn qRange(h: *const comp.Hero) f32 {
    return q_base_range + (if (qEvolved(h)) q_evolve_range else @as(f32, 0));
}

fn eRange(h: *const comp.Hero) f32 {
    return e_base_range + (if (eEvolved(h)) e_evolve_range else @as(f32, 0));
}

/// Returns true when `target` has no living non-structure allied unit within `isolation_radius`.
pub fn isIsolated(g: *Game, target: Entity) bool {
    const tu = g.w.get(target, .unit) orelse return false;
    if (!tu.alive) return false;
    const tp = c.posOf(g, target);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        if (r.e.eql(target)) continue;
        const u = r.get(.unit);
        if (!u.alive or u.team != tu.team or u.kind.structure()) continue;
        if (r.get(.pos).p.dist(tp) <= isolation_radius) return false;
    }
    return true;
}

fn findQTarget(g: *Game, e: Entity, h: *const comp.Hero, cursor: ?Vec2) Entity {
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const max_r = qRange(h);
    var best: Entity = .none;
    var best_score: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.aimable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        const d_self = tp.dist(pos) - u.radius;
        if (d_self > max_r) continue;
        const score = if (cursor) |cur| tp.dist(cur) else d_self;
        if (score < best_score) {
            best_score = score;
            best = r.e;
        }
    }
    return best;
}

fn emitStealthVfx(g: *Game, e: Entity, variant: u8) void {
    const pos = c.posOf(g, e);
    const face = if (g.w.get(e, .pos)) |ps| ps.face else 0;
    g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = 110, .a = &def.abilities[3], .src = e, .variant = variant } });
}

fn activateVoidAssault(g: *Game, e: Entity, h: *comp.Hero) void {
    const u = g.w.get(e, .unit) orelse return;
    u.reveal = 0;
    u.stealth = .invisible;
    h.kit.dyn.f[0] = r_stealth_dur;
    h.kit.dyn.u[0] = 1;
    h.kit.dyn.u[3] = if (rEvolved(h)) 1 else 0;
    if (g.w.get(e, .buffs)) |b| {
        b.add(.{ .kind = .ms, .value = r_ms_pct, .time = r_stealth_dur });
    }
    emitStealthVfx(g, e, if (rEvolved(h)) 1 else 0);
}

pub fn extraRange(h: *const comp.Hero) f32 {
    return if (qEvolved(h)) q_evolve_range else 0;
}

pub fn empoweredAttack(h: *const comp.Hero) bool {
    return h.kit.dyn.u[0] != 0;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    if (h.kit.dyn.u[0] == 0) return .{};
    const tu = g.w.get(target, .unit) orelse return .{};
    if (tu.kind != .hero) return .{};
    const st = g.w.get(e, .stats).?.*;
    const lv_f: f32 = @floatFromInt(h.level -| 1);
    const base_ad = def.base.ad + def.per.ad * lv_f;
    const bonus_ad = @max(0.0, st.ad - base_ad);
    const evolve_mult: f32 = if (rEvolved(h)) 1.25 else 1.0;
    const magic_dmg = (c.effect.levelLerp(h.level, 14.0, 150.0) + bonus_ad * 0.40) * evolve_mult;
    return .{ .magic_bonus = magic_dmg, .hit_style = .arc_slash };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (h.kit.dyn.u[0] == 0) return;
    const tu = g.w.get(target, .unit) orelse return;
    if (tu.kind != .hero) return;
    h.kit.dyn.u[0] = 0;
    _ = c.effect.applyCc(g, e, target, .slow, 2.0, 0.25);
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    if (slot != 3 and h.kit.dyn.f[0] > 0) {
        h.kit.dyn.f[0] = 0;
        if (g.w.get(e, .unit)) |u| u.stealth = .none;
        emitStealthVfx(g, e, 2);
    }
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    if (slot == 0) return !findQTarget(g, e, h, cursor).isNone();
    return true;
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    _ = cursor;
    if (slot != 3 or !h.kit.dyn.recast.active()) return false;
    const b = g.w.get(e, .buffs) orelse return false;
    if (c.effect.blocksCast(b)) return false;
    const full_cd = h.kit.dyn.recast.full_cd;
    h.kit.dyn.recast.reset();
    h.cd[3] = full_cd;
    h.cd_max[3] = full_cd;
    const a = &data.hero(h.kind).abilities[3];
    const p = c.posOf(g, e);
    const face = g.w.get(e, .pos).?.face;
    g.emit(.{ .cast = .{ .src = e, .slot = 3, .p = p, .dir = face, .a = a } });
    activateVoidAssault(g, e, h);
    return true;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const a = ctx.spell.def;
    const pos = c.posOf(g, e);

    switch (ctx.slot) {
        0 => {
            const target = findQTarget(g, e, h, ctx.cursor);
            if (target.isNone()) return;
            const isolated = isIsolated(g, target);
            const mult: f32 = if (isolated) 2.10 else 1.0;
            const final_dmg = ctx.dmg * mult;
            h.kit.dyn.ent[3] = target;
            h.kit.dyn.f[3] = g.time;
            const tp = c.posOf(g, target);
            g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(pos, tp).angle(), .radius = a.radius, .a = a, .src = e, .variant = if (isolated) 1 else 0 } });
            g.hit(.{ .src = e, .dst = target, .amount = final_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = a.style });
            if (isolated and qEvolved(h)) {
                h.cd[0] *= 0.55;
            }
            if (g.w.get(e, .attack)) |at| at.cd = @min(at.cd, 0.1);
        },
        1 => {
            const rank_idx = c.rankIdx(ctx.spell.rank, 5);
            const heal_base: f32 = ([5]f32{ 40, 50, 60, 70, 80 })[rank_idx];
            h.kit.dyn.f[1] = heal_base + 0.35 * ctx.stats.ad;
            h.kit.dyn.u[1] = 1;
            h.kit.dyn.f[2] = 0.85;

            const base_dir = c.dirTo(pos, ctx.cursor);
            const base_ang = base_dir.angle();
            _ = c.fireBolt(g, e, pos.add(base_dir.mul(w_range)), a, ctx.dmg, w_speed, w_range, w_width, false);
            if (wEvolved(h)) {
                const offsets = [_]f32{ -w_cone_angle, w_cone_angle };
                for (offsets) |off| {
                    const dir = Vec2.fromAngle(base_ang + off);
                    _ = c.fireBolt(g, e, pos.add(dir.mul(w_range)), a, ctx.dmg, w_speed, w_range, w_width, false);
                }
            }
        },
        2 => {
            const rng = eRange(h);
            if (c.effect.dashUnit(g, e, .{
                .cursor = ctx.cursor,
                .range = rng,
                .speed = e_speed,
                .slot = 2,
                .wall_mode = .cross_if_landable,
                .arc_h = e_leap_arc_h,
            })) {
                h.kit.dyn.u[2] = 1;
            }
        },
        3 => {
            const full_cd = h.cd[3];
            h.kit.dyn.recast.arm(full_cd, r_recast_window, 2);
            h.cd[3] = 0;
            activateVoidAssault(g, e, h);
        },
        else => {},
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (!flags.ability or flags.proc) return;
    if (h.kit.dyn.f[2] <= 0) return;
    if (g.time == h.kit.dyn.f[3] and dst.eql(h.kit.dyn.ent[3])) return;
    if (h.kit.dyn.u[2] != 0) {
        if (g.w.get(src, .mover)) |m| if (m.dash_t <= 0) return;
    }

    if (wEvolved(h)) {
        _ = c.effect.applyCc(g, src, dst, .slow, 2.0, 0.60);
    }
    if (h.kit.dyn.u[1] != 0 and c.posOf(g, src).dist(c.posOf(g, dst)) <= w_explode + tu.radius + 40.0) {
        h.kit.dyn.u[1] = 0;
        _ = c.effect.healUnit(g, src, src, h.kit.dyn.f[1]);
    }
}

pub fn onHeroTakedown(g: *Game, killer: Entity, victim: Entity) void {
    _ = victim;
    const h = g.w.get(killer, .hero) orelse return;
    if (eEvolved(h)) h.cd[2] = 0;
}

fn updateIsolationMarks(g: *Game, e: Entity, team: u8, pos: Vec2) void {
    var q = g.w.query(&.{ .unit, .pos, .buffs });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind != .hero or tu.team == team) continue;
        const bf = r.get(.buffs);
        const want = tu.alive and r.get(.pos).p.dist(pos) <= iso_mark_range and (!g.fog or g.seen(r.e, team)) and isIsolated(g, r.e);
        var slot_ptr: ?*comp.Buff = null;
        for (&bf.list) |*bx| {
            if (bx.kind == .stats and bx.src.eql(e) and @abs(bx.value - iso_mark_val) < 0.02) {
                slot_ptr = bx;
                break;
            }
        }
        if (want) {
            if (slot_ptr) |sp| {
                sp.time = 0.12;
            } else {
                bf.add(.{ .kind = .stats, .value = iso_mark_val, .time = 0.12, .src = e });
            }
        } else if (slot_ptr) |sp| {
            sp.* = .{};
            bf.settle();
        }
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const u = g.w.get(e, .unit) orelse return;
    if (!u.alive) return;

    h.kit.dyn.u[3] = if (rEvolved(h)) 1 else 0;
    if (h.kit.dyn.u[2] != 0) {
        if (g.w.get(e, .mover)) |m| if (m.dash_t <= 0) {
            h.kit.dyn.u[2] = 0;
        };
    }

    if (h.kit.dyn.f[0] > 0) {
        if (u.stealth != .invisible) {
            h.kit.dyn.f[0] = 0;
            emitStealthVfx(g, e, 2);
        } else {
            u.reveal = 0;
            h.kit.dyn.f[0] -= c.dt;
            if (h.kit.dyn.f[0] <= 0) {
                h.kit.dyn.f[0] = 0;
                u.stealth = .none;
                emitStealthVfx(g, e, 2);
            }
        }
    }

    if (!g.seen(e, 1 - u.team)) {
        h.kit.dyn.u[0] = 1;
    }

    if (h.kit.dyn.f[2] > 0) {
        h.kit.dyn.f[2] -= c.dt;
        if (h.kit.dyn.f[2] <= 0) {
            h.kit.dyn.f[2] = 0;
            h.kit.dyn.u[1] = 0;
        }
    }

    if (h.kit.dyn.recast.tick(c.dt)) |expired_cd| {
        h.cd[3] = expired_cd;
        h.cd_max[3] = expired_cd;
    }

    updateIsolationMarks(g, e, u.team, c.posOf(g, e));
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    _ = a;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        0 => if (dist <= qRange(h) + 20) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
            return true;
        },
        1 => if (dist <= w_range * 0.9) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp.add(vel.mul(0.2)) } });
            return true;
        },
        2 => if (dist > st.range + 60 and dist <= eRange(h)) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            return true;
        },
        3 => if (dist <= 450 and (ehp.hp < ehp.max * 0.8 or my_hp.hp < my_hp.max * 0.7)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
            return true;
        },
        else => {},
    }
    return false;
}

test "khazix isolated Q deals +110% bonus and refunds 45% CD when evolved" {
    const g = try c.testDuel(.khazix);
    defer g.destroy();
    const p = g.player;
    const enemy = g.heroes[1][0];
    while (g.w.get(enemy, .hero).?.level < 18) g.giveXp(enemy, 1000);
    g.tick();

    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(enemy, .{ .x = 6650, .y = 7000 });
    g.tick();

    // Verify Q range is evolved (+50 => 375) and attack range is +50.
    try c.std.testing.expectEqual(@as(f32, 50), c.kits.extraRange(g.w.get(p, .hero)));
    try c.std.testing.expect(isIsolated(g, enemy));

    const hp_before_iso = g.w.get(enemy, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, enemy) } });
    c.runSim(g, 0.5);
    const dmg_iso = hp_before_iso - g.w.get(enemy, .health).?.hp;
    const cd_iso = g.w.get(p, .hero).?.cd[0];
    try c.std.testing.expect(dmg_iso > 0);
    // 45% refund on 4.0s CD after 0.5s elapsed -> should be well under 2.2s.
    try c.std.testing.expect(cd_iso < 2.2);

    // Wait for Q CD, spawn an allied minion next to enemy to break isolation.
    c.runSim(g, 3.0);
    _ = g.spawnMinion(.melee, 1, 1, .{ .x = 6800, .y = 7000 }, false);
    g.tick();
    try c.std.testing.expect(!isIsolated(g, enemy));

    const hp_before_non = g.w.get(enemy, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, enemy) } });
    c.runSim(g, 0.5);
    const dmg_non = hp_before_non - g.w.get(enemy, .health).?.hp;
    try c.std.testing.expect(dmg_iso > dmg_non * 1.9);
}

test "khazix R grants stealth, unseen threat empowered attack, and 1 recast" {
    const g = try c.testDuel(.khazix);
    defer g.destroy();
    const p = g.player;
    const enemy = g.heroes[1][0];
    while (g.w.get(enemy, .hero).?.level < 18) g.giveXp(enemy, 1000);
    g.tick();

    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(enemy, .{ .x = 6520, .y = 7000 });
    g.tick();

    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, p) } });
    g.tick();
    try c.std.testing.expectEqual(comp.Stealth.invisible, g.w.get(p, .unit).?.stealth);
    try c.std.testing.expect(c.kits.empoweredAttack(g, p));
    try c.std.testing.expect(g.w.get(p, .hero).?.kit.dyn.recast.active());

    // Basic attack consumes Unseen Threat and slows enemy.
    g.command(p, .{ .attack = enemy });
    c.runSim(g, 0.6);
    try c.std.testing.expect(!c.kits.empoweredAttack(g, p));
    try c.std.testing.expect(g.w.get(enemy, .buffs).?.has(.slow));

    // Recast R puts R on full CD and re-stealths.
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, p) } });
    g.tick();
    try c.std.testing.expectEqual(comp.Stealth.invisible, g.w.get(p, .unit).?.stealth);
    try c.std.testing.expect(!g.w.get(p, .hero).?.kit.dyn.recast.active());
    try c.std.testing.expect(g.w.get(p, .hero).?.cd[3] > 20.0);
}

test "khazix W heals when close and evolved E resets on takedown" {
    const g = try c.testDuel(.khazix);
    defer g.destroy();
    const p = g.player;
    const enemy = g.heroes[1][0];
    while (g.w.get(enemy, .hero).?.level < 18) g.giveXp(enemy, 1000);
    g.tick();

    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(enemy, .{ .x = 6550, .y = 7000 });
    g.tick();

    const php = g.w.get(p, .health).?;
    php.hp = php.max * 0.5;
    const hp_before = php.hp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, enemy) } });
    c.runSim(g, 0.5);
    try c.std.testing.expect(php.hp > hp_before);
    try c.std.testing.expect(g.w.get(enemy, .buffs).?.has(.slow));

    // Evolved E resets on champion takedown.
    g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, enemy) } });
    c.runSim(g, 0.3);
    try c.std.testing.expect(g.w.get(p, .hero).?.cd[2] > 0);
    onHeroTakedown(g, p, enemy);
    try c.std.testing.expectEqual(@as(f32, 0), g.w.get(p, .hero).?.cd[2]);
}

test "khazix E leaps in arc and deals damage on landing" {
    const g = try c.testDuel(.khazix);
    defer g.destroy();
    const p = g.player;
    const enemy = g.heroes[1][0];
    while (g.w.get(enemy, .hero).?.level < 18) g.giveXp(enemy, 1000);
    g.tick();

    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(enemy, .{ .x = 6850, .y = 7000 });
    g.tick();

    const hp0 = g.w.get(enemy, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, enemy) } });
    c.runSim(g, 0.15);
    const m = g.w.get(p, .mover).?;
    try c.std.testing.expect(m.dash_t > 0);
    try c.std.testing.expect(m.dash_arc_h > 0);
    try c.std.testing.expectEqual(hp0, g.w.get(enemy, .health).?.hp);

    c.runSim(g, 0.45);
    try c.std.testing.expect(g.w.get(p, .mover).?.dash_t <= 0);
    try c.std.testing.expect(g.w.get(enemy, .health).?.hp < hp0);
}
