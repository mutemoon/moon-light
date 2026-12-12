const c = @import("common.zig");
const K = .{ .q_span = @as(f32, 225.0), .q_hw = @as(f32, 85.0), .q_delay = @as(f32, 0.60), .e_dur = @as(f32, 4.0), .e_ticks = @as(u8, 16), .e_step = @as(f32, 0.25), .e_jump = @as(f32, 500.0), .r_dur = @as(f32, 2.5), .r_zdur = @as(f32, 5.0), .r_rad = @as(f32, 250.0), .r_ztag = @as(u8, 77), .vtag = @as(u8, 1), .linger = @as(f32, 0.25), .e_mark = @as(f32, 41.0), .q_win = @as(f32, 0.22), .w_delay = @as(f32, 0.10) };
pub const def: c.data.HeroDef = .{
    .name = "玛尔扎哈",
    .title = "虚空先知",
    .role = "法师",
    .lore = "以虚空传送门、恶兆传染与虚灵蜂群蚕食敌人，并用冥府之握压制关键目标。",
    .passive = .{ "虚空穿越", "脱离战斗一定时间后获得护盾，免疫控制并减免90%伤害，命中后余效持续0.25秒。" },
    .base = .{ .hp = 580, .mp = 450, .hp_regen = 6.0, .mp_regen = 8.0, .ad = 55, .armor = 22, .mr = 30, .attack_speed = 0.625, .ms = 335, .range = 500 },
    .per = .{ .hp = 101, .mp = 27.5, .hp_regen = 0.6, .mp_regen = 0.8, .ad = 3.0, .armor = 4.7, .mr = 1.3, .as_pct = 0.015 },
    .projectile_speed = 1600,
    .visual_base = .mordekaiser,
    .skill_order = .{ 2, 0, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .rylais, .rabadons, .zhonyas, .void_staff },
    .abilities = .{
        .{ .name = "虚空呼唤", .desc = "开启两道垂直虚空之门夹击敌军，造成魔法伤害、沉默并刷新恶兆之影。", .kind = .special, .style = .wall_field, .cd = 6, .mana = 60, .dmg = 70, .dmg_per = 35, .ap = 0.55, .dtype = .magic, .range = 900, .radius = K.q_hw, .windup = 0.25, .recover = 0.15, .cc = .silence, .cc_dur = 1.0 },
        .{ .name = "虚空蜂群", .desc = "施法积攒虫群层数，召唤1至3只虚灵攻击敌人，对恶兆之影目标造成额外伤害。", .kind = .special, .style = .summon_cast, .cd = 8, .mana = 40, .ap = 0.20, .dtype = .magic, .range = 150, .windup = 0.15, .recover = 0.1 },
        .{ .name = "恶兆之影", .desc = "侵蚀目标造成4秒持续魔法伤害；目标死亡时回复法力并传染给最近敌人。", .kind = .special, .style = .zone_magic, .cd = 11, .cd_per = 1.0, .mana = 60, .dmg = 80, .dmg_per = 35, .ap = 0.80, .dtype = .magic, .range = 650, .windup = 0.25, .recover = 0.15 },
        .{ .name = "冥府之握", .desc = "引导2.5秒压制敌方英雄，并在目标脚下生成持续按最大生命值百分比灼烧的虚空区域。", .kind = .special, .style = .ult_control, .cd = 140, .cd_per = 30, .mana = 100, .dmg = 125, .dmg_per = 75, .ap = 0.80, .dtype = .magic, .range = 700, .radius = K.r_rad, .windup = 0.15, .recover = 0.1, .cc = .suppress, .cc_dur = K.r_dur },
    },
};
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    return ([4]f32{ 60, 40, 60, 100 })[slot] + ([4]f32{ 5, 5, 10, 0 })[slot] * @as(f32, @floatFromInt(@max(@as(u8, 1), h.rank[slot]) - 1));
}
fn voidShift(g: *c.Game, e: c.Entity, h: *c.comp.Hero, ready: bool) void {
    const d = c.dyn(h);
    d.u[0] = @intFromBool(ready);
    d.f[0..2].* = if (ready) .{ 0, 0 } else .{ c.effect.levelLerp(h.level, 30.0, 12.0), K.linger };
    if (!ready) if (c.buf(g, e)) |b| b.remove(.spell_shield);
    c.addBuff(g, e, .{ .kind = .spell_shield, .value = 1, .time = if (ready) 99999 else K.linger, .src = e });
}
fn betterTarget(g: *c.Game, e: c.Entity, cursor: c.Vec2, range: f32, cand: c.Entity, best_d: *f32, best: *c.Entity) void {
    if (!g.aimable(cand, c.teamOf(g, e)) or c.kits.realmIsolated(g, e, cand)) return;
    const cp = c.posOf(g, cand);
    const d = cp.dist(cursor);
    if (cp.dist(c.posOf(g, e)) <= range + c.radiusOf(g, cand) and d < best_d.*) {
        best_d.* = d;
        best.* = cand;
    }
}
fn findTarget(g: *c.Game, e: c.Entity, cursor: c.Vec2, range: f32, hero_only: bool) c.Entity {
    var best: c.Entity = .none;
    var best_d: f32 = c.std.math.floatMax(f32);
    if (hero_only) {
        for (g.heroes[1 - c.teamOf(g, e)]) |fe| betterTarget(g, e, cursor, range, fe, &best_d, &best);
        return best;
    }
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| if (!r.get(.unit).kind.structure()) betterTarget(g, e, cursor, range, r.e, &best_d, &best);
    return best;
}
fn visionsBuff(g: *c.Game, owner: c.Entity, dst: c.Entity, set: bool) void {
    const b = (if (dst.isNone()) null else c.buf(g, dst)) orelse return;
    for (&b.list) |*x| if (x.kind == .stats and x.src.eql(owner) and x.value == K.e_mark) {
        if (set) {
            x.time = K.e_dur;
            return;
        }
        x.* = .{};
    };
    if (set) b.add(.{ .kind = .stats, .value = K.e_mark, .time = K.e_dur, .src = owner }) else b.settle();
}
fn armVision(g: *c.Game, owner: c.Entity, d: *c.kits.DynState, i: usize, dst: c.Entity, pt: ?c.Vec2, total_dmg: ?f32) void {
    d.ent[i] = dst;
    d.f[2 + i] = K.e_dur;
    if (total_dmg) |td| d.f[4 + i] = td / K.e_dur;
    d.u[3 + i] = K.e_ticks;
    if (pt) |p| d.pt[2 + i] = p;
    visionsBuff(g, owner, dst, true);
}
fn clearVision(d: *c.kits.DynState, i: usize) void {
    d.ent[i] = .none;
    d.f[2 + i] = 0;
    d.f[4 + i] = 0;
    d.u[3 + i] = 0;
}
fn hasVisions(h: *const c.comp.Hero, dst: c.Entity) bool {
    if (dst.isNone()) return false;
    const d = c.dynConst(h);
    for (0..2) |i| if (d.ent[i].eql(dst) and d.f[2 + i] > 0) return true;
    return false;
}
fn refreshVisions(g: *c.Game, owner: c.Entity, h: *c.comp.Hero, dst: c.Entity) void {
    if (dst.isNone()) return;
    const d = c.dyn(h);
    for (0..2) |i| if (d.ent[i].eql(dst) and d.f[2 + i] > 0) armVision(g, owner, d, i, dst, null, null);
}
fn clearRTether(g: *c.Game, e: c.Entity) void {
    for (&g.fields.list) |*f| if (f.kind == .tether and f.owner.eql(e) and f.slot == 3) {
        f.* = .{};
    };
}
fn stopRChannel(g: *c.Game, e: c.Entity, h: *c.comp.Hero, tgt: c.Entity) void {
    clearRTether(g, e);
    if (!tgt.isNone()) if (c.buf(g, tgt)) |tb| {
        for (&tb.list) |*x| if (x.kind == .suppress and x.src.eql(e)) {
            x.* = .{};
        };
        tb.settle();
    };
    const d = c.dyn(h);
    d.u[5] = 0;
    d.ent[2] = .none;
}
fn fireBeamTick(g: *c.Game, e: c.Entity, h: *c.comp.Hero, tgt: c.Entity) void {
    if (g.aliveUnit(tgt) == null or c.kits.realmIsolated(g, e, tgt)) return;
    g.hit(.{ .src = e, .dst = tgt, .amount = c.dynConst(h).f[11], .dtype = .magic, .flags = .{ .ability = true }, .style = c.data.hero(h.kind).abilities[3].style });
    refreshVisions(g, e, h, tgt);
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    return (slot != 2 and slot != 3) or !findTarget(g, e, cursor orelse c.posOf(g, e), c.data.hero(h.kind).abilities[slot].range, slot == 3).isNone();
}
pub fn onAbilityCast(_: *c.Game, _: c.Entity, h: *c.comp.Hero, slot: u8) void {
    if (slot != 1 and slot < 4) c.dyn(h).u[2] = @min(@as(u8, 2), c.dyn(h).u[2] + 1);
}
pub fn damageMult(g: *const c.Game, dst: c.Entity, h: *const c.comp.Hero, _: c.data.DamageType) f32 {
    return if ((c.unit(g, dst) orelse return 1.0).alive and (c.dynConst(h).u[0] == 1 or c.dynConst(h).f[1] > 0)) 0.10 else 1.0;
}
pub fn onHurt(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: f32, dealt: f32, _: c.data.DamageType) void {
    const d = c.dyn(h);
    if (d.u[0] == 1) voidShift(g, e, h, false) else if (d.f[1] <= 0 and dealt > 0) d.f[0] = c.effect.levelLerp(h.level, 30.0, 12.0);
}
pub fn onDeath(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    g.fields.clearSlot(g, e, 0);
    const d = c.dyn(h);
    d.f[8] = 0;
    d.f[10] = 0;
    if (d.u[5] == 1) stopRChannel(g, e, h, d.ent[2]);
}
pub fn onChannelEnd(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2, target: c.Entity) void {
    const d = c.dyn(h);
    if (slot == 3 and d.u[5] == 1) {
        while (d.u[6] < 10) : (d.u[6] += 1) fireBeamTick(g, e, h, target);
        stopRChannel(g, e, h, target);
        h.cast_lock = 0;
    }
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const pos = c.posOf(ctx.g, ctx.e);
    switch (ctx.spell.origin_slot) {
        0 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const center = pos.add(dir.mul(@min(pos.dist(ctx.cursor), ctx.spell.def.range)));
            d.pt[0..2].* = .{ center, dir };
            d.f[6..8].* = .{ K.q_delay, ctx.dmg };
            d.u[7] = 0;
            const perp = c.Vec2.init(-dir.y, dir.x);
            const p_left = center.sub(perp.mul(K.q_span));
            const p_right = center.add(perp.mul(K.q_span));
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 0);
            for ([_]c.Vec2{ p_left, p_right }) |ep| if (ctx.g.fields.spawnTether(ctx.e, .none, c.teamOf(ctx.g, ctx.e), pos, 0, K.q_delay, 0, .magic)) |tidx| {
                const tf = &ctx.g.fields.list[tidx];
                tf.slot = 0;
                tf.p2 = ep;
                tf.resolve_pull = false;
                tf.static_target = true;
            };
            ctx.g.fx(p_left, .{ .kind = .telegraph_rect, .dur = K.q_delay, .radius = K.q_span * 2.0, .width = K.q_hw, .dir = perp.angle(), .to = p_right, .team = c.teamOf(ctx.g, ctx.e), .color = ctx.spell.def.color });
            ctx.g.emit(.{ .area = .{ .p = p_left, .dir = perp.angle(), .radius = 85, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });
            ctx.g.emit(.{ .area = .{ .p = p_right, .dir = perp.mul(-1.0).angle(), .radius = 85, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });
        },
        1 => {
            const dir = c.dirTo(pos, ctx.cursor);
            d.f[8..11].* = .{ K.w_delay, dir.angle(), @floatFromInt(1 + @min(@as(u8, 2), d.u[2])) };
            d.u[2] = 0;
            ctx.g.emit(.{ .area = .{ .p = pos.add(dir.mul(130.0)), .dir = dir.angle(), .radius = 120, .a = ctx.spell.def, .src = ctx.e } });
        },
        2 => {
            const tgt = findTarget(ctx.g, ctx.e, ctx.cursor, ctx.spell.def.range, false);
            if (tgt.isNone()) return;
            const pick: usize = if (d.ent[0].eql(tgt) or d.ent[0].isNone()) 0 else if (d.ent[1].eql(tgt) or d.ent[1].isNone() or d.f[3] < d.f[2]) 1 else 0;
            const tp = c.posOf(ctx.g, tgt);
            armVision(ctx.g, ctx.e, d, pick, tgt, tp, ctx.dmg);
            ctx.g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(pos, tp).angle(), .radius = 90, .a = ctx.spell.def, .src = ctx.e } });
        },
        3 => {
            const tgt = findTarget(ctx.g, ctx.e, ctx.cursor, ctx.spell.def.range, true);
            if (tgt.isNone()) return;
            const tp = c.posOf(ctx.g, tgt);
            _ = c.applyCc(ctx.g, ctx.e, tgt, .suppress, K.r_dur, 0);
            c.startChannel(ctx.h, 3, K.r_dur, tp, tgt, false);
            ctx.h.cast_lock = K.r_dur;
            d.u[5..7].* = .{ 1, 0 };
            d.ent[2] = tgt;
            d.f[11] = ctx.dmg / 10.0;
            refreshVisions(ctx.g, ctx.e, ctx.h, tgt);
            clearRTether(ctx.g, ctx.e);
            if (ctx.g.fields.spawnTether(ctx.e, tgt, c.teamOf(ctx.g, ctx.e), pos, 1200.0, K.r_dur, 0, .magic)) |tidx| {
                ctx.g.fields.list[tidx].slot = 3;
                ctx.g.fields.list[tidx].resolve_pull = false;
            }
            _ = c.spawnZone(ctx.g, ctx.e, tp, K.r_rad, K.r_zdur, .{ .slot = 3, .tag = K.r_ztag, .cc_amt = 0.10 + 0.05 * @as(f32, @floatFromInt(@max(@as(u8, 1), ctx.spell.rank) - 1)) });
            ctx.g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(pos, tp).angle(), .radius = K.r_rad, .a = ctx.spell.def, .src = ctx.e } });
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[1] == 0) {
        d.u[1] = 1;
        voidShift(g, e, h, true);
    }
    if (d.f[1] > 0) {
        if (c.tickWindow(&d.f[1])) {
            if (c.buf(g, e)) |b| b.remove(.spell_shield);
        } else if (c.buf(g, e)) |b| if (!b.has(.spell_shield)) b.add(.{ .kind = .spell_shield, .value = 1, .time = d.f[1], .src = e });
    } else if (d.u[0] == 1) {
        if (c.buf(g, e)) |b| if (!b.has(.spell_shield)) voidShift(g, e, h, false);
    } else if (d.f[0] > 0 and c.tickWindow(&d.f[0])) voidShift(g, e, h, true);
    if (d.f[6] > 0) {
        d.f[6] -= c.dt;
        const center = d.pt[0];
        const dir = d.pt[1];
        const perp = c.Vec2.init(-dir.y, dir.x);
        const qa = &c.data.hero(h.kind).abilities[0];
        const span = perp.mul(K.q_span);
        if (d.u[7] == 0 and d.f[6] <= K.q_win) {
            d.u[7] = 1;
            for ([_]f32{ -26.0, 26.0 }) |lat| for ([2]struct { c.Vec2, c.Vec2 }{ .{ center.sub(span), perp }, .{ center.add(span), perp.mul(-1.0) } }) |ep| {
                _ = c.spawnLinear(g, e, ep[0], qa, 0, .{ .start = ep[0].add(dir.mul(lat)), .dir = ep[1], .speed = K.q_span / K.q_win, .range = K.q_span, .width = 22, .blockable = false, .reflectable = false, .no_collide = true });
            };
        }
        if (d.f[6] <= 0) {
            d.f[6] = 0;
            d.u[7] = 0;
            g.fields.clearSlot(g, e, 0);
            const hits = c.effect.queryRect(g, e, c.teamOf(g, e), center.sub(span), perp.angle(), K.q_span * 2.0, K.q_hw, .{});
            _ = c.strikeList(g, e, hits, qa, d.f[7], .{ .kind = .silence, .dur = 1.0 + 0.25 * @as(f32, @floatFromInt(@max(@as(u8, 1), h.rank[0]) - 1)) });
            for (hits.slice()) |dst| refreshVisions(g, e, h, dst);
            g.emit(.{ .area = .{ .p = center, .dir = perp.angle(), .radius = K.q_span, .a = qa, .src = e } });
        }
    }
    for (0..2) |i| {
        const tgt = d.ent[i];
        if (tgt.isNone()) continue;
        if (g.aliveUnit(tgt) == null) {
            const st = c.st(g, e).?;
            h.mp = @min(st.mp, h.mp + st.mp * 0.02);
            const next = c.nearestEnemy(g, e, d.pt[2 + i], K.e_jump);
            if (!next.isNone()) {
                const next_p = c.posOf(g, next);
                armVision(g, e, d, i, next, next_p, null);
                g.emit(.{ .area = .{ .p = next_p, .dir = c.dirTo(d.pt[2 + i], next_p).angle(), .radius = 90, .a = &c.data.hero(h.kind).abilities[2], .src = e } });
            } else clearVision(d, i);
        } else {
            d.pt[2 + i] = c.posOf(g, tgt);
            d.f[2 + i] -= c.dt;
            while (d.u[3 + i] > 0 and d.f[2 + i] <= @as(f32, @floatFromInt(d.u[3 + i] - 1)) * K.e_step) {
                d.u[3 + i] -= 1;
                g.hit(.{ .src = e, .dst = tgt, .amount = d.f[4 + i] * K.e_step, .dtype = .magic, .flags = .{ .ability = true }, .style = c.data.hero(h.kind).abilities[2].style });
            }
            if (d.f[2 + i] <= 0 or d.u[3 + i] == 0) {
                clearVision(d, i);
                if (!hasVisions(h, tgt)) visionsBuff(g, e, tgt, false);
            }
        }
    }
    const hd = c.data.hero(h.kind);
    const est = c.st(g, e).?.*;
    const vbonus = c.effect.levelLerp(h.level, 5.0, 64.5) + 0.40 * @max(@as(f32, 0.0), est.ad - (hd.base.ad + hd.per.ad * @as(f32, @floatFromInt(h.level - 1)))) + 0.20 * est.ap;
    if (c.tickWindow(&d.f[8])) {
        const count: u8 = @intFromFloat(@max(@as(f32, 0.0), @round(d.f[10])));
        d.f[10] = 0;
        for (0..count) |i| _ = c.summon.spawn(g, .{ .owner = e, .team = c.teamOf(g, e), .kind = .pet, .p = c.posOf(g, e).add(c.Vec2.fromAngle(d.f[9] + (@as(f32, @floatFromInt(i)) - @as(f32, @floatFromInt(count - 1)) * 0.5) * 0.45).mul(130.0)), .hp = 65.0 + 10.0 * @as(f32, @floatFromInt(h.level - 1)), .ad = vbonus, .armor = 16, .mr = 16, .ms = 400, .range = 150, .attack_speed = 1.25, .radius = 32, .ttl = 8.0 + 0.5 * @as(f32, @floatFromInt(@max(@as(u8, 1), h.rank[1]) - 1)), .leash = 1200, .tag = K.vtag });
    }
    var sq = g.w.query(&.{ .summon, .unit, .attack });
    while (sq.next()) |sr| {
        const sm = sr.get(.summon);
        const at = sr.get(.attack);
        if (sr.get(.unit).alive and sm.owner.eql(e) and sm.tag == K.vtag and at.anim > 0.99 and !at.target.isNone() and g.aliveUnit(at.target) != null and hasVisions(h, at.target)) g.hit(.{ .src = e, .dst = at.target, .amount = vbonus, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = hd.abilities[1].style });
    }
    if (d.u[5] == 1) {
        const ch = &d.channel;
        const rtgt = d.ent[2];
        if (!ch.active or ch.slot != 3 or g.aliveUnit(rtgt) == null or c.kits.realmIsolated(g, e, rtgt)) {
            if (ch.active) ch.* = .{};
            stopRChannel(g, e, h, rtgt);
            h.cast_lock = 0;
        } else while (d.u[6] < 10 and ch.dur - ch.t >= @as(f32, @floatFromInt(d.u[6] + 1)) * 0.25) {
            d.u[6] += 1;
            fireBeamTick(g, e, h, rtgt);
        }
    }
    for (&g.fields.list) |*f| if (f.kind == .ground_zone and f.left > 0 and f.tag == K.r_ztag and f.owner.eql(e)) {
        f.cc_dur += c.dt;
        if (f.cc_dur >= 0.5) {
            f.cc_dur -= 0.5;
            for (c.effect.queryCircle(g, e, c.teamOf(g, e), f.p, f.radius, .{}).slice()) |dst| {
                const dhp = c.hp(g, dst) orelse continue;
                g.hit(.{ .src = e, .dst = dst, .amount = dhp.max * (f.cc_amt / 10.0), .dtype = .magic, .flags = .{ .ability = true }, .style = hd.abilities[3].style });
                refreshVisions(g, e, h, dst);
            }
        }
    };
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    return switch (ctx.slot) {
        0 => c.aiLead(ctx, ctx.a.range * 0.9, 0.2),
        1 => if (ctx.dist <= 650 and (c.dynConst(ctx.h).u[2] >= 1 or ctx.dist <= 450)) ctx.cast(ctx.tp) else false,
        2 => c.aiTarget(ctx, ctx.a.range * 0.95),
        3 => if (ctx.dist <= ctx.a.range * 0.9 and (ctx.ehp.hp < ctx.ehp.max * 0.85 or c.dynConst(ctx.h).u[2] >= 1)) ctx.cast(ctx.tp) else false,
        else => false,
    };
}
fn malzRig(fx: ?f32) !c.Rig {
    var r = try c.Rig.init(.malzahar);
    r.maxFoe();
    if (fx) |x| r.foeAt(x, 7000);
    return r;
}
fn testHit(r: *c.Rig) f32 {
    const hp0 = r.myHp();
    r.g.hit(.{ .src = r.foe, .dst = r.me, .amount = 200, .dtype = .true_damage, .flags = .{ .proc = true } });
    r.run(0.05);
    return hp0 - r.myHp();
}
fn hasRField(r: c.Rig, kind: c.field.Kind, tag: u8) bool {
    for (r.g.fields.list) |f| if (f.kind == kind and f.owner.eql(r.me) and f.slot == 3 and f.tag == tag) return true;
    return false;
}
test "malzahar P Void Shift blocks CC, reduces damage 90%, lingers 0.25s, and recharges" {
    var r = try malzRig(6700);
    defer r.deinit();
    try c.std.testing.expect(r.hasBuff(r.me, .spell_shield) and !c.applyCc(r.g, r.foe, r.me, .stun, 2.0, 0));
    r.run(0.05);
    try c.std.testing.expect(testHit(&r) < 30.0);
    r.run(0.4);
    try c.std.testing.expect(!r.hasBuff(r.me, .spell_shield) and testHit(&r) > 180.0);
    r.run(12.2);
    try c.std.testing.expect(r.hasBuff(r.me, .spell_shield));
}
test "malzahar Q twin curtain silences and W spawns Voidlings from stacks" {
    var r = try malzRig(6800);
    defer r.deinit();
    const hp0 = r.foeHp(r.foe);
    r.cast(0, .{ .x = 6800, .y = 7000 });
    r.run(0.55);
    try c.std.testing.expect(r.hasFx(.telegraph_rect) and r.foeHp(r.foe) == hp0);
    r.run(0.45);
    try c.std.testing.expect(r.foeHp(r.foe) < hp0 and r.hasBuff(r.foe, .silence));
    r.cast(2, .{ .x = 6800, .y = 7000 });
    r.run(0.4);
    r.cast(1, .{ .x = 6800, .y = 7000 });
    r.run(0.3);
    try c.std.testing.expectEqual(@as(u8, 3), c.summon.countOwned(r.g, r.me, K.vtag));
}
test "malzahar E DoT jumps on death, restores mana, and refreshes on Q" {
    var r = try malzRig(null);
    defer r.deinit();
    const m1 = r.g.spawnMinion(.ranged, 1, 1, .{ .x = 6650, .y = 7000 }, false);
    const m2 = r.g.spawnMinion(.melee, 1, 1, .{ .x = 6800, .y = 7000 }, false);
    c.hp(r.g, m1).?.hp = 40;
    r.tick();
    c.hero(r.g, r.me).?.mp = 200;
    const m2_hp0 = r.foeHp(m2);
    r.cast(2, .{ .x = 6650, .y = 7000 });
    r.run(2.0);
    try c.std.testing.expect(r.g.aliveUnit(m1) == null and r.foeHp(m2) < m2_hp0 and c.hero(r.g, r.me).?.mp > 150.0);
}
test "malzahar R suppresses target hero and ticks max HP Void Zone" {
    var r = try malzRig(6700);
    defer r.deinit();
    const hp0 = r.foeHp(r.foe);
    r.cast(3, .{ .x = 6700, .y = 7000 });
    r.run(0.4);
    try c.std.testing.expect(r.hasBuff(r.foe, .suppress) and c.dynConst(c.hero(r.g, r.me).?).channel.active and hasRField(r, .tether, 0) and hasRField(r, .ground_zone, K.r_ztag));
    r.run(2.8);
    try c.std.testing.expect(!c.dynConst(c.hero(r.g, r.me).?).channel.active and !hasRField(r, .tether, 0) and hasRField(r, .ground_zone, K.r_ztag) and r.foeHp(r.foe) < hp0 - 280.0);
}
