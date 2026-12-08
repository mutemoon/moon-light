//! Zilean (时光守护者) — mage/support with out-of-combat MS, Time Bomb (double-bomb stun), Rewind CDR, Time Warp haste, and Chronoshift revive.
const std = @import("std");
const c = @import("common.zig");
const style = @import("../../style.zig");
const Vec2 = c.Vec2;
const Entity = c.Entity;

const q_bomb_tag: u8 = 41;
const r_buff_tag: u8 = 42;
const r_reviving_tag: u8 = 43;

const q_bomb_delay: f32 = 3.0;
const q_flight_dur: f32 = 0.40;
const q_bomb_radius: f32 = 260;
const q_attach_radius: f32 = 130;
const q_double_radius: f32 = 220;

const r_buff_dur: f32 = 5.0;
const r_revive_delay: f32 = 2.0;

pub const def: c.data.HeroDef = .{
    .name = "基兰",
    .title = "时光守护者",
    .role = "法师 / 辅助",
    .lore = "超越时间流逝的守护者，以定时炸弹、时光倒流与加速操控战场节奏。",
    .passive = .{ "时光回溯", "脱离战斗后获得 10/15/20/25/30 移动速度加成（随等级提升）。" },
    .base = .{
        .hp = 574,
        .mp = 452,
        .hp_regen = 1.1,
        .mp_regen = 2.27,
        .ad = 52,
        .armor = 24,
        .mr = 30,
        .attack_speed = 0.658,
        .ms = 335,
        .range = 550,
    },
    .per = .{
        .hp = 96,
        .mp = 50,
        .hp_regen = 0.1,
        .mp_regen = 0.16,
        .ad = 3.0,
        .armor = 5.0,
        .mr = 1.3,
        .as_pct = 0.0213,
    },
    .projectile_speed = 1500,
    .visual_base = .glint,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .ionian_boots, .liandrys, .zhonyas, .rylais, .rabadons, .void_staff },
    .abilities = .{
        .{
            .name = "定时炸弹",
            .desc = "投掷定时炸弹，落地 3 秒后爆炸对范围内所有敌人造成 75/115/155/195/235 (+60% 法强) 魔法伤害；命中已有炸弹的单位或区域会引爆首枚炸弹并眩晕。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 6.0,
            .mana = 40,
            .dmg = 75,
            .dmg_per = 40,
            .ap = 0.60,
            .dtype = .magic,
            .range = 550,
            .radius = q_bomb_radius,
            .windup = 0.25,
            .recover = 0.15,
        },
        .{
            .name = "时光扭曲",
            .desc = "扭曲时间，减少定时炸弹与时光发条 10 秒冷却时间。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 14.0,
            .cd_per = 1.5,
            .mana = 35,
            .windup = 0.05,
            .recover = 0.05,
        },
        .{
            .name = "时光发条",
            .desc = "为自己或友军施加时间加速，或对敌人施加减速，移动速度变化 30/40/50/60/70%，持续 2.5/3/3.5/4/4.5 秒。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 22.0,
            .cd_per = 2.0,
            .mana = 50,
            .range = 550,
            .ms_pct = 0.30,
            .buff_dur = 2.5,
            .windup = 0.10,
            .recover = 0.10,
        },
        .{
            .name = "时光倒流",
            .desc = "为友军或自身施加 5 秒倒流保护；若目标期间死亡，凝滞 2 秒后以 30/50/70% 最大生命值复活。",
            .kind = .special,
            .style = .ult_control,
            .cd = 120.0,
            .cd_per = 30.0,
            .mana = 100,
            .range = 900,
            .buff_dur = r_buff_dur,
            .windup = 0.15,
            .recover = 0.10,
        },
    },
};

fn passiveMs(level: u8) f32 {
    if (level >= 15) return 30;
    if (level >= 11) return 25;
    if (level >= 7) return 20;
    if (level >= 4) return 15;
    return 10;
}

fn getCombatTimer(h: *const c.comp.Hero) u16 {
    const d = c.dynConst(h);
    return @as(u16, d.u[0]) | (@as(u16, d.u[1]) << 8);
}

fn setCombatTimer(h: *c.comp.Hero, sec: f32) void {
    const ticks: u16 = @intFromFloat(@min(65535.0, @ceil(@max(0.0, sec) / c.dt)));
    const d = c.dyn(h);
    d.u[0] = @truncate(ticks);
    d.u[1] = @truncate(ticks >> 8);
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (getCombatTimer(h) == 0) {
        s.ms += passiveMs(h.level);
    }
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot < 4 and h.spell.overrides[slot].active) {
        return c.spellbook.effectiveManaCost(c.spellbook.resolveSlot(h, slot));
    }
    const r = @max(1, h.rank[if (slot < 4) slot else 0]);
    return switch (slot) {
        0 => 40.0 + 5.0 * @as(f32, @floatFromInt(r - 1)),
        1 => 35.0,
        2 => 50.0,
        3 => 100.0 + 50.0 * @as(f32, @floatFromInt(r - 1)),
        else => 0,
    };
}

pub fn onBasicAttack(g: *c.Game, e: Entity, _: Entity) void {
    if (g.w.get(e, .hero)) |h| setCombatTimer(h, 5.0);
}

pub fn onHurt(g: *c.Game, e: Entity, h: *c.comp.Hero, _: f32, _: f32, _: c.data.DamageType) void {
    setCombatTimer(h, 5.0);
    if (g.w.get(e, .health)) |hp| if (hp.hp <= 0) {
        for (&g.fields.list) |*f| {
            if (f.kind == .ground_zone and f.tag == r_buff_tag and f.target.eql(e) and f.left > 0) {
                beginChronoshiftRevive(g, f, false);
                return;
            }
        }
    };
}

pub fn onDamageDealt(_: *c.Game, _: Entity, _: Entity, h: *c.comp.Hero, _: *const c.comp.Unit, _: f32, _: c.comp.DamageFlags) void {
    setCombatTimer(h, 5.0);
}

fn pickAllyNear(g: *c.Game, src: Entity, team: u8, self_pos: Vec2, cursor: Vec2, cast_range: f32, snap_radius: f32) Entity {
    var best: Entity = src;
    var best_dist: f32 = snap_radius;
    var q = g.w.query(&.{ .hero, .unit, .pos });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != team) continue;
        const p = r.get(.pos).p;
        if (p.dist(self_pos) > cast_range + u.radius) continue;
        const dc = p.dist(cursor);
        if (dc < best_dist) {
            best_dist = dc;
            best = r.e;
        }
    }
    return best;
}

fn pickTimeWarpTarget(g: *c.Game, src: Entity, team: u8, self_pos: Vec2, cursor: Vec2, cast_range: f32, snap_radius: f32) struct { e: Entity, enemy: bool } {
    var best: Entity = src;
    var best_enemy = false;
    var best_dist: f32 = snap_radius;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.kind.structure()) continue;
        if (u.team != team) {
            if (!g.targetable(r.e, team)) continue;
        } else if (u.kind != .hero) {
            continue;
        }
        const p = r.get(.pos).p;
        if (p.dist(self_pos) > cast_range + u.radius) continue;
        const dc = p.dist(cursor);
        if (dc < best_dist) {
            best_dist = dc;
            best = r.e;
            best_enemy = (u.team != team);
        }
    }
    return .{ .e = best, .enemy = best_enemy };
}

fn detonateBomb(g: *c.Game, src: Entity, center: Vec2, dmg: f32, stun_dur: f32) void {
    const cc: c.data.Cc = if (stun_dur > 0) .stun else .none;
    _ = c.circleHit(g, src, center, q_bomb_radius, &def.abilities[0], dmg, cc, stun_dur, 0, .{});
    g.emit(.{ .area = .{
        .p = center,
        .dir = 0,
        .radius = q_bomb_radius,
        .a = &def.abilities[0],
        .src = src,
        .variant = if (stun_dur > 0) 1 else 0,
    } });
}

fn detonateOverlappingBombs(g: *c.Game, owner: Entity, exclude_idx: usize, bp: Vec2, attach: Entity) void {
    for (&g.fields.list, 0..) |*f, idx| {
        if (idx == exclude_idx) continue;
        if (f.kind != .ground_zone or !f.owner.eql(owner) or f.tag != q_bomb_tag or f.arm_t > 0) continue;
        const same_unit = !attach.isNone() and f.target.eql(attach);
        if (same_unit or f.p.dist(bp) <= q_double_radius) {
            const stun_dur = 1.1 + 0.1 * @as(f32, @floatFromInt(@max(1, f.hp_ticks) - 1));
            detonateBomb(g, owner, f.p, f.dmg, stun_dur);
            f.* = .{};
        }
    }
}

fn beginChronoshiftRevive(g: *c.Game, f: *c.field.Field, from_death: bool) void {
    f.tag = r_reviving_tag;
    f.no_vfx = true;
    f.left = r_revive_delay;
    f.dur = r_revive_delay;
    f.p = c.posOf(g, f.target);
    if (g.w.get(f.target, .unit)) |tu| tu.alive = true;
    if (g.w.get(f.target, .health)) |thp| thp.hp = @max(1.0, thp.hp);
    if (g.w.get(f.target, .hero)) |th| {
        th.respawn = 0;
        if (from_death) th.deaths -|= 1;
        th.recall = 0;
    }
    if (g.w.get(f.target, .order)) |to| to.* = .{};
    if (g.w.get(f.target, .mover)) |tm| c.movement.stop(tm);
    if (g.w.get(f.target, .buffs)) |tb| tb.add(.{ .kind = .stasis, .time = r_revive_delay, .src = f.owner });
    g.emit(.{ .area = .{ .p = f.p, .dir = 0, .radius = 160, .a = &def.abilities[3], .src = f.owner, .variant = 1 } });
}

pub fn onDeath(g: *c.Game, e: Entity, _: *c.comp.Hero) void {
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.tag == r_buff_tag and f.target.eql(e) and f.left > 0) {
            beginChronoshiftRevive(g, f, true);
            return;
        }
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const team = c.teamOf(g, e);
    const self_pos = c.posOf(g, e);
    const rank = @max(1, ctx.spell.rank);

    switch (ctx.slot) {
        0 => {
            const d = ctx.cursor.sub(self_pos);
            const cast_p = if (d.len() > 550.0) self_pos.add(d.norm().mul(550.0)) else ctx.cursor;
            const dir_v = cast_p.sub(self_pos);
            const dir = if (dir_v.len() > 1.0) dir_v.norm() else if (g.w.get(e, .pos)) |ps| Vec2.fromAngle(ps.face) else Vec2.init(1, 0);
            const start_p = self_pos.add(dir.mul(20.0));
            const fly_dist = @max(10.0, cast_p.dist(start_p));
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = team,
                .start = start_p,
                .dir = dir,
                .speed = fly_dist / q_flight_dur,
                .range = fly_dist,
                .width = 36,
                .dmg = 0,
                .dtype = .magic,
                .ability = &def.abilities[0],
                .color = style.gold,
                .arc_h = 2.3,
                .no_collide = true,
                .vfx_slot = 0,
            });
            g.fx(cast_p, .{ .kind = .telegraph_ring, .dur = q_flight_dur, .radius = q_attach_radius, .team = team, .color = style.vfx_pal.ember });
            if (g.fields.spawnGroundZone(e, team, cast_p, q_bomb_radius, q_flight_dur + q_bomb_delay, 0, ctx.dmg, .magic)) |idx| {
                g.fields.list[idx].tag = q_bomb_tag;
                g.fields.list[idx].slot = 0;
                g.fields.list[idx].arm_t = q_flight_dur;
                g.fields.list[idx].no_vfx = true;
                g.fields.list[idx].hp_ticks = rank;
            }
        },
        1 => {
            for ([_]u8{ 0, 2 }) |s| {
                ctx.h.cd[s] = @max(0.0, ctx.h.cd[s] - 10.0);
            }
        },
        2 => {
            const ms_pct = 0.30 + 0.10 * @as(f32, @floatFromInt(rank - 1));
            const dur = 2.5 + 0.5 * @as(f32, @floatFromInt(rank - 1));
            const pick = pickTimeWarpTarget(g, e, team, self_pos, ctx.cursor, 550.0, 220.0);
            if (pick.enemy) {
                _ = c.effect.applyCc(g, e, pick.e, .slow, dur, ms_pct);
            } else if (g.w.get(pick.e, .buffs)) |tb| {
                tb.add(.{ .kind = .ms, .value = ms_pct, .time = dur, .src = e });
            }
            const tgt_pos = c.posOf(g, pick.e);
            if (!pick.e.eql(e)) {
                if (g.fields.spawnTether(e, pick.e, team, self_pos, 1500.0, 0.22, 0, .magic)) |tidx| {
                    g.fields.list[tidx].slot = 2;
                    g.fields.list[tidx].resolve_pull = false;
                }
            }
            g.emit(.{ .area = .{
                .p = tgt_pos,
                .dir = c.dirTo(self_pos, tgt_pos).angle(),
                .radius = 100,
                .a = &def.abilities[2],
                .src = e,
                .variant = if (pick.enemy) 1 else 0,
            } });
        },
        3 => {
            const tgt = pickAllyNear(g, e, team, self_pos, ctx.cursor, 900.0, 250.0);
            for (&g.fields.list) |*f| {
                if (f.kind == .ground_zone and f.tag == r_buff_tag and f.target.eql(tgt)) f.* = .{};
            }
            if (g.fields.spawnGroundZone(e, team, c.posOf(g, tgt), 155, r_buff_dur, 0, 0, .magic)) |idx| {
                g.fields.list[idx].tag = r_buff_tag;
                g.fields.list[idx].slot = 3;
                g.fields.list[idx].target = tgt;
                g.fields.list[idx].hp_ticks = rank;
            }
        },
        else => {},
    }
}

pub fn tick(g: *c.Game, e: Entity, h: *c.comp.Hero) void {
    if (g.w.get(e, .health)) |hp| {
        if (hp.last_hit > g.time - c.dt * 2.0) {
            setCombatTimer(h, 5.0);
        } else {
            const cur = getCombatTimer(h);
            if (cur > 0) {
                const next = cur - 1;
                const d = c.dyn(h);
                d.u[0] = @truncate(next);
                d.u[1] = @truncate(next >> 8);
            }
        }
    }

    for (&g.fields.list, 0..) |*f, idx| {
        if (f.kind != .ground_zone or !f.owner.eql(e)) continue;
        if (f.tag == q_bomb_tag) {
            if (f.arm_t > 0) {
                f.arm_t = @max(0.0, f.arm_t - c.dt);
                if (f.arm_t <= 0) {
                    f.no_vfx = false;
                    f.left = q_bomb_delay;
                    f.dur = q_bomb_delay;
                    f.charge_dur = q_bomb_delay;
                    const attach = c.nearestEnemy(g, e, f.p, q_attach_radius);
                    if (!attach.isNone()) {
                        f.target = attach;
                        f.p = c.posOf(g, attach);
                    }
                    detonateOverlappingBombs(g, e, idx, f.p, f.target);
                }
                continue;
            }
            if (!f.target.isNone() and g.aliveUnit(f.target) != null) {
                f.p = c.posOf(g, f.target);
            } else {
                f.target = .none;
                const pickup = c.nearestEnemy(g, e, f.p, q_attach_radius);
                if (!pickup.isNone()) {
                    f.target = pickup;
                    f.p = c.posOf(g, pickup);
                    detonateOverlappingBombs(g, e, idx, f.p, f.target);
                }
            }
            if (f.left <= c.dt * 1.5) {
                detonateBomb(g, e, f.p, f.dmg, 0);
                f.* = .{};
            }
        } else if (f.tag == r_buff_tag) {
            const tu = g.w.get(f.target, .unit) orelse continue;
            const thp = g.w.get(f.target, .health) orelse continue;
            if (!tu.alive or thp.hp <= 0) {
                beginChronoshiftRevive(g, f, true);
            } else {
                f.p = c.posOf(g, f.target);
            }
        } else if (f.tag == r_reviving_tag) {
            f.p = c.posOf(g, f.target);
            if (f.left <= c.dt * 1.5) {
                if (g.w.get(f.target, .unit)) |tu| tu.alive = true;
                if (g.w.get(f.target, .health)) |thp| {
                    const pct = 0.30 + 0.20 * @as(f32, @floatFromInt(@max(1, f.hp_ticks) - 1));
                    const target_hp = thp.max * pct;
                    if (thp.hp < target_hp) {
                        const healed = target_hp - thp.hp;
                        thp.hp = target_hp;
                        h.healing_done += healed;
                        g.emit(.{ .heal = .{ .p = f.p, .amount = healed } });
                    }
                    thp.last_hit = -100;
                }
                g.emit(.{ .area = .{ .p = f.p, .dir = 0, .radius = 180, .a = &def.abilities[3], .src = e, .variant = 0 } });
                f.* = .{};
            }
        }
    }
}

pub fn aiCombo(g: *c.Game, e: Entity, h: *c.comp.Hero, st: *c.data.Stats, p: Vec2, slot: u8, a: *const c.data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    _ = st;
    _ = a;
    _ = ehp;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        3 => {
            const team = c.teamOf(g, e);
            var low: Entity = .none;
            var low_frac: f32 = 0.35;
            var q = g.w.query(&.{ .hero, .unit, .pos, .health });
            while (q.next()) |r| {
                const u = r.get(.unit);
                if (!u.alive or u.team != team) continue;
                if (r.get(.pos).p.dist(p) > 900.0 + u.radius) continue;
                const hp = r.get(.health);
                const frac = hp.hp / @max(1.0, hp.max);
                if (frac < low_frac) {
                    low_frac = frac;
                    low = r.e;
                }
            }
            if (!low.isNone()) {
                g.command(e, .{ .cast = .{ .slot = 3, .at = c.posOf(g, low) } });
                return true;
            }
        },
        0 => if (dist <= 550.0) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.15)) } });
            return true;
        },
        1 => if (dist <= 650.0 and (h.cd[0] > 0.5 or h.cd[2] > 0.5)) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
            return true;
        },
        2 => if (dist <= 550.0) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            return true;
        } else if (dist <= 750.0 or my_hp.hp < my_hp.max * 0.5) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = p } });
            return true;
        },
        else => {},
    }
    return false;
}

test "zilean passive out-of-combat MS and Q double-bomb stun + W cooldown reduction" {
    const g = try c.testDuel(.zilean);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    h.mp = g.w.get(g.player, .stats).?.mp;
    const foe_hp = g.w.get(foe, .health).?;
    foe_hp.hp = g.w.get(foe, .stats).?.hp;
    foe_hp.max = foe_hp.hp;

    // Passive: out of combat grants +30 MS at level 18
    const ms_ooc = g.w.get(g.player, .stats).?.ms;
    try std.testing.expect(ms_ooc >= 364.0);

    // Basic attack puts Zilean in combat and drops passive MS
    g.command(g.player, .{ .attack = foe });
    c.runSim(g, 0.8);
    g.command(g.player, .stop);
    const ms_combat = g.w.get(g.player, .stats).?.ms;
    try std.testing.expect(ms_combat < ms_ooc - 25.0);

    // Waiting 5+ seconds out of combat restores passive MS
    c.runSim(g, 5.2);
    try std.testing.expect(g.w.get(g.player, .stats).?.ms > ms_combat + 25.0);

    // Q emits telegraph_ring during lob flight -> W reduces Q cooldown by 10s -> bomb detonates after 3.0s fuse
    const hp_before = foe_hp.hp;
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.5);
    try std.testing.expect(h.cd[0] > 4.5);
    var saw_q_telegraph = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring) {
        saw_q_telegraph = true;
    };
    try std.testing.expect(saw_q_telegraph);

    const q_cd_before_w = h.cd[0];
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.2);
    try std.testing.expect(h.cd[0] < q_cd_before_w - 0.8);

    c.runSim(g, 3.1);
    try std.testing.expect(foe_hp.hp < hp_before);
}

test "zilean E speed boost/slow and R chronoshift resurrection" {
    const g = try c.testDuel(.zilean);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    h.mp = g.w.get(g.player, .stats).?.mp;

    // E grants +70% MS on self at rank 5
    const ms_before = g.w.get(g.player, .stats).?.ms;
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.3);
    try std.testing.expect(g.w.get(g.player, .stats).?.ms > ms_before * 1.5);

    // W reduces E CD by 10s; wait remaining CD then E slows enemy when cast on enemy
    const e_cd_before_w = h.cd[2];
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.15);
    try std.testing.expect(h.cd[2] < e_cd_before_w - 9.0);
    c.runSim(g, 4.0);
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.25);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));

    // R protects Zilean; lethal damage triggers 2s stasis and revives at 70% max HP
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.35);
    g.hit(.{ .src = foe, .dst = g.player, .amount = 9999, .dtype = .true_damage });
    c.runSim(g, 0.1);
    const pu = g.w.get(g.player, .unit).?;
    const pb = g.w.get(g.player, .buffs).?;
    try std.testing.expect(pu.alive);
    try std.testing.expect(pb.has(.stasis));

    c.runSim(g, 2.1);
    const php = g.w.get(g.player, .health).?;
    try std.testing.expect(pu.alive);
    try std.testing.expect(!pb.has(.stasis));
    try std.testing.expect(php.hp >= php.max * 0.68);
}

test "zilean Q double-bomb splash hits static creep dummies and stuns" {
    const g = try c.testDuel(.zilean);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const dummy = g.w.spawnWith(.{
        .pos = c.comp.Position{ .p = .{ .x = 6650, .y = 7000 }, .prev = .{ .x = 6650, .y = 7000 } },
        .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35.7 },
        .health = c.comp.Health{ .hp = 2000, .max = 2000 },
        .stats = c.data.Stats{ .hp = 2000 },
        .buffs = c.comp.Buffs{},
    });
    g.tick();
    c.runSim(g, 0.05);
    h.mp = g.w.get(g.player, .stats).?.mp;

    // Q1 lands on dummy after 0.40s lob flight, then W resets Q CD, Q2 lands and triggers double-bomb stun
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = .{ .x = 6650, .y = 7000 } } });
    c.runSim(g, 0.72);
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.12);
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = .{ .x = 6650, .y = 7000 } } });
    c.runSim(g, 0.75);
    try std.testing.expect(g.w.get(dummy, .buffs).?.has(.stun));
    try std.testing.expect(g.w.get(dummy, .health).?.hp < 2000.0);
}
