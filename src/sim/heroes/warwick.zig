const c = @import("common.zig");

const K = .{ .q_r = @as(f32, 365.0), .w_p = @as(f32, 501.0), .w_a = @as(f32, 502.0), .e_rad = @as(f32, 375.0), .r_dur = @as(f32, 1.5) };
const q_pct = [5]f32{ 0.06, 0.07, 0.08, 0.09, 0.10 };
const w_as = [5]f32{ 0.70, 0.80, 0.90, 1.00, 1.10 };
const w_ms = [5]f32{ 0.35, 0.425, 0.50, 0.575, 0.65 };
const e_dr = [5]f32{ 0.35, 0.40, 0.45, 0.50, 0.55 };
const r_strikes = [3]f32{ 0.25, 0.75, 1.25 };
const r_flurry = [4]f32{ 0.28, 0.56, 0.84, 1.12 };

pub const def: c.data.HeroDef = .{
    .name = "沃里克",
    .title = "祖安怒兽",
    .role = "近战 · 战士/打野",
    .lore = "流淌炼金狂怒的祖安猛兽，嗅到鲜血便会疯狂追猎直至撕碎猎物。",
    .passive = .{ "永恒饥饿", "普攻附带额外魔法伤害，低血量时按所受伤害的 100–250% 回复生命" },
    .base = .{ .hp = 620, .mp = 280, .hp_regen = 1.6, .mp_regen = 1.5, .ad = 65, .armor = 33, .mr = 32, .attack_speed = 0.64, .ms = 335, .range = 150 },
    .per = .{ .hp = 100, .mp = 35, .hp_regen = 0.15, .mp_regen = 0.12, .ad = 3.0, .armor = 4.4, .mr = 2.05, .as_pct = 0.025 },
    .projectile_speed = 0,
    .abilities = .{
        .{ .style = .arc_slash, .windup = 0.18, .recover = 0.10, .name = "野兽撕咬", .desc = "撕咬 365 码内敌人造成最大生命%与双加成魔伤并回复 25–75% 伤害；越过目标施放则跳至其身后", .kind = .special, .cd = 8, .cd_per = 0.5, .mana = 80, .ad = 1.20, .ap = 1.00, .dtype = .magic, .range = K.q_r, .radius = 120 },
        .{ .style = .buff_haste, .windup = 0.10, .recover = 0.05, .name = "血猎", .desc = "被动感知全图低血量敌人获 70–110% 攻速与 35–65% 移速（25% 血量以下翻倍）；主动立即唤醒狩猎 8 秒", .kind = .special, .cd = 80, .cd_per = 10, .mana = 55, .range = 20000 },
        .{ .style = .buff_shield, .windup = 0, .recover = 0, .name = "原始咆哮", .desc = "2.5 秒内获得 35–55% 伤害减免；重施或期满时恐惧并减速周围 375 码敌人", .kind = .special, .cd = 15, .cd_per = 1, .mana = 40, .radius = K.e_rad, .cc = .fear, .cc_amt = 1, .cc_dur = 1.0 },
        .{ .style = .ult_control, .windup = 0.10, .recover = 0.10, .name = "无尽撕咬", .desc = "不可阻挡地飞扑 250% 移速距离，压制首位命中英雄 1.5 秒并撕咬造成魔伤与 100% 等额治疗", .kind = .special, .cd = 110, .cd_per = 20, .mana = 100, .dmg = 175, .dmg_per = 175, .dtype = .magic, .range = 850, .radius = 110, .cc = .suppress, .cc_amt = 1, .cc_dur = K.r_dur },
    },
    .visual_base = .sett,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .boots, .botrk, .steelcaps, .stridebreaker, .spirit_visage, .deaths_dance, .thornmail },
};

fn findMark(b: *const c.comp.Buffs, src: c.Entity, tag: f32) ?usize {
    for (b.list, 0..) |x, i| if (x.kind == .stats and x.dur == tag and x.src.eql(src) and x.time > 0) return i;
    return null;
}
fn markBuff(b: *c.comp.Buffs, src: c.Entity, tag: f32, dur: f32) void {
    if (findMark(b, src, tag)) |idx| {
        if (dur > 0) {
            b.list[idx].value = tag;
            b.list[idx].time = dur;
        } else {
            b.list[idx] = .{};
            b.settle();
        }
    } else if (dur > 0) b.add(.{ .kind = .stats, .value = tag, .time = dur, .dur = tag, .src = src });
}
fn bonusAdOf(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return @max(0.0, st.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1))));
}
fn passiveMagicDamage(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return c.effect.levelLerp(h.level, 6.0, 50.0) + 0.15 * bonusAdOf(h, st) + 0.10 * st.ap;
}
fn passiveHealMult(hp: *const c.comp.Health) f32 {
    if (hp.max <= 0) return 0;
    const frac = hp.hp / hp.max;
    return if (frac >= 0.50) 0 else 1.0 + 1.5 * c.std.math.clamp((0.50 - frac) / 0.25, 0.0, 1.0);
}
fn findQTarget(g: *c.Game, e: c.Entity, pos: c.Vec2, cursor: c.Vec2) c.Entity {
    const team = c.teamOf(g, e);
    var best: c.Entity = .none;
    var best_cd: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        const tp = r.get(.pos).p;
        if (u.kind.structure() or !g.targetable(r.e, team) or c.kits.realmIsolated(g, e, r.e) or tp.dist(pos) - u.radius > K.q_r) continue;
        const cd = tp.dist(cursor);
        if (cd < best_cd) {
            best_cd = cd;
            best = r.e;
        }
    }
    return best;
}
fn releaseE(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[1] == 0) return;
    const saved_cd = d.f[2];
    d.u[1] = 0;
    d.f[1..3].* = .{ 0, 0 };
    h.cd[2] = saved_cd;
    h.cd_max[2] = saved_cd;
    const pos = c.posOf(g, e);
    g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = K.e_rad, .a = &def.abilities[2], .src = e } });
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), pos, K.e_rad, .{}).slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        _ = c.applyCc(g, e, dst, .fear, 1.0, 1.0);
        _ = c.applyCc(g, e, dst, .slow, 1.5, 0.35);
    }
}
fn startSuppress(g: *c.Game, e: c.Entity, h: *c.comp.Hero, tgt: c.Entity) void {
    const d = c.dyn(h);
    if (c.mov(g, e)) |m| {
        m.dash_t = 0;
        m.dash_slot = 255;
        c.movement.stop(m);
    }
    if (c.pos(g, e)) |pos| {
        pos.p = c.kits.clampPos(g, e, g.nav.snap(pos.p));
        pos.face = c.dirTo(pos.p, c.posOf(g, tgt)).angle();
    }
    d.u[2] = 2;
    d.u[4] = 0;
    d.u[6] = 0;
    d.ent[0] = tgt;
    d.f[3] = K.r_dur;
    d.f[5] = 0;
    h.cast_lock = @max(h.cast_lock, K.r_dur);
    _ = c.applyCc(g, e, tgt, .suppress, K.r_dur, 1.0);
    g.emit(.{ .area = .{ .p = c.posOf(g, tgt), .dir = c.dirTo(c.posOf(g, e), c.posOf(g, tgt)).angle(), .radius = 120.0, .a = &def.abilities[3], .src = e, .variant = 0 } });
}
fn stopR(d: *c.kits.DynState, h: ?*c.comp.Hero, zero_flurry: bool) void {
    d.u[2] = 0;
    d.u[6] = 0;
    d.f[3] = 0;
    if (zero_flurry) d.f[4..6].* = .{ 0, 0 };
    d.ent[0] = .none;
    if (h) |hp| hp.cast_lock = 0;
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const u = c.unit(g, e) orelse return;
    if (d.u[5] > 0 and (if (c.mov(g, e)) |m| m.dash_t <= 0 or m.dash_slot != 0 else true)) d.u[5] = 0;
    if (c.tickWindow(&d.f[0])) d.ent[1] = .none;
    var tier: u8 = 0;
    if (h.rank[1] > 0) {
        if (d.f[0] > 0) tier = 1;
        for (g.heroes[1 - u.team]) |fe| {
            var p_dur: f32 = 0;
            var a_dur: f32 = 0;
            if (g.aliveUnit(fe) != null) if (c.hp(g, fe)) |ehp| {
                if (ehp.max <= 0) continue;
                const frac = ehp.hp / ehp.max;
                if (frac <= 0.25) tier = 2 else if (frac < 0.50) tier = @max(tier, 1);
                if (frac < 0.50) p_dur = 0.30 else if (d.f[0] > 0 and d.ent[1].eql(fe)) a_dur = 0.30;
            };
            if (c.buf(g, fe)) |b| {
                markBuff(b, e, K.w_p, p_dur);
                markBuff(b, e, K.w_a, a_dur);
            }
        }
    }
    d.u[0] = tier;
    if (d.u[1] > 0 and c.tickWindow(&d.f[1])) releaseE(g, e, h);
    if (d.u[2] == 1) {
        const pos = c.posOf(g, e);
        const hit = c.nearestHero(g, e, pos, 110.0);
        if (!hit.isNone()) return startSuppress(g, e, h, hit);
        d.f[3] -= c.dt;
        if (d.f[3] <= 0 or (if (c.mov(g, e)) |m| m.dash_t <= 0 else false)) {
            const edge_hit = c.nearestHero(g, e, pos, 130.0);
            if (!edge_hit.isNone()) return startSuppress(g, e, h, edge_hit);
            d.u[2] = 0;
            d.f[3..5].* = .{ 0, 0 };
        }
    } else if (d.u[2] == 2) {
        const tgt = d.ent[0];
        if (g.aliveUnit(tgt) == null or (if (c.buf(g, e)) |b| c.effect.blocksCast(b) else false)) return stopR(d, h, false);
        d.f[3] -= c.dt;
        d.f[5] += c.dt;
        const st = c.st(g, e).?.*;
        const tst = c.st(g, tgt).?.*;
        while (d.u[4] < 3 and d.f[5] >= r_strikes[d.u[4]]) {
            d.u[4] += 1;
            const chunk = d.f[4] / 3.0;
            g.hit(.{ .src = e, .dst = tgt, .amount = chunk, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
            _ = c.healUnit(g, e, e, c.combat.mitigate(chunk, .magic, st, tst));
        }
        while (d.u[6] < r_flurry.len and d.f[5] >= r_flurry[d.u[6]]) {
            d.u[6] += 1;
            g.emit(.{ .area = .{ .p = c.posOf(g, tgt), .dir = c.dirTo(c.posOf(g, e), c.posOf(g, tgt)).angle(), .radius = 120.0, .a = &def.abilities[3], .src = e, .variant = if (d.u[6] % 2 == 1) 1 else 2 } });
        }
        if (d.f[3] <= 0) stopR(d, null, true);
    }
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.u[0] == 0 or h.rank[1] == 0) return;
    const r_idx = c.rankIdx(h.rank[1], 5);
    const mult: f32 = if (d.u[0] >= 2) 2.0 else 1.0;
    s.as_pct += w_as[r_idx] * mult;
    s.ms *= 1.0 + w_ms[r_idx] * mult;
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return switch (slot) {
        0 => c.manaLinear(h.rank[0], 80.0, 5.0),
        1 => 55.0,
        2 => if (c.dynConst(h).u[1] > 0) 0.0 else 40.0,
        3 => 100.0,
        else => 0.0,
    };
}
pub fn damageMult(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero, _: c.data.DamageType) f32 {
    const d = c.dynConst(h);
    return if (d.u[1] == 0) 1.0 else 1.0 - e_dr[c.rankIdx(d.u[1], 5)];
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    return .{ .magic_bonus = passiveMagicDamage(h, (c.st(g, e) orelse return .{}).*) };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    if ((g.aliveUnit(target) orelse return).kind.structure()) return;
    const mult = passiveHealMult(c.hp(g, e) orelse return);
    if (mult <= 0) return;
    const st = (c.st(g, e) orelse return).*;
    const tst = (c.st(g, target) orelse return).*;
    _ = c.healUnit(g, e, e, c.combat.mitigate(passiveMagicDamage(h, st), .magic, st, tst) * mult);
}
pub fn canCast(g: *c.Game, e: c.Entity, _: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    if (slot != 0) return true;
    const pos = c.posOf(g, e);
    return !findQTarget(g, e, pos, cursor orelse pos).isNone();
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    if (slot != 2 or c.dyn(h).u[1] == 0) return false;
    if (c.buf(g, e)) |b| if (c.effect.blocksCast(b)) return false;
    releaseE(g, e, h);
    return true;
}
fn refundSlot(h: *c.comp.Hero, slot: u8) void {
    h.cd[slot] = 0;
    h.mp += manaCost(h, slot);
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    switch (ctx.slot) {
        0 => {
            const pos = c.posOf(ctx.g, ctx.e);
            const tgt = findQTarget(ctx.g, ctx.e, pos, ctx.cursor);
            if (tgt.isNone()) return refundSlot(ctx.h, 0);
            const r_idx = c.rankIdx(ctx.spell.rank, 5);
            const thp = c.hp(ctx.g, tgt) orelse return;
            const tst = c.st(ctx.g, tgt).?.*;
            const tpos = c.posOf(ctx.g, tgt);
            const to_tgt = tpos.sub(pos);
            const to_norm = to_tgt.norm();
            const past = ctx.cursor.sub(tpos).dot(to_norm) > 30.0 or ctx.cursor.dist(pos) > to_tgt.len() + 40.0;
            if (past) {
                const behind = tpos.add(to_norm.mul(c.unit(ctx.g, tgt).?.radius + 100.0));
                const bd = pos.dist(behind);
                if (c.dashUnit(ctx.g, ctx.e, .{ .cursor = behind, .range = bd, .min_dist = bd, .speed = 1400.0, .slot = 0, .wall_mode = .cross_if_landable, .arc_h = 0.85 })) d.u[5] = 1;
            }
            ctx.g.emit(.{ .area = .{ .p = tpos, .dir = c.dirTo(pos, tpos).angle(), .radius = 120.0, .a = &def.abilities[0], .src = ctx.e, .variant = @intFromBool(past) } });
            const raw_dmg = thp.max * q_pct[r_idx] + 1.20 * ctx.stats.ad + 1.00 * ctx.stats.ap;
            const pm = passiveMagicDamage(ctx.h, ctx.stats);
            ctx.g.hit(.{ .src = ctx.e, .dst = tgt, .amount = raw_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .arc_slash });
            ctx.g.hit(.{ .src = ctx.e, .dst = tgt, .amount = pm, .dtype = .magic, .flags = .{ .proc = true }, .style = .arc_slash });
            _ = c.healUnit(ctx.g, ctx.e, ctx.e, c.combat.mitigate(raw_dmg + pm, .magic, ctx.stats, tst) * (0.25 + 0.125 * @as(f32, @floatFromInt(r_idx))));
            const p_mult = if (c.hp(ctx.g, ctx.e)) |mh| passiveHealMult(mh) else 0;
            if (p_mult > 0) _ = c.healUnit(ctx.g, ctx.e, ctx.e, c.combat.mitigate(pm, .magic, ctx.stats, tst) * p_mult);
        },
        1 => {
            d.f[0] = 8.0;
            d.u[0] = @max(d.u[0], 1);
            const nearest = c.nearestHero(ctx.g, ctx.e, c.posOf(ctx.g, ctx.e), 20000.0);
            d.ent[1] = nearest;
            if (!nearest.isNone()) {
                if (c.unit(ctx.g, nearest)) |nu| nu.reveal = @max(nu.reveal, 4.0);
                if (c.buf(ctx.g, nearest)) |nb| {
                    const nhp = c.hp(ctx.g, nearest);
                    const low = nhp != null and nhp.?.max > 0 and (nhp.?.hp / nhp.?.max) < 0.50;
                    markBuff(nb, ctx.e, if (low) K.w_p else K.w_a, 0.30);
                    markBuff(nb, ctx.e, if (low) K.w_a else K.w_p, 0);
                }
            }
        },
        2 => {
            d.u[1] = @max(1, ctx.spell.rank);
            d.f[1..3].* = .{ 2.5, ctx.h.cd[2] };
            ctx.h.cd[2] = 0;
        },
        3 => {
            const leap_range = ctx.stats.ms * 2.5;
            const speed = @max(1400.0, ctx.stats.ms * 4.0);
            if (!c.dashUnit(ctx.g, ctx.e, .{ .cursor = ctx.cursor, .range = leap_range, .min_dist = leap_range, .speed = speed, .slot = 3, .wall_mode = .cross_if_landable, .arc_h = 0.95 })) return refundSlot(ctx.h, 3);
            d.u[2..4].* = .{ 1, @max(1, ctx.spell.rank) };
            d.f[3..5].* = .{ leap_range / speed + 0.15, c.manaLinear(ctx.spell.rank, 175.0, 175.0) + 1.67 * bonusAdOf(ctx.h, ctx.stats) };
            c.addBuff(ctx.g, ctx.e, .{ .kind = .unstoppable, .value = 1, .time = d.f[3] });
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const d = c.dynConst(ctx.h);
    return switch (ctx.slot) {
        0 => if (ctx.dist <= K.q_r) ctx.cast(if (ctx.ehp.hp < ctx.ehp.max * 0.50) ctx.tp.add(c.dirTo(ctx.p, ctx.tp).mul(110.0)) else ctx.tp) else false,
        1 => if (ctx.dist <= 1600.0 and d.u[0] == 0) ctx.cast(ctx.tp) else false,
        2 => if (d.u[1] > 0) (if (d.f[1] <= 2.0) c.aiTarget(ctx, K.e_rad * 0.90) else false) else c.aiTarget(ctx, K.e_rad),
        3 => if (ctx.ehp.hp < ctx.ehp.max * 0.85) c.aiLead(ctx, ctx.st.ms * 2.5 * 0.90, 0.15) else false,
        else => false,
    };
}

const exp = c.std.testing.expect;
const eq = c.std.testing.expectApproxEqAbs;
fn go(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}

test "warwick kit" {
    var r = try c.Rig.init(.warwick);
    defer r.deinit();
    r.maxFoe();
    r.fullMp();
    r.foeAt(6510, 7000);
    r.run(0.05);
    const php = c.hp(r.g, r.me).?;
    const h = c.hero(r.g, r.me).?;
    try eq(@as(f32, 50.0), passiveMagicDamage(h, c.st(r.g, r.me).?.*), 0.5);
    php.hp = php.max * 0.48;
    const hp40 = php.hp;
    r.attack(r.foe);
    r.run(0.45);
    r.stop();
    const heal40 = php.hp - hp40;
    try exp(heal40 > 20.0);
    r.run(1.5);
    php.hp = php.max * 0.20;
    const hp20 = php.hp;
    r.attack(r.foe);
    r.run(0.45);
    r.stop();
    try exp(php.hp - hp20 > heal40 * 1.6);
    php.hp = php.max;
    r.foeAt(7500, 7000);
    r.run(0.05);
    const b_as = c.st(r.g, r.me).?.as_pct;
    const b_ms = c.st(r.g, r.me).?.ms;
    const fhp = c.hp(r.g, r.foe).?;
    for ([_]struct { frac: f32, mult: f32, tag: ?f32 }{ .{ .frac = 0.40, .mult = 1.0, .tag = K.w_p }, .{ .frac = 0.20, .mult = 2.0, .tag = K.w_p }, .{ .frac = 1.0, .mult = 0.0, .tag = null } }) |s| {
        fhp.hp = fhp.max * s.frac;
        r.run(0.05);
        try eq(b_as + 1.10 * s.mult, c.st(r.g, r.me).?.as_pct, 0.02);
        try eq(b_ms * (1.0 + 0.65 * s.mult), c.st(r.g, r.me).?.ms, 2.0);
        try exp(if (s.tag) |tg| findMark(c.buf(r.g, r.foe).?, r.me, tg) != null else findMark(c.buf(r.g, r.foe).?, r.me, K.w_p) == null);
    }
    go(&r, 1, r.foePos(), 0.20);
    try eq(b_as + 1.10, c.st(r.g, r.me).?.as_pct, 0.02);
    try exp(findMark(c.buf(r.g, r.foe).?, r.me, K.w_a) != null);
    r.run(8.1);
    r.foeAt(6560, 7000);
    try exp(aiCombo(.{ .g = r.g, .e = r.me, .h = h, .st = c.st(r.g, r.me).?, .p = r.myPos(), .slot = 0, .a = &def.abilities[0], .tp = r.foePos(), .vel = .{}, .dist = 160.0, .ehp = fhp }));
    r.run(0.25);
    try exp(h.cd[0] > 0);
    h.cd = @splat(0);
    r.fullMp();
    php.hp = php.max * 0.55;
    fhp.hp = fhp.max;
    r.meAt(6400, 7000);
    r.foeAt(6580, 7000);
    r.run(0.05);
    const fp = r.foePos();
    const my_hp0 = php.hp;
    const fhp0 = r.foeHp(r.foe);
    go(&r, 0, fp, 0.35);
    try exp(r.foeHp(r.foe) < fhp0 - 150.0 and php.hp > my_hp0 + 80.0 and r.myPos().x < fp.x);
    r.run(6.2);
    r.fullMp();
    go(&r, 0, fp.add(.{ .x = 160, .y = 0 }), 0.60);
    try exp(r.myPos().x > fp.x);
    r.foeAt(r.myPos().x + 60, 7000);
    r.run(0.05);
    const hp0 = php.hp;
    r.g.hit(.{ .src = r.foe, .dst = r.me, .amount = 200, .dtype = .true_damage, .flags = .{ .ability = true } });
    r.run(0.05);
    try eq(@as(f32, 200.0), hp0 - php.hp, 1.0);
    go(&r, 2, r.myPos(), 0.05);
    const hp1 = php.hp;
    r.g.hit(.{ .src = r.foe, .dst = r.me, .amount = 200, .dtype = .true_damage, .flags = .{ .ability = true } });
    r.run(0.05);
    try eq(@as(f32, 90.0), hp1 - php.hp, 1.0);
    go(&r, 2, r.foePos(), 0.05);
    try exp(r.hasBuff(r.foe, .fear) and r.hasBuff(r.foe, .slow) and h.cd[2] > 0);
    r.run(2.0);
    r.foeAt(r.myPos().x + 500, 7000);
    fhp.hp = fhp.max;
    php.hp = php.max * 0.50;
    const my_hp_r = php.hp;
    const fhp_r = r.foeHp(r.foe);
    const p_st = c.st(r.g, r.me).?.*;
    const expected = c.combat.mitigate(525.0 + 1.67 * bonusAdOf(h, p_st), .magic, p_st, c.st(r.g, r.foe).?.*);
    go(&r, 3, r.foePos(), 0.45);
    try exp(r.hasBuff(r.foe, .suppress));
    r.run(1.55);
    try eq(expected, fhp_r - r.foeHp(r.foe), 18.0);
    try exp(php.hp - my_hp_r >= expected * 0.90);
}
