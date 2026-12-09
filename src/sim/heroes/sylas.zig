//! Clean-room kit implementation for Sylas (the Unshackled).
const c = @import("common.zig");
const style = @import("../../style.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const std = c.std;

const passive_max_stacks: u8 = 3;
const passive_dur: f32 = 4.0;
const passive_as_bonus: f32 = 0.30;
const passive_cleave_radius: f32 = 325.0;

const q_detonate_delay: f32 = 0.60;
const q_detonate_radius: f32 = 180.0;
const q_lash_offset: f32 = 65.0;
const q_lash_half_w: f32 = 48.0;

const w_heal_min_frac: f32 = 0.40;
const w_cursor_snap_radius: f32 = 320.0;
const w_dash_max_wait: f32 = 0.35;

const e_recast_window: f32 = 3.5;
const e_shield_dur: f32 = 2.5;
const e2_windup: f32 = 0.12;
const e2_range: f32 = 800.0;
const e2_speed: f32 = 1600.0;
const e2_width: f32 = 65.0;
const e2_stun_dur: f32 = 0.5;
const e2_pull_dist: f32 = 120.0;

const r_steal_range: f32 = 950.0;
const r_steal_dur: f32 = 90.0;
const r_tether_speed: f32 = 2600.0;

// DynState slot indices for Sylas kit.
const u_q_detonate: usize = 0;
const u_r_stolen: usize = 1;
const u_w_pending: usize = 2;
const u_q_telegraph: usize = 3;
const u_e2_windup: usize = 4;
const u_r_siphon: usize = 5;
const u_e2_pull: usize = 6;

const f_q_det_t: usize = 0;
const f_r_cd: usize = 1;
const f_q_det_dmg: usize = 2;
const f_q_det_dir: usize = 3;
const f_w_dmg: usize = 4;
const f_w_wait: usize = 5;
const f_e2_t: usize = 6;
const f_r_siphon_t: usize = 7;

const e2_chain_def: data.Ability = .{
    .name = "潜逃 / 强掳",
    .desc = "锁链命中首位敌人将其拉近并眩晕",
    .kind = .bolt,
    .style = .bolt_magic,
    .cd = 0,
    .mana = 0,
    .dtype = .magic,
    .range = e2_range,
    .radius = e2_width,
    .speed = e2_speed,
    .cc = .stun,
    .cc_dur = e2_stun_dur,
};

pub const def: data.HeroDef = .{
    .name = "塞拉斯",
    .title = "解脱者",
    .role = "法刺 / 近战",
    .lore = "曾被禁魔石枷锁囚禁的法师，将沉重锁链化为撕裂虚伪秩序的武器。",
    .passive = .{ "破禁之链", "施放技能最多充能 3 层，获得攻速加成并在下次普攻时挥链造成范围魔法伤害。" },
    .base = .{
        .hp = 600,
        .mp = 400,
        .hp_regen = 1.8,
        .mp_regen = 1.6,
        .ad = 61,
        .armor = 29,
        .mr = 32,
        .attack_speed = 0.645,
        .ms = 340,
        .range = 175,
    },
    .per = .{
        .hp = 115,
        .mp = 70,
        .hp_regen = 0.18,
        .mp_regen = 0.15,
        .ad = 3.0,
        .armor = 4.8,
        .mr = 2.0,
        .as_pct = 0.032,
    },
    .projectile_speed = 0,
    .visual_base = .brawl,
    .resource = .mana,
    .skill_order = .{ 1, 2, 0 },
    .build = &.{ .dorans_ring, .sorc_shoes, .riftmaker, .zhonyas, .rabadons, .void_staff, .liandrys },
    .abilities = .{
        .{
            .name = "锁链鞭打",
            .desc = "甩出双链交叉鞭打并减速，0.6 秒后在交汇点引爆造成高额魔法伤害。",
            .kind = .special,
            .style = .arc_slash,
            .cd = 10,
            .cd_per = 1,
            .mana = 55,
            .dmg = 50,
            .dmg_per = 20,
            .ap = 0.75,
            .dtype = .magic,
            .range = 775,
            .radius = 90,
            .windup = 0.25,
            .recover = 0.10,
            .cc = .slow,
            .cc_amt = 0.30,
            .cc_dur = 2.0,
        },
        .{
            .name = "弑君突刺",
            .desc = "向目标突进造成魔法伤害，命中敌方英雄时依据已损失生命值治疗自身。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 12,
            .cd_per = 1.5,
            .mana = 55,
            .dmg = 60,
            .dmg_per = 35,
            .ap = 0.50,
            .dtype = .magic,
            .range = 400,
            .radius = 150,
            .speed = 1500,
            .windup = 0.10,
            .recover = 0.10,
        },
        .{
            .name = "潜逃 / 强掳",
            .desc = "一段短距冲刺并获得护盾；二段掷出锁链拉近自己与首位命中敌人并眩晕。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 13,
            .cd_per = 1.0,
            .mana = 40,
            .dmg = 60,
            .dmg_per = 25,
            .ap = 0.40,
            .dtype = .magic,
            .range = 400,
            .radius = e2_width,
            .speed = 1350,
            .windup = 0.08,
            .recover = 0.08,
            .cc = .stun,
            .cc_dur = e2_stun_dur,
        },
        .{
            .name = "其人之道",
            .desc = "窃取目标敌方英雄的终极技能，在 90 秒内施放一次其大招。",
            .kind = .special,
            .style = .ult_control,
            .cd = 80,
            .cd_per = 25,
            .mana = 50,
            .range = r_steal_range,
            .radius = r_steal_range,
            .windup = 0.15,
            .recover = 0.10,
        },
    },
};

fn passiveDamage(g: *const Game, e: Entity, h: *const comp.Hero) f32 {
    const st = if (g.w.get(e, .stats)) |s| s.* else data.Stats{};
    return c.effect.levelLerp(h.level, 20.0, 60.0) + st.ap * 0.25;
}

fn grantPassiveStack(h: *comp.Hero) void {
    _ = c.dyn(h).stacks.add(passive_max_stacks, passive_dur);
}

fn findKingslayerTarget(g: *Game, e: Entity, pos: Vec2, cursor: Vec2, range: f32) Entity {
    const team = c.teamOf(g, e);
    var best_hero: Entity = .none;
    var best_hero_d: f32 = w_cursor_snap_radius;
    var best_unit: Entity = .none;
    var best_unit_d: f32 = w_cursor_snap_radius;

    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.aimable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(pos) - u.radius > range + 60.0) continue;
        const dc = tp.dist(cursor) - u.radius;
        if (dc > w_cursor_snap_radius) continue;
        if (u.kind == .hero) {
            if (dc < best_hero_d) {
                best_hero_d = dc;
                best_hero = r.e;
            }
        } else if (dc < best_unit_d) {
            best_unit_d = dc;
            best_unit = r.e;
        }
    }
    return if (!best_hero.isNone()) best_hero else best_unit;
}

fn findStealTarget(g: *Game, e: Entity, cursor: ?Vec2) Entity {
    const team = c.teamOf(g, e);
    const pos = c.posOf(g, e);
    const aim_pt = cursor orelse pos;
    var best: Entity = .none;
    var best_d: f32 = std.math.floatMax(f32);
    for (g.heroes[1 - team]) |fe| {
        if (!g.aimable(fe, team) or c.kits.realmIsolated(g, e, fe)) continue;
        const fp = c.posOf(g, fe);
        if (fp.dist(pos) > r_steal_range) continue;
        const d = fp.dist(aim_pt);
        if (d < best_d) {
            best_d = d;
            best = fe;
        }
    }
    return best;
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    d.stacks.tick(c.dt);

    // Expire E2 recast window -> start full E cooldown.
    if (d.recast.tick(c.dt)) |full_cd| {
        h.cd[2] = full_cd;
        h.cd_max[2] = full_cd;
    }

    // Emit twin converging Q telegraph lines once during cast windup.
    if (h.cast.slot == 0 and h.cast.t > 0 and !h.cast.is_override) {
        if (d.u[u_q_telegraph] == 0) {
            d.u[u_q_telegraph] = 1;
            const pos = c.posOf(g, e);
            const a = &def.abilities[0];
            const dir = c.dirTo(pos, h.cast.at);
            const perp = Vec2.init(-dir.y, dir.x);
            const reach_len = @min(pos.dist(h.cast.at), a.range);
            const target_pt = pos.add(dir.mul(reach_len));
            const left_start = pos.add(perp.mul(q_lash_offset));
            const right_start = pos.sub(perp.mul(q_lash_offset));
            const l_delta = target_pt.sub(left_start);
            const r_delta = target_pt.sub(right_start);
            const team = c.teamOf(g, e);
            const dur = h.cast.t;
            g.fx(left_start, .{
                .kind = .telegraph_rect,
                .dur = dur,
                .radius = l_delta.len(),
                .width = 16.0,
                .dir = l_delta.angle(),
                .to = target_pt,
                .team = team,
                .color = style.gold,
            });
            g.fx(right_start, .{
                .kind = .telegraph_rect,
                .dur = dur,
                .radius = r_delta.len(),
                .width = 16.0,
                .dir = r_delta.angle(),
                .to = target_pt,
                .team = team,
                .color = style.gold,
            });
        }
    } else {
        d.u[u_q_telegraph] = 0;
    }

    // Resolve delayed Q intersection detonation.
    if (d.u[u_q_detonate] != 0) {
        d.f[f_q_det_t] -= c.dt;
        if (d.f[f_q_det_t] <= 0) {
            d.u[u_q_detonate] = 0;
            resolveQDetonation(g, e, d);
        }
    }

    // Resolve W Kingslayer strike & heal upon dash arrival.
    if (d.u[u_w_pending] != 0) {
        d.f[f_w_wait] -= c.dt;
        const pos = c.posOf(g, e);
        const u = g.w.get(e, .unit);
        const m = g.w.get(e, .mover);
        var arrived = (m == null or m.?.dash_t <= 0) or d.f[f_w_wait] <= 0;
        if (!arrived and !d.ent[1].isNone()) {
            if (g.aliveUnit(d.ent[1])) |tu| {
                const my_r = if (u) |uu| uu.radius else 35.0;
                if (pos.dist(c.posOf(g, d.ent[1])) <= my_r + tu.radius + 55.0) arrived = true;
            } else {
                arrived = true;
            }
        }
        if (arrived) resolveWKingslayer(g, e, d);
    }

    // Fire E2 chain projectile after brief throw windup.
    if (d.u[u_e2_windup] != 0) {
        d.f[f_e2_t] -= c.dt;
        if (d.f[f_e2_t] <= 0) {
            d.u[u_e2_windup] = 0;
            launchE2Chain(g, e, h, d);
        }
    }

    // Clear stale E2 projectile handle once it has despawned.
    if (!d.ent[0].isNone() and g.w.get(d.ent[0], .proj) == null) {
        d.ent[0] = .none;
    }

    // Clear visual E2 pull tether and emit impact burst when Sylas arrives at target.
    if (d.u[u_e2_pull] != 0) {
        const m = g.w.get(e, .mover);
        if (m == null or m.?.dash_t <= 0) {
            d.u[u_e2_pull] = 0;
            g.fields.clearSlot(g, e, 2);
            const sp = c.posOf(g, e);
            g.emit(.{ .area = .{
                .p = d.pt[3],
                .dir = sp.sub(d.pt[3]).angle(),
                .radius = e2_width,
                .a = &def.abilities[2],
                .src = e,
                .variant = 2,
            } });
        }
    }

    // Trigger R1 Hijack target impact & return siphon beam when visual tether reaches target.
    if (d.u[u_r_siphon] != 0) {
        d.f[f_r_siphon_t] -= c.dt;
        if (d.ent[2].isNone() or g.w.get(d.ent[2], .proj) == null or d.f[f_r_siphon_t] <= 0) {
            d.u[u_r_siphon] = 0;
            d.ent[2] = .none;
            if (g.aliveUnit(d.ent[3]) != null) {
                const tp = c.posOf(g, d.ent[3]);
                const sp = c.posOf(g, e);
                const seg = sp.sub(tp);
                g.emit(.{ .area = .{
                    .p = tp,
                    .dir = seg.angle(),
                    .radius = @max(seg.len(), 155.0),
                    .a = &def.abilities[3],
                    .src = e,
                    .variant = 1,
                } });
                g.emit(.{ .area = .{
                    .p = sp,
                    .dir = seg.angle() + std.math.pi,
                    .radius = 120.0,
                    .a = &def.abilities[3],
                    .src = e,
                    .variant = 2,
                } });
            }
            d.ent[3] = .none;
        }
    }

    // Once stolen R is consumed or expires, apply Hijack cooldown.
    if (d.u[u_r_stolen] != 0 and !h.spell.overrides[3].active) {
        d.u[u_r_stolen] = 0;
        const cd = @max(h.cd[3], d.f[f_r_cd]);
        h.cd[3] = cd;
        h.cd_max[3] = @max(1.0, cd);
        d.f[f_r_cd] = 0;
    }
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    if (c.dynConst(h).stacks.count > 0) {
        s.as_pct += passive_as_bonus;
    }
}

pub fn canCastDuringDash(h: *const comp.Hero, slot: u8) bool {
    return slot == 2 and c.dynConst(h).recast.active();
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    _ = g;
    _ = e;
    _ = slot;
    grantPassiveStack(h);
}

pub fn empoweredAttack(h: *const comp.Hero) bool {
    return c.dynConst(h).stacks.count > 0;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    _ = target;
    if (c.dynConst(h).stacks.count == 0) return .{};
    return .{
        .magic_bonus = passiveDamage(g, e, h),
        .hit_style = .cleave,
    };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (c.dyn(h).stacks.consume(1) == 0) return;

    const pos = c.posOf(g, e);
    const dmg = passiveDamage(g, e, h);
    const team = c.teamOf(g, e);
    const nearby = c.effect.queryCircle(g, e, team, pos, passive_cleave_radius, .{ .exclude = target });
    for (nearby.slice()) |dst| {
        g.hit(.{
            .src = e,
            .dst = dst,
            .amount = dmg,
            .dtype = .magic,
            .flags = .{ .proc = true },
            .style = .cleave,
        });
    }
    g.fx(pos, .{ .kind = .ring, .dur = 0.25, .radius = passive_cleave_radius, .color = def.abilities[0].color });
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    if (slot == 3 and !h.spell.overrides[3].active) {
        return !findStealTarget(g, e, cursor).isNone();
    }
    return true;
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    if (slot == 3 and h.spell.overrides[3].active) return false;
    if (slot != 2 or !c.dyn(h).recast.active()) return false;
    if (g.w.get(e, .buffs)) |b| if (c.effect.blocksCast(b)) return false;

    const d = c.dyn(h);
    _ = d.recast.advance(0);
    const st = g.w.get(e, .stats).?.*;
    const rank = @max(1, h.rank[2]);
    const a = &def.abilities[2];
    const cd = a.cooldown(rank, st);
    h.cd[2] = cd;
    h.cd_max[2] = cd;
    h.queued = null;
    h.recall = 0;
    h.cast_lock = e2_windup;

    if (g.w.get(e, .mover)) |m| c.movement.stop(m);
    const pos = g.w.get(e, .pos).?;
    const u = g.w.get(e, .unit).?;
    u.reveal = 1.2;
    const dir = c.dirTo(pos.p, cursor);
    pos.face = dir.angle();
    grantPassiveStack(h);

    d.u[u_e2_windup] = 1;
    d.f[f_e2_t] = e2_windup;
    d.pt[2] = cursor;

    g.emit(.{ .area = .{ .p = pos.p, .dir = pos.face, .radius = e2_width, .a = a, .src = e, .variant = 1 } });
    return true;
}

fn launchE2Chain(g: *Game, e: Entity, h: *comp.Hero, d: *c.kits.DynState) void {
    if (g.aliveUnit(e) == null) return;
    if (g.w.get(e, .buffs)) |b| if (c.effect.blocksCast(b)) return;
    const pos = g.w.get(e, .pos) orelse return;
    const u = g.w.get(e, .unit) orelse return;
    const st = g.w.get(e, .stats) orelse return;
    const rank = @max(1, h.rank[2]);
    const a = &def.abilities[2];
    const dir = c.dirTo(pos.p, d.pt[2]);
    pos.face = dir.angle();
    g.emit(.{ .release = .{ .src = e, .slot = 2, .p = pos.p, .dir = pos.face, .a = a } });
    const dmg = a.damage(rank, st.*);
    const start = pos.p.add(dir.mul(u.radius));
    d.ent[0] = c.projectile.spawnLinear(g, .{
        .src = e,
        .team = u.team,
        .start = start,
        .dir = dir,
        .speed = e2_speed,
        .range = e2_range,
        .width = e2_width,
        .dmg = dmg,
        .dtype = .magic,
        .pierce = false,
        .ability = &e2_chain_def,
        .color = a.color,
    });
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (!flags.ability or flags.proc or tu.kind.structure()) return;
    const d = c.dyn(h);
    const pe = d.ent[0];
    if (pe.isNone()) return;

    const ppos = g.w.get(pe, .pos) orelse {
        d.ent[0] = .none;
        return;
    };
    const pproj = g.w.get(pe, .proj) orelse {
        d.ent[0] = .none;
        return;
    };
    const dst_pos = c.posOf(g, dst);
    if (Vec2.segDist(dst_pos, ppos.prev, ppos.p) > pproj.width + tu.radius + 4.0) return;

    d.ent[0] = .none;
    const sylas_pos = c.posOf(g, src);
    _ = c.effect.dashUnit(g, src, .{
        .cursor = dst_pos,
        .range = e2_range + 100.0,
        .speed = 1800.0,
        .wall_mode = .cross_if_landable,
    });
    const pull_dur = if (g.w.get(src, .mover)) |m| @max(m.dash_t, 0.12) else 0.25;
    g.fields.clearSlot(g, src, 2);
    if (g.fields.spawnTether(src, dst, c.teamOf(g, src), sylas_pos, e2_range + 400.0, pull_dur + 0.05, 0, .magic)) |fidx| {
        g.fields.list[fidx].slot = 2;
        g.fields.list[fidx].resolve_pull = false;
        g.fields.list[fidx].follow_owner = true;
    }
    d.u[u_e2_pull] = 1;
    d.pt[3] = dst_pos;
    c.effect.displaceUnit(g, dst, sylas_pos, -e2_pull_dist);
    _ = c.effect.applyCc(g, src, dst, .stun, e2_stun_dur, 0);
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const a = ctx.spell.def;
    const rank = @max(1, ctx.spell.rank);
    const pos = c.posOf(g, e);
    const u = g.w.get(e, .unit) orelse return;

    switch (ctx.slot) {
        0 => castQ(g, e, h, u.team, pos, ctx.cursor, a, rank, ctx.dmg, ctx.stats),
        1 => castW(g, e, h, pos, ctx.cursor, a, rank, ctx.dmg, ctx.stats),
        2 => castE1(g, e, h, pos, ctx.cursor, a, rank, ctx.stats),
        3 => castR(g, e, h, ctx.cursor, a, rank, ctx.stats),
        else => {},
    }
}

fn castQ(g: *Game, e: Entity, h: *comp.Hero, team: u8, pos: Vec2, cursor: Vec2, a: *const data.Ability, rank: u8, dmg: f32, st: data.Stats) void {
    const dir = c.dirTo(pos, cursor);
    const perp = Vec2.init(-dir.y, dir.x);
    const reach_len = @min(pos.dist(cursor), a.range);
    const target_pt = pos.add(dir.mul(reach_len));

    // Dual angled lash lines converging at `target_pt`, deduplicated per enemy.
    const left_start = pos.add(perp.mul(q_lash_offset));
    const right_start = pos.sub(perp.mul(q_lash_offset));
    const l_delta = target_pt.sub(left_start);
    const r_delta = target_pt.sub(right_start);
    const hits_l = c.effect.queryRect(g, e, team, left_start, l_delta.angle(), l_delta.len() + 30.0, q_lash_half_w, .{});
    const hits_r = c.effect.queryRect(g, e, team, right_start, r_delta.angle(), r_delta.len() + 30.0, q_lash_half_w, .{});

    var seen: [32]Entity = @splat(.none);
    var seen_n: usize = 0;
    const slow_amt: f32 = 0.25 + 0.05 * @as(f32, @floatFromInt(rank -| 1));

    for ([_]c.effect.TargetList{ hits_l, hits_r }) |list| {
        for (list.slice()) |dst| {
            const dup = for (seen[0..seen_n]) |s_ent| {
                if (s_ent.eql(dst)) break true;
            } else false;
            if (dup) continue;
            if (seen_n < seen.len) {
                seen[seen_n] = dst;
                seen_n += 1;
            }
            if (c.kits.realmIsolated(g, e, dst)) continue;
            g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = a.style });
            _ = c.effect.applyCc(g, e, dst, .slow, a.cc_dur, slow_amt);
        }
    }

    g.emit(.{ .area = .{ .p = left_start, .dir = l_delta.angle(), .radius = @max(l_delta.len(), 155.0), .a = a, .src = e, .variant = 3 } });
    g.emit(.{ .area = .{ .p = right_start, .dir = r_delta.angle(), .radius = @max(r_delta.len(), 155.0), .a = a, .src = e, .variant = 3 } });
    g.emit(.{ .area = .{ .p = target_pt, .dir = dir.angle(), .radius = q_detonate_radius, .a = a, .src = e, .variant = 1 } });
    g.fx(target_pt, .{
        .kind = .telegraph_ring,
        .dur = q_detonate_delay,
        .radius = q_detonate_radius,
        .team = team,
        .color = style.vfx_pal.shadow,
    });

    const d = c.dyn(h);
    d.u[u_q_detonate] = 1;
    d.f[f_q_det_t] = q_detonate_delay;
    d.f[f_q_det_dmg] = 70.0 + 30.0 * @as(f32, @floatFromInt(rank -| 1)) + st.ap * 0.75;
    d.f[f_q_det_dir] = dir.angle();
    d.pt[0] = target_pt;
}

fn resolveQDetonation(g: *Game, e: Entity, d: *c.kits.DynState) void {
    const team = c.teamOf(g, e);
    const a = &def.abilities[0];
    const target_pt = d.pt[0];
    const hits = c.effect.queryCircle(g, e, team, target_pt, q_detonate_radius, .{});
    for (hits.slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = d.f[f_q_det_dmg], .dtype = .magic, .flags = .{ .ability = true }, .style = a.style });
        _ = c.effect.applyCc(g, e, dst, .slow, 1.0, 0.30);
    }
    g.emit(.{ .area = .{ .p = target_pt, .dir = d.f[f_q_det_dir], .radius = q_detonate_radius, .a = a, .src = e, .variant = 2 } });
}

fn castW(g: *Game, e: Entity, h: *comp.Hero, pos: Vec2, cursor: Vec2, a: *const data.Ability, rank: u8, dmg: f32, st: data.Stats) void {
    const tgt = findKingslayerTarget(g, e, pos, cursor, a.range);
    const dash_to = if (!tgt.isNone()) c.posOf(g, tgt) else cursor;
    _ = c.effect.dashUnit(g, e, .{
        .cursor = dash_to,
        .range = a.range,
        .speed = a.speed,
        .wall_mode = .cross_if_landable,
    });

    const r_f: f32 = @floatFromInt(rank -| 1);
    const d = c.dyn(h);
    d.u[u_w_pending] = 1;
    d.ent[1] = tgt;
    d.f[f_w_dmg] = dmg;
    d.f[f_w_wait] = w_dash_max_wait;
    d.f[8] = 20.0 + 10.0 * r_f + st.ap * 0.20;
    d.f[9] = 80.0 + 40.0 * r_f + st.ap * 0.60;
    d.pt[1] = cursor;

    if (g.w.get(e, .attack)) |at| at.cd = 0;
}

fn resolveWKingslayer(g: *Game, e: Entity, d: *c.kits.DynState) void {
    d.u[u_w_pending] = 0;
    const tgt_lock = d.ent[1];
    d.ent[1] = .none;
    if (g.aliveUnit(e) == null) return;

    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const a = &def.abilities[1];
    const hit_tgt = if (!tgt_lock.isNone() and g.aimable(tgt_lock, team) and !c.kits.realmIsolated(g, e, tgt_lock))
        tgt_lock
    else
        c.effect.nearestTarget(g, e, team, pos, 150.0, .{});

    if (hit_tgt.isNone()) return;
    g.hit(.{ .src = e, .dst = hit_tgt, .amount = d.f[f_w_dmg], .dtype = .magic, .flags = .{ .ability = true }, .style = a.style });
    const hit_hero = if (g.w.get(hit_tgt, .unit)) |tu| tu.kind == .hero else false;
    if (hit_hero) {
        if (g.w.get(e, .health)) |hp| {
            const hp_frac = if (hp.max > 0) hp.hp / hp.max else 1.0;
            const missing_t = std.math.clamp((1.0 - hp_frac) / (1.0 - w_heal_min_frac), 0.0, 1.0);
            _ = c.effect.healUnit(g, e, e, d.f[8] + (d.f[9] - d.f[8]) * missing_t);
            const face = if (g.w.get(e, .pos)) |p| p.face else 0;
            g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = 120.0, .a = a, .src = e } });
        }
    }
}

fn castE1(g: *Game, e: Entity, h: *comp.Hero, pos: Vec2, cursor: Vec2, a: *const data.Ability, rank: u8, st: data.Stats) void {
    _ = pos;
    _ = c.effect.dashUnit(g, e, .{
        .cursor = cursor,
        .range = a.range,
        .speed = a.speed,
        .wall_mode = .cross_if_landable,
    });
    const shield_amt = 60.0 + 20.0 * @as(f32, @floatFromInt(rank -| 1)) + st.ap * 0.50;
    c.effect.shieldUnit(g, e, shield_amt, e_shield_dur);

    const full_cd = a.cooldown(rank, st);
    c.dyn(h).recast.arm(full_cd, e_recast_window, 2);
    h.cd[2] = 0;
    h.cd_max[2] = 1.0;
}

fn castR(g: *Game, e: Entity, h: *comp.Hero, cursor: Vec2, a: *const data.Ability, rank: u8, st: data.Stats) void {
    const tgt = findStealTarget(g, e, cursor);
    if (tgt.isNone()) {
        h.cd[3] = 0;
        return;
    }
    const th = g.w.get(tgt, .hero) orelse {
        h.cd[3] = 0;
        return;
    };
    c.spellbook.stealAbility(h, 3, th.kind, 3, @max(1, rank), r_steal_dur, true);
    const d = c.dyn(h);
    d.f[f_r_cd] = @max(10.0 - 2.0 * @as(f32, @floatFromInt(rank -| 1)), a.cooldown(rank, st));
    d.u[u_r_stolen] = 1;
    h.cd[3] = 0;
    h.cd_max[3] = 1.0;

    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    d.ent[2] = c.projectile.spawnHoming(g, .{
        .src = e,
        .team = team,
        .start = pos,
        .target = tgt,
        .speed = r_tether_speed,
        .dmg = 0,
        .dtype = .magic,
        .flags = .{ .ability = true, .proc = true },
        .ability = a,
        .color = a.color,
        .size = 30.0,
        .blockable = false,
        .reflectable = false,
    });
    d.ent[3] = tgt;
    d.u[u_r_siphon] = 1;
    d.f[f_r_siphon_t] = 0.45;
}

test "sylas kit" {
    _ = c.kit_api.build(@This());
    try std.testing.expectEqual(@as(usize, 4), def.abilities.len);
    try std.testing.expect(def.base.hp > 0 and def.build.len > 0);

    const kind: data.HeroKind = if (@hasField(data.HeroKind, "sylas")) @field(data.HeroKind, "sylas") else .warden;
    const g = try c.testDuel(kind);
    defer g.destroy();

    const p = g.player;
    const h = g.w.get(p, .hero).?;
    const foe = g.heroes[1][0];
    const p0 = c.posOf(g, p);
    g.teleport(foe, p0.add(.{ .x = 220, .y = 0 }));
    const foe_hp0 = g.w.get(foe, .health).?.hp;

    // P: Ability cast adds up to 3 stacks, granting AS and AoE cleave basic attack.
    onAbilityCast(g, p, h, 0);
    onAbilityCast(g, p, h, 1);
    onAbilityCast(g, p, h, 2);
    onAbilityCast(g, p, h, 0);
    try std.testing.expectEqual(@as(u8, 3), c.dynConst(h).stacks.count);
    try std.testing.expect(empoweredAttack(h));

    var st = g.w.get(p, .stats).?.*;
    const base_as = st.as_pct;
    stats(h, &st);
    try std.testing.expect(st.as_pct > base_as);
    const mod = modifyBasicAttack(g, p, h, foe);
    try std.testing.expect(mod.magic_bonus > 0);
    onBasicAttack(g, p, foe);
    try std.testing.expectEqual(@as(u8, 2), c.dynConst(h).stacks.count);

    // Q: Windup telegraphs + dual lash + delayed detonation ring & AoE.
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    g.tick();
    var saw_q_rect = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_rect) saw_q_rect = true;
    }
    try std.testing.expect(saw_q_rect);

    c.runSim(g, 0.35);
    var saw_q_ring = false;
    var fq2 = g.w.query(&.{.fx});
    while (fq2.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_ring) saw_q_ring = true;
    }
    try std.testing.expect(saw_q_ring);

    c.runSim(g, 0.70);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp0);

    // W: Lunge & heal when below max HP.
    const hp = g.w.get(p, .health).?;
    hp.hp = hp.max * 0.35;
    const hp_before_w = hp.hp;
    special(.{
        .g = g,
        .e = p,
        .h = h,
        .slot = 1,
        .spell = .{ .def = &def.abilities[1], .owner_kind = kind, .origin_slot = 1, .rank = 5 },
        .dmg = def.abilities[1].damage(5, st),
        .cursor = c.posOf(g, foe),
        .stats = st,
    });
    c.runSim(g, 0.15);
    try std.testing.expect(hp.hp > hp_before_w);

    // E1 -> E2 recast windup -> chain pull + stun.
    special(.{
        .g = g,
        .e = p,
        .h = h,
        .slot = 2,
        .spell = .{ .def = &def.abilities[2], .owner_kind = kind, .origin_slot = 2, .rank = 5 },
        .dmg = 0,
        .cursor = p0.add(.{ .x = -120, .y = 0 }),
        .stats = st,
    });
    try std.testing.expect(c.dynConst(h).recast.active());
    try std.testing.expect(canCastDuringDash(h, 2));
    try std.testing.expect(intercept(g, p, h, 2, c.posOf(g, foe)));
    try std.testing.expect(!c.dynConst(h).recast.active());
    c.runSim(g, 0.45);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));

    // R: Hijack installs stolen R override + launches tether, and intercept returns false when override active.
    try std.testing.expect(canCast(g, p, h, 3, c.posOf(g, foe)));
    special(.{
        .g = g,
        .e = p,
        .h = h,
        .slot = 3,
        .spell = .{ .def = &def.abilities[3], .owner_kind = kind, .origin_slot = 3, .rank = 3 },
        .dmg = 0,
        .cursor = c.posOf(g, foe),
        .stats = st,
    });
    try std.testing.expect(h.spell.overrides[3].active);
    try std.testing.expectEqual(@as(u8, 3), h.spell.overrides[3].origin_slot);
    try std.testing.expect(!intercept(g, p, h, 3, c.posOf(g, foe)));
    c.runSim(g, 0.35);
    try std.testing.expect(h.spell.overrides[3].active);
}
