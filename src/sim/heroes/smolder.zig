//! Smolder (斯莫德) — 炽炎雏龙：龙族研习、超级灼热吐息、啊啾！、扑棱扑棱、妈呀呀呀！。
const c = @import("common.zig");
const style = @import("../../style.zig");
const std = c.std;
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const map = c.game.map;

// Burn DoT slots (3 targets): dyn.ent[0..3], dyn.f[0..3] = timer, dyn.f[4..7] = dps
const max_burn_slots: usize = 3;
const f_r_dmg: usize = 3;
const f_r_heal: usize = 7;
const f_e_t: usize = 8;
const f_e_fire_cd: usize = 9;
const f_r_wave_t: usize = 10;
const f_r_dist: usize = 11;

const u_q_rank: usize = 0;
const u_w_rank: usize = 1;
const u_e_rank: usize = 2;
const u_e_stacked: usize = 3;
const u_e_moving: usize = 4;
const u_w_tele: usize = 5;
const u_r_tele: usize = 6;
const u_r_healed: usize = 7;

const q_burn_mark_val: f32 = 43.0;
const r_hit_mark_val: f32 = 44.0;
const exec_mark_val: f32 = 45.0;
const e_reticle_mark_val: f32 = 46.0;

const q_range: f32 = 600.0;
const q_splash_radius: f32 = 180.0;
const q_burn_dur: f32 = 3.0;
const e_dur: f32 = 1.25;
const e_range: f32 = 700.0;
const w_exp_radius: f32 = 240.0;
const r_back_offset: f32 = 600.0;
const r_length: f32 = 2600.0;
const r_wave_speed: f32 = 1800.0;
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
            .windup = 0.25,
            .recover = 0.08,
            .color = style.vfx_pal.ember,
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
            .color = style.vfx_pal.ember,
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
            .color = style.vfx_pal.ember,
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
            .windup = 0.65,
            .recover = 0.15,
            .color = style.vfx_pal.ember,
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

fn qVfxVariant(stacks: u16) u8 {
    if (stacks >= 225) return 2;
    if (stacks >= 125) return 1;
    return 0;
}

fn setMarkBuff(g: *Game, src: Entity, dst: Entity, val: f32, dur: f32) void {
    const b = g.w.get(dst, .buffs) orelse return;
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and @abs(x.value - val) < 0.02) {
            x.time = dur;
            x.dur = dur;
            return;
        }
    }
    b.add(.{ .kind = .stats, .value = val, .time = dur, .dur = dur, .src = src });
}

fn clearMarkBuff(g: *Game, src: Entity, dst: Entity, val: f32) void {
    const b = g.w.get(dst, .buffs) orelse return;
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and @abs(x.value - val) < 0.02) {
            x.* = .{};
        }
    }
    b.settle();
}

fn hasMarkBuff(g: *const Game, src: Entity, dst: Entity, val: f32) bool {
    const b = g.w.get(dst, .buffs) orelse return false;
    for (b.list) |x| {
        if (x.kind == .stats and x.src.eql(src) and @abs(x.value - val) < 0.02 and x.time > 0) return true;
    }
    return false;
}

fn addBurnTarget(g: *Game, src: Entity, h: *comp.Hero, dst: Entity, dps: f32) void {
    const d = c.dyn(h);
    setMarkBuff(g, src, dst, q_burn_mark_val, q_burn_dur);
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
    if (!d.ent[slot].isNone()) clearMarkBuff(g, src, d.ent[slot], q_burn_mark_val);
    d.ent[slot] = dst;
    d.f[slot] = q_burn_dur;
    d.f[4 + slot] = dps;
}

fn triggerElderExecute(g: *Game, src: Entity, tgt: Entity, thp_hp: f32) void {
    if (hasMarkBuff(g, src, tgt, exec_mark_val)) return;
    setMarkBuff(g, src, tgt, exec_mark_val, 0.5);
    clearMarkBuff(g, src, tgt, q_burn_mark_val);
    const tp = c.posOf(g, tgt);
    g.hit(.{
        .src = src,
        .dst = tgt,
        .amount = thp_hp + 50.0,
        .dtype = .true_damage,
        .flags = .{ .basic = true, .ability = true, .proc = true },
        .style = .ult_burst,
    });
    g.fx(tp, .{
        .kind = .sky_drop,
        .dur = 0.26,
        .radius = 140,
        .to = tp.add(.{ .x = 220, .y = 120 }),
        .up = 13.0,
        .color = style.vfx_pal.blood,
    });
    g.emit(.{ .area = .{ .p = tp, .dir = 0, .radius = 180, .a = &def.abilities[0], .src = src, .variant = 3 } });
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
        .vfx_slot = 2,
        .hit_style = .buff_haste,
    });
}

pub fn ghost(h: *const comp.Hero) bool {
    return c.dynConst(h).f[f_e_t] > 0;
}

pub fn canCastDuringDash(h: *const comp.Hero, slot: u8) bool {
    return c.dynConst(h).f[f_e_t] > 0 and slot != 2;
}

fn clampMapPos(p: Vec2) Vec2 {
    return .{
        .x = std.math.clamp(p.x, 50.0, map.wf - 50.0),
        .y = std.math.clamp(p.y, 50.0, map.hf - 50.0),
    };
}

pub fn onMoveOrder(g: *Game, e: Entity, p: Vec2) bool {
    const h = g.w.get(e, .hero) orelse return false;
    const d = c.dyn(h);
    if (d.f[f_e_t] <= 0) return false;
    const pos = g.w.get(e, .pos) orelse return false;
    const clamped = clampMapPos(p);
    if (!g.nav.los(pos.p, clamped) or map.wall(pos.p) or map.wall(clamped)) {
        d.pt[0] = clamped;
        d.u[u_e_moving] = 1;
        return true;
    }
    d.u[u_e_moving] = 0;
    return false;
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const st = g.w.get(e, .stats).?.*;
    const u = g.w.get(e, .unit) orelse return;
    const pos = g.w.get(e, .pos) orelse return;
    const m = g.w.get(e, .mover) orelse return;
    const b = g.w.get(e, .buffs) orelse return;

    // Windup telegraphs for W and R
    if (h.cast.slot == 1 and d.u[u_w_tele] == 0) {
        d.u[u_w_tele] = 1;
        const a = &def.abilities[1];
        const dir = c.dirTo(pos.p, h.cast.at);
        g.fx(pos.p, .{
            .kind = .telegraph_rect,
            .dur = a.windup,
            .radius = a.range,
            .width = a.radius,
            .dir = dir.angle(),
            .to = pos.p.add(dir.mul(a.range)),
            .team = u.team,
            .color = a.color,
        });
    } else if (h.cast.slot == 3 and d.u[u_r_tele] == 0) {
        d.u[u_r_tele] = 1;
        const a = &def.abilities[3];
        const dir = c.dirTo(pos.p, h.cast.at);
        const origin = pos.p.sub(dir.mul(r_back_offset));
        g.fx(origin, .{
            .kind = .telegraph_rect,
            .dur = a.windup + 0.30,
            .radius = r_length,
            .width = r_half_width,
            .dir = dir.angle(),
            .to = origin.add(dir.mul(r_length)),
            .team = u.team,
            .color = a.color,
        });
    } else if (h.cast.slot >= 4) {
        d.u[u_w_tele] = 0;
        d.u[u_r_tele] = 0;
    }

    // E rapid fireballs & terrain-crossing flight
    if (d.f[f_e_t] > 0) {
        if (c.effect.blocksMove(b)) {
            d.f[f_e_t] = 0;
            d.u[u_e_moving] = 0;
            if (!d.ent[3].isNone()) {
                clearMarkBuff(g, e, d.ent[3], e_reticle_mark_val);
                d.ent[3] = .none;
            }
            if (!g.nav.walkable(pos.p)) {
                m.dash_t = 0;
                pos.p = g.nav.snap(pos.p);
            }
        } else {
            d.f[f_e_t] = @max(0, d.f[f_e_t] - c.dt);
            const cur_tgt = lowestHpEnemy(g, e, pos.p, e_range);
            if (!d.ent[3].isNone() and !d.ent[3].eql(cur_tgt)) {
                clearMarkBuff(g, e, d.ent[3], e_reticle_mark_val);
            }
            d.ent[3] = cur_tgt;
            if (!cur_tgt.isNone()) {
                setMarkBuff(g, e, cur_tgt, e_reticle_mark_val, 0.20);
            }
            d.f[f_e_fire_cd] -= c.dt;
            if (d.f[f_e_fire_cd] <= 0) {
                const bolts: f32 = 5.0 + @as(f32, @floatFromInt(d.u[u_e_rank])) + @floor(st.crit * 4.0);
                d.f[f_e_fire_cd] = e_dur / bolts;
                fireEBolt(g, e, h);
            }

            if (d.u[u_e_moving] != 0) {
                const dest = d.pt[0];
                const delta = dest.sub(pos.p);
                const spd = st.ms;
                if (delta.len() <= @max(15.0, spd * c.dt) and g.nav.walkable(dest) and !map.wall(dest)) {
                    d.u[u_e_moving] = 0;
                    m.dash_t = 0;
                } else if (delta.len() <= spd * c.dt) {
                    pos.p = dest;
                    d.u[u_e_moving] = 0;
                    m.dash_t = c.dt * 2.0;
                    m.dash_vel = Vec2.fromAngle(pos.face).mul(0.01);
                    m.dash_slot = 255;
                } else if (g.nav.walkable(pos.p) and g.nav.walkable(dest) and !map.wall(dest) and g.nav.los(pos.p, dest)) {
                    d.u[u_e_moving] = 0;
                    m.dash_t = 0;
                    if (g.w.get(e, .order)) |o| {
                        if (o.kind == .idle) o.* = .{ .kind = .move, .point = dest };
                    }
                } else {
                    m.dash_t = c.dt * 2.0;
                    m.dash_vel = delta.norm().mul(spd);
                    m.dash_slot = 255;
                }
            } else if (!g.nav.walkable(pos.p)) {
                m.dash_t = c.dt * 2.0;
                m.dash_vel = Vec2.fromAngle(pos.face).mul(0.01);
                m.dash_slot = 255;
            }

            if (d.f[f_e_t] <= 0) {
                d.u[u_e_moving] = 0;
                if (!d.ent[3].isNone()) {
                    clearMarkBuff(g, e, d.ent[3], e_reticle_mark_val);
                    d.ent[3] = .none;
                }
                if (!g.nav.walkable(pos.p)) {
                    m.dash_t = 0;
                    pos.p = g.nav.snap(pos.p);
                }
            }
        }
    }

    // R sweeping dragon-breath wave
    if (d.f[f_r_wave_t] > 0) {
        const origin = d.pt[1];
        const dir = d.pt[2];
        const perp = Vec2.init(-dir.y, dir.x);
        const prev_dist = d.f[f_r_dist];
        const next_dist = @min(r_length, prev_dist + r_wave_speed * c.dt);
        d.f[f_r_dist] = next_dist;
        d.f[f_r_wave_t] = @max(0, d.f[f_r_wave_t] - c.dt);

        if (d.u[u_r_healed] == 0 and next_dist >= r_back_offset) {
            d.u[u_r_healed] = 1;
            _ = c.effect.healUnit(g, e, e, d.f[f_r_heal]);
            g.emit(.{ .area = .{ .p = pos.p, .dir = dir.angle(), .radius = 140, .a = &def.abilities[3], .src = e, .variant = 0 } });
        }

        const seg_a = origin.add(dir.mul(@max(0.0, prev_dist - 40.0)));
        const seg_b = origin.add(dir.mul(next_dist));
        var tq = g.w.query(&.{ .unit, .pos, .health });
        while (tq.next()) |tr| {
            const du = tr.get(.unit);
            if (du.kind.structure() or !g.targetable(tr.e, u.team)) continue;
            if (c.kits.realmIsolated(g, e, tr.e)) continue;
            if (hasMarkBuff(g, e, tr.e, r_hit_mark_val)) continue;
            const dp = tr.get(.pos).p;
            if (Vec2.segDist(dp, seg_a, seg_b) > r_half_width + du.radius) continue;
            setMarkBuff(g, e, tr.e, r_hit_mark_val, 1.8);
            const in_center = @abs(dp.sub(origin).dot(perp)) <= r_center_half_width + du.radius;
            const final_dmg = if (in_center) d.f[f_r_dmg] * 1.5 else d.f[f_r_dmg];
            g.hit(.{
                .src = e,
                .dst = tr.e,
                .amount = final_dmg,
                .dtype = .magic,
                .flags = .{ .ability = true, .proc = true },
                .style = .ult_burst,
            });
            if (in_center) _ = c.effect.applyCc(g, e, tr.e, .slow, 2.0, 0.40);
            if (du.kind == .hero) {
                d.perm_u +|= 1;
                g.emit(.{ .area = .{ .p = dp, .dir = dir.angle(), .radius = 180, .a = &def.abilities[3], .src = e, .variant = 1 } });
            }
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
                    triggerElderExecute(g, e, tgt, thp.hp);
                    d.f[i] = 0;
                    d.ent[i] = .none;
                    continue;
                }
            }
        }
        if (d.f[i] <= 0) {
            clearMarkBuff(g, e, tgt, q_burn_mark_val);
            d.ent[i] = .none;
        }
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
            const q_var = qVfxVariant(stacks);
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
                    .vfx_slot = 0,
                    .vfx_variant = q_var,
                    .hit_style = .bolt_magic,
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
                    .vfx_slot = 0,
                    .vfx_variant = q_var,
                    .hit_style = .bolt_magic,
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
                .vfx_slot = 1,
            });
        },
        2 => {
            d.f[f_e_t] = e_dur;
            d.f[f_e_fire_cd] = 0;
            d.u[u_e_rank] = ctx.spell.rank;
            d.u[u_e_stacked] = 0;
            if (ctx.cursor.dist(p) > 25.0) {
                d.pt[0] = clampMapPos(ctx.cursor);
                d.u[u_e_moving] = 1;
            } else {
                d.u[u_e_moving] = 0;
            }
            if (g.w.get(e, .buffs)) |b| {
                b.add(.{ .kind = .ms, .value = a.ms_pct, .time = e_dur, .src = e });
            }
        },
        3 => {
            const dir = c.dirTo(p, ctx.cursor);
            const origin = p.sub(dir.mul(r_back_offset));
            d.pt[1] = origin;
            d.pt[2] = dir;
            d.f[f_r_wave_t] = r_length / r_wave_speed;
            d.f[f_r_dist] = 0;
            d.f[f_r_dmg] = ctx.dmg + 0.50 * @as(f32, @floatFromInt(stacks));
            d.f[f_r_heal] = 100.0 + 35.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + 0.50 * ctx.stats.ad + 0.75 * ctx.stats.ap;
            d.u[u_r_healed] = 0;

            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = u.team,
                .start = origin,
                .dir = dir,
                .speed = r_wave_speed,
                .range = r_length,
                .width = r_half_width,
                .dmg = 0,
                .dtype = .magic,
                .flags = .{},
                .ability = a,
                .color = a.color,
                .size = 120,
                .blockable = false,
                .reflectable = false,
                .no_collide = true,
                .vfx_slot = 3,
                .vfx_variant = 0,
            });
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = u.team,
                .start = origin.sub(dir.mul(40.0)),
                .dir = dir,
                .speed = r_wave_speed,
                .range = r_length + 40.0,
                .width = r_center_half_width,
                .dmg = 0,
                .dtype = .magic,
                .flags = .{},
                .ability = a,
                .color = style.vfx_pal.violet,
                .size = 90,
                .blockable = false,
                .reflectable = false,
                .no_collide = true,
                .vfx_slot = 3,
                .vfx_variant = 1,
            });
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
            const base_dir = c.dirTo(c.posOf(g, src), dst_pos);

            // 25+ stacks: AoE splash around target
            if (stacks >= 25) {
                g.emit(.{ .area = .{
                    .p = dst_pos,
                    .dir = base_dir.angle(),
                    .radius = q_splash_radius,
                    .a = &def.abilities[0],
                    .src = src,
                    .variant = if (stacks >= 225) 2 else 1,
                } });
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
                const q_var = qVfxVariant(stacks);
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
                        .vfx_slot = 0,
                        .vfx_variant = q_var,
                        .hit_style = .bolt_magic,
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
                    addBurnTarget(g, src, h, dst, burn_total / q_burn_dur);
                }
            }
        }

        // Execute threshold check on primary and splash Q hits
        if (stacks >= 225 and !tu.kind.structure()) {
            if (g.w.get(dst, .health)) |thp| {
                const exec_frac = executeThreshold(stacks);
                if (thp.hp > 0 and thp.hp <= thp.max * exec_frac) {
                    triggerElderExecute(g, src, dst, thp.hp);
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
            g.emit(.{ .area = .{
                .p = dst_pos,
                .dir = c.dirTo(c.posOf(g, src), dst_pos).angle(),
                .radius = w_exp_radius,
                .a = &def.abilities[1],
                .src = src,
            } });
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

    // W emits telegraph_rect during windup, slows & explodes on hero hit
    const m = g.spawnMinion(.melee, 1, 1, .{ .x = 6950, .y = 7050 }, false);
    const m_hp0 = g.w.get(m, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6850, .y = 7000 } } });
    c.runSim(g, 0.1);
    var saw_w_tele = false;
    var wfq = g.w.query(&.{.fx});
    while (wfq.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect) {
        saw_w_tele = true;
    };
    try std.testing.expect(saw_w_tele);
    c.runSim(g, 0.8);
    try std.testing.expect(g.w.get(m, .health).?.hp < m_hp0);

    // 225+ stacks Q burn + execute below 6.5%+ HP (emits sky_drop execute ray)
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

    // R emits telegraph_rect during windup, then wave sweeps to heal Smolder & damage enemies
    const php = g.w.get(p, .health).?;
    php.hp = php.max * 0.5;
    const p_hp_before = php.hp;
    const m3 = g.spawnMinion(.melee, 1, 1, .{ .x = 7100, .y = 7000 }, false);
    const m3_hp0 = g.w.get(m3, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 7100, .y = 7000 } } });
    c.runSim(g, 0.2);
    var saw_r_tele = false;
    var rfq = g.w.query(&.{.fx});
    while (rfq.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect and fr.get(.fx).width == r_half_width) {
        saw_r_tele = true;
    };
    try std.testing.expect(saw_r_tele);
    c.runSim(g, 1.5);
    try std.testing.expect(g.w.get(p, .health).?.hp > p_hp_before);
    if (g.w.get(m3, .health)) |hp3| try std.testing.expect(hp3.hp < m3_hp0);
}
