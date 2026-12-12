const c = @import("common.zig");

const K = .{ .q_r = @as(f32, 725.0), .q_w = @as(f32, 60.0), .w_rad = @as(f32, 275.0), .e_r = @as(f32, 1025.0), .e_w = @as(f32, 110.0), .r_r = @as(f32, 550.0), .r_min = @as(f32, 220.0), .r_max = @as(f32, 475.0), .thrall = @as(u8, 1) };

pub const def: c.data.HeroDef = .{
    .name = "丽桑卓",
    .title = "冰霜女巫",
    .role = "法师",
    .lore = "精于算计的弗雷尔卓德法师，将敌人在黑冰中封冻，并从阵亡敌人身上唤醒冰霜奴仆。",
    .passive = .{ "冰脉期许", "敌方英雄阵亡时会复活一个冰霜奴仆，追击附近敌人并在4秒内减速25%随后自爆造成魔法伤害。" },
    .base = .{ .hp = 620, .mp = 475, .hp_regen = 7.0, .mp_regen = 8.0, .ad = 55, .armor = 22, .mr = 30, .attack_speed = 0.656, .ms = 325, .range = 550 },
    .per = .{ .hp = 110, .mp = 30, .hp_regen = 0.55, .mp_regen = 0.4, .ad = 2.7, .armor = 4.9, .mr = 1.3, .as_pct = 0.015 },
    .projectile_speed = 1800,
    .visual_base = .riven,
    .resource = .mana,
    .abilities = .{
        .{ .name = "寒冰碎片", .desc = "掷出一支冰矛，在击中首个敌人时碎裂，造成魔法伤害并在较宽的后方锥形区域内施加减速。", .kind = .special, .style = .bolt_magic, .cd = 7, .cd_per = 1, .mana = 55, .dmg = 80, .dmg_per = 35, .ap = 0.75, .dtype = .magic, .range = 825, .radius = K.q_w, .speed = 2100.0, .cc = .slow, .cc_dur = 1.5, .cc_amt = 0.20, .windup = 0.25, .recover = 0.05 },
        .{ .name = "冰霜之环", .desc = "瞬间冰冻附近敌人，对其造成魔法伤害并施加禁锢效果。", .kind = .special, .style = .zone_magic, .cd = 10, .cd_per = 0.5, .mana = 40, .dmg = 70, .dmg_per = 35, .ap = 0.70, .dtype = .magic, .range = K.w_rad, .radius = K.w_rad, .recover = 0.05 },
        .{ .name = "冰川之径", .desc = "放出冰爪对路径上的敌人造成伤害；再次施放可直接闪烁至冰爪位置。", .kind = .special, .style = .dash_strike, .cd = 24, .cd_per = 3, .mana = 80, .dmg = 70, .dmg_per = 35, .ap = 0.60, .dtype = .magic, .range = K.e_r, .radius = K.e_w, .speed = 850.0, .windup = 0.25, .recover = 0.05 },
        .{ .name = "冰封陵墓", .desc = "对自己施放获得2.5秒凝滞并治疗已损失生命值；对敌人施放眩晕敌方英雄1.5秒。两者均会爆发出一道扩散的冰冻力场。", .kind = .special, .style = .ult_control, .cd = 120, .cd_per = 20, .mana = 100, .dmg = 150, .dmg_per = 100, .ap = 0.75, .dtype = .magic, .range = K.r_r, .radius = K.r_max, .windup = 0.25, .recover = 0.05 },
    },
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .sorc_shoes, .zhonyas, .rabadons, .liandrys, .void_staff },
};

fn markRHit(g: *c.Game, src: c.Entity, dst: c.Entity, r_id: u8) bool {
    const b = c.buf(g, dst) orelse return false;
    const tag_dur = -1.0 - @as(f32, @floatFromInt(r_id));
    for (&b.list) |*x| if (x.kind == .stats and x.src.eql(src) and x.dur <= -1.0) {
        if (x.dur == tag_dur) return false;
        x.dur = tag_dur;
        x.time = 2.5;
        return true;
    };
    b.add(.{ .kind = .stats, .value = 0, .time = 2.5, .dur = tag_dur, .src = src });
    return true;
}
fn pulseFreezeZone(g: *c.Game, e: c.Entity, h: *c.comp.Hero, radius: f32) void {
    const u = g.aliveUnit(e) orelse return;
    const d = c.dynConst(h);
    for (c.effect.queryCircle(g, e, u.team, d.pt[1], radius, .{}).slice()) |dst| {
        if (markRHit(g, e, dst, d.u[1])) g.hit(.{ .src = e, .dst = dst, .amount = d.f[5], .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
        _ = c.applyCc(g, e, dst, .slow, 0.5, d.f[6]);
    }
}
fn spawnVisualZone(g: *c.Game, owner: c.Entity, team: u8, p: c.Vec2, radius: f32, dur: f32, dir: f32, slot: u8) void {
    g.fields.clearSlot(g, owner, slot);
    if (g.fields.spawnGroundZone(owner, team, p, radius, dur, 0, 0, .magic)) |idx| {
        g.fields.list[idx].dir = dir;
        g.fields.list[idx].slot = slot;
    }
}
fn findEnemyUltTarget(g: *c.Game, e: c.Entity, team: u8, self_pos: c.Vec2, cursor: c.Vec2) c.Entity {
    var best: c.Entity = .none;
    var best_cursor_d: f32 = 220.0;
    for (g.heroes[1 - team]) |fe| {
        const fu = g.aliveUnit(fe) orelse continue;
        if (!g.targetable(fe, team) or c.kits.realmIsolated(g, e, fe)) continue;
        const fp = c.posOf(g, fe);
        if (fp.dist(self_pos) > K.r_r + fu.radius) continue;
        const cd = fp.dist(cursor);
        if (cd <= best_cursor_d) {
            best_cursor_d = cd;
            best = fe;
        }
    }
    if (best.isNone()) return .none;
    const self_d = self_pos.dist(cursor);
    return if (self_d <= 100.0 and self_d <= best_cursor_d) .none else best;
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return if (slot < 4) ([4]f32{ c.manaLinear(h.rank[0], 55.0, 5.0), 40.0, c.manaLinear(h.rank[2], 80.0, 5.0), 100.0 })[slot] else 0.0;
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    if (slot != 2 or !h.kit.dyn.recast.active()) return false;
    const b = c.buf(g, e) orelse return false;
    if (c.effect.blocksCast(b) or c.effect.blocksDash(b)) return false;
    const claw = h.kit.dyn.ent[1];
    const dest = c.kits.clampPos(g, e, g.nav.snap(if (c.pos(g, claw)) |cp| cp.p else h.kit.dyn.pt[0]));
    if (!claw.isNone()) g.w.kill(claw);
    g.fields.clearSlot(g, e, 2);
    h.kit.dyn.recast.reset();
    h.kit.dyn.ent[1] = .none;
    const ab = &c.data.hero(h.kind).abilities[2];
    if (c.pos(g, e)) |pos| {
        const old_p = pos.p;
        g.flash(old_p, e, .blink);
        pos.p = dest;
        pos.prev = dest;
        g.flash(dest, e, .blink);
        g.emit(.{ .area = .{ .p = old_p, .dir = pos.face, .radius = 135.0, .a = ab, .src = e, .variant = 1 } });
        g.emit(.{ .area = .{ .p = dest, .dir = pos.face, .radius = 175.0, .a = ab, .src = e, .variant = 2 } });
    }
    if (c.mov(g, e)) |m| c.movement.stop(m);
    if (c.ord(g, e)) |o| o.* = .{};
    return true;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const pos = c.posOf(ctx.g, ctx.e);
    const d = c.dyn(ctx.h);
    const a = ctx.spell.def;
    switch (ctx.slot) {
        0 => {
            const dir = c.dirTo(pos, ctx.cursor);
            d.ent[0] = c.fireBolt(ctx.g, ctx.e, ctx.cursor, a, ctx.dmg, 2100.0, K.q_r, K.q_w, true);
            d.u[0] = 1;
            d.f[0..4].* = .{ ctx.dmg, 0.20 + 0.04 * @as(f32, @floatFromInt(c.rankIdx(ctx.spell.rank, 5))), dir.x, dir.y };
        },
        1 => {
            _ = c.circleHit(ctx.g, ctx.e, pos, K.w_rad, a, ctx.dmg, .{ .kind = .root, .dur = 1.25 + 0.10 * @as(f32, @floatFromInt(c.rankIdx(ctx.spell.rank, 5))) }, .{});
            ctx.g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = K.w_rad, .a = a, .src = ctx.e } });
        },
        2 => {
            const u = ctx.g.aliveUnit(ctx.e);
            const dir = c.dirTo(pos, ctx.cursor);
            const end_p = pos.add(dir.mul(if (u) |uu| uu.radius else 0)).add(dir.mul(K.e_r));
            const claw = c.fireBolt(ctx.g, ctx.e, ctx.cursor, a, ctx.dmg, 850.0, K.e_r, K.e_w, true);
            d.ent[1] = claw;
            d.pt[0] = c.posOf(ctx.g, claw);
            d.recast.arm(0, 1.30, 2);
            spawnVisualZone(ctx.g, ctx.e, if (u) |uu| uu.team else 255, end_p, K.e_w, K.e_r / 850.0 + 0.15, dir.angle(), 2);
        },
        3 => {
            const u = ctx.g.aliveUnit(ctx.e) orelse return;
            const target = findEnemyUltTarget(ctx.g, ctx.e, u.team, pos, ctx.cursor);
            const r_id: u8 = if (d.u[1] == 0 or d.u[1] >= 200) 1 else d.u[1] + 1;
            const center = if (!target.isNone()) c.posOf(ctx.g, target) else pos;
            d.u[1] = r_id;
            d.f[4..7].* = .{ 2.0, ctx.dmg, 0.45 + 0.15 * @as(f32, @floatFromInt(c.rankIdx(ctx.spell.rank, 3))) };
            d.pt[1] = center;
            if (!target.isNone()) {
                _ = c.applyCc(ctx.g, ctx.e, target, .stun, 1.5, 0);
                if (markRHit(ctx.g, ctx.e, target, r_id)) ctx.g.hit(.{ .src = ctx.e, .dst = target, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
            } else {
                d.u[2] = 1;
                d.f[7] = 2.5;
                c.addBuff(ctx.g, ctx.e, .{ .kind = .stasis, .time = 2.5 });
                if (c.hp(ctx.g, ctx.e)) |hp| {
                    const base_heal = 90.0 + 50.0 * @as(f32, @floatFromInt(c.rankIdx(ctx.spell.rank, 3))) + 0.25 * ctx.stats.ap;
                    _ = c.healUnit(ctx.g, ctx.e, ctx.e, base_heal * (1.0 + c.std.math.clamp((hp.max - hp.hp) / @max(1.0, hp.max), 0.0, 1.0)));
                }
            }
            pulseFreezeZone(ctx.g, ctx.e, ctx.h, K.r_min);
            spawnVisualZone(ctx.g, ctx.e, u.team, center, K.r_min, 2.0, 0, 3);
            ctx.g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = K.r_max, .a = a, .src = ctx.e, .variant = if (target.isNone()) @as(u8, 1) else 2 } });
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (h.cast.slot < 4 and h.cast.t > 0) {
        if (d.u[3] == 0) {
            d.u[3] = 1;
            const pos = c.posOf(g, e);
            const u = g.aliveUnit(e);
            const team = if (u) |uu| uu.team else c.teamOf(g, e);
            const rad = if (u) |uu| uu.radius else 0;
            const dir = c.dirTo(pos, h.cast.at);
            const ab = &c.data.hero(h.kind).abilities[h.cast.slot];
            switch (h.cast.slot) {
                0 => {
                    const start = pos.add(dir.mul(rad));
                    g.fx(start, .{ .kind = .telegraph_rect, .dur = ab.windup, .radius = K.q_r, .width = K.q_w, .dir = dir.angle(), .to = start.add(dir.mul(K.q_r)), .team = team, .color = ab.color });
                },
                2 => {
                    const start = pos.add(dir.mul(rad));
                    g.fx(start, .{ .kind = .telegraph_rect, .dur = ab.windup, .radius = K.e_r, .width = K.e_w, .dir = dir.angle(), .to = start.add(dir.mul(K.e_r)), .team = team, .color = ab.color });
                },
                3 => {
                    const tgt = findEnemyUltTarget(g, e, team, pos, h.cast.at);
                    g.fx(if (!tgt.isNone()) c.posOf(g, tgt) else pos, .{ .kind = .telegraph_ring, .dur = ab.windup, .radius = K.r_max, .inner = K.r_min, .team = team, .color = ab.color });
                },
                else => {},
            }
        }
    } else d.u[3] = 0;
    if (d.u[0] == 1) {
        var done = true;
        if (g.w.get(d.ent[0], .proj)) |p| {
            if (p.nhits > 0 and !p.reflected) {
                const hit_pos = c.posOf(g, p.hits[0]);
                const dir_angle = c.Vec2.init(d.f[2], d.f[3]).angle();
                for (p.hits[0..p.nhits]) |ht| _ = c.applyCc(g, e, ht, .slow, 1.5, d.f[1]);
                for (c.effect.queryCone(g, e, c.teamOf(g, e), hit_pos, dir_angle, 300.0, 0.60, .{}).slice()) |dst| {
                    if (for (p.hits[0..p.nhits]) |ht| {
                        if (ht.eql(dst)) break true;
                    } else false) continue;
                    g.hit(.{ .src = e, .dst = dst, .amount = d.f[0], .dtype = .magic, .flags = .{ .ability = true }, .style = .bolt_magic });
                    _ = c.applyCc(g, e, dst, .slow, 1.5, d.f[1]);
                }
                g.emit(.{ .area = .{ .p = hit_pos, .dir = dir_angle, .radius = 300.0, .a = &c.data.hero(h.kind).abilities[0], .src = e } });
                g.w.kill(d.ent[0]);
            } else done = false;
        }
        if (done) {
            d.u[0] = 0;
            d.ent[0] = .none;
        }
    }
    if (d.recast.active()) {
        const claw = d.ent[1];
        if (c.pos(g, claw)) |cp| d.pt[0] = cp.p;
        const cp_opt = g.w.get(claw, .proj);
        if (cp_opt == null or cp_opt.?.reflected) d.recast.reset();
        if (!d.recast.active() or d.recast.tick(c.dt) != null) {
            d.ent[1] = .none;
            g.fields.clearSlot(g, e, 2);
        }
    } else if (h.cast.slot != 2) g.fields.clearSlot(g, e, 2);
    if (d.f[4] > 0) {
        const rad = K.r_min + (K.r_max - K.r_min) * c.std.math.clamp((2.0 - d.f[4]) / 0.6, 0.0, 1.0);
        pulseFreezeZone(g, e, h, rad);
        for (&g.fields.list) |*f| if (f.kind == .ground_zone and f.owner.eql(e) and f.slot == 3) {
            f.radius = rad;
        };
        c.tickDown(&d.f[4], c.dt);
    }
    if (d.f[7] > 0) {
        c.tickDown(&d.f[7], c.dt);
        if (d.f[7] <= 0 or !(if (c.buf(g, e)) |b| b.has(.stasis) else false)) {
            d.f[7] = 0;
            d.u[2] = 0;
        }
    }
    var sq = g.w.query(&.{ .summon, .unit, .pos });
    while (sq.next()) |sr| {
        const su = sr.get(.summon);
        const su_unit = sr.get(.unit);
        if (!su_unit.alive or !su.owner.eql(e) or su.tag != K.thrall) continue;
        for (c.effect.queryCircle(g, sr.e, su_unit.team, sr.get(.pos).p, 400.0, .{}).slice()) |dst| _ = c.applyCc(g, e, dst, .slow, 0.35, 0.25);
    }
}
pub fn onHeroTakedown(g: *c.Game, killer: c.Entity, victim: c.Entity) void {
    if (g.aliveUnit(killer) == null) return;
    const kh = c.hero(g, killer) orelse return;
    const ku = c.unit(g, killer) orelse return;
    const kst = c.st(g, killer) orelse return;
    const vp = c.posOf(g, victim);
    _ = c.summon.spawn(g, .{ .owner = killer, .team = ku.team, .kind = .pet, .p = vp, .hp = 500, .ad = 0, .ms = 350, .range = 100, .ttl = 4.0, .leash = 2500, .explode_dmg = c.effect.levelLerp(kh.level, 120.0, 580.0) + 0.50 * kst.ap, .explode_radius = 425.0, .explode_dtype = .magic, .untargetable = true, .tag = K.thrall });
    g.fx(vp, .{ .kind = .burst, .dur = 0.4, .radius = 180, .color = c.data.hero(kh.kind).color });
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    if (ctx.slot == 2 and ctx.h.kit.dyn.recast.active()) {
        const claw_p = ctx.h.kit.dyn.pt[0];
        return claw_p.dist(ctx.tp) < ctx.dist and claw_p.dist(ctx.tp) <= 350.0 and ctx.cast(ctx.tp);
    }
    if (ctx.slot == 3) {
        const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
        if (my_hp.hp < my_hp.max * 0.35 and ctx.dist <= 400.0) return ctx.cast(ctx.p);
        return ctx.dist <= K.r_r * 0.90 and ctx.ehp.hp < ctx.ehp.max * 0.90 and ctx.cast(ctx.tp);
    }
    return c.standardAiCombo(ctx);
}

const expect = c.std.testing.expect;
fn go(r: *c.Rig, s: u8, at: c.Vec2, sec: f32) void {
    r.cast(s, at);
    r.run(sec);
}
fn zoneRad(r: *const c.Rig, slot: u8) f32 {
    for (r.g.fields.list) |f| if (f.kind == .ground_zone and f.owner.eql(r.me) and f.slot == slot) return f.radius;
    return 0;
}
fn spawnFoe2(r: *c.Rig, x: f32, y: f32) c.Entity {
    const f2 = r.g.heroes[1][1];
    r.maxLevel(f2);
    r.g.teleport(f2, .{ .x = x, .y = y });
    r.tick();
    return f2;
}
test "lissandra Q shatter cone, W root, and E2 blink intercept" {
    var r = try c.Rig.init(.lissandra);
    defer r.deinit();
    r.maxFoe();
    r.foeAt(6700, 7000);
    const foe2 = spawnFoe2(&r, 6900, 7040);
    const hp1_0 = r.foeHp(r.foe);
    const hp2_0 = r.foeHp(foe2);
    r.cast(0, r.foePos());
    r.tick();
    try expect(r.hasFx(.telegraph_rect));
    r.run(0.55);
    try expect(r.foeHp(r.foe) < hp1_0 and r.foeHp(foe2) < hp2_0 and r.hasBuff(foe2, .slow));
    go(&r, 2, .{ .x = 7200, .y = 7000 }, 0.65);
    try expect(c.dynConst(c.hero(r.g, r.me).?).recast.active() and zoneRad(&r, 2) > 0);
    r.cast(2, .{ .x = 7200, .y = 7000 });
    r.tick();
    try expect(r.myPos().x > 6700.0 and zoneRad(&r, 2) == 0);
    r.g.teleport(r.foe, r.myPos().add(.{ .x = 150, .y = 0 }));
    r.tick();
    r.cast(1, r.myPos());
    r.tick();
    try expect(r.hasBuff(r.foe, .root));
}
test "lissandra R self-stasis heal, enemy stun, and P frozen thrall takedown" {
    var r = try c.Rig.init(.lissandra);
    defer r.deinit();
    r.maxFoe();
    r.foeAt(6700, 7000);
    const php = c.hp(r.g, r.me).?;
    php.hp = php.max * 0.4;
    const hp_before = php.hp;
    r.cast(3, r.myPos());
    r.tick();
    var fq = r.g.w.query(&.{.fx});
    try expect(while (fq.next()) |row| {
        if (row.get(.fx).kind == .telegraph_ring and row.get(.fx).inner == K.r_min) break true;
    } else false);
    r.run(0.35);
    try expect(r.hasBuff(r.me, .stasis) and c.kits.untargetable(r.g, r.me) and c.dynConst(c.hero(r.g, r.me).?).u[2] == 1 and php.hp > hp_before);
    r.run(0.45);
    try expect(zoneRad(&r, 3) > K.r_min + 50.0);
    r.run(2.05);
    try expect(!c.kits.untargetable(r.g, r.me) and c.dynConst(c.hero(r.g, r.me).?).u[2] == 0);
    const h = c.hero(r.g, r.me).?;
    h.cd[3] = 0;
    h.mp = 400;
    const foe_hp0 = r.foeHp(r.foe);
    go(&r, 3, r.foePos(), 0.4);
    try expect(r.hasBuff(r.foe, .stun) and r.foeHp(r.foe) < foe_hp0);
    const foe2 = spawnFoe2(&r, 6750, 7000);
    const foe2_hp0 = r.foeHp(foe2);
    r.g.hit(.{ .src = r.me, .dst = r.foe, .amount = 99999, .dtype = .true_damage });
    r.tick();
    try expect(c.summon.countOwned(r.g, r.me, K.thrall) == 1);
    r.run(0.5);
    try expect(r.hasBuff(foe2, .slow));
    r.run(3.8);
    try expect(c.summon.countOwned(r.g, r.me, K.thrall) == 0 and r.foeHp(foe2) < foe2_hp0);
}
