//! Clean-room implementation of LeBlanc (the Deceiver) for moon-moba-zig.
const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const q_range: f32 = 700;
const q_speed: f32 = 1400;
const q_mark_dur: f32 = 3.5;
const w_range: f32 = 600;
const w_speed: f32 = 1450;
const w_radius: f32 = 240;
const w_pad_dur: f32 = 4.0;
const e_range: f32 = 950;
const e_speed: f32 = 1750;
const e_width: f32 = 55;
const tether_max_dist: f32 = 885;
const tether_dur: f32 = 1.5;
const tether_root_dur: f32 = 1.5;
const passive_cd: f32 = 60.0;
const passive_stealth_dur: f32 = 1.0;
const passive_clone_dur: f32 = 8.0;

pub const def: data.HeroDef = .{
    .name = "LeBlanc",
    .title = "the Deceiver",
    .role = "Assassin",
    .lore = "An illusionist of the Black Rose who shatters foes with mirrored spells and sudden distortions.",
    .passive = .{
        "Mirror Image",
        "Below 40% health, LeBlanc turns invisible for 1s and spawns a decoy clone for 8s (60s cooldown).",
    },
    .base = .{
        .hp = 598,
        .mp = 400,
        .hp_regen = 7.5,
        .mp_regen = 8.0,
        .ad = 55,
        .armor = 22,
        .mr = 30,
        .attack_speed = 0.658,
        .ms = 340,
        .range = 525,
    },
    .per = .{
        .hp = 111,
        .mp = 55,
        .hp_regen = 0.55,
        .mp_regen = 0.8,
        .ad = 2.2,
        .armor = 4.7,
        .mr = 1.3,
        .as_pct = 0.015,
    },
    .projectile_speed = 1700,
    .visual_base = .pyre,
    .resource = .mana,
    .skill_order = .{ 1, 0, 2 },
    .build = &.{ .dorans_ring, .sorc_shoes, .rabadons, .void_staff, .zhonyas, .liandrys },
    .abilities = .{
        .{
            .name = "Sigil of Malice",
            .desc = "Launches a magic orb dealing magic damage and marking the target for 3.5s. LeBlanc's next ability hit detonates the mark for extra magic damage.",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 6.0,
            .mana = 50,
            .dmg = 65,
            .dmg_per = 25,
            .ap = 0.4,
            .dtype = .magic,
            .range = q_range,
            .speed = q_speed,
            .windup = 0.25,
            .recover = 0.05,
        },
        .{
            .name = "Distortion",
            .desc = "Dashes to a target location, dealing AoE magic damage and leaving a return pad for 4s that can be recast to blink back.",
            .kind = .special,
            .style = .dash_strike,
            .cd = 15.0,
            .cd_per = 1.25,
            .mana = 70,
            .dmg = 75,
            .dmg_per = 40,
            .ap = 0.8,
            .dtype = .magic,
            .range = w_range,
            .radius = w_radius,
            .speed = w_speed,
            .windup = 0.05,
            .recover = 0.05,
        },
        .{
            .name = "Ethereal Chains",
            .desc = "Flings a chain bolt that deals initial magic damage and tethers the target for 1.5s, rooting for 1.5s and dealing bonus magic damage if unbroken.",
            .kind = .special,
            .style = .ult_control,
            .cd = 14.0,
            .cd_per = 0.75,
            .mana = 50,
            .dmg = 50,
            .dmg_per = 20,
            .ap = 0.4,
            .dtype = .magic,
            .range = e_range,
            .radius = e_width,
            .speed = e_speed,
            .windup = 0.25,
            .recover = 0.05,
        },
        .{
            .name = "Mimic",
            .desc = "Casts an empowered Mimic version of LeBlanc's most recently cast basic ability (RQ, RW, or RE), scaling with R rank.",
            .kind = .special,
            .style = .ult_burst,
            .cd = 45.0,
            .cd_per = 10.0,
            .mana = 0,
            .dmg = 150,
            .dmg_per = 150,
            .ap = 0.8,
            .dtype = .magic,
            .range = e_range,
            .radius = w_radius,
            .speed = w_speed,
            .windup = 0,
            .recover = 0,
        },
    },
};

// DynState mapping:
// dyn.u[0]: last basic ability cast (1 = Q, 2 = W, 3 = E)
// dyn.u[1]: W/RW instant dashHit count pending on dyn.f[6]
// dyn.u[2]: active E tether field index + 1 (0 = none)
// dyn.u[3]: active RE tether field index + 1 (0 = none)
// dyn.f[0]: Mirror Image passive cooldown
// dyn.f[1]: Mirror Image invisibility remaining time
// dyn.f[2]: stored Q mark detonation damage
// dyn.f[3]: stored RQ mark detonation damage
// dyn.f[4]: active Sigil mark remaining time
// dyn.f[5]: active Sigil mark detonation damage
// dyn.f[6]: g.time of last W/RW dashHit
// dyn.f[7]: last observed E tether remaining time
// dyn.f[8]: last observed RE tether remaining time
// dyn.f[9]: W2 return pad remaining time
// dyn.f[10]: RW2 return pad remaining time
// dyn.ent[0]: active Sigil mark target
// dyn.ent[1]: active E tether target
// dyn.ent[2]: active RE tether target
// dyn.pt[0]: W2 return pad position
// dyn.pt[1]: RW2 return pad position

fn findTargetNear(g: *Game, e: Entity, max_range: f32, cursor: ?Vec2) Entity {
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    var best: Entity = .none;
    var best_score: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.aimable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(pos) - u.radius > max_range) continue;
        const score = if (cursor) |cur| tp.dist(cur) else tp.dist(pos);
        if (score < best_score) {
            best_score = score;
            best = r.e;
        }
    }
    return best;
}

fn blinkBack(g: *Game, e: Entity, pad: Vec2) void {
    const pos = g.w.get(e, .pos) orelse return;
    g.flash(pos.p, e, .blink);
    const dst = c.kits.clampPos(g, e, g.nav.snap(pad));
    pos.p = dst;
    pos.prev = dst;
    if (g.w.get(e, .order)) |o| o.* = .{};
    if (g.w.get(e, .mover)) |m| c.movement.stop(m);
    g.flash(dst, e, .blink);
}

fn detonateSigil(g: *Game, src: Entity, dst: Entity, h: *comp.Hero) void {
    if (h.kit.dyn.f[4] <= 0 or !dst.eql(h.kit.dyn.ent[0])) return;
    const mark_dmg = h.kit.dyn.f[5];
    h.kit.dyn.f[4] = 0;
    h.kit.dyn.f[5] = 0;
    h.kit.dyn.ent[0] = .none;
    if (mark_dmg > 0) {
        g.hit(.{ .src = src, .dst = dst, .amount = mark_dmg, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .bolt_magic });
    }
}

fn applySigil(h: *comp.Hero, dst: Entity, mark_dmg: f32) void {
    h.kit.dyn.ent[0] = dst;
    h.kit.dyn.f[4] = q_mark_dur;
    h.kit.dyn.f[5] = mark_dmg;
}

fn rqInitDmg(r_rank: u8, st: data.Stats) f32 {
    const idx = c.rankIdx(r_rank, 3);
    const base: f32 = ([3]f32{ 70, 140, 210 })[idx];
    return base + 0.4 * st.ap;
}

fn rqMarkDmg(r_rank: u8, st: data.Stats) f32 {
    const idx = c.rankIdx(r_rank, 3);
    const base: f32 = ([3]f32{ 140, 280, 420 })[idx];
    return base + 0.8 * st.ap;
}

fn rwDmg(r_rank: u8, st: data.Stats) f32 {
    const idx = c.rankIdx(r_rank, 3);
    const base: f32 = ([3]f32{ 150, 300, 450 })[idx];
    return base + 0.8 * st.ap;
}

fn reInitDmg(r_rank: u8, st: data.Stats) f32 {
    const idx = c.rankIdx(r_rank, 3);
    const base: f32 = ([3]f32{ 70, 140, 210 })[idx];
    return base + 0.4 * st.ap;
}

fn eTetherDmg(e_rank: u8, st: data.Stats) f32 {
    const idx = c.rankIdx(e_rank, 5);
    const base: f32 = ([5]f32{ 70, 110, 150, 190, 230 })[idx];
    return base + 0.7 * st.ap;
}

fn reTetherDmg(r_rank: u8, st: data.Stats) f32 {
    const idx = c.rankIdx(r_rank, 3);
    const base: f32 = ([3]f32{ 140, 280, 420 })[idx];
    return base + 0.8 * st.ap;
}

fn tickTether(g: *Game, e: Entity, field_slot: *u8, target: *Entity, last_left: *f32) void {
    if (field_slot.* == 0) return;
    const idx: usize = field_slot.* - 1;
    const f = &g.fields.list[idx];
    if (f.kind == .tether and f.owner.eql(e) and f.target.eql(target.*)) {
        last_left.* = f.left;
        return;
    }
    if (last_left.* <= c.dt * 1.5 and g.aliveUnit(target.*) != null) {
        _ = c.effect.applyCc(g, e, target.*, .root, tether_root_dur, 0);
    }
    field_slot.* = 0;
    target.* = .none;
    last_left.* = 0;
}

pub fn onHurt(g: *Game, e: Entity, h: *comp.Hero, max_hp: f32, dealt: f32, dtype: data.DamageType) void {
    _ = dealt;
    _ = dtype;
    const hp = g.w.get(e, .health) orelse return;
    if (hp.hp <= 0 or max_hp <= 0 or hp.hp >= max_hp * 0.40) return;
    if (h.kit.dyn.f[0] > 0) return;

    h.kit.dyn.f[0] = passive_cd;
    h.kit.dyn.f[1] = passive_stealth_dur;
    if (g.w.get(e, .unit)) |u| {
        u.reveal = 0;
        u.stealth = .invisible;
    }

    const u = g.w.get(e, .unit) orelse return;
    const st = g.w.get(e, .stats).?.*;
    const angle = g.prng.random().float(f32) * c.std.math.tau;
    const spawn_p = c.posOf(g, e).add(Vec2.fromAngle(angle).mul(65.0));
    _ = c.summon.spawn(g, .{
        .owner = e,
        .team = u.team,
        .kind = .clone,
        .p = spawn_p,
        .hp = max_hp * 0.8,
        .ad = 0,
        .armor = st.armor,
        .mr = st.mr,
        .ms = st.ms,
        .range = st.range,
        .attack_speed = st.attack_speed,
        .proj_speed = 1700,
        .radius = u.radius,
        .ttl = passive_clone_dur,
        .leash = 1200,
        .tag = 1,
    });
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    if (slot < 3) {
        h.kit.dyn.u[0] = slot + 1;
    }
    if (h.kit.dyn.f[1] > 0) {
        h.kit.dyn.f[1] = 0;
        if (g.w.get(e, .unit)) |u| u.stealth = .none;
    }
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    return switch (slot) {
        0 => !findTargetNear(g, e, q_range, cursor).isNone(),
        3 => switch (h.kit.dyn.u[0]) {
            0 => false,
            1 => !findTargetNear(g, e, q_range, cursor).isNone(),
            2, 3 => true,
            else => false,
        },
        else => true,
    };
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    _ = cursor;
    const b = g.w.get(e, .buffs) orelse return false;
    if (slot == 1 and h.kit.dyn.f[9] > 0) {
        if (c.effect.blocksCast(b) or c.effect.blocksDash(b)) return false;
        blinkBack(g, e, h.kit.dyn.pt[0]);
        h.kit.dyn.f[9] = 0;
        return true;
    }
    if (slot == 3 and h.kit.dyn.f[10] > 0) {
        if (c.effect.blocksCast(b) or c.effect.blocksDash(b)) return false;
        blinkBack(g, e, h.kit.dyn.pt[1]);
        h.kit.dyn.f[10] = 0;
        return true;
    }
    return false;
}

fn castSigilOrb(g: *Game, e: Entity, a: *const data.Ability, dmg: f32, cursor: Vec2) void {
    const target = findTargetNear(g, e, q_range, cursor);
    if (target.isNone()) return;
    const pos = c.posOf(g, e);
    const u = g.w.get(e, .unit).?;
    _ = c.projectile.spawnHoming(g, .{
        .src = e,
        .team = u.team,
        .start = pos,
        .target = target,
        .speed = q_speed,
        .dmg = dmg,
        .dtype = .magic,
        .flags = .{ .ability = true },
        .ability = a,
        .color = a.color,
        .size = 24,
    });
}

fn castDistortion(g: *Game, e: Entity, h: *comp.Hero, a: *const data.Ability, dmg: f32, cursor: Vec2, is_mimic: bool) void {
    const start_pos = c.posOf(g, e);
    const hits = c.dashHit(g, e, cursor, w_range, w_speed, w_radius, a, dmg, .none, 0, 0, .cross_if_landable);
    const m = g.w.get(e, .mover).?;
    if (m.dash_t > 0) {
        const end_pos = start_pos.add(m.dash_vel.mul(m.dash_t));
        g.emit(.{ .area = .{ .p = end_pos, .dir = c.dirTo(start_pos, end_pos).angle(), .radius = w_radius, .a = a, .src = e } });
        if (is_mimic) {
            h.kit.dyn.pt[1] = start_pos;
            h.kit.dyn.f[10] = w_pad_dur;
        } else {
            h.kit.dyn.pt[0] = start_pos;
            h.kit.dyn.f[9] = w_pad_dur;
        }
    }
    if (hits > 0) {
        h.kit.dyn.f[6] = g.time;
        h.kit.dyn.u[1] +|= hits;
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const a = ctx.spell.def;

    switch (ctx.slot) {
        0 => {
            h.kit.dyn.f[2] = ctx.dmg;
            castSigilOrb(g, e, a, ctx.dmg, ctx.cursor);
        },
        1 => {
            castDistortion(g, e, h, a, ctx.dmg, ctx.cursor, false);
        },
        2 => {
            _ = c.fireBolt(g, e, ctx.cursor, a, ctx.dmg, e_speed, e_range, e_width, false);
        },
        3 => {
            switch (h.kit.dyn.u[0]) {
                1 => {
                    h.kit.dyn.f[3] = rqMarkDmg(ctx.spell.rank, ctx.stats);
                    castSigilOrb(g, e, a, rqInitDmg(ctx.spell.rank, ctx.stats), ctx.cursor);
                },
                2 => {
                    castDistortion(g, e, h, a, rwDmg(ctx.spell.rank, ctx.stats), ctx.cursor, true);
                },
                3 => {
                    _ = c.fireBolt(g, e, ctx.cursor, a, reInitDmg(ctx.spell.rank, ctx.stats), e_speed, e_range, e_width, false);
                },
                else => {},
            }
        },
        else => {},
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (!flags.ability or flags.proc) return;

    if (h.kit.dyn.u[1] > 0 and g.time == h.kit.dyn.f[6]) {
        h.kit.dyn.u[1] -= 1;
        detonateSigil(g, src, dst, h);
        return;
    }

    const dst_pos = c.posOf(g, dst);
    const q_def = &data.hero(h.kind).abilities[0];
    const e_def = &data.hero(h.kind).abilities[2];
    const r_def = &data.hero(h.kind).abilities[3];

    var pq = g.w.query(&.{ .proj, .pos });
    while (pq.next()) |pr| {
        const p = pr.get(.proj);
        if (!p.src.eql(src) or !p.flags.ability) continue;
        const ppos = pr.get(.pos);
        if (p.mode == .homing and p.target.eql(dst) and ppos.p.dist(dst_pos) <= p.speed * c.dt + 5.0) {
            if (p.ability == q_def) {
                p.target = .none;
                detonateSigil(g, src, dst, h);
                applySigil(h, dst, h.kit.dyn.f[2]);
                return;
            }
            if (p.ability == r_def) {
                p.target = .none;
                detonateSigil(g, src, dst, h);
                applySigil(h, dst, h.kit.dyn.f[3]);
                return;
            }
        }
        if (p.mode == .linear and (p.ability == e_def or p.ability == r_def) and Vec2.segDist(dst_pos, ppos.prev, ppos.p) <= p.width + tu.radius + 5.0) {
            p.flags.ability = false;
            detonateSigil(g, src, dst, h);
            const is_re = p.ability == r_def;
            const st = g.w.get(src, .stats).?.*;
            const tether_dmg = if (is_re) reTetherDmg(h.rank[3], st) else eTetherDmg(h.rank[2], st);
            if (g.fields.spawnTether(src, dst, c.teamOf(g, src), c.posOf(g, src), tether_max_dist, tether_dur, tether_dmg, .magic)) |idx| {
                g.fields.list[idx].follow_owner = true;
                if (is_re) {
                    h.kit.dyn.u[3] = @intCast(idx + 1);
                    h.kit.dyn.ent[2] = dst;
                    h.kit.dyn.f[8] = tether_dur;
                } else {
                    h.kit.dyn.u[2] = @intCast(idx + 1);
                    h.kit.dyn.ent[1] = dst;
                    h.kit.dyn.f[7] = tether_dur;
                }
            }
            return;
        }
    }

    // Tether completion damage or fallback ability hit detonates Sigil mark.
    detonateSigil(g, src, dst, h);
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const u = g.w.get(e, .unit) orelse return;
    if (!u.alive) return;

    h.kit.dyn.u[1] = 0;

    if (h.kit.dyn.f[0] > 0) {
        h.kit.dyn.f[0] = @max(0.0, h.kit.dyn.f[0] - c.dt);
    }

    if (h.kit.dyn.f[1] > 0) {
        if (u.stealth != .invisible) {
            h.kit.dyn.f[1] = 0;
        } else {
            u.reveal = 0;
            h.kit.dyn.f[1] -= c.dt;
            if (h.kit.dyn.f[1] <= 0) {
                h.kit.dyn.f[1] = 0;
                u.stealth = .none;
            }
        }
    }

    if (h.kit.dyn.f[4] > 0) {
        h.kit.dyn.f[4] -= c.dt;
        if (h.kit.dyn.f[4] <= 0) {
            h.kit.dyn.f[4] = 0;
            h.kit.dyn.f[5] = 0;
            h.kit.dyn.ent[0] = .none;
        }
    }

    if (h.kit.dyn.f[9] > 0) {
        h.kit.dyn.f[9] = @max(0.0, h.kit.dyn.f[9] - c.dt);
    }
    if (h.kit.dyn.f[10] > 0) {
        h.kit.dyn.f[10] = @max(0.0, h.kit.dyn.f[10] - c.dt);
    }

    tickTether(g, e, &h.kit.dyn.u[2], &h.kit.dyn.ent[1], &h.kit.dyn.f[7]);
    tickTether(g, e, &h.kit.dyn.u[3], &h.kit.dyn.ent[2], &h.kit.dyn.f[8]);
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    _ = st;
    _ = p;
    _ = a;
    _ = ehp;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        0 => if (dist <= q_range) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
            return true;
        },
        1 => {
            if (h.kit.dyn.f[9] > 0) {
                if (my_hp.hp < my_hp.max * 0.30) {
                    g.command(e, .{ .cast = .{ .slot = 1, .at = tp } });
                    return true;
                }
                return false;
            }
            if (dist <= w_range + 120) {
                g.command(e, .{ .cast = .{ .slot = 1, .at = tp } });
                return true;
            }
        },
        2 => if (dist <= e_range * 0.9) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp.add(vel.mul(0.2)) } });
            return true;
        },
        3 => {
            if (h.kit.dyn.f[10] > 0) {
                if (my_hp.hp < my_hp.max * 0.30) {
                    g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
                    return true;
                }
                return false;
            }
            if (h.kit.dyn.u[0] != 0 and dist <= q_range) {
                g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
                return true;
            }
        },
        else => {},
    }
    return false;
}

test "leblanc Q mark detonates on W and W2 blinks back to pad" {
    const g = try c.testDuel(.leblanc);
    defer g.destroy();
    const p = g.player;
    const enemy = g.heroes[1][0];
    while (g.w.get(enemy, .hero).?.level < 18) g.giveXp(enemy, 1000);
    g.tick();

    const start_pos: Vec2 = .{ .x = 6400, .y = 7000 };
    const enemy_pos: Vec2 = .{ .x = 6750, .y = 7000 };
    g.teleport(p, start_pos);
    g.teleport(enemy, enemy_pos);
    g.tick();

    const hp0 = g.w.get(enemy, .health).?.hp;
    // Cast Q -> wait for orb to hit and apply mark.
    g.command(p, .{ .cast = .{ .slot = 0, .at = enemy_pos } });
    c.runSim(g, 0.7);
    const hp_after_q = g.w.get(enemy, .health).?.hp;
    try c.std.testing.expect(hp_after_q < hp0);
    try c.std.testing.expect(g.w.get(p, .hero).?.kit.dyn.f[4] > 0);

    // Cast W -> hits enemy and detonates Q mark, leaves return pad at start_pos.
    g.command(p, .{ .cast = .{ .slot = 1, .at = enemy_pos } });
    c.runSim(g, 0.4);
    const hp_after_qw = g.w.get(enemy, .health).?.hp;
    try c.std.testing.expect(hp_after_qw < hp_after_q);
    try c.std.testing.expect(g.w.get(p, .hero).?.kit.dyn.f[4] <= 0);
    try c.std.testing.expect(c.posOf(g, p).dist(start_pos) > 100.0);

    // Cast W2 -> blinks back to start_pos.
    g.command(p, .{ .cast = .{ .slot = 1, .at = enemy_pos } });
    g.tick();
    try c.std.testing.expect(c.posOf(g, p).dist(start_pos) < 30.0);
}

test "leblanc E tethers and roots after 1.5s, R mimics last ability" {
    const g = try c.testDuel(.leblanc);
    defer g.destroy();
    const p = g.player;
    const enemy = g.heroes[1][0];
    while (g.w.get(enemy, .hero).?.level < 18) g.giveXp(enemy, 1000);
    g.tick();

    const start_pos: Vec2 = .{ .x = 6400, .y = 7000 };
    const enemy_pos: Vec2 = .{ .x = 6800, .y = 7000 };
    g.teleport(p, start_pos);
    g.teleport(enemy, enemy_pos);
    g.tick();

    const hp0 = g.w.get(enemy, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = enemy_pos } });
    c.runSim(g, 0.6);
    const hp_after_e1 = g.w.get(enemy, .health).?.hp;
    try c.std.testing.expect(hp_after_e1 < hp0);
    try c.std.testing.expectEqual(@as(u8, 3), g.w.get(p, .hero).?.kit.dyn.u[0]);

    // Wait for tether completion -> bonus damage + root.
    c.runSim(g, 1.5);
    const hp_after_e2 = g.w.get(enemy, .health).?.hp;
    try c.std.testing.expect(hp_after_e2 < hp_after_e1);
    try c.std.testing.expect(g.w.get(enemy, .buffs).?.has(.root));

    // Cast R (Mimic RE since last cast was E).
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, enemy) } });
    c.runSim(g, 0.6);
    try c.std.testing.expect(g.w.get(enemy, .health).?.hp < hp_after_e2);
}

test "leblanc P mirror image triggers below 40% HP with invisibility and clone" {
    const g = try c.testDuel(.leblanc);
    defer g.destroy();
    const p = g.player;
    const enemy = g.heroes[1][0];
    while (g.w.get(enemy, .hero).?.level < 18) g.giveXp(enemy, 1000);
    g.tick();

    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(enemy, .{ .x = 6700, .y = 7000 });
    g.tick();

    const php = g.w.get(p, .health).?;
    php.hp = php.max * 0.45;
    g.hit(.{ .src = enemy, .dst = p, .amount = php.max * 0.15, .dtype = .true_damage });
    g.tick();

    try c.std.testing.expectEqual(comp.Stealth.invisible, g.w.get(p, .unit).?.stealth);
    try c.std.testing.expectEqual(@as(u8, 1), c.summon.countOwned(g, p, 1));
}
