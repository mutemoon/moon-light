const c = @import("common.zig");

const F = .{ .passive = 0, .w_t = 1, .e_t = 2, .r_t = 3, .w_dmg = 4 };
const U = .{ .w_rank = 0, .e_armed = 1, .e_rank = 2, .r_rank = 3, .w_bounces = 4, .w_crit = 5 };
const K = .{ .passive_dur = @as(f32, 1.5), .w_dur = @as(f32, 4.0), .w_bounce_r = @as(f32, 500.0), .w_max_bounces = @as(usize, 6), .e_dur = @as(f32, 1.5), .r_dur = @as(f32, 8.0), .r_aura_r = @as(f32, 1000.0), .r_cd_refund = @as(f32, 0.5) };

pub const def: c.data.HeroDef = .{
    .name = "希维尔",
    .title = "战争女神",
    .role = "射手",
    .lore = "驾驭十字回旋刃与群体疾风号令的沙漠雇佣兵统领，在密集阵型中用弹射横扫战场。",
    .passive = .{ "轻装上阵", "对敌方英雄造成伤害时，获得35–55点固定移速，持续1.5秒。" },
    .base = .{ .hp = 600, .mp = 340, .hp_regen = 3.25, .mp_regen = 6.0, .ad = 58, .armor = 26, .mr = 30, .attack_speed = 0.658, .ms = 335, .range = 500 },
    .per = .{ .hp = 104, .mp = 45, .hp_regen = 0.55, .mp_regen = 0.8, .ad = 2.5, .armor = 4.45, .mr = 1.3, .as_pct = 0.02 },
    .projectile_speed = 1750,
    .visual_base = .fiora,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .berserkers, .infinity_edge, .bloodthirster, .trinity_force, .bastionbreaker },
    .abilities = .{
        .{ .name = "回旋之刃", .desc = "向目标方向掷出回旋十字刃，去程与回程均造成物理伤害并受暴击加成。", .kind = .special, .style = .bolt_phys, .cd = 10, .cd_per = 0.5, .mana = 55, .dmg = 60, .dmg_per = 25, .ad = 0.85, .ap = 0.60, .dtype = .physical, .range = 1250, .radius = 90, .speed = 1450, .pierce = true, .windup = 0.25, .recover = 0.10 },
        .{ .name = "弹射", .desc = "获得4秒攻速提升，期间普攻在命中后最多向附近6名敌人弹射物理伤害。", .kind = .special, .style = .buff_haste, .cd = 12, .mana = 60, .dtype = .physical, .range = 500, .buff_dur = 4.0, .windup = 0, .recover = 0 },
        .{ .name = "法术护盾", .desc = "张开1.5秒法术护盾，抵挡下一次敌方技能或控制效果，成功抵挡后回复生命并触发轻装上阵。", .kind = .special, .style = .buff_shield, .cd = 24, .cd_per = 1.5, .mana = 0, .buff_dur = 1.5, .windup = 0, .recover = 0 },
        .{ .name = "狩猎", .desc = "开启8秒号令光环，为自身与附近友军提供20–30%移速；期间自身每次普攻使Q/W/E冷却减少0.5秒。", .kind = .special, .style = .buff_haste, .cd = 120, .cd_per = 20, .mana = 100, .range = 1000, .radius = 1000, .ms_pct = 0.20, .buff_dur = 8.0, .windup = 0, .recover = 0 },
    },
};

fn hasHostileAbilityDamage(g: *const c.Game, dst: c.Entity) bool {
    for (g.damage.items) |ev| if (ev.dst.eql(dst) and !ev.src.eql(dst) and ev.flags.ability) return true;
    return false;
}
fn popSpellShield(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    d.u[U.e_armed], d.f[F.e_t] = .{ 0, 0 };
    if (c.buf(g, e)) |b| b.remove(.spell_shield);
    const st = c.st(g, e).?.*;
    _ = c.healUnit(g, e, e, 40.0 + (0.60 + 0.05 * @as(f32, @floatFromInt(d.u[U.e_rank] -| 1))) * st.ad + 0.50 * st.ap);
    d.f[F.passive] = K.passive_dur;
    g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = 0, .radius = 180, .a = &def.abilities[2], .src = e } });
}
fn findNextRicochet(g: *c.Game, src: c.Entity, team: u8, from: c.Vec2, ex1: c.Entity, ex2: c.Entity, ex3: c.Entity) c.Entity {
    var best: c.Entity = .none;
    var best_d: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const eu = r.get(.unit);
        if (eu.kind.structure() or !g.targetable(r.e, team) or c.kits.realmIsolated(g, src, r.e) or r.e.eql(ex1) or r.e.eql(ex2) or r.e.eql(ex3)) continue;
        const dist = r.get(.pos).p.dist(from) - eu.radius;
        if (dist <= K.w_bounce_r and dist < best_d) {
            best_d = dist;
            best = r.e;
        }
    }
    return best;
}
fn spawnRicochetHop(g: *c.Game, src: c.Entity, from: c.Vec2, target: c.Entity, dmg: f32, is_crit: bool) c.Entity {
    return c.spawnHoming(g, src, target, &def.abilities[1], dmg, .{ .start = from, .speed = 1600, .dtype = .physical, .flags = .{ .proc = true, .crit = is_crit }, .color = c.data.hero(.sivir).color, .size = 36 });
}
fn applyHuntAura(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, emit_burst: bool) void {
    const u = c.unit(g, e) orelse return;
    if (!u.alive) return;
    const p = c.posOf(g, e);
    const ms_pct = 0.20 + 0.05 * @as(f32, @floatFromInt(c.dynConst(h).u[U.r_rank] -| 1));
    var q = g.w.query(&.{ .unit, .pos, .buffs });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (!tu.alive or tu.team != u.team or tu.kind.structure() or (!r.e.eql(e) and c.kits.realmIsolated(g, e, r.e))) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(p) <= K.r_aura_r + tu.radius) {
            r.get(.buffs).add(.{ .kind = .ms, .value = ms_pct, .time = 0.25, .src = e });
            if (emit_burst and !r.e.eql(e) and tu.kind == .hero) g.emit(.{ .area = .{ .p = tp, .dir = 0, .radius = 160, .a = &def.abilities[3], .src = e } });
        }
    }
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[F.passive] > 0) s.ms += c.effect.levelLerp(h.level, 35, 55);
    if (d.f[F.w_t] > 0) s.as_pct += 0.20 + 0.05 * @as(f32, @floatFromInt(d.u[U.w_rank] -| 1));
}
pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[F.w_t] > 0;
}
pub fn modifyBasicAttack(_: *c.Game, _: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    return if (empoweredAttack(h)) .{ .vfx_slot = 1 } else .{};
}
pub fn damageMult(g: *const c.Game, dst: c.Entity, h: *const c.comp.Hero, _: c.data.DamageType) f32 {
    const u = c.unit(g, dst) orelse return 1.0;
    const d = c.dynConst(h);
    if (!u.alive or d.u[U.e_armed] == 0) return 1.0;
    const b = c.buf(g, dst) orelse return 1.0;
    return if ((b.has(.spell_shield) or d.f[F.e_t] > 0) and hasHostileAbilityDamage(g, dst)) 0.0 else 1.0;
}
pub fn onHurt(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: f32, dealt: f32, _: c.data.DamageType) void {
    if (c.dyn(h).u[U.e_armed] == 1 and dealt == 0 and hasHostileAbilityDamage(g, e)) popSpellShield(g, e, h);
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    c.tickDown(&d.f[F.passive], c.dt);
    c.tickDown(&d.f[F.w_t], c.dt);
    if (d.u[U.e_armed] == 1) {
        if (c.tickWindow(&d.f[F.e_t])) d.u[U.e_armed] = 0 else if (!(if (c.buf(g, e)) |b| b.has(.spell_shield) else false)) popSpellShield(g, e, h);
    }
    if (d.f[F.r_t] > 0) {
        c.tickDown(&d.f[F.r_t], c.dt);
        applyHuntAura(g, e, h, false);
    }
    const tp_opt = if (!d.ent[1].isNone()) c.pos(g, d.ent[1]) else null;
    if (tp_opt) |tp| d.pt[0] = tp.p;
    if (!d.ent[0].isNone() and g.w.get(d.ent[0], .proj) == null) {
        d.ent[0] = .none;
        if (d.u[U.w_bounces] > 0) {
            const su = c.unit(g, e) orelse return;
            const next = findNextRicochet(g, e, su.team, d.pt[0], d.ent[1], d.ent[2], d.ent[3]);
            if (!next.isNone()) {
                const from_pos = d.pt[0];
                d.ent[3], d.ent[2], d.ent[1] = .{ d.ent[2], d.ent[1], next };
                d.pt[0] = c.posOf(g, next);
                d.u[U.w_bounces] -= 1;
                d.ent[0] = spawnRicochetHop(g, e, from_pos, next, d.f[F.w_dmg], d.u[U.w_crit] != 0);
            } else d.u[U.w_bounces] = 0;
        }
    }
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    switch (ctx.slot) {
        0 => {
            const q_dmg = ctx.dmg * (1.0 + 0.5 * ctx.stats.crit);
            _ = c.spawnBoomerang(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, q_dmg, .{ .return_dmg = q_dmg, .return_dtype = .physical, .size = 48 });
        },
        1 => {
            d.f[F.w_t], d.u[U.w_rank] = .{ K.w_dur, ctx.spell.rank };
            if (c.atk(ctx.g, ctx.e)) |at| at.cd = @min(at.cd, 0.05);
        },
        2 => {
            d.u[U.e_armed], d.u[U.e_rank], d.f[F.e_t] = .{ 1, ctx.spell.rank, K.e_dur };
            c.addBuff(ctx.g, ctx.e, .{ .kind = .spell_shield, .value = 1, .time = K.e_dur, .src = ctx.e });
        },
        3 => {
            d.f[F.r_t], d.u[U.r_rank] = .{ K.r_dur, ctx.spell.rank };
            applyHuntAura(ctx.g, ctx.e, ctx.h, true);
        },
        else => {},
    }
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    const d = c.dyn(h);
    if (dealt > 0 and tu.kind == .hero and !dst.eql(src)) d.f[F.passive] = K.passive_dur;
    if (flags.basic and !flags.proc) {
        if (d.f[F.r_t] > 0) for (0..3) |i| c.tickDown(&h.cd[i], K.r_cd_refund);
        if (d.f[F.w_t] > 0) {
            const su = c.unit(g, src) orelse return;
            const st = c.st(g, src).?.*;
            var bounce_dmg = st.ad * (0.40 + 0.025 * @as(f32, @floatFromInt(d.u[U.w_rank] -| 1)));
            if (flags.crit) bounce_dmg *= (1.75 + st.crit_dmg);
            const start_pos = c.posOf(g, dst);
            const next = findNextRicochet(g, src, su.team, start_pos, dst, .none, .none);
            if (!next.isNone()) {
                d.f[F.w_dmg], d.u[U.w_bounces], d.u[U.w_crit] = .{ bounce_dmg, K.w_max_bounces - 1, @intFromBool(flags.crit) };
                d.ent[1..4].* = .{ next, dst, .none };
                d.pt[0] = c.posOf(g, next);
                d.ent[0] = spawnRicochetHop(g, src, start_pos, next, bounce_dmg, flags.crit);
            } else {
                d.u[U.w_bounces] = 0;
                d.ent[0] = .none;
            }
        }
    }
}
pub fn onHeroTakedown(g: *c.Game, killer: c.Entity) void {
    const h = c.hero(g, killer) orelse return;
    if (c.dyn(h).f[F.r_t] > 0) c.dyn(h).f[F.r_t] = K.r_dur;
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        0 => c.aiLead(ctx, ctx.a.range * 0.90, 0.25),
        1 => c.aiTarget(ctx, ctx.st.range + 150),
        2 => if (my_hp.hp < my_hp.max * 0.70) c.aiSelf(ctx, 650) else false,
        3 => if (ctx.ehp.hp < ctx.ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.80) c.aiSelf(ctx, 850) else false,
        else => false,
    };
}

test "sivir boomerang Q, ricochet W, spell shield E, and hunt R" {
    var r = try c.Rig.init(.sivir);
    defer r.deinit();
    const expect = c.std.testing.expect;
    r.maxFoe();
    r.foeAt(6900, 7000);
    const foe_hp0, const base_ms = .{ r.foeHp(r.foe), c.st(r.g, r.me).?.ms };
    r.cast(0, .{ .x = 6900, .y = 7000 });
    r.run(1.8);
    try expect(r.foeHp(r.foe) < foe_hp0 and c.st(r.g, r.me).?.ms > base_ms);
    const m = r.g.spawnMinion(.melee, 1, 1, .{ .x = 7050, .y = 7050 }, false);
    const m2 = r.g.spawnMinion(.melee, 1, 1, .{ .x = 7200, .y = 7050 }, false);
    const m_hp0, const m2_hp0, const mh = .{ r.foeHp(m), r.foeHp(m2), c.hero(r.g, r.me).? };
    try c.std.testing.expectEqual(@as(u8, 255), modifyBasicAttack(r.g, r.me, mh, r.foe).vfx_slot);
    r.cast(1, .{ .x = 6900, .y = 7000 });
    r.tick();
    try c.std.testing.expectEqual(@as(u8, 1), modifyBasicAttack(r.g, r.me, mh, r.foe).vfx_slot);
    r.attack(r.foe);
    r.run(1.2);
    try expect(r.foeHp(m) < m_hp0 and r.foeHp(m2) < m2_hp0);
    const ph = c.hp(r.g, r.me).?;
    ph.hp = ph.max * 0.6;
    const hp_before_e = ph.hp;
    r.cast(2, .{ .x = 6400, .y = 7000 });
    r.tick();
    try expect(r.hasBuff(r.me, .spell_shield));
    r.g.hit(.{ .src = r.foe, .dst = r.me, .amount = 300, .dtype = .magic, .flags = .{ .ability = true } });
    _ = c.applyCc(r.g, r.foe, r.me, .stun, 1.5, 0);
    r.run(0.2);
    try expect(!r.hasBuff(r.me, .stun) and r.myHp() > hp_before_e);
    mh.cd[0] = 5.0;
    r.cast(3, .{ .x = 6400, .y = 7000 });
    r.attack(r.foe);
    r.run(1.0);
    try expect(mh.cd[0] < 4.0);
}
