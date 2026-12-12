const c = @import("common.zig");

const K = .{ .w_r = 1400.0, .w_cook = 2.5, .r_r = 500.0, .w_mark = 10.0 };

pub const def: c.data.HeroDef = .{
    .name = "伊芙琳",
    .title = "痛苦之拥",
    .role = "刺客",
    .lore = "潜行于非战斗状态下的暗夜恶魔，在粉碎被魅惑的猎物前散播恐惧。",
    .passive = .{ "恶魔阴影", "脱战4秒后，生命值低于阈值时快速回复；6级后获得潜行隐形并强化鞭笞。" },
    .base = .{ .hp = 642, .mp = 315, .hp_regen = 8.5, .mp_regen = 1.6, .ad = 61, .armor = 37, .mr = 32, .attack_speed = 0.667, .ms = 335, .range = 125 },
    .per = .{ .hp = 98, .mp = 42, .hp_regen = 0.75, .mp_regen = 0.6, .ad = 3.0, .armor = 4.7, .mr = 2.05, .as_pct = 0.021 },
    .projectile_speed = 0,
    .visual_base = .mordekaiser,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .rabadons, .zhonyas, .riftmaker, .void_staff },
    .abilities = .{
        .{ .name = "Q", .desc = "射出飞刺标记首个命中的敌人，随后可向最近敌人施放最多3次免费重施刺击，对标记目标造成额外魔法伤害。", .kind = .special, .style = .bolt_magic, .cd = 4, .mana = 40, .dmg = 25, .dmg_per = 5, .ap = 0.25, .dtype = .magic, .range = 800, .radius = 55, .speed = 1800, .windup = 0.2, .recover = 0.05 },
        .{ .name = "W", .desc = "诅咒目标敌人5秒。在2.5秒前引爆诅咒会减速45%；在2.5秒或之后引爆会魅惑目标并削减魔抗。", .kind = .special, .style = .ult_control, .cd = 15, .cd_per = 1, .mana = 60, .dtype = .magic, .range = K.w_r, .windup = 0.2, .recover = 0.05 },
        .{ .name = "E", .desc = "突进攻击附近敌人造成魔法伤害及目标最大生命值伤害，并获得移速爆发。恶魔阴影会强化该攻击及其突进。", .kind = .special, .style = .dash_strike, .cd = 8, .mana = 40, .dmg = 60, .dmg_per = 30, .dtype = .magic, .range = 210, .speed = 1400, .windup = 0.15, .recover = 0.05 },
        .{ .name = "R", .desc = "短暂进入不可选中状态，释放前方月牙斩击造成巨额魔法伤害（对生命值低于30%的敌人造成2.4倍伤害），并向后闪现400码。", .kind = .special, .style = .ult_burst, .cd = 120, .cd_per = 20, .mana = 100, .dmg = 125, .dmg_per = 125, .ap = 0.75, .dtype = .magic, .range = K.r_r, .radius = 1.15, .windup = 0.35, .recover = 0.1 },
    },
};

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot == 3) return 100.0;
    if (slot > 3) return 0.0;
    return c.manaLinear(h.rank[slot], ([3]f32{ 40, 60, 40 })[slot], ([3]f32{ 5, 10, 5 })[slot]);
}
pub fn untargetable(g: *const c.Game, e: c.Entity, h: *const c.comp.Hero) bool {
    return c.unit(g, e).?.alive and (h.cast.slot == 3 or c.dynConst(h).f[3] > 0);
}
pub fn onIncomingCc(_: *const c.Game, _: c.Entity, h: *c.comp.Hero, _: c.data.Cc) bool {
    return h.cast.slot == 3 or c.dynConst(h).f[3] > 0;
}
fn breakShade(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    c.dyn(h).f[4] = 4.0;
    if (c.unit(g, e)) |u| u.stealth = .none;
}
pub fn onHurt(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: f32, _: f32, _: c.data.DamageType) void {
    breakShade(g, e, h);
}
pub fn onAbilityCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: u8) void {
    breakShade(g, e, h);
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, _: c.Entity) void {
    if (c.hero(g, e)) |h| breakShade(g, e, h);
}
fn syncMarkerBuff(g: *c.Game, src: c.Entity, dst: c.Entity, val_min: f32, val_max: f32, new_val: f32, time_rem: f32, fill_dur: f32) void {
    if (dst.isNone()) return;
    const b = c.buf(g, dst) orelse return;
    var updated = false;
    var cleared = false;
    for (&b.list) |*x| if (x.kind == .stats and x.src.eql(src) and x.value >= val_min and x.value <= val_max) {
        if (!updated and new_val > 0 and time_rem > 0) {
            x.value = new_val;
            x.time = time_rem;
            x.dur = fill_dur;
            updated = true;
        } else {
            x.* = .{};
            cleared = true;
        }
    };
    if (cleared) b.settle();
    if (new_val > 0 and time_rem > 0 and !updated) b.add(.{ .kind = .stats, .value = new_val, .time = time_rem, .dur = fill_dur, .src = src });
}
fn computeBackBlinkDest(g: *c.Game, e: c.Entity, p: c.Vec2, dir: c.Vec2) c.Vec2 {
    const back_dir = dir.mul(-1.0);
    var dist: f32 = 400;
    while (dist > 0 and !g.nav.walkable(p.add(back_dir.mul(dist)))) dist -= 25.0;
    return c.kits.clampPos(g, e, g.nav.snap(if (dist > 0) p.add(back_dir.mul(dist)) else p));
}
fn hitWhiplashTarget(g: *c.Game, e: c.Entity, dst: c.Entity, tu: *const c.comp.Unit, base: f32, pct: f32, st: c.data.Style) void {
    var hp_dmg = c.hp(g, dst).?.max * pct;
    if (tu.kind.wild()) hp_dmg = @min(hp_dmg, 450.0);
    g.hit(.{ .src = e, .dst = dst, .amount = base + hp_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = st });
}
fn clearMark(g: *c.Game, src: c.Entity, d: *c.kits.DynState, idx: usize) void {
    const lo: f32 = if (idx == 0) 0.5 else 9.5;
    const hi: f32 = if (idx == 0) 3.5 else 20.5;
    syncMarkerBuff(g, src, d.ent[idx], lo, hi, 0, 0, 0);
    d.ent[idx] = .none;
    d.u[idx] = 0;
    d.f[idx] = 0;
}
fn findNearHeroOrEnemy(g: *c.Game, e: c.Entity, p: c.Vec2, rad: f32) c.Entity {
    const fh = c.nearestHero(g, e, p, rad);
    return if (!fh.isNone()) fh else c.nearestEnemy(g, e, p, rad);
}
fn resolveWhiplashImpact(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[5] == 0) return;
    const empowered = d.u[5] == 2;
    const tgt = d.ent[1];
    const rank = @max(1, d.u[6]);
    d.u[5] = 0;
    d.ent[1] = .none;
    d.f[5] = 0;
    const p = c.posOf(g, e);
    const e_abi = c.abilityOf(h, 2);
    const st = c.st(g, e).?.*;
    const face = if (c.pos(g, e)) |pos| pos.face else 0.0;
    const alive_tgt = g.aliveUnit(tgt);
    const hit_p = if (alive_tgt != null) c.posOf(g, tgt) else p.add(c.Vec2.fromAngle(face).mul(70.0));
    const dir = if (alive_tgt != null and hit_p.dist(p) > 1.0) c.dirTo(p, hit_p) else c.Vec2.fromAngle(face);
    const r_idx: f32 = @floatFromInt(rank -| 1);
    const base = if (empowered) (85.0 + 35.0 * r_idx) else (60.0 + 30.0 * r_idx);
    const pct = if (empowered) (0.04 + 0.025 * (st.ap / 100.0)) else (0.03 + 0.015 * (st.ap / 100.0));
    g.emit(.{ .area = .{ .p = hit_p, .dir = dir.angle(), .radius = 160, .a = e_abi, .src = e, .variant = if (empowered) 2 else 1 } });
    if (alive_tgt) |tu| if (!tu.kind.structure() and !c.kits.realmIsolated(g, e, tgt)) hitWhiplashTarget(g, e, tgt, tu, base, pct, e_abi.style);
    if (empowered) for (c.effect.queryRect(g, e, c.teamOf(g, e), p, dir.angle(), 300, 75.0, .{ .exclude = tgt }).slice()) |dst| if (!c.kits.realmIsolated(g, e, dst)) hitWhiplashTarget(g, e, dst, c.unit(g, dst).?, base, pct, e_abi.style);
}
pub fn onDeath(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    clearMark(g, e, d, 0);
    clearMark(g, e, d, 2);
    d.* = .{};
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const u = c.unit(g, e).?;
    const hp = c.hp(g, e).?;
    const st = c.st(g, e).?.*;
    const p = c.posOf(g, e);
    if (d.u[7] == 0) {
        d.u[7] = 1;
        d.f[4] = 4.0;
    }
    if (h.cast.slot >= 4 or h.cast.t <= 0) d.u[4] = 0 else if (d.u[4] != h.cast.slot + 1) {
        d.u[4] = h.cast.slot + 1;
        const dir = c.dirTo(p, h.cast.at);
        const ang = dir.angle();
        const dur = h.cast.t + c.dt;
        if (h.cast.slot == 0) {
            const start = p.add(dir.mul(u.radius));
            g.fx(start, .{ .kind = .telegraph_rect, .dur = dur, .radius = 800, .width = def.abilities[0].radius, .dir = ang, .to = start.add(dir.mul(800)), .team = u.team, .color = c.style.vfx_pal.rose });
        } else if (h.cast.slot == 2) {
            const reach_r: f32 = if (d.u[3] != 0) 300 else 210;
            g.fx(p, .{ .kind = .telegraph_rect, .dur = dur, .radius = reach_r, .width = if (d.u[3] != 0) 75.0 else 50.0, .dir = ang, .to = p.add(dir.mul(reach_r)), .team = u.team, .color = c.style.vfx_pal.shadow });
        } else if (h.cast.slot == 3) {
            g.fx(p, .{ .kind = .telegraph_cone, .dur = dur, .radius = K.r_r, .width = 1.15, .dir = ang, .team = u.team, .color = c.style.vfx_pal.shadow });
            g.emit(.{ .area = .{ .p = computeBackBlinkDest(g, e, p, dir), .dir = ang, .radius = 85.0, .a = &def.abilities[3], .src = e, .variant = 3 } });
            d.f[6] = dur;
        }
    }
    c.tickDown(&d.f[6], c.dt);
    c.tickDown(&d.f[3], c.dt);
    if (d.u[5] > 0) {
        d.f[5] -= c.dt;
        if (c.mov(g, e).?.dash_t <= 0 or d.f[5] <= 0) resolveWhiplashImpact(g, e, h);
    }
    _ = d.recast.tick(c.dt);
    if (d.f[0] > 0) {
        d.f[0] -= c.dt;
        if (d.f[0] <= 0 or g.aliveUnit(d.ent[0]) == null) clearMark(g, e, d, 0);
    }
    if (c.tickWindow(&d.f[1])) d.u[1] = 0;
    if (d.u[2] > 0) {
        if (g.aliveUnit(d.ent[2]) == null) clearMark(g, e, d, 2) else {
            const prev_t = d.f[2];
            d.f[2] += c.dt;
            if (prev_t < K.w_cook and d.f[2] >= K.w_cook) {
                syncMarkerBuff(g, e, d.ent[2], 9.5, 20.5, 20.0, @max(0.1, 5.0 - d.f[2]), 0);
                const tp = c.posOf(g, d.ent[2]);
                g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(tp, p).angle(), .radius = 95.0, .a = c.abilityOf(h, 1), .src = e, .variant = 1 } });
            }
            if (d.f[2] >= 5.0) clearMark(g, e, d, 2);
        }
    }
    if (h.rank[3] > 0 and h.cd[3] <= 0) {
        var eq = g.w.query(&.{ .unit, .pos, .health, .buffs });
        while (eq.next()) |row| {
            const eu = row.get(.unit);
            if (!eu.alive or eu.kind != .hero or eu.team == u.team or c.kits.realmIsolated(g, e, row.e)) continue;
            const ehp = row.get(.health);
            const in_exec = ehp.hp < ehp.max * 0.30 and row.get(.pos).p.dist(p) <= K.r_r * 2.5;
            syncMarkerBuff(g, e, row.e, 29.5, 30.5, if (in_exec) 30.0 else 0, 0.25, 0);
        }
    }
    if (d.f[4] > 0) {
        d.f[4] = @max(0.0, d.f[4] - c.dt);
        if (u.stealth == .camouflage) u.stealth = .none;
    } else {
        if (d.u[3] == 0) {
            d.u[3] = 1;
            h.cd[2] = 0;
        }
        if (h.level >= 6 and u.reveal <= 0) u.stealth = .camouflage;
        const threshold = c.effect.levelLerp(h.level, 250.0, 630.0) + 2.50 * st.ap;
        if (hp.hp < threshold) {
            const before = hp.hp;
            hp.hp = @min(threshold, hp.hp + c.effect.levelLerp(h.level, 15.0, 165.0) * c.dt);
            h.healing_done += @max(0.0, hp.hp - before);
        }
    }
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    const d = c.dyn(h);
    if (slot != 0 or !d.recast.active()) return false;
    if (c.buf(g, e)) |b| if (c.effect.blocksCast(b)) return false;
    const p = c.posOf(g, e);
    const target = findNearHeroOrEnemy(g, e, p, 550);
    if (target.isNone()) return false;
    _ = d.recast.advance(4.0);
    breakShade(g, e, h);
    if (c.unit(g, e)) |u| u.reveal = 1.2;
    h.recall = 0;
    const tp = c.posOf(g, target);
    const dir = c.dirTo(p, tp);
    if (c.pos(g, e)) |pos| pos.face = dir.angle();
    const q_abi = c.abilityOf(h, 0);
    g.emit(.{ .area = .{ .p = p, .dir = dir.angle(), .radius = 550, .a = q_abi, .src = e, .variant = 1 } });
    _ = c.spawnLinear(g, e, tp, q_abi, q_abi.damage(h.rank[0], c.st(g, e).?.*), .{ .start = p.add(dir.mul(c.radiusOf(g, e) * 0.4)), .dir = dir, .speed = 2600, .range = 550, .width = 55.0, .pierce = true, .color = c.style.vfx_pal.rose, .vfx_slot = 0, .vfx_variant = 1 });
    return true;
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    const d = c.dyn(h);
    breakShade(g, src, h);
    if (flags.proc or tu.kind.structure()) return;
    const st = c.st(g, src).?.*;
    if (d.u[2] > 0 and d.ent[2].eql(dst)) {
        const cooked = d.f[2] >= K.w_cook;
        const w_rank = d.u[2];
        clearMark(g, src, d, 2);
        g.emit(.{ .area = .{ .p = c.posOf(g, dst), .dir = 0, .radius = 120.0, .a = c.abilityOf(h, 1), .src = src, .variant = if (cooked) 2 else 3 } });
        if (cooked) {
            _ = c.applyCc(g, src, dst, .charm, 1.25 + 0.25 * @as(f32, @floatFromInt(w_rank -| 1)), 0);
            const shred_pct = 0.35 + 0.025 * @as(f32, @floatFromInt(w_rank -| 1));
            if (c.st(g, dst)) |ts| if (c.hero(g, dst) == null) {
                ts.mr = @max(0.0, ts.mr * (1.0 - shred_pct));
            } else if (c.buf(g, dst)) |tb| tb.add(.{ .kind = .stats, .stats = .{ .mr = -ts.mr * shred_pct }, .time = 4.0, .src = src });
        } else _ = c.applyCc(g, src, dst, .slow, 0.75, 0.45);
    }
    if (d.u[0] > 0 and d.ent[0].eql(dst) and d.f[0] > 0) {
        d.u[0] -= 1;
        syncMarkerBuff(g, src, dst, 0.5, 3.5, @floatFromInt(d.u[0]), d.f[0], 0);
        if (d.u[0] == 0) {
            d.ent[0] = .none;
            d.f[0] = 0;
        }
        g.hit(.{ .src = src, .dst = dst, .amount = 15.0 + 10.0 * @as(f32, @floatFromInt(h.rank[0] -| 1)) + 0.25 * st.ap, .dtype = .magic, .flags = .{ .proc = true }, .style = .bolt_magic });
    } else if (d.u[1] > 0 and flags.ability) {
        d.u[1] = 0;
        d.f[1] = 0;
        d.ent[0] = dst;
        d.u[0] = 3;
        d.f[0] = 4.0;
        syncMarkerBuff(g, src, dst, 0.5, 3.5, 3.0, 4.0, 0);
        const dp = c.posOf(g, dst);
        g.emit(.{ .area = .{ .p = dp, .dir = c.dirTo(c.posOf(g, src), dp).angle(), .radius = 95.0, .a = c.abilityOf(h, 0), .src = src, .variant = 2 } });
    }
}
fn findAllureTarget(g: *c.Game, e: c.Entity, p: c.Vec2, cursor: c.Vec2) c.Entity {
    const team = c.teamOf(g, e);
    var best: [2]c.Entity = .{ .none, .none };
    var best_d: [2]f32 = .{ 380, 380 };
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.aimable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(p) > K.w_r + tu.radius) continue;
        const cd = tp.dist(cursor);
        const slot: usize = if (tu.kind == .hero) 0 else 1;
        if (cd < best_d[slot]) {
            best_d[slot] = cd;
            best[slot] = r.e;
        }
    }
    return if (!best[0].isNone()) best[0] else if (!best[1].isNone()) best[1] else findNearHeroOrEnemy(g, e, p, K.w_r);
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const p = c.posOf(ctx.g, ctx.e);
    const a = ctx.spell.def;
    if (ctx.slot == 0) {
        d.u[1] = 1;
        d.f[1] = 0.6;
        d.recast.arm(0, 4.0, 4);
        _ = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, a, ctx.dmg, .{ .speed = 1800, .range = 800, .pierce = false, .color = c.style.vfx_pal.rose, .vfx_slot = 0, .vfx_variant = 0 });
    } else if (ctx.slot == 1) {
        const tgt = findAllureTarget(ctx.g, ctx.e, p, ctx.cursor);
        if (tgt.isNone()) {
            ctx.h.cd[1] = 0;
            ctx.h.mp = @min(ctx.stats.mp, ctx.h.mp + manaCost(ctx.h, 1));
            return;
        }
        if (!d.ent[2].isNone() and !d.ent[2].eql(tgt)) syncMarkerBuff(ctx.g, ctx.e, d.ent[2], 9.5, 20.5, 0, 0, 0);
        d.ent[2] = tgt;
        d.f[2] = 0;
        d.u[2] = ctx.spell.rank;
        syncMarkerBuff(ctx.g, ctx.e, tgt, 9.5, 20.5, K.w_mark, K.w_cook + 0.05, K.w_cook + 0.05);
        ctx.g.fx(c.posOf(ctx.g, tgt), .{ .kind = .telegraph_ring, .dur = K.w_cook, .radius = 95, .team = c.teamOf(ctx.g, ctx.e), .color = c.style.vfx_pal.shadow });
    } else if (ctx.slot == 2) {
        const empowered = d.u[3] != 0;
        d.u[3] = 0;
        const reach_r: f32 = if (empowered) 300 else 210;
        const tgt = findNearHeroOrEnemy(ctx.g, ctx.e, p, reach_r);
        const dashed = c.dashUnit(ctx.g, ctx.e, .{ .cursor = if (!tgt.isNone()) c.posOf(ctx.g, tgt) else ctx.cursor, .range = reach_r, .speed = 1600, .wall_mode = .cross_if_landable });
        c.addMs(ctx.g, ctx.e, 0.30 + 0.05 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)), 2.0, false);
        d.u[5] = if (empowered) 2 else 1;
        d.ent[1] = tgt;
        d.u[6] = ctx.spell.rank;
        d.f[5] = 0.35;
        if (!dashed) resolveWhiplashImpact(ctx.g, ctx.e, ctx.h);
    } else if (ctx.slot == 3) {
        d.f[6] = 0;
        const dir = c.dirTo(p, ctx.cursor);
        const angle = dir.angle();
        const targets = c.effect.queryCone(ctx.g, ctx.e, c.teamOf(ctx.g, ctx.e), p, angle, K.r_r, 1.15, .{});
        ctx.g.emit(.{ .area = .{ .p = p, .dir = angle, .radius = K.r_r, .a = a, .src = ctx.e, .variant = 1 } });
        for (targets.slice()) |dst| {
            if (c.kits.realmIsolated(ctx.g, ctx.e, dst)) continue;
            syncMarkerBuff(ctx.g, ctx.e, dst, 29.5, 30.5, 0, 0, 0);
            const thp = c.hp(ctx.g, dst).?;
            ctx.g.hit(.{ .src = ctx.e, .dst = dst, .amount = ctx.dmg * (if (thp.hp < thp.max * 0.30) @as(f32, 2.4) else 1.0), .dtype = .magic, .flags = .{ .ability = true }, .style = a.style });
        }
        const dest = computeBackBlinkDest(ctx.g, ctx.e, p, dir);
        const pos = c.pos(ctx.g, ctx.e).?;
        pos.p = dest;
        pos.prev = dest;
        if (c.mov(ctx.g, ctx.e)) |m| c.movement.stop(m);
        ctx.g.emit(.{ .area = .{ .p = dest, .dir = angle, .radius = 120.0, .a = a, .src = ctx.e, .variant = 2 } });
        d.f[3] = 0.22;
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const d = c.dynConst(ctx.h);
    if (ctx.slot == 1 and c.aiTarget(ctx, K.w_r * 0.9)) return true;
    if (ctx.slot == 0 and d.recast.active() and c.aiTarget(ctx, 550)) return true;
    if (d.u[2] > 0 and d.f[2] < K.w_cook and ctx.ehp.hp > ctx.ehp.max * 0.30 and ctx.slot != 1) return false;
    if (ctx.slot == 3) {
        const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
        return if (ctx.dist <= K.r_r * 0.9 and (ctx.ehp.hp < ctx.ehp.max * 0.45 or my_hp.hp < my_hp.max * 0.35)) ctx.cast(ctx.tp) else false;
    }
    return c.standardAiCombo(ctx);
}

test "evelynn kit mechanics: Demon Shade camouflage/regen, Q dart+3 spikes, W charm/MR shred, E %HP, R 2.4x execute+blink" {
    var r = try c.Rig.init(.evelynn);
    defer r.deinit();
    r.maxFoe();
    r.foeAt(r.myPos().x + 400, r.myPos().y);
    const php = c.hp(r.g, r.me).?;
    const fhp = c.hp(r.g, r.foe).?;
    const d = &c.hero(r.g, r.me).?.kit.dyn;
    php.hp = 200;
    d.f[4] = 0.05;
    r.run(0.5);
    try c.std.testing.expect(c.unit(r.g, r.me).?.stealth == .camouflage and php.hp > 200);
    const mr0 = c.st(r.g, r.foe).?.mr;
    var hp0 = fhp.hp;
    r.cast(1, r.foePos());
    r.run(0.25);
    const saw_w = for (c.buf(r.g, r.foe).?.list) |bx| {
        if (bx.kind == .stats and @abs(bx.value - K.w_mark) < 0.05 and bx.dur > 2.4 and bx.dur < 2.7) break true;
    } else false;
    try c.std.testing.expect(r.hasFx(.telegraph_ring) and saw_w);
    r.run(2.55);
    r.cast(0, r.foePos());
    r.run(0.05);
    try c.std.testing.expect(r.hasFx(.telegraph_rect));
    r.run(0.4);
    try c.std.testing.expect(r.hasBuff(r.foe, .charm) and c.st(r.g, r.foe).?.mr < mr0);
    for (0..3) |_| r.cast(0, r.foePos());
    r.run(0.25);
    try c.std.testing.expect(fhp.hp < hp0 and d.u[0] == 0);
    r.g.teleport(r.foe, r.myPos().add(.{ .x = 180, .y = 0 }));
    r.tick();
    hp0 = fhp.hp;
    r.cast(2, r.foePos());
    r.run(0.3);
    try c.std.testing.expect(fhp.hp < hp0 and r.hasBuff(r.me, .ms));
    fhp.hp = fhp.max * 0.25;
    const rx0 = r.myPos().x;
    r.foeAt(rx0 + 250, r.myPos().y);
    r.cast(3, r.foePos());
    r.tick();
    try c.std.testing.expect(c.kits.untargetable(r.g, r.me) and r.hasFx(.telegraph_cone));
    r.run(0.5);
    try c.std.testing.expect(r.myPos().x < rx0 - 300 and (!c.unit(r.g, r.foe).?.alive or fhp.hp < fhp.max * 0.15));
}
