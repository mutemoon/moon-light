const c = @import("common.zig");

const K = .{ .w_ttl = @as(f32, 2.5), .w_r = @as(f32, 105.0), .w_spd = @as(f32, 1400.0), .r_win = @as(f32, 15.0) };
const q_return_ability: c.data.Ability = blk: {
    var ret = def.abilities[0];
    ret.dtype = .true_damage;
    break :blk ret;
};

pub const def: c.data.HeroDef = .{
    .name = "阿狸",
    .title = "九尾妖狐",
    .role = "法师",
    .lore = "游走于月林幽雾间的九尾灵狐，以妖火与魂魄摄人心神，在灵动穿梭中取敌性命。",
    .passive = .{ "灵魂掠夺", "击杀非建筑单位或技能命中敌人时积攒灵魂碎片，满9层自动消耗并治疗自身；参与击杀英雄触发强效灵魂治疗。" },
    .base = .{ .hp = 590, .mp = 418, .hp_regen = 2.5, .mp_regen = 8.0, .ad = 53, .armor = 21, .mr = 30, .attack_speed = 0.668, .ms = 330, .range = 550 },
    .per = .{ .hp = 96, .mp = 25, .hp_regen = 0.6, .mp_regen = 0.8, .ad = 3.0, .armor = 4.7, .mr = 1.3, .as_pct = 0.02 },
    .projectile_speed = 1750,
    .visual_base = .irelia,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .rabadons, .zhonyas, .void_staff },
    .abilities = .{
        .{ .name = "欺诈宝珠", .desc = "沿直线掷出宝珠造成魔法伤害，到达终点后折返造成真实伤害，并获得衰减移速加成。", .kind = .special, .style = .bolt_magic, .cd = 7, .mana = 55, .dmg = 35, .dmg_per = 25, .ap = 0.50, .dtype = .magic, .range = 900, .radius = 100, .speed = 1550, .pierce = true, .windup = 0.25, .recover = 0.05 },
        .{ .name = "狐火", .desc = "获得2秒衰减40%移速并召唤三团环绕妖火，自动追踪附近敌人（优先魅惑目标与英雄）。", .kind = .special, .style = .buff_haste, .cd = 9, .cd_per = 1, .mana = 30, .dmg = 40, .dmg_per = 20, .ap = 0.40, .dtype = .magic, .range = 550, .radius = 550, .windup = 0.05, .recover = 0.05 },
        .{ .name = "魅惑", .desc = "献出飞吻对命中的首个敌人造成魔法伤害并魅惑1.2–2.0秒，同时标记其承受自身额外20%伤害。", .kind = .special, .style = .ult_control, .cd = 12, .mana = 60, .dmg = 80, .dmg_per = 40, .ap = 0.85, .dtype = .magic, .range = 1000, .radius = 60, .speed = 1550, .cc = .charm, .cc_dur = 1.2, .cc_amt = 0.65, .windup = 0.25, .recover = 0.05 },
        .{ .name = "灵魄冲击", .desc = "向目标方向灵动突进并向至多3名可见敌人发射魂魄弹，15秒内可重施2次；参与击杀可延长窗口并补回1次充能。", .kind = .special, .style = .ult_burst, .cd = 140, .cd_per = 20, .mana = 100, .dmg = 75, .dmg_per = 50, .ap = 0.35, .dtype = .magic, .range = 500, .radius = 600, .speed = 1500, .windup = 0.05, .recover = 0.05 },
    },
};

fn spawnFoxOrb(g: *c.Game, e: c.Entity, a: *const c.data.Ability, angle: f32, dmg: f32) void {
    _ = c.spawnOrbit(g, e, a, dmg, .{ .angle = angle, .radius = K.w_r, .orbit_speed = 4.5, .ttl = K.w_ttl, .fly_speed = K.w_spd });
}
fn gainEssenceStack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, count: u16) void {
    const d = c.dyn(h);
    d.perm_u += count;
    if (d.perm_u < 9) return;
    d.perm_u -= 9;
    const st = c.st(g, e) orelse return;
    _ = c.healUnit(g, e, e, c.effect.levelLerp(h.level, 35.0, 102.06) + 0.20 * st.ap);
}
fn findFoxTarget(g: *c.Game, src: c.Entity, team: u8, center: c.Vec2, range: f32, charmed_only: bool) c.Entity {
    var best_charm: c.Entity = .none;
    var charm_d: f32 = range;
    var best: [2]c.Entity = @splat(.none);
    var bd: [2]f32 = @splat(range);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.aimable(r.e, team) or c.kits.realmIsolated(g, src, r.e)) continue;
        const dist = r.get(.pos).p.dist(center);
        if (dist > range) continue;
        if (c.buf(g, r.e)) |b| if (b.has(.charm) and dist <= charm_d) {
            charm_d = dist;
            best_charm = r.e;
        };
        const slot: usize = @intFromBool(tu.kind != .hero);
        if (!charmed_only and dist < bd[slot]) {
            bd[slot] = dist;
            best[slot] = r.e;
        }
    }
    return if (!best_charm.isNone() or charmed_only) best_charm else if (!best[0].isNone()) best[0] else best[1];
}
fn performSpiritDash(g: *c.Game, e: c.Entity, h: *c.comp.Hero, a: *const c.data.Ability, dmg: f32, cursor: c.Vec2) void {
    const d = c.dyn(h);
    _ = c.dashUnit(g, e, .{ .cursor = cursor, .range = a.range, .speed = 1500.0, .wall_mode = .cross_if_landable });
    const m = c.mov(g, e);
    if (m != null and m.?.dash_t > 0) {
        d.u[4] = 1;
        d.f[5] = dmg;
    } else {
        d.u[4] = 0;
        fireSpiritBolts(g, e, a, dmg);
    }
}
fn fireSpiritBolts(g: *c.Game, e: c.Entity, a: *const c.data.Ability, dmg: f32) void {
    const u = c.unit(g, e) orelse return;
    const p = c.posOf(g, e);
    g.emit(.{ .area = .{ .p = p, .dir = if (c.pos(g, e)) |pcomp| pcomp.face else 0, .radius = 140, .a = a, .src = e } });
    const Slot = struct { e: c.Entity = .none, d: f32 = c.std.math.floatMax(f32), hero: bool = false };
    var chosen: [3]Slot = @splat(.{});
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.aimable(r.e, u.team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const dist = r.get(.pos).p.dist(p);
        if (dist > a.radius + tu.radius) continue;
        const hf = tu.kind == .hero;
        for (0..3) |slot| {
            if (!(chosen[slot].e.isNone() or (hf and !chosen[slot].hero) or (hf == chosen[slot].hero and dist < chosen[slot].d))) continue;
            var j: usize = 2;
            while (j > slot) : (j -= 1) chosen[j] = chosen[j - 1];
            chosen[slot] = .{ .e = r.e, .d = dist, .hero = hf };
            break;
        }
    }
    for (chosen) |s| if (!s.e.isNone()) {
        _ = c.spawnHoming(g, e, s.e, a, dmg, .{ .speed = 1600.0 });
    };
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    const sp = c.spellbook.resolveSlot(h, slot);
    if (sp.free_mana) return 0;
    return if (sp.origin_slot == 0) c.manaLinear(sp.rank, 55.0, 10.0) else sp.def.mana;
}
pub fn canCastDuringDash(_: *const c.comp.Hero, slot: u8) bool {
    return slot == 1;
}
pub fn canCast(_: *c.Game, _: c.Entity, h: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    return !(slot == 3 and c.dynConst(h).recast.active());
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (c.tickWindow(&d.f[2])) d.ent[0] = .none;
    c.castTelegraph(g, e, h, 0, &d.u[3], .{});
    c.castTelegraph(g, e, h, 2, &d.u[3], .{});
    var pq = g.w.query(&.{ .proj, .pos });
    while (pq.next()) |pr| {
        const p = pr.get(.proj);
        if (!p.src.eql(e)) continue;
        const ab = p.ability orelse continue;
        if (p.mode == .boomerang_back and ab.dtype == .magic and c.std.mem.eql(u8, ab.name, def.abilities[0].name)) {
            p.ability = &q_return_ability;
            g.emit(.{ .area = .{ .p = pr.get(.pos).p, .dir = p.dir.angle(), .radius = ab.radius, .a = ab, .src = e } });
        } else if (p.mode == .orbit and p.orbit_ttl <= K.w_ttl - 0.25 and c.std.mem.eql(u8, ab.name, def.abilities[1].name)) {
            const tgt = findFoxTarget(g, e, c.teamOf(g, e), c.posOf(g, e), 725.0, false);
            if (!tgt.isNone()) {
                p.target = tgt;
                p.mode = .homing;
            }
        }
    }
    if (d.u[1] > 0 and c.tickWindow(&d.f[3])) {
        spawnFoxOrb(g, e, &c.data.hero(.ahri).abilities[1], @as(f32, @floatFromInt(3 - d.u[1])) * (2.0 * c.std.math.pi / 3.0), d.f[4]);
        d.u[1] -= 1;
        d.f[3] = if (d.u[1] > 0) 0.16 else 0;
    }
    if (d.u[4] != 0 and (c.mov(g, e) == null or c.mov(g, e).?.dash_t <= 0)) {
        d.u[4] = 0;
        fireSpiritBolts(g, e, &c.data.hero(.ahri).abilities[3], d.f[5]);
    }
    _ = c.recastStep(h, 3);
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    if (slot != 3) return false;
    const d = c.dyn(h);
    if (!d.recast.active() or h.cd[3] > 0) return false;
    const b = c.buf(g, e) orelse return false;
    if (c.effect.blocksCast(b) or c.effect.blocksDash(b)) return false;
    const sp = c.spellbook.resolveSlot(h, 3);
    const st = c.st(g, e).?.*;
    const dmg = c.spellbook.computeDamage(sp, st);
    const saved_cd = if (d.recast.full_cd > 0) d.recast.full_cd else sp.def.cooldown(sp.rank, st);
    const p = c.posOf(g, e);
    const face = c.dirTo(p, cursor).angle();
    if (c.pos(g, e)) |pcomp| pcomp.face = face;
    g.emit(.{ .cast = .{ .src = e, .slot = 3, .p = p, .dir = face, .a = sp.def } });
    g.emit(.{ .release = .{ .src = e, .slot = 3, .p = p, .dir = face, .a = sp.def } });
    performSpiritDash(g, e, h, sp.def, dmg, cursor);
    _ = d.recast.advance(K.r_win);
    h.cd[3] = if (d.recast.active()) 0.40 else saved_cd;
    h.cd_max[3] = saved_cd;
    return true;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const u = c.unit(ctx.g, ctx.e) orelse return;
    const d = c.dyn(ctx.h);
    const a = ctx.spell.def;
    switch (ctx.spell.origin_slot) {
        0 => {
            _ = c.spawnBoomerang(ctx.g, ctx.e, ctx.cursor, a, ctx.dmg, .{ .dtype = .magic, .return_dtype = .true_damage, .size = 44 });
            c.addMs(ctx.g, ctx.e, 0.25, 1.5, true);
        },
        1 => {
            while (d.u[1] > 0) : (d.u[1] -= 1) spawnFoxOrb(ctx.g, ctx.e, a, @as(f32, @floatFromInt(3 - d.u[1])) * (2.0 * c.std.math.pi / 3.0), d.f[4]);
            c.addMs(ctx.g, ctx.e, 0.40, 2.0, true);
            const p = c.posOf(ctx.g, ctx.e);
            const charmed = findFoxTarget(ctx.g, ctx.e, u.team, p, a.range, true);
            if (!charmed.isNone()) {
                _ = c.spawnHoming(ctx.g, ctx.e, charmed, a, ctx.dmg, .{ .start = p.add(c.Vec2.fromAngle(0).mul(K.w_r)), .speed = K.w_spd });
            } else spawnFoxOrb(ctx.g, ctx.e, a, 0, ctx.dmg);
            d.u[1] = 2;
            d.f[3..5].* = .{ 0.16, ctx.dmg * 0.40 };
        },
        2 => {
            d.u[2] = ctx.spell.rank;
            _ = c.fireBolt(ctx.g, ctx.e, ctx.cursor, a, ctx.dmg, a.speed, a.range, a.radius, false);
        },
        3 => {
            const full_cd = a.cooldown(ctx.spell.rank, ctx.stats);
            performSpiritDash(ctx.g, ctx.e, ctx.h, a, ctx.dmg, ctx.cursor);
            d.recast.arm(full_cd, K.r_win, 3);
            ctx.h.cd[3] = 0.40;
            ctx.h.cd_max[3] = full_cd;
        },
        else => {},
    }
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    if (!flags.ability or flags.proc or tu.kind.structure() or dealt <= 0) return;
    const d = c.dyn(h);
    gainEssenceStack(g, src, h, 1);
    if (c.buf(g, dst)) |db| for (&db.list) |*x| if (x.kind == .charm and x.src.eql(src) and !d.ent[0].eql(dst)) {
        const charm_dur = c.manaLinear(d.u[2], 1.2, 0.2);
        x.time = @max(x.time, charm_dur);
        _ = c.applyCc(g, src, dst, .slow, charm_dur, 0.65);
        d.ent[0] = dst;
        d.f[2] = 3.0;
        return;
    };
    if (d.f[2] > 0 and d.ent[0].eql(dst)) g.hit(.{ .src = src, .dst = dst, .amount = dealt * 0.20, .dtype = .magic, .flags = .{ .proc = true } });
}
pub fn onKill(g: *c.Game, killer: c.Entity, kh: *c.comp.Hero, _: c.Entity, victim_kind: c.data.UnitKind) void {
    if (!victim_kind.structure() and victim_kind != .hero) gainEssenceStack(g, killer, kh, 1);
}
pub fn onHeroTakedown(g: *c.Game, killer: c.Entity, _: c.Entity) void {
    const h = c.hero(g, killer) orelse return;
    const d = c.dyn(h);
    _ = c.healUnit(g, killer, killer, c.effect.levelLerp(h.level, 75.0, 175.59) + 0.30 * (c.st(g, killer) orelse return).ap);
    if (d.recast.active()) {
        d.recast.timer = @min(K.r_win, d.recast.timer + 10.0);
        if (d.recast.max_stages -| d.recast.stage < 3) d.recast.max_stages += 1;
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    return switch (ctx.slot) {
        2, 0 => c.aiCast(ctx, ctx.a.range * 0.92, ctx.tp.add(ctx.vel.mul(0.2))),
        1 => c.aiTarget(ctx, ctx.a.range),
        3 => if (c.dynConst(ctx.h).recast.active() or ctx.ehp.hp < ctx.ehp.max * 0.85 or (if (c.hp(ctx.g, ctx.e)) |mhp| mhp.hp < mhp.max * 0.85 else false)) c.aiTarget(ctx, ctx.a.range + 150) else false,
        else => false,
    };
}

test "ahri P Q W E R exercise" {
    var r = try c.Rig.init(.ahri);
    defer r.deinit();
    const expect = c.std.testing.expect;
    r.maxFoe();
    r.foeAt(6700, 7000);
    const h = c.hero(r.g, r.me).?;
    for ([_]struct { slot: u8, at: ?c.Vec2, sec: f32, charm: bool, recast: bool }{
        .{ .slot = 2, .at = null, .sec = 0.7, .charm = true, .recast = false },
        .{ .slot = 0, .at = null, .sec = 1.8, .charm = false, .recast = false },
        .{ .slot = 1, .at = null, .sec = 0.8, .charm = false, .recast = false },
        .{ .slot = 3, .at = .{ .x = 6600, .y = 7000 }, .sec = 0.7, .recast = true, .charm = false },
        .{ .slot = 3, .at = .{ .x = 6750, .y = 7000 }, .sec = 0.6, .recast = false, .charm = false },
    }) |step| {
        const prev = r.foeHp(r.foe);
        r.cast(step.slot, step.at orelse r.foePos());
        r.run(step.sec);
        try expect(r.foeHp(r.foe) < prev and (!step.charm or r.hasBuff(r.foe, .charm)) and (!step.recast or c.dynConst(h).recast.active()));
    }
    const my_hp = c.hp(r.g, r.me).?;
    my_hp.hp = my_hp.max * 0.5;
    c.dyn(h).perm_u = 8;
    gainEssenceStack(r.g, r.me, h, 1);
    const hp_before_td = my_hp.hp;
    onHeroTakedown(r.g, r.me, r.foe);
    try expect(hp_before_td > my_hp.max * 0.5 and my_hp.hp > hp_before_td and c.dynConst(h).recast.active());
}
