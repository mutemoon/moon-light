const c = @import("common.zig");
const K = .{ .p_cd = @as(f32, 12.0), .p_ref = @as(f32, 4.0), .p_r = @as(f32, 250.0), .q_hw = @as(f32, 110.0), .q_close = @as(f32, 220.0), .q_kb = @as(f32, 250.0), .q_up = @as(f32, 0.25), .q_spd = @as(f32, 1050.0), .w_spd = @as(f32, 1300.0), .w_arr = @as(f32, 80.0), .e_tag = @as(u8, 1), .e_emp = @as(u8, 3), .e_pend = @as(u8, 4), .e_max = @as(u8, 5), .e_dur = @as(f32, 0.65), .e_arc = @as(f32, 2.8), .e_aggro = @as(f32, 500.0), .e_det = @as(f32, 75.0), .e_rad = @as(f32, 250.0), .e_slow = @as(f32, 0.35), .e_slow_emp = @as(f32, 0.45), .e_sdur = @as(f32, 2.0), .e_ttl = @as(f32, 30.0), .r_lanes = @as(usize, 5), .r_sp = @as(f32, 140.0), .r_lhw = @as(f32, 68.0), .r_back = @as(f32, 140.0), .r_min = @as(f32, 160.0), .r_max = @as(f32, 750.0), .r_acc = @as(f32, 900.0), .r_whw = @as(f32, 350.0), .r_rmin = @as(f32, 1.0), .r_rmax = @as(f32, 2.4) };
pub const def: c.data.HeroDef = .{
    .name = "茂凯",
    .title = "扭曲树精",
    .role = "坦克",
    .lore = "受暗影侵蚀却依然守护生命之泉的古树精魄，以荆棘与树苗封锁战场。",
    .passive = .{ "吸元术", "每次施法缩减充能冷却4秒；就绪后下次普攻吸取周围敌人4-10%(+2%每100法强)最大生命值的生命" },
    .base = .{ .hp = 635, .mp = 375, .hp_regen = 1.0, .mp_regen = 1.44, .ad = 64, .armor = 39, .mr = 32, .attack_speed = 0.80, .ms = 335, .range = 125 },
    .per = .{ .hp = 109, .mp = 43, .hp_regen = 0.15, .mp_regen = 0.12, .ad = 3.3, .armor = 5.2, .mr = 2.05, .as_pct = 0.02125 },
    .projectile_speed = 0,
    .visual_base = .warden,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_shield, .steelcaps, .sunfire_aegis, .spirit_visage, .unending_despair, .thornmail, .jaksho },
    .abilities = .{
        .{ .name = "荆棘缠绕", .desc = "向前挥拳砸地，对350范围内敌人造成65-185(+60%法强)魔法伤害、击退250单位并打断敌方技能", .kind = .special, .style = .grove, .cd = 7, .cd_per = 0.5, .mana = 50, .dmg = 65, .dmg_per = 30, .ap = 0.60, .dtype = .magic, .range = 350, .radius = 220, .windup = 0.35, .recover = 0.15 },
        .{ .name = "扭曲突刺", .desc = "化作无法选中的荆棘突进至目标位置，落地对目标造成50-150(+40%法强)魔法伤害并禁锢1.2-2.0秒", .kind = .special, .style = .dash_strike, .cd = 13, .cd_per = 1, .mana = 40, .dmg = 50, .dmg_per = 25, .ap = 0.40, .dtype = .magic, .range = 525, .radius = 200, .speed = 1300, .windup = 0, .recover = 0.10 },
        .{ .name = "滚动荆棘", .desc = "向目标位置抛投树苗，落地后在30秒内巡逻并追击附近敌人，接触爆炸造成50-150(+60%法强)魔法伤害并减速35%", .kind = .special, .style = .summon_cast, .cd = 12, .cd_per = 0, .mana = 60, .dmg = 50, .dmg_per = 25, .ap = 0.60, .dtype = .magic, .range = 1100, .radius = 250, .windup = 0.25, .recover = 0.10 },
        .{ .name = "自然之力", .desc = "召唤五道向前加速推进的巨型荆棘藤蔓波浪至多3000单位，每道命中首个敌方英雄后停下造成150/225/300(+80%法强)魔法伤害与1.0-2.4秒禁锢", .kind = .special, .style = .ult_control, .cd = 120, .cd_per = 20, .mana = 100, .dmg = 150, .dmg_per = 75, .ap = 0.80, .dtype = .magic, .range = 3000, .radius = 350, .speed = 750, .windup = 0.25, .recover = 0.15 },
    },
};
fn hasEntity(list: []const c.Entity, dst: c.Entity) bool {
    for (list) |it| if (it.eql(dst)) return true;
    return false;
}
fn applyWImpact(g: *c.Game, e: c.Entity, h: *c.comp.Hero, dst: c.Entity) void {
    const rank = @max(1, c.dynConst(h).u[2]);
    const w_def = &def.abilities[1];
    const tp = c.posOf(g, dst);
    g.hit(.{ .src = e, .dst = dst, .amount = w_def.damage(rank, if (c.st(g, e)) |s| s.* else def.base), .dtype = .magic, .flags = .{ .ability = true }, .style = w_def.style });
    _ = c.applyCc(g, e, dst, .root, 1.2 + 0.2 * @as(f32, @floatFromInt(c.rankIdx(rank, 5))), 0);
    g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(c.posOf(g, e), tp).angle(), .radius = 160, .a = w_def, .src = e } });
}
fn spawnSapling(g: *c.Game, owner: c.Entity, team: u8, drop_p: c.Vec2, dmg: f32, empowered: bool) void {
    while (true) {
        var count: usize = 0;
        var oldest: c.Entity = .none;
        var min_ttl: f32 = c.std.math.floatMax(f32);
        var q = g.w.query(&.{ .summon, .unit });
        while (q.next()) |r| {
            const s = r.get(.summon);
            if (!r.get(.unit).alive or !s.owner.eql(owner) or (s.tag != K.e_tag and s.tag != K.e_emp)) continue;
            count += 1;
            if (s.ttl < min_ttl) {
                min_ttl = s.ttl;
                oldest = r.e;
            }
        }
        if (count <= K.e_max - 1 or oldest.isNone()) break;
        if (c.unit(g, oldest)) |u| u.alive = false;
        g.w.kill(oldest);
    }
    _ = c.summon.spawn(g, .{ .owner = owner, .team = team, .kind = .soldier, .p = drop_p, .ms = 420, .radius = 30, .ttl = K.e_ttl, .leash = 99999.0, .explode_dmg = dmg, .explode_radius = K.e_rad, .explode_dtype = .magic, .untargetable = true, .tag = if (empowered) K.e_emp else K.e_tag });
    g.emit(.{ .area = .{ .p = drop_p, .dir = 0, .radius = 110, .a = &def.abilities[2], .src = owner, .variant = 1 } });
}
fn qSmite(g: *c.Game, e: c.Entity, dst: c.Entity, p: c.Vec2, a: *const c.data.Ability, dmg: f32) void {
    g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = a.style });
    _ = c.applyCc(g, e, dst, .knockup, K.q_up, 0);
    c.displaceUnit(g, dst, p, K.q_kb);
}
fn applyRRoot(g: *c.Game, e: c.Entity, dst: c.Entity, dmg: f32, dist_traveled: f32) void {
    g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
    _ = c.applyCc(g, e, dst, .root, K.r_rmin + (K.r_rmax - K.r_rmin) * c.std.math.clamp(dist_traveled / 1500.0, 0.0, 1.0), 0);
}
pub fn untargetable(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return c.dynConst(h).u[1] != 0;
}
pub fn empoweredAttack(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return h.spell.alt_cd[0] <= 0;
}
pub fn onAbilityCast(_: *c.Game, _: c.Entity, h: *c.comp.Hero, _: u8) void {
    h.spell.alt_cd[0] = @max(0.0, h.spell.alt_cd[0] - K.p_ref);
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, _: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    if (h.spell.alt_cd[0] > 0) return;
    h.spell.alt_cd[0] = K.p_cd;
    const hp = c.hp(g, e) orelse return;
    const p = c.posOf(g, e);
    const drain = hp.max * (c.effect.levelLerp(h.level, 0.04, 0.10) + 0.02 * ((if (c.st(g, e)) |s| s.* else def.base).ap / 100.0));
    _ = c.healUnit(g, e, e, drain);
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), p, K.p_r, .{}).slice()) |dst| if (!c.kits.realmIsolated(g, e, dst)) g.hit(.{ .src = e, .dst = dst, .amount = drain, .dtype = .magic, .flags = .{ .proc = true }, .style = .grove });
    g.fx(p, .{ .kind = .ring, .dur = 0.3, .radius = K.p_r, .color = c.style.vfx_pal.spectral });
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const p = c.posOf(ctx.g, ctx.e);
    const team = c.teamOf(ctx.g, ctx.e);
    switch (ctx.slot) {
        0 => {
            const dir = c.dirTo(p, ctx.cursor);
            var seen: [32]c.Entity = @splat(.none);
            var nseen: usize = 0;
            for (c.effect.queryRect(ctx.g, ctx.e, team, p, dir.angle(), ctx.spell.def.range, K.q_hw, .{}).slice()) |dst| if (!c.kits.realmIsolated(ctx.g, ctx.e, dst)) {
                if (nseen < seen.len) {
                    seen[nseen] = dst;
                    nseen += 1;
                }
                qSmite(ctx.g, ctx.e, dst, p, ctx.spell.def, ctx.dmg);
            };
            for (c.effect.queryCircle(ctx.g, ctx.e, team, p, K.q_close, .{}).slice()) |dst| if (!c.kits.realmIsolated(ctx.g, ctx.e, dst) and !hasEntity(seen[0..nseen], dst)) qSmite(ctx.g, ctx.e, dst, p, ctx.spell.def, ctx.dmg);
            ctx.g.emit(.{ .area = .{ .p = p, .dir = dir.angle(), .radius = K.q_close, .a = ctx.spell.def, .src = ctx.e } });
            _ = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, 0, .{ .start = p, .dir = dir, .speed = K.q_spd, .width = K.q_hw, .flags = .{}, .color = c.style.vfx_pal.aqua, .no_collide = true, .blockable = false, .reflectable = false, .vfx_slot = 0 });
        },
        1 => {
            const dir = c.dirTo(p, ctx.cursor);
            const tgt = c.nearestEnemy(ctx.g, ctx.e, p.add(dir.mul(@min(ctx.spell.def.range, ctx.cursor.dist(p)))), 200.0);
            d.u[2] = @max(1, ctx.spell.rank);
            if (!tgt.isNone()) {
                const tp = c.posOf(ctx.g, tgt);
                const rad = c.radiusOf(ctx.g, tgt);
                if (tp.dist(p) <= ctx.spell.def.range + rad) {
                    if (c.atk(ctx.g, ctx.e)) |at| at.target = tgt;
                    d.u[1] = 1;
                    _ = c.dashUnit(ctx.g, ctx.e, .{ .cursor = tp, .range = ctx.spell.def.range + rad, .speed = K.w_spd, .slot = 1, .wall_mode = .cross_if_landable, .hide_body = true });
                    return;
                }
            }
            if (c.dashUnit(ctx.g, ctx.e, .{ .cursor = ctx.cursor, .range = ctx.spell.def.range, .speed = K.w_spd, .slot = 1, .wall_mode = .cross_if_landable, .hide_body = true })) d.u[1] = 2;
        },
        2 => {
            const dir = c.dirTo(p, ctx.cursor);
            const drop_p = ctx.g.nav.snap(p.add(dir.mul(@min(ctx.spell.def.range, ctx.cursor.dist(p)))));
            const in_brush = c.game.map.terrain.brushAt(drop_p.mul(1.0 / c.game.map.unit_per_m)) != 0;
            const travel_dist = @max(20.0, p.dist(drop_p));
            const col = if (in_brush) c.style.vfx_pal.venom else c.style.vfx_pal.aqua;
            _ = c.spawnLinear(ctx.g, ctx.e, drop_p, ctx.spell.def, 0, .{ .start = p, .dir = c.dirTo(p, drop_p), .speed = travel_dist / K.e_dur, .range = travel_dist, .width = 40.0, .flags = .{}, .color = col, .arc_h = K.e_arc, .no_collide = true, .blockable = false, .reflectable = false, .vfx_slot = 2, .vfx_variant = if (in_brush) 1 else 0 });
            ctx.g.fx(drop_p, .{ .kind = .telegraph_ring, .dur = K.e_dur, .radius = 120.0, .team = team, .color = col });
            if (c.spawnZone(ctx.g, ctx.e, drop_p, 120.0, K.e_dur + c.dt, .{ .slot = 2, .tag = K.e_pend, .no_vfx = true, .cc_amt = ctx.dmg })) |f| f.hp_ticks = if (in_brush) 1 else 0;
        },
        3 => {
            const dir = c.dirTo(p, ctx.cursor);
            const perp = c.Vec2.init(-dir.y, dir.x);
            d.u[4] = if (d.u[4] == 255) 1 else d.u[4] + 1;
            d.u[5] = 0;
            const cast_id: f32 = @floatFromInt(d.u[4]);
            for (0..K.r_lanes) |li| {
                const start_p = p.sub(dir.mul(K.r_back)).add(perp.mul((@as(f32, @floatFromInt(li)) - 2.0) * K.r_sp));
                for ([2]struct { f32, c.comp.DamageFlags, u8 }{ .{ ctx.dmg, .{ .ability = true }, 0 }, .{ 0, .{}, 1 } }) |cfg| {
                    const pe = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, cfg[0], .{ .start = start_p, .dir = dir, .speed = K.r_min, .range = ctx.spell.def.range + K.r_back, .width = K.r_lhw, .flags = cfg[1], .push = @floatFromInt(li), .color = c.style.vfx_pal.aqua, .no_collide = true, .blockable = false, .reflectable = false, .vfx_slot = 3, .vfx_variant = cfg[2] });
                    if (ctx.g.w.get(pe, .proj)) |pr| pr.return_dmg = cast_id;
                }
            }
            ctx.g.emit(.{ .area = .{ .p = p, .dir = dir.angle(), .radius = K.r_whw, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (g.aliveUnit(e) == null) {
        d.u[1] = 0;
        d.f[8] = 0;
        return;
    }
    const p = c.posOf(g, e);
    const team = c.teamOf(g, e);
    if (h.cast.slot == 0 or h.cast.slot == 2 or h.cast.slot == 3) {
        if (d.f[8] <= 0) {
            d.f[8] = 1;
            const ab = &def.abilities[h.cast.slot];
            const dir = c.dirTo(p, h.cast.at);
            const dur = h.cast.t + c.dt;
            switch (h.cast.slot) {
                0 => {
                    g.fx(p, .{ .kind = .telegraph_rect, .dur = dur, .radius = ab.range, .width = K.q_hw, .dir = dir.angle(), .to = p.add(dir.mul(ab.range)), .team = team, .color = c.style.vfx_pal.aqua });
                    g.fx(p, .{ .kind = .telegraph_ring, .dur = dur, .radius = K.q_close, .team = team, .color = c.style.vfx_pal.spectral });
                },
                2 => g.fx(g.nav.snap(p.add(dir.mul(@min(ab.range, h.cast.at.dist(p))))), .{ .kind = .telegraph_ring, .dur = dur, .radius = 120.0, .team = team, .color = c.style.vfx_pal.aqua }),
                3 => g.fx(p, .{ .kind = .telegraph_rect, .dur = dur, .radius = 1200.0, .width = K.r_whw, .dir = dir.angle(), .to = p.add(dir.mul(1200.0)), .team = team, .color = c.style.vfx_pal.aqua }),
                else => {},
            }
        }
    } else d.f[8] = 0;
    if (d.u[1] == 1) {
        const at = c.atk(g, e);
        const m = c.mov(g, e);
        if (at != null and m != null and g.aliveUnit(at.?.target) != null) {
            const tgt = at.?.target;
            const tp = c.posOf(g, tgt);
            const dist = p.dist(tp);
            if (dist <= K.w_arr) {
                c.movement.stop(m.?);
                d.u[1] = 0;
                applyWImpact(g, e, h, tgt);
            } else {
                m.?.dash_vel = c.dirTo(p, tp).mul(K.w_spd);
                m.?.dash_t = @max(c.dt, dist / K.w_spd);
                m.?.dash_slot = 1;
                m.?.dash_hide_body = true;
            }
        } else {
            if (m) |mv| c.movement.stop(mv);
            d.u[1] = 0;
        }
    } else if (d.u[1] == 2) {
        if (c.mov(g, e)) |m| {
            if (m.dash_t <= 0) {
                d.u[1] = 0;
                const near = c.nearestEnemy(g, e, p, 120.0);
                if (!near.isNone()) applyWImpact(g, e, h, near);
            }
        } else d.u[1] = 0;
    }
    for (&g.fields.list) |*f| if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(e) and f.tag == K.e_pend and f.left <= c.dt * 1.5) {
        const drop_p = f.p;
        const dmg = f.cc_amt;
        const emp = f.hp_ticks != 0;
        f.* = .{};
        spawnSapling(g, e, team, drop_p, dmg, emp);
    };
    var sq = g.w.query(&.{ .summon, .unit, .pos, .order });
    while (sq.next()) |sr| {
        const s = sr.get(.summon);
        const su = sr.get(.unit);
        if (!su.alive or !s.owner.eql(e) or (s.tag != K.e_tag and s.tag != K.e_emp)) continue;
        const spos = sr.get(.pos).p;
        const sorder = sr.get(.order);
        const tgt = c.nearestEnemy(g, e, spos, K.e_aggro);
        if (tgt.isNone()) {
            sorder.* = .{};
            continue;
        }
        const tp = c.posOf(g, tgt);
        if (spos.dist(tp) <= K.e_det + c.radiusOf(g, tgt)) {
            const is_emp = s.tag == K.e_emp;
            c.summon.explode(g, sr.e);
            _ = c.circleHit(g, e, spos, K.e_rad, &def.abilities[2], 0, .{ .kind = .slow, .dur = K.e_sdur, .amt = if (is_emp) K.e_slow_emp else K.e_slow }, .{});
            g.emit(.{ .area = .{ .p = spos, .dir = 0, .radius = K.e_rad, .a = &def.abilities[2], .src = e, .variant = if (is_emp) 2 else 0 } });
            su.alive = false;
            g.w.kill(sr.e);
        } else sorder.* = .{ .kind = .move, .point = tp };
    }
    var kill_lanes: [K.r_lanes]bool = @splat(false);
    var kill_cast_id: [K.r_lanes]f32 = @splat(0);
    var pq = g.w.query(&.{ .proj, .pos });
    while (pq.next()) |pr| {
        const proj = pr.get(.proj);
        if (!proj.src.eql(e) or proj.vfx_slot != 3) continue;
        const dist_traveled = @max(0.0, proj.max_range - proj.left);
        proj.speed = K.r_min + (K.r_max - K.r_min) * c.std.math.clamp(dist_traveled / K.r_acc, 0.0, 1.0);
        if (proj.vfx_variant != 0) continue;
        const lane: usize = @intFromFloat(@round(proj.push));
        if (lane >= K.r_lanes) continue;
        const pos_p = pr.get(.pos).p;
        const prev_p = pr.get(.pos).prev;
        const cast_id = proj.return_dmg;
        var uq = g.w.query(&.{ .unit, .pos, .health });
        while (uq.next()) |ur| {
            const uu = ur.get(.unit);
            if (uu.kind.structure() or !g.targetable(ur.e, team) or c.kits.realmIsolated(g, e, ur.e) or c.Vec2.segDist(ur.get(.pos).p, prev_p, pos_p) > K.r_lhw + uu.radius) continue;
            if (uu.kind == .hero) {
                const hero_bit: ?u3 = for (g.heroes[1 - team], 0..) |he, hi| {
                    if (he.eql(ur.e)) break @intCast(hi);
                } else null;
                const same_cast = @abs(@as(f32, @floatFromInt(d.u[4])) - cast_id) < 0.5;
                if (!(if (hero_bit) |hb| same_cast and (d.u[5] & (@as(u8, 1) << hb)) != 0 else hasEntity(proj.hits[0..proj.nhits], ur.e))) {
                    if (hero_bit) |hb| if (same_cast) {
                        d.u[5] |= (@as(u8, 1) << hb);
                    };
                    applyRRoot(g, e, ur.e, proj.dmg, dist_traveled);
                    g.emit(.{ .area = .{ .p = pos_p, .dir = proj.dir.angle(), .radius = 140, .a = &def.abilities[3], .src = e } });
                }
                kill_lanes[lane] = true;
                kill_cast_id[lane] = cast_id;
                break;
            } else if (!hasEntity(proj.hits[0..proj.nhits], ur.e) and proj.nhits < proj.hits.len) {
                proj.hits[proj.nhits] = ur.e;
                proj.nhits += 1;
                applyRRoot(g, e, ur.e, proj.dmg, dist_traveled);
            }
        }
    }
    var pq2 = g.w.query(&.{.proj});
    while (pq2.next()) |pr2| {
        const proj = pr2.get(.proj);
        if (!proj.src.eql(e) or proj.vfx_slot != 3) continue;
        const lane: usize = @intFromFloat(@round(proj.push));
        if (lane < K.r_lanes and kill_lanes[lane] and @abs(proj.return_dmg - kill_cast_id[lane]) < 0.5) g.w.kill(pr2.e);
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    if (c.dynConst(ctx.h).u[1] != 0) return false;
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        3 => if (ctx.dist <= 1800.0 and (ctx.ehp.hp < ctx.ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.75)) ctx.cast(ctx.tp.add(ctx.vel.mul(0.30))) else false,
        2 => c.aiLead(ctx, ctx.a.range * 0.92, 0.25),
        1 => c.aiTarget(ctx, ctx.a.range * 0.95),
        0 => c.aiTarget(ctx, ctx.a.range * 0.92),
        else => false,
    };
}
fn maokaiRig(fx: f32, fy: f32) !c.Rig {
    var r = try c.Rig.init(.maokai);
    r.maxFoe();
    r.foeAt(fx, fy);
    r.run(0.05);
    r.fullMp();
    return r;
}
fn hasFxDim(r: c.Rig, kind: c.comp.FxKind, rad: f32, width: f32) bool {
    var fq = r.g.w.query(&.{.fx});
    while (fq.next()) |fr| {
        const fx = fr.get(.fx);
        if (fx.kind == kind and (rad == 0 or fx.radius == rad) and (width == 0 or fx.width == width)) return true;
    }
    return false;
}
test "maokai passive sap magic heals and recharges faster on spell casts" {
    var r = try maokaiRig(6510, 7000);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    const php = c.hp(r.g, r.me).?;
    php.hp = php.max * 0.5;
    try c.std.testing.expect(h.spell.alt_cd[0] <= 0);
    r.attack(r.foe);
    r.run(1.0);
    r.stop();
    try c.std.testing.expect(h.spell.alt_cd[0] > 0 and php.hp > php.max * 0.5);
    const cd_before = h.spell.alt_cd[0];
    r.cast(0, r.foePos());
    r.run(0.5);
    try c.std.testing.expect(h.spell.alt_cd[0] < cd_before - 3.5);
}
test "maokai Q knockback and W untargetable root" {
    var r = try maokaiRig(6550, 7000);
    defer r.deinit();
    const fhp = c.hp(r.g, r.foe).?;
    fhp.hp = fhp.max;
    const start_dist = r.myPos().dist(r.foePos());
    r.cast(0, .{ .x = 6550, .y = 7000 });
    r.run(0.15);
    try c.std.testing.expect(hasFxDim(r, .telegraph_rect, 0, K.q_hw) and hasFxDim(r, .telegraph_ring, K.q_close, 0));
    r.run(0.45);
    try c.std.testing.expect(fhp.hp < fhp.max and r.myPos().dist(r.foePos()) > start_dist + 100.0);
    r.foeAt(6850, 7000);
    fhp.hp = fhp.max;
    r.cast(1, .{ .x = 6850, .y = 7000 });
    r.run(0.1);
    try c.std.testing.expect(untargetable(r.g, r.me, c.hero(r.g, r.me).?));
    r.run(0.5);
    try c.std.testing.expect(!untargetable(r.g, r.me, c.hero(r.g, r.me).?) and fhp.hp < fhp.max and r.hasBuff(r.foe, .root));
}
test "maokai E sapling lobs, chases and slows and R 5-wave brambles advance and root" {
    var r = try maokaiRig(7100, 7000);
    defer r.deinit();
    const fhp = c.hp(r.g, r.foe).?;
    fhp.hp = fhp.max;
    r.cast(2, .{ .x = 6900, .y = 7000 });
    r.run(0.35);
    try c.std.testing.expect(hasFxDim(r, .telegraph_ring, 120.0, 0));
    r.run(1.15);
    try c.std.testing.expect(fhp.hp < fhp.max and r.hasBuff(r.foe, .slow));
    r.meAt(6400, 7000);
    r.foeAt(7100, 7020);
    fhp.hp = fhp.max;
    r.fullMp();
    r.cast(3, .{ .x = 7100, .y = 7000 });
    r.run(0.10);
    try c.std.testing.expect(hasFxDim(r, .telegraph_rect, 0, K.r_whw));
    r.run(2.20);
    try c.std.testing.expect(fhp.hp < fhp.max and r.hasBuff(r.foe, .root));
    var center_alive = false;
    var outer_alive = false;
    var pq = r.g.w.query(&.{.proj});
    while (pq.next()) |pr| {
        const proj = pr.get(.proj);
        if (!proj.src.eql(r.me) or proj.vfx_slot != 3) continue;
        if (@as(usize, @intFromFloat(@round(proj.push))) == 2) center_alive = true else outer_alive = true;
    }
    try c.std.testing.expect(!center_alive and outer_alive);
}
