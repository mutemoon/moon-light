const c = @import("common.zig");
const K = .{ .q_r = @as(f32, 650), .q_br = @as(f32, 500), .q_bang = @as(f32, 1.05), .q_spd = @as(f32, 1800), .w_dur = @as(f32, 4.0), .w_shave = @as(f32, 2.0), .e_r = @as(f32, 1000), .e_rad = @as(f32, 240), .e_del = @as(f32, 0.25), .e_dur = @as(f32, 2.0), .e_dt = @as(f32, 0.25), .e_vfx = @as(f32, 0.125), .r_dur = @as(f32, 3.0), .r_r = @as(f32, 1450), .r_ang = @as(f32, 0.30), .r_spd = @as(f32, 2600) };
pub const def: c.data.HeroDef = .{
    .name = "厄运小姐",
    .title = "赏金猎人",
    .role = "射手",
    .lore = "驾驭双管火铳的比尔吉沃特赏金猎人，以精准弹射与铺天盖地的弹幕主宰战场。",
    .passive = .{ "轻挑", "攻击新目标时造成50-100%攻击力的额外物理伤害（对小兵和建筑减半），并缩短W技能冷却2秒。" },
    .base = .{ .hp = 640, .mp = 300, .hp_regen = 3.75, .mp_regen = 8.0, .ad = 52, .armor = 28, .mr = 30, .attack_speed = 0.656, .ms = 325, .range = 550 },
    .per = .{ .hp = 103, .mp = 40, .hp_regen = 0.65, .mp_regen = 0.65, .ad = 2.4, .armor = 4.2, .mr = 1.3, .as_pct = 0.030 },
    .projectile_speed = 2000,
    .visual_base = .aatrox,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .berserkers, .eclipse, .infinity_edge, .bloodthirster, .bastionbreaker },
    .abilities = .{
        .{ .name = "一箭双雕", .desc = "向敌人射击造成20/45/70/95/120（+100% AD）（+35% AP）物理伤害并弹射至其身后敌人；若击杀第一目标，弹射必定暴击。", .kind = .special, .style = .bolt_phys, .cd = 7, .cd_per = 1, .mana = 40, .dmg = 20, .dmg_per = 25, .ad = 1.0, .ap = 0.35, .dtype = .physical, .range = 550, .speed = 1800, .windup = 0.20, .recover = 0.05 },
        .{ .name = "大步流星", .desc = "被动：脱战4秒后获得30-50移速，3秒后翻倍至60-100。主动：立即获得最大移速并在4秒内提升40/55/70/85/100%攻速。", .kind = .special, .style = .buff_haste, .cd = 12, .mana = 45, .range = 0, .radius = 550, .windup = 0, .recover = 0 },
        .{ .name = "枪林弹雨", .desc = "在目标区域降下持续2秒的弹雨，每跳造成8.75/12.5/16.25/20/23.75（+15% AP）魔法伤害并减速40%（+6%每100 AP）。", .kind = .special, .style = .zone_magic, .cd = 18, .cd_per = 1, .mana = 80, .dmg = 8.75, .dmg_per = 3.75, .ap = 0.15, .dtype = .magic, .range = 1000, .radius = 240, .windup = 0.25, .recover = 0.05 },
        .{ .name = "弹幕时间", .desc = "原地引导3秒向前方扇形倾泻14/16/18波弹幕，每波造成20/30/40（+60% AD）（+25% AP）物理伤害，可暴击造成额外伤害。", .kind = .special, .style = .ult_burst, .cd = 120, .cd_per = 10, .mana = 100, .dmg = 20, .dmg_per = 10, .ad = 0.60, .ap = 0.25, .dtype = .physical, .range = 1450, .radius = 0.30, .windup = 0.25, .recover = 0.10 },
    },
};
fn findQTarget(g: *c.Game, e: c.Entity, cursor: ?c.Vec2) c.Entity {
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    var best: [2]c.Entity = .{ .none, .none };
    var best_d: [2]f32 = .{ 260.0, c.std.math.floatMax(f32) };
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        const tp = r.get(.pos).p;
        const dist = tp.dist(pos) - u.radius;
        if (u.kind.structure() or !g.aimable(r.e, team) or c.kits.realmIsolated(g, e, r.e) or dist > K.q_r) continue;
        if (cursor) |cur| if (tp.dist(cur) - u.radius < best_d[0]) {
            best_d[0] = tp.dist(cur) - u.radius;
            best[0] = r.e;
        };
        if (dist < best_d[1]) {
            best_d[1] = dist;
            best[1] = r.e;
        }
    }
    return if (!best[0].isNone()) best[0] else best[1];
}
fn findBounceTarget(g: *c.Game, e: c.Entity, primary: c.Entity, primary_pos: c.Vec2, dir_angle: f32) c.Entity {
    const team = c.teamOf(g, e);
    var best: c.Entity = .none;
    var best_score: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (r.e.eql(primary) or u.kind.structure() or !g.targetable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const rel = r.get(.pos).p.sub(primary_pos);
        const dist = rel.len() - u.radius;
        if (dist > K.q_br or rel.len() < 1e-3) continue;
        const ang_off = @abs(c.math.lerpAngle(0, rel.angle() - dir_angle, 1));
        if (ang_off > K.q_bang) continue;
        const score = dist + ang_off * 180.0 + if (u.kind == .hero) @as(f32, -120.0) else 0.0;
        if (score < best_score) {
            best_score = score;
            best = r.e;
        }
    }
    return best;
}
fn emitRain(g: *c.Game, e: c.Entity, d: *c.kits.DynState) void {
    d.f[10] += c.dt;
    while (d.f[10] >= K.e_vfx) {
        d.f[10] -= K.e_vfx;
        g.emit(.{ .area = .{ .p = d.pt[2], .dir = 0, .radius = K.e_rad, .a = &def.abilities[2], .src = e } });
    }
}
pub fn canCast(g: *c.Game, e: c.Entity, _: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    return if (slot == 0) !findQTarget(g, e, cursor).isNone() else true;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    s.ms += d.f[3];
    if (d.f[4] > 0 and h.rank[1] > 0) s.as_pct += 0.40 + 0.15 * @as(f32, @floatFromInt(h.rank[1] - 1));
}
pub fn modifyBasicAttack(_: *c.Game, _: c.Entity, _: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    return .{ .vfx_slot = 0, .vfx_variant = 3 };
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const pos = c.posOf(ctx.g, ctx.e);
    switch (ctx.slot) {
        0 => {
            const tgt = findQTarget(ctx.g, ctx.e, ctx.cursor);
            if (tgt.isNone()) return;
            const tp = c.posOf(ctx.g, tgt);
            d.ent[1..3].* = .{ c.spawnHoming(ctx.g, ctx.e, tgt, ctx.spell.def, ctx.dmg, .{ .start = pos.add(c.dirTo(pos, tp).mul(c.radiusOf(ctx.g, ctx.e))), .speed = K.q_spd, .dtype = .physical, .size = 24 }), tgt };
            d.pt[0..2].* = .{ pos, tp };
            d.f[0..2].* = .{ ctx.dmg, 1.75 + ctx.stats.crit_dmg };
            d.u[1] = 0;
            d.u[3] = 0;
        },
        1 => {
            d.f[4] = K.w_dur;
            if (ctx.spell.rank > 0) d.f[3] = 2.0 * (25.0 + 5.0 * @as(f32, @floatFromInt(ctx.spell.rank)));
            ctx.g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = 120, .a = ctx.spell.def, .src = ctx.e } });
        },
        2 => {
            const target_p = pos.add(c.dirTo(pos, ctx.cursor).mul(@min(ctx.cursor.sub(pos).len(), K.e_r)));
            d.pt[2] = target_p;
            d.f[2] = K.e_del;
            d.f[5] = 0;
            d.f[6] = @min(0.80, 0.40 + 0.06 * (ctx.stats.ap / 100.0));
            d.f[10..12].* = .{ 0, 0 };
            d.u[0] = ctx.spell.rank;
            if (d.u[5] == 0) ctx.g.fx(target_p, .{ .kind = .telegraph_ring, .dur = K.e_del, .radius = K.e_rad, .team = c.teamOf(ctx.g, ctx.e), .color = ctx.spell.def.color });
            ctx.g.emit(.{ .area = .{ .p = target_p, .dir = 0, .radius = K.e_rad, .a = ctx.spell.def, .src = ctx.e } });
        },
        3 => {
            c.ord(ctx.g, ctx.e).?.* = .{};
            c.movement.stop(c.mov(ctx.g, ctx.e).?);
            if (c.atk(ctx.g, ctx.e)) |at| at.windup = 0;
            d.u[2] = 14 + 2 * @as(u8, @intCast(ctx.spell.rank -| 1));
            const interval = K.r_dur / @as(f32, @floatFromInt(d.u[2]));
            d.pt[3] = c.dirTo(pos, ctx.cursor);
            d.f[7..10].* = .{ interval * 0.99, 20.0 + 10.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + 0.60 * ctx.stats.ad + 0.25 * ctx.stats.ap, interval };
            d.u[4] = 0;
            c.startChannel(ctx.h, 3, K.r_dur, ctx.cursor, .none, false);
        },
        else => {},
    }
}
pub fn onHurt(_: *c.Game, _: c.Entity, h: *c.comp.Hero, _: f32, dealt: f32, _: c.data.DamageType) void {
    if (dealt > 0 and c.dynConst(h).f[4] <= 0) c.dyn(h).f[3] = 0;
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    const d = c.dyn(h);
    const is_q_primary = !d.ent[2].isNone() and dst.eql(d.ent[2]) and flags.ability and !flags.basic and !flags.proc;
    if (is_q_primary) d.u[1] = 1;
    const is_q_bounce = !d.ent[3].isNone() and dst.eql(d.ent[3]) and flags.ability and !flags.basic and !flags.proc;
    if (is_q_bounce) {
        d.ent[3] = .none;
        const b_pos = c.posOf(g, dst);
        g.emit(.{ .area = .{ .p = b_pos, .dir = c.dirTo(d.pt[1], b_pos).angle(), .radius = 160, .a = &def.abilities[0], .src = src, .variant = if (d.u[3] == 1) 2 else 1 } });
        d.u[3] = 0;
    }
    if (!flags.proc and (flags.basic or is_q_primary or is_q_bounce) and !dst.eql(d.ent[0])) {
        d.ent[0] = dst;
        const mult: f32 = if (tu.kind == .melee or tu.kind == .ranged or tu.kind == .siege or tu.kind.structure()) 0.5 else 1.0;
        const bonus_dmg = c.st(g, src).?.*.ad * c.effect.levelLerp(h.level, 0.50, 1.00) * mult;
        if (bonus_dmg > 0) g.hit(.{ .src = src, .dst = dst, .amount = bonus_dmg, .dtype = .physical, .flags = .{ .proc = true }, .style = def.abilities[1].style });
        c.tickDown(&h.cd[1], K.w_shave);
    }
}
pub fn onMoveOrder(g: *c.Game, e: c.Entity, _: c.Vec2) bool {
    const d = c.dyn(c.hero(g, e) orelse return false);
    if (d.channel.active and d.channel.slot == 3) {
        if (g.w.has(e, .bot)) return true;
        d.channel = .{};
        d.u[2] = 0;
    }
    return false;
}
fn fireBulletTimeWave(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const pos = c.posOf(g, e);
    const u = c.unit(g, e) orelse return;
    const st = c.st(g, e).?.*;
    const d = c.dyn(h);
    const angle = d.pt[3].angle();
    const is_crit = st.crit > 0 and g.prng.random().float(f32) < st.crit;
    const dmg = if (is_crit) d.f[8] * (1.30 + st.crit_dmg * 0.30) else d.f[8];
    for (c.effect.queryCone(g, e, u.team, pos, angle, K.r_r, K.r_ang, .{}).slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true, .crit = is_crit }, .style = def.abilities[3].style });
        if (is_crit) if (c.pos(g, dst)) |tp| g.emit(.{ .area = .{ .p = tp.p, .dir = angle, .radius = 120, .a = &def.abilities[3], .src = e, .variant = 3 } });
    }
    const wave_idx = d.u[4];
    d.u[4] +%= 1;
    const side: f32 = if ((wave_idx & 1) == 0) 1.0 else -1.0;
    const fwd = c.Vec2.fromAngle(angle);
    const muzzle_p = pos.add(fwd.mul(u.radius * 1.15)).add(c.Vec2.init(fwd.y, -fwd.x).mul(side * 16.0));
    for (0..6) |bi| {
        const b_dir = c.Vec2.fromAngle(angle + ((@as(f32, @floatFromInt(bi)) / 5.0) - 0.5) * (K.r_ang * 1.85) + side * 0.025 + (g.prng.random().float(f32) - 0.5) * 0.085);
        const fwd_stagger = 16.0 + g.prng.random().float(f32) * 115.0;
        _ = c.spawnLinear(g, e, pos, &def.abilities[3], 0, .{ .start = muzzle_p.add(b_dir.mul(fwd_stagger)), .dir = b_dir, .speed = K.r_spd * (0.90 + g.prng.random().float(f32) * 0.22), .range = K.r_r - 120 - fwd_stagger, .width = 24, .size = 24, .blockable = false, .reflectable = false, .no_collide = true });
    }
    g.emit(.{ .area = .{ .p = pos, .dir = angle, .radius = K.r_r, .a = &def.abilities[3], .src = e, .variant = @intCast((wave_idx & 1) + 1) } });
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const u = c.unit(g, e).?;
    const pos = c.posOf(g, e);
    const d = c.dyn(h);
    if (h.cast.slot == 2 and d.u[5] == 0) {
        d.u[5] = 1;
        g.fx(pos.add(c.dirTo(pos, h.cast.at).mul(@min(h.cast.at.sub(pos).len(), K.e_r))), .{ .kind = .telegraph_ring, .dur = h.cast.t + K.e_del + c.dt, .radius = K.e_rad, .team = u.team, .color = def.abilities[2].color });
    } else if (h.cast.slot != 2) d.u[5] = 0;
    if (h.cast.slot == 3 and d.u[6] == 0) {
        d.u[6] = 1;
        g.fx(pos, .{ .kind = .telegraph_cone, .dur = h.cast.t + c.dt, .radius = K.r_r, .width = K.r_ang, .dir = c.dirTo(pos, h.cast.at).angle(), .team = u.team, .color = def.abilities[3].color });
    } else if (h.cast.slot != 3) d.u[6] = 0;
    c.tickDown(&d.f[4], c.dt);
    if (h.rank[1] > 0) {
        const base_ms = 25.0 + 5.0 * @as(f32, @floatFromInt(h.rank[1]));
        const ooc = g.time - c.hp(g, e).?.last_hit;
        d.f[3] = if (d.f[4] > 0 or ooc >= 7.0) base_ms * 2.0 else if (ooc >= 4.0) base_ms else 0;
    } else d.f[3] = 0;
    if (!d.ent[1].isNone()) {
        if (c.pos(g, d.ent[2])) |tp| d.pt[1] = tp.p;
        if (g.w.get(d.ent[1], .proj) == null) {
            d.ent[1] = .none;
            const primary = d.ent[2];
            d.ent[2] = .none;
            if (d.u[1] == 1) {
                d.u[1] = 0;
                const dir_angle = c.dirTo(d.pt[0], d.pt[1]).angle();
                const bounce_tgt = findBounceTarget(g, e, primary, d.pt[1], dir_angle);
                if (!bounce_tgt.isNone()) {
                    const crit = g.aliveUnit(primary) == null or (c.st(g, e).?.crit > 0 and g.prng.random().float(f32) < c.st(g, e).?.crit);
                    d.ent[3] = bounce_tgt;
                    d.u[3] = @intFromBool(crit);
                    g.emit(.{ .area = .{ .p = d.pt[1], .dir = dir_angle, .radius = 120, .a = &def.abilities[0], .src = e, .variant = 3 } });
                    _ = c.spawnHoming(g, e, bounce_tgt, &def.abilities[0], if (crit) d.f[0] * d.f[1] else d.f[0], .{ .start = d.pt[1], .speed = K.q_spd, .dtype = .physical, .flags = .{ .ability = true, .crit = crit }, .size = 24, .vfx_variant = if (crit) 2 else 1 });
                }
            }
        }
    }
    if (d.f[2] > 0) {
        d.f[2] = @max(0.0, d.f[2] - c.dt);
        emitRain(g, e, d);
        if (d.f[2] <= 0) {
            g.fields.clearSlot(g, e, 2);
            _ = c.spawnZone(g, e, d.pt[2], K.e_rad, K.e_dur, .{ .tick_interval = K.e_dt, .slot = 2 });
            d.f[5] = K.e_dur;
            d.f[11] = K.e_dt - c.dt;
        }
    }
    if (d.f[5] > 0) {
        d.f[5] = @max(0.0, d.f[5] - c.dt);
        if (d.f[5] > K.e_del) emitRain(g, e, d);
        const targets = c.effect.queryCircle(g, e, u.team, d.pt[2], K.e_rad, .{});
        d.f[11] += c.dt;
        if (d.f[11] >= K.e_dt) {
            d.f[11] -= K.e_dt;
            const tick_dmg = 8.75 + 3.75 * @as(f32, @floatFromInt(d.u[0] -| 1)) + 0.15 * c.st(g, e).?.ap;
            for (targets.slice()) |dst| g.hit(.{ .src = e, .dst = dst, .amount = tick_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = def.abilities[2].style });
        }
        for (targets.slice()) |dst| _ = c.applyCc(g, e, dst, .slow, 0.35, d.f[6]);
    }
    if (d.channel.active and d.channel.slot == 3) {
        c.ord(g, e).?.* = .{};
        c.movement.stop(c.mov(g, e).?);
        if (c.atk(g, e)) |at| at.windup = 0;
        if (c.pos(g, e)) |p| p.face = d.pt[3].angle();
        d.f[7] += c.dt;
        while (d.f[7] >= d.f[9] and d.u[2] > 0) {
            d.f[7] -= d.f[9];
            d.u[2] -= 1;
            fireBulletTimeWave(g, e, h);
        }
    }
}
pub fn onChannelEnd(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2, _: c.Entity) void {
    if (slot == 3) while (c.dyn(h).u[2] > 0) {
        c.dyn(h).u[2] -= 1;
        fireBulletTimeWave(g, e, h);
    };
}
fn mfRig() !c.Rig {
    var r = try c.Rig.init(.missfortune);
    r.maxFoe();
    return r;
}
fn hasFxR(r: c.Rig, kind: c.comp.FxKind, rad: f32) bool {
    var fq = r.g.w.query(&.{.fx});
    while (fq.next()) |fr| if (fr.get(.fx).kind == kind and fr.get(.fx).radius == rad) return true;
    return false;
}
test "missfortune P love tap bonus damage on target switch and W cd shave" {
    var r = try mfRig();
    defer r.deinit();
    const p0 = r.myPos();
    r.foeAt(p0.x + 350, p0.y);
    const minion = r.g.spawnMinion(.melee, 1, 1, p0.add(.{ .x = 300, .y = 120 }), false);
    r.tick();
    r.cast(1, p0);
    r.tick();
    const w_cd0 = c.hero(r.g, r.me).?.cd[1];
    const hp0 = r.foeHp(r.foe);
    r.attack(r.foe);
    r.run(0.45);
    const first_hit = hp0 - r.foeHp(r.foe);
    try c.std.testing.expect(first_hit > 0 and c.hero(r.g, r.me).?.cd[1] < w_cd0 - 1.5);
    const hp1 = r.foeHp(r.foe);
    r.run(0.65);
    try c.std.testing.expect(first_hit > hp1 - r.foeHp(r.foe));
    const mhp0 = r.foeHp(minion);
    r.attack(minion);
    r.run(0.6);
    try c.std.testing.expect(r.foeHp(minion) < mhp0);
}
test "missfortune Q double up bounces and crits when primary dies, E slows, R channels" {
    var r = try mfRig();
    defer r.deinit();
    const p0 = r.myPos();
    const m_pos = p0.add(.{ .x = 300, .y = 0 });
    const foe_pos = p0.add(.{ .x = 550, .y = 0 });
    const minion = r.g.spawnMinion(.ranged, 1, 1, m_pos, false);
    c.hp(r.g, minion).?.hp = 10;
    r.foeAt(foe_pos.x, foe_pos.y);
    const hp0 = r.foeHp(r.foe);
    r.cast(0, m_pos);
    r.run(0.9);
    try c.std.testing.expect((if (c.unit(r.g, minion)) |mu| !mu.alive else true) and r.foeHp(r.foe) < hp0);
    const hp_e = r.foeHp(r.foe);
    const ms_e = c.st(r.g, r.foe).?.ms;
    r.cast(2, foe_pos);
    r.run(0.15);
    try c.std.testing.expect(hasFxR(r, .telegraph_ring, K.e_rad));
    r.run(0.50);
    try c.std.testing.expect(r.foeHp(r.foe) < hp_e and c.st(r.g, r.foe).?.ms < ms_e);
    const hp_r = r.foeHp(r.foe);
    r.cast(3, foe_pos);
    r.run(0.10);
    try c.std.testing.expect(hasFxR(r, .telegraph_cone, K.r_r));
    r.run(0.90);
    try c.std.testing.expect(r.foeHp(r.foe) < hp_r);
}
