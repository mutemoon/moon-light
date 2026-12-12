const c = @import("common.zig");

const K = .{ .e_range = @as(f32, 550.0), .e_fuse = @as(f32, 4.0), .e_max = @as(u8, 4), .e_rad = @as(f32, 300.0), .r_rad = @as(f32, 200.0) };

pub const def: c.data.HeroDef = .{
    .name = "崔丝塔娜",
    .title = "麦林炮手",
    .role = "射手",
    .lore = "随等级不断延伸射程的约德尔火炮手，以高攻速引爆电荷炸弹并借火箭跳跃连续追击。",
    .passive = .{ "瞄准", "随英雄等级提升获得0–136额外攻击距离，同时延长E与R的施法距离。" },
    .base = .{ .hp = 640, .mp = 300, .hp_regen = 4.0, .mp_regen = 7.2, .ad = 60, .armor = 30, .mr = 28, .attack_speed = 0.656, .ms = 325, .range = 550 },
    .per = .{ .hp = 102, .mp = 32, .hp_regen = 0.55, .mp_regen = 0.45, .ad = 2.9, .armor = 4.5, .mr = 1.3, .as_pct = 0.015 },
    .projectile_speed = 2250,
    .visual_base = .aatrox,
    .resource = .mana,
    .skill_order = .{ 2, 0, 1 },
    .build = &.{ .dorans_blade, .berserkers, .infinity_edge, .bloodthirster, .trinity_force, .bastionbreaker },
    .abilities = .{
        .{ .name = "快速射击", .desc = "7秒内大幅提升65–125%攻击速度。", .kind = .self_buff, .style = .buff_haste, .cd = 20, .cd_per = 1, .mana = 30, .buff = .{ .as_pct = 0.65 }, .buff_per = .{ .as_pct = 0.15 }, .buff_dur = 7.0, .windup = 0, .recover = 0 },
        .{ .name = "火箭跳跃", .desc = "远距离跃向目标位置，落地造成魔法伤害与减速；参与击杀英雄或4层E引爆后立即刷新冷却。", .kind = .special, .style = .dash_strike, .cd = 22, .cd_per = 2, .mana = 50, .dmg = 95, .dmg_per = 50, .ap = 0.50, .dtype = .magic, .range = 900, .radius = 300, .speed = 1150, .cc = .slow, .cc_amt = 0.60, .cc_dur = 2.0, .windup = 0.25, .recover = 0.10 },
        .{ .name = "爆炸射击", .desc = "被动：击杀小兵或野怪时引发魔法爆炸。主动：安放炸弹，普攻与技能最多叠至4层引爆高额物理伤害（受暴击加成）。", .kind = .special, .style = .zone_phys, .cd = 16, .cd_per = 0.5, .mana = 50, .dmg = 70, .dmg_per = 20, .ad = 0.85, .ap = 0.50, .dtype = .physical, .range = 550, .radius = 300, .windup = 0.15, .recover = 0.05 },
        .{ .name = "毁灭射击", .desc = "轰出巨型魔法炮弹，造成高额魔法伤害并将目标及其附近敌人击退600–1000码。", .kind = .special, .style = .ult_burst, .cd = 100, .mana = 100, .dmg = 275, .dmg_per = 50, .ap = 1.0, .dtype = .magic, .range = 550, .radius = K.r_rad, .cc = .stun, .cc_amt = 0, .cc_dur = 0.40, .windup = 0.25, .recover = 0.10 },
    },
};

pub fn extraRange(h: *const c.comp.Hero) f32 {
    return c.effect.levelLerp(h.level, 0, 136);
}
fn castRange(h: *const c.comp.Hero) f32 {
    return K.e_range + extraRange(h);
}
fn killProj(g: *c.Game, ent: c.Entity) void {
    if (!ent.isNone() and g.w.get(ent, .proj) != null) g.w.kill(ent);
}
fn clearEBomb(d: *c.kits.DynState) void {
    d.ent[0] = .none;
    d.ent[3] = .none;
    d.u[2] = 0;
}
fn pickTarget(g: *c.Game, src: c.Entity, cursor: ?c.Vec2, max_range: f32, include_structures: bool) c.Entity {
    const u = c.unit(g, src) orelse return .none;
    const p = c.posOf(g, src);
    if (cursor) |cur| {
        var best: c.Entity = .none;
        var best_cd: f32 = 250.0;
        var q = g.w.query(&.{ .unit, .pos, .health });
        while (q.next()) |r| {
            const ep = r.get(.pos).p;
            if ((include_structures or !r.get(.unit).kind.structure()) and g.targetable(r.e, u.team) and !c.kits.realmIsolated(g, src, r.e) and ep.dist(p) - r.get(.unit).radius <= max_range and ep.dist(cur) < best_cd) {
                best_cd = ep.dist(cur);
                best = r.e;
            }
        }
        if (!best.isNone()) return best;
    }
    return c.effect.nearestTarget(g, src, u.team, p, max_range, .{ .include_structures = include_structures });
}
fn syncEBombBuff(g: *c.Game, src: c.Entity, tgt: c.Entity, stacks: ?u8, rem_t: f32) void {
    const b = c.buf(g, tgt) orelse return;
    if (stacks) |s| {
        const val: f32 = @floatFromInt(@min(s + 1, K.e_max));
        for (&b.list) |*bx| if (bx.kind == .stats and bx.src.eql(src)) {
            bx.* = .{ .kind = .stats, .value = val, .time = rem_t, .dur = K.e_fuse, .src = src };
            return;
        };
        b.add(.{ .kind = .stats, .value = val, .time = rem_t, .dur = K.e_fuse, .src = src });
        return;
    }
    var removed = false;
    for (&b.list) |*bx| if (bx.kind == .stats and bx.src.eql(src)) {
        bx.* = .{};
        removed = true;
    };
    if (removed) b.settle();
}
fn detonateE(g: *c.Game, src: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const tgt = d.ent[0];
    if (tgt.isNone()) return;
    const stacks = d.u[0];
    const rank = d.u[1];
    clearEBomb(d);
    d.f[0] = 0;
    d.u[0] = 0;
    syncEBombBuff(g, src, tgt, null, 0);
    const st = c.st(g, src).?.*;
    const center = c.posOf(g, tgt);
    const rad: f32 = if (if (c.unit(g, tgt)) |tu| tu.kind.structure() else false) 450.0 else K.e_rad;
    const dmg = (c.manaLinear(rank, 70.0, 20.0) + 0.85 * st.ad + 0.50 * st.ap) * (1.0 + 0.30 * @as(f32, @floatFromInt(stacks))) * (1.0 + 0.333 * st.crit);
    for (c.effect.queryCircle(g, src, (c.unit(g, src) orelse return).team, center, rad, .{ .include_structures = true }).slice()) |dst| g.hit(.{ .src = src, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true, .proc = true }, .style = .zone_phys });
    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = rad, .a = c.abilityOf(h, 2), .src = src, .variant = 0 } });
    if (stacks >= K.e_max) h.cd[1] = 0;
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    return if (slot == 2 or slot == 3) !pickTarget(g, e, cursor, castRange(h), slot == 2).isNone() else true;
}
pub fn onAbilityCast(_: *c.Game, _: c.Entity, h: *c.comp.Hero, slot: u8) void {
    if (slot == 0) c.dyn(h).f[1] = c.abilityOf(h, 0).buff_dur;
}
pub fn modifyBasicAttack(_: *c.Game, _: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    return if (c.dynConst(h).f[1] > 0) .{ .vfx_slot = 0, .vfx_variant = 0 } else .{};
}
fn stepProj(g: *c.Game, e: c.Entity, team: u8, proj_e: c.Entity, prev_p: *c.Vec2, rad: f32) u8 {
    if (proj_e.isNone() or g.w.get(proj_e, .proj) == null) return 2;
    const p_now = c.posOf(g, proj_e);
    if (g.fields.checkProjectile(team, prev_p.*, p_now, rad)) |hit| if (hit.kind == .block_proj or hit.kind == .intercept_first_proj) {
        g.emit(.{ .proj_interact = .{ .p = p_now, .src = e, .dst = hit.field_owner, .kind = if (hit.kind == .block_proj) .block else .intercept } });
        g.w.kill(proj_e);
        return 1;
    };
    prev_p.* = p_now;
    return 0;
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const u = c.unit(g, e) orelse return;
    c.tickDown(&d.f[1], c.dt);
    if (d.u[2] == 1) {
        const tgt = d.ent[0];
        if (tgt.isNone() or g.aliveUnit(tgt) == null) {
            killProj(g, d.ent[3]);
            clearEBomb(d);
        } else switch (stepProj(g, e, u.team, d.ent[3], &d.pt[2], 16.0)) {
            1 => clearEBomb(d),
            2 => {
                d.ent[3] = .none;
                d.u[2] = 2;
                d.f[0] = K.e_fuse;
                syncEBombBuff(g, e, tgt, d.u[0], K.e_fuse);
                g.emit(.{ .area = .{ .p = c.posOf(g, tgt), .dir = 0, .radius = 80.0, .a = c.abilityOf(h, 2), .src = e, .variant = 2 } });
            },
            else => {},
        }
    } else if (d.u[2] == 2 and !d.ent[0].isNone()) {
        d.f[0] -= c.dt;
        if (g.aliveUnit(d.ent[0]) == null or d.f[0] <= 0) detonateE(g, e, h);
    }
    if (!d.ent[1].isNone()) switch (stepProj(g, e, u.team, d.ent[1], &d.pt[1], 22.0)) {
        1 => d.ent[1..3].* = .{ .none, .none },
        2 => {
            const tgt = d.ent[2];
            d.ent[1..3].* = .{ .none, .none };
            if (!tgt.isNone() and g.aliveUnit(tgt) != null) {
                const tp = c.posOf(g, tgt);
                const org = d.pt[0];
                for (c.effect.queryCircle(g, e, u.team, tp, K.r_rad, .{}).slice()) |dst| {
                    g.hit(.{ .src = e, .dst = dst, .amount = d.f[2], .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_burst });
                    _ = c.applyCc(g, e, dst, .stun, d.f[4], 0);
                    c.displaceUnit(g, dst, org, d.f[3]);
                }
                g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(org, tp).angle(), .radius = K.r_rad, .a = c.abilityOf(h, 3), .src = e } });
            }
        },
        else => {},
    };
}
fn launchHoming(g: *c.Game, e: c.Entity, u: *const c.comp.Unit, p: c.Vec2, old_p: c.Entity, tgt: c.Entity, a: *const c.data.Ability, speed: f32, size: f32, slot: u8) struct { pe: c.Entity, start: c.Vec2 } {
    killProj(g, old_p);
    const sp = p.add(c.dirTo(p, c.posOf(g, tgt)).mul(u.radius));
    return .{ .pe = c.spawnHoming(g, e, tgt, a, 0, .{ .start = sp, .speed = speed, .dtype = .physical, .flags = .{}, .size = size, .no_collide = true, .vfx_slot = slot }), .start = sp };
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const u = c.unit(ctx.g, ctx.e) orelse return;
    const p = c.posOf(ctx.g, ctx.e);
    switch (ctx.slot) {
        1 => if (c.dashUnit(ctx.g, ctx.e, .{ .cursor = ctx.cursor, .range = ctx.spell.def.range, .speed = ctx.spell.def.speed, .slot = ctx.slot, .wall_mode = .cross_if_landable, .arc_h = 2.6 })) if (c.mov(ctx.g, ctx.e)) |mv| ctx.g.fx(p.add(mv.dash_vel.mul(mv.dash_t)), .{ .kind = .telegraph_ring, .dur = mv.dash_t, .radius = ctx.spell.def.radius, .team = u.team, .color = ctx.spell.def.color }),
        2 => {
            const tgt = pickTarget(ctx.g, ctx.e, ctx.cursor, castRange(ctx.h), true);
            if (tgt.isNone()) return;
            if (!d.ent[0].isNone() and d.u[2] == 2) {
                if (!d.ent[0].eql(tgt)) detonateE(ctx.g, ctx.e, ctx.h) else syncEBombBuff(ctx.g, ctx.e, tgt, null, 0);
            }
            const res = launchHoming(ctx.g, ctx.e, u, p, d.ent[3], tgt, ctx.spell.def, 2400.0, 32, 2);
            d.ent[0] = tgt;
            d.ent[3] = res.pe;
            d.pt[2] = res.start;
            d.u[0..3].* = .{ 0, ctx.spell.rank, 1 };
        },
        3 => {
            const tgt = pickTarget(ctx.g, ctx.e, ctx.cursor, castRange(ctx.h), false);
            if (tgt.isNone()) return;
            const res = launchHoming(ctx.g, ctx.e, u, p, d.ent[1], tgt, ctx.spell.def, 2100.0, 45, 3);
            d.ent[1..3].* = .{ res.pe, tgt };
            d.pt[0..2].* = .{ p, res.start };
            d.f[2..5].* = .{ ctx.dmg, c.manaLinear(ctx.spell.rank, 600.0, 200.0), c.manaLinear(ctx.spell.rank, 0.40, 0.15) };
        },
        else => {},
    }
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, _: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    const d = c.dyn(h);
    if (d.u[2] == 2 and !flags.proc and !d.ent[0].isNone() and dst.eql(d.ent[0]) and d.f[0] > 0) {
        d.u[0] +|= 1;
        if (d.u[0] >= K.e_max) detonateE(g, src, h) else {
            syncEBombBuff(g, src, dst, d.u[0], d.f[0]);
            g.emit(.{ .area = .{ .p = c.posOf(g, dst), .dir = 0, .radius = 85.0, .a = c.abilityOf(h, 2), .src = src, .variant = 3 } });
        }
    }
}
pub fn onKill(g: *c.Game, killer: c.Entity, kh: *c.comp.Hero, victim: c.Entity, victim_kind: c.data.UnitKind) void {
    if (kh.rank[2] == 0 or victim_kind == .hero or victim_kind.structure()) return;
    const dmg = c.manaLinear(kh.rank[2], 55.0, 25.0) + 0.25 * c.st(g, killer).?.ap;
    const vp = c.posOf(g, victim);
    for (c.effect.queryCircle(g, killer, (c.unit(g, killer) orelse return).team, vp, 250.0, .{ .exclude = victim }).slice()) |dst| g.hit(.{ .src = killer, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .zone_magic });
    g.emit(.{ .area = .{ .p = vp, .dir = 0, .radius = 250.0, .a = c.abilityOf(kh, 2), .src = killer, .variant = 1 } });
}
pub fn onHeroTakedown(g: *c.Game, killer: c.Entity, _: c.Entity) void {
    if (c.hero(g, killer)) |h| h.cd[1] = 0;
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    const cr = castRange(ctx.h);
    return switch (ctx.slot) {
        0 => c.aiSelf(ctx, cr + 100),
        1 => ctx.ehp.hp < ctx.ehp.max * 0.45 and my_hp.hp > my_hp.max * 0.55 and c.aiBand(ctx, ctx.st.range + 150, ctx.a.range, ctx.tp),
        2 => c.aiTarget(ctx, cr * 0.95),
        3 => (ctx.ehp.hp < ctx.ehp.max * 0.45 or my_hp.hp < my_hp.max * 0.35 or ctx.dist < 240) and c.aiTarget(ctx, cr * 0.95),
        else => false,
    };
}

test "tristana draw a bead range, rapid fire Q, rocket jump W reset, explosive charge E, buster shot R" {
    var r = try c.Rig.init(.tristana);
    defer r.deinit();
    const t = c.std.testing;
    r.maxFoe();
    r.foeAt(6950, 7000);
    const ph = c.hero(r.g, r.me).?;
    try t.expectApproxEqAbs(@as(f32, 136), extraRange(ph), 0.1);
    const as0 = c.st(r.g, r.me).?.as_pct;
    r.cast(0, .{ .x = 6400, .y = 7000 });
    r.tick();
    try t.expect(c.st(r.g, r.me).?.as_pct >= as0 + 1.24 and c.dynConst(ph).f[1] > 6.5 and modifyBasicAttack(r.g, r.me, ph, r.foe).vfx_slot == 0);
    ph.cd[1] = 10.0;
    const foe_hp0 = r.foeHp(r.foe);
    r.cast(2, .{ .x = 6950, .y = 7000 });
    r.run(0.22);
    try t.expectEqual(@as(u8, 1), c.dynConst(ph).u[2]);
    r.run(0.30);
    try t.expect(c.dynConst(ph).u[2] == 2 and r.hasBuff(r.foe, .stats));
    r.attack(r.foe);
    r.run(3.0);
    try t.expect(r.foeHp(r.foe) < foe_hp0 and ph.cd[1] == 0);
    const foe_hp1 = r.foeHp(r.foe);
    r.cast(1, r.foePos());
    r.run(0.40);
    var fq = r.g.w.query(&.{.fx});
    try t.expect(c.mov(r.g, r.me).?.dash_arc_h > 2.0 and while (fq.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == 300.0) break true;
    } else false);
    r.run(0.8);
    try t.expect(r.foeHp(r.foe) < foe_hp1);
    r.stop();
    const r0 = r.foePos();
    const foe_hp2 = r.foeHp(r.foe);
    r.cast(3, r0);
    r.run(0.8);
    try t.expect(r.foeHp(r.foe) < foe_hp2 and r.foePos().dist(r.myPos()) > r0.dist(r.myPos()) + 200);
}
