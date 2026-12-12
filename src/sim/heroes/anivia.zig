const c = @import("common.zig");

const K = .{ .q_r = @as(f32, 225.0), .chill_dur = @as(f32, 3.0), .w_r = @as(f32, 95.0), .r_grow = @as(f32, 1.5), .r_min = @as(f32, 200.0), .r_max = @as(f32, 400.0), .r_tick = @as(f32, 0.5), .chilled = @as(f32, 777.0) };

pub const def: c.data.HeroDef = .{
    .name = "艾尼维亚",
    .title = "冰晶凤凰",
    .role = "远程 · 阵地法师",
    .lore = "极北冰原的守望者，风雪聚散间执掌生死轮回。",
    .passive = .{ "寒霜涅槃", "受到致命伤害时化作冰蛋重生 6 秒，冷却 240 秒" },
    .base = .{ .hp = 550, .mp = 495, .hp_regen = 1.1, .mp_regen = 1.6, .ad = 51, .armor = 21, .mr = 30, .attack_speed = 0.658, .ms = 325, .range = 600 },
    .per = .{ .hp = 96.04, .mp = 46.6, .hp_regen = 0.114, .mp_regen = 0.168, .ad = 3.3, .armor = 4.67, .mr = 1.35, .as_pct = 0.0168 },
    .projectile_speed = 1500,
    .abilities = .{
        .{ .name = "寒冰闪耀", .desc = "发射穿刺冰球减速并施加「冰冷」，再按 Q 引爆造成范围魔法伤害与眩晕", .kind = .special, .style = .zone_magic, .cd = 11, .cd_per = 1, .mana = 80, .dmg = 50, .dmg_per = 20, .ap = 0.25, .dtype = .magic, .range = 1100, .radius = K.q_r, .speed = 950, .windup = 0.25, .recover = 0.10 },
        .{ .name = "寒霜之墙", .desc = "在目标位置垂直召唤持续 5 秒的不可逾越冰墙并震退单位", .kind = .special, .style = .wall_field, .cd = 17, .mana = 70, .range = 1000, .radius = 600, .windup = 0.25, .recover = 0.10 },
        .{ .name = "霜冻", .desc = "向目标发射冰风造成魔法伤害；目标处于「冰冷」状态时造成双倍伤害", .kind = .special, .style = .bolt_magic, .cd = 4, .mana = 50, .dmg = 55, .dmg_per = 25, .ap = 0.55, .dtype = .magic, .range = 600, .speed = 1600, .windup = 0.25, .recover = 0.10 },
        .{ .name = "冰川风暴", .desc = "开关引导扩大的暴风雪，1.5 秒成型后伤害大幅提升、强力减速并施加「冰冷」", .kind = .special, .style = .ult_control, .cd = 4, .cd_per = 1, .mana = 60, .dmg = 15, .dmg_per = 7.5, .ap = 0.0625, .dtype = .magic, .range = 750, .radius = K.r_max, .windup = 0.10, .recover = 0.05 },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .rabadons, .zhonyas, .void_staff, .rylais },
};

fn isEgg(h: *const c.comp.Hero) bool {
    return h.kit.dyn.f[0] > 0;
}
fn applyChilled(g: *c.Game, src: c.Entity, dst: c.Entity, dur: f32) void {
    const b = c.buf(g, dst) orelse return;
    for (&b.list) |*x| if (x.kind == .stats and x.value == K.chilled and x.src.eql(src)) {
        x.time = @max(x.time, dur);
        return;
    };
    b.add(.{ .kind = .stats, .value = K.chilled, .time = dur, .src = src });
}
fn resetQState(d: *c.kits.DynState) void {
    d.ent[0] = .none;
    d.u[0..2].* = .{ 0, 0 };
    d.f[1] = 0;
}
fn detonateQ(g: *c.Game, e: c.Entity, h: *c.comp.Hero, at: c.Vec2) void {
    const d = c.dyn(h);
    const orb = d.ent[0];
    const q_rank = @max(@as(u8, 1), d.u[2]);
    resetQState(d);
    if (!orb.isNone()) g.w.kill(orb);
    const u = c.unit(g, e) orelse return;
    const st = c.st(g, e) orelse return;
    const qa = c.abilityOf(h, 0);
    const q2_dmg = c.manaLinear(q_rank, 60.0, 35.0) + 0.45 * st.ap;
    const stun_dur = c.manaLinear(q_rank, 1.1, 0.1);
    const slow_amt = c.manaLinear(h.rank[3], 0.20, 0.10);
    g.emit(.{ .area = .{ .p = at, .dir = 0, .radius = K.q_r, .a = qa, .src = e } });
    for (c.effect.queryCircle(g, e, u.team, at, K.q_r, .{}).slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = q2_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = qa.style });
        _ = c.applyCc(g, e, dst, .stun, stun_dur, 1.0);
        _ = c.applyCc(g, e, dst, .slow, K.chill_dur, slow_amt);
        applyChilled(g, e, dst, K.chill_dur);
    }
}
fn stopStorm(g: *c.Game, e: c.Entity, h: *c.comp.Hero, bonus_tick: bool) void {
    const d = c.dyn(h);
    if (d.u[3] == 0) return;
    const storm_pos = d.pt[0];
    const elapsed = d.f[2];
    const cur_r = K.r_min + (K.r_max - K.r_min) * @min(1.0, elapsed / K.r_grow);
    d.u[3] = 0;
    d.u[6] = 0;
    d.f[2..4].* = .{ 0, 0 };
    g.fields.clearSlot(g, e, 3);
    const st = c.st(g, e) orelse return;
    const ra = c.abilityOf(h, 3);
    if (bonus_tick and elapsed >= K.r_grow) dealStormTick(g, e, h, st.*, ra, storm_pos, K.r_max, true);
    g.emit(.{ .area = .{ .p = storm_pos, .dir = 0, .radius = cur_r, .a = ra, .src = e, .variant = 3 } });
    h.cd[3] = ra.cooldown(@max(@as(u8, 1), h.rank[3]), st.*);
    h.cd_max[3] = h.cd[3];
}
fn dealStormTick(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, st: c.data.Stats, ra: *const c.data.Ability, storm_pos: c.Vec2, radius: f32, full: bool) void {
    const u = c.unit(g, e) orelse return;
    const r_rank = @max(@as(u8, 1), h.rank[3]);
    const tick_dmg = ra.damage(r_rank, st) * (if (full) @as(f32, 3.0) else 1.0);
    const slow_amt = c.manaLinear(r_rank, 0.20, 0.10) * (if (full) @as(f32, 1.5) else 1.0);
    g.emit(.{ .area = .{ .p = storm_pos, .dir = 0, .radius = radius, .a = ra, .src = e, .variant = @intFromBool(full) } });
    for (c.effect.queryCircle(g, e, u.team, storm_pos, radius, .{}).slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = tick_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = ra.style });
        _ = c.applyCc(g, e, dst, .slow, 1.0, slow_amt);
        if (full) applyChilled(g, e, dst, K.chill_dur);
    }
}
fn pickTargetNearCursor(g: *c.Game, src: c.Entity, origin: c.Vec2, cursor: c.Vec2, range: f32) c.Entity {
    const team = c.teamOf(g, src);
    var best: c.Entity = .none;
    var best_cur_d: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.aimable(r.e, team) or c.kits.realmIsolated(g, src, r.e)) continue;
        const p = r.get(.pos).p;
        if (p.dist(origin) - u.radius > range) continue;
        const cd = p.dist(cursor);
        if (cd < best_cur_d) {
            best_cur_d = cd;
            best = r.e;
        }
    }
    return best;
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    const base = c.abilityOf(h, slot).mana;
    return if (slot == 0) c.manaLinear(h.rank[0], base, 5.0) else base;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (!isEgg(h)) return;
    const bonus = c.effect.levelLerp(h.level, -40.0, 20.0);
    s.armor += bonus;
    s.mr += bonus;
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    if (isEgg(h)) return false;
    if (slot == 2) {
        const my_pos = c.posOf(g, e);
        const a = c.abilityOf(h, 2);
        return if (cursor) |cur| !pickTargetNearCursor(g, e, my_pos, cur, a.range + 60.0).isNone() else !c.nearestEnemy(g, e, my_pos, a.range).isNone();
    }
    return true;
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    if (isEgg(h)) return false;
    if (c.buf(g, e)) |b| if (c.effect.blocksCast(b)) return false;
    const d = c.dyn(h);
    if (slot == 0 and d.u[0] == 1) {
        if (!d.ent[0].isNone()) if (c.pos(g, d.ent[0])) |opos| {
            detonateQ(g, e, h, opos.p);
            return true;
        };
        d.u[0] = 0;
        d.ent[0] = .none;
        return false;
    }
    if (slot == 3 and d.u[3] == 1) {
        if (d.f[2] >= 0.25) {
            stopStorm(g, e, h, true);
            return true;
        }
        return false;
    }
    return false;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    if (isEgg(ctx.h)) return;
    const d = c.dyn(ctx.h);
    const u = c.unit(ctx.g, ctx.e) orelse return;
    const my_pos = c.posOf(ctx.g, ctx.e);
    const a = ctx.spell.def;
    switch (ctx.spell.origin_slot) {
        0 => {
            d.ent[0] = c.fireBolt(ctx.g, ctx.e, ctx.cursor, a, ctx.dmg, a.speed, a.range, 110.0, true);
            d.u[0..3].* = .{ 1, 0, ctx.spell.rank };
            d.f[1] = a.range + 1.0;
            d.pt[2] = my_pos;
        },
        1 => {
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 1);
            const dir = c.dirTo(my_pos, ctx.cursor);
            const center = ctx.g.nav.snap(my_pos.add(dir.mul(@min(ctx.cursor.sub(my_pos).len(), a.range))));
            const perp = c.Vec2.init(-dir.y, dir.x);
            const half_w = (600.0 + 50.0 * @as(f32, @floatFromInt(c.rankIdx(ctx.spell.rank, 5)))) * 0.5;
            const p_start = center.sub(perp.mul(half_w));
            const p_end = center.add(perp.mul(half_w));
            if (ctx.g.fields.spawnTerrainWallSegment(ctx.g, ctx.e, u.team, p_start, p_end, K.w_r, 5.0)) |fidx| ctx.g.fields.list[fidx].slot = 1;
            var uq = ctx.g.w.query(&.{ .unit, .pos, .health, .mover });
            while (uq.next()) |ur| {
                const tu = ur.get(.unit);
                if (!tu.alive or tu.kind.structure() or c.kits.realmIsolated(ctx.g, ctx.e, ur.e)) continue;
                const up = ur.get(.pos).p;
                if (c.Vec2.segDist(up, p_start, p_end) > K.w_r + tu.radius) continue;
                c.displaceUnit(ctx.g, ur.e, up.add(dir.mul((if (up.sub(center).dot(dir) >= 0) @as(f32, -1.0) else 1.0) * 60.0)), K.w_r + 25.0);
            }
            d.f[5..8].* = .{ 5.0, perp.angle(), half_w };
            d.u[7] = 0;
            d.pt[1] = center;
            for ([_]f32{ -0.78, -0.39, 0.0, 0.39, 0.78 }) |frac| ctx.g.emit(.{ .area = .{ .p = center.add(perp.mul(half_w * frac)), .dir = dir.angle(), .radius = K.w_r, .a = a, .src = ctx.e } });
        },
        2 => {
            var target = pickTargetNearCursor(ctx.g, ctx.e, my_pos, ctx.cursor, a.range + 60.0);
            if (target.isNone()) target = c.nearestEnemy(ctx.g, ctx.e, my_pos, a.range);
            if (target.isNone()) return;
            var chilled = false;
            if (c.buf(ctx.g, target)) |b| {
                for (b.list) |x| chilled = chilled or (x.kind == .stats and x.value == K.chilled and x.time > 0 and x.src.eql(ctx.e));
            }
            d.ent[1..3].* = .{ c.spawnHoming(ctx.g, ctx.e, target, a, if (chilled) ctx.dmg * 2.0 else ctx.dmg, .{ .flags = .{ .ability = true, .crit = chilled } }), target };
            d.u[5] = @intFromBool(chilled);
            d.pt[3] = c.posOf(ctx.g, target);
            d.f[4] = d.pt[3].dist(my_pos);
        },
        3 => {
            if (d.u[3] == 1) stopStorm(ctx.g, ctx.e, ctx.h, false);
            const storm_pos = my_pos.add(c.dirTo(my_pos, ctx.cursor).mul(@min(ctx.cursor.sub(my_pos).len(), a.range)));
            const fidx = ctx.g.fields.spawnGroundZone(ctx.e, u.team, storm_pos, K.r_min, 60.0, K.r_tick, 0.0, .magic) orelse return;
            ctx.g.fields.list[fidx].slot = 3;
            d.u[3..5].* = .{ 1, @intCast(fidx) };
            d.u[6] = 0;
            d.f[2..4].* = .{ 0, 0 };
            d.pt[0] = storm_pos;
            dealStormTick(ctx.g, ctx.e, ctx.h, ctx.stats, a, storm_pos, K.r_min, false);
        },
        else => {},
    }
}
pub fn onHurt(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: f32, _: f32, _: c.data.DamageType) void {
    const hp = c.hp(g, e) orelse return;
    if (hp.hp > 0 or isEgg(h) or h.kit.dyn.perm_f > 0) return;
    stopStorm(g, e, h, false);
    hp.hp = hp.max;
    h.kit.dyn.f[0] = 6.0;
    h.kit.dyn.perm_f = 240.0;
    h.cast = .{};
    h.cast_lock = 0;
    h.queued = null;
    h.recall = 0;
    if (c.ord(g, e)) |o| o.* = .{};
    if (c.atk(g, e)) |at| at.windup = 0;
    if (c.mov(g, e)) |m| {
        m.dash_t = 0;
        m.dash_slot = 255;
        c.movement.stop(m);
    }
    c.addBuff(g, e, .{ .kind = .suppress, .value = 1.0, .time = 6.0, .src = e });
    g.flash(c.posOf(g, e), e, .lifeline);
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    c.tickDown(&d.perm_f, c.dt);
    if (isEgg(h)) {
        if (c.tickWindow(&d.f[0])) {
            if (c.buf(g, e)) |b| b.remove(.suppress);
            g.flash(c.posOf(g, e), e, .level);
        } else if (c.buf(g, e)) |b| if (!b.has(.suppress)) b.add(.{ .kind = .suppress, .value = 1.0, .time = d.f[0], .src = e });
    }
    if (d.u[0] == 1) {
        const orb = d.ent[0];
        if (orb.isNone()) d.u[0] = 0 else if (g.w.get(orb, .proj)) |p| {
            if (p.nhits > d.u[1]) {
                const slow_amt = c.manaLinear(h.rank[3], 0.20, 0.10);
                for (p.hits[d.u[1]..p.nhits]) |dst| {
                    _ = c.applyCc(g, e, dst, .slow, K.chill_dur, slow_amt);
                    applyChilled(g, e, dst, K.chill_dur);
                }
                d.u[1] = p.nhits;
            }
            const opos = c.posOf(g, orb);
            d.pt[2] = opos.add(p.dir.mul(@min(p.speed * c.dt, @max(0.0, p.left))));
            if (p.left <= 0) detonateQ(g, e, h, opos) else if (p.left >= d.f[1] - 0.001) resetQState(d) else d.f[1] = p.left;
        } else if (d.f[1] > 0 and d.f[1] <= c.abilityOf(h, 0).speed * c.dt * 1.1) detonateQ(g, e, h, d.pt[2]) else resetQState(d);
    }
    if (!d.ent[1].isNone()) {
        if (c.pos(g, d.ent[1])) |ep| {
            if (c.pos(g, d.ent[2])) |tp| {
                d.pt[3] = tp.p;
                d.f[4] = ep.p.dist(tp.p);
            }
        } else {
            if (!d.ent[2].isNone() and d.f[4] <= 180.0) {
                const hit_p = if (c.pos(g, d.ent[2])) |tp| tp.p else d.pt[3];
                g.emit(.{ .area = .{ .p = hit_p, .dir = c.dirTo(c.posOf(g, e), hit_p).angle(), .radius = 160.0, .a = c.abilityOf(h, 2), .src = e, .variant = d.u[5] } });
            }
            d.ent[1..3].* = .{ .none, .none };
            d.u[5] = 0;
            d.f[4] = 0;
        }
    }
    if (d.f[5] > 0) {
        d.f[5] = @max(0.0, d.f[5] - c.dt);
        if (d.f[5] <= 0.22 and d.u[7] == 0) {
            d.u[7] = 1;
            const perp = c.Vec2.fromAngle(d.f[6]);
            for ([_]f32{ -0.78, -0.39, 0.0, 0.39, 0.78 }) |frac| g.emit(.{ .area = .{ .p = d.pt[1].add(perp.mul(d.f[7] * frac)), .dir = d.f[6] - c.std.math.pi * 0.5, .radius = K.w_r, .a = c.abilityOf(h, 1), .src = e, .variant = 1 } });
        }
        if (d.f[5] == 0) d.u[7] = 0;
    }
    if (d.u[3] == 1) {
        const storm_pos = d.pt[0];
        const mana_rate = c.manaLinear(@max(@as(u8, 1), h.rank[3]), 35.0, 10.0) * c.dt;
        if (isEgg(h) or (if (c.buf(g, e)) |bf| c.effect.blocksCast(bf) else false) or c.posOf(g, e).dist(storm_pos) > 1000.0 or h.mp < mana_rate) return stopStorm(g, e, h, false);
        h.mp -= mana_rate;
        d.f[2] += c.dt;
        const cur_r = K.r_min + (K.r_max - K.r_min) * @min(1.0, d.f[2] / K.r_grow);
        const full = d.f[2] >= K.r_grow;
        const fidx: usize = d.u[4];
        if (fidx < g.fields.list.len and g.fields.list[fidx].kind == .ground_zone and g.fields.list[fidx].owner.eql(e)) {
            g.fields.list[fidx].radius = cur_r;
            g.fields.list[fidx].left = 1.0;
        }
        if (full and d.u[6] == 0) {
            d.u[6] = 1;
            g.emit(.{ .area = .{ .p = storm_pos, .dir = 0, .radius = K.r_max, .a = c.abilityOf(h, 3), .src = e, .variant = 2 } });
        }
        d.f[3] += c.dt;
        if (d.f[3] >= K.r_tick) {
            d.f[3] -= K.r_tick;
            dealStormTick(g, e, h, c.st(g, e).?.*, c.abilityOf(h, 3), storm_pos, cur_r, full);
        }
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const d = c.dynConst(ctx.h);
    if (isEgg(ctx.h)) return false;
    return switch (ctx.slot) {
        0 => if (d.u[0] == 1) !d.ent[0].isNone() and c.posOf(ctx.g, d.ent[0]).dist(ctx.tp) <= K.q_r - 20.0 and ctx.cast(ctx.tp) else c.standardAiCombo(ctx),
        3 => if (d.u[3] == 1) ctx.tp.dist(d.pt[0]) > K.r_max + 60.0 and d.f[2] >= 0.3 and ctx.cast(ctx.tp) else c.standardAiCombo(ctx),
        1 => ctx.dist <= ctx.a.range * 0.85 and ctx.cast(ctx.tp.add(c.dirTo(ctx.p, ctx.tp).mul(110.0))),
        else => c.standardAiCombo(ctx),
    };
}

fn rigAnivia() !c.Rig {
    var r = try c.Rig.init(.anivia);
    r.maxFoe();
    r.foeAt(6700, 7000);
    return r;
}
fn castRun(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}

test "anivia Q2 stuns and chills, E deals double damage to chilled target" {
    var r = try rigAnivia();
    defer r.deinit();
    const hp_start = r.foeHp(r.foe);
    castRun(&r, 2, r.foePos(), 0.7);
    const unchilled_dmg = hp_start - r.foeHp(r.foe);
    try c.std.testing.expect(unchilled_dmg > 50);
    r.run(4.0);
    r.foeAt(6700, 7000);
    const hp_before_q = r.foeHp(r.foe);
    castRun(&r, 0, r.foePos(), 0.55);
    r.cast(0, r.foePos());
    r.tick();
    const hp_before_e2 = r.foeHp(r.foe);
    try c.std.testing.expect(r.hasBuff(r.foe, .stun) and hp_before_q - hp_before_e2 > 100);
    castRun(&r, 2, r.foePos(), 0.7);
    try c.std.testing.expect(hp_before_e2 - r.foeHp(r.foe) > unchilled_dmg * 1.8);
    r.run(11.5);
    r.foeAt(r.myPos().x + 1120.0, r.myPos().y);
    const hp_before_far_q = r.foeHp(r.foe);
    castRun(&r, 0, r.foePos(), 1.55);
    try c.std.testing.expect(r.foeHp(r.foe) < hp_before_far_q - 80 and r.hasBuff(r.foe, .stun));
}
test "anivia W spawns terrain wall and R grows to chill and slow" {
    var r = try rigAnivia();
    defer r.deinit();
    const t = c.std.testing;
    const wall_pos: c.Vec2 = .{ .x = 6800, .y = 7000 };
    castRun(&r, 1, wall_pos, 0.4);
    var w_ok = false;
    for (r.g.fields.list) |f| w_ok = w_ok or (f.kind == .terrain_wall and f.owner.eql(r.me) and f.slot == 1);
    try t.expect(!r.g.nav.walkable(wall_pos) and w_ok);
    const hp0 = r.foeHp(r.foe);
    castRun(&r, 3, r.foePos(), 0.3);
    const h = c.hero(r.g, r.me).?;
    try t.expectEqual(@as(u8, 3), r.g.fields.list[h.kit.dyn.u[4]].slot);
    r.run(1.8);
    try t.expect(h.kit.dyn.u[6] == 1 and r.foeHp(r.foe) < hp0 - 80 and r.hasBuff(r.foe, .slow));
    r.cast(3, r.foePos());
    r.tick();
    try t.expect(h.kit.dyn.u[3] == 0 and h.kit.dyn.u[6] == 0 and h.cd[3] > 0.5);
}
test "anivia passive rebirth enters egg on lethal damage and revives after 6s" {
    var r = try rigAnivia();
    defer r.deinit();
    const t = c.std.testing;
    c.hp(r.g, r.me).?.hp = 10;
    r.g.hit(.{ .src = r.foe, .dst = r.me, .amount = 500, .dtype = .true_damage, .flags = .{ .ability = true } });
    r.tick();
    const h = c.hero(r.g, r.me).?;
    try t.expect(c.unit(r.g, r.me).?.alive and h.kit.dyn.f[0] > 5.0 and h.kit.dyn.perm_f > 230.0 and r.hasBuff(r.me, .suppress));
    r.run(6.2);
    try t.expect(c.unit(r.g, r.me).?.alive and h.kit.dyn.f[0] == 0 and !r.hasBuff(r.me, .suppress));
}
