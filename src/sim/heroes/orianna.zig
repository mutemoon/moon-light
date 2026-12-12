const c = @import("common.zig");

const K = .{ .leash = @as(f32, 1250.0), .q_spd = @as(f32, 1400.0), .q_hw = @as(f32, 115.0), .q_rad = @as(f32, 175.0), .w_rad = @as(f32, 225.0), .w_dur = @as(f32, 3.0), .w_buf = @as(f32, 2.0), .e_spd = @as(f32, 1850.0), .e_hw = @as(f32, 85.0), .e_dur = @as(f32, 2.5), .r_delay = @as(f32, 0.50), .r_rad = @as(f32, 415.0), .r_pull = @as(f32, 325.0), .r_stun = @as(f32, 0.75), .p_dur = @as(f32, 4.0) };
const BallMode = enum(u8) { uninit = 0, self = 1, ground = 2, travel = 3, ally = 4 };
const FlightPurpose = enum(u8) { none = 0, attack_q = 1, protect_e = 2 };

pub const def: c.data.HeroDef = .{
    .name = "奥莉安娜",
    .title = "发条魔灵",
    .role = "法师",
    .lore = "以精密齿轮与月铜发条铸成的机械舞者，令悬浮魔球随指令起落，在战场间编织护佑与毁灭的脉冲。",
    .passive = .{ "发条上弦", "普攻附加额外魔法伤害；连续攻击同一目标时伤害提升（至多叠加2层）。" },
    .base = .{ .hp = 585, .mp = 418, .hp_regen = 2.5, .mp_regen = 8.0, .ad = 40, .armor = 20, .mr = 30, .attack_speed = 0.658, .ms = 325, .range = 525 },
    .per = .{ .hp = 96, .mp = 25, .hp_regen = 0.55, .mp_regen = 0.8, .ad = 2.6, .armor = 4.2, .mr = 1.3, .as_pct = 0.025 },
    .projectile_speed = 1450,
    .visual_base = .fiora,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .rabadons, .zhonyas, .void_staff },
    .abilities = .{
        .{ .name = "命令：攻击", .desc = "指令魔球飞向目标位置，对路径及落点范围内敌人造成魔法伤害（连续命中逐次递减至70%）。", .kind = .special, .style = .bolt_magic, .cd = 7, .cd_per = 1, .mana = 35, .dmg = 60, .dmg_per = 30, .ap = 0.55, .dtype = .magic, .range = 825, .radius = 175, .speed = 1400, .windup = 0.0, .recover = 0.05 },
        .{ .name = "命令：失谐", .desc = "魔球释放电能脉冲，造成范围魔法伤害并留下3秒力场，加速友军20–40%并减速敌人30–50%。", .kind = .special, .style = .zone_magic, .cd = 7, .mana = 60, .dmg = 70, .dmg_per = 40, .ap = 0.80, .dtype = .magic, .range = 1250, .radius = 225, .windup = 0.0, .recover = 0.05 },
        .{ .name = "命令：保护", .desc = "指令魔球飞向自身或友军，对沿途敌人造成魔法伤害并为目标提供护盾与6–30双抗加成。", .kind = .special, .style = .buff_shield, .cd = 9, .mana = 60, .dmg = 60, .dmg_per = 30, .ap = 0.30, .dtype = .magic, .range = 1120, .radius = 85, .speed = 1850, .shield = 55, .shield_per = 35, .windup = 0.0, .recover = 0.05 },
        .{ .name = "命令：冲击波", .desc = "短暂蓄势后在魔球周围引爆冲击波，造成高额魔法伤害并将敌人拉向魔球中心且眩晕0.75秒。", .kind = .special, .style = .ult_control, .cd = 110, .cd_per = 15, .mana = 100, .dmg = 250, .dmg_per = 150, .ap = 0.95, .dtype = .magic, .range = 1250, .radius = 415, .cc = .stun, .cc_dur = 0.75, .push = -325, .windup = 0.0, .recover = 0.05 },
    },
};

fn clockworkBonusDmg(level: u8, ap: f32, stacks: u8) f32 {
    const s_f: f32 = @floatFromInt(@min(stacks, 2));
    return c.effect.levelLerp(level, 10.0, 54.0) + s_f * c.effect.levelLerp(level, 9.0, 11.5) + (0.15 + 0.03 * s_f) * ap;
}
fn clearBallFlight(g: *c.Game, e: c.Entity, d: *c.kits.DynState) void {
    if (!d.ent[2].isNone() and g.w.get(d.ent[2], .proj) != null) g.w.kill(d.ent[2]);
    d.ent[2] = .none;
    g.fields.clearSlot(g, e, 0);
    g.fields.clearSlot(g, e, 2);
}
fn resetBallSelf(g: *c.Game, e: c.Entity, d: *c.kits.DynState, my_pos: c.Vec2, clear_fields: bool, clear_ally: bool) void {
    if (clear_fields) clearBallFlight(g, e, d) else d.u[1] = @backingInt(FlightPurpose.none);
    d.u[0] = @backingInt(BallMode.self);
    if (clear_ally) d.ent[0] = .none;
    d.pt[0] = my_pos;
}
fn syncBallField(g: *c.Game, e: c.Entity, mode: BallMode, pos: c.Vec2, ally: c.Entity) void {
    g.fields.clearSlot(g, e, 0);
    g.fields.clearSlot(g, e, 2);
    if (mode == .ground) _ = c.spawnZone(g, e, pos, K.q_rad, 9999.0, .{ .slot = 0 }) else if (mode == .ally and !ally.isNone() and g.aliveUnit(ally) != null) {
        if (c.spawnZone(g, e, c.posOf(g, ally), 90.0, 9999.0, .{ .slot = 2 })) |f| {
            f.target = ally;
            f.follow_target = true;
        }
    }
}
fn grantProtectShield(g: *c.Game, src: c.Entity, dst: c.Entity, amount: f32, dur: f32) void {
    if (amount <= 0 or dur <= 0 or g.aliveUnit(dst) == null) return;
    const b = c.buf(g, dst) orelse return;
    const amp: f32 = if (c.hero(g, dst)) |dh| c.items.shieldAmp(dh) else 1.0;
    b.add(.{ .kind = .shield, .value = amount * amp, .time = dur, .src = src });
    if (c.hp(g, dst)) |hp| {
        var total: f32 = 0;
        for (b.list) |x| if (x.kind == .shield and x.value > 0 and x.time > 0) {
            total += x.value;
        };
        hp.shield = total;
    }
}
fn ballPos(g: *const c.Game, e: c.Entity, h: *const c.comp.Hero) c.Vec2 {
    const d = c.dynConst(h);
    return switch (@as(BallMode, @fromBackingInt(@intCast(d.u[0])))) {
        .uninit, .self => c.posOf(g, e),
        .ally => if (c.unit(g, d.ent[0])) |u| (if (u.alive) c.posOf(g, d.ent[0]) else c.posOf(g, e)) else c.posOf(g, e),
        .ground, .travel => d.pt[0],
    };
}
fn dealBallFlightHit(g: *c.Game, src: c.Entity, h: *c.comp.Hero, dst: c.Entity, purpose: FlightPurpose, base_dmg: f32) void {
    const d = c.dyn(h);
    const amt = if (purpose == .attack_q) blk: {
        const mult = @max(0.70, 1.0 - 0.10 * @as(f32, @floatFromInt(d.u[2])));
        d.u[2] +|= 1;
        break :blk base_dmg * mult;
    } else base_dmg;
    g.hit(.{ .src = src, .dst = dst, .amount = amt, .dtype = .magic, .flags = .{ .ability = true }, .style = if (purpose == .attack_q) .bolt_magic else .buff_shield });
}
fn applyDissonanceField(g: *c.Game, src: c.Entity, team: u8, center: c.Vec2, rank: u8) void {
    const r_f: f32 = @floatFromInt(rank -| 1);
    var q = g.w.query(&.{ .unit, .pos, .health, .buffs });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.kind.structure() or c.kits.realmIsolated(g, src, r.e) or r.get(.pos).p.dist(center) > K.w_rad + u.radius) continue;
        if (u.team == team) r.get(.buffs).add(.{ .kind = .ms, .value = 0.20 + 0.05 * r_f, .time = K.w_buf, .dur = K.w_buf, .src = src }) else if (g.targetable(r.e, team)) _ = c.applyCc(g, src, r.e, .slow, K.w_buf, 0.30 + 0.05 * r_f);
    }
}
fn findProtectTarget(g: *c.Game, src: c.Entity, team: u8, cursor: c.Vec2, range: f32) c.Entity {
    const my_pos = c.posOf(g, src);
    var best: c.Entity = src;
    var best_d: f32 = my_pos.dist(cursor);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != team or u.kind != .hero or c.kits.realmIsolated(g, src, r.e)) continue;
        const ap = r.get(.pos).p;
        const d = ap.dist(cursor);
        if (ap.dist(my_pos) <= range and d < best_d) {
            best_d = d;
            best = r.e;
        }
    }
    return best;
}
fn stepBallFlight(g: *c.Game, e: c.Entity, h: *c.comp.Hero, team: u8, my_pos: c.Vec2) void {
    const d = c.dyn(h);
    const purpose: FlightPurpose = @fromBackingInt(@intCast(d.u[1]));
    if (purpose == .protect_e) {
        if (g.aliveUnit(d.ent[0]) == null) return resetBallSelf(g, e, d, my_pos, false, true);
        d.pt[1] = c.posOf(g, d.ent[0]);
    }
    const start = d.pt[2];
    const dest = d.pt[1];
    const total_len = start.dist(dest);
    const dir = c.dirTo(start, dest);
    const perp_dir = c.Vec2.init(-dir.y, dir.x);
    const hit_hw: f32 = if (purpose == .attack_q) K.q_hw else K.e_hw;
    const d_prev = d.f[9];
    const d_next = @min(total_len, @max(0.0, d.pt[0].sub(start).dot(dir)) + d.f[0] * c.dt);
    d.pt[0] = start.add(dir.mul(d_next));
    d.f[9] = d_next;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.targetable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const rel = r.get(.pos).p.sub(start);
        const along = rel.dot(dir);
        if (@abs(rel.dot(perp_dir)) <= hit_hw + tu.radius and along >= -tu.radius and along > d_prev and along <= d_next) dealBallFlightHit(g, e, h, r.e, purpose, d.f[1]);
    }
    if (d_next < total_len and d.pt[0].dist(dest) > 10.0) return;
    clearBallFlight(g, e, d);
    d.pt[0] = dest;
    d.u[1] = @backingInt(FlightPurpose.none);
    if (purpose == .protect_e) {
        const ally = d.ent[0];
        grantProtectShield(g, e, ally, d.f[2], K.e_dur);
        if (ally.eql(e)) {
            d.u[0] = @backingInt(BallMode.self);
            d.ent[0] = .none;
        } else {
            d.u[0] = @backingInt(BallMode.ally);
            syncBallField(g, e, .ally, dest, ally);
        }
        g.emit(.{ .area = .{ .p = dest, .dir = 0, .radius = 90, .a = &def.abilities[2], .src = e } });
    } else {
        if (purpose == .attack_q) {
            for (c.effect.queryCircle(g, e, team, dest, K.q_rad, .{}).slice()) |dst| {
                const rad = c.radiusOf(g, dst);
                const rel = c.posOf(g, dst).sub(start);
                const along = rel.dot(dir);
                if (!(@abs(rel.dot(perp_dir)) <= hit_hw + rad and along >= -rad and along <= d_next)) dealBallFlightHit(g, e, h, dst, .attack_q, d.f[1]);
            }
            g.emit(.{ .area = .{ .p = dest, .dir = 0, .radius = K.q_rad, .a = &def.abilities[0], .src = e } });
        }
        d.u[0] = @backingInt(BallMode.ground);
        syncBallField(g, e, .ground, dest, .none);
    }
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    const sp = c.spellbook.resolveSlot(h, slot);
    return if (sp.free_mana) 0 else if (sp.origin_slot == 1) c.manaLinear(sp.rank, 60.0, 5.0) else sp.def.mana;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (h.rank[2] > 0 and c.dynConst(h).u[0] == @backingInt(BallMode.self)) {
        const bonus = 6.0 * @as(f32, @floatFromInt(h.rank[2]));
        s.armor += bonus;
        s.mr += bonus;
    }
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    const d = c.dynConst(h);
    return .{ .magic_bonus = clockworkBonusDmg(h.level, (c.st(g, e) orelse return .{}).ap, if (d.f[7] > 0 and d.ent[1].eql(target)) @min(2, d.u[3] + 1) else 0) };
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (!flags.basic or flags.proc or tu.kind.structure()) return;
    const st = c.st(g, src) orelse return;
    const d = c.dyn(h);
    if (d.f[7] > 0 and d.ent[1].eql(dst)) d.u[3] = @min(2, d.u[3] + 1) else {
        d.ent[1] = dst;
        d.u[3] = 0;
    }
    d.f[7] = K.p_dur;
    g.hit(.{ .src = src, .dst = dst, .amount = clockworkBonusDmg(h.level, st.ap, d.u[3]), .dtype = .magic, .flags = .{ .proc = true } });
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const my_pos = c.posOf(g, e);
    const u = c.unit(g, e) orelse return;
    if (c.tickWindow(&d.f[7])) {
        d.u[3] = 0;
        d.ent[1] = .none;
    }
    if (d.u[0] == @backingInt(BallMode.uninit)) resetBallSelf(g, e, d, my_pos, false, false);
    switch (@as(BallMode, @fromBackingInt(@intCast(d.u[0])))) {
        .uninit, .self => d.pt[0] = my_pos,
        .ground => if (d.pt[0].dist(my_pos) > K.leash) resetBallSelf(g, e, d, my_pos, true, false),
        .ally => {
            const ally = d.ent[0];
            if (g.aliveUnit(ally) == null or c.posOf(g, ally).dist(my_pos) > K.leash) resetBallSelf(g, e, d, my_pos, true, true) else {
                d.pt[0] = c.posOf(g, ally);
                if (h.rank[2] > 0) if (c.buf(g, ally)) |b| blk: {
                    const bonus = 6.0 * @as(f32, @floatFromInt(h.rank[2]));
                    for (&b.list) |*x| if (x.kind == .stats and x.src.eql(e)) {
                        x.stats = .{ .armor = bonus, .mr = bonus };
                        x.time = 0.2;
                        break :blk;
                    };
                    b.add(.{ .kind = .stats, .stats = .{ .armor = bonus, .mr = bonus }, .time = 0.2, .src = e });
                };
            }
        },
        .travel => stepBallFlight(g, e, h, u.team, my_pos),
    }
    if (d.f[8] > 0) {
        _ = c.tickWindow(&d.f[8]);
        applyDissonanceField(g, e, u.team, d.pt[3], d.u[4]);
    }
    if (c.tickWindow(&d.f[5])) {
        const bp = ballPos(g, e, h);
        const ult_a = &def.abilities[3];
        g.emit(.{ .area = .{ .p = bp, .dir = 0, .radius = K.r_rad, .a = ult_a, .src = e, .push = -K.r_pull } });
        for (c.effect.queryCircle(g, e, u.team, bp, K.r_rad, .{}).slice()) |dst| {
            g.hit(.{ .src = e, .dst = dst, .amount = d.f[6], .dtype = .magic, .flags = .{ .ability = true }, .style = ult_a.style });
            c.displaceUnit(g, dst, bp, -K.r_pull);
            _ = c.applyCc(g, e, dst, .stun, K.r_stun, 0);
        }
    }
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const a = ctx.spell.def;
    const u = c.unit(g, e) orelse return;
    const d = c.dyn(h);
    const my_pos = c.posOf(g, e);
    if (d.u[0] == @backingInt(BallMode.uninit)) resetBallSelf(g, e, d, my_pos, false, false);
    switch (ctx.spell.origin_slot) {
        0 => {
            clearBallFlight(g, e, d);
            const start = ballPos(g, e, h);
            const delta = ctx.cursor.sub(my_pos);
            const dest = c.kits.clampPos(g, e, my_pos.add(delta.norm().mul(@min(delta.len(), a.range))));
            d.pt[0..3].* = .{ start, dest, start };
            d.ent[0] = .none;
            d.f[0..2].* = .{ K.q_spd, ctx.dmg };
            d.f[9] = -1000.0;
            d.u[1..3].* = .{ @backingInt(FlightPurpose.attack_q), 0 };
            const dist = start.dist(dest);
            if (dist < 5.0) {
                d.u[0] = @backingInt(BallMode.ground);
                d.pt[0] = dest;
                syncBallField(g, e, .ground, dest, .none);
                for (c.effect.queryCircle(g, e, u.team, dest, K.q_rad, .{}).slice()) |dst| dealBallFlightHit(g, e, h, dst, .attack_q, ctx.dmg);
                g.emit(.{ .area = .{ .p = dest, .dir = 0, .radius = K.q_rad, .a = a, .src = e } });
            } else {
                d.u[0] = @backingInt(BallMode.travel);
                d.ent[2] = c.spawnLinear(g, e, dest, a, 0, .{ .start = start, .dir = dest.sub(start).norm(), .speed = K.q_spd, .range = dist, .width = K.q_hw, .blockable = false, .reflectable = false, .no_collide = true });
            }
        },
        1 => {
            const bp = ballPos(g, e, h);
            g.fields.clearSlot(g, e, 1);
            _ = c.spawnZone(g, e, bp, K.w_rad, K.w_dur, .{ .slot = 1 });
            g.emit(.{ .area = .{ .p = bp, .dir = 0, .radius = K.w_rad, .a = a, .src = e } });
            _ = c.circleHit(g, e, bp, K.w_rad, a, ctx.dmg, .{}, .{});
            d.pt[3] = bp;
            d.f[8] = K.w_dur;
            d.u[4] = ctx.spell.rank;
            applyDissonanceField(g, e, u.team, bp, ctx.spell.rank);
        },
        2 => {
            clearBallFlight(g, e, d);
            const target = findProtectTarget(g, e, u.team, ctx.cursor, a.range);
            const shield_amt = a.shield + a.shield_per * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + 0.45 * ctx.stats.ap;
            const start = ballPos(g, e, h);
            if (target.eql(e) and (d.u[0] == @backingInt(BallMode.self) or start.dist(my_pos) < 5.0)) {
                resetBallSelf(g, e, d, my_pos, false, true);
                grantProtectShield(g, e, e, shield_amt, K.e_dur);
                g.emit(.{ .area = .{ .p = my_pos, .dir = 0, .radius = 90, .a = a, .src = e } });
            } else {
                d.u[0..3].* = .{ @backingInt(BallMode.travel), @backingInt(FlightPurpose.protect_e), 0 };
                d.ent[0] = target;
                d.pt[0..3].* = .{ start, c.posOf(g, target), start };
                d.f[0..3].* = .{ K.e_spd, ctx.dmg, shield_amt };
                d.f[9] = -1000.0;
                d.ent[2] = c.spawnHoming(g, e, target, a, 0, .{ .start = start, .speed = K.e_spd, .dtype = .physical, .flags = .{ .basic = true }, .size = 20, .blockable = false, .reflectable = false, .no_collide = true });
            }
        },
        3 => {
            const bp = ballPos(g, e, h);
            d.f[5..7].* = .{ K.r_delay, ctx.dmg };
            g.fx(bp, .{ .kind = .telegraph_ring, .dur = K.r_delay, .radius = K.r_rad, .team = u.team, .color = c.style.moon });
            g.emit(.{ .area = .{ .p = bp, .dir = 0, .radius = K.r_rad, .a = a, .src = e, .variant = 1 } });
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const bp = ballPos(ctx.g, ctx.e, ctx.h);
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        0 => c.aiLead(ctx, ctx.a.range * 0.95, 0.2),
        1 => if (bp.dist(ctx.tp) <= K.w_rad * 0.92) ctx.cast(bp) else false,
        2 => if (my_hp.hp < my_hp.max * 0.78 and ctx.dist < 600) ctx.cast(ctx.p) else false,
        3 => if (bp.dist(ctx.tp) <= K.r_rad * 0.85) ctx.cast(bp) else false,
        else => false,
    };
}
fn hasFieldSlot(g: *c.Game, owner: c.Entity, slot: u8) bool {
    return for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.owner.eql(owner) and f.slot == slot) break true;
    } else false;
}
fn hasBuffSrc(g: *c.Game, e: c.Entity, kind: c.comp.BuffKind, src: c.Entity) bool {
    return for ((c.buf(g, e) orelse return false).list) |bx| {
        if (bx.kind == kind and bx.src.eql(src)) break true;
    } else false;
}

test "orianna P Q W E R exercise" {
    const expect = c.std.testing.expect;
    var r = try c.Rig.init(.orianna);
    defer r.deinit();
    r.maxFoe();
    const h = c.hero(r.g, r.me).?;
    const foe_pos: c.Vec2 = .{ .x = 6650, .y = 7000 };
    r.foeAt(foe_pos.x, foe_pos.y);
    const hp0 = r.foeHp(r.foe);
    r.attack(r.foe);
    r.run(1.5);
    try expect(r.foeHp(r.foe) < hp0);
    r.stop();
    r.run(0.2);
    const hp1 = r.foeHp(r.foe);
    r.cast(0, foe_pos);
    r.run(0.5);
    try expect(c.dynConst(h).pt[0].dist(foe_pos) < 50.0 and r.foeHp(r.foe) < hp1 and hasFieldSlot(r.g, r.me, 0));
    const hp2 = r.foeHp(r.foe);
    r.cast(1, foe_pos);
    r.run(0.35);
    try expect(r.foeHp(r.foe) < hp2 and r.hasBuff(r.foe, .slow) and hasFieldSlot(r.g, r.me, 1) and hasBuffSrc(r.g, r.me, .ms, r.me));
    const hp3 = r.foeHp(r.foe);
    r.cast(3, foe_pos);
    r.run(0.25);
    try expect(r.hasFx(.telegraph_ring) and r.foeHp(r.foe) >= hp3 and !r.hasBuff(r.foe, .stun));
    r.run(0.40);
    try expect(r.foeHp(r.foe) < hp3 and r.hasBuff(r.foe, .stun));
    r.cast(2, .{ .x = 6400, .y = 7000 });
    r.run(0.5);
    try expect(c.hp(r.g, r.me).?.shield > 0 and hasBuffSrc(r.g, r.me, .shield, r.me) and !hasFieldSlot(r.g, r.me, 0));
}
