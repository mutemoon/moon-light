const c = @import("common.zig");

const K = .{ .max = @as(u8, 6), .dur = @as(f32, 6.0), .e_as = [_]f32{ 0.20, 0.25, 0.30, 0.35, 0.40 } };

pub const def: c.data.HeroDef = .{
    .name = "莎弥拉",
    .title = "沙漠玫瑰",
    .role = "突进射手",
    .lore = "穿梭战阵与弹雨之间的雇佣兵射手，以交替攻防积累评价直达S级，释放炼狱弹幕。",
    .passive = .{ "勇敢冲动", "交替使用不同普攻与技能提升评价等级（最高S级）并获移速，近身或攻击受控目标造成额外斩击与魔法伤害。" },
    .base = .{ .hp = 630, .mp = 349, .hp_regen = 0.7, .mp_regen = 1.6, .armor = 26, .mr = 30, .ad = 57, .attack_speed = 0.658, .ms = 335, .range = 500 },
    .per = .{ .hp = 108, .mp = 38, .hp_regen = 0.11, .mp_regen = 0.14, .armor = 4.7, .mr = 1.3, .ad = 3.3, .as_pct = 0.033 },
    .projectile_speed = 2400,
    .visual_base = .irelia,
    .resource = .mana,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .berserkers, .infinity_edge, .bloodthirster, .deaths_dance, .black_cleaver },
    .abilities = .{
        .{ .name = "交火", .desc = "远距发射枪弹或近身弧斩，可暴击并享受100%生命偷取。", .kind = .special, .style = .bolt_phys, .cd = 6, .cd_per = 1.0, .mana = 30, .dmg = 0, .dmg_per = 5, .ad = 1.10, .range = 950, .radius = 60, .speed = 2400, .dtype = .physical, .windup = 0.25 },
        .{ .name = "锋旋", .desc = "旋舞双刀两段伤害周围敌人，并在持续期间摧毁范围内一切敌方飞行道具。", .kind = .special, .style = .wall_field, .cd = 30, .cd_per = 2.0, .mana = 60, .dmg = 20, .dmg_per = 15, .ad = 0.50, .range = 325, .radius = 325, .dtype = .physical, .windup = 0.0 },
        .{ .name = "狂飙", .desc = "突进穿透目标区域斩击敌人并提高攻速，参与击杀英雄立即重置冷却。", .kind = .special, .style = .dash_strike, .cd = 20, .cd_per = 2.0, .mana = 40, .dmg = 50, .dmg_per = 10, .ad = 0.20, .range = 600, .radius = 110, .speed = 1600, .dtype = .magic, .windup = 0.0 },
        .{ .name = "炼狱扳机", .desc = "需S级评价方可施放：高速旋转向周围倾泻10轮子弹，可暴击并附带吸血。", .kind = .special, .style = .ult_burst, .cd = 5, .mana = 0, .dmg = 20, .dmg_per = 20, .ad = 0.30, .range = 600, .radius = 600, .dtype = .physical, .windup = 0.0 },
    },
};

fn meleeBonusMagic(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    const bad = @max(0.0, st.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1))));
    return c.effect.levelLerp(h.level, 2.0, 19.0) + bad * 0.10;
}
fn grantStyle(h: *c.comp.Hero, src_id: u8) void {
    const d = c.dyn(h);
    if (d.u[1] != src_id) {
        d.u[1] = src_id;
        if (d.u[0] < K.max) d.u[0] += 1;
    }
    if (d.u[0] > 0) d.f[0] = K.dur;
}
fn isHardCc(b: *const c.comp.Buffs) bool {
    return b.has(.stun) or b.has(.knockup) or b.has(.root) or b.has(.suppress) or b.has(.fear) or b.has(.charm) or b.has(.taunt);
}
fn qIsCone(g: *c.Game, e: c.Entity, team: u8, pos: c.Vec2, dir: c.Vec2, at: c.Vec2) bool {
    return c.effect.queryCone(g, e, team, pos, dir.angle(), 340, 0.85, .{}).len > 0 or at.dist(pos) <= 325;
}
fn castWStrike(g: *c.Game, e: c.Entity, h: *c.comp.Hero, dmg: f32, dir: f32, variant: u8) void {
    c.dyn(h).u[4] = 1;
    const pos = c.posOf(g, e);
    const wa = &def.abilities[1];
    _ = c.burstHit(g, e, pos, wa.radius, wa, dmg, .{ .dir = dir, .variant = variant });
    if (c.effect.queryCircle(g, e, c.teamOf(g, e), pos, wa.radius, .{ .heroes_only = true }).len > 0) grantStyle(h, 3);
}
fn fireRVolley(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const ra = &c.data.hero(h.kind).abilities[3];
    const st = c.st(g, e).?.*;
    const my_pos = c.posOf(g, e);
    const base = ra.damage(h.rank[3], st);
    const dmg = if (st.crit > 0 and g.prng.random().float(f32) < st.crit) base * (1.75 + st.crit_dmg) else base;
    const radius = c.pointBlankRange(ra);
    const d = c.dyn(h);
    d.u[3] = 1;
    d.u[7] +%= 1;
    g.emit(.{ .area = .{ .p = my_pos, .dir = @as(f32, @floatFromInt(d.u[7])) * 1.15, .radius = radius, .a = ra, .src = e, .variant = @intCast(d.u[7] & 1) } });
    const hits = c.effect.queryCircle(g, e, c.teamOf(g, e), my_pos, radius, .{});
    for (hits.slice()[0..@min(hits.len, 6)]) |dst| _ = c.spawnHoming(g, e, dst, ra, 0, .{ .start = my_pos.add(c.dirTo(my_pos, c.posOf(g, dst)).mul(40)), .speed = 3200, .flags = .{}, .blockable = false, .reflectable = false, .no_collide = true, .vfx_slot = 3 });
    _ = c.circleHit(g, e, my_pos, radius, ra, dmg, .{}, .{});
}

pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    d.u[2..6].* = .{ 0, 0, 0, 0 };
    if (!d.ent[0].isNone() and g.w.get(d.ent[0], .proj) == null) d.ent[0] = .none;
    if (c.tickWindow(&d.f[0])) d.u[0..2].* = .{ 0, 0 };
    c.tickDown(&d.f[1], c.dt);
    blk: {
        const o = c.ord(g, e) orelse break :blk;
        if (d.f[1] > 0 or o.kind != .attack or o.target.isNone() or !g.aimable(o.target, c.teamOf(g, e))) break :blk;
        if (!isHardCc(c.buf(g, o.target) orelse break :blk)) break :blk;
        const tpos = c.posOf(g, o.target);
        const dist = c.posOf(g, e).dist(tpos) - c.unit(g, o.target).?.radius;
        if (dist <= 150 or dist > 750 or c.mov(g, e).?.dash_t > 0 or c.effect.blocksDash(c.buf(g, e).?)) break :blk;
        const dash_r = @min(300.0, dist - 100.0);
        if (dash_r > 20 and c.dashUnit(g, e, .{ .cursor = tpos, .range = dash_r, .speed = 1400, .wall_mode = .stop_at_wall })) {
            d.f[1] = 2.5;
            g.hit(.{ .src = e, .dst = o.target, .amount = meleeBonusMagic(h, c.st(g, e).?.*), .dtype = .magic, .flags = .{ .proc = true } });
        }
    }
    if (h.cast.slot == 0) {
        if (d.u[6] == 0) {
            d.u[6] = 1;
            const my_pos = c.posOf(g, e);
            const my_team = c.teamOf(g, e);
            const q_ab = &def.abilities[0];
            const q_dir = c.dirTo(my_pos, h.cast.at);
            if (qIsCone(g, e, my_team, my_pos, q_dir, h.cast.at)) g.fx(my_pos, .{ .kind = .telegraph_cone, .dur = h.cast.t + c.dt, .radius = 340, .width = 0.85, .dir = q_dir.angle(), .team = my_team, .color = q_ab.color }) else g.fx(my_pos, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = q_ab.range, .width = q_ab.radius, .dir = q_dir.angle(), .to = my_pos.add(q_dir.mul(q_ab.range)), .team = my_team, .color = q_ab.color });
        }
    } else d.u[6] = 0;
    if (c.tickWindow(&d.f[2])) castWStrike(g, e, h, d.f[3], (if (c.pos(g, e)) |p| p.face else 0) + c.std.math.pi, 1);
    if (!d.channel.active or d.channel.slot != 3) return;
    if (c.atk(g, e)) |at| {
        at.windup = 0;
        at.cd = @max(at.cd, 0.1);
    }
    d.f[4] += c.dt;
    while (d.f[4] >= 0.20) {
        d.f[4] -= 0.20;
        fireRVolley(g, e, h);
    }
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const stacks: f32 = @floatFromInt(@min(c.dynConst(h).u[0], K.max));
    if (stacks > 0) s.ms *= 1.0 + stacks * c.effect.levelLerp(h.level, 0.0275, 0.035);
}
pub fn canCastDuringDash(_: *const c.comp.Hero, slot: u8) bool {
    return slot == 0;
}
pub fn canCast(_: *c.Game, _: c.Entity, h: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    if (h.kit.dyn.channel.active and slot != 2) return false;
    return slot != 3 or c.dynConst(h).u[0] >= K.max;
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    if ((g.aliveUnit(target) orelse return).kind == .hero) grantStyle(c.hero(g, e) orelse return, 1);
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    if (flags.proc or tu.kind.structure()) return;
    const st = c.st(g, src).?.*;
    const d = c.dyn(h);
    if (flags.basic) {
        if (tu.kind == .hero) grantStyle(h, 1);
        if (c.posOf(g, src).dist(c.posOf(g, dst)) - tu.radius <= 200 or (if (c.buf(g, dst)) |tb| isHardCc(tb) else false)) g.hit(.{ .src = src, .dst = dst, .amount = meleeBonusMagic(h, st), .dtype = .magic, .flags = .{ .proc = true } });
    } else if (flags.ability) {
        if (d.u[3] == 1) {
            if (st.lifesteal > 0) _ = c.healUnit(g, src, src, dealt * st.lifesteal * 0.667);
        } else if (d.u[2] == 1 or (!d.ent[0].isNone() and d.u[4] == 0 and d.u[5] == 0)) {
            if (tu.kind == .hero) grantStyle(h, 2);
            if (st.lifesteal > 0) _ = c.healUnit(g, src, src, dealt * st.lifesteal);
            if (!d.ent[0].isNone() and d.u[2] == 0) d.ent[0] = .none;
        }
    }
}
pub fn onHeroTakedown(g: *c.Game, killer: c.Entity, _: c.Entity) void {
    if (c.hero(g, killer)) |h| h.cd[2] = 0;
}
pub fn onChannelEnd(_: *c.Game, _: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2, _: c.Entity) void {
    if (slot != 3) return;
    c.dyn(h).f[4] = 0;
    c.dyn(h).u[7] = 0;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const a = ctx.spell.def;
    const d = c.dyn(ctx.h);
    const my_pos = c.posOf(ctx.g, ctx.e);
    const my_team = c.teamOf(ctx.g, ctx.e);
    switch (ctx.slot) {
        0 => {
            const q_dmg = if (ctx.stats.crit > 0 and ctx.g.prng.random().float(f32) < ctx.stats.crit) ctx.dmg * (1.50 + ctx.stats.crit_dmg) else ctx.dmg;
            const dir = c.dirTo(my_pos, ctx.cursor);
            if (qIsCone(ctx.g, ctx.e, my_team, my_pos, dir, ctx.cursor)) {
                d.u[2] = 1;
                _ = c.coneBurst(ctx.g, ctx.e, my_pos, dir.angle(), 340, 0.85, a, q_dmg, .{ .variant = 1 });
            } else {
                ctx.g.emit(.{ .area = .{ .p = my_pos.add(dir.mul(45)), .dir = dir.angle(), .radius = a.radius, .a = a, .src = ctx.e } });
                d.ent[0] = c.fireBolt(ctx.g, ctx.e, ctx.cursor, a, q_dmg, a.speed, a.range, a.radius, false);
            }
        },
        1 => {
            castWStrike(ctx.g, ctx.e, ctx.h, ctx.dmg, if (c.pos(ctx.g, ctx.e)) |p| p.face else 0, 0);
            d.f[2..4].* = .{ 0.75, ctx.dmg };
            if (ctx.g.fields.spawnWindWall(ctx.e, my_team, my_pos, 0, a.radius, 0.75)) |fidx| {
                const f = &ctx.g.fields.list[fidx];
                f.shape = .circle;
                f.radius = a.radius;
                f.follow_owner = true;
                f.slot = 1;
            }
        },
        2 => {
            const tgt = c.nearestEnemy(ctx.g, ctx.e, ctx.cursor, 250);
            const dash_pt = if (!tgt.isNone()) my_pos.add(c.dirTo(my_pos, c.posOf(ctx.g, tgt)).mul(@min(a.range, my_pos.dist(c.posOf(ctx.g, tgt)) + 180))) else ctx.cursor;
            const dash_dir = c.dirTo(my_pos, dash_pt);
            d.u[5] = 1;
            const hit_n = c.dashHit(ctx.g, ctx.e, dash_pt, a.range, a.speed, 120, a, ctx.dmg, .{}, .cross_if_landable);
            const actual_len = if (c.mov(ctx.g, ctx.e)) |m| @max(120.0, m.dash_vel.len() * m.dash_t) else @min(a.range, my_pos.dist(dash_pt));
            ctx.g.emit(.{ .area = .{ .p = my_pos, .dir = dash_dir.angle(), .radius = actual_len, .a = a, .src = ctx.e } });
            if (hit_n > 0 and c.effect.queryRect(ctx.g, ctx.e, my_team, my_pos, dash_dir.angle(), a.range, 120, .{ .heroes_only = true }).len > 0) grantStyle(ctx.h, 4);
            c.addBuff(ctx.g, ctx.e, .{ .kind = .stats, .stats = .{ .as_pct = K.e_as[c.rankIdx(ctx.spell.rank, 5)] }, .time = 3.0, .src = ctx.e });
        },
        3 => {
            if (d.u[0] < K.max) return;
            d.u[0..2].* = .{ 0, 0 };
            d.f[0] = 0;
            d.f[4] = 0;
            ctx.h.cast_lock = 0;
            c.startChannel(ctx.h, 3, 2.0, ctx.cursor, .none, true);
            fireRVolley(ctx.g, ctx.e, ctx.h);
        },
        else => {},
    }
}

fn go(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}

test "samira kit" {
    var r = try c.Rig.init(.samira);
    defer r.deinit();
    const expect = c.std.testing.expect;
    r.maxFoe();
    const sh = c.hero(r.g, r.me).?;
    try expect(!canCast(r.g, r.me, sh, 3, null));
    const base_ms = c.st(r.g, r.me).?.ms;
    r.foeAt(r.myPos().x + 200, r.myPos().y);
    go(&r, 0, r.foePos(), 0.1);
    r.attack(r.foe);
    r.run(0.8);
    go(&r, 1, r.foePos(), 0.1);
    go(&r, 2, r.foePos(), 0.45);
    try expect(sh.kit.dyn.u[0] >= 4 and c.st(r.g, r.me).?.ms > base_ms);
    r.stop();
    try expect(for (r.g.fields.list) |f| {
        if (f.kind == .block_proj and f.owner.eql(r.me) and f.slot == 1) break true;
    } else false);
    r.run(0.8);
    go(&r, 0, r.myPos().add(.{ .x = 200, .y = 0 }), 0.05);
    try expect(r.hasFx(.telegraph_cone));
    r.run(2.2);
    go(&r, 0, r.myPos().add(.{ .x = 800, .y = 0 }), 0.05);
    try expect(r.hasFx(.telegraph_rect));
    r.run(0.4);
    sh.cd[2] = 10.0;
    onHeroTakedown(r.g, r.me, r.foe);
    try expect(sh.cd[2] == 0);
    r.foeAt(r.myPos().x + 250, r.myPos().y);
    sh.kit.dyn.u[0] = 6;
    sh.kit.dyn.f[0] = K.dur;
    try expect(canCast(r.g, r.me, sh, 3, null));
    go(&r, 3, r.foePos(), 0);
    var pq = r.g.w.query(&.{.proj});
    try expect(while (pq.next()) |pr| {
        if (pr.get(.proj).src.eql(r.me) and pr.get(.proj).vfx_slot == 3 and pr.get(.proj).no_collide) break true;
    } else false);
    r.run(0.2);
    try expect(sh.kit.dyn.channel.active and sh.kit.dyn.channel.can_move);
}
