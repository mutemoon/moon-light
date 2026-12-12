const c = @import("common.zig");
pub const def: c.data.HeroDef = .{
    .name = "古拉加斯",
    .title = "酒桶",
    .role = "魔法 · 战士/坦克",
    .lore = "醉里乾坤大，一桶定风波；狂饮之后，撞碎千军阵。",
    .passive = .{ "欢乐时光", "施放技能后回复 5.5% 最大生命值（有内置冷却）" },
    .base = .{ .hp = 640, .mp = 400, .hp_regen = 1.7, .mp_regen = 1.7, .ad = 64, .armor = 38, .mr = 32, .attack_speed = 0.675, .ms = 340, .range = 145 },
    .per = .{ .hp = 115, .mp = 47, .hp_regen = 0.17, .mp_regen = 0.16, .ad = 3.5, .armor = 4.8, .mr = 2.05, .as_pct = 0.0205 },
    .projectile_speed = 0,
    .visual_base = .sett,
    .resource = .mana,
    .abilities = .{
        .{ .name = "滚动酒桶", .desc = "投掷酒桶至目标点，可再次激活引爆并减速 40-60%；发酵越久伤害越高", .kind = .special, .style = .zone_magic, .cd = 10, .cd_per = 1, .mana = 80, .dmg = 80, .dmg_per = 40, .ap = 0.80, .dtype = .magic, .range = 850, .radius = 250, .speed = 1000, .windup = 0.15, .recover = 0.10, .cc = .slow, .cc_amt = 0.40, .cc_dur = 2.0 },
        .{ .name = "醉酒狂暴", .desc = "引导 0.75 秒期间获得伤害减免，完成后强化下次普攻附带目标最大生命魔法伤害", .kind = .special, .style = .buff_shield, .cd = 5, .cd_per = 0, .mana = 30, .dmg = 20, .dmg_per = 30, .ap = 0.70, .dtype = .magic, .windup = 0, .recover = 0, .buff_dur = 2.5 },
        .{ .name = "肉弹冲击", .desc = "向前冲撞，命中首个敌人时停下并击飞眩晕周围敌人 1 秒，返还部分冷却", .kind = .special, .style = .dash_strike, .cd = 14, .cd_per = 0.5, .mana = 50, .dmg = 80, .dmg_per = 45, .ap = 0.60, .dtype = .magic, .range = 600, .radius = 180, .speed = 1150, .windup = 0, .recover = 0.15, .cc = .stun, .cc_amt = 1, .cc_dur = 1.0 },
        .{ .name = "爆炸酒桶", .desc = "掷出巨型爆炸酒桶，对范围敌人造成高额魔法伤害并击退 900 距离", .kind = .special, .style = .ult_control, .cd = 100, .cd_per = 15, .mana = 100, .dmg = 200, .dmg_per = 100, .ap = 0.80, .dtype = .magic, .range = 1000, .radius = 350, .speed = 1800, .windup = 0.25, .recover = 0.15, .push = 900 },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .boots, .riftmaker, .sorc_shoes, .zhonyas, .rabadons, .void_staff, .spirit_visage },
};

fn killSlotProj(g: *c.Game, ent: *c.Entity) void {
    if (!ent.isNone() and g.w.get(ent.*, .proj) != null) g.w.kill(ent.*);
    ent.* = .none;
}
fn clearTelegraphRing(g: *c.Game, team: u8, at: c.Vec2, radius: f32) void {
    var fq = g.w.query(&.{ .fx, .pos });
    while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).team == team and fr.get(.fx).radius == radius and fr.get(.pos).p.dist(at) < 5.0) g.w.kill(fr.e);
}
fn resetUlt(g: *c.Game, d: *c.kits.DynState, team: u8) void {
    killSlotProj(g, &d.ent[1]);
    clearTelegraphRing(g, team, d.pt[1], def.abilities[3].radius);
    d.u[6] = 0;
    d.f[8..10].* = .{ 0, 0 };
}
fn slamCircle(g: *c.Game, e: c.Entity, center: c.Vec2, a: *const c.data.Ability, dmg: f32, push: f32, stun_dur: f32, knock_dur: f32) void {
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), center, a.radius, .{}).slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = a.style });
        c.kits.displace(g, dst, center, push);
        if (stun_dur > 0) _ = c.applyCc(g, e, dst, .stun, stun_dur, 1.0);
        _ = c.applyCc(g, e, dst, .knockup, knock_dur, 0);
    }
}
fn armBarrel(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const p = d.pt[0];
    d.ent[0] = .none;
    d.u[0] = 2;
    d.f[1] = 4.0;
    d.f[2] = 0;
    if ((d.u[7] & 1) != 0) return detonateBarrel(g, e, h);
    const a = &def.abilities[0];
    g.fields.clearSlot(g, e, 0);
    _ = c.spawnZone(g, e, p, a.radius, 4.0, .{ .slot = 0 });
    g.fx(p, .{ .kind = .telegraph_ring, .dur = 2.0, .radius = a.radius, .team = c.teamOf(g, e), .color = a.color });
}
fn detonateBarrel(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[0] == 0) return;
    const p = d.pt[0];
    const base_dmg = d.f[3];
    const ferment = c.std.math.clamp(d.f[2] / 2.0, 0.0, 1.0);
    const rank = d.u[1];
    killSlotProj(g, &d.ent[0]);
    d.u[0] = 0;
    d.u[7] = 0;
    d.f[1..4].* = .{ 0, 0, 0 };
    const a = &def.abilities[0];
    g.fields.clearSlot(g, e, 0);
    clearTelegraphRing(g, c.teamOf(g, e), p, a.radius);
    const mult = 1.0 + 0.50 * ferment;
    const slow = @min(0.80, ([5]f32{ 0.40, 0.45, 0.50, 0.55, 0.60 })[c.rankIdx(rank, 5)] * mult);
    _ = c.circleHit(g, e, p, a.radius, a, base_dmg * mult, .{ .kind = .slow, .dur = 2.0, .amt = slow }, .{});
    g.emit(.{ .area = .{ .p = p, .dir = 0, .radius = a.radius, .a = a, .src = e, .variant = 0 } });
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    c.tickDown(&d.f[0], c.dt);
    if (d.u[0] == 1) {
        const proj_alive = !d.ent[0].isNone() and g.w.get(d.ent[0], .proj) != null;
        d.f[1] -= c.dt;
        if (!proj_alive and d.f[1] > c.dt * 2.0) {
            d.u[0] = 0;
            d.u[7] = 0;
            d.f[1] = 0;
            d.ent[0] = .none;
        } else if (d.f[1] <= 0 or !proj_alive) {
            killSlotProj(g, &d.ent[0]);
            armBarrel(g, e, h);
        }
    } else if (d.u[0] == 2) {
        d.f[1] -= c.dt;
        d.f[2] = @min(2.0, d.f[2] + c.dt);
        if ((d.u[7] & 2) == 0 and d.f[2] >= 2.0) {
            d.u[7] |= 2;
            g.emit(.{ .area = .{ .p = d.pt[0], .dir = 0, .radius = def.abilities[0].radius, .a = &def.abilities[0], .src = e, .variant = 1 } });
        }
        if (d.f[1] <= 0) detonateBarrel(g, e, h);
    }
    if (c.tickWindow(&d.f[4])) d.f[5] = 0;
    if (c.tickWindow(&d.f[6])) d.u[2] = 0;
    if (d.u[4] == 1) {
        const p = c.posOf(g, e);
        if (c.effect.queryCircle(g, e, c.teamOf(g, e), p, 85.0, .{}).len > 0) {
            if (c.mov(g, e)) |m| {
                c.movement.stop(m);
                m.dash_t = 0;
                m.dash_slot = 255;
            }
            const a = &def.abilities[2];
            slamCircle(g, e, p, a, d.f[7], 90.0, a.cc_dur, 0.35);
            h.cd[2] = @max(0.0, h.cd[2] - 3.0);
            g.emit(.{ .area = .{ .p = p, .dir = if (c.pos(g, e)) |ps| ps.face else 0, .radius = a.radius, .a = a, .src = e } });
            d.u[4] = 0;
        } else if (c.mov(g, e) == null or c.mov(g, e).?.dash_t <= 0) d.u[4] = 0;
    }
    if (d.u[6] == 1) {
        const proj_alive = !d.ent[1].isNone() and g.w.get(d.ent[1], .proj) != null;
        d.f[8] -= c.dt;
        if (!d.ent[1].isNone() and !proj_alive and d.f[8] > c.dt * 2.0) resetUlt(g, d, c.teamOf(g, e)) else if (d.f[8] <= 0) {
            const land = d.pt[1];
            const dmg = d.f[9];
            const a = &def.abilities[3];
            resetUlt(g, d, c.teamOf(g, e));
            slamCircle(g, e, land, a, dmg, a.push, 0, 0.45);
            g.emit(.{ .area = .{ .p = land, .dir = 0, .radius = a.radius, .a = a, .src = e, .push = a.push } });
        }
    }
}
pub fn onAbilityCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: u8) void {
    const d = c.dyn(h);
    if (d.f[0] > 0) return;
    const hp = c.hp(g, e) orelse return;
    _ = c.healUnit(g, e, e, hp.max * 0.055);
    d.f[0] = 8.0;
}
pub fn canCastDuringDash(h: *const c.comp.Hero, slot: u8) bool {
    return slot == 0 and c.dynConst(h).u[0] != 0;
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    if (slot != 0) return false;
    const active = c.dynConst(h).u[0];
    if (active == 0) return false;
    if (c.buf(g, e)) |b| if (c.effect.blocksCast(b)) return false;
    if (active == 2) detonateBarrel(g, e, h) else if (active == 1) c.dyn(h).u[7] |= 1;
    return true;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const p = c.posOf(ctx.g, ctx.e);
    switch (ctx.spell.origin_slot) {
        0 => {
            if (d.u[0] != 0) detonateBarrel(ctx.g, ctx.e, ctx.h);
            const dist = @min(ctx.cursor.sub(p).len(), ctx.spell.def.range);
            const dir = c.dirTo(p, ctx.cursor);
            d.pt[0] = p.add(dir.mul(dist));
            d.f[3] = ctx.dmg;
            d.u[1] = ctx.spell.rank;
            d.u[7] = 0;
            if (dist > 10.0) {
                d.ent[0] = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, 0, .{ .start = p, .dir = dir, .range = dist, .width = 65.0, .dtype = .magic, .size = 55, .reflectable = false, .arc_h = 0.35, .no_collide = true });
                d.u[0] = 1;
                d.f[1] = dist / ctx.spell.def.speed;
            } else armBarrel(ctx.g, ctx.e, ctx.h);
        },
        1 => {
            d.f[4] = 2.5;
            d.f[5] = @min(0.75, ([5]f32{ 0.10, 0.12, 0.14, 0.16, 0.18 })[c.rankIdx(ctx.spell.rank, 5)] + 0.0004 * ctx.stats.ap);
            d.u[3] = ctx.spell.rank;
            c.startChannel(ctx.h, ctx.slot, 0.75, ctx.cursor, .none, true);
        },
        2 => if (c.dashUnit(ctx.g, ctx.e, .{ .cursor = ctx.cursor, .range = ctx.spell.def.range, .speed = ctx.spell.def.speed, .wall_mode = .cross_if_landable })) {
            d.u[4] = 1;
            d.f[7] = ctx.dmg;
            d.u[5] = ctx.spell.rank;
        },
        3 => {
            const dist = @min(ctx.cursor.sub(p).len(), ctx.spell.def.range);
            const dir = c.dirTo(p, ctx.cursor);
            const land = p.add(dir.mul(dist));
            const flight_t = c.std.math.clamp(dist / 1200.0, 0.35, 0.55);
            const team = c.teamOf(ctx.g, ctx.e);
            if (c.pos(ctx.g, ctx.e)) |ps| ps.face = dir.angle();
            resetUlt(ctx.g, d, team);
            d.pt[1] = land;
            d.f[8..10].* = .{ flight_t, ctx.dmg };
            d.u[6] = 1;
            ctx.g.fx(land, .{ .kind = .telegraph_ring, .dur = flight_t, .radius = ctx.spell.def.radius, .team = team, .color = ctx.spell.def.color });
            d.ent[1] = if (dist >= 15.0) c.spawnLinear(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, 0, .{ .start = p, .dir = dir, .speed = dist / flight_t, .range = dist, .width = 80.0, .dtype = .magic, .push = 0, .size = 75, .reflectable = false, .arc_h = 3.8, .no_collide = true }) else .none;
        },
        else => {},
    }
}
pub fn onChannelEnd(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2, _: c.Entity) void {
    if (slot != 1) return;
    const d = c.dyn(h);
    d.u[2] = 1;
    d.f[6] = 5.0;
    g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = if (c.pos(g, e)) |ps| ps.face else 0, .radius = 120.0, .a = &def.abilities[1], .src = e, .variant = 1 } });
}
pub fn damageMult(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero, dtype: c.data.DamageType) f32 {
    return if (dtype != .true_damage and c.dynConst(h).f[4] > 0) @max(0.25, 1.0 - c.dynConst(h).f[5]) else 1.0;
}
pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return c.dynConst(h).u[2] == 1 and c.dynConst(h).f[6] > 0;
}
fn wBonusDamage(ap: f32, rank: u8, max_hp: f32, wild: bool) f32 {
    return ([5]f32{ 20, 50, 80, 110, 140 })[c.rankIdx(rank, 5)] + 0.70 * ap + @min(if (wild) @as(f32, 300.0) else @as(f32, 1e9), max_hp * 0.07);
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    const d = c.dynConst(h);
    if (d.u[2] == 0 or d.f[6] <= 0) return .{};
    const thp = c.hp(g, target) orelse return .{};
    const tu = c.unit(g, target) orelse return .{};
    return .{ .magic_bonus = wBonusDamage(c.statsOf(g, e).ap, d.u[3], thp.max, tu.kind.wild()), .hit_style = .buff_shield };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const d = c.dyn(c.hero(g, e) orelse return);
    if (d.u[2] == 0 or d.f[6] <= 0) return;
    d.u[2] = 0;
    d.f[6] = 0;
    const ap = c.statsOf(g, e).ap;
    const tpos = c.posOf(g, target);
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), tpos, 250.0, .{ .exclude = target }).slice()) |o| {
        const ohp = c.hp(g, o) orelse continue;
        const ou = c.unit(g, o) orelse continue;
        g.hit(.{ .src = e, .dst = o, .amount = wBonusDamage(ap, d.u[3], ohp.max, ou.kind.wild()), .dtype = .magic, .flags = .{ .proc = true }, .style = .buff_shield });
    }
    g.emit(.{ .area = .{ .p = tpos, .dir = c.dirTo(c.posOf(g, e), tpos).angle(), .radius = 250.0, .a = &def.abilities[1], .src = e, .variant = 0 } });
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const d = c.dynConst(ctx.h);
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        0 => if (d.u[0] == 2) (if (ctx.tp.dist(d.pt[0]) <= ctx.a.radius * 0.9 or (d.f[1] < 0.25 and ctx.tp.dist(d.pt[0]) <= ctx.a.radius + 60)) ctx.cast(d.pt[0]) else false) else if (d.u[0] == 1) false else c.aiLead(ctx, ctx.a.range * 0.9, 0.25),
        1 => if (ctx.dist <= 450 and d.u[2] == 0 and !d.channel.active) ctx.cast(ctx.p) else false,
        2 => c.aiLead(ctx, ctx.a.range * 0.95, 0.1),
        3 => if (ctx.dist <= ctx.a.range * 0.92 and (ctx.ehp.hp < ctx.ehp.max * 0.70 or my_hp.hp < my_hp.max * 0.55)) ctx.cast(if (my_hp.hp < my_hp.max * 0.35) ctx.tp.sub(c.dirTo(ctx.p, ctx.tp).mul(120)) else ctx.tp.add(c.dirTo(ctx.p, ctx.tp).mul(120))) else false,
        else => false,
    };
}
fn go(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}
fn hasRing(r: *const c.Rig, rad: f32) bool {
    var fq = r.g.w.query(&.{.fx});
    while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == rad) return true;
    return false;
}
fn prepFoe(r: *c.Rig, fhp: *c.comp.Health, dx: f32) f32 {
    r.foeAt(r.myPos().x + dx, r.myPos().y);
    fhp.hp = fhp.max;
    r.fullMp();
    return fhp.hp;
}

test "gragas P Q W E R" {
    const expect = c.std.testing.expect;
    var r = try c.Rig.init(.gragas);
    defer r.deinit();
    r.maxFoe();
    const h = c.hero(r.g, r.me).?;
    const php = c.hp(r.g, r.me).?;
    const fhp = c.hp(r.g, r.foe).?;
    const hp_q = prepFoe(&r, fhp, 400);
    r.run(0.05);
    php.hp = php.max * 0.5;
    const before = php.hp;
    go(&r, 1, r.myPos(), 0.05);
    const after_first = php.hp;
    php.hp = php.max * 0.5;
    r.run(0.85);
    go(&r, 0, r.foePos(), 0.05);
    try expect(after_first > before + php.max * 0.045 and php.hp < php.max * 0.5 + php.max * 0.02);
    r.run(0.25);
    try expect(c.dynConst(h).u[0] == 1);
    r.run(0.35);
    try expect(c.dynConst(h).u[0] == 2 and hasRing(&r, def.abilities[0].radius) and for (r.g.fields.list) |fl| {
        if (fl.kind == .ground_zone and fl.owner.eql(r.me) and fl.slot == 0) break true;
    } else false);
    r.run(1.2);
    go(&r, 0, r.foePos(), 0.05);
    try expect(c.dynConst(h).u[0] == 0 and fhp.hp < hp_q - 150.0 and r.hasBuff(r.foe, .slow));
    r.run(3.0);
    const hp_w = prepFoe(&r, fhp, 120);
    go(&r, 1, r.myPos(), 0.05);
    try expect(damageMult(r.g, r.me, h, .magic) < 0.85);
    r.run(0.80);
    try expect(empoweredAttack(h));
    r.attack(r.foe);
    r.run(0.45);
    r.stop();
    r.run(0.05);
    try expect(!empoweredAttack(h) and fhp.hp < hp_w - 120.0);
    const hp_e = prepFoe(&r, fhp, 320);
    go(&r, 2, r.foePos().add(.{ .x = 200, .y = 0 }), 0.45);
    try expect(fhp.hp < hp_e - 100.0 and r.hasBuff(r.foe, .stun) and r.hasBuff(r.foe, .knockup));
    const hp_r = prepFoe(&r, fhp, 350);
    const foe_pos = r.foePos();
    go(&r, 3, foe_pos.add(.{ .x = -60, .y = 0 }), 0.35);
    try expect(hasRing(&r, def.abilities[3].radius) and blk: {
        var pq = r.g.w.query(&.{.proj});
        while (pq.next()) |pr| if (pr.get(.proj).src.eql(r.me) and pr.get(.proj).arc_h > 2.0) break :blk true;
        break :blk false;
    });
    r.run(0.75);
    try expect(fhp.hp < hp_r - 150.0 and r.foePos().dist(foe_pos) > 300.0);
}
