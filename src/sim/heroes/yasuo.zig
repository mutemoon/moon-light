const c = @import("common.zig");

const K = .{ .flow_max = @as(f32, 100.0), .qe_rad = @as(f32, 260.0), .wall_hw = @as(f32, 210.0), .r_air = @as(f32, 0.90), .e_mark = @as(f32, 22.0) };
const q3_tornado_ability: c.data.Ability = .{ .name = "斩钢闪·旋风", .desc = "释放穿刺旋风击飞沿途敌人。", .kind = .bolt, .style = .bolt_phys, .cd = 4.0, .mana = 0, .dtype = .physical, .range = 1150, .radius = 90, .speed = 1200, .pierce = true, .cc = .knockup, .cc_dur = 0.9 };

pub const def: c.data.HeroDef = .{
    .name = "亚索",
    .title = "疾风剑豪",
    .role = "战士 / 刺客",
    .lore = "御风而行的孤剑客，以随身之风化作利刃与障壁，在乱军中穿梭斩击。",
    .passive = .{ "浪客之道", "暴击率翻倍（溢出的暴击率按每1%转化为0.5额外攻击力）。移动与突进积攒气流，满值受击时触发护盾。" },
    .base = .{ .hp = 590, .mp = 100, .hp_regen = 6.5, .mp_regen = 0, .ad = 60, .armor = 30, .mr = 32, .attack_speed = 0.697, .ms = 345, .range = 175 },
    .per = .{ .hp = 110, .hp_regen = 0.9, .ad = 3.0, .armor = 4.6, .mr = 2.05, .as_pct = 0.035 },
    .projectile_speed = 0,
    .resource = .flow,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .berserkers, .infinity_edge, .bloodthirster, .deaths_dance, .black_cleaver },
    .abilities = .{
        .{ .name = "斩钢闪", .desc = "向前突刺造成物理伤害并积攒风暴层数（2层后化作击飞0.9秒的穿刺旋风）。冷却随额外攻速缩短；可在踏前斩途中施放圆形斩击。", .kind = .special, .style = .arc_slash, .cd = 4.0, .mana = 0, .dmg = 20, .dmg_per = 25, .ad = 1.05, .dtype = .physical, .range = 450, .radius = 75, .windup = 0.22, .recover = 0.08 },
        .{ .name = "风之障壁", .desc = "在前方升起持续4秒的风墙，阻挡一切敌方飞行道具。", .kind = .special, .style = .wall_field, .cd = 25, .cd_per = 2, .mana = 0, .range = 400, .radius = K.wall_hw, .windup = 0.05, .recover = 0.05 },
        .{ .name = "踏前斩", .desc = "向目标敌人突进并造成魔法伤害，对同一目标有独立冷却。每次突进叠加伤害（最多2层）。", .kind = .special, .style = .dash_strike, .cd = 0.5, .cd_per = 0.1, .mana = 0, .dmg = 70, .dmg_per = 15, .ad = 0.2, .ap = 0.6, .dtype = .magic, .range = 475, .radius = 260, .speed = 1100, .windup = 0, .recover = 0 },
        .{ .name = "狂风绝息斩", .desc = "闪烁至附近浮空敌方英雄身旁，延长1秒击飞并造成高额物理伤害，回满气流并在15秒内获得50%额外护甲穿透。", .kind = .special, .style = .ult_burst, .cd = 70, .cd_per = 20, .mana = 0, .dmg = 200, .dmg_per = 150, .ad = 1.2, .dtype = .physical, .range = 1400, .radius = 400, .windup = 0.05, .recover = 0.15 },
    },
};

pub fn manaCost(_: *const c.comp.Hero, _: u8) f32 {
    return 0;
}
pub fn canCastDuringDash(_: *const c.comp.Hero, slot: u8) bool {
    return slot == 0;
}
pub fn castWindup(h: *const c.comp.Hero, slot: u8) ?f32 {
    if (slot != 0) return null;
    const d = c.dynConst(h);
    return if (d.u[1] == 1) 0.04 else if (d.f[9] > 0) d.f[9] else null;
}
pub fn castVariant(h: *const c.comp.Hero, slot: u8) u8 {
    if (slot != 0) return 0;
    const d = c.dynConst(h);
    const qe = d.u[1] == 1;
    const storm = d.stacks.count >= 2;
    return if (qe and storm) 3 else if (qe) 2 else if (storm) 1 else 0;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    s.crit *= 2.0;
    if (s.crit > 1.0) {
        s.ad += (s.crit - 1.0) * 50.0;
        s.crit = 1.0;
    }
    if (c.dynConst(h).f[2] > 0) s.armor_pen = 1.0 - (1.0 - s.armor_pen) * 0.5;
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    d.stacks.tick(c.dt);
    d.u[4] = @intCast(@min(d.stacks.count, 2));
    c.tickDown(&d.f[1], c.dt);
    c.tickDown(&d.f[2], c.dt);
    for (0..4) |i| if (c.tickWindow(&d.f[4 + i])) {
        d.ent[i] = .none;
    };
    if (c.tickWindow(&d.f[8])) d.u[3] = 0;
    const pos = c.posOf(g, e);
    if (c.castEdge(h, 0, &d.u[5])) {
        const team = c.teamOf(g, e);
        if (d.u[1] == 1) g.fx(pos, .{ .kind = .telegraph_ring, .dur = @max(0.12, h.cast.t + c.dt), .radius = K.qe_rad, .team = team, .color = def.abilities[0].color }) else {
            const ta = if (d.stacks.count >= 2) &q3_tornado_ability else &def.abilities[0];
            const dir = c.dirTo(pos, h.cast.at);
            g.fx(pos, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = ta.range, .width = ta.radius, .dir = dir.angle(), .to = pos.add(dir.mul(ta.range)), .team = team, .color = def.abilities[0].color });
        }
    }
    if (c.tickWindow(&d.f[10])) resolveLastBreathSlam(g, e, h);
    if (d.u[0] == 0) {
        d.u[0] = 1;
        d.pt[0] = pos;
    } else {
        const moved = pos.dist(d.pt[0]);
        d.pt[0] = pos;
        if (moved > 0 and moved < 600) addFlow(h, moved * 0.025);
    }
    h.mp = d.f[0];
}
pub fn onHurt(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: f32, dealt: f32, _: c.data.DamageType) void {
    const d = c.dyn(h);
    if (dealt <= 0 or d.f[0] < K.flow_max) return;
    d.f[0] = 0;
    h.mp = 0;
    c.shieldUnit(g, e, c.effect.levelLerp(h.level, 125.0, 674.0), 1.5);
}
pub fn onAbilityCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8) void {
    if (slot != 0) return;
    const d = c.dyn(h);
    const st = if (c.st(g, e)) |s| s.* else def.base;
    const t = c.std.math.clamp(st.as_pct / 1.11, 0.0, 1.0);
    const q_cd = 4.0 - (4.0 - 1.33) * t;
    h.cd[0] = q_cd;
    h.cd_max[0] = q_cd;
    d.f[9] = 0.26 - 0.12 * t;
    d.u[1] = @intFromBool((if (c.mov(g, e)) |m| m.dash_t > 0 else false) or d.f[1] > 0);
    d.f[1] = 0;
    d.u[5] = 0;
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    const pos = c.posOf(g, e);
    return switch (slot) {
        2 => !findDashTarget(g, e, h, pos, cursor, def.abilities[2].range).isNone(),
        3 => !findAirborneHero(g, e, pos, cursor, def.abilities[3].range).isNone(),
        else => true,
    };
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const a = ctx.spell.def;
    switch (ctx.slot) {
        0 => {
            const is_crit = ctx.stats.crit > 0 and g.prng.random().float(f32) < ctx.stats.crit;
            const q_dmg = if (is_crit) ctx.dmg * (1.80 + ctx.stats.crit_dmg) else ctx.dmg;
            const qe_active = d.u[1] == 1 or (if (c.mov(g, e)) |m| m.dash_t > 0 else false);
            d.u[1] = 0;
            const is_tornado = d.stacks.count >= 2;
            const variant: u8 = if (qe_active and is_tornado) 3 else if (qe_active) 2 else if (is_tornado) 1 else 0;
            if (is_tornado) _ = d.stacks.consume(2);
            if (qe_active) {
                g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = K.qe_rad, .a = a, .src = e, .variant = variant } });
                if (strikeQList(g, e, c.effect.queryCircle(g, e, team, pos, K.qe_rad, .{}), a, q_dmg, is_crit, if (is_tornado) .knockup else .none, if (is_tornado) 0.9 else 0) > 0 and !is_tornado) _ = d.stacks.add(2, 6.0);
            } else {
                const dir = c.dirTo(pos, ctx.cursor);
                if (is_tornado) {
                    _ = c.spawnLinear(g, e, ctx.cursor, &q3_tornado_ability, q_dmg, .{ .start = pos.add(dir.mul(c.radiusOf(g, e))), .dir = dir, .speed = 1200, .range = 1150, .width = 90, .dtype = .physical, .flags = .{ .ability = true, .crit = is_crit }, .pierce = true, .color = a.color, .size = 65 });
                } else {
                    g.emit(.{ .area = .{ .p = pos.add(dir.mul(a.range * 0.5)), .dir = dir.angle(), .radius = 160, .a = a, .src = e, .variant = variant } });
                    if (strikeQList(g, e, c.effect.queryRect(g, e, team, pos, dir.angle(), a.range, a.radius, .{}), a, q_dmg, is_crit, .none, 0) > 0) _ = d.stacks.add(2, 6.0);
                }
            }
            d.u[4] = @intCast(@min(d.stacks.count, 2));
        },
        1 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const center = pos.add(dir.mul(140.0));
            if (g.fields.spawnWindWall(e, team, center, dir.angle(), K.wall_hw, 4.0)) |idx| g.fields.list[idx].slot = 1;
            g.emit(.{ .area = .{ .p = center, .dir = dir.angle(), .radius = K.wall_hw, .a = a, .src = e } });
        },
        2 => {
            const tgt = findDashTarget(g, e, h, pos, ctx.cursor, a.range);
            if (tgt.isNone()) return;
            const rank_cd = @max(4.0, 6.0 - 0.5 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)));
            markTargetCd(h, tgt, rank_cd);
            c.addBuff(g, tgt, .{ .kind = .stats, .value = K.e_mark, .time = rank_cd, .dur = rank_cd, .src = e });
            const tp = c.posOf(g, tgt);
            _ = c.dashUnit(g, e, .{ .cursor = pos.add(c.dirTo(pos, tp).mul(a.range)), .range = a.range, .speed = a.speed, .min_dist = @min(a.range, tp.dist(pos) + 120.0), .wall_mode = .cross_if_landable });
            d.f[1] = 0.25;
            g.hit(.{ .src = e, .dst = tgt, .amount = ctx.dmg * (1.0 + 0.25 * @as(f32, @floatFromInt(@min(d.u[3], 2)))), .dtype = .magic, .flags = .{ .ability = true }, .style = a.style });
            d.u[3] = @min(2, d.u[3] + 1);
            d.f[8] = 5.0;
            addFlow(h, 5.0);
        },
        3 => {
            const tgt = findAirborneHero(g, e, pos, ctx.cursor, a.range);
            if (tgt.isNone()) return;
            const tp = c.posOf(g, tgt);
            const blink_p = c.kits.clampPos(g, e, g.nav.snap(tp.add(c.dirTo(pos, tp).mul(75.0))));
            g.flash(pos, e, .blink);
            if (c.pos(g, e)) |pcomp| {
                pcomp.p = blink_p;
                pcomp.prev = blink_p;
                pcomp.face = c.dirTo(blink_p, tp).angle();
            }
            if (c.mov(g, e)) |m| c.movement.stop(m);
            g.flash(blink_p, e, .blink);
            for (c.effect.queryCircle(g, e, team, tp, a.radius, .{ .heroes_only = true }).slice()) |dst| {
                const airborne = if (c.buf(g, dst)) |b| b.has(.knockup) else false;
                if (airborne or dst.eql(tgt)) _ = c.applyCc(g, e, dst, .knockup, 1.05, 0);
            }
            g.fx(tp, .{ .kind = .telegraph_ring, .dur = K.r_air, .radius = a.radius, .team = team, .color = a.color });
            g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(blink_p, tp).angle(), .radius = a.radius, .a = a, .src = e, .variant = 0 } });
            h.cast_lock = K.r_air;
            d.f[10..12].* = .{ K.r_air, ctx.dmg };
            d.pt[1] = tp;
            d.f[0] = K.flow_max;
            h.mp = K.flow_max;
            d.f[2] = 15.0;
        },
        else => {},
    }
}
fn resolveLastBreathSlam(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const slam_dmg = d.f[11];
    d.f[11] = 0;
    if (slam_dmg <= 0) return;
    const a = &def.abilities[3];
    const tp = d.pt[1];
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), tp, a.radius, .{ .heroes_only = true }).slice()) |dst| {
        if (if (c.buf(g, dst)) |b| b.has(.knockup) else false) g.hit(.{ .src = e, .dst = dst, .amount = slam_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = a.style });
    }
    g.emit(.{ .area = .{ .p = tp, .dir = if (c.pos(g, e)) |p| p.face else 0, .radius = a.radius, .a = a, .src = e, .variant = 1 } });
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const g = ctx.g;
    const e = ctx.e;
    return switch (ctx.slot) {
        3 => blk: {
            const kb = findAirborneHero(g, e, ctx.p, ctx.tp, ctx.a.range);
            break :blk if (!kb.isNone()) ctx.cast(c.posOf(g, kb)) else false;
        },
        1 => if (ctx.dist <= 850 and hasRangedThreat(g, e, ctx.p)) ctx.cast(ctx.tp) else false,
        2 => if (ctx.dist > ctx.st.range + 40 and ctx.dist <= ctx.a.range + 140) blk: {
            const dtgt = findDashTarget(g, e, ctx.h, ctx.p, ctx.tp, ctx.a.range);
            break :blk if (!dtgt.isNone()) ctx.cast(c.posOf(g, dtgt)) else false;
        } else false,
        0 => if (c.dynConst(ctx.h).stacks.count >= 2) c.aiLead(ctx, 1050, 0.25) else c.aiLead(ctx, (if (if (c.mov(g, e)) |m| m.dash_t > 0 else false) K.qe_rad else ctx.a.range) * 0.92, 0.15),
        else => false,
    };
}
fn addFlow(h: *c.comp.Hero, amt: f32) void {
    const d = c.dyn(h);
    d.f[0] = @min(K.flow_max, d.f[0] + amt);
    h.mp = d.f[0];
}
fn strikeQList(g: *c.Game, src: c.Entity, list: c.effect.TargetList, a: *const c.data.Ability, dmg: f32, is_crit: bool, cc: c.data.Cc, cc_dur: f32) u8 {
    var count: u8 = 0;
    for (list.slice()) |dst| {
        if (c.kits.realmIsolated(g, src, dst)) continue;
        g.hit(.{ .src = src, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true, .crit = is_crit }, .style = a.style });
        if (cc != .none and cc_dur > 0) _ = c.applyCc(g, src, dst, cc, cc_dur, 0);
        count += 1;
    }
    return count;
}
fn hasTargetCd(h: *const c.comp.Hero, tgt: c.Entity) bool {
    const d = c.dynConst(h);
    for (0..4) |i| if (d.f[4 + i] > 0 and d.ent[i].eql(tgt)) return true;
    return false;
}
fn markTargetCd(h: *c.comp.Hero, tgt: c.Entity, dur: f32) void {
    const d = c.dyn(h);
    for (0..4) |i| if (d.ent[i].eql(tgt) or d.f[4 + i] <= 0) {
        d.ent[i] = tgt;
        d.f[4 + i] = dur;
        return;
    };
    const slot = d.u[2] % 4;
    d.u[2] = d.u[2] +% 1;
    d.ent[slot] = tgt;
    d.f[4 + slot] = dur;
}
fn findDashTarget(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, pos: c.Vec2, cursor: ?c.Vec2, max_range: f32) c.Entity {
    const team = c.teamOf(g, e);
    var best: c.Entity = .none;
    var best_score: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        const ep = r.get(.pos).p;
        if (u.kind.structure() or !g.targetable(r.e, team) or c.kits.realmIsolated(g, e, r.e) or hasTargetCd(h, r.e) or ep.dist(pos) > max_range + u.radius) continue;
        const score = if (cursor) |cur| ep.dist(cur) else ep.dist(pos);
        if (score < best_score) {
            best_score = score;
            best = r.e;
        }
    }
    return best;
}
fn findAirborneHero(g: *c.Game, e: c.Entity, pos: c.Vec2, cursor: ?c.Vec2, range: f32) c.Entity {
    var best: c.Entity = .none;
    var best_score: f32 = c.std.math.floatMax(f32);
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), pos, range, .{ .heroes_only = true }).slice()) |dst| {
        if (!(if (c.buf(g, dst)) |b| b.has(.knockup) else false)) continue;
        const dp = c.posOf(g, dst);
        const score = if (cursor) |cur| dp.dist(cur) else dp.dist(pos);
        if (score < best_score) {
            best_score = score;
            best = dst;
        }
    }
    return best;
}
fn hasRangedThreat(g: *c.Game, e: c.Entity, pos: c.Vec2) bool {
    const team = c.teamOf(g, e);
    var pq = g.w.query(&.{ .proj, .pos });
    while (pq.next()) |r| {
        const pr = r.get(.proj);
        if (pr.team != team and pr.blockable and r.get(.pos).p.dist(pos) <= 550) return true;
    }
    for (c.effect.queryCircle(g, e, team, pos, 850, .{ .heroes_only = true }).slice()) |dst| if (c.st(g, dst)) |est| if (est.range > 260) return true;
    return false;
}

fn go(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}

test "yasuo kit" {
    var r = try c.Rig.init(.yasuo);
    defer r.deinit();
    const exp = c.std.testing.expect;
    r.g.teleport(r.foe, r.myPos().add(.{ .x = 260, .y = 0 }));
    go(&r, 1, r.foePos(), 0.2);
    try exp(for (r.g.fields.list) |f| {
        if (f.kind == .block_proj and f.owner.eql(r.me) and f.slot == 1) break true;
    } else false);
    go(&r, 2, r.foePos(), 0.05);
    try exp(for (c.buf(r.g, r.foe).?.list) |bx| {
        if (bx.kind == .stats and @abs(bx.value - K.e_mark) < 0.02) break true;
    } else false);
    const h = c.hero(r.g, r.me).?;
    for ([2]c.comp.FxKind{ .telegraph_ring, .telegraph_rect }, 1..) |fx, cnt| {
        h.cd[0] = 0;
        go(&r, 0, r.foePos(), c.dt * 2);
        try exp(r.hasFx(fx));
        r.run(0.5);
        try exp(c.dynConst(h).stacks.count == cnt);
    }
    try exp(c.dynConst(h).u[4] == 2);
    h.cd[0] = 0;
    go(&r, 0, r.foePos(), 0.6);
    try exp(r.hasBuff(r.foe, .knockup));
    const hp_r = r.foeHp(r.foe);
    go(&r, 3, r.foePos(), 0.2);
    try exp(c.dynConst(h).f[10] > 0 and c.dynConst(h).f[2] > 0 and c.dynConst(h).f[0] == K.flow_max and r.hasFx(.telegraph_ring));
    r.run(0.9);
    try exp(c.dynConst(h).f[10] == 0 and r.foeHp(r.foe) < hp_r);
}
