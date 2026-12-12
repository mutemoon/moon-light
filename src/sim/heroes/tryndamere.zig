const c = @import("common.zig");

const K = .{ .max_fury = @as(f32, 100), .w_rng = @as(f32, 850), .w_dur = @as(f32, 4.0), .r_dur = @as(f32, 5.0) };

pub const def: c.data.HeroDef = .{
    .name = "泰达米尔",
    .title = "蛮族之王",
    .role = "战士 / 刺客",
    .lore = "弗雷尔卓德的蛮族之王，以无尽怒火驱动巨刃，哪怕濒死亦能凭借不朽狂怒屹立战场。",
    .passive = .{ "战斗愤怒", "攻击获得5点怒气（暴击10点），上限100；脱离伤害8秒后每秒流失5点。每点怒气提供0.5%暴击率。" },
    .base = .{ .hp = 696, .mp = 100, .hp_regen = 1.7, .mp_regen = 0, .ad = 66, .armor = 33, .mr = 32, .attack_speed = 0.67, .ms = 345, .range = 175 },
    .per = .{ .hp = 108, .mp = 0, .hp_regen = 0.18, .mp_regen = 0, .ad = 4.0, .armor = 4.3, .mr = 2.05, .as_pct = 0.034 },
    .projectile_speed = 0,
    .visual_base = .darius,
    .resource = .fury,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .ravenous_hydra, .berserkers, .infinity_edge, .bloodthirster, .eclipse, .deaths_dance },
    .abilities = .{
        .{ .name = "嗜血", .desc = "被动：随已损生命获至多20/35/50/65/80额外AD。主动：消耗全部怒气回复30-70(+30%AP)及额外怒气治疗。", .kind = .special, .style = .buff_shield, .cd = 12, .mana = 0, .dtype = .physical, .range = 0, .windup = 0, .recover = 0 },
        .{ .name = "嘲弄", .desc = "降低附近850码内敌人20/35/50/65/80攻击力并减速30%-50%，持续4秒。", .kind = .special, .style = .zone_phys, .cd = 14, .mana = 0, .dtype = .physical, .range = 850, .radius = 850, .windup = 0.25, .recover = 0.1 },
        .{ .name = "旋转劈砍", .desc = "向目标方向旋转冲刺（可穿墙），对沿途敌人造成80-240(+100%额外AD)物理伤害并获得怒气；暴击减少冷却0.75秒。", .kind = .special, .style = .dash_strike, .cd = 12, .cd_per = 1, .mana = 0, .dtype = .physical, .range = 660, .radius = 160, .speed = 1300, .windup = 0, .recover = 0.1 },
        .{ .name = "不朽", .desc = "5秒内变得不可阻挡且生命值不会低于30/50/70点，同时立即获得50/75/100点怒气。", .kind = .special, .style = .ult_burst, .cd = 120, .cd_per = 20, .mana = 0, .dtype = .physical, .range = 0, .windup = 0, .recover = 0 },
    },
};

fn addFury(h: *c.comp.Hero, amount: f32) void {
    const d = c.dyn(h);
    if (d.u[0] == 0) {
        d.u[0] = 1;
        d.f[0] = 0;
    }
    d.f[0] = c.std.math.clamp(d.f[0] + amount, 0, K.max_fury);
    h.mp = d.f[0];
}
fn setUniqueStatDebuff(b: *c.comp.Buffs, src: c.Entity, tag: f32, stat_delta: c.data.Stats, dur: f32) void {
    for (&b.list) |*x| if (x.kind == .stats and x.src.eql(src) and x.value == tag) {
        x.stats = stat_delta;
        x.time = dur;
        x.dur = 0;
        b.settle();
        return;
    };
    b.add(.{ .kind = .stats, .value = tag, .time = dur, .stats = stat_delta, .src = src });
}
fn alreadyHitE(d: *const c.kits.DynState, dst: c.Entity) bool {
    const cnt: usize = d.u[1];
    for (d.ent[0..@min(cnt, d.ent.len)]) |he| if (he.eql(dst)) return true;
    if (cnt > d.ent.len) {
        const tag: f32 = @floatFromInt(dst.index + 1);
        for (d.f[7..][0..@min(cnt - d.ent.len, 4)]) |fv| if (fv == tag) return true;
    }
    return false;
}
fn recordHitE(d: *c.kits.DynState, dst: c.Entity) void {
    const cnt: usize = d.u[1];
    if (cnt < d.ent.len) {
        d.ent[cnt] = dst;
        d.u[1] += 1;
    } else if (cnt < d.ent.len + 4) {
        d.f[7 + (cnt - d.ent.len)] = @floatFromInt(dst.index + 1);
        d.u[1] += 1;
    }
}
fn sweepE(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const u = c.unit(g, e) orelse return;
    for (c.effect.queryCircle(g, e, u.team, c.posOf(g, e), 160, .{}).slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst) or alreadyHitE(d, dst)) continue;
        recordHitE(d, dst);
        g.hit(.{ .src = e, .dst = dst, .amount = d.f[6], .dtype = .physical, .flags = .{ .ability = true }, .style = def.abilities[2].style });
        if (c.unit(g, dst)) |tu| addFury(h, if (tu.kind == .hero) 5.0 else 2.0);
        d.f[1] = 0;
    }
}
fn activateUndyingRage(g: *c.Game, e: c.Entity, h: *c.comp.Hero, rank: u8) void {
    const d = c.dyn(h);
    const r = c.rankIdx(rank, 3);
    const min_hp = 30.0 + 20.0 * @as(f32, @floatFromInt(r));
    d.f[3..5].* = .{ K.r_dur, min_hp };
    d.f[1] = 0;
    addFury(h, 50.0 + 25.0 * @as(f32, @floatFromInt(r)));
    c.addBuff(g, e, .{ .kind = .unstoppable, .time = K.r_dur });
    if (c.hp(g, e)) |hp| hp.hp = @max(hp.hp, min_hp);
    g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = 0, .radius = 220, .a = &def.abilities[3], .src = e } });
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[0] == 0) {
        d.u[0] = 1;
        d.f[0..2].* = .{ 0, 0 };
    }
    if (d.f[1] < 8.0) d.f[1] += c.dt else if (d.f[0] > 0) d.f[0] = @max(0, d.f[0] - 5.0 * c.dt);
    h.mp = d.f[0];
    if (d.f[5] > 0) {
        sweepE(g, e, h);
        d.f[5] = if (c.mov(g, e)) |mv| (if (mv.dash_t > 0) @min(d.f[5] - c.dt, mv.dash_t) else 0) else 0;
    }
    c.tickDown(&d.f[11], c.dt);
    if (d.u[2] > 0) d.u[2] -= 1;
    if (c.hp(g, e)) |hp| {
        d.f[2] = if (hp.max > 0) c.std.math.clamp((hp.max - hp.hp) / hp.max, 0, 1) else 0;
        if (d.f[3] > 0) {
            d.f[3] = @max(0, d.f[3] - c.dt);
            if (d.f[3] > 0 and hp.hp < d.f[4]) hp.hp = d.f[4];
        }
    }
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    s.crit += c.std.math.clamp(d.f[0], 0, K.max_fury) * 0.005;
    if (h.rank[0] > 0) s.ad += (20.0 + 15.0 * @as(f32, @floatFromInt(c.rankIdx(h.rank[0], 5)))) * d.f[2];
}
pub fn manaCost(_: *const c.comp.Hero, _: u8) f32 {
    return 0;
}
pub fn onHurt(g: *c.Game, e: c.Entity, h: *c.comp.Hero, max_hp: f32, _: f32, _: c.data.DamageType) void {
    const d = c.dyn(h);
    d.f[1] = 0;
    if (c.hp(g, e)) |hp| {
        if (d.f[3] > 0 and hp.hp < d.f[4]) hp.hp = d.f[4];
        d.f[2] = if (max_hp > 0) c.std.math.clamp((max_hp - hp.hp) / max_hp, 0, 1) else 0;
    }
}
pub fn onDamageDealt(_: *c.Game, _: c.Entity, _: c.Entity, h: *c.comp.Hero, _: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    const d = c.dyn(h);
    if (dealt > 0) d.f[1] = 0;
    if (flags.basic and !flags.proc) {
        addFury(h, if (flags.crit) 10.0 else 5.0);
        if (flags.crit) c.tickDown(&h.cd[2], 0.75);
    }
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    if (slot != 3) return false;
    const b = c.buf(g, e) orelse return false;
    if (!b.has(.stun) or b.has(.stasis) or !c.abilities.ready(h, 3)) return false;
    const sp = c.spellbook.resolveSlot(h, 3);
    var st = (c.st(g, e) orelse return false).*;
    st.haste += c.items.extraAbilityHaste(h, 3);
    h.cd[3] = sp.def.cooldown(sp.rank, st);
    h.cd_max[3] = h.cd[3];
    activateUndyingRage(g, e, h, sp.rank);
    c.spellbook.consumeOverrideUse(g, e, h, 3);
    return true;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const d = c.dyn(ctx.h);
    const u = c.unit(g, ctx.e) orelse return;
    const pos = c.posOf(g, ctx.e);
    switch (ctx.spell.origin_slot) {
        0 => {
            const rf: f32 = @floatFromInt(c.rankIdx(ctx.spell.rank, 5));
            const fury = d.f[0];
            d.f[0] = 0;
            ctx.h.mp = 0;
            _ = c.healUnit(g, ctx.e, ctx.e, (30.0 + 10.0 * rf + 0.30 * ctx.stats.ap) + (0.50 + 0.45 * rf + 0.012 * ctx.stats.ap) * fury);
            d.u[2] = 27;
        },
        1 => {
            const rf: f32 = @floatFromInt(c.rankIdx(ctx.spell.rank, 5));
            for (c.effect.queryCircle(g, ctx.e, u.team, pos, K.w_rng, .{}).slice()) |dst| {
                if (c.buf(g, dst)) |tb| {
                    setUniqueStatDebuff(tb, ctx.e, 3.0, .{ .ad = -(20.0 + 15.0 * rf) }, K.w_dur);
                    setUniqueStatDebuff(tb, ctx.e, 3.5, .{}, 0.42);
                }
                _ = c.applyCc(g, ctx.e, dst, .slow, K.w_dur, 0.30 + 0.05 * rf);
            }
            d.f[11] = 1.8;
            g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = K.w_rng, .a = ctx.spell.def, .src = ctx.e } });
        },
        2 => {
            const rf: f32 = @floatFromInt(c.rankIdx(ctx.spell.rank, 5));
            const dmg = 80.0 + 40.0 * rf + @max(0, ctx.stats.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(ctx.h.level - 1))));
            if (!c.dashUnit(g, ctx.e, .{ .cursor = ctx.cursor, .range = 660, .speed = 1300, .wall_mode = .cross_if_landable })) return;
            const m = c.mov(g, ctx.e) orelse return;
            d.f[5..7].* = .{ @max(m.dash_t, c.dt), dmg };
            d.u[1] = 0;
            d.ent = @splat(.none);
            d.f[7..11].* = @splat(0);
            d.f[1] = 0;
            sweepE(g, ctx.e, ctx.h);
            if (m.dash_t <= 0) d.f[5] = 0;
        },
        3 => activateUndyingRage(g, ctx.e, ctx.h, ctx.spell.rank),
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    const d = c.dynConst(ctx.h);
    return switch (ctx.slot) {
        3 => ctx.dist <= 650 and my_hp.hp < my_hp.max * 0.30 and ctx.cast(ctx.tp),
        2 => ctx.dist > ctx.st.range * 0.8 and ctx.dist <= ctx.a.range + 150 and ctx.cast(ctx.tp.add(ctx.vel.mul(0.15))),
        1 => ctx.dist <= K.w_rng * 0.92 and ctx.cast(ctx.tp),
        0 => ((d.f[3] <= 0 and my_hp.hp < my_hp.max * 0.60 and d.f[0] >= 25) or (d.f[3] > 0 and d.f[3] <= 0.45)) and ctx.cast(ctx.tp),
        else => false,
    };
}

const t = c.std.testing;
fn rigTrynd(dx: f32) !c.Rig {
    var r = try c.Rig.init(.tryndamere);
    r.maxFoe();
    if (dx > 0) r.g.teleport(r.foe, r.myPos().add(.{ .x = dx, .y = 0 }));
    r.run(0.05);
    return r;
}
fn go(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}
test "tryndamere passive builds fury on attack, grants crit, and decays after 8s" {
    var r = try rigTrynd(140);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    try t.expect(h.mp == 0 and c.st(r.g, r.me).?.crit == 0);
    r.attack(r.foe);
    r.run(0.45);
    r.stop();
    r.run(0.05);
    try t.expect(@abs(h.mp - 5) <= 0.1 and @abs(c.st(r.g, r.me).?.crit - 0.025) <= 0.002);
    r.run(9.0);
    try t.expect(h.mp < 4.0);
}
test "tryndamere Q grants missing-HP AD and consumes fury to heal" {
    var r = try rigTrynd(0);
    defer r.deinit();
    const hp = c.hp(r.g, r.me).?;
    const st0 = c.st(r.g, r.me).?.ad;
    hp.hp = hp.max * 0.25;
    r.run(0.05);
    try t.expect(c.st(r.g, r.me).?.ad > st0 + 50.0);
    addFury(c.hero(r.g, r.me).?, 100);
    const hp_before = hp.hp;
    go(&r, 0, r.myPos(), 0.05);
    try t.expect(c.hero(r.g, r.me).?.mp == 0 and hp.hp > hp_before + 150.0);
}
test "tryndamere W reduces nearby enemy AD and slows" {
    var r = try rigTrynd(400);
    defer r.deinit();
    const f_ad0 = c.st(r.g, r.foe).?.ad;
    go(&r, 1, r.foePos(), 0.35);
    try t.expect(@abs(c.st(r.g, r.foe).?.ad - (f_ad0 - 80.0)) <= 0.5 and r.hasBuff(r.foe, .slow) and c.dynConst(c.hero(r.g, r.me).?).f[11] > 1.5);
    r.run(2.0);
    try t.expectApproxEqAbs(@as(f32, 0), c.dynConst(c.hero(r.g, r.me).?).f[11], 0.01);
}
test "tryndamere E dashes, deals damage, gains fury, and reduces CD on crit" {
    var r = try rigTrynd(300);
    defer r.deinit();
    const spot = r.myPos();
    const f_hp0 = r.foeHp(r.foe);
    go(&r, 2, spot.add(.{ .x = 400, .y = 0 }), 0.45);
    const h = c.hero(r.g, r.me).?;
    try t.expect(r.myPos().x > spot.x + 250 and r.foeHp(r.foe) < f_hp0 and @abs(h.mp - 5) <= 0.1);
    r.run(0.15);
    try t.expectApproxEqAbs(@as(f32, 0), c.dynConst(h).f[5], 0.01);
    h.gold = 20000;
    r.g.command(r.me, .{ .buy = .infinity_edge });
    for (0..5) |_| r.g.command(r.me, .{ .buy = .crit_cloak });
    h.cd[2] = 6.0;
    r.g.teleport(r.foe, r.myPos().add(.{ .x = 140, .y = 0 }));
    r.run(0.05);
    r.attack(r.foe);
    r.run(0.45);
    r.stop();
    try t.expect(h.cd[2] < 4.9);
}
test "tryndamere R grants fury, unstoppable, and prevents death below minimum HP" {
    var r = try rigTrynd(0);
    defer r.deinit();
    const hp = c.hp(r.g, r.me).?;
    hp.hp = 200;
    go(&r, 3, r.myPos(), 0.05);
    try t.expect(@abs(c.hero(r.g, r.me).?.mp - 100) <= 0.1 and r.hasBuff(r.me, .unstoppable) and !c.applyCc(r.g, r.foe, r.me, .stun, 2.0, 0));
    r.g.hit(.{ .src = r.foe, .dst = r.me, .amount = 5000, .dtype = .true_damage });
    r.run(0.1);
    try t.expect(c.unit(r.g, r.me).?.alive and hp.hp >= 70.0);
}
