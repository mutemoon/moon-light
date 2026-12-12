const c = @import("common.zig");

const q_reveal_mark_val: f32 = 10.0;
const r_big_explode: f32 = 300.0;

pub const def: c.data.HeroDef = .{
    .name = "库奇",
    .title = "英勇投弹手",
    .role = "射手",
    .lore = "驾驭海克斯武装飞行器的神射手，擅长以燃烧弹幕与磷光炮火撕裂前排。",
    .passive = .{ "海克斯武装", "普攻额外造成 20% 攻击力的真实伤害，每次命中缩短 R 导弹充能冷却时间。" },
    .base = .{ .hp = 610, .mp = 350, .hp_regen = 1.1, .mp_regen = 1.5, .ad = 52, .armor = 28, .mr = 30, .attack_speed = 0.644, .ms = 325, .range = 550 },
    .per = .{ .hp = 103, .mp = 40, .hp_regen = 0.12, .mp_regen = 0.12, .ad = 2.5, .armor = 4.5, .mr = 1.3, .as_pct = 0.023 },
    .projectile_speed = 2000,
    .visual_base = .aatrox,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .trinity_force, .berserkers, .infinity_edge, .bloodthirster, .eclipse, .bastionbreaker },
    .abilities = .{
        .{ .name = "磷光炸弹", .desc = "向目标区域投掷炸弹，0.45 秒后爆炸造成魔法伤害并暴露命中敌人 6 秒。", .kind = .special, .style = .zone_magic, .cd = 9, .cd_per = 0.5, .mana = 60, .dmg = 60, .dmg_per = 45, .ap = 1.0, .dtype = .magic, .range = 825, .radius = 275, .delay = 0.45, .windup = 0.25, .recover = 0.1 },
        .{ .name = "瓦尔基里俯冲", .desc = "向目标方向冲锋并在路径上留下燃烧区域，持续造成魔法伤害。", .kind = .special, .style = .dash_strike, .cd = 20, .cd_per = 2, .mana = 80, .dmg = 30, .dmg_per = 15, .ap = 0.3, .dtype = .magic, .range = 600, .radius = 130, .speed = 1100, .windup = 0, .recover = 0.05 },
        .{ .name = "格林机枪", .desc = "持续朝面朝方向扫射 4 秒，每 0.25 秒造成物理与魔法混合伤害并削减敌方双抗。", .kind = .special, .style = .bolt_phys, .cd = 12, .cd_per = 0, .mana = 50, .dmg = 5, .dmg_per = 3.125, .dtype = .physical, .range = 690, .radius = 0.45, .windup = 0.1, .recover = 0.05 },
        .{ .name = "火箭轰击", .desc = "最多储存 7 发导弹，每第 3 发为超级导弹，造成双倍伤害且射程与爆炸范围更大。", .kind = .special, .style = .ult_burst, .cd = 2, .cd_per = 0, .mana = 35, .dmg = 90, .dmg_per = 80, .dtype = .magic, .range = 1300, .radius = 40, .speed = 2000, .explode = 150, .windup = 0.175, .recover = 0.05 },
    },
};

fn bonusAd(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return @max(0.0, st.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1))));
}

fn rRechargeTime(rank: u8) f32 {
    return 20.0 - 2.0 * @as(f32, @floatFromInt(@max(1, rank) - 1));
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return if (slot < 3) c.manaLinear(h.rank[slot], ([_]f32{ 60, 80, 50 })[slot], 5.0) else if (slot == 3) 35.0 else 0;
}

pub fn modifyBasicAttack(_: *c.comp.Hero) c.kit_api.BasicAttackMod {
    return .{ .true_frac = 0.20 };
}

pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (!flags.basic or flags.proc) return;
    if (!tu.kind.structure()) if (c.atk(g, src)) |at| if (at.proj_speed > 0) {
        const bonus_true = c.st(g, src).?.ad * 0.20;
        if (bonus_true > 0) g.hit(.{ .src = src, .dst = dst, .amount = bonus_true, .dtype = .true_damage, .flags = .{ .basic = true, .proc = true } });
    };
    const ch = &h.spell.charges[3];
    if (h.rank[3] > 0 and ch.max > 1 and ch.charges < ch.max) {
        ch.timer -= if (tu.kind == .hero) @as(f32, 4.0) else 2.0;
        while (ch.timer <= 0 and ch.charges < ch.max) {
            ch.charges += 1;
            ch.timer = if (ch.charges < ch.max) ch.timer + ch.recharge else 0;
        }
    }
}

fn applyRevealMark(g: *c.Game, src: c.Entity, dst: c.Entity, dur: f32) void {
    const b = c.buf(g, dst) orelse return;
    for (&b.list) |*x| if (x.kind == .stats and x.src.eql(src) and @abs(x.value - q_reveal_mark_val) < 0.02) {
        x.time = @max(x.time, dur);
        return;
    };
    b.add(.{ .kind = .stats, .value = q_reveal_mark_val, .time = dur, .src = src });
}

fn resolveQ(g: *c.Game, e: c.Entity, p: c.Vec2, dmg: f32) void {
    const a = &def.abilities[0];
    g.emit(.{ .area = .{ .p = p, .dir = 0, .radius = 275, .a = a, .src = e } });
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), p, 275, .{}).slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = a.style });
        if (c.unit(g, dst)) |du| du.reveal = @max(du.reveal, 6.0);
        applyRevealMark(g, e, dst, 6.0);
    }
}

fn stepWDash(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.f[4] <= 0) return;
    d.f[5] += c.dt;
    const prog = c.std.math.clamp(d.f[5] / d.f[4], 0.0, 1.0);
    const dir = d.pt[3].sub(d.pt[2]).angle();
    const fracs = [_]f32{ 0.18, 0.50, 0.82 };
    while (d.u[1] < fracs.len and prog >= fracs[d.u[1]]) {
        const zp = d.pt[2].lerp(d.pt[3], fracs[d.u[1]]);
        _ = c.spawnZone(g, e, zp, 130, 2.5, .{ .tick_interval = 0.5, .dmg = d.f[6], .slot = 1 });
        g.emit(.{ .area = .{ .p = zp, .dir = dir, .radius = 130, .a = &def.abilities[1], .src = e } });
        d.u[1] += 1;
    }
    if (prog >= 1.0 or !(if (c.mov(g, e)) |m| m.dash_t > 0 else false)) {
        d.f[4] = 0;
        d.f[5] = 0;
    }
}

fn stepBigOneVfx(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const proj_e = d.ent[1];
    if (proj_e.isNone()) return;
    if (g.w.get(proj_e, .proj) != null) {
        if (c.pos(g, proj_e)) |pp| d.pt[1] = pp.p;
        return;
    }
    const dir = d.f[7];
    var impact_p = d.pt[1].add(c.Vec2.fromAngle(dir).mul(2000.0 * c.dt));
    const team = c.teamOf(g, e);
    var best_d: f32 = c.std.math.floatMax(f32);
    var uq = g.w.query(&.{ .unit, .pos, .health });
    while (uq.next()) |ur| {
        const u = ur.get(.unit);
        if (u.kind.structure() or !g.targetable(ur.e, team) or ur.get(.health).last_hit < g.time - c.dt * 1.5) continue;
        const dp = ur.get(.pos).p;
        const dist = dp.dist(impact_p);
        if (dist <= r_big_explode + u.radius + 80.0 and dist < best_d) {
            best_d = dist;
            impact_p = dp;
        }
    }
    g.emit(.{ .area = .{ .p = impact_p, .dir = dir, .radius = r_big_explode, .a = &def.abilities[3], .src = e, .variant = 1 } });
    d.ent[1] = .none;
}

fn applyShred(g: *c.Game, src: c.Entity, dst: c.Entity, per_stack: f32) void {
    const b = c.buf(g, dst) orelse return;
    const max_shred = per_stack * 4.0;
    for (&b.list) |*x| if (x.kind == .stats and x.src.eql(src) and x.stats.armor < 0) {
        const next = @min(max_shred, -x.stats.armor + per_stack);
        x.stats.armor = -next;
        x.stats.mr = -next;
        x.time = 2.0;
        return;
    };
    b.add(.{ .kind = .stats, .stats = .{ .armor = -per_stack, .mr = -per_stack }, .time = 2.0, .src = src });
}

fn tickGatling(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const pos = c.pos(g, e) orelse return;
    const u = g.aliveUnit(e) orelse return;
    const st = c.st(g, e).?.*;
    const rk: f32 = @floatFromInt(@max(1, c.dyn(h).u[2]) - 1);
    const tick_dmg = 5.0 + 3.125 * rk + 0.15 * bonusAd(h, st);
    const shred = 3.0 + 0.5 * rk;
    const a = &def.abilities[2];
    const targets = c.effect.queryCone(g, e, u.team, pos.p, pos.face, a.range, 0.45, .{});
    g.emit(.{ .area = .{ .p = pos.p, .dir = pos.face, .radius = a.range, .a = a, .src = e } });
    for (targets.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = tick_dmg * 0.5, .dtype = .physical, .flags = .{ .ability = true }, .style = .bolt_phys });
        g.hit(.{ .src = e, .dst = dst, .amount = tick_dmg * 0.5, .dtype = .magic, .flags = .{ .ability = true }, .style = .bolt_magic });
        applyShred(g, e, dst, shred);
    }
}

pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (h.rank[3] > 0) {
        const recharge = rRechargeTime(h.rank[3]);
        if (h.spell.charges[3].max <= 1) c.spellbook.initCharges(h, 3, 7, recharge, 7) else h.spell.charges[3].recharge = recharge;
    }
    if (g.aliveUnit(e) == null) {
        @memset(d.f[2..6], 0);
        d.u[1] = 0;
        d.ent[1] = .none;
        return;
    }
    stepWDash(g, e, h);
    stepBigOneVfx(g, e, h);
    if (c.tickWindow(&d.f[0])) {
        resolveQ(g, e, d.pt[0], d.f[1]);
        d.f[1] = 0;
    }
    if (d.f[2] > 0) {
        d.f[2] -= c.dt;
        d.f[3] += c.dt;
        if (d.f[3] >= 0.25) {
            d.f[3] -= 0.25;
            tickGatling(g, e, h);
        }
        if (d.f[2] <= 0) @memset(d.f[2..4], 0);
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const rk: f32 = @floatFromInt(@max(1, ctx.spell.rank) - 1);
    const b_ad = bonusAd(h, ctx.stats);
    switch (ctx.slot) {
        0 => {
            if (d.f[0] > 0) resolveQ(g, e, d.pt[0], d.f[1]);
            const to = ctx.cursor.sub(pos);
            const target_p = pos.add(to.norm().mul(@min(to.len(), def.abilities[0].range)));
            d.pt[0] = target_p;
            d.f[0] = 0.45;
            d.f[1] = 60.0 + 45.0 * rk + 1.25 * b_ad + 1.0 * ctx.stats.ap;
            d.u[0] = @max(1, ctx.spell.rank);
            g.fx(target_p, .{ .kind = .telegraph_ring, .dur = 0.45, .radius = 275, .team = c.teamOf(g, e), .color = ctx.spell.def.color });
            const dist_p = target_p.dist(pos);
            if (dist_p > 15.0) _ = c.spawnLinear(g, e, target_p, ctx.spell.def, 0, .{ .start = pos, .speed = dist_p / 0.45, .range = dist_p, .width = 30, .size = 42, .blockable = false, .reflectable = false, .arc_h = 2.6, .no_collide = true });
        },
        1 => {
            if (!c.dashUnit(g, e, .{ .cursor = ctx.cursor, .range = 600, .speed = 1100, .wall_mode = .cross_if_landable })) return;
            const m = c.mov(g, e) orelse return;
            d.pt[2] = pos;
            d.pt[3] = pos.add(m.dash_vel.mul(m.dash_t));
            d.f[4] = @max(m.dash_t, c.dt);
            d.f[5] = 0;
            d.f[6] = 30.0 + 15.0 * rk + 0.40 * b_ad + 0.30 * ctx.stats.ap;
            d.u[1] = 0;
            stepWDash(g, e, h);
        },
        2 => {
            d.u[2] = @max(1, ctx.spell.rank);
            d.f[2] = 4.0;
            d.f[3] = 0;
            tickGatling(g, e, h);
        },
        3 => {
            if (h.spell.charges[3].max <= 1) c.spellbook.initCharges(h, 3, 7, rRechargeTime(@max(1, ctx.spell.rank)), 6);
            d.u[3] += 1;
            const is_big = d.u[3] >= 3;
            if (is_big) d.u[3] = 0;
            const base_dmg = 90.0 + 80.0 * rk + 0.85 * b_ad;
            const dir = c.dirTo(pos, ctx.cursor);
            const proj_e = c.spawnLinear(g, e, ctx.cursor, ctx.spell.def, base_dmg * (if (is_big) @as(f32, 2.0) else 1.0), .{ .dir = dir, .range = if (is_big) 1500.0 else 1300.0, .width = if (is_big) 55.0 else 40.0, .explode = if (is_big) r_big_explode else 150.0, .size = if (is_big) 56.0 else 40.0, .vfx_variant = if (is_big) 1 else 0 });
            if (is_big) {
                d.ent[1] = proj_e;
                d.pt[1] = pos.add(dir.mul(c.radiusOf(g, e)));
                d.f[7] = dir.angle();
            }
        },
        else => {},
    }
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        0 => c.aiLead(ctx, ctx.a.range * 0.92, 0.35),
        1 => if (my_hp.hp < my_hp.max * 0.35) ctx.cast(ctx.p.add(c.dirTo(ctx.tp, ctx.p).mul(ctx.a.range))) else if (ctx.dist > ctx.st.range + 120 and ctx.dist <= ctx.a.range + ctx.st.range * 0.7 and ctx.ehp.hp < ctx.ehp.max * 0.35 and my_hp.hp > my_hp.max * 0.6) ctx.cast(ctx.tp) else false,
        2 => c.aiTarget(ctx, ctx.a.range * 0.9),
        3 => c.aiLead(ctx, ctx.a.range * 0.95, 0.25),
        else => false,
    };
}

fn hasProj(r: *const c.Rig, arc: bool, vfx: u8) bool {
    var pq = r.g.w.query(&.{.proj});
    while (pq.next()) |pr| if (pr.get(.proj).src.eql(r.me) and (if (arc) pr.get(.proj).arc_h > 0 else pr.get(.proj).vfx_variant == vfx)) return true;
    return false;
}

test "corki kit: passive true damage, Q reveal, W ground zone, E shred, R 7 charges and Big One" {
    var r = try c.Rig.init(.corki);
    defer r.deinit();
    const expect = c.std.testing.expect;
    r.maxFoe();
    r.foeAt(6700, 7000);
    const hp0 = r.foeHp(r.foe);
    r.attack(r.foe);
    r.run(1.0);
    try expect(r.foeHp(r.foe) < hp0);
    r.cast(0, .{ .x = 6700, .y = 7000 });
    r.run(0.30);
    try expect(r.hasFx(.telegraph_ring) and hasProj(&r, true, 0));
    r.run(0.6);
    try expect(c.unit(r.g, r.foe).?.reveal > 0 and for (c.buf(r.g, r.foe).?.list) |bx| {
        if (bx.kind == .stats and bx.src.eql(r.me) and @abs(bx.value - q_reveal_mark_val) < 0.02) break true;
    } else false);
    const armor0 = c.st(r.g, r.foe).?.armor;
    r.cast(2, .{ .x = 6700, .y = 7000 });
    r.run(0.8);
    try expect(c.st(r.g, r.foe).?.armor < armor0);
    r.cast(1, .{ .x = 7300, .y = 7000 });
    r.run(0.7);
    var w_zones: u8 = 0;
    for (r.g.fields.list) |f| w_zones += @intFromBool(f.kind == .ground_zone and f.owner.eql(r.me) and f.slot == 1);
    try c.std.testing.expectEqual(@as(u8, 3), w_zones);
    const ph = c.hero(r.g, r.me).?;
    try c.std.testing.expectEqual(@as(u8, 7), ph.spell.charges[3].max);
    r.foeAt(7900, 7000);
    r.cast(3, .{ .x = 7900, .y = 7000 });
    r.run(2.1);
    try expect(ph.spell.charges[3].charges < 7);
    r.cast(3, .{ .x = 7900, .y = 7000 });
    r.run(2.1);
    r.cast(3, .{ .x = 7900, .y = 7000 });
    r.run(0.22);
    try expect(hasProj(&r, false, 1));
    r.run(0.6);
    try expect(ph.kit.dyn.ent[1].isNone());
}
