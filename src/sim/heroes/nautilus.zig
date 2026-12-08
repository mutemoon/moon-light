//! Nautilus — The Titan of the Depths (诺提勒斯)
const std = @import("std");
const c = @import("common.zig");

const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const tag_w_active: u8 = 33;
const tag_q_pull_tether: u8 = 34;
const tag_q_flight_tether: u8 = 35;

const marker_passive_cd: f32 = 31.0;
const marker_w_dot: f32 = 32.0;
const marker_e_mark: f32 = 33.0;
const marker_r_mark: f32 = 34.0;
const marker_q_pull_dust: f32 = 35.0;
const marker_r_lock: f32 = 36.0;

const u_q_state: usize = 0;
const u_r_state: usize = 1;
const u_e_waves: usize = 2;
const u_cast_tele: usize = 3;
const u_w_shields: usize = 4;
const u_q_pull: usize = 5;

const passive_cd_dur: f32 = 6.0;
const q_range: f32 = 1122;
const q_speed: f32 = 1800;
const q_width: f32 = 80;
const q_stun_dur: f32 = 1.0;
const w_dur: f32 = 6.0;
const w_radius: f32 = 250;
const w_dot_dur: f32 = 2.0;
const e_radius: f32 = 350;
const e_slow_dur: f32 = 1.5;
const r_range: f32 = 825;
const r_speed: f32 = 800;
const r_width: f32 = 120;

pub const def: c.data.HeroDef = .{
    .name = "诺提勒斯",
    .title = "深海泰坦",
    .role = "坦克 / 辅助",
    .lore = "沉入深海的重装巨人，挥舞巨锚拖拽并击飞敌人。",
    .passive = .{ "猛冲重击", "普攻造成 14–128 额外物理伤害并击飞 0.75–1.5 秒（对同一目标 6 秒冷却）。" },
    .base = .{
        .hp = 646,
        .mp = 400,
        .hp_regen = 8.5,
        .mp_regen = 8.6,
        .ad = 61,
        .armor = 39,
        .mr = 32,
        .attack_speed = 0.706,
        .ms = 325,
        .range = 175,
    },
    .per = .{
        .hp = 100,
        .mp = 47,
        .hp_regen = 0.55,
        .mp_regen = 0.5,
        .ad = 3.3,
        .armor = 4.95,
        .mr = 2.05,
        .as_pct = 0.01,
    },
    .projectile_speed = 0,
    .visual_base = .warden,
    .skill_order = .{ 2, 1, 0 },
    .build = &.{ .dorans_shield, .merc_treads, .heartsteel, .sunfire_aegis, .thornmail, .jaksho },
    .abilities = .{
        .{
            .name = "疏浚之线",
            .desc = "投掷巨锚，命中敌人造成 85/130/175/220/265 (+90% AP) 魔法伤害、眩晕 1 秒并双向拖拽；命中地形返还 50% 冷却与法力。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 14,
            .cd_per = 1,
            .mana = 60,
            .dmg = 85,
            .dmg_per = 45,
            .ap = 0.90,
            .dtype = .magic,
            .range = q_range,
            .radius = q_width,
            .speed = q_speed,
            .windup = 0.25,
            .recover = 0.15,
            .cc = .stun,
            .cc_dur = q_stun_dur,
        },
        .{
            .name = "泰坦的愤怒",
            .desc = "获得 50–90 (+8–12% 最大生命) 护盾，持续期间普攻对目标周围 250 造成 30–70 (+40% AP) 持续魔法伤害。",
            .kind = .special,
            .style = .buff_shield,
            .cd = 12,
            .mana = 60,
            .dmg = 30,
            .dmg_per = 10,
            .ap = 0.40,
            .dtype = .magic,
            .range = w_radius,
            .radius = w_radius,
            .shield = 50,
            .shield_per = 10,
            .buff_dur = w_dur,
            .windup = 0,
            .recover = 0.05,
        },
        .{
            .name = "潮汐",
            .desc = "发出三波水浪爆炸，造成 55/90/125/160/195 (+50% AP) 魔法伤害并减速 30–50%，持续 1.5 秒。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 7,
            .cd_per = 0.5,
            .mana = 50,
            .dmg = 55,
            .dmg_per = 35,
            .ap = 0.50,
            .dtype = .magic,
            .range = e_radius,
            .radius = e_radius,
            .windup = 0.25,
            .recover = 0.15,
            .cc = .slow,
            .cc_amt = 0.30,
            .cc_dur = e_slow_dur,
        },
        .{
            .name = "深渊处刑",
            .desc = "发射深渊导弹追踪敌方目标，沿途造成 125/175/225 (+40% AP) 魔法伤害，命中主目标造成 150/275/400 (+80% AP) 魔法伤害并击飞 1/1.5/2 秒。",
            .kind = .special,
            .style = .ult_control,
            .cd = 120,
            .cd_per = 20,
            .mana = 100,
            .dmg = 150,
            .dmg_per = 125,
            .ap = 0.80,
            .dtype = .magic,
            .range = r_range,
            .radius = r_width,
            .speed = r_speed,
            .windup = 0.35,
            .recover = 0.15,
            .cc = .knockup,
            .cc_dur = 1.0,
        },
    },
};

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    const sp = c.spellbook.resolveSlot(h, slot);
    if (sp.is_override) return c.spellbook.effectiveManaCost(sp);
    const r = c.rankIdx(h.rank[slot], 5);
    return switch (slot) {
        0 => 60,
        1 => 60,
        2 => 50 + 10 * @as(f32, @floatFromInt(r)),
        3 => 100,
        else => 0,
    };
}

fn hasBuffMarker(g: *const Game, owner: Entity, dst: Entity, marker: f32) bool {
    const b = g.w.get(dst, .buffs) orelse return false;
    for (b.list) |x| {
        if (x.kind == .stats and x.time > 0 and x.src.eql(owner) and @abs(x.value - marker) < 0.25) return true;
    }
    return false;
}

fn addBuffMarker(g: *Game, owner: Entity, dst: Entity, marker: f32, dur: f32, payload: f32) void {
    const b = g.w.get(dst, .buffs) orelse return;
    b.add(.{ .kind = .stats, .value = marker, .time = dur, .dur = payload, .src = owner });
}

fn clearBuffMarker(g: *Game, owner: Entity, dst: Entity, marker: f32) void {
    const b = g.w.get(dst, .buffs) orelse return;
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(owner) and @abs(x.value - marker) < 0.25) x.* = .{};
    }
    b.settle();
}

fn findWActive(g: *const Game, e: Entity) ?f32 {
    const hp = g.w.get(e, .health) orelse return null;
    if (hp.shield <= 0) return null;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.left > 0 and f.tag == tag_w_active and f.owner.eql(e)) {
            return f.heal;
        }
    }
    return null;
}

fn findRTarget(g: *Game, src: Entity, cursor: ?Vec2, range: f32) Entity {
    const origin = c.posOf(g, src);
    const team = c.teamOf(g, src);
    const ref_p = cursor orelse origin;

    var best_hero: Entity = .none;
    var best_hero_d: f32 = std.math.floatMax(f32);
    var best_unit: Entity = .none;
    var best_unit_d: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.targetable(r.e, team)) continue;
        if (c.kits.realmIsolated(g, src, r.e)) continue;
        const p = r.get(.pos).p;
        if (p.dist(origin) - u.radius > range) continue;
        const d = p.dist(ref_p);
        if (u.kind == .hero) {
            if (d < best_hero_d) {
                best_hero_d = d;
                best_hero = r.e;
            }
        } else if (d < best_unit_d) {
            best_unit_d = d;
            best_unit = r.e;
        }
    }
    return if (!best_hero.isNone()) best_hero else best_unit;
}

pub fn canCast(g: *Game, e: Entity, h: *const c.comp.Hero, slot: u8, cursor: ?Vec2) bool {
    if (slot == 3 and !c.spellbook.resolveSlot(h, slot).is_override) {
        return !findRTarget(g, e, cursor, r_range).isNone();
    }
    return true;
}

pub fn empoweredAttack(g: *const Game, e: Entity, _: *const c.comp.Hero) bool {
    if (findWActive(g, e) != null) return true;
    if (g.w.get(e, .attack)) |at| {
        if (!at.target.isNone() and !hasBuffMarker(g, e, at.target, marker_passive_cd)) return true;
    }
    return false;
}

fn isProjKilled(g: *const Game, proj: Entity) bool {
    if (proj.isNone()) return false;
    for (g.w.dead.items) |de| {
        if (de.eql(proj)) return true;
    }
    return false;
}

fn isProjGone(g: *const Game, proj: Entity) bool {
    return g.w.get(proj, .proj) == null or isProjKilled(g, proj);
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (flags.proc or tu.kind.structure()) return;
    if (!flags.basic) {
        if (flags.ability) {
            if (h.kit.dyn.u[u_q_state] == 1 and isProjKilled(g, h.kit.dyn.ent[0])) {
                if (g.w.get(h.kit.dyn.ent[0], .pos)) |ppos| {
                    if (ppos.p.dist(c.posOf(g, dst)) <= q_width + tu.radius + q_speed * c.dt + 4.0) {
                        h.kit.dyn.ent[3] = dst;
                    }
                }
            }
            if (h.kit.dyn.u[u_r_state] == 1 and dst.eql(h.kit.dyn.ent[2]) and isProjKilled(g, h.kit.dyn.ent[1])) {
                if (g.w.get(h.kit.dyn.ent[1], .pos)) |ppos| {
                    if (ppos.p.dist(c.posOf(g, dst)) <= r_speed * c.dt + 4.0) {
                        h.kit.dyn.f[7] = 1;
                    }
                }
            }
        }
        return;
    }
    const team = c.teamOf(g, src);

    // Passive: Staggering Blow (bonus physical dmg + knockup, 6s per-target CD)
    if (!hasBuffMarker(g, src, dst, marker_passive_cd)) {
        const bonus_dmg = c.effect.levelLerp(h.level, 14.0, 128.0);
        const knock_dur = c.effect.levelLerp(h.level, 0.75, 1.5);
        g.hit(.{ .src = src, .dst = dst, .amount = bonus_dmg, .dtype = .physical, .flags = .{ .proc = true } });
        _ = c.effect.applyCc(g, src, dst, .knockup, knock_dur, 0);
        addBuffMarker(g, src, dst, marker_passive_cd, passive_cd_dur, 0);
        g.fx(c.posOf(g, dst), .{ .kind = .burst, .dur = 0.3, .radius = 85, .color = c.data.hero(.nautilus).color });
    }

    // W: Titan's Wrath AoE DoT while shield is active
    if (findWActive(g, src)) |dot_total| {
        const center = c.posOf(g, dst);
        const hits = c.effect.queryCircle(g, src, team, center, w_radius, .{});
        for (hits.slice()) |t| {
            g.hit(.{ .src = src, .dst = t, .amount = dot_total * 0.5, .dtype = .magic, .flags = .{ .proc = true }, .style = .buff_shield });
            clearBuffMarker(g, src, t, marker_w_dot);
            addBuffMarker(g, src, t, marker_w_dot, 1.0 + 2.0 * c.dt, dot_total * 0.5);
        }
        const dir = c.dirTo(c.posOf(g, src), center);
        g.emit(.{ .area = .{ .p = center, .dir = dir.angle(), .radius = w_radius, .a = &def.abilities[1], .src = src } });
    }
}

fn triggerEWave(g: *Game, e: Entity, team: u8, center: Vec2, inner_r: f32, outer_r: f32, dmg: f32, slow_amt: f32, variant: u8) void {
    const hits = c.effect.queryRing(g, e, team, center, inner_r, outer_r, .{});
    for (hits.slice()) |dst| {
        const repeat = hasBuffMarker(g, e, dst, marker_e_mark);
        const dealt = if (repeat) dmg * 0.5 else dmg;
        g.hit(.{ .src = e, .dst = dst, .amount = dealt, .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
        _ = c.effect.applyCc(g, e, dst, .slow, e_slow_dur, slow_amt);
        if (!repeat) addBuffMarker(g, e, dst, marker_e_mark, 0.75, 0);
    }
    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = outer_r, .a = &def.abilities[2], .src = e, .variant = variant } });
}

fn hitsStructure(g: *Game, p: Vec2) bool {
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or !u.kind.structure()) continue;
        if (r.get(.pos).p.dist(p) <= u.radius + 30.0) return true;
    }
    return false;
}

fn emitCastTelegraph(g: *Game, e: Entity, h: *c.comp.Hero, team: u8, origin: Vec2) void {
    if (h.cast.slot >= 4) {
        h.kit.dyn.u[u_cast_tele] = 0;
        if (h.kit.dyn.u[u_r_state] == 0 and !h.kit.dyn.ent[2].isNone()) {
            clearBuffMarker(g, e, h.kit.dyn.ent[2], marker_r_lock);
            h.kit.dyn.ent[2] = .none;
        }
        return;
    }
    if (h.kit.dyn.u[u_cast_tele] == h.cast.slot + 1 or h.cast.t <= 0) return;
    h.kit.dyn.u[u_cast_tele] = h.cast.slot + 1;
    const dur = h.cast.t + c.dt;
    const tele_col = c.data.hero(.nautilus).color;
    switch (h.cast.slot) {
        0 => {
            const dir = c.dirTo(origin, h.cast.at);
            g.fx(origin, .{
                .kind = .telegraph_rect,
                .dur = dur,
                .radius = q_range,
                .width = q_width,
                .dir = dir.angle(),
                .to = origin.add(dir.mul(q_range)),
                .team = team,
                .color = tele_col,
            });
        },
        2 => g.fx(origin, .{
            .kind = .telegraph_ring,
            .dur = dur,
            .radius = e_radius,
            .team = team,
            .color = tele_col,
        }),
        3 => {
            const tgt = findRTarget(g, e, h.cast.at, r_range + 200.0);
            if (!tgt.isNone()) {
                h.kit.dyn.ent[2] = tgt;
                addBuffMarker(g, e, tgt, marker_r_lock, dur + 2.5, 0);
                g.fx(c.posOf(g, tgt), .{
                    .kind = .telegraph_ring,
                    .dur = dur,
                    .radius = 120,
                    .inner = 58,
                    .team = team,
                    .color = tele_col,
                });
            }
        },
        else => {},
    }
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const team = c.teamOf(g, e);
    const origin = c.posOf(g, e);
    const my_hp = g.w.get(e, .health);

    emitCastTelegraph(g, e, h, team, origin);

    // W active shield field & Q pull tether maintenance
    var has_q_tether = false;
    var has_w_field = false;
    for (&g.fields.list) |*f| {
        if (!f.owner.eql(e) or f.left <= 0) continue;
        if (f.kind == .ground_zone and f.tag == tag_w_active) {
            if (my_hp == null or my_hp.?.shield <= 0) {
                f.* = .{};
            } else {
                has_w_field = true;
            }
        } else if (f.kind == .tether and f.tag == tag_q_pull_tether) {
            if (f.left <= c.dt * 1.5 or (!f.static_target and g.aliveUnit(f.target) == null)) {
                f.* = .{};
            } else {
                has_q_tether = true;
            }
        } else if (f.kind == .tether and f.tag == tag_q_flight_tether) {
            if (f.left <= c.dt * 1.5 or h.kit.dyn.u[u_q_state] != 1 or isProjGone(g, h.kit.dyn.ent[0])) {
                f.* = .{};
            }
        }
    }
    h.kit.dyn.u[u_w_shields] = if (has_w_field) 4 else 0;
    h.kit.dyn.u[u_q_pull] = if (has_q_tether) 1 else 0;

    // W DoT delayed second tick stored on target buffs
    var bq = g.w.query(&.{ .unit, .buffs });
    while (bq.next()) |br| {
        if (!br.get(.unit).alive) continue;
        const bs = br.get(.buffs);
        var rem_dot: f32 = 0;
        var clear_dot = false;
        for (&bs.list) |*bx| {
            if (bx.kind == .stats and bx.src.eql(e) and @abs(bx.value - marker_w_dot) < 0.25 and bx.time <= c.dt + 1e-4) {
                rem_dot = bx.dur;
                bx.* = .{};
                clear_dot = true;
            }
        }
        if (clear_dot) {
            bs.settle();
            if (rem_dot > 0) g.hit(.{ .src = e, .dst = br.e, .amount = rem_dot, .dtype = .magic, .flags = .{ .proc = true }, .style = .buff_shield });
        }
    }

    // E staggered wave 2 (0.25s) and wave 3 (0.50s)
    if (h.kit.dyn.u[u_e_waves] != 0) {
        const e_center = h.kit.dyn.pt[2];
        const e_dmg = h.kit.dyn.f[3];
        const e_slow = h.kit.dyn.f[4];
        if ((h.kit.dyn.u[u_e_waves] & 1) != 0) {
            h.kit.dyn.f[1] -= c.dt;
            if (h.kit.dyn.f[1] <= 0) {
                h.kit.dyn.u[u_e_waves] &= ~@as(u8, 1);
                triggerEWave(g, e, team, e_center, 150, 265, e_dmg, e_slow, 2);
            }
        }
        if ((h.kit.dyn.u[u_e_waves] & 2) != 0) {
            h.kit.dyn.f[2] -= c.dt;
            if (h.kit.dyn.f[2] <= 0) {
                h.kit.dyn.u[u_e_waves] &= ~@as(u8, 2);
                triggerEWave(g, e, team, e_center, 240, e_radius, e_dmg, e_slow, 3);
            }
        }
    }

    // Q: Dredge Line flight (terrain collision + enemy hit pull/tether)
    if (h.kit.dyn.u[u_q_state] == 1) {
        const q_proj = h.kit.dyn.ent[0];
        const dir = h.kit.dyn.pt[0];
        if (!isProjGone(g, q_proj)) {
            const ppos = g.w.get(q_proj, .pos).?;
            const from = h.kit.dyn.pt[1];
            const to = ppos.p;
            const seg_len = to.dist(from);
            var hit_wall = false;
            var last_walkable = from;
            var s_dist: f32 = 20.0;
            while (s_dist <= seg_len + 0.1) : (s_dist += 20.0) {
                const sample = from.add(dir.mul(@min(s_dist, seg_len)));
                const travelled = h.kit.dyn.f[0] + @min(s_dist, seg_len);
                if (travelled >= 75.0 and (!g.nav.walkable(sample) or hitsStructure(g, sample))) {
                    hit_wall = true;
                    break;
                }
                last_walkable = sample;
            }
            if (hit_wall) {
                g.w.kill(q_proj);
                h.kit.dyn.ent[0] = .none;
                h.kit.dyn.u[u_q_state] = 0;
                g.fields.clearSlot(g, e, 0);
                const pull_d = origin.dist(last_walkable);
                if (pull_d > 30.0) {
                    _ = c.effect.dashUnit(g, e, .{
                        .cursor = last_walkable,
                        .range = pull_d,
                        .speed = 1600.0,
                        .wall_mode = .stop_at_wall,
                    });
                    const pull_dur = @max(0.12, pull_d / 1600.0);
                    if (g.fields.spawnTether(e, .none, team, origin.lerp(last_walkable, 0.5), 2500.0, pull_dur + c.dt, 0, .magic)) |tidx| {
                        g.fields.list[tidx].slot = 0;
                        g.fields.list[tidx].tag = tag_q_pull_tether;
                        g.fields.list[tidx].p2 = last_walkable;
                        g.fields.list[tidx].static_target = true;
                        g.fields.list[tidx].resolve_pull = false;
                        h.kit.dyn.u[u_q_pull] = 1;
                    }
                }
                h.cd[0] *= 0.5;
                const max_mp: f32 = if (g.w.get(e, .stats)) |st| st.mp else h.mp + 30.0;
                h.mp = @min(max_mp, h.mp + 30.0);
                g.emit(.{ .area = .{ .p = last_walkable, .dir = dir.angle(), .radius = 90, .a = &def.abilities[0], .src = e } });
            } else {
                h.kit.dyn.pt[1] = to;
                h.kit.dyn.f[0] += seg_len;
                for (&g.fields.list) |*f| {
                    if (f.kind == .tether and f.owner.eql(e) and f.tag == tag_q_flight_tether and f.left > 0) {
                        f.p2 = to;
                        break;
                    }
                }
            }
        } else {
            g.fields.clearSlot(g, e, 0);
            var hooked = h.kit.dyn.ent[3];
            if (hooked.isNone()) {
                for (g.events.items) |ev| {
                    if (ev == .damage and ev.damage.src.eql(e) and ev.damage.style == .bolt_magic) {
                        hooked = ev.damage.dst;
                        break;
                    }
                }
            }
            if (!hooked.isNone() and g.aliveUnit(hooked) != null) {
                const tp = c.posOf(g, hooked);
                const dist = origin.dist(tp);
                const half = dist * 0.5;
                const speed = @max(1200.0, half / 0.35);
                if (half > 30.0) {
                    c.effect.displaceUnit(g, hooked, origin, -half);
                    _ = c.effect.dashUnit(g, e, .{ .cursor = tp, .range = half, .speed = speed, .wall_mode = .stop_at_wall });
                    const pull_dur = @max(0.25, @min(0.45, half / @min(speed, 1500.0)));
                    addBuffMarker(g, e, hooked, marker_q_pull_dust, pull_dur + 0.08, 0);
                    g.fields.clearSlot(g, e, 0);
                    if (g.fields.spawnTether(e, hooked, team, origin.lerp(tp, 0.5), 2500.0, pull_dur + c.dt, 0, .magic)) |tidx| {
                        g.fields.list[tidx].slot = 0;
                        g.fields.list[tidx].tag = tag_q_pull_tether;
                        g.fields.list[tidx].resolve_pull = false;
                        h.kit.dyn.u[u_q_pull] = 1;
                    }
                }
                g.emit(.{ .area = .{ .p = tp, .dir = dir.angle(), .radius = 120, .a = &def.abilities[0], .src = e } });
            }
            h.kit.dyn.u[u_q_state] = 0;
            h.kit.dyn.ent[0] = .none;
            h.kit.dyn.ent[3] = .none;
        }
    }

    // R: Depth Charge homing missile knockup trail & final explosion
    if (h.kit.dyn.u[u_r_state] == 1) {
        const r_proj = h.kit.dyn.ent[1];
        const tgt = h.kit.dyn.ent[2];
        const pass_dmg = h.kit.dyn.f[5];
        const knock_dur = h.kit.dyn.f[6];

        if (!isProjGone(g, r_proj)) {
            const ppos = g.w.get(r_proj, .pos).?;
            const prev_p = h.kit.dyn.pt[3];
            const cur_p = ppos.p;
            h.kit.dyn.pt[3] = cur_p;

            var uq = g.w.query(&.{ .unit, .pos, .health });
            while (uq.next()) |ur| {
                const u = ur.get(.unit);
                if (ur.e.eql(tgt) or u.kind.structure() or !g.targetable(ur.e, team)) continue;
                if (c.kits.realmIsolated(g, e, ur.e)) continue;
                const up = ur.get(.pos).p;
                if (Vec2.segDist(up, prev_p, cur_p) <= r_width + u.radius) {
                    if (!hasBuffMarker(g, e, ur.e, marker_r_mark)) {
                        g.hit(.{ .src = e, .dst = ur.e, .amount = pass_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
                        _ = c.effect.applyCc(g, e, ur.e, .knockup, knock_dur, 0);
                        addBuffMarker(g, e, ur.e, marker_r_mark, 2.5, 0);
                    }
                }
            }
        } else {
            var hit_main = h.kit.dyn.f[7] > 0.5;
            if (!hit_main) {
                for (g.events.items) |ev| {
                    if (ev == .damage and ev.damage.src.eql(e) and ev.damage.dst.eql(tgt) and ev.damage.style == .ult_control) {
                        hit_main = true;
                        break;
                    }
                }
            }
            if (hit_main and g.w.valid(tgt) and g.w.has(tgt, .pos)) {
                const tp = c.posOf(g, tgt);
                if (g.aliveUnit(tgt) != null) _ = c.effect.applyCc(g, e, tgt, .knockup, knock_dur, 0);
                const splash = c.effect.queryCircle(g, e, team, tp, 200.0, .{ .exclude = tgt });
                for (splash.slice()) |stgt| {
                    if (!hasBuffMarker(g, e, stgt, marker_r_mark)) {
                        g.hit(.{ .src = e, .dst = stgt, .amount = pass_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
                        _ = c.effect.applyCc(g, e, stgt, .knockup, knock_dur, 0);
                    }
                }
                g.emit(.{ .area = .{ .p = tp, .dir = 0, .radius = 200.0, .a = &def.abilities[3], .src = e } });
            }
            if (g.w.valid(tgt)) clearBuffMarker(g, e, tgt, marker_r_lock);
            h.kit.dyn.u[u_r_state] = 0;
            h.kit.dyn.ent[1] = .none;
            h.kit.dyn.ent[2] = .none;
            h.kit.dyn.f[7] = 0;
        }
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const team = c.teamOf(g, e);
    const origin = c.posOf(g, e);
    const u = g.w.get(e, .unit) orelse return;
    const r_idx = c.rankIdx(ctx.spell.rank, 5);
    const ap = ctx.stats.ap;

    switch (ctx.spell.origin_slot) {
        0 => {
            // Q: Dredge Line — linear iron anchor projectile with tether
            const dir = c.dirTo(origin, ctx.cursor);
            const start = origin.add(dir.mul(u.radius));
            const proj = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = team,
                .start = start,
                .dir = dir,
                .speed = q_speed,
                .range = q_range,
                .width = q_width,
                .dmg = ctx.dmg,
                .dtype = .magic,
                .pierce = false,
                .ability = &def.abilities[0],
                .color = ctx.spell.def.color,
                .size = 44,
                .stop_on_wall = false,
            });
            h.kit.dyn.ent[0] = proj;
            h.kit.dyn.ent[3] = .none;
            h.kit.dyn.u[u_q_state] = 1;
            h.kit.dyn.pt[0] = dir;
            h.kit.dyn.pt[1] = start;
            h.kit.dyn.f[0] = 0;
            g.fields.clearSlot(g, e, 0);
            if (g.fields.spawnTether(e, .none, team, origin.lerp(start, 0.5), q_range + 400.0, q_range / q_speed + 0.15, 0, .magic)) |tidx| {
                g.fields.list[tidx].slot = 0;
                g.fields.list[tidx].tag = tag_q_flight_tether;
                g.fields.list[tidx].p2 = start;
                g.fields.list[tidx].static_target = true;
                g.fields.list[tidx].resolve_pull = false;
            }
        },
        1 => {
            // W: Titan's Wrath — Max-HP shield + 6s AoE DoT buff on basic attacks
            const max_hp = if (g.w.get(e, .health)) |hp| hp.max else ctx.stats.hp;
            const shield_base = 50.0 + 10.0 * @as(f32, @floatFromInt(r_idx));
            const shield_pct = 0.08 + 0.01 * @as(f32, @floatFromInt(r_idx));
            const shield_amt = shield_base + shield_pct * max_hp;
            const dot_dmg = ctx.dmg;

            c.effect.shieldUnit(g, e, shield_amt, w_dur);
            if (g.w.get(e, .buffs)) |bf| {
                for (&bf.list) |*bx| {
                    if (bx.kind == .shield and bx.src.isNone() and bx.time > 0) bx.src = e;
                }
            }
            g.fields.clearSlot(g, e, 1);
            if (g.fields.spawnGroundZone(e, team, origin, 130.0, w_dur, 999.0, 0, .magic)) |idx| {
                g.fields.list[idx].tag = tag_w_active;
                g.fields.list[idx].slot = 1;
                g.fields.list[idx].follow_owner = true;
                g.fields.list[idx].heal = dot_dmg;
            }
            h.kit.dyn.u[u_w_shields] = 4;
            if (g.w.get(e, .attack)) |at| at.cd = 0;
        },
        2 => {
            // E: Riptide — 3 waves of explosions + 30-50% slow for 1.5s
            const slow_amt = 0.30 + 0.05 * @as(f32, @floatFromInt(r_idx));
            const dmg = ctx.dmg;
            triggerEWave(g, e, team, origin, 0, 175, dmg, slow_amt, 1);

            h.kit.dyn.pt[2] = origin;
            h.kit.dyn.f[1] = 0.25;
            h.kit.dyn.f[2] = 0.50;
            h.kit.dyn.f[3] = dmg;
            h.kit.dyn.f[4] = slow_amt;
            h.kit.dyn.u[u_e_waves] = 0b11;
        },
        3 => {
            // R: Depth Charge — homing depth charge missile knocking up pass-through and primary target
            const tgt = findRTarget(g, e, ctx.cursor, r_range + 200.0);
            if (tgt.isNone()) return;
            const r3 = c.rankIdx(ctx.spell.rank, 3);
            const pass_dmg = 125.0 + 50.0 * @as(f32, @floatFromInt(r3)) + 0.40 * ap;
            const knock_dur = 1.0 + 0.5 * @as(f32, @floatFromInt(r3));

            const proj = c.projectile.spawnHoming(g, .{
                .src = e,
                .team = team,
                .start = origin,
                .target = tgt,
                .speed = r_speed,
                .dmg = ctx.dmg,
                .dtype = .magic,
                .ability = &def.abilities[3],
                .color = ctx.spell.def.color,
                .size = 60,
                .blockable = false,
                .reflectable = false,
            });
            h.kit.dyn.ent[1] = proj;
            h.kit.dyn.ent[2] = tgt;
            h.kit.dyn.u[u_r_state] = 1;
            h.kit.dyn.pt[3] = origin;
            h.kit.dyn.f[5] = pass_dmg;
            h.kit.dyn.f[6] = knock_dur;
            h.kit.dyn.f[7] = 0;
            clearBuffMarker(g, e, tgt, marker_r_lock);
            addBuffMarker(g, e, tgt, marker_r_lock, 4.0, 0);
        },
        else => {},
    }
}

pub fn aiCombo(g: *Game, e: Entity, _: *c.comp.Hero, _: *c.data.Stats, p: Vec2, slot: u8, a: *const c.data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        3 => {
            if (dist <= a.range * 0.95 and (ehp.hp < ehp.max * 0.9 or my_hp.hp < my_hp.max * 0.7)) {
                g.command(e, .{ .cast = .{ .slot = slot, .at = tp } });
                return true;
            }
        },
        0 => {
            if (dist > 200 and dist <= a.range * 0.92) {
                g.command(e, .{ .cast = .{ .slot = slot, .at = tp.add(vel.mul(dist / q_speed)) } });
                return true;
            }
        },
        1 => {
            if (dist <= 350 or my_hp.hp < my_hp.max * 0.8) {
                g.command(e, .{ .cast = .{ .slot = slot, .at = p } });
                return true;
            }
        },
        2 => {
            if (dist <= a.range * 0.9) {
                g.command(e, .{ .cast = .{ .slot = slot, .at = p } });
                return true;
            }
        },
        else => {},
    }
    return false;
}

test "nautilus passive staggers with bonus dmg and knockup on 6s CD" {
    const g = try c.testDuel(.nautilus);
    defer g.destroy();
    const e = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6520, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    const h = g.w.get(e, .hero).?;
    h.mp = g.w.get(e, .stats).?.mp;

    const hp_before = g.w.get(foe, .health).?.hp;
    g.command(e, .{ .attack = foe });
    c.runSim(g, 0.6);
    g.command(e, .stop);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.knockup));

    c.runSim(g, 1.7);
    try std.testing.expect(!g.w.get(foe, .buffs).?.has(.knockup));

    // Second attack before 6s passive CD expires should NOT knock up
    g.command(e, .{ .attack = foe });
    c.runSim(g, 0.6);
    g.command(e, .stop);
    try std.testing.expect(!g.w.get(foe, .buffs).?.has(.knockup));

    // Wait past 6s cooldown and attack again -> knockup triggers
    c.runSim(g, 4.2);
    g.command(e, .{ .attack = foe });
    c.runSim(g, 0.6);
    g.command(e, .stop);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.knockup));
}

test "nautilus Q hooks enemy with stun and pull; terrain hit refunds 50% CD and mana" {
    const g = try c.testDuel(.nautilus);
    defer g.destroy();
    const e = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 7000, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    const h = g.w.get(e, .hero).?;
    h.mp = g.w.get(e, .stats).?.mp;

    const foe_hp_before = g.w.get(foe, .health).?.hp;
    g.command(e, .{ .cast = .{ .slot = 0, .at = .{ .x = 7000, .y = 7000 } } });
    var saw_q_tether = false;
    const q_end = g.time + 1.0;
    while (g.time < q_end) {
        g.tick();
        for (g.fields.list) |f| {
            if (f.kind == .tether and f.owner.eql(e) and f.tag == tag_q_pull_tether and f.slot == 0 and !f.resolve_pull) {
                saw_q_tether = true;
            }
        }
    }
    try std.testing.expect(saw_q_tether);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_before);
    try std.testing.expect(c.posOf(g, e).x > 6450);
    try std.testing.expect(c.posOf(g, foe).x < 6950);

    // Wait for Q cooldown then test terrain hook 50% refund
    c.runSim(g, 10.5);
    h.mp = g.w.get(e, .stats).?.mp;
    var stand_p = Vec2.init(6400, 7000);
    var wall_p = Vec2.init(6400, 7000);
    var found = false;
    var ang: usize = 0;
    while (ang < 16 and !found) : (ang += 1) {
        const dir = Vec2.fromAngle(@as(f32, @floatFromInt(ang)) * std.math.pi * 0.125);
        var d: f32 = 150;
        while (d < 3000) : (d += 60) {
            const p_test = Vec2.init(6400, 7000).add(dir.mul(d));
            const s_cand = p_test.sub(dir.mul(240));
            const m_cand = p_test.sub(dir.mul(120));
            if (!g.nav.walkable(p_test) and g.nav.walkable(s_cand) and g.nav.walkable(m_cand)) {
                stand_p = s_cand;
                wall_p = p_test;
                found = true;
                break;
            }
        }
    }
    try std.testing.expect(found);

    g.teleport(e, stand_p);
    g.tick();
    const mp_before = h.mp;
    g.command(e, .{ .cast = .{ .slot = 0, .at = wall_p } });
    var saw_wall_tether = false;
    const wq_end = g.time + 0.8;
    while (g.time < wq_end) {
        g.tick();
        for (g.fields.list) |f| {
            if (f.kind == .tether and f.owner.eql(e) and f.tag == tag_q_pull_tether and f.slot == 0 and f.static_target and !f.resolve_pull) {
                saw_wall_tether = true;
            }
        }
    }
    try std.testing.expect(saw_wall_tether);
    // 60 mana spent, 30 refunded -> net spent ~30 (plus tiny regen)
    try std.testing.expect(h.mp > mp_before - 45.0);
    try std.testing.expect(h.cd[0] < 6.0);
}

test "nautilus W grants shield and AoE DoT; E slows with 3 waves; R knocks up" {
    const g = try c.testDuel(.nautilus);
    defer g.destroy();
    const e = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6520, .y = 7000 });
    const dummy = g.w.spawnWith(.{
        .pos = c.comp.Position{ .p = .{ .x = 6580, .y = 7080 }, .prev = .{ .x = 6580, .y = 7080 } },
        .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35.7 },
        .health = c.comp.Health{ .hp = 2000, .max = 2000 },
        .stats = c.data.Stats{ .hp = 2000, .ms = 0 },
        .buffs = c.comp.Buffs{},
    });
    g.tick();
    c.runSim(g, 0.05);
    const h = g.w.get(e, .hero).?;
    h.mp = g.w.get(e, .stats).?.mp;

    // W instant cast (windup == 0) + follow_owner field slot 1
    try std.testing.expectEqual(@as(f32, 0), def.abilities[1].windup);
    const dummy_hp0 = g.w.get(dummy, .health).?.hp;
    g.command(e, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.25);
    try std.testing.expect(g.w.get(e, .health).?.shield > 150);
    var has_w_field = false;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.owner.eql(e) and f.tag == tag_w_active and f.slot == 1 and f.follow_owner) {
            has_w_field = true;
            break;
        }
    }
    try std.testing.expect(has_w_field);
    try std.testing.expectEqual(@as(u8, 4), h.kit.dyn.u[u_w_shields]);

    g.command(e, .{ .attack = foe });
    c.runSim(g, 1.25);
    g.command(e, .stop);
    try std.testing.expect(g.w.get(dummy, .health).?.hp < dummy_hp0);

    // E: 3 waves & slow, emitting .area per wave
    g.teleport(foe, .{ .x = 6650, .y = 7000 });
    g.tick();
    g.events.clearRetainingCapacity();
    const foe_hp_e = g.w.get(foe, .health).?.hp;
    g.command(e, .{ .cast = .{ .slot = 2, .at = .{ .x = 6400, .y = 7000 } } });
    var e_areas: usize = 0;
    const e_end = g.time + 0.95;
    while (g.time < e_end) {
        g.tick();
        for (g.events.items) |ev| {
            if (ev == .area and std.mem.eql(u8, ev.area.a.name, def.abilities[2].name)) e_areas += 1;
        }
        g.events.clearRetainingCapacity();
    }
    try std.testing.expectEqual(@as(usize, 3), e_areas);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_e);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));

    // R: Depth Charge homing projectile, knockup & .area detonation
    c.runSim(g, 2.0);
    g.teleport(foe, .{ .x = 7000, .y = 7000 });
    g.tick();
    g.events.clearRetainingCapacity();
    const foe_hp_r = g.w.get(foe, .health).?.hp;
    g.command(e, .{ .cast = .{ .slot = 3, .at = .{ .x = 7000, .y = 7000 } } });
    var r_areas: usize = 0;
    const r_end = g.time + 1.4;
    while (g.time < r_end) {
        g.tick();
        for (g.events.items) |ev| {
            if (ev == .area and std.mem.eql(u8, ev.area.a.name, def.abilities[3].name)) r_areas += 1;
        }
        g.events.clearRetainingCapacity();
    }
    try std.testing.expectEqual(@as(usize, 1), r_areas);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_r);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.knockup));
}
