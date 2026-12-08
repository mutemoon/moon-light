//! Vex — The Gloomist (薇古丝). Clean-room implementation from docs/wiki/vex.md.
const c = @import("common.zig");
const style = @import("../../style.zig");
const std = c.std;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

const gloom_dur: f32 = 6.0;
const q_slow_speed: f32 = 600.0;
const q_fast_speed: f32 = 2200.0;
const q_accel_dist: f32 = 500.0;
const w_radius: f32 = 475.0;
const e_delay: f32 = 0.50;
const e_radius: f32 = 225.0;
const r_missile_speed: f32 = 1600.0;
const r_missile_width: f32 = 65.0;
const r_recast_win: f32 = 4.0;
const r_dash_speed: f32 = 2400.0;
const r_takedown_win: f32 = 6.0;
const doom_fear_dur: f32 = 1.0;
const doom_knockup_dur: f32 = 0.15;
const gloom_mark_val: f32 = 10.0;
const r_mark_val: f32 = 40.0;

pub const def: c.data.HeroDef = .{
    .name = "薇古丝",
    .title = "愁云使者",
    .role = "法师",
    .lore = "对热闹与激情厌倦透顶的约德尔法师，操控名为【暗影】的实体痛击一切冲向她的人。",
    .passive = .{
        "沮丧与晦暗",
        "周期性获得【沮丧】强化下一次基础技能，击飞并恐惧敌人；技能E与附近位移的敌人会被标记【晦暗】，普攻或Q/W可引爆造成额外魔法伤害并返还25%沮丧冷却。",
    },
    .base = .{
        .hp = 590,
        .mp = 490,
        .hp_regen = 6.5,
        .mp_regen = 8.0,
        .ad = 54,
        .armor = 23,
        .mr = 28,
        .attack_speed = 0.669,
        .ms = 335,
        .range = 550,
    },
    .per = .{
        .hp = 104,
        .mp = 26,
        .hp_regen = 0.6,
        .mp_regen = 0.8,
        .ad = 2.8,
        .armor = 4.4,
        .mr = 1.3,
        .as_pct = 0.015,
    },
    .projectile_speed = 1600,
    .visual_base = .soot,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .zhonyas, .rabadons, .void_staff },
    .abilities = .{
        .{
            .name = "迷雾之风",
            .desc = "向前方发射迷雾冲击波造成魔法伤害，飞行 500 单位后大幅加速。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 8,
            .cd_per = 1,
            .mana = 45,
            .dmg = 70,
            .dmg_per = 45,
            .ap = 0.70,
            .dtype = .magic,
            .range = 1200,
            .radius = 65,
            .speed = q_slow_speed,
            .pierce = true,
            .windup = 0.20,
            .recover = 0.10,
        },
        .{
            .name = "个人空间",
            .desc = "发出惊叫获得护盾，并对周围 475 范围内敌人造成魔法伤害。",
            .kind = .special,
            .style = .buff_shield,
            .cd = 16,
            .cd_per = 1,
            .mana = 75,
            .dmg = 80,
            .dmg_per = 40,
            .ap = 0.30,
            .dtype = .magic,
            .range = w_radius,
            .radius = w_radius,
            .shield = 50,
            .shield_per = 25,
            .windup = 0.15,
            .recover = 0.10,
        },
        .{
            .name = "阴森之暗",
            .desc = "向目标位置投掷暗影，落地后造成魔法伤害、减速并标记【晦暗】。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 13,
            .mana = 70,
            .dmg = 50,
            .dmg_per = 20,
            .ap = 0.40,
            .dtype = .magic,
            .range = 800,
            .radius = e_radius,
            .windup = 0.25,
            .recover = 0.10,
        },
        .{
            .name = "暗影冲刺",
            .desc = "发射暗影标记命中的首位敌方英雄，可再次施放冲刺至目标处造成处决魔法伤害；参与击杀后刷新冷却。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 140,
            .cd_per = 20,
            .mana = 100,
            .dmg = 75,
            .dmg_per = 50,
            .ap = 0.20,
            .dtype = .magic,
            .range = 2000,
            .radius = r_missile_width,
            .speed = r_missile_speed,
            .windup = 0.25,
            .recover = 0.10,
        },
    },
};

// DynState layout:
// f[0]:      Doom cooldown timer (<= 0 means Doom ready)
// f[1]:      E pending explosion timer
// ent[0..2]: Gloom-marked targets (up to 3)
// f[2], f[3], f[6]: Gloom remaining durations for ent[0..2]
// ent[3]:    R-marked / takedown-tracked enemy hero
// f[4]:      R1 missile remaining range
// f[5]:      R takedown-reset window remaining
// f[7]:      dash-Gloom reapply cooldown
// u[0]:      1 if active Q bolt is Doom-empowered
// u[1]:      1 if pending E zone is Doom-empowered
// u[2]:      1 while R1 missile is in flight
// u[3]:      rank of pending E cast
// u[4]:      1 while R2 dash is in progress
// u[5]:      rank of active R cast
// u[6]:      1 + active windup slot (telegraph once per cast)
// pt[0]:     pending E center
// pt[1..2]:  R1 missile current pos & dir

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    const sp = c.spellbook.resolveSlot(h, slot);
    const r: f32 = @floatFromInt(sp.rank -| 1);
    return switch (slot) {
        0 => 45.0 + 5.0 * r,
        2 => 70.0 + 10.0 * r,
        else => sp.def.mana,
    };
}

pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    _ = cursor;
    if (slot != 3) return false;
    const d = c.dyn(h);
    if (!d.recast.active()) return false;
    const tgt = d.ent[3];
    if (tgt.isNone() or g.aliveUnit(tgt) == null) return false;

    const pos = c.posOf(g, e);
    const tp = c.posOf(g, tgt);
    killSlotProj(g, e, 3);
    _ = c.effect.dashUnit(g, e, .{
        .cursor = tp,
        .range = tp.dist(pos) + 120.0,
        .speed = r_dash_speed,
        .slot = 255,
        .wall_mode = .free,
        .hide_body = true,
    });
    g.emit(.{ .release = .{ .src = e, .slot = 3, .p = pos, .dir = tp.sub(pos).angle(), .a = &def.abilities[3], .variant = 2 } });
    d.u[4] = 1;
    d.f[5] = r_takedown_win;
    d.recast.reset();
    return true;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const dir = c.dirTo(pos, ctx.cursor);

    switch (ctx.slot) {
        0 => {
            const u = g.w.get(e, .unit) orelse return;
            d.u[0] = if (consumeDoom(h)) 1 else 0;
            const start = pos.add(dir.mul(u.radius));
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = u.team,
                .start = start,
                .dir = dir,
                .speed = q_slow_speed,
                .range = ctx.spell.def.range,
                .width = ctx.spell.def.radius,
                .dmg = ctx.dmg,
                .dtype = .magic,
                .pierce = true,
                .ability = &def.abilities[0],
            });
        },
        1 => {
            const r_f: f32 = @floatFromInt(ctx.spell.rank -| 1);
            const shield_amt = 50.0 + 25.0 * r_f + 0.75 * ctx.stats.ap;
            c.effect.shieldUnit(g, e, shield_amt, 2.5);
            const doom = consumeDoom(h);
            g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = w_radius, .a = &def.abilities[1], .src = e } });
            const targets = c.effect.queryCircle(g, e, c.teamOf(g, e), pos, w_radius, .{});
            for (targets.slice()) |dst| {
                if (c.kits.realmIsolated(g, e, dst)) continue;
                g.hit(.{ .src = e, .dst = dst, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .buff_shield });
                if (doom) applyDoomCc(g, e, pos, dst);
                tryDetonateGloom(g, e, h, ctx.stats, dst);
            }
        },
        2 => {
            const u = g.w.get(e, .unit) orelse return;
            const dist = @min(pos.dist(ctx.cursor), ctx.spell.def.range);
            const ep = pos.add(dir.mul(dist));
            d.pt[0] = ep;
            d.f[1] = e_delay;
            d.u[1] = if (consumeDoom(h)) 1 else 0;
            d.u[3] = ctx.spell.rank;
            g.fields.clearSlot(g, e, 2);
            if (g.fields.spawnGroundZone(e, u.team, ep, e_radius, e_delay, 0, 0, .magic)) |fi| {
                g.fields.list[fi].slot = 2;
                g.fields.list[fi].charge_dur = e_delay;
                g.fields.list[fi].dir = dir.angle();
            }
            if (dist > 30.0) {
                _ = c.projectile.spawnLinear(g, .{
                    .src = e,
                    .team = u.team,
                    .start = pos.add(dir.mul(u.radius)),
                    .dir = dir,
                    .speed = dist / e_delay,
                    .range = dist,
                    .width = 30.0,
                    .dmg = 0,
                    .dtype = .magic,
                    .flags = .{},
                    .blockable = false,
                    .reflectable = false,
                    .no_collide = true,
                    .ability = &def.abilities[2],
                    .vfx_slot = 2,
                });
            }
        },
        3 => {
            const u = g.w.get(e, .unit) orelse return;
            const r_rank = @max(1, ctx.spell.rank);
            const r_range = 2000.0 + 500.0 * @as(f32, @floatFromInt(r_rank - 1));
            if (!d.ent[3].isNone()) clearMarkBuff(g, e, d.ent[3], r_mark_val);
            killSlotProj(g, e, 3);
            const start = pos.add(dir.mul(u.radius));
            d.pt[1] = start;
            d.pt[2] = dir;
            d.f[4] = r_range;
            d.u[2] = 1;
            d.u[4] = 0;
            d.u[5] = r_rank;
            d.ent[3] = .none;
            d.f[5] = 0;
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = u.team,
                .start = start,
                .dir = dir,
                .speed = r_missile_speed,
                .range = r_range,
                .width = r_missile_width,
                .dmg = 0,
                .dtype = .magic,
                .flags = .{},
                .blockable = false,
                .reflectable = false,
                .no_collide = true,
                .ability = &def.abilities[3],
                .vfx_slot = 3,
            });
        },
        else => {},
    }
}

pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const st = g.w.get(e, .stats).?.*;
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);

    // Emit windup telegraphs once per ability cast
    if (h.cast.slot < 4 and h.cast.t > 0) {
        if (d.u[6] != h.cast.slot + 1) {
            d.u[6] = h.cast.slot + 1;
            const ab = &def.abilities[h.cast.slot];
            const dir = c.dirTo(pos, h.cast.at);
            const rad: f32 = if (g.w.get(e, .unit)) |uu| uu.radius else 0;
            const start = pos.add(dir.mul(rad));
            switch (h.cast.slot) {
                0 => g.fx(start, .{
                    .kind = .telegraph_rect,
                    .dur = h.cast.t + c.dt,
                    .radius = ab.range,
                    .width = ab.radius,
                    .dir = dir.angle(),
                    .to = start.add(dir.mul(ab.range)),
                    .team = team,
                    .color = style.vfx_pal.violet,
                }),
                1 => g.fx(pos, .{
                    .kind = .telegraph_ring,
                    .dur = h.cast.t + c.dt,
                    .radius = w_radius,
                    .team = team,
                    .color = style.vfx_pal.aqua,
                }),
                2 => {
                    const dist = @min(pos.dist(h.cast.at), ab.range);
                    const ep = pos.add(dir.mul(dist));
                    g.fx(ep, .{
                        .kind = .telegraph_ring,
                        .dur = h.cast.t + e_delay + c.dt,
                        .radius = e_radius,
                        .team = team,
                        .color = style.vfx_pal.violet,
                    });
                },
                3 => {
                    const r_rank = @max(1, h.rank[3]);
                    const r_range = 2000.0 + 500.0 * @as(f32, @floatFromInt(r_rank - 1));
                    g.fx(start, .{
                        .kind = .telegraph_rect,
                        .dur = h.cast.t + c.dt,
                        .radius = r_range,
                        .width = r_missile_width,
                        .dir = dir.angle(),
                        .to = start.add(dir.mul(r_range)),
                        .team = team,
                        .color = style.vfx_pal.magenta,
                    });
                },
                else => {},
            }
        }
    } else {
        d.u[6] = 0;
    }

    // Tick Doom cooldown, E delay, Gloom marks, dash-Gloom ICD, and R takedown window
    if (d.f[0] > 0) d.f[0] = @max(0.0, d.f[0] - c.dt);
    if (d.f[7] > 0) d.f[7] = @max(0.0, d.f[7] - c.dt);
    if (d.f[5] > 0) {
        d.f[5] -= c.dt;
        if (d.f[5] <= 0) {
            d.f[5] = 0;
            if (!d.recast.active() and d.u[4] == 0) {
                if (!d.ent[3].isNone()) clearMarkBuff(g, e, d.ent[3], r_mark_val);
                d.ent[3] = .none;
            }
        }
    }
    if (d.recast.tick(c.dt)) |_| {
        if (d.u[4] == 0 and d.f[5] <= 0) {
            if (!d.ent[3].isNone()) clearMarkBuff(g, e, d.ent[3], r_mark_val);
            d.ent[3] = .none;
        }
    }

    inline for (.{ 0, 1, 2 }) |i| {
        const tf = gloomTimerPtr(d, i);
        if (tf.* > 0) {
            tf.* -= c.dt;
            if (tf.* <= 0) {
                tf.* = 0;
                if (!d.ent[i].isNone()) clearMarkBuff(g, e, d.ent[i], gloom_mark_val);
                d.ent[i] = .none;
            }
        }
    }

    // Apply Gloom to nearby dashing enemy heroes
    if (d.f[7] <= 0) {
        for (g.heroes[1 - team]) |fe| {
            if (!g.aimable(fe, team)) continue;
            if (c.posOf(g, fe).dist(pos) > 1000.0) continue;
            if (g.w.get(fe, .mover)) |fm| if (fm.dash_t > 0) {
                addGloomMark(g, e, d, fe);
                d.f[7] = 1.5;
            };
        }
    }

    // Accelerate Q projectile after 500 units and switch to fast comet VFX variant
    var has_q_proj = false;
    var pq = g.w.query(&.{.proj});
    while (pq.next()) |r| {
        const p = r.get(.proj);
        if (p.src.eql(e) and p.ability == &def.abilities[0]) {
            has_q_proj = true;
            if (p.max_range - p.left >= q_accel_dist) {
                p.speed = q_fast_speed;
                p.vfx_variant = 1;
            }
        }
    }
    if (!has_q_proj) d.u[0] = 0;

    // Resolve delayed E explosion
    if (d.f[1] > 0) {
        d.f[1] -= c.dt;
        if (d.f[1] <= 0) {
            d.f[1] = 0;
            g.fields.clearSlot(g, e, 2);
            resolveE(g, e, h, st);
        }
    }

    // Step R1 missile (passes through minions, hits first enemy hero)
    if (d.u[2] == 1) stepR1Missile(g, e, h, st, team);

    // Resolve R2 dash impact on arrival
    if (d.u[4] == 1) {
        const m = g.w.get(e, .mover);
        const tgt = d.ent[3];
        const arrived = if (m) |mv| mv.dash_t <= 0 else true;
        const close = !tgt.isNone() and g.aliveUnit(tgt) != null and c.posOf(g, e).dist(c.posOf(g, tgt)) <= 120.0;
        if (arrived or close) {
            d.u[4] = 0;
            if (m) |mv| mv.dash_t = 0;
            if (!tgt.isNone()) clearMarkBuff(g, e, tgt, r_mark_val);
            if (!tgt.isNone() and g.aliveUnit(tgt) != null) {
                const r_rank = @max(1, d.u[5]);
                const r2_dmg = 150.0 + 100.0 * @as(f32, @floatFromInt(r_rank - 1)) + 0.50 * st.ap;
                g.hit(.{ .src = e, .dst = tgt, .amount = r2_dmg, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .ult_burst });
                g.emit(.{ .area = .{ .p = c.posOf(g, tgt), .dir = 0, .radius = 220, .a = &def.abilities[3], .src = e, .variant = 2 } });
            }
        }
    }
}

pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    _ = dealt;
    if (tu.kind.structure() or flags.proc) return;
    const st = g.w.get(src, .stats).?.*;
    const d = c.dyn(h);

    if (flags.basic) {
        tryDetonateGloom(g, src, h, st, dst);
        return;
    }
    if (flags.ability) {
        // Non-proc ability hit comes from Q bolt
        if (d.u[0] == 1) applyDoomCc(g, src, c.posOf(g, src), dst);
        tryDetonateGloom(g, src, h, st, dst);
    }
}

pub fn onHeroTakedown(g: *c.Game, killer: c.Entity, victim: c.Entity) void {
    const h = g.w.get(killer, .hero) orelse return;
    const d = c.dyn(h);
    if (!d.ent[3].isNone() and d.ent[3].eql(victim) and (d.recast.active() or d.f[5] > 0 or d.u[4] == 1)) {
        clearMarkBuff(g, killer, victim, r_mark_val);
        h.cd[3] = 0;
        d.recast.reset();
        d.ent[3] = .none;
        d.f[5] = 0;
        d.u[4] = 0;
    }
}

pub fn onDeath(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    g.fields.clearSlot(g, e, 2);
    killSlotProj(g, e, 2);
    killSlotProj(g, e, 3);
    if (!d.ent[3].isNone()) clearMarkBuff(g, e, d.ent[3], r_mark_val);
    d.u[2] = 0;
    d.u[4] = 0;
    d.u[6] = 0;
    d.f[1] = 0;
    d.f[4] = 0;
    d.f[5] = 0;
    d.ent[3] = .none;
    d.recast.reset();
}

pub fn aiCombo(g: *c.Game, e: c.Entity, h: *c.comp.Hero, st: *c.data.Stats, p: c.Vec2, slot: u8, a: *const c.data.Ability, tp: c.Vec2, vel: c.Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    _ = st;
    _ = p;
    const d = c.dynConst(h);
    switch (slot) {
        1 => if (dist <= w_radius * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp } });
            return true;
        },
        2 => if (dist <= a.range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp.add(vel.mul(0.20)) } });
            return true;
        },
        0 => if (dist <= a.range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.20)) } });
            return true;
        },
        3 => {
            if (d.recast.active() and !d.ent[3].isNone() and g.aliveUnit(d.ent[3]) != null) {
                if (ehp.hp < ehp.max * 0.75) {
                    g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
                    return true;
                }
                return false;
            }
            const r_rank = @max(1, h.rank[3]);
            const r_range = 2000.0 + 500.0 * @as(f32, @floatFromInt(r_rank - 1));
            if (dist <= r_range * 0.85 and ehp.hp < ehp.max * 0.75) {
                g.command(e, .{ .cast = .{ .slot = 3, .at = tp.add(vel.mul(0.15)) } });
                return true;
            }
        },
        else => {},
    }
    return false;
}

// ----------------------------------------------------------------- helpers

fn doomCooldown(level: u8) f32 {
    if (level >= 16) return 16.0;
    if (level >= 11) return 19.0;
    if (level >= 6) return 22.0;
    return 25.0;
}

fn consumeDoom(h: *c.comp.Hero) bool {
    const d = c.dyn(h);
    if (d.f[0] > 0) return false;
    d.f[0] = doomCooldown(h.level);
    return true;
}

fn applyDoomCc(g: *Game, src: Entity, origin: Vec2, dst: Entity) void {
    _ = c.effect.applyCc(g, src, dst, .knockup, doom_knockup_dur, 0);
    _ = c.effect.applyCc(g, src, dst, .fear, doom_fear_dur, 0);
    c.effect.displaceUnit(g, dst, origin, 50.0);
}

fn gloomTimerPtr(d: *c.kits.DynState, idx: usize) *f32 {
    return switch (idx) {
        0 => &d.f[2],
        1 => &d.f[3],
        else => &d.f[6],
    };
}

fn setMarkBuff(g: *Game, src: Entity, dst: Entity, val: f32, dur: f32) void {
    clearMarkBuff(g, src, dst, val);
    const bf = g.w.get(dst, .buffs) orelse return;
    bf.add(.{ .kind = .stats, .value = val, .time = dur, .src = src });
}

fn clearMarkBuff(g: *Game, src: Entity, dst: Entity, val: f32) void {
    if (dst.isNone()) return;
    const bf = g.w.get(dst, .buffs) orelse return;
    var changed = false;
    for (&bf.list) |*bx| {
        if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - val) < 0.02) {
            bx.* = .{};
            changed = true;
        }
    }
    if (changed) bf.settle();
}

fn hasMarkBuff(g: *Game, src: Entity, dst: Entity, val: f32) bool {
    const bf = g.w.get(dst, .buffs) orelse return false;
    for (bf.list) |bx| {
        if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - val) < 0.02) return true;
    }
    return false;
}

fn killSlotProj(g: *Game, src: Entity, slot: u8) void {
    var pq = g.w.query(&.{.proj});
    while (pq.next()) |r| {
        const p = r.get(.proj);
        if (p.src.eql(src) and p.vfx_slot == slot) g.w.kill(r.e);
    }
}

fn addGloomMark(g: *Game, owner: Entity, d: *c.kits.DynState, dst: Entity) void {
    inline for (.{ 0, 1, 2 }) |i| {
        if (d.ent[i].eql(dst)) {
            gloomTimerPtr(d, i).* = gloom_dur;
            setMarkBuff(g, owner, dst, gloom_mark_val, gloom_dur);
            return;
        }
    }
    inline for (.{ 0, 1, 2 }) |i| {
        const tf = gloomTimerPtr(d, i);
        if (d.ent[i].isNone() or g.aliveUnit(d.ent[i]) == null or tf.* <= 0) {
            d.ent[i] = dst;
            tf.* = gloom_dur;
            setMarkBuff(g, owner, dst, gloom_mark_val, gloom_dur);
            return;
        }
    }
    var best: usize = 0;
    var best_score: f32 = 1e9;
    inline for (.{ 0, 1, 2 }) |i| {
        const hero_w: f32 = if (g.w.has(d.ent[i], .hero)) 100.0 else 0.0;
        const sc = hero_w + gloomTimerPtr(d, i).*;
        if (sc < best_score) {
            best_score = sc;
            best = i;
        }
    }
    clearMarkBuff(g, owner, d.ent[best], gloom_mark_val);
    d.ent[best] = dst;
    gloomTimerPtr(d, best).* = gloom_dur;
    setMarkBuff(g, owner, dst, gloom_mark_val, gloom_dur);
}

fn tryDetonateGloom(g: *Game, src: Entity, h: *c.comp.Hero, st: c.data.Stats, dst: Entity) void {
    const d = c.dyn(h);
    inline for (.{ 0, 1, 2 }) |i| {
        const tf = gloomTimerPtr(d, i);
        if (d.ent[i].eql(dst) and tf.* > 0) {
            tf.* = 0;
            d.ent[i] = .none;
            clearMarkBuff(g, src, dst, gloom_mark_val);
            const bonus = c.effect.levelLerp(h.level, 30.0, 180.0) + 0.25 * st.ap;
            g.hit(.{ .src = src, .dst = dst, .amount = bonus, .dtype = .magic, .flags = .{ .proc = true }, .style = .ult_burst });
            d.f[0] = @max(0.0, d.f[0] - doomCooldown(h.level) * 0.25);
            return;
        }
    }
}

fn resolveE(g: *Game, e: Entity, h: *c.comp.Hero, st: c.data.Stats) void {
    const d = c.dyn(h);
    const ep = d.pt[0];
    const doom = d.u[1] == 1;
    d.u[1] = 0;
    const rank = @max(1, d.u[3]);
    const r_f: f32 = @floatFromInt(rank - 1);
    const dmg = 50.0 + 20.0 * r_f + (0.40 + 0.05 * r_f) * st.ap;
    const slow_amt = 0.30 + 0.05 * r_f;

    killSlotProj(g, e, 2);
    g.emit(.{ .area = .{ .p = ep, .dir = 0, .radius = e_radius, .a = &def.abilities[2], .src = e } });
    const targets = c.effect.queryCircle(g, e, c.teamOf(g, e), ep, e_radius, .{});
    for (targets.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .zone_magic });
        _ = c.effect.applyCc(g, e, dst, .slow, 2.0, slow_amt);
        if (doom) applyDoomCc(g, e, ep, dst);
        addGloomMark(g, e, d, dst);
    }
}

fn stepR1Missile(g: *Game, e: Entity, h: *c.comp.Hero, st: c.data.Stats, team: u8) void {
    const d = c.dyn(h);
    const from = d.pt[1];
    const step = @min(r_missile_speed * c.dt, d.f[4]);
    const next_p = from.add(d.pt[2].mul(step));

    if (g.fields.checkProjectile(team, from, next_p, r_missile_width)) |hit| {
        if (hit.kind == .block_proj or hit.kind == .intercept_first_proj) {
            g.emit(.{ .proj_interact = .{ .p = from, .src = e, .dst = hit.field_owner, .kind = if (hit.kind == .block_proj) .block else .intercept } });
            killSlotProj(g, e, 3);
            d.u[2] = 0;
            d.f[4] = 0;
            return;
        }
    }

    var hit_hero: Entity = .none;
    var best_proj: f32 = std.math.floatMax(f32);
    for (g.heroes[1 - team]) |fe| {
        if (!g.targetable(fe, team) or c.kits.realmIsolated(g, e, fe)) continue;
        const fu = g.w.get(fe, .unit) orelse continue;
        const fp = c.posOf(g, fe);
        if (Vec2.segDist(fp, from, next_p) <= r_missile_width + fu.radius) {
            const along = fp.sub(from).dot(d.pt[2]);
            if (along < best_proj) {
                best_proj = along;
                hit_hero = fe;
            }
        }
    }

    if (!hit_hero.isNone()) {
        const r_rank = @max(1, d.u[5]);
        const r1_dmg = 75.0 + 50.0 * @as(f32, @floatFromInt(r_rank - 1)) + 0.20 * st.ap;
        killSlotProj(g, e, 3);
        d.u[2] = 0;
        d.f[4] = 0;
        d.ent[3] = hit_hero;
        d.f[5] = r_takedown_win;
        const full_cd = def.abilities[3].cooldown(r_rank, st);
        d.recast.arm(full_cd, r_recast_win, 2);
        setMarkBuff(g, e, hit_hero, r_mark_val, r_recast_win + 0.5);
        const hp_pos = c.posOf(g, hit_hero);
        g.emit(.{ .area = .{ .p = hp_pos, .dir = d.pt[2].angle(), .radius = 140, .a = &def.abilities[3], .src = e, .variant = 1 } });
        g.hit(.{ .src = e, .dst = hit_hero, .amount = r1_dmg, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .ult_burst });
        return;
    }

    d.pt[1] = next_p;
    d.f[4] -= step;
    if (d.f[4] <= 0) {
        killSlotProj(g, e, 3);
        d.u[2] = 0;
        d.f[4] = 0;
    } else {
        var pq = g.w.query(&.{ .proj, .pos });
        while (pq.next()) |r| {
            const p = r.get(.proj);
            if (p.src.eql(e) and p.vfx_slot == 3) r.get(.pos).p = next_p;
        }
    }
}

test "vex doom empowers E to fear and apply gloom, detonated by basic attack" {
    const g = try c.testDuel(.vex);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;

    g.teleport(foe, .{ .x = 6650, .y = 7000 });
    g.tick();

    try std.testing.expect(c.dynConst(h).f[0] <= 0);
    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6650, .y = 7000 } } });
    c.runSim(g, 0.35);

    var saw_e_telegraph = false;
    var fq_e = g.w.query(&.{.fx});
    while (fq_e.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == e_radius) {
        saw_e_telegraph = true;
    };
    try std.testing.expect(saw_e_telegraph);

    var has_e_field = false;
    for (g.fields.list) |f| if (f.kind == .ground_zone and f.owner.eql(p) and f.slot == 2) {
        has_e_field = true;
    };
    try std.testing.expect(has_e_field);

    c.runSim(g, 0.50);

    try std.testing.expect(c.dynConst(h).f[0] > 10.0);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp0);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.fear));
    try std.testing.expect(c.dynConst(h).ent[0].eql(foe));
    try std.testing.expect(hasMarkBuff(g, p, foe, gloom_mark_val));

    const cd_before_aa = c.dynConst(h).f[0];
    g.command(p, .{ .attack = foe });
    c.runSim(g, 1.0);
    try std.testing.expect(c.dynConst(h).f[0] < cd_before_aa - 2.0);
    try std.testing.expect(!hasMarkBuff(g, p, foe, gloom_mark_val));
}

test "vex W grants shield and Q accelerates past 500 units" {
    const g = try c.testDuel(.vex);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;

    g.teleport(foe, .{ .x = 6600, .y = 7000 });
    g.tick();

    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    g.tick();
    var saw_w_telegraph = false;
    var fq_w = g.w.query(&.{.fx});
    while (fq_w.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == w_radius) {
        saw_w_telegraph = true;
    };
    try std.testing.expect(saw_w_telegraph);

    c.runSim(g, 0.25);
    try std.testing.expect(g.w.get(p, .health).?.shield > 0);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp0);

    // Wait past W cast_lock (0.15 + 0.10 = 0.25)
    c.runSim(g, 0.15);
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 7600, .y = 7000 } } });
    c.runSim(g, 0.25);

    var found_slow = false;
    var q1 = g.w.query(&.{.proj});
    while (q1.next()) |r| {
        if (r.get(.proj).src.eql(p) and r.get(.proj).ability == &def.abilities[0]) {
            try std.testing.expect(r.get(.proj).speed < 1000.0);
            try std.testing.expectEqual(@as(u8, 0), r.get(.proj).vfx_variant);
            found_slow = true;
        }
    }
    try std.testing.expect(found_slow);

    c.runSim(g, 0.85);
    var q2 = g.w.query(&.{.proj});
    while (q2.next()) |r| {
        if (r.get(.proj).src.eql(p) and r.get(.proj).ability == &def.abilities[0]) {
            try std.testing.expect(r.get(.proj).speed > 1500.0);
            try std.testing.expectEqual(@as(u8, 1), r.get(.proj).vfx_variant);
        }
    }
}

test "vex R marks enemy hero, allows R2 dash, and resets on takedown" {
    const g = try c.testDuel(.vex);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;

    g.teleport(foe, .{ .x = 7200, .y = 7000 });
    g.tick();

    g.w.get(foe, .health).?.hp = 200.0;
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 7200, .y = 7000 } } });
    c.runSim(g, 0.85);

    if (g.aliveUnit(foe) != null and c.dynConst(h).recast.active()) {
        try std.testing.expect(hasMarkBuff(g, p, foe, r_mark_val));
        g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 7200, .y = 7000 } } });
        c.runSim(g, 0.60);
    }

    try std.testing.expect(g.aliveUnit(foe) == null);
    try std.testing.expectEqual(@as(f32, 0), h.cd[3]);
}
