const c = @import("common.zig");

const K = .{ .q_heal = @as(f32, 301.0), .e_recast = @as(f32, 302.0), .r_hit = @as(f32, 304.0), .e_bit = @as(u8, 0x20) };

pub const def: c.data.HeroDef = .{
    .name = "洛",
    .title = "幻翎",
    .role = "辅助",
    .lore = "自由不羁的瓦斯塔亚舞者，在战场上穿梭起舞，以魅惑与羽盾庇护同伴。",
    .passive = .{ "羽毛之舞", "周期性获得护盾，命中敌方英雄缩短冷却，脱战后恢复。" },
    .base = .{ .hp = 610, .mp = 315, .hp_regen = 5.0, .mp_regen = 8.75, .ad = 62, .armor = 30, .mr = 32, .attack_speed = 0.635, .ms = 335, .range = 300 },
    .per = .{ .hp = 99, .mp = 50, .hp_regen = 0.5, .mp_regen = 0.5, .ad = 3.5, .armor = 4.9, .mr = 2.05, .as_pct = 0.03 },
    .projectile_speed = 1500,
    .visual_base = .fiora,
    .skill_order = .{ 1, 2, 0 },
    .build = &.{ .dorans_ring, .ionian_boots, .rylais, .zhonyas, .jaksho, .spirit_visage },
    .abilities = .{
        .{ .name = "闪亮之羽", .desc = "投掷羽毛造成魔法伤害，命中英雄后标记治疗光环，3秒后或贴近友军时治疗自身与友军。", .kind = .special, .style = .bolt_magic, .cd = 11, .cd_per = 1, .mana = 45, .dmg = 70, .dmg_per = 45, .ap = 0.70, .dtype = .magic, .range = 900, .radius = 200, .speed = 1850, .windup = 0.25, .recover = 0.15 },
        .{ .name = "华丽登场", .desc = "冲向目标地点，短暂延迟后击飞周围敌人1秒并造成魔法伤害。", .kind = .special, .style = .dash_strike, .cd = 14, .cd_per = 1, .mana = 50, .dmg = 70, .dmg_per = 50, .ap = 0.80, .dtype = .magic, .range = 650, .radius = 250, .cc = .knockup, .cc_dur = 1.0, .windup = 0.10, .recover = 0.10 },
        .{ .name = "战斗舞步", .desc = "为友方英雄提供护盾并冲向其位置，5秒内可免费再次施放。", .kind = .special, .style = .buff_shield, .cd = 20, .cd_per = 2, .mana = 40, .ap = 0.70, .shield = 50, .shield_per = 25, .range = 700, .windup = 0.08, .recover = 0.10 },
        .{ .name = "速度之舞", .desc = "获得75%移速与无视碰撞，触碰敌人造成魔法伤害、魅惑与75%减速。", .kind = .special, .style = .ult_control, .cd = 130, .cd_per = 20, .mana = 100, .dmg = 100, .dmg_per = 100, .ap = 0.50, .dtype = .magic, .radius = 150, .cc = .charm, .cc_dur = 1.0, .cc_amt = 0.75, .ms_pct = 0.75, .buff_dur = 4.0, .windup = 0.15, .recover = 0.10 },
    },
};

fn secToTicks(sec: f32) u16 {
    return if (sec <= 0) 0 else @intFromFloat(@ceil(sec / c.dt));
}
fn getU16(u: anytype, idx: usize) u16 {
    return (@as(u16, @intCast(u[idx])) << 8) | @as(u16, @intCast(u[idx + 1]));
}
fn setU16(u: anytype, idx: usize, val: u16) void {
    u[idx] = @intCast(val >> 8);
    u[idx + 1] = @intCast(val & 0xff);
}
fn findMarkerBuff(b: *c.comp.Buffs, src: c.Entity, tag: f32) ?*c.comp.Buff {
    for (&b.list) |*x| if (x.kind == .stats and x.src.eql(src) and x.value == tag and x.time > 0) return x;
    return null;
}
fn markerBuff(b: *c.comp.Buffs, src: c.Entity, tag: f32, dur: f32) void {
    var removed = false;
    for (&b.list) |*x| if (x.kind == .stats and x.src.eql(src) and x.value == tag) {
        if (dur > 0) {
            x.time = dur;
            x.dur = dur;
            return;
        }
        x.* = .{};
        removed = true;
    };
    if (dur > 0) b.add(.{ .kind = .stats, .value = tag, .time = dur, .dur = dur, .src = src }) else if (removed) b.settle();
}
fn clearERecast(b: *c.comp.Buffs, e: c.Entity, h: *c.comp.Hero, st: c.data.Stats, rank: u8) void {
    markerBuff(b, e, K.e_recast, 0);
    h.kit.dyn.u[7] &= ~K.e_bit;
    const full_cd = def.abilities[2].cooldown(rank, st);
    h.cd[2] = full_cd;
    h.cd_max[2] = full_cd;
}
fn spawnQReturnVisual(g: *c.Game, src: c.Entity, from: c.Vec2, to_ent: c.Entity, speed: f32) void {
    if (c.posOf(g, to_ent).dist(from) <= 10.0) return;
    _ = c.spawnHoming(g, src, to_ent, &def.abilities[0], 0, .{ .start = from, .speed = speed, .flags = .{}, .blockable = false, .reflectable = false, .no_collide = true, .curve = 110.0, .vfx_slot = 0, .vfx_variant = 1 });
}
fn findEAlly(g: *c.Game, e: c.Entity, cursor: c.Vec2) c.Entity {
    const my_team = c.teamOf(g, e);
    const my_pos = c.posOf(g, e);
    var best: c.Entity = .none;
    var best_dist: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .hero, .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != my_team or r.e.eql(e) or c.kits.realmIsolated(g, e, r.e)) continue;
        const ap = r.get(.pos).p;
        if (ap.dist(my_pos) > if (r.get(.hero).kind == .xayah) @as(f32, 1000.0) else 700.0) continue;
        const cd = ap.dist(cursor);
        if (cd < best_dist) {
            best_dist = cd;
            best = r.e;
        }
    }
    return best;
}
fn reducePassiveCd(h: *c.comp.Hero, sec: f32) void {
    const cur = getU16(&h.kit.dyn.u, 0);
    const sub = secToTicks(sec);
    setU16(&h.kit.dyn.u, 0, if (cur > sub) cur - sub else 0);
}
fn detonateW(g: *c.Game, e: c.Entity, h: *c.comp.Hero, st: c.data.Stats, p: c.Vec2) void {
    const w_rank: u8 = @intCast(@max(1, (h.kit.dyn.u[7] >> 1) & 0x0f));
    const ab = &def.abilities[1];
    const dmg = ab.damage(w_rank, st);
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), p, ab.radius, .{}).slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = ab.dtype, .flags = .{ .ability = true }, .style = ab.style });
        _ = c.applyCc(g, e, dst, .knockup, ab.cc_dur, 0);
        h.kit.dyn.u[5] +|= 1;
    }
    g.emit(.{ .area = .{ .p = p, .dir = if (c.pos(g, e)) |ps| ps.face else 0, .radius = ab.radius, .a = ab, .src = e } });
}
fn detonateQHeal(g: *c.Game, e: c.Entity, h: *c.comp.Hero, st: c.data.Stats, p: c.Vec2) void {
    g.fields.clearSlot(g, e, 0);
    const my_team = c.teamOf(g, e);
    const heal_amt = c.effect.levelLerp(h.level, 40.0, 230.0) + st.ap * 0.55;
    _ = c.healUnit(g, e, e, heal_amt);
    g.emit(.{ .area = .{ .p = p, .dir = if (c.pos(g, e)) |ps| ps.face else 0, .radius = 200.0, .a = &def.abilities[0], .src = e, .variant = 0 } });
    var q = g.w.query(&.{ .hero, .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != my_team or r.e.eql(e) or c.kits.realmIsolated(g, e, r.e)) continue;
        const ap = r.get(.pos).p;
        if (ap.dist(p) <= 200.0 + u.radius) {
            _ = c.healUnit(g, e, r.e, heal_amt);
            spawnQReturnVisual(g, e, p, r.e, 2600);
            g.emit(.{ .area = .{ .p = ap, .dir = ap.sub(p).angle(), .radius = 110.0, .a = &def.abilities[0], .src = e, .variant = 1 } });
        }
    }
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return switch (slot) {
        0 => 45,
        1 => c.manaLinear(h.rank[1], 50, 10),
        2 => if ((h.kit.dyn.u[7] & K.e_bit) != 0) 0 else c.manaLinear(h.rank[2], 40, 5),
        3 => 100,
        else => 0,
    };
}
pub fn ghost(h: *const c.comp.Hero) bool {
    return h.kit.dyn.u[6] > 0;
}
pub fn canCastDuringDash(_: *const c.comp.Hero, slot: u8) bool {
    return slot != 1;
}
pub fn canCast(g: *c.Game, e: c.Entity, _: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    return if (slot == 2) !findEAlly(g, e, cursor orelse c.posOf(g, e)).isNone() else true;
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    if (c.unit(g, target)) |tu| if (tu.kind == .hero) reducePassiveCd(h, 1.0);
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    if (dealt <= 0 or !flags.ability) return;
    if (tu.kind == .hero) reducePassiveCd(h, 1.0);
    if (h.kit.dyn.u[5] > 0) {
        h.kit.dyn.u[5] -= 1;
        return;
    }
    if ((tu.kind == .hero or tu.kind == .dragon or tu.kind == .baron) and h.kit.dyn.u[2] > 0) {
        h.kit.dyn.u[2] = 0;
        if (c.buf(g, src)) |b| markerBuff(b, src, K.q_heal, 3.0);
        g.fields.clearSlot(g, src, 0);
        _ = c.spawnZone(g, src, c.posOf(g, src), 200.0, 3.0, .{ .slot = 0, .follow_owner = true, .charge_dur = 3.0 });
        spawnQReturnVisual(g, src, c.posOf(g, dst), src, 2400);
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const u = g.aliveUnit(e) orelse return;
    const hp = c.hp(g, e) orelse return;
    const st = c.st(g, e) orelse return;
    const b = c.buf(g, e) orelse return;
    const pos = c.pos(g, e) orelse return;
    const m = c.mov(g, e) orelse return;
    h.kit.dyn.u[5] = 0;
    if (h.kit.dyn.u[2] > 0) h.kit.dyn.u[2] -= 1;
    const pas_cd = getU16(&h.kit.dyn.u, 0);
    if (pas_cd > 0) {
        setU16(&h.kit.dyn.u, 0, pas_cd - 1);
    } else {
        const shield_val = c.effect.levelLerp(h.level, 30.0, 247.0) + st.ap * 0.95;
        if (hp.shield < shield_val) {
            c.shieldUnit(g, e, shield_val - hp.shield, 15.0);
            setU16(&h.kit.dyn.u, 0, secToTicks(c.effect.levelLerp(h.level, 40.0, 12.75)));
        }
    }
    if (findMarkerBuff(b, e, K.q_heal)) |qb| {
        var aq = g.w.query(&.{ .hero, .unit, .pos, .health });
        const ally_near = while (aq.next()) |r| {
            const au = r.get(.unit);
            if (!au.alive or au.team != u.team or r.e.eql(e) or c.kits.realmIsolated(g, e, r.e)) continue;
            if (r.get(.pos).p.dist(pos.p) <= 200.0 + au.radius) break true;
        } else false;
        if (ally_near or qb.time <= c.dt * 1.5) {
            markerBuff(b, e, K.q_heal, 0);
            detonateQHeal(g, e, h, st.*, pos.p);
        }
    }
    if (h.kit.dyn.u[3] == 1 and m.dash_t <= 0) {
        h.kit.dyn.u[3] = if (c.effect.blocksDash(b)) 0 else 2;
    } else if (h.kit.dyn.u[3] == 2) {
        if (h.kit.dyn.u[4] > 0) h.kit.dyn.u[4] -= 1;
        if (h.kit.dyn.u[4] == 0) {
            h.kit.dyn.u[3] = 0;
            detonateW(g, e, h, st.*, pos.p);
        }
    }
    if (findMarkerBuff(b, e, K.e_recast)) |eb| {
        if (eb.time <= c.dt * 1.5) clearERecast(b, e, h, st.*, h.rank[2]) else h.cd[2] = 0;
    } else h.kit.dyn.u[7] &= ~K.e_bit;
    if (h.kit.dyn.u[6] > 0) {
        h.kit.dyn.u[6] -= 1;
        const r_rank = @max(1, h.rank[3]);
        const r_ab = &def.abilities[3];
        const r_dmg = r_ab.damage(r_rank, st.*);
        const charm_dur: f32 = 1.0 + 0.25 * @as(f32, @floatFromInt(r_rank - 1));
        for (c.effect.queryCircle(g, e, u.team, pos.p, r_ab.radius, .{}).slice()) |dst| {
            const tb = c.buf(g, dst) orelse continue;
            if (findMarkerBuff(tb, e, K.r_hit) != null) continue;
            markerBuff(tb, e, K.r_hit, 4.5);
            g.hit(.{ .src = e, .dst = dst, .amount = r_dmg, .dtype = r_ab.dtype, .flags = .{ .ability = true }, .style = r_ab.style });
            _ = c.applyCc(g, e, dst, .charm, charm_dur, 0);
            _ = c.applyCc(g, e, dst, .slow, charm_dur, 0.75);
            h.kit.dyn.u[5] +|= 1;
            g.emit(.{ .area = .{ .p = c.posOf(g, dst), .dir = pos.face, .radius = 120.0, .a = r_ab, .src = e } });
            if ((h.kit.dyn.u[7] & 1) == 0) if (c.unit(g, dst)) |tu| if (tu.kind == .hero) {
                h.kit.dyn.u[7] |= 1;
                b.add(.{ .kind = .ms, .value = 1.0, .time = @as(f32, @floatFromInt(h.kit.dyn.u[6])) * c.dt });
            };
        }
    }
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const b = c.buf(ctx.g, ctx.e) orelse return;
    switch (ctx.slot) {
        0 => {
            _ = c.fireBolt(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, ctx.dmg, 1850, 900, 60, false);
            ctx.h.kit.dyn.u[2] = @intCast(@min(255, secToTicks(0.60)));
        },
        1 => {
            const dashed = c.dashUnit(ctx.g, ctx.e, .{ .cursor = ctx.cursor, .range = 650, .speed = 1450, .wall_mode = .cross_if_landable, .arc_h = 1.15 });
            const m = c.mov(ctx.g, ctx.e).?;
            const p = c.posOf(ctx.g, ctx.e);
            const land_p = if (dashed) p.add(m.dash_vel.mul(m.dash_t)) else p;
            ctx.g.fx(land_p, .{ .kind = .telegraph_ring, .dur = (if (dashed) m.dash_t else 0) + 0.35, .radius = ctx.spell.def.radius, .team = c.teamOf(ctx.g, ctx.e), .color = ctx.spell.def.color });
            ctx.h.kit.dyn.u[7] = (ctx.h.kit.dyn.u[7] & (1 | K.e_bit)) | ((ctx.spell.rank & 0x0f) << 1);
            ctx.h.kit.dyn.u[3] = if (dashed) 1 else 2;
            ctx.h.kit.dyn.u[4] = @intCast(@min(255, secToTicks(0.35)));
        },
        2 => {
            const ally = findEAlly(ctx.g, ctx.e, ctx.cursor);
            if (ally.isNone()) return;
            c.shieldUnit(ctx.g, ally, 50.0 + 25.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + ctx.stats.ap * 0.70, 3.0);
            if (c.buf(ctx.g, ally)) |ab| for (&ab.list) |*x| if (x.kind == .shield and x.src.isNone() and x.time > 0 and x.value > 0) {
                x.src = ctx.e;
                x.dur = 3.0;
            };
            _ = c.dashUnit(ctx.g, ctx.e, .{ .cursor = c.posOf(ctx.g, ally), .range = 1050, .speed = 1800, .wall_mode = .free, .arc_h = 0.65 });
            if (findMarkerBuff(b, ctx.e, K.e_recast) != null) clearERecast(b, ctx.e, ctx.h, ctx.stats, ctx.spell.rank) else {
                markerBuff(b, ctx.e, K.e_recast, 5.0);
                ctx.h.kit.dyn.u[7] |= K.e_bit;
            }
        },
        3 => {
            ctx.h.kit.dyn.u[6] = @intCast(@min(255, secToTicks(4.0)));
            ctx.h.kit.dyn.u[7] &= ~@as(u8, 1);
            b.add(.{ .kind = .ms, .value = 0.75, .time = 4.0 });
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const h = ctx.h;
    return switch (ctx.slot) {
        3 => if (h.rank[3] > 0 and h.cd[3] <= 0) c.aiSelf(ctx, 450) else false,
        1 => if (h.rank[1] > 0 and h.cd[1] <= 0) c.aiLead(ctx, 630, 0.15) else false,
        0 => if (h.rank[0] > 0 and h.cd[0] <= 0) c.aiLead(ctx, 850, 0.20) else false,
        2 => if (h.rank[2] > 0 and h.cd[2] <= 0) blk: {
            const ally = findEAlly(ctx.g, ctx.e, ctx.tp);
            if (ally.isNone()) break :blk false;
            const my_hp = c.hp(ctx.g, ctx.e).?;
            const ally_hp = c.hp(ctx.g, ally).?;
            break :blk if (ally_hp.hp < ally_hp.max * 0.8 or my_hp.hp < my_hp.max * 0.5 or ctx.dist <= 700) ctx.cast(c.posOf(ctx.g, ally)) else false;
        } else false,
        else => false,
    };
}
fn hasQField(g: *c.Game, owner: c.Entity) bool {
    for (g.fields.list) |f| if (f.kind == .ground_zone and f.owner.eql(owner) and f.slot == 0 and f.left > 0) return true;
    return false;
}
fn hasBuffFrom(g: *c.Game, e: c.Entity, kind: c.comp.BuffKind, src: c.Entity) bool {
    for ((c.buf(g, e) orelse return false).list) |bx| if (bx.kind == kind and bx.src.eql(src)) return true;
    return false;
}

fn castRun(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}
fn prep(r: *c.Rig, foe_x: f32) void {
    r.stop();
    r.meAt(6400, 7000);
    r.foeAt(foe_x, 7000);
}
test "rakan passive shield, Q heal, W knockup, E double-jump shield, and R charm" {
    const expect = c.std.testing.expect;
    var r = try c.Rig.init(.rakan);
    defer r.deinit();
    r.maxFoe();
    r.maxLevel(r.ally);
    r.run(0.05);
    const ph = c.hero(r.g, r.me).?;
    const php = c.hp(r.g, r.me).?;
    const fhp = c.hp(r.g, r.foe).?;
    const ahp = c.hp(r.g, r.ally).?;
    for ([3]*c.comp.Health{ php, fhp, ahp }) |x| x.hp = x.max;
    r.fullMp();
    c.hero(r.g, r.foe).?.mp = c.st(r.g, r.foe).?.mp;
    try expect(php.shield >= 200.0);
    prep(&r, 6750);
    r.g.teleport(r.ally, .{ .x = 6100, .y = 7000 });
    r.tick();
    php.hp = php.max * 0.6;
    const hp_before_q = php.hp;
    const foe_hp_before_q = fhp.hp;
    castRun(&r, 0, r.foePos(), 0.7);
    try expect(fhp.hp < foe_hp_before_q and hasQField(r.g, r.me));
    r.run(2.8);
    try expect(php.hp > hp_before_q and !hasQField(r.g, r.me));
    prep(&r, 6750);
    const foe_hp_before_w = fhp.hp;
    castRun(&r, 1, r.foePos(), 0.20);
    var fq = r.g.w.query(&.{.fx});
    var saw_w = false;
    while (fq.next()) |fr| saw_w = saw_w or (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == def.abilities[1].radius);
    try expect(saw_w and c.mov(r.g, r.me).?.dash_arc_h > 0.5);
    r.run(0.70);
    try expect(fhp.hp < foe_hp_before_w);
    prep(&r, 6750);
    r.g.teleport(r.ally, .{ .x = 6750, .y = 7000 });
    r.tick();
    ahp.shield = 0;
    castRun(&r, 2, c.posOf(r.g, r.ally), 0.35);
    try expect(ahp.shield >= 120.0 and hasBuffFrom(r.g, r.ally, .shield, r.me) and ph.cd[2] == 0);
    castRun(&r, 2, c.posOf(r.g, r.ally), 0.35);
    try expect(ph.cd[2] > 5.0);
    prep(&r, 6500);
    const foe_hp_before_r = fhp.hp;
    castRun(&r, 3, r.foePos(), 0.45);
    try expect(fhp.hp < foe_hp_before_r and r.hasBuff(r.foe, .charm) and hasBuffFrom(r.g, r.foe, .charm, r.me));
}
