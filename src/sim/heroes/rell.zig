const c = @import("common.zig");

const K = .{ .w2 = @as(f32, 401.0), .e_emp = @as(f32, 402.0), .e_ms = @as(f32, 403.0), .mold = @as(f32, 200.0) };
const q_ab: c.data.Ability = .{ .name = "碎裂之击", .desc = "向前突刺长枪，摧毁目标所有护盾，造成魔法伤害并眩晕0.65秒。", .kind = .special, .style = .sunder, .cd = 11, .cd_per = 0.5, .mana = 50, .dmg = 60, .dmg_per = 40, .ap = 0.60, .dtype = .magic, .range = 520, .radius = 75, .cc = .stun, .cc_dur = 0.65, .windup = 0.40, .recover = 0.15 };
const w1_ab: c.data.Ability = .{ .name = "铁腕：坠击", .desc = "获得护盾并跃向目标点，落地击飞0.4秒、眩晕0.8秒并进入步行重甲形态。", .kind = .special, .style = .dash_strike, .cd = 10, .mana = 40, .dmg = 60, .dmg_per = 30, .ap = 0.60, .dtype = .magic, .range = 400, .radius = 220, .shield = 20, .shield_per = 20, .cc = .knockup, .cc_dur = 0.4, .windup = 0.10, .recover = 0.10 };
const w2_ab: c.data.Ability = .{ .name = "铁腕：上马", .desc = "重回骑乘形态并获得衰减30%移速，下次普攻将敌人甩向自己并眩晕。", .kind = .special, .style = .buff_haste, .cd = 10, .mana = 0, .range = 100, .ms_pct = 0.30, .buff_dur = 3.5, .windup = 0.10, .recover = 0.10 };
const e_ab: c.data.Ability = .{ .name = "全速冲锋", .desc = "为自身与友军提供加速（面向敌人翻倍至30%），下次攻击触发最大生命值百分比爆炸。", .kind = .special, .style = .charge, .cd = 14, .cd_per = 1, .mana = 40, .ap = 0.03, .dtype = .magic, .range = 1200, .radius = 180, .ms_pct = 0.15, .buff_dur = 3.0, .windup = 0, .recover = 0 };
const r_ab: c.data.Ability = .{ .name = "磁场风暴", .desc = "将周围敌人拉向自己并在2秒内持续吸引与造成魔法伤害。", .kind = .special, .style = .ult_control, .cd = 120, .cd_per = 20, .mana = 100, .dmg = 18.75, .dmg_per = 12.5, .ap = 0.1375, .dtype = .magic, .radius = 450, .windup = 0.15, .recover = 0.10 };

pub const def: c.data.HeroDef = .{
    .name = "芮尔",
    .title = "镕铁少女",
    .role = "坦克",
    .lore = "驾驭磁性铁甲的叛逆骑士，以破盾重击与磁暴将敌阵撕碎并牢牢锁住。",
    .passive = .{ "破旧模具", "普攻与技能每层偷取目标3%双抗（至多5层15%），持续5秒。" },
    .base = .{ .hp = 610, .mp = 350, .hp_regen = 7.5, .mp_regen = 6.0, .ad = 55, .armor = 36, .mr = 30, .attack_speed = 0.625, .ms = 330, .range = 175 },
    .per = .{ .hp = 104, .mp = 45, .hp_regen = 0.85, .mp_regen = 0.35, .ad = 3.0, .armor = 4.2, .mr = 2.05, .as_pct = 0.015 },
    .projectile_speed = 0,
    .visual_base = .warden,
    .skill_order = .{ 1, 0, 2 },
    .build = &.{ .dorans_shield, .steelcaps, .sunfire_aegis, .thornmail, .jaksho, .unending_despair },
    .abilities = .{ q_ab, w1_ab, e_ab, r_ab },
    .alt_abilities = .{ q_ab, w2_ab, e_ab, r_ab },
    .alt_form = .{ .range_delta = 75, .stats = .{ .as_pct = 0.20 } },
};

const r_tick_cd: u8 = @intCast(@min(255, @as(usize, @intFromFloat(@ceil(0.5 / c.dt)))));

fn findMarker(b: *c.comp.Buffs, src: c.Entity, tag: f32) ?*c.comp.Buff {
    for (&b.list) |*x| if (x.kind == .stats and x.src.eql(src) and x.value == tag and x.time > 0) return x;
    return null;
}
fn markerSet(b: *c.comp.Buffs, src: c.Entity, tag: f32, dur: f32) void {
    if (dur > 0) {
        if (findMarker(b, src, tag)) |x| x.time = dur else b.add(.{ .kind = .stats, .value = tag, .time = dur, .src = src });
        return;
    }
    for (&b.list) |*x| if (x.kind == .stats and x.src.eql(src) and x.value == tag) {
        x.* = .{};
    };
    b.settle();
}
fn applyMoldStack(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, dst: c.Entity) void {
    const du = g.aliveUnit(dst) orelse return;
    if (du.kind.structure()) return;
    const db = c.buf(g, dst) orelse return;
    const dst_st = c.st(g, dst) orelse return;
    const rb = c.buf(g, e) orelse return;
    const existing: ?*c.comp.Buff = for (&db.list) |*x| {
        if (x.kind == .stats and x.src.eql(e) and x.value >= 100.0 and x.value <= 105.0 and x.time > 0) break x;
    } else null;
    const sf: f32 = @floatFromInt(@min(@as(u8, 5), (if (existing) |x| @as(u8, @intFromFloat(x.value - 100.0)) else 0) + 1));
    const base_arm = @max(0.0, dst_st.armor + (if (existing) |x| -x.stats.armor else 0));
    const base_mr = @max(0.0, dst_st.mr + (if (existing) |x| -x.stats.mr else 0));
    const shred_arm = @min(base_arm, @max(c.effect.levelLerp(h.level, 1.5, 3.18), base_arm * 0.03) * sf);
    const shred_mr = @min(base_mr, @max(c.effect.levelLerp(h.level, 1.5, 3.18), base_mr * 0.03) * sf);
    const debuff = c.comp.Buff{ .kind = .stats, .value = 100.0 + sf, .time = 5.0, .src = e, .stats = .{ .armor = -shred_arm, .mr = -shred_mr } };
    if (existing) |x| x.* = debuff else db.add(debuff);
    var steal_n: u8 = 0;
    for (&rb.list) |*x| if (x.kind == .stats and x.value == K.mold and x.time > 0) {
        if (x.src.eql(dst)) {
            x.time = 5.0;
            x.stats = .{ .armor = shred_arm, .mr = shred_mr };
            return;
        }
        steal_n += 1;
    };
    if (du.kind == .hero or steal_n < 4) rb.add(.{ .kind = .stats, .value = K.mold, .time = 5.0, .src = dst, .stats = .{ .armor = shred_arm, .mr = shred_mr } });
}
fn toggleFormSync(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const cd = h.cd;
    const cd_max = h.cd_max;
    c.spellbook.toggleForm(g, e);
    h.cd = cd;
    h.cd_max = cd_max;
}
fn crashDownLand(g: *c.Game, e: c.Entity, h: *c.comp.Hero, w_rank: u8) void {
    const ps = c.pos(g, e) orelse return;
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), ps.p, w1_ab.radius, .{}).slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = w1_ab.damage(w_rank, (c.st(g, e) orelse return).*), .dtype = .magic, .flags = .{ .ability = true }, .style = w1_ab.style });
        _ = c.applyCc(g, e, dst, .knockup, 0.4, 0);
        _ = c.applyCc(g, e, dst, .stun, 0.8, 0);
        applyMoldStack(g, e, h, dst);
    }
    g.emit(.{ .area = .{ .p = ps.p, .dir = ps.face, .radius = w1_ab.radius, .a = &w1_ab, .src = e, .variant = 0 } });
    if (h.spell.form == 0) toggleFormSync(g, e, h);
}
fn consumeFullTilt(g: *c.Game, e: c.Entity, h: *c.comp.Hero, b: *c.comp.Buffs, center: c.Vec2) void {
    if (findMarker(b, e, K.e_emp) == null) return;
    markerSet(b, e, K.e_emp, 0);
    const d = c.dyn(h);
    d.u[5] &= ~@as(u8, 2);
    d.f[1] = 0;
    const st = c.st(g, e) orelse return;
    const pct = 0.05 + 0.005 * @as(f32, @floatFromInt(@max(1, h.rank[2]) - 1)) + (st.ap / 100.0) * 0.03;
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), center, e_ab.radius, .{}).slice()) |dst| {
        const dhp = c.hp(g, dst) orelse continue;
        g.hit(.{ .src = e, .dst = dst, .amount = dhp.max * pct, .dtype = .magic, .flags = .{ .ability = true }, .style = e_ab.style });
        applyMoldStack(g, e, h, dst);
    }
    g.emit(.{ .area = .{ .p = center, .dir = c.dirTo(c.posOf(g, e), center).angle(), .radius = e_ab.radius, .a = &e_ab, .src = e, .variant = 0 } });
}
fn facingEnemyHero(g: *c.Game, e: c.Entity, p: c.Vec2, face: f32) bool {
    var q = g.w.query(&.{ .hero, .unit, .pos });
    while (q.next()) |r| if (r.get(.unit).alive and r.get(.unit).team != c.teamOf(g, e)) {
        const d = r.get(.pos).p.sub(p);
        if (d.len() <= 1200.0 and (d.len() < 150.0 or d.norm().dot(c.Vec2.fromAngle(face)) > 0.2)) return true;
    };
    return false;
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (h.spell.form == 1) {
        s.armor *= 1.15;
        s.mr *= 1.15;
    }
}
pub fn castVariant(h: *const c.comp.Hero, slot: u8) u8 {
    return if (slot == 1) h.spell.form else 0;
}
pub fn canCastDuringDash(_: *const c.comp.Hero, slot: u8) bool {
    return slot == 3;
}
pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return (c.dynConst(h).u[5] & 0x03) != 0;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    if (findMarker(c.buf(g, e) orelse return .{}, e, K.w2) == null) return .{};
    const st = c.st(g, e) orelse return .{};
    return .{ .magic_bonus = 10.0 + 15.0 * @as(f32, @floatFromInt(@as(u8, @intCast(@max(1, c.dynConst(h).u[1]))) - 1)) + st.ap * 0.40, .hit_style = w2_ab.style, .vfx_slot = 1, .vfx_variant = 1 };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    const b = c.buf(g, e) orelse return;
    const d = c.dyn(h);
    applyMoldStack(g, e, h, target);
    const tp = c.posOf(g, target);
    if (findMarker(b, e, K.w2) != null) {
        markerSet(b, e, K.w2, 0);
        d.u[5] &= ~@as(u8, 1);
        d.f[0] = 0;
        c.displaceUnit(g, target, c.posOf(g, e), -150);
        _ = c.applyCc(g, e, target, .stun, 0.6, 0);
        g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(c.posOf(g, e), tp).angle(), .radius = 160, .a = &w2_ab, .src = e, .variant = 2 } });
    }
    consumeFullTilt(g, e, h, b, tp);
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const b = c.buf(g, e) orelse return;
    const m = c.mov(g, e) orelse return;
    const ps = c.pos(g, e) orelse return;
    const st = c.st(g, e) orelse return;
    const d = c.dyn(h);
    const team = c.teamOf(g, e);
    if (h.cast.slot == 0) {
        if (d.u[6] != 1) {
            d.u[6] = 1;
            const dir = c.dirTo(ps.p, h.cast.at);
            g.fx(ps.p, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = q_ab.range, .width = q_ab.radius, .dir = dir.angle(), .to = ps.p.add(dir.mul(q_ab.range)), .team = team, .color = q_ab.color });
        }
    } else if (h.cast.slot == 3) {
        if (d.u[6] != 4) {
            d.u[6] = 4;
            g.fx(ps.p, .{ .kind = .telegraph_ring, .dur = h.cast.t + c.dt, .radius = r_ab.radius, .team = team, .color = r_ab.color });
        }
    } else d.u[6] = 0;
    const e_ms_buff = findMarker(b, e, K.e_ms);
    d.u[5] = @as(u8, @intFromBool(findMarker(b, e, K.w2) != null)) | (@as(u8, @intFromBool(findMarker(b, e, K.e_emp) != null)) << 1);
    d.f[0..4].* = .{ @floatFromInt(d.u[5] & 1), @floatFromInt((d.u[5] >> 1) & 1), @floatFromInt(@intFromBool(e_ms_buff != null)), @floatFromInt(@intFromBool(d.u[2] > 0)) };
    if (d.u[0] == 1 and (c.effect.blocksDash(b) or m.dash_t <= 0)) {
        d.u[0] = 0;
        if (c.effect.blocksDash(b)) {
            m.dash_t = 0;
            if (h.spell.form == 0) toggleFormSync(g, e, h);
        } else crashDownLand(g, e, h, @intCast(@max(1, d.u[1])));
    }
    if (e_ms_buff) |eb| b.add(.{ .kind = .ms, .value = if (facingEnemyHero(g, e, ps.p, ps.face)) 0.30 else 0.15, .time = eb.time, .dur = 3.0, .src = e });
    if (d.u[2] > 0) {
        d.u[3] -|= 1;
        if (d.u[3] % 5 == 0) for (c.effect.queryCircle(g, e, team, ps.p, r_ab.radius, .{}).slice()) |dst| if (c.posOf(g, dst).dist(ps.p) > 90.0) c.displaceUnit(g, dst, ps.p, -50);
        if (d.u[3] == 0) {
            d.u[2] -= 1;
            if (d.u[2] > 0) d.u[3] = r_tick_cd;
            for (c.effect.queryCircle(g, e, team, ps.p, r_ab.radius, .{}).slice()) |dst| {
                g.hit(.{ .src = e, .dst = dst, .amount = r_ab.damage(@intCast(@max(1, d.u[4])), st.*), .dtype = .magic, .flags = .{ .ability = true }, .style = r_ab.style });
                applyMoldStack(g, e, h, dst);
            }
            g.emit(.{ .area = .{ .p = ps.p, .dir = ps.face, .radius = r_ab.radius, .a = &r_ab, .src = e, .variant = 1 } });
        }
    }
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const b = c.buf(g, e) orelse return;
    const ps = c.pos(g, e) orelse return;
    const team = c.teamOf(g, e);
    switch (ctx.slot) {
        0 => {
            const angle = c.dirTo(ps.p, ctx.cursor).angle();
            const targets = c.effect.queryRect(g, e, team, ps.p, angle, 520, 75, .{});
            if (targets.len > 0) consumeFullTilt(g, e, h, b, c.posOf(g, targets.slice()[0]));
            for (targets.slice()) |dst| {
                if (c.hp(g, dst)) |dhp| dhp.shield = 0;
                if (c.buf(g, dst)) |db| db.remove(.shield);
                g.hit(.{ .src = e, .dst = dst, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = q_ab.style });
                _ = c.applyCc(g, e, dst, .stun, 0.65, 0);
                applyMoldStack(g, e, h, dst);
            }
            g.emit(.{ .area = .{ .p = ps.p, .dir = angle, .radius = q_ab.range, .a = &q_ab, .src = e, .variant = 0 } });
        },
        1 => if (h.spell.form == 0) {
            c.shieldUnit(g, e, 20.0 + 20.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + (c.hp(g, e) orelse return).max * 0.11, 12.0);
            d.u[1] = ctx.spell.rank;
            if (c.dashUnit(g, e, .{ .cursor = ctx.cursor, .range = 400, .speed = 720, .wall_mode = .cross_if_landable, .arc_h = 2.4 })) {
                d.u[0] = 1;
                if (c.mov(g, e)) |mv| g.fx(ps.p.add(mv.dash_vel.mul(mv.dash_t)), .{ .kind = .telegraph_ring, .dur = mv.dash_t, .radius = w1_ab.radius, .team = team, .color = w1_ab.color });
            } else crashDownLand(g, e, h, ctx.spell.rank);
        } else {
            b.add(.{ .kind = .ms, .value = 0.30, .time = 3.5, .dur = 3.5, .src = e });
            markerSet(b, e, K.w2, 3.5);
            d.u[1] = ctx.spell.rank;
            d.u[5] |= 1;
            d.f[0] = 1.0;
            toggleFormSync(g, e, h);
            g.emit(.{ .area = .{ .p = ps.p, .dir = ps.face, .radius = 160, .a = &w2_ab, .src = e, .variant = 1 } });
        },
        2 => {
            const ms_val: f32 = if (facingEnemyHero(g, e, ps.p, ps.face)) 0.30 else 0.15;
            markerSet(b, e, K.e_ms, 3.0);
            b.add(.{ .kind = .ms, .value = ms_val, .time = 3.0, .dur = 3.0, .src = e });
            markerSet(b, e, K.e_emp, 4.0);
            d.u[5] |= 2;
            d.f[1..3].* = .{ 1.0, 1.0 };
            const ally = c.nearestAlly(g, e, team, ps.p, 1200, false);
            if (!ally.isNone()) {
                if (c.buf(g, ally)) |ab| {
                    ab.add(.{ .kind = .ms, .value = ms_val, .time = 3.0, .dur = 3.0, .src = e });
                    markerSet(ab, e, K.e_ms, 3.0);
                }
                g.emit(.{ .area = .{ .p = c.posOf(g, ally), .dir = 0, .radius = 150, .a = &e_ab, .src = e, .variant = 1 } });
            }
        },
        3 => {
            for (c.effect.queryCircle(g, e, team, ps.p, r_ab.radius, .{}).slice()) |dst| {
                c.displaceUnit(g, dst, ps.p, -180);
                applyMoldStack(g, e, h, dst);
            }
            d.u[4] = ctx.spell.rank;
            d.u[2] = 4;
            d.u[3] = r_tick_cd;
            d.f[3] = 1.0;
            g.fields.clearSlot(g, e, 3);
            _ = c.spawnZone(g, e, ps.p, r_ab.radius, 2.0, .{ .slot = 3, .follow_owner = true });
            g.emit(.{ .area = .{ .p = ps.p, .dir = ps.face, .radius = r_ab.radius, .a = &r_ab, .src = e, .variant = 0 } });
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    if (ctx.slot >= 4 or ctx.h.rank[ctx.slot] == 0 or ctx.h.cd[ctx.slot] > 0) return false;
    return switch (ctx.slot) {
        2 => c.aiTarget(ctx, 750),
        1 => if (ctx.h.spell.form == 0) c.aiLead(ctx, 400, 0.1) else c.aiSelf(ctx, 450),
        3 => c.aiSelf(ctx, 400),
        0 => c.aiLead(ctx, 500, 0.15),
        else => false,
    };
}

fn hasRing(r: *const c.Rig, radius: f32) bool {
    var q = r.g.w.query(&.{.fx});
    while (q.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == radius) return true;
    return false;
}
fn prep(r: *c.Rig, fx: f32) void {
    r.stop();
    r.meAt(6400, 7000);
    r.foeAt(fx, 7000);
}
fn go(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}

test "rell passive armor/mr steal, Q shield break + stun, W crash/mount forms, E explosion, R storm" {
    var r = try c.Rig.init(.rell);
    defer r.deinit();
    const expect = c.std.testing.expect;
    r.maxFoe();
    r.run(0.05);
    const ph = c.hero(r.g, r.me).?;
    const php = c.hp(r.g, r.me).?;
    const pst = c.st(r.g, r.me).?;
    const fhp = c.hp(r.g, r.foe).?;
    const fst = c.st(r.g, r.foe).?;
    php.hp = php.max;
    r.fullMp();
    fhp.hp = fhp.max;
    c.hero(r.g, r.foe).?.mp = fst.mp;
    prep(&r, 6600);
    const base_p_arm = pst.armor;
    const base_f_arm = fst.armor;
    c.shieldUnit(r.g, r.foe, 500, 5.0);
    const hp_q = fhp.hp;
    try expect(fhp.shield >= 490.0);
    go(&r, 0, r.foePos(), 0.12);
    try expect(r.hasFx(.telegraph_rect));
    r.run(0.48);
    try expect(fhp.shield == 0 and fhp.hp < hp_q and r.hasBuff(r.foe, .stun) and pst.armor > base_p_arm and fst.armor < base_f_arm);
    prep(&r, 6650);
    const m_arm = pst.armor;
    const m_rng = pst.range;
    go(&r, 1, r.foePos(), 0.18);
    try expect(c.mov(r.g, r.me).?.dash_arc_h > 1.5 and hasRing(&r, w1_ab.radius));
    r.run(0.6);
    try expect(ph.spell.form == 1 and php.shield >= 200.0 and pst.armor > m_arm and pst.range > m_rng);
    r.stop();
    r.run(10.5);
    go(&r, 1, r.myPos(), 0.35);
    try expect(ph.spell.form == 0 and empoweredAttack(ph));
    prep(&r, 6520);
    const base_ms = pst.ms;
    const hp_e = fhp.hp;
    go(&r, 2, r.foePos(), 0.25);
    try expect(pst.ms > base_ms);
    r.attack(r.foe);
    r.run(1.0);
    try expect(fhp.hp < hp_e);
    prep(&r, 6750);
    const hp_r = fhp.hp;
    go(&r, 3, r.myPos(), 0.06);
    try expect(hasRing(&r, r_ab.radius));
    r.run(0.20);
    try expect(for (r.g.fields.list) |fld| {
        if (fld.kind == .ground_zone and fld.owner.eql(r.me) and fld.slot == 3 and fld.follow_owner) break true;
    } else false);
    r.run(2.1);
    try expect(fhp.hp < hp_r and r.foePos().dist(r.myPos()) < 250.0);
}
