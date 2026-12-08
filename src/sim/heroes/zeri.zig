const c = @import("common.zig");
const style = @import("../../style.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const f_charge: usize = 0;
const f_e_emp: usize = 1;
const f_r_overload: usize = 2;
const f_shield_ms: usize = 3;
const f_prev_x: usize = 4;
const f_prev_y: usize = 5;
const f_q_window: usize = 6;
const f_q_dir: usize = 7;
const f_q_bolt_dmg: usize = 8;
const f_w_timer: usize = 9;
const f_w_ang: usize = 10;
const f_w_dmg: usize = 11;

const u_pos_init: usize = 0;
const u_q_proc_ready: usize = 1;
const u_q_waves: usize = 2;
const u_q_variant: usize = 3;
const u_w_state: usize = 4;
const u_w_rank: usize = 5;

const as_cap: f32 = 1.50;
const excess_as_to_ad: f32 = 70.0;
const overload_dur: f32 = 6.0;
const overload_cap: u8 = 20;
const w_laser_delay: f32 = 0.70;
const w_laser_len: f32 = 1500.0;
const w_laser_half_w: f32 = 110.0;
const w_bolt_probe_step: f32 = 20.0;
const e_vault_probe_max: f32 = 1200.0;

pub const def: data.HeroDef = .{
    .name = "Zeri",
    .title = "The Spark of Zaun",
    .role = "Marksman",
    .lore = "A headstrong, spirited young woman from Zaun's working-class tiers who channels her volatile electric magic through a custom-built rifle.",
    .passive = .{
        "Living Battery",
        "Moving and casting abilities build charge. At max charge, Zeri's next basic attack deals bonus magic damage and target max-HP damage while slowing. Gaining a shield grants bonus Movement Speed.",
    },
    .base = .{
        .hp = 600,
        .mp = 250,
        .hp_regen = 3.25,
        .mp_regen = 6.0,
        .ad = 56,
        .armor = 24,
        .mr = 30,
        .attack_speed = 0.658,
        .ms = 330,
        .range = 500,
    },
    .per = .{
        .hp = 110,
        .mp = 45,
        .hp_regen = 0.7,
        .mp_regen = 0.8,
        .ad = 2.0,
        .armor = 4.2,
        .mr = 1.3,
        .as_pct = 0.025,
    },
    .projectile_speed = 1800,
    .abilities = .{
        .{
            .name = "Burst Fire",
            .desc = "Fires a burst of 7 physical rounds forward; cooldown scales with Attack Speed, and excess Attack Speed above 1.50 converts into bonus Attack Damage.",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 1.2,
            .mana = 0,
            .dmg = 15,
            .dmg_per = 2,
            .ad = 1.04,
            .dtype = .physical,
            .range = 750,
            .radius = 28,
            .speed = 2600,
            .windup = 0.05,
            .recover = 0.05,
        },
        .{
            .name = "Ultrashock Laser",
            .desc = "Fires an electric pulse that slows and damages the first enemy hit; hitting terrain expands it into a long-range wide laser.",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 12,
            .cd_per = 1,
            .mana = 50,
            .dmg = 30,
            .dmg_per = 40,
            .ad = 1.20,
            .ap = 0.25,
            .dtype = .magic,
            .range = 1200,
            .radius = 45,
            .speed = 2200,
            .cc = .slow,
            .cc_amt = 0.40,
            .cc_dur = 2.0,
            .windup = 0.42,
            .recover = 0.15,
        },
        .{
            .name = "Spark Surge",
            .desc = "Dashes forward and vaults across thin terrain, empowering Burst Fire with piercing lightning for 5s. Attacks and Burst Fire reduce Spark Surge's cooldown.",
            .kind = .special,
            .style = .dash_strike,
            .cd = 22,
            .cd_per = 1,
            .mana = 90,
            .range = 325,
            .speed = 1150,
            .windup = 0.0,
            .recover = 0.05,
        },
        .{
            .name = "Lightning Crash",
            .desc = "Discharges a nova of electricity, gaining Overcharge stacks on champion hit that grant stacking Movement Speed, Attack Speed, and chain lightning on attacks.",
            .kind = .special,
            .style = .ult_burst,
            .cd = 80,
            .cd_per = 5,
            .mana = 100,
            .dmg = 150,
            .dmg_per = 100,
            .ap = 1.10,
            .dtype = .magic,
            .radius = 825,
            .windup = 0.25,
            .recover = 0.15,
        },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .berserkers, .trinity_force, .infinity_edge, .bloodthirster },
};

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    const rank = h.rank[slot];
    const r_idx: f32 = @floatFromInt(rank -| 1);
    return switch (slot) {
        0 => 0,
        1 => 50.0 + 10.0 * r_idx,
        2 => 90.0 - 5.0 * r_idx,
        3 => 100.0,
        else => 0,
    };
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const dyn = c.dynConst(h);
    if (dyn.f[f_r_overload] > 0) {
        const st_cnt: f32 = @floatFromInt(dyn.stacks.count);
        s.as_pct += 0.30 + 0.025 * st_cnt;
        s.ms *= 1.10 + 0.015 * st_cnt;
    }
    if (dyn.f[f_shield_ms] > 0) {
        s.ms *= 1.10;
    }
    if (s.attack_speed > 0) {
        const total_as = s.attack_speed * (1.0 + s.as_pct);
        if (total_as > as_cap) {
            const excess = total_as - as_cap;
            s.ad += excess * excess_as_to_ad;
            s.as_pct = (as_cap / s.attack_speed) - 1.0;
        }
    }
}

pub fn empoweredAttack(g: *const Game, e: Entity, h: *const comp.Hero) bool {
    const u = g.w.get(e, .unit) orelse return false;
    if (!u.alive) return false;
    return c.dynConst(h).f[f_charge] >= 100.0;
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    const dyn = c.dyn(h);
    dyn.f[f_charge] = @min(100.0, dyn.f[f_charge] + 10.0);
    if (slot == 0) {
        const st = g.w.get(e, .stats).?.*;
        const period = st.attackPeriod();
        h.cd[0] = period;
        h.cd_max[0] = period;
    }
}

fn startWallLaserTelegraph(g: *Game, e: Entity, h: *comp.Hero, dyn: *c.kits.DynState) void {
    const wall_pt = dyn.pt[0];
    const w_ang = dyn.f[f_w_ang];
    const w_dir = Vec2.fromAngle(w_ang);
    const team = c.teamOf(g, e);
    const w_def = &data.hero(h.kind).abilities[1];
    dyn.u[u_w_state] = 2;
    dyn.f[f_w_timer] = w_laser_delay;
    dyn.ent[0] = .none;
    g.fx(wall_pt, .{
        .kind = .telegraph_rect,
        .dur = w_laser_delay,
        .radius = w_laser_len,
        .width = w_laser_half_w,
        .dir = w_ang,
        .to = wall_pt.add(w_dir.mul(w_laser_len)),
        .team = team,
        .color = style.vfx_pal.aqua,
    });
    g.fx(wall_pt, .{
        .kind = .telegraph_laser,
        .dur = w_laser_delay,
        .radius = w_laser_len,
        .width = 0,
        .dir = w_ang,
        .to = wall_pt.add(w_dir.mul(w_laser_len)),
        .team = team,
        .color = style.gold,
        .up = 1.0,
    });
    g.emit(.{ .area = .{ .p = wall_pt, .dir = w_ang, .radius = 150.0, .a = w_def, .src = e, .variant = 1 } });
}

fn spawnQBolts(g: *Game, e: Entity, u: *const comp.Unit, q_def: *const data.Ability, dir: Vec2, count: usize, start_idx: usize, per_bolt: f32, pierce: bool, base_speed: f32, q_variant: u8) void {
    const p = c.posOf(g, e);
    const perp = Vec2.init(-dir.y, dir.x);
    const lat_offs = [7]f32{ 0.0, -16.0, 16.0, -11.0, 11.0, -6.0, 6.0 };
    for (0..count) |k| {
        const idx = start_idx + k;
        const spd = base_speed + @as(f32, @floatFromInt(idx)) * 110.0;
        const lat = lat_offs[idx % lat_offs.len];
        const start = p.add(dir.mul(u.radius)).add(perp.mul(lat));
        _ = c.projectile.spawnLinear(g, .{
            .src = e,
            .team = u.team,
            .start = start,
            .dir = dir,
            .speed = spd,
            .range = q_def.range,
            .width = q_def.radius,
            .dmg = per_bolt,
            .dtype = .physical,
            .flags = .{ .ability = true },
            .pierce = pierce,
            .ability = q_def,
            .color = q_def.color,
            .stop_on_wall = !pierce,
            .vfx_slot = 0,
            .vfx_variant = q_variant,
        });
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const dyn = c.dyn(h);
    const pos = c.posOf(g, e);
    if (dyn.u[u_pos_init] == 0) {
        dyn.u[u_pos_init] = 1;
        dyn.f[f_prev_x] = pos.x;
        dyn.f[f_prev_y] = pos.y;
    } else {
        const prev = Vec2.init(dyn.f[f_prev_x], dyn.f[f_prev_y]);
        const moved = pos.dist(prev);
        if (moved > 0.5 and moved < 500.0) {
            dyn.f[f_charge] = @min(100.0, dyn.f[f_charge] + moved * 0.06);
        }
        dyn.f[f_prev_x] = pos.x;
        dyn.f[f_prev_y] = pos.y;
    }

    if (dyn.f[f_e_emp] > 0) dyn.f[f_e_emp] = @max(0.0, dyn.f[f_e_emp] - c.dt);
    if (dyn.f[f_q_window] > 0) {
        dyn.f[f_q_window] = @max(0.0, dyn.f[f_q_window] - c.dt);
        if (dyn.f[f_q_window] <= 0) dyn.u[u_q_proc_ready] = 0;
    }

    if (dyn.f[f_r_overload] > 0) {
        dyn.f[f_r_overload] = @max(0.0, dyn.f[f_r_overload] - c.dt);
        dyn.stacks.tick(c.dt);
        if (dyn.f[f_r_overload] <= 0) dyn.stacks = .{};
    }

    if (dyn.u[u_q_waves] > 0) {
        const u_opt = g.w.get(e, .unit);
        const b_opt = g.w.get(e, .buffs);
        if (u_opt != null and u_opt.?.alive and (b_opt == null or !c.effect.blocksCast(b_opt.?))) {
            if (dyn.u[u_q_waves] == 3 or dyn.u[u_q_waves] == 1) {
                const q_def = &data.hero(h.kind).abilities[0];
                const pierce = dyn.f[f_e_emp] > 0;
                const base_speed: f32 = if (dyn.f[f_r_overload] > 0) 2900.0 else 2400.0;
                const start_idx: usize = if (dyn.u[u_q_waves] == 3) 3 else 5;
                spawnQBolts(g, e, u_opt.?, q_def, Vec2.fromAngle(dyn.f[f_q_dir]), 2, start_idx, dyn.f[f_q_bolt_dmg], pierce, base_speed, dyn.u[u_q_variant]);
            }
            dyn.u[u_q_waves] -= 1;
        } else {
            dyn.u[u_q_waves] = 0;
        }
    }

    if (dyn.u[u_w_state] == 1) {
        if (g.w.get(dyn.ent[0], .pos)) |ppos| {
            dyn.pt[1] = ppos.p;
        } else {
            const w_dir = Vec2.fromAngle(dyn.f[f_w_ang]);
            const next_step = dyn.pt[1].add(w_dir.mul(data.hero(h.kind).abilities[1].speed * c.dt));
            if (!g.nav.walkable(next_step) or dyn.pt[1].dist(dyn.pt[0]) <= 105.0) {
                startWallLaserTelegraph(g, e, h, dyn);
            } else {
                dyn.u[u_w_state] = 0;
                dyn.ent[0] = .none;
            }
        }
    } else if (dyn.u[u_w_state] == 2) {
        dyn.f[f_w_timer] -= c.dt;
        if (dyn.f[f_w_timer] <= 0) {
            dyn.u[u_w_state] = 0;
            const wall_pt = dyn.pt[0];
            const w_ang = dyn.f[f_w_ang];
            const w_def = &data.hero(h.kind).abilities[1];
            const slow_amt = 0.30 + 0.05 * @as(f32, @floatFromInt(dyn.u[u_w_rank] -| 1));
            g.emit(.{ .area = .{ .p = wall_pt, .dir = w_ang, .radius = w_laser_len, .a = w_def, .src = e, .variant = 0 } });
            _ = c.rectHit(g, e, wall_pt, w_ang, w_laser_len, w_laser_half_w, w_def, dyn.f[f_w_dmg], .slow, 2.0, slow_amt);
        }
    }

    const has_shield = if (g.w.get(e, .health)) |hp| hp.shield > 0 else false;
    if (has_shield) {
        dyn.f[f_shield_ms] = 2.0;
    } else if (dyn.f[f_shield_ms] > 0) {
        dyn.f[f_shield_ms] = @max(0.0, dyn.f[f_shield_ms] - c.dt);
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const dyn = c.dyn(ctx.h);
    const p = c.posOf(ctx.g, ctx.e);
    const u = ctx.g.w.get(ctx.e, .unit) orelse return;
    const dir = c.dirTo(p, ctx.cursor);

    switch (ctx.slot) {
        0 => {
            const extra_ratio = 0.04 * @as(f32, @floatFromInt(ctx.spell.rank -| 1));
            var total_dmg = ctx.dmg + extra_ratio * ctx.stats.ad;
            if (ctx.stats.crit > 0 and ctx.g.prng.random().float(f32) < ctx.stats.crit) {
                total_dmg *= 1.75 + ctx.stats.crit_dmg;
            }
            const per_bolt = total_dmg / 7.0;
            const pierce = dyn.f[f_e_emp] > 0;
            const base_speed: f32 = if (dyn.f[f_r_overload] > 0) 2900.0 else 2400.0;
            const q_variant: u8 = if (dyn.f[f_r_overload] > 0) 2 else if (pierce) 1 else 0;

            dyn.u[u_q_proc_ready] = 1;
            dyn.f[f_q_window] = 0.45;
            dyn.f[f_q_dir] = dir.angle();
            dyn.f[f_q_bolt_dmg] = per_bolt;
            dyn.u[u_q_variant] = q_variant;
            dyn.u[u_q_waves] = 4;

            spawnQBolts(ctx.g, ctx.e, u, ctx.spell.def, dir, 3, 0, per_bolt, pierce, base_speed, q_variant);
        },
        1 => {
            const start = p.add(dir.mul(u.radius));
            const max_r = ctx.spell.def.range;
            var hit_wall: ?Vec2 = null;
            var d: f32 = 25.0;
            while (d <= max_r) : (d += w_bolt_probe_step) {
                const probe = p.add(dir.mul(d));
                if (!ctx.g.nav.walkable(probe)) {
                    hit_wall = probe;
                    break;
                }
            }
            if (hit_wall) |wall_pt| {
                const pre_len = @max(0.0, wall_pt.dist(start));
                dyn.pt[0] = wall_pt;
                dyn.f[f_w_ang] = dir.angle();
                dyn.f[f_w_dmg] = ctx.dmg;
                dyn.u[u_w_rank] = ctx.spell.rank;
                if (pre_len < 60.0) {
                    startWallLaserTelegraph(ctx.g, ctx.e, ctx.h, dyn);
                } else {
                    const bolt_e = c.projectile.spawnLinear(ctx.g, .{
                        .src = ctx.e,
                        .team = u.team,
                        .start = start,
                        .dir = dir,
                        .speed = ctx.spell.def.speed,
                        .range = pre_len + 25.0,
                        .width = ctx.spell.def.radius,
                        .dmg = ctx.dmg,
                        .dtype = ctx.spell.def.dtype,
                        .ability = ctx.spell.def,
                        .color = ctx.spell.def.color,
                        .stop_on_wall = true,
                        .vfx_slot = 1,
                        .vfx_variant = 0,
                    });
                    dyn.u[u_w_state] = 1;
                    dyn.ent[0] = bolt_e;
                    dyn.pt[1] = start;
                }
            } else {
                _ = c.fireBolt(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, ctx.dmg, ctx.spell.def.speed, max_r, ctx.spell.def.radius, false);
            }
        },
        2 => {
            var dash_target = ctx.cursor;
            var dash_range = ctx.spell.def.range;
            var is_wall_vault = false;
            var wall_entry = p;
            var check_d: f32 = 25.0;
            while (check_d <= dash_range) : (check_d += 25.0) {
                const pt = p.add(dir.mul(check_d));
                if (!ctx.g.nav.walkable(pt)) {
                    is_wall_vault = true;
                    wall_entry = pt;
                    break;
                }
            }
            const landing = p.add(dir.mul(dash_range));
            if (!ctx.g.nav.walkable(landing)) {
                var probe_d = dash_range + 25.0;
                while (probe_d <= e_vault_probe_max) : (probe_d += 25.0) {
                    const exit_pt = p.add(dir.mul(probe_d));
                    if (ctx.g.nav.walkable(exit_pt)) {
                        dash_target = exit_pt;
                        dash_range = probe_d;
                        is_wall_vault = true;
                        break;
                    }
                }
            }
            _ = c.effect.dashUnit(ctx.g, ctx.e, .{
                .cursor = dash_target,
                .range = dash_range,
                .speed = ctx.spell.def.speed,
                .wall_mode = .cross_if_landable,
                .arc_h = if (is_wall_vault) 2.1 else 0.25,
            });
            if (is_wall_vault) {
                ctx.g.fx(wall_entry, .{ .kind = .wall_contour, .dur = 0.55, .radius = 450.0, .color = style.vfx_pal.venom });
            }
            dyn.f[f_e_emp] = 5.0;
        },
        3 => {
            const hd = data.hero(ctx.h.kind);
            const base_ad = hd.base.ad + hd.per.ad * @as(f32, @floatFromInt(ctx.h.level -| 1));
            const bonus_ad = @max(0.0, ctx.stats.ad - base_ad);
            const r_dmg = ctx.dmg + bonus_ad;
            const targets = c.effect.queryCircle(ctx.g, ctx.e, u.team, p, ctx.spell.def.radius, .{});
            ctx.g.emit(.{ .area = .{ .p = p, .dir = 0, .radius = ctx.spell.def.radius, .a = ctx.spell.def, .src = ctx.e } });
            _ = c.strikeList(ctx.g, ctx.e, targets, ctx.spell.def, r_dmg, .none, 0, 0);

            var hero_hits: u8 = 0;
            for (targets.slice()) |dst| {
                if (ctx.g.w.get(dst, .unit)) |du| {
                    if (du.kind == .hero) {
                        hero_hits += 1;
                        ctx.g.fx(p, .{
                            .kind = .arc_bolt,
                            .dur = 0.22,
                            .radius = 45.0,
                            .up = 1.25,
                            .inner = 1.10,
                            .to = c.posOf(ctx.g, dst),
                            .color = style.vfx_pal.venom,
                        });
                    }
                }
            }
            if (hero_hits > 0) {
                dyn.f[f_r_overload] = overload_dur;
                const init_stacks: usize = @as(usize, hero_hits) * 3;
                for (0..init_stacks) |_| _ = dyn.stacks.add(overload_cap, overload_dur);
            }
        },
        else => {},
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (flags.proc) return;
    const dyn = c.dyn(h);
    const st = g.w.get(src, .stats).?.*;

    const is_q_proc = flags.ability and dyn.u[u_q_proc_ready] == 1 and dyn.f[f_q_window] > 0;
    if (flags.basic) {
        if (dyn.f[f_charge] >= 100.0) {
            dyn.f[f_charge] = 0;
            const base_zap = c.effect.levelLerp(h.level, 75.0, 170.0) + 1.10 * st.ap;
            const max_hp = if (g.w.get(dst, .health)) |dhp| dhp.max else 0;
            const pct_hp = c.effect.levelLerp(h.level, 0.01, 0.05) * max_hp;
            g.hit(.{ .src = src, .dst = dst, .amount = base_zap + pct_hp, .dtype = .magic, .flags = .{ .proc = true } });
            _ = c.effect.applyCc(g, src, dst, .slow, 1.0, 0.25);
            g.fx(c.posOf(g, src), .{
                .kind = .arc_bolt,
                .dur = 0.18,
                .radius = 40.0,
                .up = 1.10,
                .inner = 1.00,
                .to = c.posOf(g, dst),
                .color = style.vfx_pal.aqua,
            });
        } else {
            const mini_zap = c.effect.levelLerp(h.level, 10.0, 27.0) + 0.03 * st.ap;
            g.hit(.{ .src = src, .dst = dst, .amount = mini_zap, .dtype = .magic, .flags = .{ .proc = true } });
        }
    }

    if (flags.basic or is_q_proc) {
        if (is_q_proc) dyn.u[u_q_proc_ready] = 0;

        const shave: f32 = if (tu.kind == .hero) 1.5 else 0.5;
        h.cd[2] = @max(0.0, h.cd[2] - shave);

        if (dyn.f[f_r_overload] > 0) {
            if (tu.kind == .hero) {
                dyn.f[f_r_overload] = overload_dur;
                _ = dyn.stacks.add(overload_cap, overload_dur);
            }
            const chain_dmg = 0.25 * st.ad + 0.15 * st.ap;
            const dst_p = c.posOf(g, dst);
            const chain_targets = c.effect.queryCircle(g, src, c.teamOf(g, src), dst_p, 450.0, .{ .exclude = dst });
            const slice = chain_targets.slice();
            const bounce_n = @min(slice.len, 3);
            for (slice[0..bounce_n]) |b_dst| {
                g.hit(.{ .src = src, .dst = b_dst, .amount = chain_dmg, .dtype = .magic, .flags = .{ .proc = true } });
                g.fx(dst_p, .{
                    .kind = .arc_bolt,
                    .dur = 0.20,
                    .radius = 45.0,
                    .up = 1.05,
                    .inner = 1.05,
                    .to = c.posOf(g, b_dst),
                    .color = style.vfx_pal.venom,
                });
            }
        }
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    if (slot == 2) {
        const my_hp = g.w.get(e, .health) orelse return false;
        if (my_hp.hp < my_hp.max * 0.35 and dist < 500.0) {
            const away = p.add(p.sub(tp).norm().mul(325.0));
            g.command(e, .{ .cast = .{ .slot = 2, .at = away } });
            return true;
        }
        if (dist > 450.0 and dist <= 750.0 and ehp.hp < ehp.max * 0.6) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            return true;
        }
        return false;
    }
    return c.standardAiCombo(g, e, h, st, p, slot, a, tp, vel, dist, ehp);
}

test "zeri living battery, Q excess AS->AD, W wall laser, E vault, and R overcharge" {
    const kind = c.std.meta.stringToEnum(data.HeroKind, "zeri") orelse return;
    const g = try c.testDuel(kind);
    defer g.destroy();

    const enemy = g.heroes[1][0];
    while (g.w.get(enemy, .hero).?.level < 18) g.giveXp(enemy, 1000);
    g.teleport(enemy, .{ .x = 6850, .y = 7000 });
    g.tick();

    const hp_comp = g.w.get(enemy, .health).?;
    const init_hp = hp_comp.hp;

    // 1. Living Battery charge & shield MS
    g.command(g.player, .{ .move = .{ .x = 6600, .y = 7000 } });
    c.runSim(g, 1.0);
    const h = g.w.get(g.player, .hero).?;
    try c.std.testing.expect(c.dynConst(h).f[f_charge] > 0);

    const ms_base = g.w.get(g.player, .stats).?.ms;
    c.effect.shieldUnit(g, g.player, 150, 3.0);
    g.tick();
    g.tick();
    const ms_shielded = g.w.get(g.player, .stats).?.ms;
    try c.std.testing.expect(ms_shielded > ms_base);

    // Force full charge and basic attack
    c.dyn(h).f[f_charge] = 100.0;
    try c.std.testing.expect(empoweredAttack(g, g.player, h));
    g.teleport(enemy, .{ .x = 6850, .y = 7000 });
    g.command(g.player, .{ .attack = enemy });
    c.runSim(g, 0.8);
    try c.std.testing.expect(hp_comp.hp < init_hp);
    try c.std.testing.expect(c.dynConst(h).f[f_charge] < 100.0);

    // 2. Q Burst Fire + excess AS->AD
    const pre_q_hp = hp_comp.hp;
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = c.posOf(g, enemy) } });
    c.runSim(g, 0.6);
    try c.std.testing.expect(hp_comp.hp < pre_q_hp);

    // 3. R Overcharge + chain lightning + arc_bolt VFX
    const pre_r_hp = hp_comp.hp;
    g.teleport(enemy, .{ .x = c.posOf(g, g.player).x + 300, .y = c.posOf(g, g.player).y });
    g.tick();
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = c.posOf(g, enemy) } });
    c.runSim(g, 0.35);
    try c.std.testing.expect(hp_comp.hp < pre_r_hp);
    try c.std.testing.expect(c.dynConst(h).f[f_r_overload] > 0);
    try c.std.testing.expect(c.dynConst(h).stacks.count >= 3);
    var saw_r_arc = false;
    var fq_r = g.w.query(&.{.fx});
    while (fq_r.next()) |fr| if (fr.get(.fx).kind == .arc_bolt) {
        saw_r_arc = true;
    };
    try c.std.testing.expect(saw_r_arc);

    // 4. E Spark Surge empowers Q (piercing variant) & shaves CD on attack
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = c.posOf(g, enemy) } });
    c.runSim(g, 0.4);
    try c.std.testing.expect(c.dynConst(h).f[f_e_emp] > 0);
    h.cd[0] = 0;
    h.cast_lock = 0;
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = c.posOf(g, enemy) } });
    g.tick();
    g.tick();
    var saw_q_var = false;
    var pq = g.w.query(&.{.proj});
    while (pq.next()) |pr| if (pr.get(.proj).src.eql(g.player) and pr.get(.proj).vfx_slot == 0 and pr.get(.proj).vfx_variant >= 1) {
        saw_q_var = true;
    };
    try c.std.testing.expect(saw_q_var);

    // 5. W Wall Laser: 0.42s windup -> bolt hits wall -> 0.70s telegraph_rect + telegraph_laser -> delayed beam hit
    var wall_cast_from: ?Vec2 = null;
    var wall_aim: ?Vec2 = null;
    var wy: f32 = 4000;
    search_w: while (wy < 10000) : (wy += 100) {
        var wx: f32 = 4000;
        while (wx < 10000) : (wx += 100) {
            const cand = Vec2.init(wx, wy);
            const mid_w = Vec2.init(wx + 250, wy);
            const far = Vec2.init(wx + 750, wy);
            if (g.nav.walkable(cand) and !g.nav.walkable(mid_w) and g.nav.walkable(far)) {
                wall_cast_from = cand;
                wall_aim = far;
                break :search_w;
            }
        }
    }
    try c.std.testing.expect(wall_cast_from != null);
    g.teleport(g.player, wall_cast_from.?);
    g.teleport(enemy, wall_aim.?);
    hp_comp.hp = hp_comp.max;
    h.mp = 500;
    h.cast_lock = 0;
    g.tick();
    const pre_w_hp = hp_comp.hp;
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = wall_aim.? } });
    c.runSim(g, 0.75);
    // During wall charge telegraph, enemy on far side is not hit yet, and both telegraphs are active
    try c.std.testing.expectEqual(pre_w_hp, hp_comp.hp);
    var saw_rect = false;
    var saw_laser = false;
    var fq_w = g.w.query(&.{.fx});
    while (fq_w.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_rect) saw_rect = true;
        if (fr.get(.fx).kind == .telegraph_laser) saw_laser = true;
    }
    try c.std.testing.expect(saw_rect and saw_laser);
    c.runSim(g, 0.80);
    try c.std.testing.expect(hp_comp.hp < pre_w_hp);

    // 6. E wall vault lifts Zeri over terrain with arc_h > 1.5 and wall_contour
    h.cd[2] = 0;
    h.mp = 500;
    h.cast_lock = 0;
    g.teleport(g.player, wall_cast_from.?);
    g.tick();
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = wall_aim.? } });
    g.tick();
    try c.std.testing.expect(g.w.get(g.player, .mover).?.dash_arc_h > 1.5);
    c.runSim(g, 0.80);
    try c.std.testing.expect(c.posOf(g, g.player).dist(wall_cast_from.?) > 400.0);
}
