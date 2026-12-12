const c = @import("common.zig");

const T = .{ .blade = @as(u8, 71), .w_zone = @as(u8, 72), .ki_cd = @as(f32, 7101.0), .q_as = @as(f32, 7102.0) };
const U = .{ .q_ch = 0, .q_drag = 1, .q_ticks = 2, .w_guard = 3, .q_fly = 4, .e_dash = 5, .e_ref = 6, .r_phase = 7 };
const F = .{ .q_fly = 0, .e_dmg = 1, .r_chg = 2 };

pub const def: c.data.HeroDef = .{
    .name = "慎",
    .title = "暮光之眼",
    .role = "坦克 / 战士",
    .lore = "平衡之道存乎暮光，灵刃所至之处，幽影亦为之止步。",
    .passive = .{ "气之壁垒", "施放技能命中或影响单位后获得护盾，冷却 11 秒；技能命中敌人减少 4-8 秒冷却。" },
    .base = .{ .hp = 610, .mp = 200, .hp_regen = 1.7, .mp_regen = 10.0, .ad = 60, .armor = 34, .mr = 32, .attack_speed = 0.751, .ms = 340, .range = 155 },
    .per = .{ .hp = 99, .hp_regen = 0.15, .ad = 3.0, .armor = 4.2, .mr = 2.05, .as_pct = 0.03 },
    .projectile_speed = 0,
    .visual_base = .warden,
    .resource = .energy,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_shield, .steelcaps, .heartsteel, .sunfire_aegis, .spirit_visage, .jaksho, .thornmail },
    .abilities = .{
        .{ .name = "黄昏冲击", .desc = "召回灵刃，减速路径敌人 25%-45%，并强化下 3 次普攻附带最大生命值魔法伤害", .kind = .special, .style = .arc_slash, .cd = 8.0, .cd_per = 0.75, .mana = 140, .dmg = 10, .dmg_per = 7.5, .dtype = .magic, .range = 25000, .radius = 75, .windup = 0.10, .recover = 0.10 },
        .{ .name = "灵魂庇护", .desc = "在灵刃周围生成 350 码灵魂结界，持续 1.75 秒格挡敌方普通攻击", .kind = .special, .style = .buff_shield, .cd = 16.0, .cd_per = 1.5, .mana = 40, .dtype = .magic, .range = 25000, .radius = 350, .windup = 0.08, .recover = 0.10 },
        .{ .name = "影缚", .desc = "向目标方向冲刺，对沿途敌人造成物理伤害并嘲讽 1.5 秒，命中回复能量", .kind = .special, .style = .dash_strike, .cd = 18.0, .cd_per = 2.0, .mana = 150, .dmg = 60, .dmg_per = 25, .dtype = .physical, .range = 600, .radius = 85, .speed = 1400, .windup = 0.05, .recover = 0.15, .cc = .taunt, .cc_dur = 1.5 },
        .{ .name = "并肩作战", .desc = "全图选中友军立刻提供随已损生命值增强的护盾，引导后传送至其身旁", .kind = .special, .style = .ult_burst, .cd = 200.0, .cd_per = 20.0, .mana = 0, .dtype = .magic, .range = 25000, .radius = 350, .windup = 0.15, .recover = 0.10 },
    },
};

fn bonusHp(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return @max(0.0, st.hp - (def.base.hp + def.per.hp * @as(f32, @floatFromInt(h.level -| 1))));
}
fn findField(g: *const c.Game, owner: c.Entity, tag: u8) ?usize {
    for (g.fields.list, 0..) |f, i| if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(owner) and f.tag == tag) return i;
    return null;
}
fn ensureBlade(g: *c.Game, e: c.Entity) ?*c.field.Field {
    if (findField(g, e, T.blade)) |idx| return &g.fields.list[idx];
    const face = if (c.pos(g, e)) |ps| ps.face else 0.0;
    return c.spawnZone(g, e, c.kits.clampPos(g, e, c.posOf(g, e).sub(c.Vec2.fromAngle(face).mul(180.0))), 65.0, 9999.0, .{ .tag = T.blade, .slot = 0 });
}
fn placeBlade(g: *c.Game, e: c.Entity, blade: ?*c.field.Field, p: c.Vec2, emit_face: ?f32) void {
    if (blade) |bf| bf.p, bf.no_vfx, bf.slot = .{ p, false, 0 };
    if (emit_face) |face| g.emit(.{ .area = .{ .src = e, .p = c.posOf(g, e), .dir = face, .radius = 125.0, .a = &def.abilities[0] } });
}
fn triggerKiBarrier(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, st: c.data.Stats) void {
    if (c.buf(g, e)) |b| for (b.list) |x| if (x.kind == .stats and x.value == T.ki_cd and x.time > 0) return;
    c.shieldUnit(g, e, c.effect.levelLerp(h.level, 47.0, 128.0) + 0.13 * bonusHp(h, st), 2.5);
    c.addBuff(g, e, .{ .kind = .stats, .value = T.ki_cd, .time = 11.0, .src = e });
}
fn refundKiBarrier(g: *c.Game, e: c.Entity, h: *const c.comp.Hero) void {
    const b = c.buf(g, e) orelse return;
    const refund = c.effect.levelLerp(h.level, 4.0, 8.0);
    for (&b.list) |*x| if (x.kind == .stats and x.value == T.ki_cd and x.time > 0) {
        x.time -= refund;
        if (x.time <= 0) {
            x.* = .{};
            b.settle();
        }
        return;
    };
}
fn clearQ(g: *c.Game, e: c.Entity, d: *c.kits.DynState) void {
    d.u[U.q_ch], d.u[U.q_drag], d.u[U.q_ticks] = .{ 0, 0, 0 };
    if (c.buf(g, e)) |b| {
        for (&b.list) |*x| if (x.kind == .stats and x.value == T.q_as) {
            x.* = .{};
        };
        b.settle();
    }
}
fn pickAlly(g: *c.Game, src: c.Entity, team: u8, cursor: ?c.Vec2) c.Entity {
    var best: c.Entity = .none;
    var best_score: f32 = if (cursor != null) c.std.math.floatMax(f32) else 1.0;
    var q = g.w.query(&.{ .unit, .pos, .health, .hero });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != team or r.e.eql(src) or g.hollow(r.e)) continue;
        const hp = r.get(.health);
        if (cursor == null and hp.max <= 0) continue;
        const score = if (cursor) |cur| r.get(.pos).p.dist(cur) else hp.hp / hp.max;
        if (score < best_score) {
            best_score, best = .{ score, r.e };
        }
    }
    return best;
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return if (slot == 0) 140.0 - 10.0 * @as(f32, @floatFromInt(h.rank[0] -| 1)) else if (slot == 1) 40.0 else if (slot == 2) 150.0 else 0.0;
}
pub fn extraRange(h: *const c.comp.Hero) f32 {
    return if (h.kit.dyn.u[U.q_ch] > 0) 75.0 else 0.0;
}
pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return h.kit.dyn.u[U.q_ch] > 0;
}
pub fn modifyBasicAttack(g: *c.Game, _: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    if (h.kit.dyn.u[U.q_ch] == 0) return .{};
    const target_max = if (c.hp(g, target)) |thp| thp.max else 0.0;
    const base_pct = 0.02 + 0.005 * @as(f32, @floatFromInt(c.rankIdx(h.rank[0], 5)));
    const dragged_bonus: f32 = if (h.kit.dyn.u[U.q_drag] != 0) 0.02 else 0.0;
    return .{ .magic_bonus = c.effect.levelLerp(h.level, 10.0, 40.0) + target_max * (base_pct + dragged_bonus), .hit_style = .arc_slash };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    if (h.kit.dyn.u[U.q_ch] == 0) return;
    const p = c.posOf(g, e);
    g.emit(.{ .release = .{ .src = e, .slot = 0, .p = p, .dir = c.dirTo(p, c.posOf(g, target)).angle(), .a = &def.abilities[0], .variant = 2 } });
    h.kit.dyn.u[U.q_ch] -|= 1;
    if (h.kit.dyn.u[U.q_ch] == 0) clearQ(g, e, c.dyn(h));
}
pub fn blocksDamage(g: *const c.Game, dst: c.Entity, _: *const c.comp.Hero, src: c.Entity) bool {
    const su = c.unit(g, src) orelse return false;
    if (su.kind.structure()) return false;
    const f = g.fields.list[findField(g, dst, T.w_zone) orelse return false];
    return c.posOf(g, dst).dist(f.p) <= f.radius;
}
fn sweepEDash(g: *c.Game, e: c.Entity, h: *c.comp.Hero, pos: c.Vec2, team: u8) void {
    const d = c.dyn(h);
    const prev = d.pt[0];
    const step = pos.sub(prev);
    const hits = if (step.len() > 0.5) c.effect.queryRect(g, e, team, prev, step.angle(), step.len(), 85.0, .{}) else c.effect.queryCircle(g, e, team, pos, 85.0, .{});
    const st_mp = if (c.st(g, e)) |st| st.mp else 200.0;
    const per_hit: f32 = if (h.level >= 11) 50.0 else if (h.level >= 6) 40.0 else 30.0;
    outer: for (hits.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        var free: ?*c.Entity = null;
        for (&d.ent) |*rec| {
            if (rec.eql(dst)) continue :outer;
            if (free == null and rec.isNone()) free = rec;
        }
        if (free) |sl| sl.* = dst else if (c.posOf(g, dst).dist(prev) <= 85.0 + c.radiusOf(g, dst)) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = d.f[F.e_dmg], .dtype = .physical, .flags = .{ .ability = true }, .style = .dash_strike });
        _ = c.applyCc(g, e, dst, .taunt, 1.5, 0);
        if ((if (c.unit(g, dst)) |tu| tu.kind == .hero else false) or d.u[U.e_ref] == 0) h.mp = @min(st_mp, h.mp + per_hit);
        if (d.u[U.e_ref] == 0) {
            d.u[U.e_ref] = 1;
            refundKiBarrier(g, e, h);
        }
    }
    d.pt[0] = pos;
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const blade = ensureBlade(g, e);
    if (blade) |bf| bf.left, bf.slot = .{ 9999.0, 0 };
    if (d.u[U.e_dash] != 0) {
        sweepEDash(g, e, h, c.posOf(g, e), c.teamOf(g, e));
        if (if (c.mov(g, e)) |m| m.dash_t <= 0 else true) d.u[U.e_dash] = 0;
    }
    if (d.channel.active and d.channel.slot == 3) {
        const elapsed = @max(0.0, d.channel.dur - d.channel.t);
        d.u[U.r_phase], d.f[F.r_chg] = .{ if (elapsed >= 1.25) 2 else 1, if (elapsed >= 1.25) elapsed - 1.25 else 0.0 };
    } else d.u[U.r_phase], d.f[F.r_chg] = .{ 0, 0.0 };
    if (d.u[U.q_fly] != 0 and c.tickWindow(&d.f[F.q_fly])) {
        d.u[U.q_fly] = 0;
        const face = if (c.pos(g, e)) |ps| ps.face else 0.0;
        placeBlade(g, e, blade, c.kits.clampPos(g, e, c.posOf(g, e).sub(c.Vec2.fromAngle(face).mul(75.0))), face);
    }
    if (d.u[U.w_guard] > 0) d.u[U.w_guard] -|= 1;
    if (d.u[U.q_ch] > 0) {
        if (d.u[U.q_ticks] > 0) d.u[U.q_ticks] -|= 1;
        if (d.u[U.q_ticks] == 0) clearQ(g, e, d);
    }
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g, const e, const h = .{ ctx.g, ctx.e, ctx.h };
    const d = c.dyn(h);
    const my_p, const team = .{ c.posOf(g, e), c.teamOf(g, e) };
    const face = if (c.pos(g, e)) |ps| ps.face else 0.0;
    switch (ctx.slot) {
        0 => {
            const slow_amt = 0.25 + 0.05 * @as(f32, @floatFromInt(c.rankIdx(h.rank[0], 5)));
            const arrive_p = c.kits.clampPos(g, e, my_p.sub(c.Vec2.fromAngle(face).mul(75.0)));
            const blade = ensureBlade(g, e);
            const old_p = if (blade) |bf| bf.p else arrive_p;
            const delta = my_p.sub(old_p);
            const dist = delta.len();
            const hits = if (dist > 5.0) c.effect.queryRect(g, e, team, old_p, delta.angle(), dist, 75.0, .{}) else c.effect.queryCircle(g, e, team, my_p, 75.0, .{});
            var hit_hero = false;
            for (hits.slice()) |dst| {
                _ = c.applyCc(g, e, dst, .slow, 2.0, slow_amt);
                g.fx(c.posOf(g, dst), .{ .kind = .burst, .dur = 0.28, .radius = 85.0, .color = def.color });
                if (c.unit(g, dst)) |tu| hit_hero = hit_hero or tu.kind == .hero;
            }
            if (dist > 35.0) {
                if (blade) |bf| bf.no_vfx = true;
                const flight_dur = c.std.math.clamp(dist / 2200.0, 0.15, 0.22);
                d.u[U.q_fly], d.f[F.q_fly] = .{ 1, flight_dur };
                _ = c.spawnHoming(g, e, e, &def.abilities[0], 0, .{ .start = old_p, .speed = @max(dist / flight_dur, 1200.0), .dtype = .physical, .flags = .{ .basic = true }, .color = def.color, .size = 45, .blockable = false, .reflectable = false, .no_collide = true, .vfx_slot = 0 });
            } else {
                d.u[U.q_fly], d.f[F.q_fly] = .{ 0, 0 };
                placeBlade(g, e, blade, arrive_p, face);
            }
            clearQ(g, e, d);
            d.u[U.q_ch], d.u[U.q_drag], d.u[U.q_ticks] = .{ 3, @intFromBool(hit_hero), @intFromFloat(@round(8.0 / c.dt)) };
            if (hit_hero) c.addBuff(g, e, .{ .kind = .stats, .value = T.q_as, .stats = .{ .as_pct = 0.50 }, .time = 8.0, .src = e });
            triggerKiBarrier(g, e, h, ctx.stats);
            if (hits.len > 0) refundKiBarrier(g, e, h);
        },
        1 => {
            var zone_p = my_p;
            if (ensureBlade(g, e)) |bf| {
                if (d.u[U.q_fly] != 0) {
                    d.u[U.q_fly], d.f[F.q_fly] = .{ 0, 0 };
                    placeBlade(g, e, bf, c.kits.clampPos(g, e, my_p.sub(c.Vec2.fromAngle(face).mul(75.0))), null);
                }
                zone_p = bf.p;
            }
            if (findField(g, e, T.w_zone)) |old_w| g.fields.list[old_w] = .{};
            _ = c.spawnZone(g, e, zone_p, 350.0, 1.75, .{ .tag = T.w_zone, .slot = 1 });
            g.emit(.{ .area = .{ .src = e, .p = zone_p, .dir = face, .radius = 350.0, .a = &def.abilities[1] } });
            triggerKiBarrier(g, e, h, ctx.stats);
        },
        2 => {
            if (!c.dashUnit(g, e, .{ .cursor = ctx.cursor, .range = 600.0, .speed = 1400.0, .wall_mode = .cross_if_landable })) return;
            d.u[U.e_dash], d.u[U.e_ref] = .{ 1, 0 };
            d.f[F.e_dmg] = 60.0 + 25.0 * @as(f32, @floatFromInt(c.rankIdx(h.rank[2], 5))) + 0.11 * bonusHp(h, ctx.stats);
            d.pt[0] = my_p;
            d.ent = @splat(.none);
            triggerKiBarrier(g, e, h, ctx.stats);
            sweepEDash(g, e, h, my_p, team);
        },
        3 => {
            const ally = pickAlly(g, e, team, ctx.cursor);
            const shield_target = if (!ally.isNone()) ally else e;
            const thp = c.hp(g, shield_target) orelse return;
            const missing_frac = if (thp.max > 0) c.std.math.clamp((thp.max - thp.hp) / thp.max, 0.0, 1.0) else 0.0;
            const base_shield = 120.0 + 100.0 * @as(f32, @floatFromInt(c.rankIdx(h.rank[3], 3))) + 1.35 * ctx.stats.ap + 0.15 * bonusHp(h, ctx.stats);
            c.shieldUnit(g, shield_target, base_shield * (1.0 + 0.60 * @min(1.0, missing_frac / 0.60)), 5.0);
            if (c.buf(g, shield_target)) |b| for (&b.list) |*bx| if (bx.kind == .shield and bx.src.isNone() and bx.time > 0 and bx.value > 0) {
                bx.src, bx.dur = .{ e, 5.0 };
            };
            g.emit(.{ .area = .{ .src = e, .p = c.posOf(g, shield_target), .dir = face, .radius = 180.0, .a = &def.abilities[3], .variant = 1 } });
            triggerKiBarrier(g, e, h, ctx.stats);
            if (!ally.isNone()) {
                refundKiBarrier(g, e, h);
                c.startChannel(h, 3, 3.0, ctx.cursor, ally, false);
                d.u[U.r_phase], d.f[F.r_chg] = .{ 1, 0.0 };
            }
        },
        else => {},
    }
}
pub fn onChannelEnd(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2, target: c.Entity) void {
    if (slot != 3) return;
    h.kit.dyn.u[U.r_phase], h.kit.dyn.f[F.r_chg] = .{ 0, 0.0 };
    if (g.aliveUnit(e) == null or g.aliveUnit(target) == null) return;
    const tp = c.posOf(g, target);
    const dir = c.dirTo(tp, c.posOf(g, e));
    const dest = c.kits.clampPos(g, e, g.nav.snap(tp.add(dir.mul(120.0))));
    g.teleport(e, dest);
    h.kit.dyn.u[U.q_fly], h.kit.dyn.f[F.q_fly] = .{ 0, 0 };
    placeBlade(g, e, ensureBlade(g, e), c.kits.clampPos(g, e, dest.sub(dir.mul(75.0))), null);
    g.emit(.{ .area = .{ .src = e, .p = dest, .dir = dir.angle(), .radius = 240.0, .a = &def.abilities[3], .variant = 2 } });
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        3 => if (ctx.dist > 600.0) blk: {
            const ally = pickAlly(ctx.g, ctx.e, c.teamOf(ctx.g, ctx.e), null);
            const ahp = c.hp(ctx.g, ally) orelse break :blk false;
            break :blk if (ahp.hp < ahp.max * 0.45) ctx.cast(c.posOf(ctx.g, ally)) else false;
        } else false,
        2 => c.aiLead(ctx, 580.0, 0.15),
        0 => if (ctx.h.kit.dyn.u[U.q_ch] == 0) c.aiSelf(ctx, 500.0) else false,
        1 => if (my_hp.hp < my_hp.max * 0.90) c.aiSelf(ctx, 320.0) else false,
        else => false,
    };
}
fn prepShen(fx: ?f32) !c.Rig {
    var r = try c.Rig.init(.shen);
    if (fx) |x| {
        r.maxFoe();
        r.foeAt(x, 7000);
    } else {
        r.g.teleport(r.ally, .{ .x = 8000, .y = 8000 });
        r.tick();
    }
    r.run(0.05);
    r.fullMp();
    return r;
}

test "shen passive Ki Barrier and Q empowered attacks" {
    var r = try prepShen(6560);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    r.cast(0, r.foePos());
    r.run(0.35);
    try c.std.testing.expect(c.hp(r.g, r.me).?.shield > 0 and empoweredAttack(h));
    const before = r.foeHp(r.foe);
    r.attack(r.foe);
    r.run(1.0);
    r.stop();
    try c.std.testing.expect(r.foeHp(r.foe) < before and h.kit.dyn.u[U.q_ch] < 3);
}
test "shen E shadow dash taunts and restores energy, W blocks basic attacks" {
    var r = try prepShen(6750);
    defer r.deinit();
    const expect = c.std.testing.expect;
    const h = c.hero(r.g, r.me).?;
    const before = r.foeHp(r.foe);
    r.cast(2, .{ .x = 6900, .y = 7000 });
    r.run(0.6);
    r.stop();
    try expect(r.foeHp(r.foe) < before and r.hasBuff(r.foe, .taunt) and h.mp >= 90.0);
    r.fullMp();
    r.cast(0, r.myPos());
    r.run(0.40);
    r.cast(1, r.myPos());
    r.run(0.25);
    try expect(blocksDamage(r.g, r.me, h, r.foe) and r.g.fields.list[findField(r.g, r.me, T.blade).?].slot == 0 and r.g.fields.list[findField(r.g, r.me, T.w_zone).?].slot == 1);
}
test "shen R shields ally and teleports after channel" {
    var r = try prepShen(null);
    defer r.deinit();
    const ally_target = c.Vec2.init(8000, 8000);
    c.hp(r.g, r.ally).?.hp *= 0.4;
    r.cast(3, ally_target);
    r.run(0.35);
    try c.std.testing.expect(c.hp(r.g, r.ally).?.shield > 120.0);
    var has_s = false;
    for (c.buf(r.g, r.ally).?.list) |bx| has_s = has_s or (bx.kind == .shield and bx.src.eql(r.me) and bx.time > 0);
    try c.std.testing.expect(has_s);
    r.run(3.2);
    try c.std.testing.expect(r.myPos().dist(ally_target) < 250.0);
}
