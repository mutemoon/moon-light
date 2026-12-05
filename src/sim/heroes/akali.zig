const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const f_ring_t: usize = 0;
const f_kama_t: usize = 1;
const f_kama_ms_t: usize = 2;
const f_shroud_t: usize = 3;
const f_e_mark_t: usize = 4;
const f_e_proj_t: usize = 5;
const f_e_full_cd: usize = 6;

const u_ring_active: usize = 0;
const u_kama_ready: usize = 1;
const u_e1_waiting: usize = 2;
const u_e2_dashing: usize = 3;

const ent_e_marked: usize = 0;
const ent_e2_target: usize = 2;

const pt_ring_center: usize = 0;
const pt_shroud_center: usize = 1;

const passive_ring_radius: f32 = 500.0;
const shroud_radius: f32 = 350.0;

pub const def: data.HeroDef = .{
    .name = "Akali",
    .title = "The Rogue Assassin",
    .role = "Assassin",
    .lore = "Abandoning the Kinkou Order and her title of the Fist of Shadow, Akali now strikes alone, ready to be the deadly weapon her people need.",
    .passive = .{
        "Assassin's Mark",
        "Dealing ability damage to an enemy hero creates a 500-radius ring around them. Exiting the ring grants Movement Speed and empowers Akali's next basic attack with +125 range, bonus magic damage, and Energy restore.",
    },
    .base = .{
        .hp = 600,
        .mp = 200,
        .hp_regen = 9.0,
        .mp_regen = 0,
        .ad = 62,
        .armor = 23,
        .mr = 37,
        .attack_speed = 0.625,
        .ms = 345,
        .range = 125,
    },
    .per = .{
        .hp = 119,
        .mp = 0,
        .hp_regen = 0.9,
        .mp_regen = 0,
        .ad = 3.3,
        .armor = 4.7,
        .mr = 2.05,
        .as_pct = 0.032,
    },
    .projectile_speed = 0,
    .resource = .energy,
    .abilities = .{
        .{
            .name = "Five Point Strike",
            .desc = "Throws five kunai in a frontal cone, dealing magic damage and slowing enemies hit at the tip edge by 50%.",
            .kind = .special,
            .style = .arc_slash,
            .cd = 1.0,
            .mana = 110,
            .dmg = 45,
            .dmg_per = 25,
            .ad = 0.65,
            .ap = 0.60,
            .dtype = .magic,
            .range = 500,
            .radius = 0.35,
            .windup = 0.15,
            .recover = 0.10,
        },
        .{
            .name = "Twilight Shroud",
            .desc = "Drops a smoke bomb that restores 80 Energy, expands maximum Energy by 100, grants decaying Movement Speed, and turns Akali invisible while not attacking or casting.",
            .kind = .special,
            .style = .wall_field,
            .cd = 20,
            .cd_per = 1,
            .mana = 0,
            .range = 250,
            .radius = 350,
            .windup = 0.0,
            .recover = 0.0,
        },
        .{
            .name = "Shuriken Flip",
            .desc = "Flips backward and throws a shuriken that marks the first enemy hit. Recast to dash globally to the marked enemy for heavy magic damage.",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 16,
            .cd_per = 1.5,
            .mana = 30,
            .dmg = 21,
            .dmg_per = 21,
            .ad = 0.30,
            .ap = 0.33,
            .dtype = .magic,
            .range = 825,
            .radius = 50,
            .speed = 1800,
            .windup = 0.15,
            .recover = 0.05,
        },
        .{
            .name = "Perfect Execution",
            .desc = "Leaps over an enemy hero dealing magic damage, opening a 2.5s recast to dash through enemies and execute based on missing Health.",
            .kind = .special,
            .style = .dash_strike,
            .cd = 120,
            .cd_per = 30,
            .mana = 0,
            .dmg = 110,
            .dmg_per = 110,
            .ap = 0.30,
            .dtype = .magic,
            .range = 675,
            .radius = 120,
            .speed = 1800,
            .windup = 0.05,
            .recover = 0.05,
        },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .riftmaker, .zhonyas, .rabadons, .void_staff },
};

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    const rank = h.rank[slot];
    const r_idx: f32 = @floatFromInt(rank -| 1);
    return switch (slot) {
        0 => 110.0 - 10.0 * r_idx,
        1 => 0,
        2 => 30.0,
        3 => 0,
        else => 0,
    };
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const dyn = c.dynConst(h);
    if (dyn.f[f_shroud_t] > 0) {
        s.mp += 100.0;
    }
    if (dyn.f[f_kama_ms_t] > 0) {
        const ms_bonus: f32 = if (h.level >= 16) 0.60 else if (h.level >= 11) 0.50 else if (h.level >= 6) 0.40 else 0.30;
        s.ms *= 1.0 + ms_bonus;
    }
}

pub fn extraRange(h: *const comp.Hero) f32 {
    return if (c.dynConst(h).u[u_kama_ready] == 1) 125.0 else 0;
}

pub fn empoweredAttack(g: *const Game, e: Entity, h: *const comp.Hero) bool {
    const u = g.w.get(e, .unit) orelse return false;
    if (!u.alive) return false;
    return c.dynConst(h).u[u_kama_ready] == 1;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    const dyn = c.dyn(h);
    if (dyn.u[u_kama_ready] == 0) return .{};
    if (g.w.get(target, .unit)) |tu| {
        if (tu.kind.structure()) return .{};
    }

    dyn.u[u_kama_ready] = 0;
    dyn.f[f_kama_t] = 0;

    const st = g.w.get(e, .stats).?.*;
    h.mp = @min(st.mp, h.mp + 20.0);

    const hd = data.hero(h.kind);
    const base_ad = hd.base.ad + hd.per.ad * @as(f32, @floatFromInt(h.level -| 1));
    const bonus_ad = @max(0.0, st.ad - base_ad);
    const lv_dmg = c.effect.levelLerp(h.level, 35.0, 212.0);
    const magic_dmg = lv_dmg + 0.60 * bonus_ad + 0.55 * st.ap;

    return .{ .magic_bonus = magic_dmg, .hit_style = .arc_slash };
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    if (slot == 3) {
        if (c.dynConst(h).recast.active()) return true;
        return !findR1Target(g, e, cursor).isNone();
    }
    return true;
}

fn findR1Target(g: *Game, e: Entity, cursor: ?Vec2) Entity {
    const pos = c.posOf(g, e);
    const u = g.w.get(e, .unit) orelse return .none;
    var best: Entity = .none;
    var best_score: f32 = c.std.math.floatMax(f32);
    for (g.heroes[1 - u.team]) |he| {
        if (!g.aimable(he, u.team) or c.kits.realmIsolated(g, e, he)) continue;
        const hp = c.posOf(g, he);
        const d = hp.dist(pos);
        if (d > 675.0) continue;
        const score = if (cursor) |cur| hp.dist(cur) else d;
        if (score < best_score) {
            best_score = score;
            best = he;
        }
    }
    return best;
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const dyn = c.dyn(h);
    const pos = c.posOf(g, e);
    const u = g.w.get(e, .unit).?;
    const b = g.w.get(e, .buffs).?;

    // Passive Assassin's Mark ring exit & timers
    if (dyn.u[u_ring_active] == 1) {
        dyn.f[f_ring_t] -= c.dt;
        if (dyn.f[f_ring_t] <= 0) {
            dyn.u[u_ring_active] = 0;
            dyn.f[f_ring_t] = 0;
        } else if (pos.dist(dyn.pt[pt_ring_center]) >= passive_ring_radius) {
            dyn.u[u_ring_active] = 0;
            dyn.f[f_ring_t] = 0;
            dyn.u[u_kama_ready] = 1;
            dyn.f[f_kama_t] = 4.0;
            dyn.f[f_kama_ms_t] = 2.0;
        }
    }
    if (dyn.u[u_kama_ready] == 1) {
        dyn.f[f_kama_t] -= c.dt;
        if (dyn.f[f_kama_t] <= 0) {
            dyn.u[u_kama_ready] = 0;
            dyn.f[f_kama_t] = 0;
        }
    }
    if (dyn.f[f_kama_ms_t] > 0) dyn.f[f_kama_ms_t] = @max(0.0, dyn.f[f_kama_ms_t] - c.dt);

    // W Twilight Shroud stealth & expiry
    if (dyn.f[f_shroud_t] > 0) {
        dyn.f[f_shroud_t] = @max(0.0, dyn.f[f_shroud_t] - c.dt);
        if (dyn.f[f_shroud_t] > 0 and pos.dist(dyn.pt[pt_shroud_center]) <= shroud_radius) {
            const at = g.w.get(e, .attack).?;
            if (u.reveal <= 0 and h.cast.slot >= 4 and at.windup <= 0) {
                u.stealth = .invisible;
            } else {
                u.stealth = .none;
            }
        } else {
            u.stealth = .none;
        }
    } else if (u.stealth == .invisible) {
        u.stealth = .none;
    }

    // E1 projectile hit detection via tick damage events
    if (dyn.u[u_e1_waiting] == 1) {
        dyn.f[f_e_proj_t] -= c.dt;
        var idx = g.events.items.len;
        while (idx > 0) {
            idx -= 1;
            const ev = g.events.items[idx];
            switch (ev) {
                .damage => |de| {
                    if (de.src.eql(e) and de.style == .bolt_magic) {
                        if (g.aliveUnit(de.dst) != null) {
                            dyn.ent[ent_e_marked] = de.dst;
                            dyn.f[f_e_mark_t] = 3.0;
                            h.cd[2] = 0;
                        }
                        dyn.u[u_e1_waiting] = 0;
                        dyn.f[f_e_proj_t] = 0;
                        break;
                    }
                },
                else => {},
            }
        }
        if (dyn.f[f_e_proj_t] <= 0) {
            dyn.u[u_e1_waiting] = 0;
        }
    }

    // E2 mark expiration
    if (!dyn.ent[ent_e_marked].isNone()) {
        dyn.f[f_e_mark_t] -= c.dt;
        if (dyn.f[f_e_mark_t] <= 0 or g.aliveUnit(dyn.ent[ent_e_marked]) == null) {
            dyn.ent[ent_e_marked] = .none;
            dyn.f[f_e_mark_t] = 0;
            h.cd[2] = dyn.f[f_e_full_cd];
            h.cd_max[2] = dyn.f[f_e_full_cd];
        }
    }

    // E2 global homing dash
    if (dyn.u[u_e2_dashing] == 1) {
        const tgt = dyn.ent[ent_e2_target];
        if (g.aliveUnit(tgt) == null or c.effect.blocksDash(b)) {
            dyn.u[u_e2_dashing] = 0;
            dyn.ent[ent_e2_target] = .none;
        } else {
            const tp = c.posOf(g, tgt);
            const d = pos.dist(tp);
            const m = g.w.get(e, .mover).?;
            if (d <= 115.0) {
                c.movement.stop(m);
                m.dash_t = 0;
                dyn.u[u_e2_dashing] = 0;
                dyn.ent[ent_e2_target] = .none;
                const st = g.w.get(e, .stats).?.*;
                const r_idx: f32 = @floatFromInt(h.rank[2] -| 1);
                const e2_dmg = 49.0 + 49.0 * r_idx + 0.70 * st.ad + 0.77 * st.ap;
                const a = c.spellbook.resolveSlot(h, 2).def;
                g.hit(.{ .src = e, .dst = tgt, .amount = e2_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = a.style });
            } else {
                m.dash_t = @max(d / 2200.0, c.dt);
                m.dash_vel = tp.sub(pos).norm().mul(2200.0);
            }
        }
    }

    // R2 recast window expiration
    if (dyn.recast.tick(c.dt)) |cd| {
        h.cd[3] = cd;
        h.cd_max[3] = cd;
    }
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    const dyn = c.dyn(h);
    const b = g.w.get(e, .buffs).?;
    const m = g.w.get(e, .mover).?;
    const u = g.w.get(e, .unit).?;
    if (c.effect.blocksCast(b) or c.effect.blocksDash(b)) return false;
    if (h.cast_lock > 0 or m.dash_t > 0) return false;

    if (slot == 2 and !dyn.ent[ent_e_marked].isNone() and dyn.f[f_e_mark_t] > 0) {
        const tgt = dyn.ent[ent_e_marked];
        if (g.aliveUnit(tgt) == null) {
            dyn.ent[ent_e_marked] = .none;
            dyn.f[f_e_mark_t] = 0;
            return false;
        }
        dyn.ent[ent_e_marked] = .none;
        dyn.f[f_e_mark_t] = 0;
        h.cd[2] = dyn.f[f_e_full_cd];
        h.cd_max[2] = dyn.f[f_e_full_cd];

        const p = c.posOf(g, e);
        const tp = c.posOf(g, tgt);
        const a = c.spellbook.resolveSlot(h, 2).def;
        u.reveal = 1.2;
        u.stealth = .none;
        g.w.get(e, .pos).?.face = c.dirTo(p, tp).angle();
        g.emit(.{ .cast = .{ .src = e, .slot = 2, .p = p, .dir = c.dirTo(p, tp).angle(), .a = a } });
        g.emit(.{ .release = .{ .src = e, .slot = 2, .p = p, .dir = c.dirTo(p, tp).angle(), .a = a } });

        dyn.u[u_e2_dashing] = 1;
        dyn.ent[ent_e2_target] = tgt;
        c.movement.dashTo(m, p, tp, 2200.0, 255);
        return true;
    }

    if (slot == 3 and dyn.recast.active()) {
        const full_cd = dyn.recast.full_cd;
        dyn.recast.reset();
        h.cd[3] = full_cd;
        h.cd_max[3] = full_cd;

        const start = c.posOf(g, e);
        const dir = c.dirTo(start, cursor);
        const end_cursor = start.add(dir.mul(750.0));
        const a = c.spellbook.resolveSlot(h, 3).def;
        u.reveal = 1.2;
        u.stealth = .none;
        g.w.get(e, .pos).?.face = dir.angle();
        g.emit(.{ .cast = .{ .src = e, .slot = 3, .p = start, .dir = dir.angle(), .a = a } });
        g.emit(.{ .release = .{ .src = e, .slot = 3, .p = start, .dir = dir.angle(), .a = a } });

        _ = c.dashHit(g, e, end_cursor, 750.0, 2400.0, 0, a, 0, .none, 0, 0, .cross_if_landable);
        if (m.dash_t > 0) {
            const end_pos = start.add(m.dash_vel.mul(m.dash_t));
            const delta = end_pos.sub(start);
            const targets = c.effect.queryRect(g, e, u.team, start, delta.angle(), delta.len(), 130.0, .{});
            const st = g.w.get(e, .stats).?.*;
            const r2_base = 70.0 + 70.0 * @as(f32, @floatFromInt(h.rank[3] -| 1));
            for (targets.slice()) |dst| {
                if (c.kits.realmIsolated(g, e, dst)) continue;
                const dhp = g.w.get(dst, .health) orelse continue;
                const missing_frac = c.std.math.clamp((dhp.max - dhp.hp) / @max(1.0, dhp.max) / 0.70, 0.0, 1.0);
                const r2_dmg = r2_base * (1.0 + 2.0 * missing_frac) + 0.30 * st.ap;
                g.hit(.{ .src = e, .dst = dst, .amount = r2_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_burst });
            }
        }
        return true;
    }

    return false;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const dyn = c.dyn(ctx.h);
    const p = c.posOf(ctx.g, ctx.e);
    const u = ctx.g.w.get(ctx.e, .unit) orelse return;
    const dir = c.dirTo(p, ctx.cursor);

    switch (ctx.slot) {
        0 => {
            ctx.g.emit(.{ .area = .{ .p = p, .dir = dir.angle(), .radius = ctx.spell.def.range, .a = ctx.spell.def, .src = ctx.e } });
            const targets = c.effect.queryCone(ctx.g, ctx.e, u.team, p, dir.angle(), ctx.spell.def.range, ctx.spell.def.radius, .{});
            for (targets.slice()) |dst| {
                if (c.kits.realmIsolated(ctx.g, ctx.e, dst)) continue;
                ctx.g.hit(.{ .src = ctx.e, .dst = dst, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style });
                const tp = c.posOf(ctx.g, dst);
                if (tp.dist(p) >= ctx.spell.def.range * 0.70) {
                    _ = c.effect.applyCc(ctx.g, ctx.e, dst, .slow, 0.5, 0.50);
                }
            }
        },
        1 => {
            const to = ctx.cursor.sub(p);
            const throw_dist = @min(to.len(), ctx.spell.def.range);
            const center = p.add(dir.mul(throw_dist));
            const dur = 5.0 + 0.5 * @as(f32, @floatFromInt(ctx.spell.rank -| 1));

            _ = ctx.g.fields.spawnGroundZone(ctx.e, u.team, center, shroud_radius, dur, 0, 0, .magic);
            dyn.pt[pt_shroud_center] = center;
            dyn.f[f_shroud_t] = dur;

            if (ctx.g.w.get(ctx.e, .stats)) |st| st.mp += 100.0;
            ctx.h.mp = @min(ctx.stats.mp + 100.0, ctx.h.mp + 80.0);

            if (ctx.g.w.get(ctx.e, .buffs)) |b| {
                const ms_val = 0.30 + 0.05 * @as(f32, @floatFromInt(ctx.spell.rank -| 1));
                b.add(.{ .kind = .ms, .value = ms_val, .time = 2.0, .dur = 2.0 });
            }
            u.reveal = 0;
            u.stealth = .invisible;
        },
        2 => {
            dyn.f[f_e_full_cd] = ctx.h.cd[2];
            const back_cursor = p.sub(dir.mul(400.0));
            _ = c.effect.dashUnit(ctx.g, ctx.e, .{
                .cursor = back_cursor,
                .range = 350.0,
                .speed = 1100.0,
                .wall_mode = .cross_if_landable,
            });
            _ = c.fireBolt(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, ctx.dmg, ctx.spell.def.speed, ctx.spell.def.range, ctx.spell.def.radius, false);
            dyn.u[u_e1_waiting] = 1;
            dyn.f[f_e_proj_t] = 0.50;
        },
        3 => {
            const tgt = findR1Target(ctx.g, ctx.e, ctx.cursor);
            if (tgt.isNone()) return;
            const tp = c.posOf(ctx.g, tgt);
            const r_dir = c.dirTo(p, tp);
            const dash_dist = p.dist(tp) + 220.0;
            const dash_end = p.add(r_dir.mul(dash_dist));

            const hd = data.hero(ctx.h.kind);
            const base_ad = hd.base.ad + hd.per.ad * @as(f32, @floatFromInt(ctx.h.level -| 1));
            const bonus_ad = @max(0.0, ctx.stats.ad - base_ad);
            const r1_dmg = ctx.dmg + 0.50 * bonus_ad;

            _ = c.dashHit(ctx.g, ctx.e, dash_end, dash_dist, ctx.spell.def.speed, 110.0, ctx.spell.def, r1_dmg, .none, 0, 0, .cross_if_landable);

            dyn.recast.arm(ctx.h.cd[3], 2.5, 2);
            ctx.h.cd[3] = 0;
        },
        else => {},
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = src;
    if (!flags.ability or flags.proc or dealt <= 0 or tu.kind != .hero) return;
    const dyn = c.dyn(h);
    dyn.u[u_ring_active] = 1;
    dyn.pt[pt_ring_center] = c.posOf(g, dst);
    dyn.f[f_ring_t] = 4.0;
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    const dyn = c.dynConst(h);
    if (slot == 1) {
        if (dist <= 500.0 and (h.mp < 90.0 or g.w.get(e, .health).?.hp < g.w.get(e, .health).?.max * 0.7)) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp } });
            return true;
        }
        return false;
    }
    if (slot == 2 and !dyn.ent[ent_e_marked].isNone() and dyn.f[f_e_mark_t] > 0) {
        g.command(e, .{ .cast = .{ .slot = 2, .at = c.posOf(g, dyn.ent[ent_e_marked]) } });
        return true;
    }
    if (slot == 3 and dyn.recast.active() and dist <= 750.0) {
        g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
        return true;
    }
    return c.standardAiCombo(g, e, h, st, p, slot, a, tp, vel, dist, ehp);
}

test "akali passive mark, Q tip slow, W shroud stealth+energy, E1/E2 flip, and R1/R2 execute" {
    const kind = c.std.meta.stringToEnum(data.HeroKind, "akali") orelse return;
    const g = try c.testDuel(kind);
    defer g.destroy();

    const enemy = g.heroes[1][0];
    while (g.w.get(enemy, .hero).?.level < 18) g.giveXp(enemy, 1000);
    g.teleport(enemy, .{ .x = 6820, .y = 7000 });
    g.tick();

    const hp_comp = g.w.get(enemy, .health).?;
    const init_hp = hp_comp.hp;
    const h = g.w.get(g.player, .hero).?;

    // 1. Q Five Point Strike + Passive ring spawn + tip slow
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = c.posOf(g, enemy) } });
    c.runSim(g, 0.3);
    try c.std.testing.expect(hp_comp.hp < init_hp);
    try c.std.testing.expectEqual(@as(u8, 1), c.dynConst(h).u[u_ring_active]);
    try c.std.testing.expect(g.w.get(enemy, .buffs).?.has(.slow));

    // Exit 500-radius ring to empower attack
    g.teleport(g.player, .{ .x = 6200, .y = 7000 });
    g.tick();
    try c.std.testing.expectEqual(@as(u8, 1), c.dynConst(h).u[u_kama_ready]);
    try c.std.testing.expect(empoweredAttack(g, g.player, h));
    try c.std.testing.expectEqual(@as(f32, 125.0), extraRange(h));

    // Empowered attack deals bonus magic dmg and consumes mark
    g.teleport(g.player, .{ .x = 6650, .y = 7000 });
    g.tick();
    const pre_kama_hp = hp_comp.hp;
    g.command(g.player, .{ .attack = enemy });
    c.runSim(g, 0.6);
    try c.std.testing.expect(hp_comp.hp < pre_kama_hp);
    try c.std.testing.expectEqual(@as(u8, 0), c.dynConst(h).u[u_kama_ready]);

    // 2. W Twilight Shroud: energy restore, expanded max energy, stealth
    h.mp = 50;
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = c.posOf(g, g.player) } });
    g.tick();
    try c.std.testing.expect(h.mp >= 130.0);
    try c.std.testing.expect(g.w.get(g.player, .stats).?.mp >= 299.0);
    try c.std.testing.expectEqual(comp.Stealth.invisible, g.w.get(g.player, .unit).?.stealth);

    // 3. E1 Shuriken Flip -> E2 global dash
    g.teleport(enemy, .{ .x = 7100, .y = 7000 });
    g.tick();
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = c.posOf(g, enemy) } });
    c.runSim(g, 0.6);
    try c.std.testing.expect(!c.dynConst(h).ent[ent_e_marked].isNone());
    const pre_e2_hp = hp_comp.hp;
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = c.posOf(g, enemy) } });
    c.runSim(g, 0.6);
    try c.std.testing.expect(hp_comp.hp < pre_e2_hp);

    // 4. R1 Perfect Execution -> 2.5s R2 piercing execute
    g.teleport(enemy, .{ .x = c.posOf(g, g.player).x + 300, .y = c.posOf(g, g.player).y });
    g.tick();
    const pre_r1_hp = hp_comp.hp;
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = c.posOf(g, enemy) } });
    c.runSim(g, 0.4);
    try c.std.testing.expect(hp_comp.hp < pre_r1_hp);
    try c.std.testing.expect(c.dynConst(h).recast.active());

    const pre_r2_hp = hp_comp.hp;
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = c.posOf(g, enemy) } });
    c.runSim(g, 0.4);
    try c.std.testing.expect(hp_comp.hp < pre_r2_hp);
    try c.std.testing.expect(!c.dynConst(h).recast.active());
}
