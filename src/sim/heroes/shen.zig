//! Shen (慎) — The Eye of Twilight: Ki Barrier, Twilight Assault, Spirit's Refuge, Shadow Dash, Stand United.
const c = @import("common.zig");
const std = c.std;
const Vec2 = c.Vec2;
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;

const tag_blade: u8 = 71;
const tag_w_zone: u8 = 72;
const tag_ki_cd: f32 = 7101.0;
const tag_q_as: f32 = 7102.0;

// DynState.u indices
const u_q_charges: usize = 0;
const u_q_dragged: usize = 1;
const u_q_ticks: usize = 2;
const u_w_refund_guard: usize = 3;
const u_q_flying: usize = 4;
const u_e_dashing: usize = 5;
const u_e_refunded: usize = 6;
const u_r_phase: usize = 7;

// DynState.f indices
const f_q_flight: usize = 0;
const f_e_dmg: usize = 1;
const f_r_charge: usize = 2;

// DynState.pt indices
const pt_e_prev: usize = 0;

pub const def: data.HeroDef = .{
    .name = "慎",
    .title = "暮光之眼",
    .role = "坦克 / 战士",
    .lore = "平衡之道存乎暮光，灵刃所至之处，幽影亦为之止步。",
    .passive = .{ "气之壁垒", "施放技能命中或影响单位后获得护盾，冷却 11 秒；技能命中敌人减少 4-8 秒冷却。" },
    .base = .{
        .hp = 610,
        .mp = 200,
        .hp_regen = 1.7,
        .mp_regen = 10.0,
        .ad = 60,
        .armor = 34,
        .mr = 32,
        .attack_speed = 0.751,
        .ms = 340,
        .range = 155,
    },
    .per = .{
        .hp = 99,
        .hp_regen = 0.15,
        .ad = 3.0,
        .armor = 4.2,
        .mr = 2.05,
        .as_pct = 0.03,
    },
    .projectile_speed = 0,
    .visual_base = .warden,
    .resource = .energy,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_shield, .steelcaps, .heartsteel, .sunfire_aegis, .spirit_visage, .jaksho, .thornmail },
    .abilities = .{
        .{
            .name = "黄昏冲击",
            .desc = "召回灵刃，减速路径敌人 25%-45%，并强化下 3 次普攻附带最大生命值魔法伤害",
            .kind = .special,
            .style = .arc_slash,
            .cd = 8.0,
            .cd_per = 0.75,
            .mana = 140,
            .dmg = 10,
            .dmg_per = 7.5,
            .dtype = .magic,
            .range = 25000,
            .radius = 75,
            .windup = 0.10,
            .recover = 0.10,
        },
        .{
            .name = "灵魂庇护",
            .desc = "在灵刃周围生成 350 码灵魂结界，持续 1.75 秒格挡敌方普通攻击",
            .kind = .special,
            .style = .buff_shield,
            .cd = 16.0,
            .cd_per = 1.5,
            .mana = 40,
            .dtype = .magic,
            .range = 25000,
            .radius = 350,
            .windup = 0.08,
            .recover = 0.10,
        },
        .{
            .name = "影缚",
            .desc = "向目标方向冲刺，对沿途敌人造成物理伤害并嘲讽 1.5 秒，命中回复能量",
            .kind = .special,
            .style = .dash_strike,
            .cd = 18.0,
            .cd_per = 2.0,
            .mana = 150,
            .dmg = 60,
            .dmg_per = 25,
            .dtype = .physical,
            .range = 600,
            .radius = 85,
            .speed = 1400,
            .windup = 0.05,
            .recover = 0.15,
            .cc = .taunt,
            .cc_dur = 1.5,
        },
        .{
            .name = "并肩作战",
            .desc = "全图选中友军立刻提供随已损生命值增强的护盾，引导后传送至其身旁",
            .kind = .special,
            .style = .ult_burst,
            .cd = 200.0,
            .cd_per = 20.0,
            .mana = 0,
            .dtype = .magic,
            .range = 25000,
            .radius = 350,
            .windup = 0.15,
            .recover = 0.10,
        },
    },
};

fn bonusHp(h: *const comp.Hero, st: data.Stats) f32 {
    const base_hp = def.base.hp + def.per.hp * @as(f32, @floatFromInt(h.level -| 1));
    return @max(0.0, st.hp - base_hp);
}

fn findField(g: *const Game, owner: Entity, tag: u8) ?usize {
    for (g.fields.list, 0..) |f, i| {
        if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(owner) and f.tag == tag) return i;
    }
    return null;
}

fn ensureBlade(g: *Game, e: Entity) ?usize {
    if (findField(g, e, tag_blade)) |idx| return idx;
    const p = c.posOf(g, e);
    const face = if (g.w.get(e, .pos)) |ps| ps.face else 0.0;
    const spawn_p = c.kits.clampPos(g, e, p.sub(Vec2.fromAngle(face).mul(180.0)));
    const team = c.teamOf(g, e);
    const idx = g.fields.spawnGroundZone(e, team, spawn_p, 65.0, 9999.0, 0.0, 0.0, .magic) orelse return null;
    g.fields.list[idx].tag = tag_blade;
    g.fields.list[idx].slot = 0;
    return idx;
}

fn applyStandUnitedShield(g: *Game, src: Entity, dst: Entity, amount: f32, dur: f32) void {
    c.effect.shieldUnit(g, dst, amount, dur);
    const b = g.w.get(dst, .buffs) orelse return;
    for (&b.list) |*bx| {
        if (bx.kind == .shield and bx.src.isNone() and bx.time > 0 and bx.value > 0) {
            bx.src = src;
            bx.dur = dur;
        }
    }
}

fn kiOnCooldown(g: *const Game, e: Entity) bool {
    const b = g.w.get(e, .buffs) orelse return false;
    for (b.list) |x| {
        if (x.kind == .stats and x.value == tag_ki_cd and x.time > 0) return true;
    }
    return false;
}

fn triggerKiBarrier(g: *Game, e: Entity, h: *const comp.Hero, st: data.Stats) void {
    if (kiOnCooldown(g, e)) return;
    const shield_amt = c.effect.levelLerp(h.level, 47.0, 128.0) + 0.13 * bonusHp(h, st);
    c.effect.shieldUnit(g, e, shield_amt, 2.5);
    if (g.w.get(e, .buffs)) |b| {
        b.add(.{ .kind = .stats, .value = tag_ki_cd, .time = 11.0, .src = e });
    }
}

fn refundKiBarrier(g: *Game, e: Entity, h: *const comp.Hero) void {
    const b = g.w.get(e, .buffs) orelse return;
    const refund = c.effect.levelLerp(h.level, 4.0, 8.0);
    for (&b.list) |*x| {
        if (x.kind == .stats and x.value == tag_ki_cd and x.time > 0) {
            x.time -= refund;
            if (x.time <= 0) {
                x.* = .{};
                b.settle();
            }
            return;
        }
    }
}

fn clearQBuff(g: *Game, e: Entity) void {
    const b = g.w.get(e, .buffs) orelse return;
    for (&b.list) |*x| {
        if (x.kind == .stats and x.value == tag_q_as) x.* = .{};
    }
    b.settle();
}

fn nearestAllyHero(g: *Game, src: Entity, team: u8, cursor: Vec2) Entity {
    var best: Entity = .none;
    var best_dist: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health, .hero });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != team or r.e.eql(src) or g.hollow(r.e)) continue;
        const d = r.get(.pos).p.dist(cursor);
        if (d < best_dist) {
            best_dist = d;
            best = r.e;
        }
    }
    return best;
}

fn lowestHpAllyHero(g: *Game, src: Entity, team: u8) Entity {
    var best: Entity = .none;
    var best_frac: f32 = 1.0;
    var q = g.w.query(&.{ .unit, .health, .hero });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != team or r.e.eql(src) or g.hollow(r.e)) continue;
        const hp = r.get(.health);
        if (hp.max <= 0) continue;
        const frac = hp.hp / hp.max;
        if (frac < best_frac) {
            best_frac = frac;
            best = r.e;
        }
    }
    return best;
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    return switch (slot) {
        0 => 140.0 - 10.0 * @as(f32, @floatFromInt(h.rank[0] -| 1)),
        1 => 40.0,
        2 => 150.0,
        3 => 0.0,
        else => 0.0,
    };
}

pub fn extraRange(h: *const comp.Hero) f32 {
    return if (h.kit.dyn.u[u_q_charges] > 0) 75.0 else 0.0;
}

pub fn empoweredAttack(h: *const comp.Hero) bool {
    return h.kit.dyn.u[u_q_charges] > 0;
}

pub fn modifyBasicAttack(g: *Game, _: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    if (h.kit.dyn.u[u_q_charges] == 0) return .{};
    const r_idx = c.rankIdx(h.rank[0], 5);
    const flat = c.effect.levelLerp(h.level, 10.0, 40.0);
    const target_max = if (g.w.get(target, .health)) |thp| thp.max else 0.0;
    const base_pct = 0.02 + 0.005 * @as(f32, @floatFromInt(r_idx));
    const dragged_bonus: f32 = if (h.kit.dyn.u[u_q_dragged] != 0) 0.02 else 0.0;
    return .{
        .magic_bonus = flat + target_max * (base_pct + dragged_bonus),
        .hit_style = .arc_slash,
    };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (h.kit.dyn.u[u_q_charges] == 0) return;
    const p = c.posOf(g, e);
    const dir = c.dirTo(p, c.posOf(g, target)).angle();
    g.emit(.{ .release = .{ .src = e, .slot = 0, .p = p, .dir = dir, .a = &def.abilities[0], .variant = 2 } });
    h.kit.dyn.u[u_q_charges] -|= 1;
    if (h.kit.dyn.u[u_q_charges] == 0) {
        h.kit.dyn.u[u_q_dragged] = 0;
        h.kit.dyn.u[u_q_ticks] = 0;
        clearQBuff(g, e);
    }
}

pub fn blocksDamage(g: *const Game, dst: Entity, _: *const comp.Hero, src: Entity) bool {
    const su = g.w.get(src, .unit) orelse return false;
    if (su.kind.structure()) return false;
    const w_idx = findField(g, dst, tag_w_zone) orelse return false;
    const f = g.fields.list[w_idx];
    const dp = c.posOf(g, dst);
    return dp.dist(f.p) <= f.radius;
}

fn sweepEDash(g: *Game, e: Entity, h: *comp.Hero, pos: Vec2, team: u8) void {
    const d = c.dyn(h);
    const prev = d.pt[pt_e_prev];
    const step = pos.sub(prev);
    const step_len = step.len();
    const hits = if (step_len > 0.5)
        c.effect.queryRect(g, e, team, prev, step.angle(), step_len, 85.0, .{})
    else
        c.effect.queryCircle(g, e, team, pos, 85.0, .{});
    const st_mp = if (g.w.get(e, .stats)) |st| st.mp else 200.0;
    const per_hit: f32 = if (h.level >= 11) 50.0 else if (h.level >= 6) 40.0 else 30.0;
    for (hits.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        var seen = false;
        for (d.ent) |rec| {
            if (rec.eql(dst)) {
                seen = true;
                break;
            }
        }
        if (seen) continue;
        var stored = false;
        for (&d.ent) |*rec| {
            if (rec.isNone()) {
                rec.* = dst;
                stored = true;
                break;
            }
        }
        if (!stored) {
            const tu = g.w.get(dst, .unit);
            const r_lim = 85.0 + (if (tu) |u| u.radius else 0.0);
            if (c.posOf(g, dst).dist(prev) <= r_lim) continue;
        }
        g.hit(.{ .src = e, .dst = dst, .amount = d.f[f_e_dmg], .dtype = .physical, .flags = .{ .ability = true }, .style = .dash_strike });
        _ = c.effect.applyCc(g, e, dst, .taunt, 1.5, 0);
        const is_hero = if (g.w.get(dst, .unit)) |tu| tu.kind == .hero else false;
        if (is_hero or d.u[u_e_refunded] == 0) {
            h.mp = @min(st_mp, h.mp + per_hit);
        }
        if (d.u[u_e_refunded] == 0) {
            d.u[u_e_refunded] = 1;
            refundKiBarrier(g, e, h);
        }
    }
    d.pt[pt_e_prev] = pos;
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const blade_idx = ensureBlade(g, e);
    if (blade_idx) |idx| {
        g.fields.list[idx].left = 9999.0;
        g.fields.list[idx].slot = 0;
    }
    if (h.kit.dyn.u[u_e_dashing] != 0) {
        const pos = c.posOf(g, e);
        const team = c.teamOf(g, e);
        sweepEDash(g, e, h, pos, team);
        const still_dashing = if (g.w.get(e, .mover)) |m| m.dash_t > 0 else false;
        if (!still_dashing) h.kit.dyn.u[u_e_dashing] = 0;
    }
    if (h.kit.dyn.channel.active and h.kit.dyn.channel.slot == 3) {
        const elapsed = @max(0.0, h.kit.dyn.channel.dur - h.kit.dyn.channel.t);
        if (elapsed >= 1.25) {
            h.kit.dyn.u[u_r_phase] = 2;
            h.kit.dyn.f[f_r_charge] = elapsed - 1.25;
        } else {
            h.kit.dyn.u[u_r_phase] = 1;
            h.kit.dyn.f[f_r_charge] = 0.0;
        }
    } else {
        h.kit.dyn.u[u_r_phase] = 0;
        h.kit.dyn.f[f_r_charge] = 0.0;
    }
    if (h.kit.dyn.u[u_q_flying] != 0) {
        h.kit.dyn.f[f_q_flight] -= c.dt;
        if (h.kit.dyn.f[f_q_flight] <= 0) {
            h.kit.dyn.u[u_q_flying] = 0;
            h.kit.dyn.f[f_q_flight] = 0;
            const my_p = c.posOf(g, e);
            const face = if (g.w.get(e, .pos)) |ps| ps.face else 0.0;
            const arrive_p = c.kits.clampPos(g, e, my_p.sub(Vec2.fromAngle(face).mul(75.0)));
            if (blade_idx) |idx| {
                g.fields.list[idx].p = arrive_p;
                g.fields.list[idx].no_vfx = false;
            }
            g.emit(.{ .area = .{ .src = e, .p = my_p, .dir = face, .radius = 125.0, .a = &def.abilities[0] } });
        }
    }
    if (h.kit.dyn.u[u_w_refund_guard] > 0) h.kit.dyn.u[u_w_refund_guard] -|= 1;
    if (h.kit.dyn.u[u_q_charges] > 0) {
        if (h.kit.dyn.u[u_q_ticks] > 0) {
            h.kit.dyn.u[u_q_ticks] -|= 1;
        }
        if (h.kit.dyn.u[u_q_ticks] == 0) {
            h.kit.dyn.u[u_q_charges] = 0;
            h.kit.dyn.u[u_q_dragged] = 0;
            clearQBuff(g, e);
        }
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const my_p = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const face = if (g.w.get(e, .pos)) |ps| ps.face else 0.0;

    switch (ctx.slot) {
        0 => {
            // Q - Twilight Assault: recall Spirit Blade, slow enemies on path, empower next 3 attacks
            const r_idx = c.rankIdx(h.rank[0], 5);
            const slow_amt = 0.25 + 0.05 * @as(f32, @floatFromInt(r_idx));
            const arrive_p = c.kits.clampPos(g, e, my_p.sub(Vec2.fromAngle(face).mul(75.0)));
            var old_p = arrive_p;
            const blade_idx = ensureBlade(g, e);
            if (blade_idx) |b_idx| {
                old_p = g.fields.list[b_idx].p;
            }
            const delta = my_p.sub(old_p);
            const dist = delta.len();
            const hits = if (dist > 5.0)
                c.effect.queryRect(g, e, team, old_p, delta.angle(), dist, 75.0, .{})
            else
                c.effect.queryCircle(g, e, team, my_p, 75.0, .{});

            var hit_hero = false;
            for (hits.slice()) |dst| {
                _ = c.effect.applyCc(g, e, dst, .slow, 2.0, slow_amt);
                g.fx(c.posOf(g, dst), .{ .kind = .burst, .dur = 0.28, .radius = 85.0, .color = def.color });
                if (g.w.get(dst, .unit)) |tu| {
                    if (tu.kind == .hero) hit_hero = true;
                }
            }
            if (dist > 35.0) {
                if (blade_idx) |b_idx| g.fields.list[b_idx].no_vfx = true;
                const flight_dur: f32 = std.math.clamp(dist / 2200.0, 0.15, 0.22);
                h.kit.dyn.u[u_q_flying] = 1;
                h.kit.dyn.f[f_q_flight] = flight_dur;
                _ = c.projectile.spawnHoming(g, .{
                    .src = e,
                    .team = team,
                    .start = old_p,
                    .target = e,
                    .speed = @max(dist / flight_dur, 1200.0),
                    .dmg = 0,
                    .ability = &def.abilities[0],
                    .color = def.color,
                    .size = 45,
                    .blockable = false,
                    .reflectable = false,
                    .no_collide = true,
                    .vfx_slot = 0,
                });
            } else {
                h.kit.dyn.u[u_q_flying] = 0;
                h.kit.dyn.f[f_q_flight] = 0;
                if (blade_idx) |b_idx| {
                    g.fields.list[b_idx].p = arrive_p;
                    g.fields.list[b_idx].no_vfx = false;
                }
                g.emit(.{ .area = .{ .src = e, .p = my_p, .dir = face, .radius = 125.0, .a = &def.abilities[0] } });
            }

            h.kit.dyn.u[u_q_charges] = 3;
            h.kit.dyn.u[u_q_dragged] = if (hit_hero) 1 else 0;
            h.kit.dyn.u[u_q_ticks] = @intFromFloat(@round(8.0 / c.dt));
            clearQBuff(g, e);
            if (hit_hero) {
                if (g.w.get(e, .buffs)) |b| {
                    b.add(.{ .kind = .stats, .value = tag_q_as, .stats = .{ .as_pct = 0.50 }, .time = 8.0, .src = e });
                }
            }
            triggerKiBarrier(g, e, h, ctx.stats);
            if (hits.len > 0) refundKiBarrier(g, e, h);
        },
        1 => {
            // W - Spirit's Refuge: 350-radius sanctuary zone at Spirit Blade for 1.75s
            var zone_p = my_p;
            if (ensureBlade(g, e)) |b_idx| {
                if (h.kit.dyn.u[u_q_flying] != 0) {
                    h.kit.dyn.u[u_q_flying] = 0;
                    h.kit.dyn.f[f_q_flight] = 0;
                    g.fields.list[b_idx].p = c.kits.clampPos(g, e, my_p.sub(Vec2.fromAngle(face).mul(75.0)));
                    g.fields.list[b_idx].no_vfx = false;
                }
                zone_p = g.fields.list[b_idx].p;
            }
            if (findField(g, e, tag_w_zone)) |old_w| {
                g.fields.list[old_w] = .{};
            }
            if (g.fields.spawnGroundZone(e, team, zone_p, 350.0, 1.75, 0.0, 0.0, .magic)) |w_idx| {
                g.fields.list[w_idx].tag = tag_w_zone;
                g.fields.list[w_idx].slot = 1;
            }
            g.emit(.{ .area = .{ .src = e, .p = zone_p, .dir = face, .radius = 350.0, .a = &def.abilities[1] } });
            triggerKiBarrier(g, e, h, ctx.stats);
        },
        2 => {
            // E - Shadow Dash: dash up to 600 range, damage & taunt 1.5s, restore 30/40/50 energy
            const r_idx = c.rankIdx(h.rank[2], 5);
            const dmg = 60.0 + 25.0 * @as(f32, @floatFromInt(r_idx)) + 0.11 * bonusHp(h, ctx.stats);
            if (!c.effect.dashUnit(g, e, .{ .cursor = ctx.cursor, .range = 600.0, .speed = 1400.0, .wall_mode = .cross_if_landable })) return;
            h.kit.dyn.u[u_e_dashing] = 1;
            h.kit.dyn.u[u_e_refunded] = 0;
            h.kit.dyn.f[f_e_dmg] = dmg;
            h.kit.dyn.pt[pt_e_prev] = my_p;
            h.kit.dyn.ent = @splat(.none);
            triggerKiBarrier(g, e, h, ctx.stats);
            sweepEDash(g, e, h, my_p, team);
        },
        3 => {
            // R - Stand United: shield ally based on missing HP, channel 3.0s, teleport to ally
            const r_idx = c.rankIdx(h.rank[3], 3);
            const ally = nearestAllyHero(g, e, team, ctx.cursor);
            const shield_target = if (!ally.isNone()) ally else e;
            const thp = g.w.get(shield_target, .health) orelse return;
            const missing_frac = if (thp.max > 0) std.math.clamp((thp.max - thp.hp) / thp.max, 0.0, 1.0) else 0.0;
            const missing_mult = 1.0 + 0.60 * @min(1.0, missing_frac / 0.60);
            const base_shield = 120.0 + 100.0 * @as(f32, @floatFromInt(r_idx)) + 1.35 * ctx.stats.ap + 0.15 * bonusHp(h, ctx.stats);
            applyStandUnitedShield(g, e, shield_target, base_shield * missing_mult, 5.0);
            g.emit(.{ .area = .{ .src = e, .p = c.posOf(g, shield_target), .dir = face, .radius = 180.0, .a = &def.abilities[3], .variant = 1 } });
            triggerKiBarrier(g, e, h, ctx.stats);
            if (!ally.isNone()) {
                refundKiBarrier(g, e, h);
                c.startChannel(h, 3, 3.0, ctx.cursor, ally, false);
                h.kit.dyn.u[u_r_phase] = 1;
                h.kit.dyn.f[f_r_charge] = 0.0;
            }
        },
        else => {},
    }
}

pub fn onChannelEnd(g: *Game, e: Entity, h: *comp.Hero, slot: u8, _: Vec2, target: Entity) void {
    if (slot != 3) return;
    h.kit.dyn.u[u_r_phase] = 0;
    h.kit.dyn.f[f_r_charge] = 0.0;
    if (g.aliveUnit(e) == null or g.aliveUnit(target) == null) return;
    const tp = c.posOf(g, target);
    const dir = c.dirTo(tp, c.posOf(g, e));
    const dest = c.kits.clampPos(g, e, g.nav.snap(tp.add(dir.mul(120.0))));
    g.teleport(e, dest);
    h.kit.dyn.u[u_q_flying] = 0;
    h.kit.dyn.f[f_q_flight] = 0;
    if (ensureBlade(g, e)) |b_idx| {
        g.fields.list[b_idx].p = c.kits.clampPos(g, e, dest.sub(dir.mul(75.0)));
        g.fields.list[b_idx].no_vfx = false;
        g.fields.list[b_idx].slot = 0;
    }
    g.emit(.{ .area = .{ .src = e, .p = dest, .dir = dir.angle(), .radius = 240.0, .a = &def.abilities[3], .variant = 2 } });
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, _: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, _: *const comp.Health) bool {
    _ = st;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        3 => {
            if (dist <= 600.0) return false;
            const ally = lowestHpAllyHero(g, e, c.teamOf(g, e));
            if (ally.isNone()) return false;
            const ahp = g.w.get(ally, .health) orelse return false;
            if (ahp.hp < ahp.max * 0.45) {
                g.command(e, .{ .cast = .{ .slot = 3, .at = c.posOf(g, ally) } });
                return true;
            }
        },
        2 => if (dist <= 580.0) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp.add(vel.mul(0.15)) } });
            return true;
        },
        0 => if (dist <= 500.0 and h.kit.dyn.u[u_q_charges] == 0) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = p } });
            return true;
        },
        1 => if (dist <= 320.0 and my_hp.hp < my_hp.max * 0.90) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
            return true;
        },
        else => {},
    }
    return false;
}

// ========================================================================= Tests

test "shen passive Ki Barrier and Q empowered attacks" {
    const g = try c.testDuel(.shen);
    defer g.destroy();
    const e = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6560, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    const h = g.w.get(e, .hero).?;
    h.mp = g.w.get(e, .stats).?.mp;

    // Cast Q -> triggers Ki Barrier shield + 3 empowered attacks
    g.command(e, .{ .cast = .{ .slot = 0, .at = .{ .x = 6560, .y = 7000 } } });
    c.runSim(g, 0.35);
    const hp = g.w.get(e, .health).?;
    try std.testing.expect(hp.shield > 0);
    try std.testing.expect(empoweredAttack(h));

    // Basic attack consumes empowered attack and deals bonus damage to foe
    const foe_hp = g.w.get(foe, .health).?;
    const before_foe_hp = foe_hp.hp;
    g.command(e, .{ .attack = foe });
    c.runSim(g, 1.0);
    g.command(e, .stop);
    try std.testing.expect(foe_hp.hp < before_foe_hp);
    try std.testing.expect(h.kit.dyn.u[u_q_charges] < 3);
}

test "shen E shadow dash taunts and restores energy, W blocks basic attacks" {
    const g = try c.testDuel(.shen);
    defer g.destroy();
    const e = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    const h = g.w.get(e, .hero).?;
    h.mp = g.w.get(e, .stats).?.mp;

    const foe_hp = g.w.get(foe, .health).?;
    const before_foe_hp = foe_hp.hp;
    // Cast E through foe (cost 150, refund 50 on hero hit at lvl 18)
    g.command(e, .{ .cast = .{ .slot = 2, .at = .{ .x = 6900, .y = 7000 } } });
    c.runSim(g, 0.6);
    g.command(e, .stop);
    try std.testing.expect(foe_hp.hp < before_foe_hp);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.taunt));
    try std.testing.expect(h.mp >= 90.0);

    // Pull Q back to Shen's new position and activate W sanctuary
    h.mp = g.w.get(e, .stats).?.mp;
    g.command(e, .{ .cast = .{ .slot = 0, .at = c.posOf(g, e) } });
    c.runSim(g, 0.40);
    g.command(e, .{ .cast = .{ .slot = 1, .at = c.posOf(g, e) } });
    c.runSim(g, 0.25);
    try std.testing.expect(blocksDamage(g, e, h, foe));
    const b_idx = findField(g, e, tag_blade).?;
    try std.testing.expectEqual(@as(u8, 0), g.fields.list[b_idx].slot);
    const w_idx = findField(g, e, tag_w_zone).?;
    try std.testing.expectEqual(@as(u8, 1), g.fields.list[w_idx].slot);
}

test "shen R shields ally and teleports after channel" {
    const g = try c.testDuel(.shen);
    defer g.destroy();
    const e = g.player;
    const ally = g.heroes[0][1];
    const ally_target = c.Vec2.init(8000, 8000);
    g.teleport(ally, ally_target);
    g.tick();
    c.runSim(g, 0.05);
    const h = g.w.get(e, .hero).?;
    h.mp = g.w.get(e, .stats).?.mp;

    // Damage ally first to test missing-HP shield scaling
    g.w.get(ally, .health).?.hp *= 0.4;
    g.command(e, .{ .cast = .{ .slot = 3, .at = ally_target } });
    c.runSim(g, 0.35);
    try std.testing.expect(g.w.get(ally, .health).?.shield > 120.0);
    var saw_src_shield = false;
    for (g.w.get(ally, .buffs).?.list) |bx| {
        if (bx.kind == .shield and bx.src.eql(e) and bx.time > 0) saw_src_shield = true;
    }
    try std.testing.expect(saw_src_shield);

    // Wait for 3.0s channel to complete -> Shen teleports beside ally
    c.runSim(g, 3.2);
    try std.testing.expect(c.posOf(g, e).dist(ally_target) < 250.0);
}
