const c = @import("common.zig");

const K = .{ .q_r = @as(f32, 1000), .q_hw = @as(f32, 65), .w_dur = @as(f32, 6.0), .e_r = @as(f32, 425), .r_dur = @as(f32, 3.0), .r_r = @as(f32, 1200) };

pub const def: c.data.HeroDef = .{
    .name = "卢锡安",
    .title = "净化者",
    .role = "射手",
    .lore = "手持双枪的净化者，以炽烈圣光穿梭战场，在技能与射击的间隙倾泻双倍火力。",
    .passive = .{ "圣光枪弹", "施放技能后3.5秒内的下一次普攻发射第二发子弹，造成50-65%攻击力物理伤害（可暴击）并缩减E冷却1秒（命中英雄缩减2秒）。受增益或附近友军/受控敌人触发警戒，强化下一次射击附带额外魔法伤害。" },
    .base = .{ .hp = 641, .mp = 320, .hp_regen = 3.75, .mp_regen = 7.0, .ad = 60, .armor = 28, .mr = 30, .attack_speed = 0.638, .ms = 335, .range = 500 },
    .per = .{ .hp = 100, .mp = 43, .hp_regen = 0.65, .mp_regen = 0.7, .ad = 2.9, .armor = 4.2, .mr = 1.3, .as_pct = 0.033 },
    .projectile_speed = 2200,
    .visual_base = .aatrox,
    .resource = .mana,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .berserkers, .eclipse, .infinity_edge, .bloodthirster, .bastionbreaker },
    .abilities = .{
        .{ .name = "透光圣光", .desc = "向目标方向发射穿透光束（1000码），对路径上敌人造成80/115/150/185/220（+100%额外AD）物理伤害。", .kind = .special, .style = .bolt_phys, .cd = 9, .cd_per = 1, .mana = 48, .dmg = 80, .dmg_per = 35, .dtype = .physical, .range = 1000, .radius = 65, .windup = 0.28, .recover = 0.05 },
        .{ .name = "炽热魔弹", .desc = "发射交叉星爆弹体，命中或到达900码后引爆造成75/110/145/180/215（+90% AP）魔法伤害并标记敌人6秒；攻击被标记目标获得60-80移速加成。", .kind = .special, .style = .bolt_magic, .cd = 14, .cd_per = 1, .mana = 60, .dmg = 75, .dmg_per = 35, .ap = 0.90, .dtype = .magic, .range = 900, .radius = 240, .speed = 1600, .windup = 0.20, .recover = 0.05 },
        .{ .name = "无情追击", .desc = "向目标方向突进425码并重置普攻冷却。圣光枪弹第二发命中减少1秒冷却（命中英雄减少2秒）。", .kind = .special, .style = .dash_strike, .cd = 18, .cd_per = 1, .mana = 40, .range = 425, .speed = 1350, .windup = 0, .recover = 0.05 },
        .{ .name = "圣枪洗礼", .desc = "可移动引导3秒，沿初始方向快速射出22+发弹幕，每发造成15/30/45（+25% AD）（+15% AP）物理伤害，对小兵造成双倍伤害。", .kind = .special, .style = .ult_burst, .cd = 110, .cd_per = 10, .mana = 100, .dmg = 15, .dmg_per = 15, .ad = 0.25, .ap = 0.15, .dtype = .physical, .range = 1200, .radius = 45, .speed = 2400, .windup = 0.15, .recover = 0.05 },
    },
};
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return switch (slot) {
        0 => c.manaLinear(h.rank[0], 48.0, 8.0),
        2 => @max(0.0, 40.0 - 10.0 * @as(f32, @floatFromInt(h.rank[2] -| 1))),
        else => def.abilities[@min(slot, 3)].mana,
    };
}
pub fn canCastDuringDash(_: *const c.comp.Hero, slot: u8) bool {
    return slot == 0 or slot == 1 or slot == 3;
}
pub fn empoweredAttack(g: *const c.Game, e: c.Entity, h: *const c.comp.Hero) bool {
    return (c.unit(g, e) orelse return false).alive and c.dynConst(h).f[0] > 0;
}
pub fn onAbilityCast(_: *c.Game, _: c.Entity, h: *c.comp.Hero, slot: u8) void {
    if (slot < 4) c.dyn(h).f[0] = 3.5;
    if (slot < 4) c.dyn(h).u[4] = slot + 1;
}
fn clearWMarkBuff(g: *c.Game, src: c.Entity, dst: c.Entity) void {
    if (dst.isNone()) return;
    const eb = c.buf(g, dst) orelse return;
    for (&eb.list) |*bx| if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - 1.0) < 0.02) {
        bx.* = .{};
    };
    eb.settle();
}
fn grantVigilance(h: *c.comp.Hero, amount: u8) void {
    const d = c.dyn(h);
    d.u[1] = @min(4, d.u[1] +| amount);
    d.f[1] = 8.0;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const pos = c.posOf(ctx.g, ctx.e);
    const dir = c.dirTo(pos, ctx.cursor);
    switch (ctx.slot) {
        0 => {
            const bad = @max(0.0, ctx.stats.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(ctx.h.level -| 1))));
            _ = c.rectHit(ctx.g, ctx.e, pos, dir.angle(), K.q_r, K.q_hw, ctx.spell.def, ctx.dmg + bad, .{});
            ctx.g.emit(.{ .area = .{ .p = pos, .dir = dir.angle(), .radius = K.q_r, .a = ctx.spell.def, .src = ctx.e } });
        },
        1 => {
            const start = pos.add(dir.mul(c.radiusOf(ctx.g, ctx.e)));
            d.ent[0] = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, null, 0, .{ .start = start, .dir = dir, .speed = 1600, .range = 900, .width = 55, .dtype = .magic, .flags = .{ .proc = true }, .pierce = false, .vfx_slot = 1, .hit_style = ctx.spell.def.style, .color = ctx.spell.def.color });
            d.pt[0] = start;
            d.f[5] = ctx.dmg;
            d.f[10] = dir.angle();
            d.u[2] = ctx.spell.rank;
        },
        2 => if (c.dashUnit(ctx.g, ctx.e, .{ .cursor = ctx.cursor, .range = K.e_r, .speed = 1350, .slot = 2, .wall_mode = .cross_if_landable })) {
            if (c.atk(ctx.g, ctx.e)) |at| at.cd = 0;
            ctx.g.emit(.{ .area = .{ .p = pos, .dir = dir.angle(), .radius = K.e_r, .a = ctx.spell.def, .src = ctx.e } });
        },
        3 => {
            d.u[3] = 22 + @as(u8, @intFromFloat(@round(ctx.stats.crit * 14.0)));
            const interval = K.r_dur / @as(f32, @floatFromInt(d.u[3]));
            d.pt[1] = dir;
            d.f[6..10].* = .{ K.r_dur + 0.8, interval * 0.99, 15.0 + 15.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + 0.25 * ctx.stats.ad + 0.15 * ctx.stats.ap, interval };
            c.startChannel(ctx.h, 3, K.r_dur, ctx.cursor, .none, true);
        },
        else => {},
    }
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    const d = c.dyn(h);
    if (d.f[0] > 0) {
        d.f[0] = 0;
        const st = c.st(g, e).?.*;
        const dmg_base = st.ad * c.effect.levelLerp(h.level, 0.50, 0.65);
        const crit = st.crit > 0 and g.prng.random().float(f32) < st.crit;
        const p = c.posOf(g, e);
        _ = c.spawnHoming(g, e, target, null, if (crit) dmg_base * (1.75 + st.crit_dmg) else dmg_base, .{ .start = p.add(c.dirTo(p, c.posOf(g, target)).mul(c.radiusOf(g, e) * 0.6)), .speed = def.projectile_speed * 0.88, .dtype = .physical, .flags = .{ .basic = true, .proc = true, .crit = crit }, .color = def.color, .size = 18 });
    }
    return .{};
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    const d = c.dyn(h);
    if (flags.basic and flags.proc) c.tickDown(&h.cd[2], if (tu.kind == .hero) @as(f32, 2.0) else 1.0);
    if (flags.basic and d.u[1] > 0 and !tu.kind.structure()) {
        d.u[1] -= 1;
        if (d.u[1] == 0) d.f[1] = 0;
        g.hit(.{ .src = src, .dst = dst, .amount = 15.0 + 0.15 * c.st(g, src).?.ad, .dtype = .magic, .flags = .{ .proc = true } });
    }
    if (d.f[4] > 0 and !flags.proc and (d.u[0] == 0 or flags.basic)) {
        for (d.ent[1..4]) |*slot_e| if (!slot_e.isNone() and slot_e.eql(dst)) {
            slot_e.* = .none;
            clearWMarkBuff(g, src, dst);
            c.addBuff(g, src, .{ .kind = .stats, .stats = .{ .ms = 55.0 + 5.0 * @as(f32, @floatFromInt(@max(1, d.u[2]))) }, .time = 1.0 });
            d.f[11] = 1.0;
            grantVigilance(h, 1);
            break;
        };
    }
    if (d.f[6] > 0 and flags.ability and !flags.basic and !flags.proc and (tu.kind == .melee or tu.kind == .ranged or tu.kind == .siege) and dealt > 0) g.hit(.{ .src = src, .dst = dst, .amount = dealt, .dtype = .true_damage, .flags = .{ .proc = true } });
}
fn detonateArdentBlaze(g: *c.Game, e: c.Entity, h: *c.comp.Hero, center: c.Vec2) void {
    const d = c.dyn(h);
    const base_ang = d.f[10];
    var hits: [16]c.Entity = @splat(.none);
    var n: usize = 0;
    for ([_]f32{ base_ang + c.std.math.pi * 0.25, base_ang - c.std.math.pi * 0.25 }) |ang| {
        arm: for (c.effect.queryRect(g, e, c.teamOf(g, e), center.sub(c.Vec2.fromAngle(ang).mul(250.0)), ang, 500, 80, .{}).slice()) |dst| {
            for (hits[0..n]) |prev| if (prev.eql(dst)) continue :arm;
            if (n < hits.len) {
                hits[n] = dst;
                n += 1;
            }
        }
    }
    for (d.ent[1..4]) |prev_e| clearWMarkBuff(g, e, prev_e);
    d.ent[1..4].* = @splat(.none);
    var mark_n: usize = 0;
    for (hits[0..n]) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = d.f[5], .dtype = .magic, .flags = .{ .ability = true }, .style = def.abilities[1].style });
        if (c.unit(g, dst)) |tu| if (tu.kind == .hero and mark_n < 3) {
            d.ent[1 + mark_n] = dst;
            mark_n += 1;
        };
    }
    fill: for (hits[0..n]) |dst| {
        if (mark_n >= 3) break;
        for (d.ent[1..4]) |m| if (m.eql(dst)) continue :fill;
        d.ent[1 + mark_n] = dst;
        mark_n += 1;
    }
    if (mark_n > 0) {
        d.f[4] = K.w_dur;
        d.u[0] = 1;
        for (d.ent[1..4]) |me| if (!me.isNone() and g.aliveUnit(me) != null) c.addBuff(g, me, .{ .kind = .stats, .value = 1.0, .time = K.w_dur, .src = e });
    }
    g.emit(.{ .area = .{ .p = center, .dir = base_ang, .radius = 250.0, .a = &def.abilities[1], .src = e } });
}
fn fireCullingShot(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const pos = c.posOf(g, e);
    const d = c.dyn(h);
    const dir = d.pt[1];
    const even = (d.u[3] % 2) == 0;
    _ = c.spawnLinear(g, e, pos, null, d.f[8], .{ .start = pos.add(dir.mul(c.radiusOf(g, e))).add(c.Vec2.init(-dir.y, dir.x).mul(if (even) @as(f32, 28.0) else -28.0)), .dir = dir, .speed = 2400, .range = K.r_r, .width = 45, .dtype = .physical, .pierce = false, .vfx_slot = 3, .vfx_variant = if (even) 0 else 1, .hit_style = def.abilities[3].style, .color = def.abilities[3].color, .size = 24 });
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    d.u[0] = 0;
    for ([_]usize{ 0, 2, 3, 6, 11 }) |idx| c.tickDown(&d.f[idx], c.dt);
    if (c.tickWindow(&d.f[1])) d.u[1] = 0;
    if (c.tickWindow(&d.f[4])) {
        for (d.ent[1..4]) |prev_e| clearWMarkBuff(g, e, prev_e);
        d.ent[1..4].* = @splat(.none);
    }
    const pos = c.posOf(g, e);
    const u = c.unit(g, e).?;
    const fire_tele = d.u[4] == 1;
    d.u[4] = 0;
    if (fire_tele and h.cast.slot == 0 and h.cast.t > 0) {
        const dir = c.dirTo(pos, h.cast.at);
        g.fx(pos, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = K.q_r, .width = K.q_hw, .dir = dir.angle(), .to = pos.add(dir.mul(K.q_r)), .team = u.team, .color = def.abilities[0].color });
    }
    if (!d.ent[0].isNone()) {
        if (c.pos(g, d.ent[0])) |pp| d.pt[0] = pp.p else {
            d.ent[0] = .none;
            detonateArdentBlaze(g, e, h, d.pt[0]);
        }
    }
    if (d.f[3] <= 0 and (if (c.buf(g, e)) |b| (b.has(.shield) or b.has(.regen) or b.has(.lunar) or b.has(.ember)) else false) and !c.nearestAlly(g, e, u.team, pos, 850, false).isNone()) {
        grantVigilance(h, 2);
        d.f[3] = 4.0;
    }
    if (d.f[2] <= 0) for (g.heroes[1 - u.team]) |fe| {
        if (g.aliveUnit(fe) == null or c.posOf(g, fe).dist(pos) > 1000) continue;
        if (c.buf(g, fe)) |eb| if (c.effect.blocksMove(eb) or eb.has(.slow)) {
            grantVigilance(h, 2);
            d.f[2] = 2.5;
            break;
        };
    };
    if (d.channel.active and d.channel.slot == 3) {
        if (c.atk(g, e)) |at| at.windup = 0;
        if (c.pos(g, e)) |p| p.face = d.pt[1].angle();
        d.f[7] += c.dt;
        while (d.f[7] >= d.f[9] and d.u[3] > 0) {
            d.f[7] -= d.f[9];
            d.u[3] -= 1;
            fireCullingShot(g, e, h);
        }
    }
}
pub fn onChannelEnd(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2, _: c.Entity) void {
    if (slot == 3) while (c.dyn(h).u[3] > 0) {
        c.dyn(h).u[3] -= 1;
        fireCullingShot(g, e, h);
    };
}
fn lucianRig(fx: f32) !c.Rig {
    var r = try c.Rig.init(.lucian);
    r.maxFoe();
    r.foeAt(fx, 7000);
    return r;
}
test "lucian Q piercing light and Lightslinger double shot reduce E cd" {
    var r = try lucianRig(6750);
    defer r.deinit();
    const hp0 = r.foeHp(r.foe);
    r.cast(2, r.myPos().add(.{ .x = -100, .y = 0 }));
    r.run(0.25);
    const h = c.hero(r.g, r.me).?;
    const e_cd0 = h.cd[2];
    r.cast(0, r.foePos());
    r.tick();
    var fq = r.g.w.query(&.{.fx});
    try c.std.testing.expect(e_cd0 > 5.0 and while (fq.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_rect and fr.get(.fx).width == K.q_hw) break true;
    } else false);
    r.run(0.35);
    try c.std.testing.expect(!r.hasFx(.beam) and r.foeHp(r.foe) < hp0 and h.kit.dyn.f[0] > 0);
    const hp1 = r.foeHp(r.foe);
    r.attack(r.foe);
    r.run(0.8);
    try c.std.testing.expect(r.foeHp(r.foe) < hp1 and h.cd[2] < e_cd0 - 1.5);
}
test "lucian W mark grants MS burst and R fires while moving" {
    var r = try lucianRig(6800);
    defer r.deinit();
    const p0 = r.myPos();
    const ms0 = c.st(r.g, r.me).?.ms;
    r.cast(1, r.foePos());
    r.run(0.6);
    try c.std.testing.expect(r.hasBuff(r.foe, .stats));
    r.attack(r.foe);
    r.run(0.5);
    try c.std.testing.expect(c.st(r.g, r.me).?.ms > ms0 and !r.hasBuff(r.foe, .stats));
    const hp_r = r.foeHp(r.foe);
    r.cast(3, r.foePos());
    r.run(0.22);
    var pq = r.g.w.query(&.{.proj});
    try c.std.testing.expect(while (pq.next()) |pr| {
        const pj = pr.get(.proj);
        if (pj.src.eql(r.me) and pj.vfx_slot == 3 and !pj.pierce) break true;
    } else false);
    r.g.command(r.me, .{ .move = p0.add(.{ .x = 0, .y = 300 }) });
    r.run(1.0);
    try c.std.testing.expect(r.myPos().y > p0.y + 50.0 and r.foeHp(r.foe) < hp_r);
}
