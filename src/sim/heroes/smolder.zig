//! Smolder (斯莫德) — 炽炎雏龙：龙族研习、超级灼热吐息、啊啾！、扑棱扑棱、妈呀呀呀！。
const c = @import("common.zig");
const std = c.std;
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

// Burn DoT slots (3 targets): dyn.ent[0..3], dyn.f[0..3] = timer, dyn.f[4..7] = dps
const max_burn_slots: usize = 3;
const f_e_t: usize = 8;
const f_e_fire_cd: usize = 9;

const u_q_rank: usize = 0;
const u_w_rank: usize = 1;
const u_e_rank: usize = 2;
const u_e_stacked: usize = 3;

const q_range: f32 = 600.0;
const q_splash_radius: f32 = 180.0;
const q_burn_dur: f32 = 3.0;
const e_dur: f32 = 1.25;
const e_range: f32 = 700.0;
const w_exp_radius: f32 = 240.0;
const r_back_offset: f32 = 400.0;
const r_length: f32 = 2600.0;
const r_half_width: f32 = 320.0;
const r_center_half_width: f32 = 120.0;

pub const def: data.HeroDef = .{
    .name = "斯莫德",
    .title = "炽炎雏龙",
    .role = "射手",
    .lore = "不断用龙息磨砺技艺的年幼皇室巨龙，每积累一层龙族研习便让烈焰愈发致命。",
    .passive = .{ "龙族研习", "技能命中敌方英雄或用Q击杀单位时永久获得层数，全面提升技能伤害并解锁Q进化。" },
    .base = .{
        .hp = 575,
        .mp = 300,
        .hp_regen = 3.0,
        .mp_regen = 8.5,
        .ad = 57,
        .armor = 26,
        .mr = 30,
        .attack_speed = 0.638,
        .ms = 330,
        .range = 550,
    },
    .per = .{
        .hp = 100,
        .mp = 40,
        .hp_regen = 0.5,
        .mp_regen = 0.7,
        .ad = 2.3,
        .armor = 4.7,
        .mr = 1.3,
        .as_pct = 0.02,
    },
    .projectile_speed = 1900,
    .visual_base = .pyre,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .berserkers, .trinity_force, .spear_shojin, .infinity_edge, .bloodthirster },
    .abilities = .{
        .{
            .name = "超级灼热吐息",
            .desc = "喷吐锁定火球；25层溅射范围伤害，125层分裂额外火球，225层附加真伤灼烧与6.5%+生命处决。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 5.5,
            .cd_per = 0.5,
            .mana = 25,
            .dmg = 20,
            .dmg_per = 15,
            .ad = 1.0,
            .dtype = .physical,
            .range = 600,
            .speed = 2000,
            .windup = 0.20,
            .recover = 0.08,
        },
        .{
            .name = "啊啾！",
            .desc = "喷出黏稠龙涕直线穿透并减速敌人，命中敌方英雄时额外引发范围爆炸。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 14,
            .cd_per = 1,
            .mana = 60,
            .dmg = 50,
            .dmg_per = 30,
            .ad = 0.25,
            .ap = 0.80,
            .dtype = .magic,
            .range = 1350,
            .radius = 75,
            .speed = 1500,
            .pierce = true,
            .cc = .slow,
            .cc_amt = 0.35,
            .cc_dur = 1.5,
            .windup = 0.25,
            .recover = 0.10,
        },
        .{
            .name = "扑棱，扑棱，扑棱",
            .desc = "振翅飞行1.25秒，获得无视单位碰撞与高额移速，并向范围内生命值最低的敌人倾泻无视阻挡的追踪火球。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 24,
            .cd_per = 1.5,
            .mana = 65,
            .dmg = 15,
            .dmg_per = 5,
            .ad = 0.12,
            .dtype = .physical,
            .range = 700,
            .ms_pct = 0.75,
            .buff_dur = 1.25,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "妈呀呀呀！",
            .desc = "召唤母龙沿宽阔矩形天降龙焰，治疗自身；中心强击区敌人承受更高伤害并被减速。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 120,
            .cd_per = 10,
            .mana = 100,
            .dmg = 200,
            .dmg_per = 100,
            .ad = 1.10,
            .ap = 1.0,
            .dtype = .magic,
            .range = 2200,
            .radius = 320,
            .windup = 0.40,
            .recover = 0.15,
        },
    },
};

fn qBaseDamage(h: *const comp.Hero, st: data.Stats) f32 {
    const rank = c.dynConst(h).u[u_q_rank];
    const base = 20.0 + 15.0 * @as(f32, @floatFromInt(rank -| 1)) + 1.0 * st.ad;
    const stack_bonus = 0.40 * @as(f32, @floatFromInt(c.dynConst(h).perm_u));
    return (base + stack_bonus) * (1.0 + 0.75 * st.crit);
}

fn executeThreshold(stacks: u16) f32 {
    if (stacks < 225) return 0;
    return @min(0.15, 0.065 + 0.00025 * @as(f32, @floatFromInt(stacks - 225)));
}

fn addBurnTarget(h: *comp.Hero, dst: Entity, dps: f32) void {
    const d = c.dyn(h);
    var slot: usize = 0;
    var oldest_t: f32 = 999.0;
    for (0..max_burn_slots) |i| {
        if (d.ent[i].eql(dst)) {
            d.f[i] = q_burn_dur;
            d.f[4 + i] = dps;
            return;
        }
        if (d.f[i] <= 0 or d.ent[i].isNone()) {
            d.ent[i] = dst;
            d.f[i] = q_burn_dur;
            d.f[4 + i] = dps;
            return;
        }
        if (d.f[i] < oldest_t) {
            oldest_t = d.f[i];
            slot = i;
        }
    }
    d.ent[slot] = dst;
    d.f[slot] = q_burn_dur;
    d.f[4 + slot] = dps;
}

fn pickQTarget(g: *Game, src: Entity, cursor: Vec2) Entity {
    const u = g.w.get(src, .unit) orelse return .none;
    const p = c.posOf(g, src);
    var best: Entity = .none;
    var best_cursor_d: f32 = 250.0;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const eu = r.get(.unit);
        if (eu.kind.structure() or !g.targetable(r.e, u.team)) continue;
        if (c.kits.realmIsolated(g, src, r.e)) continue;
        const ep = r.get(.pos).p;
        if (ep.dist(p) - eu.radius > q_range) continue;
        const cd = ep.dist(cursor);
        if (cd < best_cursor_d) {
            best_cursor_d = cd;
            best = r.e;
        }
    }
    if (!best.isNone()) return best;
    return c.nearestEnemy(g, src, p, q_range);
}

fn lowestHpEnemy(g: *Game, src: Entity, center: Vec2, range: f32) Entity {
    const u = g.w.get(src, .unit) orelse return .none;
    var best: Entity = .none;
    var best_hp: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const eu = r.get(.unit);
        if (eu.kind.structure() or !g.targetable(r.e, u.team)) continue;
        if (c.kits.realmIsolated(g, src, r.e)) continue;
        if (r.get(.pos).p.dist(center) - eu.radius > range) continue;
        const hp = r.get(.health).hp;
        if (hp < best_hp) {
            best_hp = hp;
            best = r.e;
        }
    }
    return best;
}

fn fireEBolt(g: *Game, src: Entity, h: *comp.Hero) void {
    const u = g.w.get(src, .unit) orelse return;
    const p = c.posOf(g, src);
    const tgt = lowestHpEnemy(g, src, p, e_range);
    if (tgt.isNone()) return;
    const st = g.w.get(src, .stats).?.*;
    const rank = c.dynConst(h).u[u_e_rank];
    const dmg = 15.0 + 5.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.12 * st.ad + 0.12 * @as(f32, @floatFromInt(c.dynConst(h).perm_u));
    _ = c.projectile.spawnHoming(g, .{
        .src = src,
        .team = u.team,
        .start = p,
        .target = tgt,
        .speed = 1800,
        .dmg = dmg,
        .dtype = .physical,
        .flags = .{ .ability = true, .proc = true },
        .ability = null,
        .color = data.hero(h.kind).color,
        .size = 24,
        .blockable = false,
        .reflectable = false,
    });
}

pub fn ghost(h: *const comp.Hero) bool {
    return c.dynConst(h).f[f_e_t] > 0;
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const st = g.w.get(e, .stats).?.*;

    // E rapid fireballs during flight
    if (d.f[f_e_t] > 0) {
        d.f[f_e_t] = @max(0, d.f[f_e_t] - c.dt);
        d.f[f_e_fire_cd] -= c.dt;
        if (d.f[f_e_fire_cd] <= 0) {
            const bolts: f32 = 5.0 + @as(f32, @floatFromInt(d.u[u_e_rank])) + @floor(st.crit * 4.0);
            d.f[f_e_fire_cd] = e_dur / bolts;
            fireEBolt(g, e, h);
        }
    }

    // 225-stack true-damage burn DoT + execute check
    const stacks = d.perm_u;
    const exec_frac = executeThreshold(stacks);
    for (0..max_burn_slots) |i| {
        if (d.f[i] <= 0 or d.ent[i].isNone()) continue;
        const tgt = d.ent[i];
        if (g.aliveUnit(tgt) == null) {
            d.f[i] = 0;
            d.ent[i] = .none;
            continue;
        }
        d.f[i] = @max(0, d.f[i] - c.dt);
        g.hit(.{
            .src = e,
            .dst = tgt,
            .amount = d.f[4 + i] * c.dt,
            .dtype = .true_damage,
            .flags = .{ .basic = true, .ability = true, .proc = true },
            .style = .bolt_magic,
        });
        if (exec_frac > 0) {
            if (g.w.get(tgt, .health)) |thp| {
                const tu = g.w.get(tgt, .unit).?;
                if (!tu.kind.structure() and thp.hp > 0 and thp.hp <= thp.max * exec_frac) {
                    g.hit(.{
                        .src = e,
                        .dst = tgt,
                        .amount = thp.hp + 50.0,
                        .dtype = .true_damage,
                        .flags = .{ .basic = true, .ability = true, .proc = true },
                        .style = .ult_burst,
                    });
                    d.f[i] = 0;
                    d.ent[i] = .none;
                }
            }
        }
        if (d.f[i] <= 0) d.ent[i] = .none;
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const a = ctx.spell.def;
    const u = g.w.get(e, .unit) orelse return;
    const p = c.posOf(g, e);
    const stacks = d.perm_u;

    switch (ctx.slot) {
        0 => {
            d.u[u_q_rank] = ctx.spell.rank;
            const q_dmg = qBaseDamage(h, ctx.stats);
            const tgt = pickQTarget(g, e, ctx.cursor);
            if (!tgt.isNone()) {
                _ = c.projectile.spawnHoming(g, .{
                    .src = e,
                    .team = u.team,
                    .start = p,
                    .target = tgt,
                    .speed = a.speed,
                    .dmg = q_dmg,
                    .dtype = .physical,
                    .flags = .{ .basic = true, .ability = true },
                    .ability = null,
                    .color = a.color,
                    .size = 34,
                });
            } else {
                const dir = c.dirTo(p, ctx.cursor);
                _ = c.projectile.spawnLinear(g, .{
                    .src = e,
                    .team = u.team,
                    .start = p.add(dir.mul(u.radius)),
                    .dir = dir,
                    .speed = a.speed,
                    .range = a.range,
                    .width = 60,
                    .dmg = q_dmg,
                    .dtype = .physical,
                    .flags = .{ .basic = true, .ability = true },
                    .ability = null,
                    .color = a.color,
                    .size = 34,
                });
            }
        },
        1 => {
            d.u[u_w_rank] = ctx.spell.rank;
            const dir = c.dirTo(p, ctx.cursor);
            const w_dmg = ctx.dmg + 0.55 * @as(f32, @floatFromInt(stacks));
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = u.team,
                .start = p.add(dir.mul(u.radius)),
                .dir = dir,
                .speed = a.speed,
                .range = a.range,
                .width = a.radius,
                .dmg = w_dmg,
                .dtype = .magic,
                .flags = .{ .ability = true },
                .pierce = true,
                .ability = a,
                .color = a.color,
                .size = 42,
            });
        },
        2 => {
            d.f[f_e_t] = e_dur;
            d.f[f_e_fire_cd] = 0;
            d.u[u_e_rank] = ctx.spell.rank;
            d.u[u_e_stacked] = 0;
            if (g.w.get(e, .buffs)) |b| {
                b.add(.{ .kind = .ms, .value = a.ms_pct, .time = e_dur, .src = e });
            }
        },
        3 => {
            const dir = c.dirTo(p, ctx.cursor);
            const perp = Vec2.init(-dir.y, dir.x);
            const origin = p.sub(dir.mul(r_back_offset));
            const heal_amt = 100.0 + 35.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + 0.50 * ctx.stats.ad + 0.75 * ctx.stats.ap;
            _ = c.effect.healUnit(g, e, e, heal_amt);

            const r_dmg = ctx.dmg + 0.50 * @as(f32, @floatFromInt(stacks));
            const targets = c.effect.queryRect(g, e, u.team, origin, dir.angle(), r_length, r_half_width, .{});
            for (targets.slice()) |dst| {
                const du = g.w.get(dst, .unit) orelse continue;
                const dp = c.posOf(g, dst);
                const in_center = @abs(dp.sub(origin).dot(perp)) <= r_center_half_width + du.radius;
                const final_dmg = if (in_center) r_dmg * 1.5 else r_dmg;
                g.hit(.{
                    .src = e,
                    .dst = dst,
                    .amount = final_dmg,
                    .dtype = .magic,
                    .flags = .{ .ability = true, .proc = true },
                    .style = .ult_burst,
                });
                if (in_center) _ = c.effect.applyCc(g, e, dst, .slow, 2.0, 0.40);
                if (du.kind == .hero) d.perm_u +|= 1;
            }
            g.emit(.{ .area = .{ .p = p.add(dir.mul(700)), .dir = dir.angle(), .radius = r_half_width, .a = a, .src = e } });
        },
        else => {},
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    const d = c.dyn(h);
    const su = g.w.get(src, .unit) orelse return;
    const st = g.w.get(src, .stats).?.*;

    // Q (basic + ability)
    if (flags.basic and flags.ability) {
        const stacks = d.perm_u;
        if (g.w.get(dst, .health)) |thp| {
            if (thp.hp <= 0) d.perm_u +|= 1;
        }

        if (!flags.proc) {
            if (dealt > 0 and tu.kind == .hero) d.perm_u +|= 1;
            const dst_pos = c.posOf(g, dst);
            const q_dmg = qBaseDamage(h, st);

            // 25+ stacks: AoE splash around target
            if (stacks >= 25) {
                const splash = c.effect.queryCircle(g, src, su.team, dst_pos, q_splash_radius, .{ .exclude = dst });
                for (splash.slice()) |other| {
                    g.hit(.{
                        .src = src,
                        .dst = other,
                        .amount = q_dmg,
                        .dtype = .physical,
                        .flags = .{ .basic = true, .ability = true, .proc = true },
                        .style = .bolt_magic,
                    });
                    if (g.w.get(other, .unit)) |ou| if (ou.kind == .hero) {
                        d.perm_u +|= 1;
                    };
                }
            }

            // 125+ stacks: extra fireballs behind target
            if (stacks >= 125) {
                const base_dir = c.dirTo(c.posOf(g, src), dst_pos);
                const count: usize = @min(4, 1 + @as(usize, stacks / 125));
                const spread: f32 = 0.28;
                const start_p = dst_pos.add(base_dir.mul(tu.radius + 16.0));
                for (0..count) |i| {
                    const offset = (@as(f32, @floatFromInt(i)) - @as(f32, @floatFromInt(count - 1)) * 0.5) * spread;
                    const dir = Vec2.fromAngle(base_dir.angle() + offset);
                    _ = c.projectile.spawnLinear(g, .{
                        .src = src,
                        .team = su.team,
                        .start = start_p,
                        .dir = dir,
                        .speed = 1800,
                        .range = 420,
                        .width = 65,
                        .dmg = q_dmg * 0.75,
                        .dtype = .physical,
                        .flags = .{ .basic = true, .ability = true, .proc = true },
                        .pierce = true,
                        .ability = null,
                        .color = data.hero(h.kind).color,
                        .size = 28,
                    });
                }
            }

            // 225+ stacks: true damage + burn DoT + 6.5%+ execute
            if (stacks >= 225) {
                const true_amt = q_dmg * 0.35 + @as(f32, @floatFromInt(stacks)) * 0.15;
                g.hit(.{
                    .src = src,
                    .dst = dst,
                    .amount = true_amt,
                    .dtype = .true_damage,
                    .flags = .{ .basic = true, .ability = true, .proc = true },
                    .style = .bolt_magic,
                });
                if (g.w.get(dst, .health)) |thp| {
                    const burn_total = (0.04 + 0.0002 * @as(f32, @floatFromInt(stacks))) * thp.max;
                    addBurnTarget(h, dst, burn_total / q_burn_dur);
                }
            }
        }

        // Execute threshold check on primary and splash Q hits
        if (stacks >= 225 and !tu.kind.structure()) {
            if (g.w.get(dst, .health)) |thp| {
                const exec_frac = executeThreshold(stacks);
                if (thp.hp > 0 and thp.hp <= thp.max * exec_frac) {
                    g.hit(.{
                        .src = src,
                        .dst = dst,
                        .amount = thp.hp + 50.0,
                        .dtype = .true_damage,
                        .flags = .{ .basic = true, .ability = true, .proc = true },
                        .style = .ult_burst,
                    });
                }
            }
        }
        return;
    }

    // W glob hero impact -> stack + extra AoE explosion
    if (!flags.basic and flags.ability and !flags.proc) {
        if (tu.kind == .hero) {
            d.perm_u +|= 1;
            const rank = d.u[u_w_rank];
            const exp_dmg = 50.0 + 25.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.65 * st.ad + 0.80 * st.ap + 0.55 * @as(f32, @floatFromInt(d.perm_u));
            const dst_pos = c.posOf(g, dst);
            const list = c.effect.queryCircle(g, src, su.team, dst_pos, w_exp_radius, .{});
            for (list.slice()) |other| {
                g.hit(.{
                    .src = src,
                    .dst = other,
                    .amount = exp_dmg,
                    .dtype = .magic,
                    .flags = .{ .ability = true, .proc = true },
                    .style = .zone_magic,
                });
                _ = c.effect.applyCc(g, src, other, .slow, 1.5, 0.35);
            }
        }
        return;
    }

    // E rapid fireball hero hit -> once per cast stack
    if (!flags.basic and flags.ability and flags.proc) {
        if (dealt > 0 and tu.kind == .hero and d.f[f_e_t] > 0 and d.u[u_e_stacked] == 0) {
            d.u[u_e_stacked] = 1;
            d.perm_u +|= 1;
        }
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    _ = h;
    _ = st;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        0 => if (dist <= q_range * 0.95) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
            return true;
        },
        1 => if (dist <= a.range * 0.90) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp.add(vel.mul(0.25)) } });
            return true;
        },
        2 => if (dist <= e_range * 0.90 and (ehp.hp < ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.75)) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = p } });
            return true;
        },
        3 => if (dist <= 1600 and (ehp.hp < ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.85)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp.add(vel.mul(0.2)) } });
            return true;
        },
        else => {},
    }
    return false;
}

test "smolder dragon practice stacks, Q evolutions, W glob explosion, E flight, and R barrage" {
    if (comptime !@hasField(data.HeroKind, "smolder")) return;
    const g = try c.testDuel(@field(data.HeroKind, "smolder"));
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6850, .y = 7000 });
    g.tick();

    const foe_hp0 = g.w.get(foe, .health).?.hp;
    const sh = g.w.get(p, .hero).?;

    // Q hits hero and grants Dragon Practice stack
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6850, .y = 7000 } } });
    c.runSim(g, 0.8);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp0);
    try std.testing.expect(sh.kit.dyn.perm_u >= 1);

    // W slows & explodes on hero hit
    const m = g.spawnMinion(.melee, 1, 1, .{ .x = 6950, .y = 7050 }, false);
    const m_hp0 = g.w.get(m, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6850, .y = 7000 } } });
    c.runSim(g, 0.8);
    try std.testing.expect(g.w.get(m, .health).?.hp < m_hp0);

    // 225+ stacks Q burn + execute below 6.5%+ HP
    sh.kit.dyn.perm_u = 225;
    sh.cd[0] = 0;
    const fhp = g.w.get(foe, .health).?;
    fhp.hp = fhp.max * 0.05;
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6850, .y = 7000 } } });
    c.runSim(g, 0.8);
    try std.testing.expect(!g.w.get(foe, .unit).?.alive);

    // E flight + rapid homing fireballs onto lowest-HP enemy
    const m2 = g.spawnMinion(.melee, 1, 1, .{ .x = 6700, .y = 7000 }, false);
    const m2_hp0 = g.w.get(m2, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 1.4);
    if (g.w.get(m2, .health)) |hp2| try std.testing.expect(hp2.hp < m2_hp0);

    // R heals Smolder and hits enemies in wide rectangle
    const php = g.w.get(p, .health).?;
    php.hp = php.max * 0.5;
    const p_hp_before = php.hp;
    const m3 = g.spawnMinion(.melee, 1, 1, .{ .x = 7100, .y = 7000 }, false);
    const m3_hp0 = g.w.get(m3, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 7100, .y = 7000 } } });
    c.runSim(g, 0.8);
    try std.testing.expect(g.w.get(p, .health).?.hp > p_hp_before);
    if (g.w.get(m3, .health)) |hp3| try std.testing.expect(hp3.hp < m3_hp0);
}
