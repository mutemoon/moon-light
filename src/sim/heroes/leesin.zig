const c = @import("common.zig");

const K = .{ .q_m = @as(f32, 101.0), .e_m = @as(f32, 203.0), .r_f = @as(f32, 204.0), .r_c = @as(f32, 205.0), .q_r = @as(f32, 1100.0), .q2_r = @as(f32, 1300.0), .w_r = @as(f32, 700.0), .e_rad = @as(f32, 425.0), .r_r = @as(f32, 375.0) };

pub const def: c.data.HeroDef = .{
    .name = "李青",
    .title = "盲僧",
    .role = "近战 · 战士刺杀",
    .lore = "心眼观万象，双拳破风雷；一脚定乾坤，进退皆从容。",
    .passive = .{ "疾风骤雨", "施放技能后下 2 次普攻获得 40% 攻速加成、额外物理伤害并回复能量" },
    .base = .{ .hp = 645, .mp = 200, .hp_regen = 1.5, .mp_regen = 0, .ad = 66, .armor = 36, .mr = 32, .attack_speed = 0.651, .ms = 345, .range = 150 },
    .per = .{ .hp = 108, .mp = 0, .hp_regen = 0.14, .mp_regen = 0, .ad = 3.7, .armor = 4.9, .mr = 2.05, .as_pct = 0.03 },
    .projectile_speed = 0,
    .visual_base = .sett,
    .resource = .energy,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .boots, .eclipse, .steelcaps, .sundered_sky, .black_cleaver, .deaths_dance, .steraks_gage },
    .abilities = .{
        .{ .name = "天音波 / 回音击", .desc = "一段发射音波定位并伤害敌人；二段冲向被标记敌人，附带目标已损失生命值物理伤害", .kind = .special, .style = .bolt_phys, .cd = 10, .cd_per = 1, .mana = 50, .dmg = 55, .dmg_per = 20, .ad = 0.40, .dtype = .physical, .range = K.q_r, .radius = 65, .windup = 0.25, .recover = 0.08 },
        .{ .name = "金钟罩 / 铁布衫", .desc = "一段冲向友军或眼位并提供护盾（目标为英雄时共同获盾）；二段获得生命偷取与法术吸血", .kind = .special, .style = .buff_shield, .cd = 12, .mana = 50, .shield = 40, .shield_per = 40, .ad = 0.80, .range = K.w_r, .radius = K.w_r, .windup = 0, .recover = 0.05 },
        .{ .name = "天雷破 / 摧筋断骨", .desc = "一段震击周围造成魔法伤害并显露隐身；二段大幅减速命中敌人", .kind = .special, .style = .zone_magic, .cd = 9, .mana = 50, .dmg = 70, .dmg_per = 45, .ad = 1.0, .dtype = .magic, .range = K.e_rad, .radius = K.e_rad, .windup = 0.25, .recover = 0.08 },
        .{ .name = "猛龙摆尾", .desc = "强力回旋踢击退敌方目标约 600 码造成高额物理伤害；被击退目标碰撞其他敌人造成伤害并击飞 0.5 秒", .kind = .special, .style = .ult_burst, .cd = 110, .cd_per = 25, .mana = 0, .dmg = 200, .dmg_per = 200, .ad = 2.0, .dtype = .physical, .range = K.r_r, .radius = K.r_r, .windup = 0.25, .recover = 0.12 },
    },
};

fn hasFlurry(h: *const c.comp.Hero) bool {
    return h.kit.dyn.stacks.count > 0 and h.kit.dyn.stacks.timer > 0;
}
fn findRTarget(g: *c.Game, src: c.Entity, cursor: ?c.Vec2) c.Entity {
    const pos = c.posOf(g, src);
    const team = c.teamOf(g, src);
    var best_hero: c.Entity = .none;
    var hero_d: f32 = c.std.math.floatMax(f32);
    var best_unit: c.Entity = .none;
    var unit_d: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.targetable(r.e, team) or c.kits.realmIsolated(g, src, r.e)) continue;
        const ep = r.get(.pos).p;
        if (ep.dist(pos) - u.radius > K.r_r) continue;
        const score = if (cursor) |cur| ep.dist(cur) else ep.dist(pos);
        if (u.kind == .hero and score < hero_d) {
            hero_d = score;
            best_hero = r.e;
        } else if (u.kind != .hero and score < unit_d) {
            unit_d = score;
            best_unit = r.e;
        }
    }
    return if (!best_hero.isNone()) best_hero else best_unit;
}
const WTarget = struct { dash: bool = false, p: c.Vec2 = .{}, ally_hero: c.Entity = .none };
fn revealUnit(g: *c.Game, dst: c.Entity, dur: f32) void {
    if (c.unit(g, dst)) |tu| {
        tu.stealth = .none;
        tu.reveal = @max(tu.reveal, dur);
    }
}
fn findWTarget(g: *c.Game, src: c.Entity, pos: c.Vec2, cursor: c.Vec2) WTarget {
    const team = c.teamOf(g, src);
    var best_d: f32 = 280.0;
    var out: WTarget = .{ .p = pos };
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != team or u.kind.structure() or r.e.eql(src)) continue;
        const ep = r.get(.pos).p;
        if (ep.dist(pos) > K.w_r) continue;
        const cd = ep.dist(cursor);
        if (cd < best_d) {
            best_d = cd;
            out = .{ .dash = true, .p = ep, .ally_hero = if (u.kind == .hero) r.e else .none };
        }
    }
    for (g.wards.list) |w| if (w.active and w.p.dist(pos) <= K.w_r and w.p.dist(cursor) < best_d) {
        best_d = w.p.dist(cursor);
        out = .{ .dash = true, .p = w.p, .ally_hero = .none };
    };
    return out;
}
fn markerBuff(g: *c.Game, src: c.Entity, dst: c.Entity, val: f32, dur: ?f32) void {
    const bf = c.buf(g, dst) orelse return;
    var changed = false;
    for (&bf.list) |*x| if (x.kind == .stats and x.src.eql(src) and @abs(x.value - val) < 0.02) {
        if (dur) |t| {
            x.time = t;
            x.dur = t;
            return;
        }
        x.* = .{};
        changed = true;
    };
    if (dur) |t| bf.add(.{ .kind = .stats, .value = val, .time = t, .dur = t, .src = src }) else if (changed) bf.settle();
}
fn hasMarkerBuff(g: *c.Game, src: c.Entity, dst: c.Entity, val: f32) bool {
    const bf = c.buf(g, dst) orelse return false;
    for (bf.list) |x| if (x.kind == .stats and x.src.eql(src) and @abs(x.value - val) < 0.02) return true;
    return false;
}
fn applyLeeShield(g: *c.Game, src: c.Entity, dst: c.Entity, amount: f32, dur: f32) void {
    c.shieldUnit(g, dst, amount, dur);
    const bf = c.buf(g, dst) orelse return;
    for (&bf.list) |*x| if (x.kind == .shield and x.src.isNone() and @abs(x.time - dur) < 0.02) {
        x.src = src;
        x.dur = dur;
        break;
    };
}
fn resolveRKickCollisions(g: *c.Game, e: c.Entity, d: *c.kits.DynState) void {
    const tgt = d.ent[2];
    if (tgt.isNone()) return;
    if (g.aliveUnit(tgt) == null) {
        d.ent[2] = .none;
        return;
    }
    const tp = c.posOf(g, tgt);
    const coll_dmg = 100.0 * @as(f32, @floatFromInt(@max(@as(u8, 1), d.u[4]))) + 1.0 * (if (c.st(g, e)) |st| st.ad else 0.0);
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), tp, 90.0, .{ .exclude = tgt }).slice()) |other| {
        if (hasMarkerBuff(g, e, other, K.r_c)) continue;
        markerBuff(g, e, other, K.r_c, 0.8);
        g.hit(.{ .src = e, .dst = other, .amount = coll_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = def.abilities[3].style, .variant = 2 });
        _ = c.applyCc(g, e, other, .knockup, 0.5, 1.0);
        g.emit(.{ .area = .{ .p = c.posOf(g, other), .dir = c.dirTo(tp, c.posOf(g, other)).angle(), .radius = 140, .a = &def.abilities[3], .src = e, .variant = 2 } });
    }
    const m_opt = c.mov(g, tgt);
    if (m_opt == null or m_opt.?.dash_t <= 0) {
        markerBuff(g, e, tgt, K.r_f, null);
        d.ent[2] = .none;
    }
}
fn triggerQ2Impact(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) void {
    const d = c.dyn(h);
    d.u[0] = 0;
    d.f[10] = 0;
    d.ent[1] = .none;
    if (g.aliveUnit(target) == null) return;
    markerBuff(g, e, target, K.q_m, null);
    const st = c.st(g, e).?.*;
    const thp = c.hp(g, target) orelse return;
    const rank = @max(@as(u8, 1), d.u[1]);
    const dmg = (55.0 + 20.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.40 * st.ad) + @max(0.0, thp.max - thp.hp) * (0.05 + 0.01 * @as(f32, @floatFromInt(rank)));
    const tpos = c.posOf(g, target);
    g.hit(.{ .src = e, .dst = target, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = def.abilities[0].style, .variant = 2 });
    g.emit(.{ .area = .{ .p = tpos, .dir = c.dirTo(c.posOf(g, e), tpos).angle(), .radius = 130, .a = &def.abilities[0], .src = e, .variant = 2 } });
}
fn startRecast(h: *c.comp.Hero, slot: u8, base: usize) void {
    const d = c.dyn(h);
    d.f[base..][0..3].* = .{ 3.0, h.cd[slot], 0 };
    h.cd[slot] = 0;
}
fn clearRecast(d: *c.kits.DynState, base: usize) void {
    d.f[base..][0..3].* = .{ 0, 0, 0 };
}
fn tickRecastWindow(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, base: usize) void {
    const d = c.dyn(h);
    if (d.f[base] <= 0 or h.cast.slot == slot) return;
    d.f[base] -= c.dt;
    d.f[base + 2] += c.dt;
    if (d.f[base] <= 0 or (slot == 0 and g.aliveUnit(d.ent[1]) == null)) {
        if (slot == 0 and !d.ent[1].isNone()) {
            markerBuff(g, e, d.ent[1], K.q_m, null);
            d.ent[1] = .none;
        }
        h.cd[slot] = @max(0.0, d.f[base + 1] - d.f[base + 2]);
        clearRecast(d, base);
    }
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (hasFlurry(h)) s.as_pct += 0.40;
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return if (slot < 3 and c.dynConst(h).f[@as(usize, slot) * 3] > 0) 25.0 else c.slotMana(h, slot);
}
pub fn castWindup(h: *const c.comp.Hero, slot: u8) ?f32 {
    const d = c.dynConst(h);
    if (slot == 0 and d.f[0] > 0) return 0.0;
    if (slot == 2 and d.f[6] > 0) return 0.10;
    return null;
}
pub fn castVariant(h: *const c.comp.Hero, slot: u8) u8 {
    return if (slot < 3) (if (c.dynConst(h).f[@as(usize, slot) * 3] > 0) @as(u8, 2) else 1) else if (slot == 3) 1 else 0;
}
pub fn canCastDuringDash(_: *const c.comp.Hero, slot: u8) bool {
    return slot == 1 or slot == 3;
}
pub fn onAbilityCast(_: *c.Game, _: c.Entity, h: *c.comp.Hero, _: u8) void {
    h.kit.dyn.stacks.count = 2;
    h.kit.dyn.stacks.timer = 3.0;
}
pub fn empoweredAttack(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return hasFlurry(h);
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    return if (hasFlurry(h)) .{ .extra_phys = 12.0 + 0.15 * c.st(g, e).?.ad } else .{};
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, _: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    if (!hasFlurry(h)) return;
    _ = h.kit.dyn.stacks.consume(1);
    h.mp = @min(c.st(g, e).?.mp, h.mp + 15.0);
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    const d = c.dynConst(h);
    if (slot == 0 and d.f[0] > 0) {
        if (g.aliveUnit(d.ent[1]) == null) return false;
        return c.posOf(g, e).dist(c.posOf(g, d.ent[1])) <= K.q2_r;
    }
    return slot != 3 or !findRTarget(g, e, cursor).isNone();
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    const d = c.dyn(h);
    if (!flags.ability or d.ent[0].isNone()) return;
    const qp = d.ent[0];
    for (g.w.dead.items) |de| {
        if (de.eql(qp)) break;
    } else return;
    const proj = g.w.get(qp, .proj) orelse return;
    const ppos = c.pos(g, qp) orelse return;
    const dpos = c.pos(g, dst) orelse return;
    if (ppos.p.dist(dpos.p) > proj.width + tu.radius + proj.speed * c.dt + 4.0) return;
    d.ent[0] = .none;
    revealUnit(g, dst, 3.0);
    markerBuff(g, src, dst, K.q_m, 3.0);
    g.emit(.{ .area = .{ .p = dpos.p, .dir = c.dirTo(c.posOf(g, src), dpos.p).angle(), .radius = 120, .a = &def.abilities[0], .src = src, .variant = 1 } });
    d.ent[1] = dst;
    startRecast(h, 0, 0);
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const pos = c.posOf(ctx.g, ctx.e);
    const team = c.teamOf(ctx.g, ctx.e);
    switch (ctx.slot) {
        0 => if (d.f[0] <= 0) {
            d.u[1] = ctx.spell.rank;
            d.ent[0] = c.fireBolt(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, 55.0 + 20.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + 0.40 * ctx.stats.ad, 1800.0, K.q_r, 65.0, false);
        } else {
            const target = d.ent[1];
            clearRecast(d, 0);
            d.u[1] = ctx.spell.rank;
            if (ctx.g.aliveUnit(target) == null) {
                d.ent[1] = .none;
                return;
            }
            if (c.dashUnit(ctx.g, ctx.e, .{ .cursor = c.posOf(ctx.g, target), .range = K.q2_r, .speed = 2000.0, .wall_mode = .free })) {
                d.u[0] = 1;
                d.f[10] = 0.85;
            } else triggerQ2Impact(ctx.g, ctx.e, ctx.h, target);
        },
        1 => if (d.f[3] <= 0) {
            const wt = findWTarget(ctx.g, ctx.e, pos, ctx.cursor);
            if (wt.dash) _ = c.dashUnit(ctx.g, ctx.e, .{ .cursor = wt.p, .range = K.w_r, .speed = 1800.0, .wall_mode = .cross_if_landable });
            const shield_amt = 40.0 * @as(f32, @floatFromInt(ctx.spell.rank)) + 0.80 * ctx.stats.ad;
            applyLeeShield(ctx.g, ctx.e, ctx.e, shield_amt, 2.0);
            if (!wt.ally_hero.isNone()) applyLeeShield(ctx.g, ctx.e, wt.ally_hero, shield_amt, 2.0);
            ctx.g.emit(.{ .area = .{ .p = wt.p, .dir = c.dirTo(pos, wt.p).angle(), .radius = 140, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });
            d.u[2] = ctx.spell.rank;
            startRecast(ctx.h, 1, 3);
        } else {
            clearRecast(d, 3);
            d.f[11] = 4.0;
            const rk: f32 = @floatFromInt(ctx.spell.rank -| 1);
            c.addBuff(ctx.g, ctx.e, .{ .kind = .stats, .stats = .{ .lifesteal = 0.10 + 0.04 * rk, .omnivamp = 0.05 + 0.02 * rk }, .time = 4.0 });
            ctx.g.emit(.{ .area = .{ .p = pos, .dir = if (c.pos(ctx.g, ctx.e)) |ps| ps.face else 0, .radius = 120, .a = ctx.spell.def, .src = ctx.e, .variant = 2 } });
        },
        2 => if (d.f[6] <= 0) {
            const e_dmg = 70.0 + 45.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + 1.0 * ctx.stats.ad;
            const hits = c.effect.queryCircle(ctx.g, ctx.e, team, pos, K.e_rad, .{});
            for (hits.slice()) |dst| {
                ctx.g.hit(.{ .src = ctx.e, .dst = dst, .amount = e_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style, .variant = 1 });
                revealUnit(ctx.g, dst, 4.0);
                markerBuff(ctx.g, ctx.e, dst, K.e_m, 3.0);
            }
            ctx.g.emit(.{ .area = .{ .p = pos, .dir = if (c.pos(ctx.g, ctx.e)) |ps| ps.face else 0, .radius = K.e_rad, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });
            if (hits.len > 0) {
                d.f[9] = ctx.g.time;
                d.u[3] = ctx.spell.rank;
                startRecast(ctx.h, 2, 6);
            }
        } else {
            const e1_time = d.f[9];
            clearRecast(d, 6);
            const slow_amt = 0.20 + 0.10 * @as(f32, @floatFromInt(ctx.spell.rank -| 1));
            for (c.effect.queryCircle(ctx.g, ctx.e, team, pos, 550.0, .{}).slice()) |dst| {
                const marked = hasMarkerBuff(ctx.g, ctx.e, dst, K.e_m);
                const hit_recently = if (c.hp(ctx.g, dst)) |dhp| dhp.last_src.eql(ctx.e) and dhp.last_hit >= e1_time - 0.05 else false;
                if (!marked and !hit_recently) continue;
                markerBuff(ctx.g, ctx.e, dst, K.e_m, null);
                _ = c.applyCc(ctx.g, ctx.e, dst, .slow, 4.0, slow_amt);
                const dp = c.posOf(ctx.g, dst);
                ctx.g.emit(.{ .area = .{ .p = dp, .dir = c.dirTo(pos, dp).angle(), .radius = 140, .a = ctx.spell.def, .src = ctx.e, .variant = 2 } });
            }
        },
        3 => {
            const tgt = findRTarget(ctx.g, ctx.e, ctx.cursor);
            if (tgt.isNone()) return;
            const tpos = c.posOf(ctx.g, tgt);
            ctx.g.hit(.{ .src = ctx.e, .dst = tgt, .amount = 200.0 * @as(f32, @floatFromInt(ctx.spell.rank)) + 2.0 * ctx.stats.ad, .dtype = .physical, .flags = .{ .ability = true }, .style = ctx.spell.def.style, .variant = 1 });
            _ = c.applyCc(ctx.g, ctx.e, tgt, .stun, 0.25, 1.0);
            c.displaceUnit(ctx.g, tgt, pos, 600.0);
            if (c.mov(ctx.g, tgt)) |tm| if (tm.dash_t > 0) {
                tm.dash_arc_h = 1.5;
                markerBuff(ctx.g, ctx.e, tgt, K.r_f, tm.dash_t);
            };
            ctx.g.emit(.{ .area = .{ .p = tpos, .dir = c.dirTo(pos, tpos).angle(), .radius = 180, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });
            d.ent[2] = tgt;
            d.u[4] = ctx.spell.rank;
            resolveRKickCollisions(ctx.g, ctx.e, d);
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    d.stacks.tick(c.dt);
    c.tickDown(&d.f[11], c.dt);
    if (!d.ent[0].isNone() and g.w.get(d.ent[0], .proj) == null) d.ent[0] = .none;
    if (!d.ent[2].isNone()) resolveRKickCollisions(g, e, d);
    if (d.u[0] == 1) {
        d.f[10] -= c.dt;
        const m = c.mov(g, e).?;
        const target = d.ent[1];
        const close = if (g.aliveUnit(target) != null) c.posOf(g, e).dist(c.posOf(g, target)) <= 130.0 else true;
        if (m.dash_t <= 0 or close or d.f[10] <= 0) triggerQ2Impact(g, e, h, target);
    }
    for ([3]u8{ 0, 1, 2 }) |s| tickRecastWindow(g, e, h, s, @as(usize, s) * 3);
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const d = c.dynConst(ctx.h);
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        0 => if (d.f[0] > 0) c.aiTarget(ctx, K.q2_r - 50.0) else c.aiLead(ctx, K.q_r * 0.9, ctx.dist / 1800.0),
        3 => if (ctx.dist <= K.r_r - 15.0 and (ctx.ehp.hp < ctx.ehp.max * 0.55 or my_hp.hp < my_hp.max * 0.45)) ctx.cast(ctx.tp) else false,
        2 => if (ctx.dist <= K.e_rad * 0.9 or d.f[6] > 0) ctx.cast(ctx.p) else false,
        1 => if (ctx.dist <= 450.0 and (my_hp.hp < my_hp.max * 0.85 or d.f[3] > 0)) ctx.cast(ctx.p) else false,
        else => false,
    };
}

const expect = c.std.testing.expect;
fn go(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}
fn leeRig(fx: f32) !c.Rig {
    var r = try c.Rig.init(.leesin);
    r.maxFoe();
    r.foeAt(fx, 7000);
    r.run(0.05);
    r.fullMp();
    return r;
}

test "Lee Sin Passive: Flurry grants 2 AS charges and bonus damage after casting" {
    var r = try leeRig(6540);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    const base_as = c.st(r.g, r.me).?.as_pct;
    go(&r, 1, r.myPos(), 0.15);
    try expect(h.kit.dyn.stacks.count == 2 and empoweredAttack(r.g, r.me, h) and c.st(r.g, r.me).?.as_pct >= base_as + 0.39);
    const hp0 = r.foeHp(r.foe);
    r.attack(r.foe);
    r.run(1.5);
    r.stop();
    try expect(h.kit.dyn.stacks.count == 0 and r.foeHp(r.foe) < hp0 - 120.0);
}
test "Lee Sin Q: Sonic Wave marks target and Resonating Strike dashes with missing-HP damage" {
    var r = try leeRig(6950);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    const fhp = c.hp(r.g, r.foe).?;
    const hp0 = fhp.max * 0.6;
    fhp.hp = hp0;
    go(&r, 0, r.foePos(), 0.65);
    try expect(fhp.hp < hp0 and h.kit.dyn.f[0] > 1.8 and h.kit.dyn.ent[1].eql(r.foe) and hasMarkerBuff(r.g, r.me, r.foe, K.q_m) and h.cd[0] == 0);
    const hp_q2 = fhp.hp;
    go(&r, 0, r.foePos(), 0.55);
    try expect(r.myPos().dist(r.foePos()) < 200.0 and fhp.hp < hp_q2 and !hasMarkerBuff(r.g, r.me, r.foe, K.q_m) and h.cd[0] > 0);
}
test "Lee Sin W: Safeguard ward-hops and shields, Iron Will grants lifesteal and omnivamp" {
    var r = try leeRig(7600);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    r.g.command(r.me, .{ .place_ward = .{ .x = 6850, .y = 7000 } });
    r.tick();
    go(&r, 1, .{ .x = 6850, .y = 7000 }, 0.40);
    try expect(r.myPos().x > 6750.0 and c.hp(r.g, r.me).?.shield > 150.0 and h.kit.dyn.f[3] > 2.0 and h.cd[1] == 0);
    go(&r, 1, .{ .x = 6850, .y = 7000 }, 0.10);
    try expect(c.st(r.g, r.me).?.lifesteal >= 0.25 and c.st(r.g, r.me).?.omnivamp >= 0.12 and h.kit.dyn.f[11] > 3.5 and h.cd[1] > 0);
}
test "Lee Sin E: Tempest damages and reveals stealth, Cripple slows" {
    var r = try leeRig(6620);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    c.unit(r.g, r.foe).?.stealth = .invisible;
    const hp0 = r.foeHp(r.foe);
    go(&r, 2, r.foePos(), 0.35);
    try expect(r.foeHp(r.foe) < hp0 and c.unit(r.g, r.foe).?.stealth == .none and hasMarkerBuff(r.g, r.me, r.foe, K.e_m) and h.kit.dyn.f[6] > 2.0);
    go(&r, 2, r.foePos(), 0.25);
    try expect(r.hasBuff(r.foe, .slow) and !hasMarkerBuff(r.g, r.me, r.foe, K.e_m) and h.cd[2] > 0);
}
test "Lee Sin R: Dragon's Rage kicks target, bowls collided enemy, and knocks up" {
    var r = try leeRig(6580);
    defer r.deinit();
    const foe2 = r.g.heroes[1][1];
    r.maxLevel(foe2);
    r.g.teleport(foe2, .{ .x = 6850, .y = 7000 });
    r.tick();
    const hp1_0 = r.foeHp(r.foe);
    const hp2_0 = r.foeHp(foe2);
    go(&r, 3, r.foePos(), 0.35);
    try expect(c.mov(r.g, r.foe).?.dash_arc_h > 1.0 and hasMarkerBuff(r.g, r.me, r.foe, K.r_f));
    r.run(0.40);
    try expect(r.foePos().x > 6900.0 and r.foeHp(r.foe) < hp1_0 - 250.0 and r.foeHp(foe2) < hp2_0 - 120.0 and r.hasBuff(foe2, .knockup) and c.hero(r.g, r.me).?.cd[3] > 0);
}
