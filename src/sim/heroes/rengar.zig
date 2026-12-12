const c = @import("common.zig");

const K = .{ .max_f = @as(f32, 4.0), .decay = @as(f32, 8.0), .leap_r = @as(f32, 620.0), .hunt = @as(f32, 41.0), .w_rad = @as(f32, 475.0), .e_rng = @as(f32, 1000.0), .e_spd = @as(f32, 1800.0), .e_w = @as(f32, 70.0) };
const emp_e_ab: c.data.Ability = .{ .name = "强化流星索", .desc = "掷出重型流星索，将首个命中的敌人禁锢1.75秒。", .kind = .special, .style = .bolt_phys, .cd = 0, .mana = 0, .dtype = .physical, .range = K.e_rng, .radius = K.e_w, .speed = K.e_spd, .cc = .root, .cc_amt = 1.0, .cc_dur = 1.75 };

pub const def: c.data.HeroDef = .{
    .name = "雷恩加尔",
    .title = "傲之追猎者",
    .role = "刺客 / 战士",
    .lore = "残暴的瓦斯塔亚战利品猎人，从草丛与阴影中潜行猎杀猎物。",
    .passive = .{ "无形捕食者", "在草丛或伪装状态下，普攻会向目标跃击并积累残暴值。独特击杀可获得额外AD。" },
    .base = .{ .hp = 590, .mp = 4, .hp_regen = 7, .mp_regen = 0, .ad = 68, .armor = 34, .mr = 32, .attack_speed = 0.667, .ms = 345, .range = 125 },
    .per = .{ .hp = 99, .mp = 0, .hp_regen = 0.5, .mp_regen = 0, .ad = 3, .armor = 4.2, .mr = 2.05, .as_pct = 0.03 },
    .projectile_speed = 0,
    .visual_base = .sett,
    .resource = .ferocity,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .ionian_boots, .eclipse, .bastionbreaker, .infinity_edge, .deaths_dance },
    .abilities = .{
        .{ .name = "残忍无情", .desc = "重置普攻，造成额外物理伤害并获得攻速。4层残暴值时造成巨额伤害且无视冷却。", .kind = .special, .style = .arc_slash, .cd = 6.0, .cd_per = 0.5, .mana = 0, .dmg = 30, .dmg_per = 30, .ad = 0, .dtype = .physical, .range = 200, .windup = 0, .recover = 0.05 },
        .{ .name = "战争呐喊", .desc = "咆哮造成魔法伤害并治疗近期承受伤害的50%。4层残暴值时还可解除所有控制效果。", .kind = .special, .style = .zone_magic, .cd = 18.0, .cd_per = 1.5, .mana = 0, .dmg = 50, .dmg_per = 30, .ap = 0.80, .dtype = .magic, .radius = K.w_rad, .windup = 0.1, .recover = 0.1 },
        .{ .name = "套索打击", .desc = "掷出流星索造成物理伤害并减速。4层残暴值时将目标禁锢1.75秒。", .kind = .special, .style = .bolt_phys, .cd = 12.0, .cd_per = 1.0, .mana = 0, .dmg = 70, .dmg_per = 50, .ad = 0.80, .dtype = .physical, .range = K.e_rng, .radius = K.e_w, .speed = K.e_spd, .windup = 0.25, .recover = 0.1, .cc = .slow, .cc_amt = 0.40, .cc_dur = 1.75 },
        .{ .name = "狩猎律动", .desc = "隐入伪装并获得移速加成，显形最近的敌方英雄，并强化下次跃击以造成暴击并削弱护甲。", .kind = .special, .style = .ult_burst, .cd = 120.0, .cd_per = 30.0, .mana = 0, .range = 2500, .windup = 0.1, .recover = 0.05 },
    },
};

fn addFerocity(h: *c.comp.Hero, amount: f32) void {
    h.mp = @min(K.max_f, h.mp + amount);
    c.dyn(h).f[6] = K.decay;
}
fn spendAllFerocity(h: *c.comp.Hero) void {
    h.mp = 0;
    c.dyn(h).u[1] = 0;
    c.dyn(h).f[6] = 0;
}
fn huntMark(g: *c.Game, src: c.Entity, dst: c.Entity, dur: f32) void {
    const bf = if (!dst.isNone()) c.buf(g, dst) orelse return else return;
    var changed = false;
    for (&bf.list) |*bx| if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - K.hunt) < 0.02) {
        if (dur > 0) {
            bx.time = @max(bx.time, dur);
            return;
        }
        bx.* = .{};
        changed = true;
    };
    if (dur > 0) bf.add(.{ .kind = .stats, .value = K.hunt, .time = dur, .src = src }) else if (changed) bf.settle();
}
fn clearUltStealth(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    d.u[3] = 0;
    d.f[5] = 0;
    if (c.unit(g, e)) |u| u.stealth = .none;
    huntMark(g, e, d.ent[0], 0);
    d.ent[0] = .none;
}
fn armQ(g: *c.Game, e: c.Entity, h: *c.comp.Hero, emp: bool) void {
    const at = c.atk(g, e).?;
    at.cd = 0;
    at.windup = 0;
    const d = c.dyn(h);
    d.u[2] = if (emp) 2 else 1;
    d.f[7..10].* = .{ 3.0, if (emp) 5.0 else 3.0, if (emp) 0.50 + 0.03 * @as(f32, @floatFromInt(h.level)) else 0.40 };
}
fn castW(g: *c.Game, e: c.Entity, h: *c.comp.Hero, a: *const c.data.Ability, dmg: f32, variant: u8) void {
    _ = c.burstHit(g, e, c.posOf(g, e), K.w_rad, a, dmg, .{ .dir = c.pos(g, e).?.face, .variant = variant });
    var heal_sum: f32 = 0;
    for (c.dynConst(h).f[0..4]) |v| heal_sum += v;
    if (heal_sum * 0.50 > 0) _ = c.healUnit(g, e, e, heal_sum * 0.50);
}

pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[0] == 0) {
        d.u[0] = 1;
        h.mp = 0;
    }
    d.f[4] += c.dt;
    while (d.f[4] >= 0.5) {
        d.f[4] -= 0.5;
        d.u[6] = (d.u[6] + 1) % 4;
        d.f[d.u[6]] = 0;
    }
    if (h.mp > 0) {
        d.f[6] -= c.dt;
        if (d.f[6] <= 0) spendAllFerocity(h);
    }
    if (c.tickWindow(&d.f[7])) d.u[2] = 0;
    if (c.tickWindow(&d.f[8])) d.f[9] = 0;
    const u = c.unit(g, e).?;
    const ps = c.pos(g, e).?;
    if (h.cast.slot == 2) {
        if ((d.u[7] & 0x01) == 0) {
            d.u[7] |= 0x01;
            const e_dir = c.dirTo(ps.p, h.cast.at);
            g.fx(ps.p, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = K.e_rng, .width = K.e_w, .dir = e_dir.angle(), .to = ps.p.add(e_dir.mul(K.e_rng)), .team = u.team, .color = c.data.hero(h.kind).color });
        }
    } else d.u[7] &= ~@as(u8, 0x01);
    if (d.u[3] != 0) {
        d.f[5] -= c.dt;
        if (d.u[3] == 1) {
            if (d.f[5] <= 0) {
                d.u[3] = 2;
                d.f[5] = ([3]f32{ 7.0, 10.0, 14.0 })[c.rankIdx(d.u[4], 3)];
                u.stealth = .camouflage;
                u.reveal = 0;
            }
        } else if (d.f[5] <= 0) clearUltStealth(g, e, h) else {
            u.stealth = .camouflage;
            const old_best = d.ent[0];
            var best: c.Entity = .none;
            var best_d: f32 = ([3]f32{ 2500, 3000, 3500 })[c.rankIdx(d.u[4], 3)];
            for (g.heroes[1 - u.team]) |fe| if (g.aliveUnit(fe) != null and !c.kits.realmIsolated(g, e, fe)) {
                const dist = c.posOf(g, fe).dist(ps.p);
                if (dist <= best_d) {
                    best_d = dist;
                    best = fe;
                }
            };
            if (!old_best.isNone() and !old_best.eql(best)) huntMark(g, e, old_best, 0);
            d.ent[0] = best;
            if (!best.isNone()) {
                if (c.unit(g, best)) |tu| tu.reveal = @max(tu.reveal, 0.25);
                huntMark(g, e, best, 0.25);
            }
        }
    }
    if (u.brush != 0 or d.u[3] == 2) d.f[10] = 0.25 else c.tickDown(&d.f[10], c.dt);
    const at = c.atk(g, e).?;
    const m = c.mov(g, e).?;
    if (d.u[5] != 0 and m.dash_t <= 0 and at.windup <= 0) d.u[5] = 0;
    if (d.f[10] > 0 and d.u[5] == 0 and m.dash_t <= 0 and at.windup > 0 and !at.target.isNone() and g.aimable(at.target, u.team)) {
        const rng = c.st(g, e).?.range;
        const tp = c.posOf(g, at.target);
        const melee_reach = rng + u.radius + c.unit(g, at.target).?.radius;
        if (ps.p.dist(tp) > melee_reach + 20.0 and c.dashUnit(g, e, .{ .cursor = tp.add(ps.p.sub(tp).norm().mul(u.radius + c.unit(g, at.target).?.radius + 40.0)), .range = rng + K.leap_r, .speed = 1800.0, .wall_mode = .cross_if_landable, .arc_h = 1.5 })) {
            d.u[5] = if (d.u[3] == 2) 2 else 1;
            at.windup = m.dash_t;
        }
    }
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    const stacks = @min(@as(u16, 5), d.perm_u);
    if (stacks > 0) s.ad *= 1.0 + 0.01 * @as(f32, @floatFromInt(stacks * stacks));
    if (d.f[8] > 0) s.as_pct += d.f[9];
    if (d.u[3] == 2) s.ms *= 1.0 + ([3]f32{ 0.30, 0.40, 0.50 })[c.rankIdx(d.u[4], 3)];
}
pub fn extraRange(h: *const c.comp.Hero) f32 {
    return if (c.dynConst(h).f[10] > 0) K.leap_r else 0;
}
pub fn ghost(h: *const c.comp.Hero) bool {
    return c.dynConst(h).u[3] == 2;
}
pub fn canCastDuringDash(h: *const c.comp.Hero, slot: u8) bool {
    return c.dynConst(h).u[5] != 0 and slot < 3;
}
pub fn onAbilityCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8) void {
    if (c.dynConst(h).u[3] != 2) return;
    if (slot == 0) (c.unit(g, e) orelse return).reveal = 0 else clearUltStealth(g, e, h);
}
pub fn empoweredAttack(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return c.dynConst(h).u[2] != 0 or c.dynConst(h).u[5] != 0;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    const d = c.dynConst(h);
    const crit = d.u[5] == 2 or d.u[3] == 2;
    if (d.u[2] != 1 and d.u[2] != 2) return .{ .force_crit = crit };
    const qi: f32 = @floatFromInt(c.rankIdx(h.rank[0], 5));
    const emp = d.u[2] == 2;
    const extra = (if (emp) 40.0 + 40.0 * qi else 30.0 + 30.0 * qi) + (if (emp) 0.40 + 0.10 * qi else 0.05 * qi) * c.st(g, e).?.ad;
    return .{ .extra_phys = extra, .hit_style = .arc_slash, .instant = true, .vfx_slot = 0, .vfx_variant = @intFromBool(emp), .force_crit = crit };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    const d = c.dyn(h);
    d.f[6] = K.decay;
    if (d.u[2] != 0) d.u[2] = 0;
    if (d.u[2] == 0) d.f[7] = 0;
    if ((d.f[10] > 0 or d.u[5] != 0) and d.u[1] == 0) {
        d.u[1] = 1;
        addFerocity(h, 1.0);
    }
    if (d.u[5] == 2 or d.u[3] == 2) {
        c.addBuff(g, target, .{ .kind = .stats, .stats = .{ .armor = -([3]f32{ 12.0, 18.0, 24.0 })[c.rankIdx(d.u[4], 3)] }, .time = 4.0, .src = e });
        const my_p = c.posOf(g, e);
        g.emit(.{ .area = .{ .p = my_p, .dir = c.dirTo(my_p, c.posOf(g, target)).angle(), .radius = 220.0, .a = &c.data.hero(h.kind).abilities[3], .src = e } });
        clearUltStealth(g, e, h);
    }
    d.u[5] = 0;
}
pub fn onHurt(_: *c.Game, _: c.Entity, h: *c.comp.Hero, _: f32, dealt: f32, _: c.data.DamageType) void {
    const d = c.dyn(h);
    d.f[d.u[6] % 4] += dealt;
    d.f[6] = K.decay;
}
pub fn onDamageDealt(_: *c.Game, _: c.Entity, _: c.Entity, h: *c.comp.Hero, _: *const c.comp.Unit, dealt: f32, _: c.comp.DamageFlags) void {
    if (dealt > 0) c.dyn(h).f[6] = K.decay;
}
pub fn onHeroTakedown(g: *c.Game, killer: c.Entity, victim: c.Entity) void {
    const kh = c.hero(g, killer) orelse return;
    const bit: u8 = @as(u8, 1) << @intCast(@min((c.hero(g, victim) orelse return).slot, 4));
    var mask: u8 = @intFromFloat(@round(kh.kit.dyn.perm_f));
    if ((mask & bit) != 0) return;
    mask |= bit;
    kh.kit.dyn.perm_f = @floatFromInt(mask);
    kh.kit.dyn.perm_u = @min(@as(u16, 5), @as(u16, @popCount(mask)));
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    if (slot >= 3 or h.rank[slot] == 0 or h.mp < K.max_f or h.cast.slot < 4 or h.cast_lock > 0) return false;
    if (c.mov(g, e).?.dash_t > 0 and !canCastDuringDash(h, slot)) return false;
    const b = c.buf(g, e).?;
    if (if (slot == 1) b.has(.stasis) else c.effect.blocksCast(b)) return false;
    const ps = c.pos(g, e).?;
    const st = c.st(g, e).?.*;
    const hd = c.data.hero(h.kind);
    const a = &hd.abilities[slot];
    spendAllFerocity(h);
    h.recall = 0;
    h.cast_lock = a.windup + a.recover;
    const u = c.unit(g, e).?;
    if (slot != 0 or c.dynConst(h).u[3] != 2) {
        u.reveal = 1.2;
        if (c.dynConst(h).u[3] == 2) clearUltStealth(g, e, h);
    } else u.reveal = 0;
    if (slot == 2 and cursor.sub(ps.p).len() > 1e-3) ps.face = cursor.sub(ps.p).norm().angle();
    g.emit(.{ .cast = .{ .src = e, .slot = slot, .p = ps.p, .dir = ps.face, .a = a, .variant = 1 } });
    g.emit(.{ .release = .{ .src = e, .slot = slot, .p = ps.p, .dir = ps.face, .a = a, .variant = 1 } });
    switch (slot) {
        0 => armQ(g, e, h, true),
        1 => {
            for ([_]c.comp.BuffKind{ .slow, .root, .grounded, .silence, .disarm, .blind, .stun, .knockup, .fear, .charm, .taunt, .suppress, .polymorph }) |k| b.remove(k);
            castW(g, e, h, a, 50.0 + 10.0 * @as(f32, @floatFromInt(h.level)) + 0.80 * st.ap, 1);
            b.add(.{ .kind = .ms, .value = 0.30, .time = 1.5, .src = e });
        },
        else => _ = c.spawnLinear(g, e, cursor, &emp_e_ab, 50.0 + 15.0 * @as(f32, @floatFromInt(h.level)) + 0.80 * st.ad, .{ .color = hd.color, .vfx_slot = 2, .vfx_variant = 1 }),
    }
    return true;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    switch (ctx.slot) {
        0 => {
            armQ(ctx.g, ctx.e, ctx.h, false);
            if (d.u[3] == 2) c.unit(ctx.g, ctx.e).?.reveal = 0;
        },
        1 => castW(ctx.g, ctx.e, ctx.h, ctx.spell.def, ctx.dmg, 0),
        2 => _ = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, ctx.dmg, .{ .vfx_slot = 2 }),
        3 => {
            d.u[3] = 1;
            d.u[4] = ctx.spell.rank;
            d.f[5..7].* = .{ 1.0, K.decay };
        },
        else => {},
    }
    if (ctx.slot < 3) addFerocity(ctx.h, 1.0);
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        0 => c.aiTarget(ctx, ctx.st.range + 200.0),
        1 => if (ctx.dist <= K.w_rad * 0.9 or (ctx.h.mp >= K.max_f and c.buf(ctx.g, ctx.e).?.has(.stun))) ctx.cast(ctx.p) else false,
        2 => c.aiLead(ctx, K.e_rng * 0.9, 0.2),
        3 => if (ctx.dist > 400.0 and (ctx.ehp.hp < ctx.ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.85)) c.aiTarget(ctx, 2200.0) else false,
        else => false,
    };
}

fn go(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}
fn hasProj(r: *const c.Rig, variant: u8) bool {
    var q = r.g.w.query(&.{.proj});
    while (q.next()) |pr| if (pr.get(.proj).src.eql(r.me) and pr.get(.proj).vfx_slot == 2 and pr.get(.proj).vfx_variant == variant) return true;
    return false;
}
fn hasArea(r: *const c.Rig, style: c.data.Style, variant: ?u8) bool {
    for (r.g.events.items) |ev| if (ev == .area and ev.area.a.style == style and (variant == null or ev.area.variant == variant.?)) return true;
    return false;
}
fn hasHunt(r: *const c.Rig) bool {
    for (c.buf(r.g, r.foe).?.list) |bx| if (bx.kind == .stats and bx.src.eql(r.me) and @abs(bx.value - K.hunt) < 0.02 and bx.time > 0) return true;
    return false;
}

test "rengar kit" {
    var r = try c.Rig.init(.rengar);
    defer r.deinit();
    const expect = c.std.testing.expect;
    r.maxFoe();
    r.foeAt(6560, 7000);
    const ph = c.hero(r.g, r.me).?;
    try c.std.testing.expectEqual(@as(f32, 0), ph.mp);
    const hp0 = r.foeHp(r.foe);
    r.g.events.clearRetainingCapacity();
    r.cast(0, r.foePos());
    r.attack(r.foe);
    r.run(0.8);
    try expect(ph.mp >= 1.0 and r.foeHp(r.foe) < hp0 and hasArea(&r, .arc_slash, 0));
    r.stop();
    r.g.hit(.{ .src = r.foe, .dst = r.me, .amount = 400, .dtype = .true_damage });
    r.run(0.1);
    const php0 = r.myHp();
    go(&r, 1, r.myPos(), 0.4);
    try expect(r.myHp() > php0);
    r.foeAt(6850, 7000);
    const hp_e = r.foeHp(r.foe);
    go(&r, 2, r.foePos(), 0.1);
    try expect(r.hasFx(.telegraph_rect));
    r.run(0.17);
    try expect(hasProj(&r, 0));
    r.run(0.4);
    try expect(r.foeHp(r.foe) < hp_e and r.hasBuff(r.foe, .slow));
    ph.mp = 4.0;
    _ = c.applyCc(r.g, r.foe, r.me, .stun, 2.0, 1.0);
    try expect(r.hasBuff(r.me, .stun));
    r.g.events.clearRetainingCapacity();
    go(&r, 1, r.myPos(), 0.24);
    try expect(!r.hasBuff(r.me, .stun) and ph.mp == 0 and hasArea(&r, .zone_magic, 1));
    ph.mp = 4.0;
    go(&r, 2, r.foePos(), 0.05);
    try expect(hasProj(&r, 1));
    r.run(0.6);
    try expect(r.hasBuff(r.foe, .root));
    r.g.command(r.me, .{ .move = r.myPos() });
    r.foeAt(6950, 7000);
    const armor0 = c.st(r.g, r.foe).?.armor;
    const ms0 = c.st(r.g, r.me).?.ms;
    go(&r, 3, r.foePos(), 1.3);
    try expect(c.unit(r.g, r.me).?.stealth == .camouflage and c.st(r.g, r.me).?.ms > ms0 and hasHunt(&r));
    r.g.events.clearRetainingCapacity();
    r.attack(r.foe);
    r.run(0.12);
    try expect(c.mov(r.g, r.me).?.dash_arc_h > 0);
    r.run(0.9);
    try expect(c.st(r.g, r.foe).?.armor < armor0 and hasArea(&r, .ult_burst, null) and !hasHunt(&r));
    const ad0 = c.st(r.g, r.me).?.ad;
    onHeroTakedown(r.g, r.me, r.foe);
    r.tick();
    try expect(ph.kit.dyn.perm_u == 1 and c.st(r.g, r.me).?.ad > ad0);
}
