const c = @import("common.zig");

const K = .{ .q_dur = @as(f32, 4.0), .q_rng = @as(f32, 125.0), .q_cone = @as(f32, 0.72), .w_dur = @as(f32, 2.25), .w_ally = @as(f32, 1.5), .w_rad = @as(f32, 150.0), .r_dur = @as(f32, 1.0), .r_iv = @as(f32, 0.25), .r_pull = @as(f32, 240.0), .p_rng = @as(f32, 1000.0) };
pub const def: c.data.HeroDef = .{
    .name = "尼菈",
    .title = "不羁之悦",
    .role = "战士 / 斗士",
    .lore = "来自遥远国度的苦行武者，挥舞着原始欢愉恶魔的液态之刃。",
    .passive = .{ "不羁之悦", "放大尼菈及附近友军的治疗与护盾效果，并在与队友一同击杀附近线上的小兵时共享额外经验值。" },
    .base = .{ .hp = 570, .mp = 350, .hp_regen = 4.0, .mp_regen = 8.0, .ad = 58, .armor = 27, .mr = 32, .attack_speed = 0.697, .ms = 340, .range = 225 },
    .per = .{ .hp = 101, .mp = 35, .hp_regen = 0.6, .mp_regen = 0.7, .ad = 2.0, .armor = 4.5, .mr = 2.05, .as_pct = 0.03 },
    .projectile_speed = 0,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .berserkers, .infinity_edge, .bloodthirster, .deaths_dance, .botrk },
    .abilities = .{
        .{ .name = "无形之刃", .desc = "被动：暴击提供护甲穿透和英雄伤害治疗并溢出转化为护盾。主动：挥鞭强化基础攻击，获得+125射程、锥形溅射与4秒攻速。", .kind = .special, .style = .arc_slash, .cd = 4.0, .mana = 30, .dmg = 5, .dmg_per = 10, .ad = 1.0, .dtype = .physical, .range = 600, .radius = 75, .windup = 0.25, .recover = 0.15, .buff_dur = K.q_dur },
        .{ .name = "欢庆面纱", .desc = "使尼菈披上迷雾2.25秒，闪避基础攻击，减少25%所受魔法伤害，获得幽灵状态与移速，并与触碰的队友共享保护。", .kind = .special, .style = .buff_haste, .cd = 26, .cd_per = 1.5, .mana = 60, .range = K.w_rad, .radius = K.w_rad, .windup = 0, .recover = 0, .buff_dur = K.w_dur, .ms_pct = 0.15 },
        .{ .name = "轻澜", .desc = "储存最多2层充能。穿过目标单位突进，对穿过的敌人造成物理伤害。", .kind = .special, .style = .dash_strike, .cd = 0.5, .mana = 40, .dmg = 65, .dmg_per = 25, .ad = 0.20, .dtype = .physical, .range = 550, .radius = 90, .speed = 1400, .windup = 0, .recover = 0.10 },
        .{ .name = "蓬勃罗网", .desc = "挥舞尼菈的鞭子持续1秒，在将附近敌人拉向中心之前对其造成伤害，造成爆发伤害并治疗尼菈及附近友军。", .kind = .special, .style = .ult_control, .cd = 110, .cd_per = 15, .mana = 80, .dmg = 60, .dmg_per = 60, .ad = 0.80, .dtype = .physical, .range = 450, .radius = 450, .ticks = 4, .interval = K.r_iv, .windup = 0.25, .recover = 0.15 },
    },
};

fn ensureECharges(g: *const c.Game, e: c.Entity, h: *c.comp.Hero) void {
    if (h.rank[2] == 0) return;
    const recharge = ([5]f32{ 26.0, 22.5, 19.0, 15.5, 12.0 })[c.rankIdx(h.rank[2], 5)] * 100.0 / (100.0 + if (c.st(g, e)) |st| st.haste else 0);
    if (h.kit.dyn.u[0] == 0) {
        c.spellbook.initCharges(h, 2, 2, recharge, 2);
        h.kit.dyn.u[0..2].* = .{ 1, h.rank[2] };
    } else if (h.kit.dyn.u[1] != h.rank[2]) {
        h.spell.charges[2].recharge = @max(0.1, recharge);
        h.kit.dyn.u[1] = h.rank[2];
    }
}
fn nearestAlliedHero(g: *c.Game, self: c.Entity, team: u8, center: c.Vec2, range: f32) c.Entity {
    if (team >= 2) return .none;
    var best: c.Entity = .none;
    var best_d: f32 = range;
    for (g.heroes[team]) |ally| {
        if (ally.eql(self) or g.aliveUnit(ally) == null) continue;
        const d = c.posOf(g, ally).dist(center);
        if (d <= best_d) {
            best_d = d;
            best = ally;
        }
    }
    return best;
}
pub fn healAmp(_: *const c.comp.Hero) f32 {
    return 1.15;
}
pub fn extraRange(h: *const c.comp.Hero) f32 {
    return if (h.kit.dyn.f[0] > 0) K.q_rng else 0;
}
pub fn ghost(h: *const c.comp.Hero) bool {
    return h.kit.dyn.f[1] > 0;
}
pub fn canCastDuringDash(h: *const c.comp.Hero, slot: u8) bool {
    return slot == 0 and h.rank[0] > 0;
}
pub fn empoweredAttack(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return h.kit.dyn.f[0] > 0;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (h.rank[0] > 0) s.armor_pen = @min(1.0, s.armor_pen + 0.33 * c.std.math.clamp(s.crit, 0.0, 1.0));
    if (d.f[0] > 0) s.as_pct += 0.15 + 0.10 * @as(f32, @floatFromInt(@max(1, d.u[2]) - 1));
    if (d.f[1] > 0) s.ms *= (1.0 + 0.15 + 0.025 * @as(f32, @floatFromInt(@max(1, d.u[3]) - 1)));
}
pub fn blocksDamage(g: *const c.Game, dst: c.Entity, h: *const c.comp.Hero, src: c.Entity) bool {
    if (h.kit.dyn.f[1] <= 0 or src.isNone()) return false;
    const su = c.unit(g, src) orelse return false;
    if (!su.alive or su.kind.structure()) return false;
    var saw_basic = false;
    var saw_non_basic = false;
    for (g.damage.items) |ev| if (ev.src.eql(src) and ev.dst.eql(dst)) {
        if (ev.flags.basic) saw_basic = true else if (!ev.flags.proc) saw_non_basic = true;
    };
    if (saw_basic and !saw_non_basic) return true;
    if (saw_non_basic and !saw_basic) return false;
    if (su.kind != .hero) return true;
    if (c.atk(g, src)) |at| if (at.anim >= 0.99 and at.target.eql(dst)) return true;
    var pq = g.w.query(&.{.proj});
    while (pq.next()) |pr| {
        const p = pr.get(.proj);
        if (p.src.eql(src) and p.target.eql(dst) and p.flags.basic) return true;
    }
    return false;
}
pub fn damageMult(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero, dtype: c.data.DamageType) f32 {
    return if (h.kit.dyn.f[1] > 0 and dtype == .magic) 0.75 else 1.0;
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    if (h.kit.dyn.f[0] <= 0) return;
    const p = c.posOf(g, e);
    const st = c.st(g, e) orelse return;
    const angle = c.posOf(g, target).sub(p).angle();
    const reach = st.range + K.q_rng + 65.0;
    const splash_dmg = st.ad * (1.0 + 0.25 * c.std.math.clamp(st.crit, 0.0, 1.0));
    for (c.effect.queryCone(g, e, c.teamOf(g, e), p, angle, reach, K.q_cone, .{ .exclude = target }).slice()) |dst| if (!c.kits.realmIsolated(g, e, dst)) g.hit(.{ .src = e, .dst = dst, .amount = splash_dmg, .dtype = .physical, .flags = .{ .ability = true, .proc = true }, .style = .arc_slash });
    g.emit(.{ .area = .{ .p = p, .dir = angle, .radius = reach, .a = &c.data.hero(h.kind).abilities[0], .src = e, .variant = 1 } });
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, _: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    if (dealt <= 0) return;
    if (h.kit.dyn.f[2] > 0 and flags.ability and tu.kind == .hero) h.kit.dyn.f[4] += dealt;
    if (h.rank[0] == 0 or (!flags.basic and !flags.ability)) return;
    const hp = c.hp(g, src) orelse return;
    const crit = if (c.st(g, src)) |st| c.std.math.clamp(st.crit, 0.0, 1.0) else 0;
    const raw_heal = dealt * (if (tu.kind == .hero) (0.06 + 0.20 * crit) else (0.02 + 0.08 * crit));
    if (raw_heal <= 0) return;
    const missing = @max(0.0, hp.max - hp.hp);
    const eff_heal = raw_heal * healAmp(h);
    const healed = c.healUnit(g, src, src, raw_heal);
    const overflow = @max(0.0, eff_heal - missing);
    if (overflow > 0) c.shieldUnit(g, src, @min(overflow, hp.max * 0.25), 6.0);
    const ally = nearestAlliedHero(g, src, c.teamOf(g, src), c.posOf(g, src), K.p_rng);
    if (!ally.isNone()) {
        if (healed > 0) _ = c.healUnit(g, src, ally, raw_heal * 0.25);
        if (overflow > 0) c.shieldUnit(g, ally, @min(overflow * 0.25, hp.max * 0.15), 6.0);
    }
}
pub fn onKill(g: *c.Game, killer: c.Entity, _: *c.comp.Hero, victim: c.Entity, victim_kind: c.data.UnitKind) void {
    if (victim_kind != .melee and victim_kind != .ranged and victim_kind != .siege) return;
    const vu = c.unit(g, victim) orelse return;
    const ku = c.unit(g, killer) orelse return;
    const ally = nearestAlliedHero(g, killer, ku.team, c.posOf(g, victim), K.p_rng);
    if (ally.isNone()) return;
    const bonus_xp = vu.xp * 0.20;
    if (bonus_xp <= 0) return;
    g.giveXp(killer, bonus_xp);
    g.giveXp(ally, bonus_xp);
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    ensureECharges(g, e, h);
    const d = c.dyn(h);
    const p = c.posOf(g, e);
    const team = c.teamOf(g, e);
    if (h.cast.slot == 0 and d.u[7] != 1) {
        d.u[7] = 1;
        const q_dir = c.dirTo(p, h.cast.at);
        const qa = &def.abilities[0];
        g.fx(p, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = qa.range, .width = qa.radius, .dir = q_dir.angle(), .to = p.add(q_dir.mul(qa.range)), .team = team, .color = c.style.vfx_pal.ice });
    } else if (h.cast.slot == 3 and d.u[7] != 2) {
        d.u[7] = 2;
        g.fx(p, .{ .kind = .telegraph_ring, .dur = h.cast.t + c.dt, .radius = def.abilities[3].radius, .team = team, .color = c.style.vfx_pal.ice });
    } else if (h.cast.slot != 0 and h.cast.slot != 3) d.u[7] = 0;
    if (d.f[5] > 0) {
        const e_def = &def.abilities[2];
        const prev = d.pt[1];
        const step = p.sub(prev);
        const hits = if (step.len() > 0.5) c.effect.queryRect(g, e, team, prev, step.angle(), step.len(), e_def.radius, .{}) else c.effect.queryCircle(g, e, team, p, e_def.radius, .{});
        for (hits.slice()) |dst| {
            if (c.kits.realmIsolated(g, e, dst)) continue;
            var empty: ?*c.Entity = null;
            var seen = false;
            for (&d.ent) |*rec| {
                if (rec.eql(dst)) {
                    seen = true;
                    break;
                }
                if (empty == null and rec.isNone()) empty = rec;
            }
            if (seen) continue;
            if (empty) |slot| slot.* = dst else if (c.posOf(g, dst).dist(prev) <= e_def.radius + c.radiusOf(g, dst)) continue;
            if (d.f[6] > 0) g.hit(.{ .src = e, .dst = dst, .amount = d.f[6], .dtype = e_def.dtype, .flags = .{ .ability = true }, .style = e_def.style });
        }
        d.pt[1] = p;
        if (!(if (c.mov(g, e)) |m| m.dash_t > 0 else false)) {
            d.f[5] = 0;
            const wake_delta = p.sub(d.pt[0]);
            const wake_len = wake_delta.len();
            const wake_dir = if (wake_len > 1.0) wake_delta.angle() else (if (c.pos(g, e)) |ps| ps.face else 0);
            g.emit(.{ .area = .{ .p = p, .dir = wake_dir, .radius = e_def.radius, .a = e_def, .src = e, .variant = 1 } });
            if (wake_len > 20.0) g.emit(.{ .area = .{ .p = d.pt[0].lerp(p, 0.5), .dir = wake_dir, .radius = @max(wake_len * 0.5, 60.0), .a = e_def, .src = e, .variant = 2 } });
        }
    }
    c.tickDown(&d.f[0], c.dt);
    if (d.f[1] > 0) {
        c.tickDown(&d.f[1], c.dt);
        shareWToTouchedAllies(g, e, h);
    }
    if (d.f[2] > 0) {
        c.tickDown(&d.f[2], c.dt);
        d.f[3] += c.dt;
        while (d.u[5] < 4 and (d.f[3] >= K.r_iv or d.f[2] <= 0)) {
            d.f[3] -= K.r_iv;
            d.u[5] += 1;
            const st = c.st(g, e) orelse break;
            const r_def = &c.data.hero(h.kind).abilities[3];
            const rk: f32 = @floatFromInt(@max(1, d.u[4]) - 1);
            if (d.u[5] < 4) {
                _ = c.circleHit(g, e, p, r_def.radius, r_def, 15.0 + 15.0 * rk + 0.28 * st.ad, .{}, .{});
            } else {
                const targets = c.effect.queryCircle(g, e, team, p, r_def.radius, .{});
                const hit_count = c.strikeList(g, e, targets, r_def, 125.0 + 100.0 * rk + 1.20 * st.ad, .{});
                for (targets.slice()) |dst| if (!c.kits.realmIsolated(g, e, dst)) c.displaceUnit(g, dst, p, -K.r_pull);
                g.emit(.{ .area = .{ .p = p, .dir = 0, .radius = r_def.radius, .a = r_def, .src = e, .push = -K.r_pull, .variant = 1 } });
                if (hit_count > 0) {
                    const base_heal = 70.0 + 45.0 * rk + 0.35 * st.ad + d.f[4] * 0.20;
                    _ = c.healUnit(g, e, e, base_heal);
                    if (team < 2) for (g.heroes[team]) |ally| if (!ally.eql(e) and g.aliveUnit(ally) != null and c.posOf(g, ally).dist(p) <= r_def.radius + 100.0) {
                        _ = c.healUnit(g, e, ally, base_heal);
                        g.fx(c.posOf(g, ally), .{ .kind = .ring, .dur = 0.45, .radius = 110, .color = c.style.vfx_pal.aqua });
                    };
                }
                d.f[2] = 0;
                break;
            }
        }
    }
}
fn shareWToTouchedAllies(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const u = c.unit(g, e) orelse return;
    if (u.team >= 2) return;
    const pos = c.posOf(g, e);
    const ms_pct = 0.15 + 0.025 * @as(f32, @floatFromInt(@max(1, d.u[3]) - 1));
    for (g.heroes[u.team]) |ally| {
        if (ally.eql(e) or g.aliveUnit(ally) == null) continue;
        const ah = c.hero(g, ally) orelse continue;
        const bit: u8 = @as(u8, 1) << @intCast(ah.slot & 7);
        if ((d.u[6] & bit) != 0) continue;
        const au = c.unit(g, ally) orelse continue;
        if (c.posOf(g, ally).dist(pos) > K.w_rad + u.radius + au.radius) continue;
        d.u[6] |= bit;
        c.addBuff(g, ally, .{ .kind = .ms, .value = ms_pct, .time = K.w_ally, .src = e });
        c.addBuff(g, ally, .{ .kind = .stats, .stats = .{ .armor = 90, .mr = 40 }, .time = K.w_ally, .src = e });
        g.fx(c.posOf(g, ally), .{ .kind = .ring, .dur = 0.4, .radius = 90, .color = c.data.hero(h.kind).color });
    }
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const p = c.posOf(g, e);
    const dir = c.dirTo(p, ctx.cursor);
    switch (ctx.spell.origin_slot) {
        0 => {
            _ = c.rectHit(g, e, p, dir.angle(), ctx.spell.def.range, ctx.spell.def.radius, ctx.spell.def, ctx.dmg, .{});
            d.f[0] = K.q_dur;
            d.u[2] = ctx.spell.rank;
            g.emit(.{ .area = .{ .p = p, .dir = dir.angle(), .radius = ctx.spell.def.range, .a = ctx.spell.def, .src = e, .variant = 0 } });
        },
        1 => {
            d.f[1] = K.w_dur;
            d.u[3] = ctx.spell.rank;
            d.u[6] = 0;
            shareWToTouchedAllies(g, e, h);
            g.emit(.{ .area = .{ .p = p, .dir = 0, .radius = K.w_rad, .a = ctx.spell.def, .src = e, .variant = 0 } });
        },
        2 => {
            ensureECharges(g, e, h);
            var dash_target = ctx.cursor;
            const near = c.nearestEnemy(g, e, ctx.cursor, 220.0);
            if (!near.isNone()) {
                const tp = c.posOf(g, near);
                if (tp.dist(p) <= ctx.spell.def.range) {
                    const dest = tp.add(c.dirTo(p, tp).mul(160.0));
                    dash_target = p.add(c.dirTo(p, dest).mul(@min(ctx.spell.def.range, dest.dist(p))));
                }
            }
            if (c.dashUnit(g, e, .{ .cursor = dash_target, .range = ctx.spell.def.range, .speed = ctx.spell.def.speed, .wall_mode = .cross_if_landable })) if (c.mov(g, e)) |m| if (m.dash_t > 0) {
                const delta = m.dash_vel.mul(m.dash_t);
                d.f[5..7].* = .{ 1.0, ctx.dmg };
                d.pt[0..2].* = .{ p, p };
                d.ent = @splat(.none);
                g.emit(.{ .area = .{ .p = p, .dir = if (delta.len() > 1.0) delta.angle() else dir.angle(), .radius = 120.0, .a = ctx.spell.def, .src = e, .variant = 0 } });
            };
        },
        3 => {
            d.f[2..5].* = .{ K.r_dur, 0, 0 };
            d.u[4..6].* = .{ ctx.spell.rank, 0 };
            g.emit(.{ .area = .{ .p = p, .dir = 0, .radius = ctx.spell.def.radius, .a = ctx.spell.def, .src = e, .variant = 0 } });
        },
        else => {},
    }
}

fn go(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}
test "nilah Q range+cone, W dodge+magic reduction, E 2 charges, and R pull+heal" {
    const eq = c.std.testing.expectEqual;
    const expect = c.std.testing.expect;
    var r = try c.Rig.init(.nilah);
    defer r.deinit();
    r.maxFoe();
    const spot: c.Vec2 = .{ .x = 6400, .y = 7000 };
    const foe_spot: c.Vec2 = .{ .x = 6700, .y = 7000 };
    r.meAt(spot.x, spot.y);
    r.foeAt(foe_spot.x, foe_spot.y);
    const h = c.hero(r.g, r.me).?;
    try eq(@as(u8, 2), h.spell.charges[2].charges);
    const foe_hp0 = r.foeHp(r.foe);
    go(&r, 0, foe_spot, 0.05);
    try expect(r.hasFx(.telegraph_rect));
    r.run(0.30);
    try expect(r.foeHp(r.foe) < foe_hp0);
    try eq(@as(f32, 125.0), extraRange(h));
    go(&r, 1, spot, 0.1);
    const p_hp0 = r.myHp();
    r.g.hit(.{ .src = r.foe, .dst = r.me, .amount = 100, .dtype = .physical, .flags = .{ .basic = true } });
    r.tick();
    try eq(p_hp0, r.myHp());
    try eq(@as(f32, 0.75), damageMult(r.g, r.me, h, .magic));
    go(&r, 2, foe_spot, 0.5);
    try eq(@as(u8, 1), h.spell.charges[2].charges);
    try eq(@as(f32, 0.0), h.kit.dyn.f[5]);
    c.hp(r.g, r.me).?.hp = 400;
    r.meAt(spot.x, spot.y);
    r.foeAt(6750, 7000);
    go(&r, 3, spot, 0.05);
    try expect(r.hasFx(.telegraph_ring));
    r.run(1.35);
    try expect(r.myHp() > 400 and r.foePos().dist(spot) < 350.0);
}
