const c = @import("common.zig");

const K = .{ .tag_w = @as(u8, 1), .tag_e_after = @as(u8, 2), .tag_r = @as(u8, 3), .w_rad = @as(f32, 325), .w_arm = @as(f32, 0.50), .w_tick = @as(f32, 0.35), .e_len = @as(f32, 650), .e_hw = @as(f32, 75), .r_rad = @as(f32, 275), .r_dur = @as(f32, 6.5) };

pub const def: c.data.HeroDef = .{
    .name = "维克托",
    .title = "机械先驱",
    .role = "法师",
    .lore = "以海克斯科技追求光荣进化的奥术先驱，借虹吸、重力场、射线与风暴掌控战场。",
    .passive = .{ "光荣进化", "击杀敌方单位或参与击杀获得海克斯碎片，每满100点进化一个技能。" },
    .base = .{ .hp = 600, .mp = 480, .hp_regen = 1.6, .mp_regen = 1.6, .ad = 53, .armor = 23, .mr = 30, .attack_speed = 0.658, .ms = 335, .range = 525 },
    .per = .{ .hp = 104, .mp = 45, .hp_regen = 0.13, .mp_regen = 0.08, .ad = 3.0, .armor = 5.2, .mr = 1.3, .as_pct = 0.021 },
    .projectile_speed = 2300,
    .visual_base = .fiora,
    .skill_order = .{ 2, 0, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .rylais, .rabadons, .void_staff, .zhonyas },
    .abilities = .{
        .{ .name = "虹吸能量", .desc = "向目标发射虹吸装置造成魔法伤害并获得护盾，强化下次普攻；进化后提供移速与强化护盾。", .kind = .special, .style = .bolt_magic, .cd = 9, .cd_per = 1, .mana = 45, .dmg = 60, .dmg_per = 15, .ap = 0.40, .dtype = .magic, .range = 600, .speed = 2000, .windup = 0.25, .recover = 0.1 },
        .{ .name = "重力场", .desc = "召唤重力场减速敌人，叠满5层眩晕1.5秒；进化后其他技能也附带减速。", .kind = .special, .style = .zone_magic, .cd = 17, .cd_per = 1, .mana = 65, .dtype = .magic, .range = 800, .radius = K.w_rad, .windup = 0.25, .recover = 0.1, .cc = .slow, .cc_amt = 0.33, .cc_dur = 0.55 },
        .{ .name = "海克斯射线", .desc = "沿路径发射能量射线造成魔法伤害；进化后路径发生二次爆炸。", .kind = .special, .style = .bolt_magic, .cd = 12, .cd_per = 1, .mana = 60, .dmg = 70, .dmg_per = 40, .ap = 0.50, .dtype = .magic, .range = 550, .radius = K.e_hw, .windup = 0.0, .recover = 0.1 },
        .{ .name = "奥术风暴", .desc = "召唤追踪敌人的移动奥术风暴，造成爆发与持续伤害；进化后参与击杀扩大并延长风暴。", .kind = .special, .style = .ult_burst, .cd = 120, .cd_per = 20, .mana = 100, .dmg = 100, .dmg_per = 75, .ap = 0.50, .dtype = .magic, .range = 700, .radius = K.r_rad, .windup = 0.25, .recover = 0.1 },
    },
};

pub fn fragments(h: *const c.comp.Hero) u8 {
    return h.kit.dyn.u[0];
}
pub fn isEvolved(h: *const c.comp.Hero, slot: u8) bool {
    return slot < 4 and (h.kit.dyn.u[1] & (@as(u8, 1) << @intCast(slot))) != 0;
}
fn addFragments(h: *c.comp.Hero, amount: u8) void {
    const d = c.dyn(h);
    var total: u16 = @as(u16, d.u[0]) + amount;
    while (total >= 100 and (d.u[1] & 0b111) != 0b111) {
        total -= 100;
        var best_slot: ?u8 = null;
        for (def.skill_order) |slot| if (!isEvolved(h, slot) and (best_slot == null or h.rank[slot] > h.rank[best_slot.?])) {
            best_slot = slot;
        };
        if (best_slot) |s| d.u[1] |= (@as(u8, 1) << @intCast(s));
    }
    d.u[0] = if ((d.u[1] & 0b111) == 0b111) 0 else @intCast(@min(total, 100));
    if ((d.u[1] & 0b111) == 0b111) d.u[1] |= 0b1000;
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot >= 4 or (h.spell.overrides[slot].active and h.spell.overrides[slot].free_mana)) return 0;
    return switch (slot) {
        0 => c.manaLinear(@max(1, h.rank[0]), 45.0, 5.0),
        1 => 65.0,
        2 => c.manaLinear(@max(1, h.rank[2]), 60.0, 10.0),
        3 => 100.0,
        else => 0,
    };
}
pub fn canCast(g: *c.Game, e: c.Entity, _: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    return slot != 0 or !c.nearestEnemy(g, e, c.posOf(g, e), 600).isNone();
}
pub fn empoweredAttack(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return h.kit.dyn.u[2] != 0 and h.spell.alt_cd[0] > 0;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    if (!empoweredAttack(g, e, h)) return .{};
    const st = c.st(g, e) orelse return .{};
    return .{ .magic_bonus = c.manaLinear(@max(1, h.rank[0]), 20.0, 25.0) + 0.50 * st.ap, .hit_style = .bolt_magic, .instant = true, .vfx_slot = 0, .vfx_variant = 1 };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, _: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    if (h.kit.dyn.u[2] != 0) {
        h.kit.dyn.u[2] = 0;
        h.spell.alt_cd[0] = 0;
    }
}
pub fn onKill(_: *c.Game, _: c.Entity, kh: *c.comp.Hero, _: c.Entity, victim_kind: c.data.UnitKind) void {
    switch (victim_kind) {
        .melee, .ranged, .wolf, .hen, .bug => addFragments(kh, 1),
        .siege, .blue_buff, .red_buff, .wolf_big, .turtle, .hen_big, .bug_big, .dragon, .baron => addFragments(kh, 5),
        else => {},
    }
}
fn findRField(g: *c.Game, e: c.Entity) ?*c.field.Field {
    for (&g.fields.list) |*f| if (f.kind == .ground_zone and f.owner.eql(e) and f.tag == K.tag_r and f.left > 0) return f;
    return null;
}
pub fn onHeroTakedown(g: *c.Game, killer: c.Entity, _: c.Entity) void {
    const kh = c.hero(g, killer) orelse return;
    addFragments(kh, 25);
    if (!isEvolved(kh, 3)) return;
    if (findRField(g, killer)) |f| {
        f.radius = @min(475.0, f.radius + 80.0);
        f.left = @min(K.r_dur, f.left + 3.0);
    }
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, _: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (flags.ability and !flags.proc and isEvolved(h, 1)) _ = c.applyCc(g, src, dst, .slow, 1.0, 0.20);
}
pub fn aim(g: *c.Game, e: c.Entity, p: c.Vec2) void {
    if (findRField(g, e)) |f| {
        f.p2 = p;
        f.arm_t = 1.5;
    }
}
fn emitWStun(g: *c.Game, e: c.Entity, dst: c.Entity) void {
    _ = c.applyCc(g, e, dst, .stun, 1.5, 0);
    g.emit(.{ .area = .{ .p = c.posOf(g, dst), .dir = 0, .radius = 95, .a = &def.abilities[1], .src = e, .variant = 2 } });
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    if (h.kit.dyn.u[2] != 0 and h.spell.alt_cd[0] <= 0) h.kit.dyn.u[2] = 0;
    if (h.cast.slot == 3 and h.cast.t > def.abilities[3].windup - 1.5 * c.dt) g.fx(g.nav.snap(clampCastPos(c.posOf(g, e), h.cast.at, 700)), .{ .kind = .telegraph_ring, .dur = def.abilities[3].windup, .radius = K.r_rad, .team = c.teamOf(g, e), .color = c.style.vfx_pal.ice });
    var w_active = false;
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or !f.owner.eql(e) or f.left <= 0) continue;
        switch (f.tag) {
            K.tag_w => {
                w_active = true;
                if (f.arm_t > 0) {
                    if (c.tickWindow(&f.arm_t)) {
                        f.no_vfx = false;
                        g.emit(.{ .area = .{ .p = f.p, .dir = 0, .radius = f.radius, .a = &def.abilities[1], .src = e, .variant = 1 } });
                    }
                    continue;
                }
                f.tick_acc += c.dt;
                if (f.tick_acc >= K.w_tick) {
                    f.tick_acc -= K.w_tick;
                    f.hp_ticks +|= 1;
                    for (c.effect.queryCircle(g, e, f.team, f.p, f.radius, .{}).slice()) |dst| {
                        _ = c.applyCc(g, e, dst, .slow, 0.55, f.cc_amt);
                        if (c.hero(g, dst)) |dh| {
                            if (dh.slot < 5 and h.kit.dyn.u[3 + dh.slot] < 5) {
                                h.kit.dyn.u[3 + dh.slot] += 1;
                                if (h.kit.dyn.u[3 + dh.slot] >= 5) {
                                    h.kit.dyn.u[3 + dh.slot] = 255;
                                    emitWStun(g, e, dst);
                                }
                            }
                        } else if (f.hp_ticks % 5 == 0) emitWStun(g, e, dst);
                    }
                }
            },
            K.tag_e_after => if (f.left <= c.dt + 1e-4) {
                const delta = f.p2.sub(f.p);
                const ang = delta.angle();
                const len = delta.len();
                _ = c.rectHit(g, e, f.p, ang, len, f.half_width, &def.abilities[2], f.dmg, .{});
                g.emit(.{ .area = .{ .p = f.p, .dir = ang, .radius = len, .a = &def.abilities[2], .src = e, .variant = 1 } });
                _ = c.spawnLinear(g, e, f.p2, &def.abilities[2], 0, .{ .start = f.p, .dir = delta.norm(), .speed = 2200, .range = len, .width = f.half_width, .flags = .{ .ability = true }, .pierce = true, .blockable = false, .reflectable = false, .no_collide = true, .color = def.abilities[2].color, .vfx_variant = 1 });
                f.* = .{};
            },
            K.tag_r => {
                c.tickDown(&f.arm_t, c.dt);
                const gp: ?c.Vec2 = if (f.arm_t > 0) f.p2 else blk: {
                    const ht = c.nearestHero(g, e, f.p, 1000);
                    const tgt = if (!ht.isNone()) ht else c.nearestEnemy(g, e, f.p, 1000);
                    break :blk if (!tgt.isNone()) c.posOf(g, tgt) else null;
                };
                if (gp) |goal| {
                    const d = goal.sub(f.p);
                    const dist = d.len();
                    if (dist > 4.0) f.p = f.p.add(d.mul(@min(dist, 240.0 * c.dt) / dist));
                }
                f.tick_acc += c.dt;
                if (f.tick_acc >= 1.0) {
                    f.tick_acc -= 1.0;
                    for (c.effect.queryCircle(g, e, f.team, f.p, f.radius, .{}).slice()) |dst| {
                        g.hit(.{ .src = e, .dst = dst, .amount = f.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = def.abilities[3].style });
                        g.fx(f.p, .{ .kind = .arc_bolt, .dur = 0.24, .radius = f.radius, .up = 2.35, .inner = 1.0, .to = c.posOf(g, dst), .color = c.style.vfx_pal.ice });
                    }
                    g.emit(.{ .area = .{ .p = f.p, .dir = 0, .radius = f.radius, .a = &def.abilities[3], .src = e, .variant = 1 } });
                }
            },
            else => {},
        }
    }
    if (!w_active) h.kit.dyn.u[3..8].* = .{ 0, 0, 0, 0, 0 };
}
fn findTargetNearCursor(g: *c.Game, src: c.Entity, cursor: c.Vec2, cast_range: f32) c.Entity {
    const pos = c.posOf(g, src);
    const team = c.teamOf(g, src);
    var best: c.Entity = .none;
    var best_d: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        const tp = r.get(.pos).p;
        if (u.kind.structure() or !g.targetable(r.e, team) or c.kits.realmIsolated(g, src, r.e) or tp.dist(pos) - u.radius > cast_range) continue;
        const cd = tp.dist(cursor);
        if (cd < best_d) {
            best_d = cd;
            best = r.e;
        }
    }
    return best;
}
fn clampCastPos(pos: c.Vec2, cursor: c.Vec2, range: f32) c.Vec2 {
    const d = cursor.sub(pos);
    const l = d.len();
    return if (l <= range) cursor else pos.add(d.mul(range / l));
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const pos = c.posOf(g, e);
    switch (ctx.slot) {
        0 => {
            const tgt = findTargetNearCursor(g, e, ctx.cursor, 600);
            if (tgt.isNone()) return;
            _ = c.spawnHoming(g, e, tgt, ctx.spell.def, ctx.dmg, .{ .start = pos, .speed = 2000, .dtype = .magic, .color = ctx.spell.def.color });
            var shield = c.effect.levelLerp(h.level, 40, 140) + 0.25 * ctx.stats.ap;
            if (isEvolved(h, 0)) {
                shield *= 1.60;
                c.addMs(g, e, 0.30, 2.5, false);
            }
            c.shieldUnit(g, e, shield, 2.5);
            h.kit.dyn.u[2] = 1;
            h.spell.alt_cd[0] = 3.5;
        },
        1 => {
            const center = g.nav.snap(clampCastPos(pos, ctx.cursor, 800));
            h.kit.dyn.u[3..8].* = .{ 0, 0, 0, 0, 0 };
            if (c.spawnZone(g, e, center, K.w_rad, 4.50 + c.dt, .{ .slot = 1, .tag = K.tag_w, .no_vfx = true, .arm_t = K.w_arm, .cc_amt = 0.30 + 0.03 * @as(f32, @floatFromInt(ctx.spell.rank)) })) |f| f.tick_acc = K.w_tick - 0.05;
            g.fx(center, .{ .kind = .telegraph_ring, .dur = K.w_arm, .radius = K.w_rad, .team = c.teamOf(g, e), .color = c.style.vfx_pal.violet });
            g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = K.w_rad, .a = ctx.spell.def, .src = e, .variant = 0 } });
        },
        2 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const ang = dir.angle();
            const start = pos.add(dir.mul(40));
            const end = start.add(dir.mul(K.e_len));
            _ = c.spawnLinear(g, e, ctx.cursor, ctx.spell.def, ctx.dmg, .{ .start = start, .dir = dir, .speed = 1400, .range = K.e_len, .width = K.e_hw, .dtype = .magic, .pierce = true, .blockable = false, .reflectable = false, .color = ctx.spell.def.color, .vfx_variant = 0 });
            g.emit(.{ .area = .{ .p = start, .dir = ang, .radius = K.e_len, .a = ctx.spell.def, .src = e, .variant = 0 } });
            if (isEvolved(h, 2)) {
                const after_dmg = c.manaLinear(ctx.spell.rank, 20.0, 40.0) + 0.80 * ctx.stats.ap;
                if (c.spawnZone(g, e, start, K.e_hw, 1.10 + c.dt, .{ .dmg = after_dmg, .slot = 2, .tag = K.tag_e_after, .no_vfx = true })) |f| {
                    f.shape = .segment;
                    f.p2 = end;
                    f.half_width = K.e_hw;
                }
                g.fx(start, .{ .kind = .telegraph_rect, .dur = 1.10, .radius = K.e_len, .width = K.e_hw, .dir = ang, .to = end, .team = c.teamOf(g, e), .color = c.style.vfx_pal.ice });
            }
        },
        3 => {
            const center = g.nav.snap(clampCastPos(pos, ctx.cursor, 700));
            _ = c.circleHit(g, e, center, K.r_rad, ctx.spell.def, ctx.dmg, .{}, .{});
            if (c.spawnZone(g, e, center, K.r_rad, K.r_dur, .{ .dmg = c.manaLinear(ctx.spell.rank, 65.0, 40.0) + 0.35 * ctx.stats.ap, .slot = 3, .tag = K.tag_r })) |f| f.p2 = center;
            g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = K.r_rad, .a = ctx.spell.def, .src = e, .variant = 0 } });
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    return if (ctx.slot == 1) c.aiLead(ctx, ctx.a.range * 0.85, 0.25) else c.standardAiCombo(ctx);
}

const exp = c.std.testing.expect;
fn go(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}

test "viktor Q shields, empowers attack, evolves at 100 fragments, W stuns at 5 stacks, and E/R deal damage" {
    var r = try c.Rig.init(.viktor);
    defer r.deinit();
    r.maxFoe();
    r.fullMp();
    r.foeAt(6750, 7000);
    const h = c.hero(r.g, r.me).?;
    const hp0 = r.foeHp(r.foe);
    go(&r, 0, r.foePos(), 0.5);
    try exp(c.hp(r.g, r.me).?.shield > 30 and empoweredAttack(r.g, r.me, h) and r.foeHp(r.foe) < hp0);
    const hp_q = r.foeHp(r.foe);
    r.attack(r.foe);
    r.run(0.8);
    r.stop();
    try exp(r.foeHp(r.foe) < hp_q and !empoweredAttack(r.g, r.me, h));
    for (0..4) |_| onHeroTakedown(r.g, r.me, r.foe);
    try exp(isEvolved(h, 2));
    r.foeAt(6800, 7000);
    r.fullMp();
    go(&r, 1, r.foePos(), 0.35);
    try exp(r.hasFx(.telegraph_ring));
    r.run(0.50);
    try exp(r.hasBuff(r.foe, .slow));
    r.run(1.55);
    try exp(r.hasBuff(r.foe, .stun));
    const hp_e = r.foeHp(r.foe);
    go(&r, 2, r.foePos(), 0.5);
    try exp(r.foeHp(r.foe) < hp_e);
    const hp_r = r.foeHp(r.foe);
    go(&r, 3, r.foePos(), 0.10);
    try exp(r.hasFx(.telegraph_ring));
    r.run(1.25);
    try exp(r.foeHp(r.foe) < hp_r and r.hasFx(.arc_bolt));
}
