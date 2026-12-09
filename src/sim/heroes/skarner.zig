//! Skarner (斯卡纳) — physical/melee juggernaut-tank kit. Spec: docs/wiki/skarner/<Q,W,E,R>.webm.
const c = @import("common.zig");
const style = @import("../../style.zig");
const std = c.std;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

// DynState float slots
const f_passive_ms_t: usize = 0;
const f_q_timer: usize = 1;
const f_w_timer: usize = 2;
const f_w_dmg: usize = 3;
const f_e_timer: usize = 4;
const f_e_dmg: usize = 5;
const f_r_timer: usize = 6;
const f_q_recast_lock: usize = 7;
const f_q2_t: usize = 8;
const f_q2_face: usize = 9;

// DynState u8 slots
const u_q_charges: usize = 0;
const u_q_rank: usize = 1;
const u_e_active: usize = 2; // 0 = idle, 1 = charging, 2 = carrying target
const u_r_count: usize = 3;
const u_cast_tele: usize = 4;
const u_q2_proj: usize = 5;

const q_dur: f32 = 5.0;
const q2_range: f32 = 1000.0;
const q2_speed: f32 = 1650.0;
const q2_width: f32 = 110.0;
const q2_explode_r: f32 = 275.0;
const w_shield_dur: f32 = 1.8;
const e_max_dur: f32 = 2.75;
const e_carry_dur: f32 = 0.55;
const e_speed: f32 = 520.0;
const e_turn_rate: f32 = 1.8;
const r_dur: f32 = 1.5;
const r_drag_dist: f32 = 240.0;
const r_drag_spread: f32 = 95.0;
const r_pull_speed: f32 = 1500.0;

pub const def: c.data.HeroDef = .{
    .name = "Skarner",
    .title = "斯卡纳",
    .role = "坦克 / 战士",
    .lore = "以绪塔尔的远古巨蝎，撕裂大地、驾驭地脉震荡并将猎物拖入绝境。",
    .passive = .{ "振动之链", "Skarner 攻击敌人时获得 55-75 移动速度加成（随等级提升），持续 1.5 秒。" },
    .base = .{
        .hp = 610,
        .mp = 320,
        .hp_regen = 9.0,
        .mp_regen = 7.2,
        .ad = 60,
        .armor = 33,
        .mr = 32,
        .attack_speed = 0.625,
        .ms = 335,
        .range = 150,
    },
    .per = .{
        .hp = 105,
        .mp = 40,
        .hp_regen = 0.85,
        .mp_regen = 0.6,
        .ad = 3.0,
        .armor = 4.8,
        .mr = 2.05,
        .as_pct = 0.02,
    },
    .projectile_speed = 0,
    .abilities = .{
        .{
            .name = "破碎大地",
            .desc = "撕裂大地举起巨岩并强化接下来 3 次普攻（或再次施放掷出巨岩引发范围震爆减速 40%）：获得 20/25/30/35/40% 攻速，每次附带 10/20/30/40/50 (+90% 额外AD)(+3% 额外生命值) 物理伤害；第 3 次攻击猛砸地面造成范围伤害与目标 11% 最大生命值物理伤害。",
            .kind = .special,
            .style = .arc_slash,
            .cd = 8.0,
            .cd_per = 1.25,
            .mana = 30,
            .dmg = 10,
            .dmg_per = 10,
            .ad = 0.90,
            .dtype = .physical,
            .range = 300,
            .radius = q2_explode_r,
            .speed = q2_speed,
            .explode = q2_explode_r,
            .cc = .slow,
            .cc_amt = 0.40,
            .cc_dur = 1.0,
            .windup = 0.25,
            .recover = 0.08,
            .color = style.vfx_pal.sand,
        },
        .{
            .name = "地震壁垒",
            .desc = "重踏震击周围造成 50/70/90/110/130 (+80% AP) 魔法伤害并减速 20%（1 秒），同时获得 8% 最大生命值护盾（1.8 秒）。",
            .kind = .special,
            .style = .buff_shield,
            .cd = 10.0,
            .cd_per = 1.0,
            .mana = 60,
            .dmg = 50,
            .dmg_per = 20,
            .ap = 0.80,
            .dtype = .magic,
            .range = 700,
            .radius = 650,
            .cc = .slow,
            .cc_amt = 0.20,
            .cc_dur = 1.0,
            .windup = 0.25,
            .recover = 0.05,
            .color = style.vfx_pal.sand,
        },
        .{
            .name = "伊克斯塔尔之怒",
            .desc = "不可阻挡地向指针方向冲锋（最多 2.75 秒，可穿墙）；命中敌人后将其拖拽并在撞墙或结束时猛击，造成 30/60/90/120/150 (+120% 额外AD)(+6% 最大生命值) 物理伤害与 1.1 秒眩晕。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 22.0,
            .cd_per = 1.0,
            .mana = 50,
            .dmg = 30,
            .dmg_per = 30,
            .ad = 1.20,
            .dtype = .physical,
            .range = 1400,
            .radius = 120,
            .cc = .stun,
            .cc_dur = 1.1,
            .windup = 0.22,
            .recover = 0.08,
            .color = style.vfx_pal.sand,
        },
        .{
            .name = "穿刺",
            .desc = "蓄力后向前方 625 范围穿刺最多 3 名敌人，造成 150/250/350 (+100% AP) 魔法伤害并压制拖拽 1.5 秒。",
            .kind = .special,
            .style = .ult_control,
            .cd = 120.0,
            .cd_per = 15.0,
            .mana = 100,
            .dmg = 150,
            .dmg_per = 100,
            .ap = 1.0,
            .dtype = .magic,
            .range = 625,
            .radius = 155,
            .cc = .suppress,
            .cc_dur = 1.5,
            .windup = 0.65,
            .recover = 0.15,
            .color = style.gold,
        },
    },
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .steelcaps, .heartsteel, .sunfire_aegis, .black_cleaver, .jaksho, .steraks_gage },
};

fn bonusStats(h: *const c.comp.Hero, st: c.data.Stats) struct { ad: f32, hp: f32 } {
    const lv_steps: f32 = @floatFromInt(h.level -| 1);
    const base_ad = def.base.ad + def.per.ad * lv_steps;
    const base_hp = def.base.hp + def.per.hp * lv_steps;
    return .{
        .ad = @max(0.0, st.ad - base_ad),
        .hp = @max(0.0, st.hp - base_hp),
    };
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    const rk: f32 = @floatFromInt(@max(1, h.rank[slot]) - 1);
    return switch (slot) {
        0 => 30.0,
        1 => 60.0 + 5.0 * rk,
        2 => 50.0 + 5.0 * rk,
        3 => 100.0,
        else => 0,
    };
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[f_passive_ms_t] > 0) {
        s.ms += c.effect.levelLerp(h.level, 55.0, 75.0);
    }
    if (d.u[u_q_charges] > 0 and d.f[f_q_timer] > 0) {
        const rk = c.rankIdx(d.u[u_q_rank], 5);
        s.as_pct += 0.20 + 0.05 * @as(f32, @floatFromInt(rk));
    }
}

pub fn empoweredAttack(g: *const Game, e: Entity, h: *const c.comp.Hero) bool {
    _ = g;
    _ = e;
    const d = c.dynConst(h);
    return d.u[u_q_charges] > 0 and d.f[f_q_timer] > 0;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *c.comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    const d = c.dyn(h);
    if (d.u[u_q_charges] == 0 or d.f[f_q_timer] <= 0) return .{};

    const st = if (g.w.get(e, .stats)) |sp| sp.* else def.base;
    const b = bonusStats(h, st);
    const rk = c.rankIdx(d.u[u_q_rank], 5);
    const base_dmg = 10.0 + 10.0 * @as(f32, @floatFromInt(rk));
    var extra = base_dmg + 0.90 * b.ad + 0.03 * b.hp;

    const is_final = d.u[u_q_charges] == 1;
    if (is_final) {
        if (g.w.get(target, .health)) |thp| {
            extra += thp.max * 0.11;
        }
        d.u[u_q_charges] = 0;
        d.f[f_q_timer] = 0;
        d.f[f_q_recast_lock] = 0;

        // 3rd empowered strike slams boulder in an AOE shockwave
        const tgt_p = c.posOf(g, target);
        const my_p = c.posOf(g, e);
        const face = c.dirTo(my_p, tgt_p).angle();
        const hits = c.effect.queryCircle(g, e, c.teamOf(g, e), tgt_p, q2_explode_r, .{});
        for (hits.slice()) |other| {
            if (other.eql(target)) continue;
            g.hit(.{
                .src = e,
                .dst = other,
                .amount = extra,
                .dtype = .physical,
                .flags = .{ .ability = true },
                .style = .zone_phys,
            });
            _ = c.effect.applyCc(g, e, other, .slow, 1.0, 0.40);
        }
        _ = c.effect.applyCc(g, e, target, .slow, 1.0, 0.40);
        g.emit(.{ .area = .{
            .p = tgt_p,
            .dir = face,
            .radius = q2_explode_r,
            .a = &def.abilities[0],
            .src = e,
        } });
    } else {
        d.u[u_q_charges] -= 1;
    }

    return .{
        .extra_phys = extra,
        .hit_style = if (is_final) .zone_phys else .arc_slash,
    };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    _ = target;
    const h = g.w.get(e, .hero) orelse return;
    c.dyn(h).f[f_passive_ms_t] = 1.5;
}

pub fn ghost(h: *const c.comp.Hero) bool {
    const d = c.dynConst(h);
    return d.f[f_r_timer] > 0 or d.u[u_e_active] > 0;
}

pub fn canCast(g: *Game, e: Entity, h: *const c.comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = g;
    _ = e;
    _ = cursor;
    const d = c.dynConst(h);
    if (d.u[u_e_active] > 0 and slot != 1) return false;
    if (d.f[f_r_timer] > 0 and slot == 2) return false;
    return true;
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8) void {
    _ = g;
    _ = e;
    c.dyn(h).u[u_cast_tele] = slot + 1;
}

pub fn intercept(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8, cursor: Vec2) bool {
    if (slot != 0) return false;
    const d = c.dyn(h);
    if (d.u[u_q_charges] == 0 or d.f[f_q_timer] <= 0 or d.f[f_q_recast_lock] > 0 or d.u[u_e_active] > 0) return false;
    const pos = g.w.get(e, .pos) orelse return false;
    const u = g.w.get(e, .unit) orelse return false;
    const st = if (g.w.get(e, .stats)) |sp| sp.* else def.base;
    const b = bonusStats(h, st);
    const rk = c.rankIdx(d.u[u_q_rank], 5);
    const q2_dmg = 10.0 + 10.0 * @as(f32, @floatFromInt(rk)) + 0.90 * b.ad + 0.03 * b.hp;

    d.u[u_q_charges] = 0;
    d.f[f_q_timer] = 0;
    d.f[f_q_recast_lock] = 0;

    const dir = c.dirTo(pos.p, cursor);
    const ang = dir.angle();
    pos.face = ang;
    h.cast_lock = 0.20;

    const start = pos.p.add(dir.mul(u.radius + 18.0));
    g.emit(.{ .release = .{
        .src = e,
        .slot = 0,
        .p = pos.p,
        .dir = ang,
        .a = &def.abilities[0],
        .variant = 1,
    } });
    const proj_e = c.projectile.spawnLinear(g, .{
        .src = e,
        .team = u.team,
        .start = start,
        .dir = dir,
        .speed = q2_speed,
        .range = q2_range,
        .width = q2_width,
        .dmg = q2_dmg,
        .dtype = .physical,
        .pierce = false,
        .explode = q2_explode_r,
        .ability = &def.abilities[0],
        .color = def.abilities[0].color,
        .size = 64,
        .vfx_slot = 0,
    });
    if (!proj_e.isNone()) {
        d.ent[0] = proj_e;
        d.u[u_q2_proj] = 1;
        d.f[f_q2_t] = q2_range / q2_speed;
        d.f[f_q2_face] = ang;
        d.pt[2] = start;
    }
    return true;
}

pub fn aim(g: *Game, e: Entity, p: Vec2) void {
    const h = g.w.get(e, .hero) orelse return;
    c.dyn(h).pt[1] = p;
}

pub fn onMoveOrder(g: *Game, e: Entity, p: Vec2) bool {
    const h = g.w.get(e, .hero) orelse return false;
    const d = c.dyn(h);
    if (d.u[u_e_active] > 0) {
        d.pt[1] = p;
        return true;
    }
    return false;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const rk = c.rankIdx(ctx.spell.rank, 5);
    const my_pos = c.posOf(ctx.g, ctx.e);

    switch (ctx.slot) {
        0 => {
            // Q: Shattered Earth — rip boulder and empower next 3 basic attacks + AS buff
            d.u[u_q_charges] = 3;
            d.u[u_q_rank] = @max(1, ctx.spell.rank);
            d.f[f_q_timer] = q_dur;
            d.f[f_q_recast_lock] = 0.25;
            if (ctx.g.w.get(ctx.e, .attack)) |at| at.cd = 0;
        },
        1 => {
            // W: Seismic Bastion — immediate ground slam shockwave + 8% max HP shield
            const shield_amt = ctx.stats.hp * 0.08;
            c.effect.shieldUnit(ctx.g, ctx.e, shield_amt, w_shield_dur);
            d.f[f_w_timer] = w_shield_dur;
            const w_dmg = 50.0 + 20.0 * @as(f32, @floatFromInt(rk)) + 0.80 * ctx.stats.ap;
            d.f[f_w_dmg] = w_dmg;
            detonateW(ctx.g, ctx.e, ctx.h, w_dmg);
        },
        2 => {
            // E: Ixtal's Impact — unstoppable charge through walls
            const b = bonusStats(ctx.h, ctx.stats);
            const e_dmg = 30.0 + 30.0 * @as(f32, @floatFromInt(rk)) + 1.20 * b.ad + 0.06 * ctx.stats.hp;
            const dir = c.dirTo(my_pos, ctx.cursor);
            d.u[u_q2_proj] = 0;
            d.u[u_e_active] = 1;
            d.f[f_e_timer] = e_max_dur;
            d.f[f_e_dmg] = e_dmg;
            d.pt[0] = dir;
            d.pt[1] = ctx.cursor;
            d.ent[0] = .none;
            if (ctx.g.w.get(ctx.e, .buffs)) |buffs| {
                buffs.add(.{ .kind = .unstoppable, .time = e_max_dur, .src = ctx.e });
            }
            if (ctx.g.w.get(ctx.e, .order)) |o| o.* = .{};
            if (ctx.g.w.get(ctx.e, .mover)) |m| c.movement.stop(m);
            if (ctx.g.w.get(ctx.e, .pos)) |pos| pos.face = dir.angle();
        },
        3 => {
            // R: Impale — suppress and drag up to 3 enemies with tethers
            const r_rk = c.rankIdx(ctx.spell.rank, 3);
            const r_dmg = 150.0 + 100.0 * @as(f32, @floatFromInt(r_rk)) + 1.0 * ctx.stats.ap;
            const dir = c.dirTo(my_pos, ctx.cursor);
            const hits = c.effect.queryRect(ctx.g, ctx.e, c.teamOf(ctx.g, ctx.e), my_pos, dir.angle(), ctx.spell.def.range, ctx.spell.def.radius, .{});

            ctx.g.emit(.{ .area = .{
                .p = my_pos,
                .dir = dir.angle(),
                .radius = ctx.spell.def.range,
                .a = ctx.spell.def,
                .src = ctx.e,
            } });

            var picked: [3]Entity = @splat(.none);
            var n: u8 = 0;
            // Prioritize enemy heroes first
            for (hits.slice()) |tgt| {
                if (n >= 3) break;
                if (ctx.g.w.get(tgt, .unit)) |tu| if (tu.kind == .hero) {
                    picked[n] = tgt;
                    n += 1;
                };
            }
            // Fill remaining slots up to 3 with non-hero targets
            for (hits.slice()) |tgt| {
                if (n >= 3) break;
                const already = for (picked[0..n]) |p| {
                    if (p.eql(tgt)) break true;
                } else false;
                if (!already) {
                    picked[n] = tgt;
                    n += 1;
                }
            }

            ctx.g.fields.clearSlot(ctx.g, ctx.e, 3);
            d.u[u_r_count] = n;
            d.f[f_r_timer] = if (n > 0) r_dur else 0;
            const my_team = c.teamOf(ctx.g, ctx.e);
            for (0..3) |i| {
                if (i < n) {
                    const tgt = picked[i];
                    d.ent[1 + i] = tgt;
                    ctx.g.hit(.{
                        .src = ctx.e,
                        .dst = tgt,
                        .amount = r_dmg,
                        .dtype = .magic,
                        .flags = .{ .ability = true },
                        .style = ctx.spell.def.style,
                    });
                    _ = c.effect.applyCc(ctx.g, ctx.e, tgt, .suppress, r_dur, 0);
                    if (ctx.g.fields.spawnTether(ctx.e, tgt, my_team, my_pos, 900.0, r_dur, 0, .magic)) |f_idx| {
                        var tf = &ctx.g.fields.list[f_idx];
                        tf.slot = 3;
                        tf.follow_owner = true;
                        tf.resolve_pull = false;
                    }
                } else {
                    d.ent[1 + i] = .none;
                }
            }
        },
        else => {},
    }
}

fn finishCharge(g: *Game, e: Entity, h: *c.comp.Hero, slam_target: Entity) void {
    const d = c.dyn(h);
    const pos = g.w.get(e, .pos) orelse return;
    if (!slam_target.isNone() and g.aliveUnit(slam_target) != null) {
        g.hit(.{
            .src = e,
            .dst = slam_target,
            .amount = d.f[f_e_dmg],
            .dtype = .physical,
            .flags = .{ .ability = true },
            .style = .dash_strike,
        });
        _ = c.effect.applyCc(g, e, slam_target, .stun, 1.1, 0);
        g.emit(.{ .area = .{
            .p = c.posOf(g, slam_target),
            .dir = d.pt[0].angle(),
            .radius = 220.0,
            .a = &def.abilities[2],
            .src = e,
        } });
    }
    pos.p = c.kits.clampPos(g, e, g.nav.snap(pos.p));
    if (g.w.get(e, .buffs)) |b| b.remove(.unstoppable);
    d.u[u_e_active] = 0;
    d.f[f_e_timer] = 0;
    d.ent[0] = .none;
}

fn detonateW(g: *Game, e: Entity, h: *c.comp.Hero, dmg: f32) void {
    const a = &def.abilities[1];
    const my_pos = c.posOf(g, e);
    const face = if (g.w.get(e, .pos)) |ps| ps.face else 0;
    _ = c.circleHit(g, e, my_pos, a.radius, a, dmg, .{ .kind = .slow, .dur = 1.0, .amt = 0.20 }, .{});
    g.emit(.{ .area = .{
        .p = my_pos,
        .dir = face,
        .radius = a.radius,
        .a = a,
        .src = e,
    } });
    c.dyn(h).f[f_w_dmg] = 0;
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);

    if (d.u[u_cast_tele] != 0) {
        const slot = d.u[u_cast_tele] - 1;
        d.u[u_cast_tele] = 0;
        if (h.cast.slot == slot and h.cast.t > 0) {
            const pos = c.posOf(g, e);
            const team = c.teamOf(g, e);
            const dir = c.dirTo(pos, h.cast.at);
            const ang = dir.angle();
            switch (slot) {
                1 => g.fx(pos, .{
                    .kind = .telegraph_ring,
                    .dur = h.cast.t + c.dt,
                    .radius = def.abilities[1].radius,
                    .team = team,
                    .color = def.abilities[1].color,
                }),
                2 => g.fx(pos, .{
                    .kind = .telegraph_rect,
                    .dur = h.cast.t + c.dt,
                    .radius = 360.0,
                    .width = def.abilities[2].radius,
                    .dir = ang,
                    .to = pos.add(dir.mul(360.0)),
                    .team = team,
                    .color = def.abilities[2].color,
                }),
                3 => g.fx(pos, .{
                    .kind = .telegraph_rect,
                    .dur = h.cast.t + c.dt,
                    .radius = def.abilities[3].range,
                    .width = def.abilities[3].radius,
                    .dir = ang,
                    .to = pos.add(dir.mul(def.abilities[3].range)),
                    .team = team,
                    .color = def.abilities[3].color,
                }),
                else => {},
            }
        }
    }

    if (d.f[f_passive_ms_t] > 0) {
        d.f[f_passive_ms_t] = @max(0.0, d.f[f_passive_ms_t] - c.dt);
    }

    if (d.f[f_q_recast_lock] > 0) {
        d.f[f_q_recast_lock] = @max(0.0, d.f[f_q_recast_lock] - c.dt);
    }

    if (d.f[f_q_timer] > 0) {
        d.f[f_q_timer] -= c.dt;
        if (d.f[f_q_timer] <= 0) {
            d.f[f_q_timer] = 0;
            d.u[u_q_charges] = 0;
        }
    }

    if (d.u[u_q2_proj] == 1) {
        if (d.u[u_e_active] > 0 or d.ent[0].isNone()) {
            d.u[u_q2_proj] = 0;
        } else if (g.w.get(d.ent[0], .pos)) |pp| {
            d.pt[2] = pp.p;
            d.f[f_q2_t] = @max(0.0, d.f[f_q2_t] - c.dt);
        } else {
            d.u[u_q2_proj] = 0;
            d.ent[0] = .none;
            // Explode at max range if projectile expired without hitting an enemy
            if (d.f[f_q2_t] <= c.dt * 2.5) {
                const a = &def.abilities[0];
                const st = if (g.w.get(e, .stats)) |sp| sp.* else def.base;
                const b = bonusStats(h, st);
                const rk = c.rankIdx(d.u[u_q_rank], 5);
                const q2_dmg = 10.0 + 10.0 * @as(f32, @floatFromInt(rk)) + 0.90 * b.ad + 0.03 * b.hp;
                _ = c.circleHit(g, e, d.pt[2], q2_explode_r, a, q2_dmg, .{ .kind = .slow, .dur = 1.0, .amt = 0.40 }, .{});
                g.emit(.{ .area = .{
                    .p = d.pt[2],
                    .dir = d.f[f_q2_face],
                    .radius = q2_explode_r,
                    .a = a,
                    .src = e,
                } });
            }
        }
    }

    if (d.f[f_w_timer] > 0) {
        d.f[f_w_timer] -= c.dt;
        const shield_broken = if (g.w.get(e, .health)) |hp| hp.shield <= 0.1 else false;
        if (d.f[f_w_timer] <= 0 or shield_broken) {
            d.f[f_w_timer] = 0;
        }
    }

    if (d.u[u_e_active] > 0) {
        d.f[f_e_timer] -= c.dt;
        const pos = g.w.get(e, .pos) orelse {
            finishCharge(g, e, h, .none);
            return;
        };
        const u = g.w.get(e, .unit) orelse {
            finishCharge(g, e, h, .none);
            return;
        };
        // Steer charge gently toward current aim target
        const desired = c.dirTo(pos.p, d.pt[1]);
        const cur_ang = d.pt[0].angle();
        const tgt_ang = desired.angle();
        const diff = c.math.lerpAngle(0, tgt_ang - cur_ang, 1.0);
        const step_ang = std.math.clamp(diff, -e_turn_rate * c.dt, e_turn_rate * c.dt);
        d.pt[0] = Vec2.fromAngle(cur_ang + step_ang);
        pos.face = d.pt[0].angle();

        const next_p = c.kits.clampPos(g, e, pos.p.add(d.pt[0].mul(e_speed * c.dt)));
        pos.p = next_p;
        if (g.w.get(e, .mover)) |m| c.movement.stop(m);
        if (g.w.get(e, .order)) |o| o.* = .{};

        if (d.u[u_e_active] == 1) {
            var hit_tgt = c.nearestHero(g, e, pos.p, u.radius + 50.0);
            if (hit_tgt.isNone()) hit_tgt = c.nearestEnemy(g, e, pos.p, u.radius + 50.0);
            if (!hit_tgt.isNone()) {
                d.u[u_e_active] = 2;
                d.ent[0] = hit_tgt;
                d.f[f_e_timer] = @min(d.f[f_e_timer], e_carry_dur);
                _ = c.effect.applyCc(g, e, hit_tgt, .suppress, e_carry_dur, 0);
            } else if (d.f[f_e_timer] <= 0) {
                finishCharge(g, e, h, .none);
            }
        } else {
            const tgt = d.ent[0];
            if (g.aliveUnit(tgt) == null) {
                finishCharge(g, e, h, .none);
            } else {
                const carry_p = c.kits.clampPos(g, tgt, g.nav.snap(pos.p.add(d.pt[0].mul(70.0))));
                if (g.w.get(tgt, .pos)) |tp| tp.p = carry_p;
                if (g.w.get(tgt, .mover)) |tm| c.movement.stop(tm);
                const hit_wall = d.f[f_e_timer] <= e_carry_dur - 0.10 and !g.nav.walkable(pos.p.add(d.pt[0].mul(55.0)));
                if (hit_wall or d.f[f_e_timer] <= 0) {
                    finishCharge(g, e, h, tgt);
                }
            }
        }
    }

    if (d.f[f_r_timer] > 0) {
        d.f[f_r_timer] -= c.dt;
        if (g.w.get(e, .pos)) |pos| {
            const fwd = Vec2.fromAngle(pos.face);
            const perp = Vec2.init(-fwd.y, fwd.x);
            const n = d.u[u_r_count];
            const mid: f32 = @as(f32, @floatFromInt(n -| 1)) * 0.5;
            for (0..n) |i| {
                const tgt = d.ent[1 + i];
                if (g.aliveUnit(tgt) == null) continue;
                const still_suppressed = if (g.w.get(tgt, .buffs)) |tb| tb.has(.suppress) else false;
                if (!still_suppressed) continue;
                const lat = (@as(f32, @floatFromInt(i)) - mid) * r_drag_spread;
                const drag_p = pos.p.add(fwd.mul(r_drag_dist)).add(perp.mul(lat));
                if (g.w.get(tgt, .pos)) |tp| {
                    const target_p = c.kits.clampPos(g, tgt, g.nav.snap(drag_p));
                    const delta = target_p.sub(tp.p);
                    const dist = delta.len();
                    const max_step = r_pull_speed * c.dt;
                    tp.p = if (dist > max_step)
                        c.kits.clampPos(g, tgt, g.nav.snap(tp.p.add(delta.mul(max_step / dist))))
                    else
                        target_p;
                }
                if (g.w.get(tgt, .mover)) |tm| c.movement.stop(tm);
            }
        }
        if (d.f[f_r_timer] <= 0) {
            d.f[f_r_timer] = 0;
            d.u[u_r_count] = 0;
            for (1..4) |idx| d.ent[idx] = .none;
            g.fields.clearSlot(g, e, 3);
        }
    }
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const g = ctx.g;
    const e = ctx.e;
    const a = ctx.a;
    const tp = ctx.tp;
    const vel = ctx.vel;
    const dist = ctx.dist;
    const d = c.dynConst(ctx.h);
    switch (ctx.slot) {
        3 => if (dist <= a.range * 0.9) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp.add(vel.mul(0.15)) } });
            return true;
        },
        2 => if (dist > 220 and dist <= 1150) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp.add(vel.mul(0.25)) } });
            return true;
        },
        0 => if (d.u[u_q_charges] > 0 and d.f[f_q_recast_lock] <= 0 and dist > 260 and dist <= q2_range * 0.9) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.20)) } });
            return true;
        } else if (d.u[u_q_charges] == 0 and dist <= a.range + 60) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = ctx.p } });
            return true;
        },
        1 => if (dist <= a.radius * 0.9) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = ctx.p } });
            return true;
        },
        else => {},
    }
    return false;
}

test "skarner P/Q/W/E/R mechanics" {
    const g = try c.testDuel(.skarner);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;
    g.w.get(foe, .health).?.hp = g.w.get(foe, .health).?.max;

    // Static creep dummy without .mover for clean ability damage assertions
    const dummy = g.w.spawnWith(.{
        .pos = c.comp.Position{ .p = .{ .x = 6520, .y = 7000 }, .prev = .{ .x = 6520, .y = 7000 } },
        .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 40 },
        .health = c.comp.Health{ .hp = 2000, .max = 2000 },
        .stats = c.data.Stats{ .hp = 2000, .armor = 0, .mr = 0, .ms = 0 },
    });
    g.teleport(foe, .{ .x = 6650, .y = 7000 });
    g.tick();

    // Test Q: 3 empowered attacks + AS buff + Passive MS + 11% max HP on 3rd strike
    const base_ms = g.w.get(p, .stats).?.ms;
    const base_as = g.w.get(p, .stats).?.as_pct;
    const dhp = g.w.get(dummy, .health).?;
    const d_before = dhp.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6520, .y = 7000 } } });
    c.runSim(g, 0.30);
    try std.testing.expect(g.w.get(p, .stats).?.as_pct > base_as + 0.35);
    try std.testing.expect(c.kits.empoweredAttack(g, p));

    // Attack dummy 3 times
    g.command(p, .{ .attack = dummy });
    c.runSim(g, 2.8);
    g.command(p, .stop);
    try std.testing.expect(dhp.hp < d_before - 300.0);
    try std.testing.expect(g.w.get(p, .stats).?.ms >= base_ms + 70.0);
    // Passive decays after 1.5s
    c.runSim(g, 1.6);
    try std.testing.expect(g.w.get(p, .stats).?.ms < base_ms + 5.0);

    // Test Q2 recast boulder throw via intercept
    h.cd[0] = 0;
    h.mp = g.w.get(p, .stats).?.mp;
    const d_before_q2 = dhp.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6520, .y = 7000 } } });
    c.runSim(g, 0.60);
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6520, .y = 7000 } } });
    c.runSim(g, 0.35);
    try std.testing.expect(dhp.hp < d_before_q2);
    try std.testing.expect(!c.kits.empoweredAttack(g, p));

    g.w.kill(dummy);
    g.tick();

    // Test W: windup telegraph_ring -> immediate slam damage + slow + 8% max HP shield
    h.mp = g.w.get(p, .stats).?.mp;
    const foe_hp = g.w.get(foe, .health).?;
    const foe_before_w = foe_hp.hp;
    g.teleport(foe, .{ .x = 6650, .y = 7000 });
    g.tick();
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.12);
    var saw_w_ring = false;
    var fq_w = g.w.query(&.{.fx});
    while (fq_w.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == def.abilities[1].radius) {
        saw_w_ring = true;
    };
    try std.testing.expect(saw_w_ring);
    c.runSim(g, 0.20);
    try std.testing.expect(g.w.get(p, .health).?.shield > 100.0);
    try std.testing.expect(foe_hp.hp < foe_before_w);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));

    // Test E: windup telegraph_rect -> unstoppable charge grabs & stuns foe for 1.1s
    h.mp = g.w.get(p, .stats).?.mp;
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6680, .y = 7000 });
    g.tick();
    const foe_before_e = foe_hp.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6800, .y = 7000 } } });
    c.runSim(g, 0.10);
    var saw_e_rect = false;
    var fq_e = g.w.query(&.{.fx});
    while (fq_e.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect) {
        saw_e_rect = true;
    };
    try std.testing.expect(saw_e_rect);
    c.runSim(g, 0.20);
    try std.testing.expect(g.w.get(p, .buffs).?.has(.unstoppable));
    c.runSim(g, 1.35);
    try std.testing.expect(foe_hp.hp < foe_before_e);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));

    // Test R: 0.65s windup telegraph_rect -> impale suppresses foe, spawns tether, and drags while moving
    h.mp = g.w.get(p, .stats).?.mp;
    c.runSim(g, 1.2); // let E stun expire
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6600, .y = 7000 });
    g.tick();
    const foe_before_r = foe_hp.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6600, .y = 7000 } } });
    c.runSim(g, 0.25);
    var saw_r_rect = false;
    var fq_r = g.w.query(&.{.fx});
    while (fq_r.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect and fr.get(.fx).radius == def.abilities[3].range) {
        saw_r_rect = true;
    };
    try std.testing.expect(saw_r_rect);
    c.runSim(g, 0.50);
    try std.testing.expect(foe_hp.hp < foe_before_r);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.suppress));
    var saw_r_tether = false;
    for (g.fields.list) |fld| if (fld.kind == .tether and fld.slot == 3 and fld.target.eql(foe)) {
        saw_r_tether = true;
    };
    try std.testing.expect(saw_r_tether);
    const foe_x_before_drag = c.posOf(g, foe).x;
    g.command(p, .{ .move = .{ .x = 6100, .y = 7000 } });
    c.runSim(g, 0.5);
    try std.testing.expect(c.posOf(g, foe).x < foe_x_before_drag);
}
