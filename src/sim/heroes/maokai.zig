//! Maokai (茂凯) — The Twisted Treant, tank with AoE heal passive, knockback Q, untargetable root W, lobbed chasing E saplings, and 5-wave advancing R root.
const c = @import("common.zig");
const style = @import("../../style.zig");
const std = c.std;

const passive_cd: f32 = 12.0;
const passive_cast_refund: f32 = 4.0;
const passive_radius: f32 = 250.0;

const q_half_width: f32 = 110.0;
const q_close_radius: f32 = 220.0;
const q_knockback: f32 = 250.0;
const q_knockup_dur: f32 = 0.25;
const q_wave_speed: f32 = 1050.0;

const w_dash_speed: f32 = 1300.0;
const w_arrive_dist: f32 = 80.0;

const e_sapling_tag: u8 = 1;
const e_sapling_emp_tag: u8 = 3;
const e_pending_tag: u8 = 4;
const e_max_saplings: u8 = 5;
const e_flight_dur: f32 = 0.65;
const e_arc_h: f32 = 2.8;
const e_aggro_range: f32 = 500.0;
const e_detonate_range: f32 = 75.0;
const e_explode_radius: f32 = 250.0;
const e_slow_amt: f32 = 0.35;
const e_slow_emp_amt: f32 = 0.45;
const e_slow_dur: f32 = 2.0;
const e_sapling_ttl: f32 = 30.0;

const r_lanes: usize = 5;
const r_lane_spacing: f32 = 140.0;
const r_lane_half_w: f32 = 68.0;
const r_back_offset: f32 = 140.0;
const r_min_speed: f32 = 160.0;
const r_max_speed: f32 = 750.0;
const r_accel_dist: f32 = 900.0;
const r_wall_half_width: f32 = 350.0;
const r_root_min: f32 = 1.0;
const r_root_max: f32 = 2.4;

pub const def: c.data.HeroDef = .{
    .name = "茂凯",
    .title = "扭曲树精",
    .role = "坦克",
    .lore = "受暗影侵蚀却依然守护生命之泉的古树精魄，以荆棘与树苗封锁战场。",
    .passive = .{ "吸元术", "每次施法缩减充能冷却4秒；就绪后下次普攻吸取周围敌人4-10%(+2%每100法强)最大生命值的生命" },
    .base = .{
        .hp = 635,
        .mp = 375,
        .hp_regen = 1.0,
        .mp_regen = 1.44,
        .ad = 64,
        .armor = 39,
        .mr = 32,
        .attack_speed = 0.80,
        .ms = 335,
        .range = 125,
    },
    .per = .{
        .hp = 109,
        .mp = 43,
        .hp_regen = 0.15,
        .mp_regen = 0.12,
        .ad = 3.3,
        .armor = 5.2,
        .mr = 2.05,
        .as_pct = 0.02125,
    },
    .projectile_speed = 0,
    .visual_base = .warden,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_shield, .steelcaps, .sunfire_aegis, .spirit_visage, .unending_despair, .thornmail, .jaksho },
    .abilities = .{
        .{
            .name = "荆棘缠绕",
            .desc = "向前挥拳砸地，对350范围内敌人造成65-185(+60%法强)魔法伤害、击退250单位并打断敌方技能",
            .kind = .special,
            .style = .grove,
            .cd = 7,
            .cd_per = 0.5,
            .mana = 50,
            .dmg = 65,
            .dmg_per = 30,
            .ap = 0.60,
            .dtype = .magic,
            .range = 350,
            .radius = 220,
            .windup = 0.35,
            .recover = 0.15,
        },
        .{
            .name = "扭曲突刺",
            .desc = "化作无法选中的荆棘突进至目标位置，落地对目标造成50-150(+40%法强)魔法伤害并禁锢1.2-2.0秒",
            .kind = .special,
            .style = .dash_strike,
            .cd = 13,
            .cd_per = 1,
            .mana = 40,
            .dmg = 50,
            .dmg_per = 25,
            .ap = 0.40,
            .dtype = .magic,
            .range = 525,
            .radius = 200,
            .speed = 1300,
            .windup = 0,
            .recover = 0.10,
        },
        .{
            .name = "滚动荆棘",
            .desc = "向目标位置抛投树苗，落地后在30秒内巡逻并追击附近敌人，接触爆炸造成50-150(+60%法强)魔法伤害并减速35%",
            .kind = .special,
            .style = .summon_cast,
            .cd = 12,
            .cd_per = 0,
            .mana = 60,
            .dmg = 50,
            .dmg_per = 25,
            .ap = 0.60,
            .dtype = .magic,
            .range = 1100,
            .radius = 250,
            .windup = 0.25,
            .recover = 0.10,
        },
        .{
            .name = "自然之力",
            .desc = "召唤五道向前加速推进的巨型荆棘藤蔓波浪至多3000单位，每道命中首个敌方英雄后停下造成150/225/300(+80%法强)魔法伤害与1.0-2.4秒禁锢",
            .kind = .special,
            .style = .ult_control,
            .cd = 120,
            .cd_per = 20,
            .mana = 100,
            .dmg = 150,
            .dmg_per = 75,
            .ap = 0.80,
            .dtype = .magic,
            .range = 3000,
            .radius = 350,
            .speed = 750,
            .windup = 0.25,
            .recover = 0.15,
        },
    },
};

fn sapDrainAmount(h: *const c.comp.Hero, max_hp: f32, ap: f32) f32 {
    const pct = c.effect.levelLerp(h.level, 0.04, 0.10) + 0.02 * (ap / 100.0);
    return max_hp * pct;
}

fn wRootDur(rank: u8) f32 {
    return 1.2 + 0.2 * @as(f32, @floatFromInt(c.rankIdx(rank, 5)));
}

fn applyWImpact(g: *c.Game, e: c.Entity, h: *c.comp.Hero, dst: c.Entity) void {
    const st = if (g.w.get(e, .stats)) |s| s.* else def.base;
    const rank = @max(1, h.kit.dyn.u[2]);
    const w_def = &def.abilities[1];
    const dmg = w_def.damage(rank, st);
    const tp = c.posOf(g, dst);
    const dir = c.dirTo(c.posOf(g, e), tp);
    g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = w_def.style });
    _ = c.effect.applyCc(g, e, dst, .root, wRootDur(rank), 0);
    g.emit(.{ .area = .{ .p = tp, .dir = dir.angle(), .radius = 160, .a = w_def, .src = e } });
}

fn isSaplingTag(tag: u8) bool {
    return tag == e_sapling_tag or tag == e_sapling_emp_tag;
}

fn trimOldestSaplings(g: *c.Game, owner: c.Entity, max_keep: usize) void {
    while (true) {
        var count: usize = 0;
        var oldest: c.Entity = .none;
        var min_ttl: f32 = std.math.floatMax(f32);
        var q = g.w.query(&.{ .summon, .unit });
        while (q.next()) |r| {
            const s = r.get(.summon);
            if (!r.get(.unit).alive or !s.owner.eql(owner) or !isSaplingTag(s.tag)) continue;
            count += 1;
            if (s.ttl < min_ttl) {
                min_ttl = s.ttl;
                oldest = r.e;
            }
        }
        if (count <= max_keep or oldest.isNone()) break;
        if (g.w.get(oldest, .unit)) |u| u.alive = false;
        g.w.kill(oldest);
    }
}

fn spawnSapling(g: *c.Game, owner: c.Entity, team: u8, drop_p: c.Vec2, dmg: f32, empowered: bool) void {
    trimOldestSaplings(g, owner, e_max_saplings - 1);
    _ = c.summon.spawn(g, .{
        .owner = owner,
        .team = team,
        .kind = .soldier,
        .p = drop_p,
        .ms = 420,
        .radius = 30,
        .ttl = e_sapling_ttl,
        .leash = 99999.0,
        .explode_dmg = dmg,
        .explode_radius = e_explode_radius,
        .explode_dtype = .magic,
        .untargetable = true,
        .tag = if (empowered) e_sapling_emp_tag else e_sapling_tag,
    });
    g.emit(.{ .area = .{ .p = drop_p, .dir = 0, .radius = 110, .a = &def.abilities[2], .src = owner, .variant = 1 } });
}

pub fn untargetable(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return h.kit.dyn.u[1] != 0;
}

pub fn empoweredAttack(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return h.spell.alt_cd[0] <= 0;
}

pub fn onAbilityCast(_: *c.Game, _: c.Entity, h: *c.comp.Hero, _: u8) void {
    h.spell.alt_cd[0] = @max(0.0, h.spell.alt_cd[0] - passive_cast_refund);
}

pub fn onBasicAttack(g: *c.Game, e: c.Entity, _: c.Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (h.spell.alt_cd[0] > 0) return;
    h.spell.alt_cd[0] = passive_cd;

    const hp = g.w.get(e, .health) orelse return;
    const st = if (g.w.get(e, .stats)) |s| s.* else def.base;
    const p = c.posOf(g, e);
    const drain = sapDrainAmount(h, hp.max, st.ap);
    _ = c.effect.healUnit(g, e, e, drain);

    const hits = c.effect.queryCircle(g, e, c.teamOf(g, e), p, passive_radius, .{});
    for (hits.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = drain, .dtype = .magic, .flags = .{ .proc = true }, .style = .grove });
    }
    g.fx(p, .{ .kind = .ring, .dur = 0.3, .radius = passive_radius, .color = style.vfx_pal.spectral });
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const p = c.posOf(g, e);
    const team = c.teamOf(g, e);

    switch (ctx.slot) {
        0 => {
            // Q - Bramble Smash: close knockback + frontal shockwave wave
            const dir = c.dirTo(p, ctx.cursor);
            const rect_hits = c.effect.queryRect(g, e, team, p, dir.angle(), ctx.spell.def.range, q_half_width, .{});
            const close_hits = c.effect.queryCircle(g, e, team, p, q_close_radius, .{});

            var seen: [32]c.Entity = @splat(.none);
            var nseen: usize = 0;

            for (rect_hits.slice()) |dst| {
                if (c.kits.realmIsolated(g, e, dst)) continue;
                if (nseen < seen.len) {
                    seen[nseen] = dst;
                    nseen += 1;
                }
                g.hit(.{ .src = e, .dst = dst, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style });
                _ = c.effect.applyCc(g, e, dst, .knockup, q_knockup_dur, 0);
                c.effect.displaceUnit(g, dst, p, q_knockback);
            }
            for (close_hits.slice()) |dst| {
                if (c.kits.realmIsolated(g, e, dst)) continue;
                var dup = false;
                for (seen[0..nseen]) |prev| {
                    if (prev.eql(dst)) {
                        dup = true;
                        break;
                    }
                }
                if (dup) continue;
                g.hit(.{ .src = e, .dst = dst, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style });
                _ = c.effect.applyCc(g, e, dst, .knockup, q_knockup_dur, 0);
                c.effect.displaceUnit(g, dst, p, q_knockback);
            }
            g.emit(.{ .area = .{ .p = p, .dir = dir.angle(), .radius = q_close_radius, .a = ctx.spell.def, .src = e } });
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = team,
                .start = p,
                .dir = dir,
                .speed = q_wave_speed,
                .range = ctx.spell.def.range,
                .width = q_half_width,
                .dmg = 0,
                .dtype = .magic,
                .flags = .{},
                .ability = ctx.spell.def,
                .color = style.vfx_pal.aqua,
                .no_collide = true,
                .blockable = false,
                .reflectable = false,
                .vfx_slot = 0,
                .vfx_variant = 0,
            });
        },
        1 => {
            // W - Twisted Advance: dash untargetably to target enemy (or escape toward cursor) and root
            const dir = c.dirTo(p, ctx.cursor);
            const dist = @min(ctx.spell.def.range, ctx.cursor.dist(p));
            const clamped_cursor = p.add(dir.mul(dist));
            const tgt = c.nearestEnemy(g, e, clamped_cursor, 200.0);
            h.kit.dyn.u[2] = @max(1, ctx.spell.rank);
            if (!tgt.isNone()) {
                const tp = c.posOf(g, tgt);
                const tu = g.w.get(tgt, .unit);
                const rad = if (tu) |u| u.radius else 0;
                if (tp.dist(p) <= ctx.spell.def.range + rad) {
                    if (g.w.get(e, .attack)) |at| at.target = tgt;
                    h.kit.dyn.u[1] = 1;
                    _ = c.effect.dashUnit(g, e, .{
                        .cursor = tp,
                        .range = ctx.spell.def.range + rad,
                        .speed = w_dash_speed,
                        .slot = 1,
                        .wall_mode = .cross_if_landable,
                        .hide_body = true,
                    });
                    return;
                }
            }
            // Escape / free dash
            if (c.effect.dashUnit(g, e, .{
                .cursor = ctx.cursor,
                .range = ctx.spell.def.range,
                .speed = w_dash_speed,
                .slot = 1,
                .wall_mode = .cross_if_landable,
                .hide_body = true,
            })) {
                h.kit.dyn.u[1] = 2;
            }
        },
        2 => {
            // E - Sapling Toss: parabolic throw -> landing telegraph -> patrolling chasing sapling
            const dir = c.dirTo(p, ctx.cursor);
            const dist = @min(ctx.spell.def.range, ctx.cursor.dist(p));
            const drop_p = g.nav.snap(p.add(dir.mul(dist)));
            const in_brush = c.game.map.terrain.brushAt(drop_p.mul(1.0 / c.game.map.unit_per_m)) != 0;
            const travel_dist = @max(20.0, p.dist(drop_p));
            const lob_speed = travel_dist / e_flight_dur;

            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = team,
                .start = p,
                .dir = c.dirTo(p, drop_p),
                .speed = lob_speed,
                .range = travel_dist,
                .width = 40.0,
                .dmg = 0,
                .dtype = .magic,
                .flags = .{},
                .ability = ctx.spell.def,
                .color = if (in_brush) style.vfx_pal.venom else style.vfx_pal.aqua,
                .arc_h = e_arc_h,
                .no_collide = true,
                .blockable = false,
                .reflectable = false,
                .vfx_slot = 2,
                .vfx_variant = if (in_brush) 1 else 0,
            });
            g.fx(drop_p, .{
                .kind = .telegraph_ring,
                .dur = e_flight_dur,
                .radius = 120.0,
                .team = team,
                .color = if (in_brush) style.vfx_pal.venom else style.vfx_pal.aqua,
            });
            if (g.fields.spawnGroundZone(e, team, drop_p, 120.0, e_flight_dur + c.dt, 0, 0, .magic)) |idx| {
                const f = &g.fields.list[idx];
                f.slot = 2;
                f.no_vfx = true;
                f.tag = e_pending_tag;
                f.cc_amt = ctx.dmg;
                f.hp_ticks = if (in_brush) 1 else 0;
            }
        },
        3 => {
            // R - Nature's Grasp: 5 accelerating bramble root waves behind Maokai
            const dir = c.dirTo(p, ctx.cursor);
            const perp = c.Vec2.init(-dir.y, dir.x);
            h.kit.dyn.u[4] +%= 1;
            if (h.kit.dyn.u[4] == 0) h.kit.dyn.u[4] = 1;
            h.kit.dyn.u[5] = 0;
            const cast_id: f32 = @floatFromInt(h.kit.dyn.u[4]);
            const wave_range = ctx.spell.def.range + r_back_offset;

            for (0..r_lanes) |li| {
                const lat = (@as(f32, @floatFromInt(li)) - 2.0) * r_lane_spacing;
                const start_p = p.sub(dir.mul(r_back_offset)).add(perp.mul(lat));
                _ = c.projectile.spawnLinear(g, .{
                    .src = e,
                    .team = team,
                    .start = start_p,
                    .dir = dir,
                    .speed = r_min_speed,
                    .range = wave_range,
                    .width = r_lane_half_w,
                    .dmg = ctx.dmg,
                    .dtype = .magic,
                    .flags = .{ .ability = true },
                    .push = @floatFromInt(li),
                    .ability = ctx.spell.def,
                    .color = style.vfx_pal.aqua,
                    .no_collide = true,
                    .blockable = false,
                    .reflectable = false,
                    .vfx_slot = 3,
                    .vfx_variant = 0,
                });
                const aura_e = c.projectile.spawnLinear(g, .{
                    .src = e,
                    .team = team,
                    .start = start_p,
                    .dir = dir,
                    .speed = r_min_speed,
                    .range = wave_range,
                    .width = r_lane_half_w,
                    .dmg = 0,
                    .dtype = .magic,
                    .flags = .{},
                    .push = @floatFromInt(li),
                    .ability = ctx.spell.def,
                    .color = style.vfx_pal.aqua,
                    .no_collide = true,
                    .blockable = false,
                    .reflectable = false,
                    .vfx_slot = 3,
                    .vfx_variant = 1,
                });
                if (g.w.get(aura_e, .proj)) |ap| ap.return_dmg = cast_id;
            }
            // Tag primary waves with the cast_id too
            var pq = g.w.query(&.{ .proj });
            while (pq.next()) |pr| {
                const proj = pr.get(.proj);
                if (proj.src.eql(e) and proj.vfx_slot == 3 and proj.vfx_variant == 0 and proj.return_dmg == 0) {
                    proj.return_dmg = cast_id;
                }
            }
            g.emit(.{ .area = .{ .p = p, .dir = dir.angle(), .radius = r_wall_half_width, .a = ctx.spell.def, .src = e, .variant = 1 } });
        },
        else => {},
    }
}

pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    if (g.aliveUnit(e) == null) {
        h.kit.dyn.u[1] = 0;
        h.kit.dyn.f[8] = 0;
        return;
    }
    const p = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const d = c.dyn(h);

    // Windup telegraphs (Q / E / R) emitted once at cast start.
    if (h.cast.slot == 0 or h.cast.slot == 2 or h.cast.slot == 3) {
        if (d.f[8] <= 0) {
            d.f[8] = 1;
            const ab = &def.abilities[h.cast.slot];
            const dir = c.dirTo(p, h.cast.at);
            switch (h.cast.slot) {
                0 => {
                    g.fx(p, .{
                        .kind = .telegraph_rect,
                        .dur = h.cast.t + c.dt,
                        .radius = ab.range,
                        .width = q_half_width,
                        .dir = dir.angle(),
                        .to = p.add(dir.mul(ab.range)),
                        .team = team,
                        .color = style.vfx_pal.aqua,
                    });
                    g.fx(p, .{
                        .kind = .telegraph_ring,
                        .dur = h.cast.t + c.dt,
                        .radius = q_close_radius,
                        .team = team,
                        .color = style.vfx_pal.spectral,
                    });
                },
                2 => {
                    const dist = @min(ab.range, h.cast.at.dist(p));
                    const drop_p = g.nav.snap(p.add(dir.mul(dist)));
                    g.fx(drop_p, .{
                        .kind = .telegraph_ring,
                        .dur = h.cast.t + c.dt,
                        .radius = 120.0,
                        .team = team,
                        .color = style.vfx_pal.aqua,
                    });
                },
                3 => {
                    g.fx(p, .{
                        .kind = .telegraph_rect,
                        .dur = h.cast.t + c.dt,
                        .radius = 1200.0,
                        .width = r_wall_half_width,
                        .dir = dir.angle(),
                        .to = p.add(dir.mul(1200.0)),
                        .team = team,
                        .color = style.vfx_pal.aqua,
                    });
                },
                else => {},
            }
        }
    } else {
        d.f[8] = 0;
    }

    // W - Twisted Advance homing / landing
    if (h.kit.dyn.u[1] == 1) {
        const at = g.w.get(e, .attack);
        const m = g.w.get(e, .mover);
        if (at != null and m != null and g.aliveUnit(at.?.target) != null) {
            const tgt = at.?.target;
            const tp = c.posOf(g, tgt);
            const dist = p.dist(tp);
            if (dist <= w_arrive_dist) {
                c.movement.stop(m.?);
                h.kit.dyn.u[1] = 0;
                applyWImpact(g, e, h, tgt);
            } else {
                const wdir = c.dirTo(p, tp);
                m.?.dash_vel = wdir.mul(w_dash_speed);
                m.?.dash_t = @max(c.dt, dist / w_dash_speed);
                m.?.dash_slot = 1;
                m.?.dash_hide_body = true;
            }
        } else {
            if (m) |mv| c.movement.stop(mv);
            h.kit.dyn.u[1] = 0;
        }
    } else if (h.kit.dyn.u[1] == 2) {
        if (g.w.get(e, .mover)) |m| {
            if (m.dash_t <= 0) {
                h.kit.dyn.u[1] = 0;
                const near = c.nearestEnemy(g, e, p, 120.0);
                if (!near.isNone()) applyWImpact(g, e, h, near);
            }
        } else {
            h.kit.dyn.u[1] = 0;
        }
    }

    // E - Sapling landing from lob flight
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or f.left <= 0 or !f.owner.eql(e) or f.tag != e_pending_tag) continue;
        if (f.left <= c.dt * 1.5) {
            const drop_p = f.p;
            const dmg = f.cc_amt;
            const empowered = f.hp_ticks != 0;
            f.* = .{};
            spawnSapling(g, e, team, drop_p, dmg, empowered);
        }
    }

    // E - Sapling patrol & chase AI
    var sq = g.w.query(&.{ .summon, .unit, .pos, .order });
    while (sq.next()) |sr| {
        const s = sr.get(.summon);
        const su = sr.get(.unit);
        if (!su.alive or !s.owner.eql(e) or !isSaplingTag(s.tag)) continue;
        const spos = sr.get(.pos);
        const sorder = sr.get(.order);
        const tgt = c.nearestEnemy(g, e, spos.p, e_aggro_range);
        if (tgt.isNone()) {
            sorder.* = .{};
            continue;
        }
        const tp = c.posOf(g, tgt);
        const tu = g.w.get(tgt, .unit) orelse continue;
        if (spos.p.dist(tp) <= e_detonate_range + tu.radius) {
            const det_p = spos.p;
            const is_emp = s.tag == e_sapling_emp_tag;
            c.summon.explode(g, sr.e);
            _ = c.circleHit(g, e, det_p, e_explode_radius, &def.abilities[2], 0, .slow, e_slow_dur, if (is_emp) e_slow_emp_amt else e_slow_amt, .{});
            g.emit(.{ .area = .{ .p = det_p, .dir = 0, .radius = e_explode_radius, .a = &def.abilities[2], .src = e, .variant = if (is_emp) 2 else 0 } });
            su.alive = false;
            g.w.kill(sr.e);
        } else {
            sorder.* = .{ .kind = .move, .point = tp };
        }
    }

    // R - Nature's Grasp: 5 accelerating bramble waves, each stopping on first enemy hero hit
    var kill_lanes: [r_lanes]bool = @splat(false);
    var kill_cast_id: [r_lanes]f32 = @splat(0);
    var pq = g.w.query(&.{ .proj, .pos });
    while (pq.next()) |pr| {
        const proj = pr.get(.proj);
        if (!proj.src.eql(e) or proj.vfx_slot != 3) continue;
        const dist_traveled = @max(0.0, proj.max_range - proj.left);
        const t_accel = std.math.clamp(dist_traveled / r_accel_dist, 0.0, 1.0);
        proj.speed = r_min_speed + (r_max_speed - r_min_speed) * t_accel;
        if (proj.vfx_variant != 0) continue;

        const lane: usize = @intFromFloat(@round(proj.push));
        if (lane >= r_lanes) continue;
        const pos_p = pr.get(.pos).p;
        const prev_p = pr.get(.pos).prev;
        const cast_id = proj.return_dmg;
        const enemy_team = 1 - team;

        var uq = g.w.query(&.{ .unit, .pos, .health });
        while (uq.next()) |ur| {
            const uu = ur.get(.unit);
            if (uu.kind.structure() or !g.targetable(ur.e, team)) continue;
            if (c.kits.realmIsolated(g, e, ur.e)) continue;
            const up = ur.get(.pos).p;
            if (c.Vec2.segDist(up, prev_p, pos_p) > r_lane_half_w + uu.radius) continue;

            if (uu.kind == .hero) {
                var hero_bit: ?u3 = null;
                for (g.heroes[enemy_team], 0..) |he, hi| {
                    if (he.eql(ur.e)) {
                        hero_bit = @intCast(hi);
                        break;
                    }
                }
                const same_cast = @abs(@as(f32, @floatFromInt(h.kit.dyn.u[4])) - cast_id) < 0.5;
                const already_hit = if (hero_bit) |hb|
                    same_cast and (h.kit.dyn.u[5] & (@as(u8, 1) << hb)) != 0
                else blk: {
                    var found = false;
                    for (proj.hits[0..proj.nhits]) |hh| if (hh.eql(ur.e)) {
                        found = true;
                        break;
                    };
                    break :blk found;
                };
                if (!already_hit) {
                    if (hero_bit) |hb| {
                        if (same_cast) h.kit.dyn.u[5] |= (@as(u8, 1) << hb);
                    }
                    const dist_frac = std.math.clamp(dist_traveled / 1500.0, 0.0, 1.0);
                    const root_dur = r_root_min + (r_root_max - r_root_min) * dist_frac;
                    g.hit(.{ .src = e, .dst = ur.e, .amount = proj.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
                    _ = c.effect.applyCc(g, e, ur.e, .root, root_dur, 0);
                    g.emit(.{ .area = .{ .p = pos_p, .dir = proj.dir.angle(), .radius = 140, .a = &def.abilities[3], .src = e } });
                }
                kill_lanes[lane] = true;
                kill_cast_id[lane] = cast_id;
                break;
            } else {
                var seen = false;
                for (proj.hits[0..proj.nhits]) |hh| if (hh.eql(ur.e)) {
                    seen = true;
                    break;
                };
                if (!seen and proj.nhits < proj.hits.len) {
                    proj.hits[proj.nhits] = ur.e;
                    proj.nhits += 1;
                    const dist_frac = std.math.clamp(dist_traveled / 1500.0, 0.0, 1.0);
                    const root_dur = r_root_min + (r_root_max - r_root_min) * dist_frac;
                    g.hit(.{ .src = e, .dst = ur.e, .amount = proj.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
                    _ = c.effect.applyCc(g, e, ur.e, .root, root_dur, 0);
                }
            }
        }
    }
    var pq2 = g.w.query(&.{ .proj });
    while (pq2.next()) |pr2| {
        const proj = pr2.get(.proj);
        if (!proj.src.eql(e) or proj.vfx_slot != 3) continue;
        const lane: usize = @intFromFloat(@round(proj.push));
        if (lane < r_lanes and kill_lanes[lane] and @abs(proj.return_dmg - kill_cast_id[lane]) < 0.5) {
            g.w.kill(pr2.e);
        }
    }
}

pub fn aiCombo(
    g: *c.Game,
    e: c.Entity,
    h: *c.comp.Hero,
    st: *c.data.Stats,
    p: c.Vec2,
    slot: u8,
    a: *const c.data.Ability,
    tp: c.Vec2,
    vel: c.Vec2,
    dist: f32,
    ehp: *const c.comp.Health,
) bool {
    _ = st;
    _ = p;
    if (h.kit.dyn.u[1] != 0) return false;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        3 => if (dist <= 1800.0 and (ehp.hp < ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.75)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp.add(vel.mul(0.30)) } });
            return true;
        },
        2 => if (dist <= a.range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp.add(vel.mul(0.25)) } });
            return true;
        },
        1 => if (dist <= a.range * 0.95) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp } });
            return true;
        },
        0 => if (dist <= a.range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
            return true;
        },
        else => {},
    }
    return false;
}

test "maokai passive sap magic heals and recharges faster on spell casts" {
    const g = try c.testDuel(.maokai);
    defer g.destroy();
    const hero = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6510, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(hero, .hero).?;
    const hp = g.w.get(hero, .health).?;
    h.mp = g.w.get(hero, .stats).?.mp;
    hp.hp = hp.max * 0.5;
    const before_hp = hp.hp;

    try std.testing.expect(h.spell.alt_cd[0] <= 0);
    g.command(hero, .{ .attack = foe });
    c.runSim(g, 1.0);
    g.command(hero, .stop);
    try std.testing.expect(h.spell.alt_cd[0] > 0);
    try std.testing.expect(hp.hp > before_hp);

    const cd_before_cast = h.spell.alt_cd[0];
    g.command(hero, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.5);
    try std.testing.expect(h.spell.alt_cd[0] < cd_before_cast - 3.5);
}

test "maokai Q knockback and W untargetable root" {
    const g = try c.testDuel(.maokai);
    defer g.destroy();
    const hero = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6550, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(hero, .hero).?;
    h.mp = g.w.get(hero, .stats).?.mp;
    const fhp = g.w.get(foe, .health).?;
    fhp.hp = fhp.max;
    const start_dist = c.posOf(g, hero).dist(c.posOf(g, foe));

    // Q emits telegraph_rect + telegraph_ring during 0.35s windup, then knocks foe away and deals damage
    g.command(hero, .{ .cast = .{ .slot = 0, .at = .{ .x = 6550, .y = 7000 } } });
    c.runSim(g, 0.15);
    var saw_q_rect = false;
    var saw_q_ring = false;
    var fq_q = g.w.query(&.{.fx});
    while (fq_q.next()) |fr| {
        const fx = fr.get(.fx);
        if (fx.kind == .telegraph_rect and fx.width == q_half_width) saw_q_rect = true;
        if (fx.kind == .telegraph_ring and fx.radius == q_close_radius) saw_q_ring = true;
    }
    try std.testing.expect(saw_q_rect and saw_q_ring);
    c.runSim(g, 0.45);
    try std.testing.expect(fhp.hp < fhp.max);
    try std.testing.expect(c.posOf(g, hero).dist(c.posOf(g, foe)) > start_dist + 100.0);

    // W dashes untargetably to foe and roots
    g.teleport(foe, .{ .x = 6850, .y = 7000 });
    g.tick();
    fhp.hp = fhp.max;
    g.command(hero, .{ .cast = .{ .slot = 1, .at = .{ .x = 6850, .y = 7000 } } });
    c.runSim(g, 0.1);
    try std.testing.expect(untargetable(g, hero, h));
    c.runSim(g, 0.5);
    try std.testing.expect(!untargetable(g, hero, h));
    try std.testing.expect(fhp.hp < fhp.max);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.root));
}

test "maokai E sapling lobs, chases and slows and R 5-wave brambles advance and root" {
    const g = try c.testDuel(.maokai);
    defer g.destroy();
    const hero = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 7100, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(hero, .hero).?;
    h.mp = g.w.get(hero, .stats).?.mp;
    const fhp = g.w.get(foe, .health).?;
    fhp.hp = fhp.max;

    // E throws sapling in parabolic arc with telegraph_ring, lands at 6900, chases foe at 7100 and explodes
    g.command(hero, .{ .cast = .{ .slot = 2, .at = .{ .x = 6900, .y = 7000 } } });
    c.runSim(g, 0.35);
    var saw_e_ring = false;
    var fq_e = g.w.query(&.{.fx});
    while (fq_e.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == 120.0) saw_e_ring = true;
    }
    try std.testing.expect(saw_e_ring);
    c.runSim(g, 1.15);
    try std.testing.expect(fhp.hp < fhp.max);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));

    // R emits telegraph_rect during windup, spawns 5 advancing waves; center lane stops and roots foe while outer lanes continue
    g.teleport(hero, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 7100, .y = 7020 });
    g.tick();
    fhp.hp = fhp.max;
    h.mp = g.w.get(hero, .stats).?.mp;

    g.command(hero, .{ .cast = .{ .slot = 3, .at = .{ .x = 7100, .y = 7000 } } });
    c.runSim(g, 0.10);
    var saw_r_rect = false;
    var fq_r = g.w.query(&.{.fx});
    while (fq_r.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_rect and fr.get(.fx).width == r_wall_half_width) saw_r_rect = true;
    }
    try std.testing.expect(saw_r_rect);
    c.runSim(g, 2.20);
    try std.testing.expect(fhp.hp < fhp.max);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.root));
    var center_alive = false;
    var outer_alive = false;
    var pq = g.w.query(&.{.proj});
    while (pq.next()) |pr| {
        const proj = pr.get(.proj);
        if (!proj.src.eql(hero) or proj.vfx_slot != 3) continue;
        const lane: usize = @intFromFloat(@round(proj.push));
        if (lane == 2) center_alive = true else outer_alive = true;
    }
    try std.testing.expect(!center_alive);
    try std.testing.expect(outer_alive);
}
