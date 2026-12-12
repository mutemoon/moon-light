const c = @import("common.zig");

const K = .{ .linger_tag = @as(f32, 801.0), .stack_base = @as(f32, 810.0), .perm_cd_tag = @as(f32, 820.0), .ice_e_tag = @as(f32, 830.0), .ice_r_tag = @as(f32, 831.0), .q_hit_tag = @as(f32, 840.0), .w2_tag = @as(f32, 850.0), .w1_b = [5]f32{ 5, 15, 25, 35, 45 }, .w2_b = [5]f32{ 20, 30, 40, 50, 60 }, .r_short = [3]f32{ 125, 150, 175 }, .r_long = [3]f32{ 200, 300, 400 }, .r_rad = @as(f32, 350.0) };

pub const def: c.data.HeroDef = .{
    .name = "瑟庄妮",
    .title = "北地之怒",
    .role = "坦克 · 战士",
    .lore = "弗雷尔卓德凛冬部落的战争母后，驾驭严霜战锤与冰川风暴冻结战线。",
    .passive = .{ "北地之怒", "脱战后获冰霜护甲（减速免疫与双抗加成，受击后保留3秒）；攻击或技能击碎被眩晕目标的冰冻附加 10% 最大生命值魔法伤害。" },
    .base = .{ .hp = 630, .mp = 400, .hp_regen = 8.5, .mp_regen = 7.0, .ad = 66, .armor = 34, .mr = 32, .attack_speed = 0.688, .ms = 340, .range = 150 },
    .per = .{ .hp = 114, .mp = 40, .hp_regen = 0.85, .mp_regen = 0.7, .ad = 4.0, .armor = 5.45, .mr = 2.05, .as_pct = 0.035 },
    .projectile_speed = 0,
    .visual_base = .darius,
    .skill_order = .{ 1, 0, 2 },
    .build = &.{ .steelcaps, .sunfire_aegis, .heartsteel, .jaksho, .thornmail, .spirit_visage },
    .abilities = .{
        .{ .name = "极冰冲撞", .desc = "向目标方向冲锋（可穿墙），撞击敌方英雄停下并击飞 0.5 秒，造成 90/140/190/240/290(+75%法强)魔法伤害。", .kind = .special, .style = .dash_strike, .cd = 18, .cd_per = 1.5, .mana = 60, .dmg = 90, .dmg_per = 50, .ap = 0.75, .dtype = .magic, .range = 650, .radius = 150, .speed = 1450.0, .windup = 0.0, .recover = 0.08, .cc = .knockup, .cc_dur = 0.5, .cc_amt = 1.0 },
        .{ .name = "凛冬之怒", .desc = "两段挥锤共造成 25-105(+55%法强)(+6%最大生命值)魔法伤害并各施加 1 层冰霜，第二段减速 75% 持续 0.25 秒。", .kind = .special, .style = .arc_slash, .cd = 9, .cd_per = 1, .mana = 60, .dmg = 25, .dmg_per = 20, .ap = 0.55, .dtype = .magic, .range = 600, .radius = 520, .windup = 0.15, .recover = 0.10, .cc = .slow, .cc_dur = 0.25, .cc_amt = 0.75 },
        .{ .name = "永冻", .desc = "冻结拥有 4 层冰霜的敌人，造成 55/105/155/205/255(+70%法强)魔法伤害并眩晕 1 秒。", .kind = .special, .style = .ult_control, .cd = 1.5, .mana = 20, .dmg = 55, .dmg_per = 50, .ap = 0.70, .dtype = .magic, .range = 600, .radius = 600, .windup = 0.15, .recover = 0.08, .cc = .stun, .cc_dur = 1.0, .cc_amt = 1.0 },
        .{ .name = "冰川监狱", .desc = "投掷冰球，命中造成 125-400(+40-80%法强)魔法伤害并眩晕 1-1.5 秒，同时在原地生成持续减速的冰冻区域。", .kind = .special, .style = .bolt_magic, .cd = 120, .cd_per = 15, .mana = 100, .dmg = 125, .dmg_per = 75, .ap = 0.40, .dtype = .magic, .range = 1300, .radius = K.r_rad, .speed = 1600, .windup = 0.18, .recover = 0.10, .cc = .stun, .cc_dur = 1.5, .cc_amt = 1.0 },
    },
};

fn hasMarker(b: *const c.comp.Buffs, owner: ?c.Entity, tag: f32) bool {
    for (b.list) |x| if (x.kind == .stats and (owner == null or x.src.eql(owner.?)) and x.value == tag and x.time > 0) return true;
    return false;
}
fn removeMarkers(b: *c.comp.Buffs, owner: c.Entity, lo: f32, hi: f32) void {
    var changed = false;
    for (&b.list) |*x| if (x.kind == .stats and x.src.eql(owner) and x.value >= lo and x.value <= hi) {
        x.* = .{};
        changed = true;
    };
    if (changed) b.settle();
}
fn setOwnedMarker(b: *c.comp.Buffs, owner: c.Entity, tag: f32, dur: f32) void {
    removeMarkers(b, owner, tag, tag);
    b.add(.{ .kind = .stats, .value = tag, .time = dur, .src = owner });
}
fn frostStacks(b: *const c.comp.Buffs, owner: c.Entity) u8 {
    for (b.list) |x| if (x.kind == .stats and x.src.eql(owner) and x.time > 0 and x.value >= K.stack_base + 1.0 and x.value <= K.stack_base + 4.5) return @intFromFloat(x.value - K.stack_base);
    return 0;
}
fn addFrostStack(g: *c.Game, owner: c.Entity, tgt: c.Entity) void {
    if ((g.aliveUnit(tgt) orelse return).kind.structure()) return;
    const b = c.buf(g, tgt) orelse return;
    if (hasMarker(b, owner, K.perm_cd_tag)) return;
    const next: u8 = @min(4, frostStacks(b, owner) + 1);
    removeMarkers(b, owner, K.stack_base + 1.0, K.stack_base + 4.5);
    b.add(.{ .kind = .stats, .value = K.stack_base + @as(f32, @floatFromInt(next)), .time = 5.0, .src = owner });
}
fn markIcebreaker(g: *c.Game, owner: c.Entity, tgt: c.Entity, tag: f32, dur: f32) void {
    const b = c.buf(g, tgt) orelse return;
    removeMarkers(b, owner, K.ice_e_tag, K.ice_r_tag);
    setOwnedMarker(b, owner, tag, dur);
}
fn shatterIfFrozen(g: *c.Game, owner: c.Entity, tgt: c.Entity) bool {
    const tu = g.aliveUnit(tgt) orelse return false;
    if (tu.kind.structure()) return false;
    const b = c.buf(g, tgt) orelse return false;
    if (!hasMarker(b, owner, K.ice_e_tag) and !hasMarker(b, owner, K.ice_r_tag)) return false;
    removeMarkers(b, owner, K.ice_e_tag, K.ice_r_tag);
    var dmg = (c.hp(g, tgt) orelse return false).max * 0.10;
    if (tu.kind.wild()) dmg = @min(dmg, 300.0);
    g.hit(.{ .src = owner, .dst = tgt, .amount = dmg, .dtype = .magic, .flags = .{ .proc = true }, .style = def.abilities[2].style });
    const tgt_pos = c.posOf(g, tgt);
    g.emit(.{ .area = .{ .src = owner, .a = &def.abilities[2], .p = tgt_pos, .dir = c.dirTo(c.posOf(g, owner), tgt_pos).angle(), .radius = 160.0, .variant = 1 } });
    return true;
}
fn findPermafrostTarget(g: *c.Game, src: c.Entity, cursor: c.Vec2) c.Entity {
    var best: [2]struct { e: c.Entity, d: f32 } = @splat(.{ .e = .none, .d = 1e9 });
    var q = g.w.query(&.{ .unit, .pos, .health, .buffs });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.targetable(r.e, c.teamOf(g, src)) or c.kits.realmIsolated(g, src, r.e)) continue;
        const p = r.get(.pos).p;
        if (p.dist(c.posOf(g, src)) - u.radius > 600.0 or frostStacks(r.get(.buffs), src) < 4) continue;
        const d = p.dist(cursor);
        const s: usize = @intFromBool(u.kind != .hero);
        if (d < best[s].d) best[s] = .{ .e = r.e, .d = d };
    }
    return if (!best[0].e.isNone()) best[0].e else best[1].e;
}
fn finishQDash(g: *c.Game, e: c.Entity, h: *c.comp.Hero, st: *const c.data.Stats, pos: c.Vec2) bool {
    const a = &def.abilities[0];
    const dmg = a.damage(@max(1, c.dynConst(h).u[3]), st.*);
    var stopped = false;
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), pos, 115.0, .{}).slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        const db = c.buf(g, dst) orelse continue;
        if (hasMarker(db, e, K.q_hit_tag)) continue;
        setOwnedMarker(db, e, K.q_hit_tag, 0.6);
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = a.style });
        _ = c.applyCc(g, e, dst, .knockup, 0.5, 1.0);
        _ = shatterIfFrozen(g, e, dst);
        const dst_pos = c.posOf(g, dst);
        g.emit(.{ .area = .{ .src = e, .a = a, .p = dst_pos, .dir = c.dirTo(pos, dst_pos).angle(), .radius = a.radius, .variant = 0 } });
        if (c.unit(g, dst)) |du| if (du.kind == .hero) {
            stopped = true;
        };
    }
    if (!stopped) return false;
    c.dyn(h).u[2] = 0;
    if (c.mov(g, e)) |m| {
        m.dash_t = 0;
        m.dash_vel = .{};
    }
    return true;
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (c.dynConst(h).u[0] == 1) {
        s.armor += 10.0 + s.armor * 0.50;
        s.mr += 10.0 + s.mr * 0.50;
    }
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return if (slot == 0) c.manaLinear(h.rank[0], 60.0, 5.0) else c.slotMana(h, slot);
}
pub fn onIncomingCc(h: *const c.comp.Hero, cc: c.data.Cc) bool {
    return c.dynConst(h).u[0] == 1 and cc == .slow;
}
pub fn onHurt(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: f32, dealt: f32, _: c.data.DamageType) void {
    const d = c.dyn(h);
    if (dealt > 0 and d.u[0] == 1 and d.u[1] == 0) {
        d.u[1] = 1;
        c.addBuff(g, e, .{ .kind = .stats, .value = K.linger_tag, .time = 3.0 });
    }
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    if (!shatterIfFrozen(g, e, target)) addFrostStack(g, e, target);
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    const d = c.dyn(h);
    if (tu.kind.structure() or !(flags.ability and flags.proc and d.u[6] == 1)) return;
    d.u[6] = 0;
    const idx = c.rankIdx(@max(1, h.rank[3]), 3);
    const st = c.st(g, src) orelse return;
    const hit_pos = c.posOf(g, dst);
    const long_range = hit_pos.dist(c.posOf(g, src)) >= 400.0;
    const stun_dur: f32 = if (long_range) 1.5 else 1.0;
    if (long_range) {
        const extra = @max(0.0, (K.r_long[idx] + 0.80 * st.ap) - (K.r_short[idx] + 0.40 * st.ap));
        if (extra > 0) g.hit(.{ .src = src, .dst = dst, .amount = extra, .dtype = .magic, .flags = .{ .ability = true }, .style = def.abilities[3].style });
    }
    _ = c.applyCc(g, src, dst, .stun, stun_dur, 1.0);
    markIcebreaker(g, src, dst, K.ice_r_tag, stun_dur);
    _ = c.spawnZone(g, src, hit_pos, K.r_rad, 2.0, .{ .tick_interval = 0.25, .slot = 3 });
    g.emit(.{ .area = .{ .src = src, .a = &def.abilities[3], .p = hit_pos, .dir = c.dirTo(c.posOf(g, src), hit_pos).angle(), .radius = K.r_rad, .variant = 0 } });
}
pub fn canCast(g: *c.Game, e: c.Entity, _: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    return if (slot == 2) !findPermafrostTarget(g, e, cursor orelse c.posOf(g, e)).isNone() else true;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    switch (ctx.slot) {
        0 => {
            d.u[3] = ctx.spell.rank;
            if (c.dashUnit(g, e, .{ .cursor = ctx.cursor, .range = 650, .speed = 1450.0, .wall_mode = .cross_if_landable })) d.u[2] = 1;
            _ = finishQDash(g, e, h, &ctx.stats, pos);
        },
        1 => {
            const dmg1 = K.w1_b[c.rankIdx(ctx.spell.rank, 5)] + 0.15 * ctx.stats.ap + 0.02 * (c.hp(g, e) orelse return).max;
            const angle = c.dirTo(pos, ctx.cursor).angle();
            for (c.effect.queryCone(g, e, c.teamOf(g, e), pos, angle, 520.0, 0.70, .{}).slice()) |dst| {
                if (c.kits.realmIsolated(g, e, dst)) continue;
                g.hit(.{ .src = e, .dst = dst, .amount = dmg1, .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style });
                if (!shatterIfFrozen(g, e, dst)) addFrostStack(g, e, dst);
            }
            g.emit(.{ .area = .{ .src = e, .a = ctx.spell.def, .p = pos, .dir = angle, .radius = 520.0, .variant = 0 } });
            d.u[4] = 1;
            d.u[5] = ctx.spell.rank;
            d.f[0] = angle;
            d.channel.cursor = ctx.cursor;
            d.ent[1] = g.w.spawnWith(.{ .pos = c.comp.Position{ .p = pos, .prev = pos }, .fx = c.comp.Fx{ .kind = .telegraph_rect, .dur = 0.50, .radius = 600.0, .width = 80.0, .dir = angle, .to = pos.add(c.Vec2.fromAngle(angle).mul(600.0)), .team = c.teamOf(g, e), .color = ctx.spell.def.color } });
            c.addBuff(g, e, .{ .kind = .stats, .value = K.w2_tag, .time = 0.5 });
        },
        2 => {
            g.fields.clearSlot(g, e, 2);
            const tgt = findPermafrostTarget(g, e, ctx.cursor);
            if (tgt.isNone()) return;
            if (c.buf(g, tgt)) |tb| {
                removeMarkers(tb, e, K.stack_base + 1.0, K.stack_base + 4.5);
                setOwnedMarker(tb, e, K.perm_cd_tag, 4.0);
            }
            g.hit(.{ .src = e, .dst = tgt, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style });
            _ = c.applyCc(g, e, tgt, .stun, 1.0, 1.0);
            markIcebreaker(g, e, tgt, K.ice_e_tag, 1.0);
            const tgt_pos = c.posOf(g, tgt);
            g.emit(.{ .area = .{ .src = e, .a = ctx.spell.def, .p = tgt_pos, .dir = c.dirTo(pos, tgt_pos).angle(), .radius = 160.0, .variant = 0 } });
        },
        3 => {
            d.u[6] = 1;
            _ = c.spawnLinear(g, e, ctx.cursor, null, K.r_short[c.rankIdx(ctx.spell.rank, 3)] + 0.40 * ctx.stats.ap, .{ .speed = 1600, .range = 1300, .width = 75, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .vfx_slot = 3, .color = ctx.spell.def.color });
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (g.aliveUnit(e) == null) {
        d.u[0..3].* = .{ 0, 0, 0 };
        d.u[4] = 0;
        d.u[6..8].* = .{ 0, 0 };
        d.ent[1] = .none;
        g.fields.clearSlot(g, e, 2);
        return;
    }
    const hp = c.hp(g, e) orelse return;
    const b = c.buf(g, e);
    const st = c.st(g, e) orelse return;
    const pos = c.posOf(g, e);
    const my_team = c.teamOf(g, e);
    if (d.u[1] == 1) {
        if (b == null or !hasMarker(b.?, null, K.linger_tag)) d.u[0..2].* = .{ 0, 0 };
    } else if (hp.last_hit < 0 or (g.time - hp.last_hit) >= 8.0) d.u[0] = 1;
    c.castTelegraph(g, e, h, 1, &d.u[7], .{ .kind = .telegraph_cone, .radius = 520.0, .width = 0.70, .ability = &def.abilities[1] });
    if (c.castEdge(h, 2, &d.u[7])) {
        const tgt = findPermafrostTarget(g, e, h.cast.at);
        if (!tgt.isNone()) if (g.fields.spawnTether(e, tgt, my_team, pos, 850.0, h.cast.t + c.dt, 0, .magic)) |fi| {
            g.fields.list[fi].p2 = c.posOf(g, tgt);
            g.fields.list[fi].slot = 2;
            g.fields.list[fi].resolve_pull = false;
        };
    }
    c.castTelegraph(g, e, h, 3, &d.u[7], .{ .kind = .telegraph_rect, .range = 1300.0, .width = 75.0, .origin_offset = c.radiusOf(g, e), .ability = &def.abilities[3] });
    if (d.u[2] == 1 and !finishQDash(g, e, h, st, pos)) {
        const m = c.mov(g, e);
        if (m == null or m.?.dash_t <= 0) d.u[2] = 0;
    }
    if (d.u[4] == 1) {
        if (!d.ent[1].isNone()) {
            if (c.pos(g, d.ent[1])) |tp| tp.p = pos;
            if (g.w.get(d.ent[1], .fx)) |tfx| tfx.to = pos.add(c.Vec2.fromAngle(d.f[0]).mul(600.0));
        }
        if (b == null or !hasMarker(b.?, null, K.w2_tag)) {
            d.u[4] = 0;
            d.ent[1] = .none;
            const dmg = K.w2_b[c.rankIdx(@max(1, d.u[5]), 5)] + 0.35 * st.ap + 0.04 * hp.max;
            for (c.effect.queryRect(g, e, my_team, pos, d.f[0], 600.0, 80.0, .{}).slice()) |dst| {
                if (c.kits.realmIsolated(g, e, dst)) continue;
                g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = def.abilities[1].style });
                _ = c.applyCc(g, e, dst, .slow, 0.25, 0.75);
                if (!shatterIfFrozen(g, e, dst)) addFrostStack(g, e, dst);
            }
            g.emit(.{ .area = .{ .src = e, .a = &def.abilities[1], .p = pos, .dir = d.f[0], .radius = 600.0, .variant = 1 } });
        }
    }
    for (g.fields.list) |f| {
        if (f.kind != .ground_zone or f.slot != 3 or f.left <= 0 or !f.owner.eql(e)) continue;
        for (c.effect.queryCircle(g, e, my_team, f.p, f.radius, .{}).slice()) |dst| _ = c.applyCc(g, e, dst, .slow, 0.35, if (f.left <= c.dt * 1.5) @as(f32, 0.80) else 0.35);
        if (f.left <= c.dt + 0.0005) g.emit(.{ .area = .{ .src = e, .a = &def.abilities[3], .p = f.p, .dir = 0, .radius = f.radius, .variant = 1 } });
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    return switch (ctx.slot) {
        2 => if (!findPermafrostTarget(ctx.g, ctx.e, ctx.tp).isNone()) ctx.cast(ctx.tp) else false,
        3 => if (ctx.ehp.hp < ctx.ehp.max * 0.9 or ctx.dist > 420) c.aiLead(ctx, 1150, 0.2) else false,
        0 => c.aiBand(ctx, 160, 650, ctx.tp),
        1 => if (c.dynConst(ctx.h).u[4] == 0) c.aiLead(ctx, 550, 0.15) else false,
        else => false,
    };
}

fn hasRectWidthFx(r: *const c.Rig, width: f32) bool {
    var q = r.g.w.query(&.{.fx});
    while (q.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect and fr.get(.fx).width == width) return true;
    return false;
}

fn go(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}
fn hasField(r: *const c.Rig, kind: c.field.Kind, slot: u8) bool {
    for (r.g.fields.list) |f| if (f.kind == kind and f.slot == slot and f.left > 0) return true;
    return false;
}

test "sejuani passive frost armor, W frost stacks, E permafrost stun, and 10% max-HP shatter" {
    var r = try c.Rig.init(.sejuani);
    defer r.deinit();
    const expect = c.std.testing.expect;
    r.maxFoe();
    r.run(0.05);
    r.fullMp();
    c.hero(r.g, r.foe).?.mp = c.st(r.g, r.foe).?.mp;
    const st_arm = c.st(r.g, r.me).?.*;
    try expect(st_arm.armor > def.base.armor + def.per.armor * 17.0 + 30.0 and st_arm.mr > def.base.mr + def.per.mr * 17.0 + 20.0);
    const creep = r.g.w.spawnWith(.{ .pos = c.comp.Position{ .p = .{ .x = 6510, .y = 7000 }, .prev = .{ .x = 6510, .y = 7000 } }, .unit = c.comp.Unit{ .kind = .wolf_big, .team = 2, .radius = 70 }, .health = c.comp.Health{ .hp = 3000, .max = 3000 }, .stats = c.data.Stats{ .hp = 3000 }, .buffs = c.comp.Buffs{} });
    r.tick();
    go(&r, 1, c.posOf(r.g, creep), 0.05);
    try expect(r.hasFx(.telegraph_cone));
    r.run(0.25);
    try expect(hasRectWidthFx(&r, 80.0));
    r.run(0.55);
    try expect((r.hasBuff(creep, .slow) or frostStacks(c.buf(r.g, creep).?, r.me) >= 2) and frostStacks(c.buf(r.g, creep).?, r.me) == 2);
    r.attack(creep);
    r.run(2.2);
    r.stop();
    try expect(frostStacks(c.buf(r.g, creep).?, r.me) == 4);
    const creep_hp_e = r.foeHp(creep);
    go(&r, 2, c.posOf(r.g, creep), 0.05);
    try expect(hasField(&r, .tether, 2));
    r.run(0.25);
    try expect(r.hasBuff(creep, .stun) and r.foeHp(creep) < creep_hp_e);
    const creep_hp_sh = r.foeHp(creep);
    r.attack(creep);
    r.run(0.7);
    r.stop();
    try expect(r.foeHp(creep) < creep_hp_sh - 250.0);
    r.foeAt(5900, 7000);
    const foe_hp_r = r.foeHp(r.foe);
    go(&r, 3, r.foePos(), 0.05);
    try expect(hasRectWidthFx(&r, 75.0));
    r.run(0.65);
    try expect(r.foeHp(r.foe) < foe_hp_r and r.hasBuff(r.foe, .stun) and hasField(&r, .ground_zone, 3));
    const foe_hp_q = r.foeHp(r.foe);
    go(&r, 0, r.foePos(), 0.65);
    r.stop();
    try expect(r.foeHp(r.foe) < foe_hp_q - 200.0);
}
