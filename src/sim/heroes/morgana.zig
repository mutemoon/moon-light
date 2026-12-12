const c = @import("common.zig");

const K = .{ .q_r = @as(f32, 1300), .w_r = @as(f32, 900), .w_rad = @as(f32, 275), .w_dur = @as(f32, 4.98), .w_dt = @as(f32, 0.5), .w_tag = @as(u8, 1), .e_r = @as(f32, 800), .e_dur = @as(f32, 5.0), .e_rad = @as(f32, 135), .e_tag = @as(u8, 3), .r_r = @as(f32, 625), .r_dur = @as(f32, 3.0), .r_tag = @as(u8, 2) };

pub const def: c.data.HeroDef = .{
    .name = "莫甘娜",
    .title = "堕落",
    .role = "辅助",
    .lore = "以暗影禁锢与痛苦领域主宰控制与反手的远程法辅。",
    .passive = .{ "灵魂虹吸", "技能对敌方英雄、大型小兵及中大型野怪造成伤害时，治疗自身 18% 实际伤害。" },
    .base = .{ .hp = 600, .mp = 340, .hp_regen = 5.5, .mp_regen = 11.0, .ad = 56, .armor = 25, .mr = 30, .attack_speed = 0.625, .ms = 335, .range = 450 },
    .per = .{ .hp = 96, .mp = 60, .hp_regen = 0.55, .mp_regen = 0.60, .ad = 3.5, .armor = 4.5, .mr = 1.3, .as_pct = 0.014 },
    .projectile_speed = 1600,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .zhonyas, .rylais, .rabadons },
    .abilities = .{
        .{ .name = "暗影禁锢", .desc = "释放黑暗球体，对首个命中敌人造成魔法伤害并禁锢 2–3 秒。", .kind = .special, .style = .bolt_magic, .cd = 10, .mana = 60, .dmg = 80, .dmg_per = 55, .ap = 0.90, .dtype = .magic, .range = K.q_r, .radius = 70, .speed = 1200, .cc = .root, .cc_dur = 2.0, .windup = 0.25, .recover = 0.15 },
        .{ .name = "折磨之影", .desc = "创造折磨之地持续 5 秒，每 0.5 秒造成魔法伤害并随目标已损失生命值提升至多 100%。", .kind = .special, .style = .zone_magic, .cd = 12, .mana = 90, .dmg = 9, .dmg_per = 6.5, .ap = 0.10, .dtype = .magic, .range = K.w_r, .radius = K.w_rad, .ticks = 10, .interval = K.w_dt, .windup = 0.25, .recover = 0.10 },
        .{ .name = "黑暗护盾", .desc = "为友军或自己提供护盾持续 5 秒，护盾存续期间免疫一切控制效果。", .kind = .special, .style = .buff_shield, .cd = 26, .cd_per = 2.5, .mana = 80, .range = K.e_r, .shield = 100, .shield_per = 55, .ap = 0.70, .buff_dur = K.e_dur, .windup = 0.10, .recover = 0.10 },
        .{ .name = "灵魂枷锁", .desc = "连接 625 范围内敌方英雄并加速；3 秒内未挣脱则造成额外魔法伤害并眩晕。", .kind = .special, .style = .ult_control, .cd = 120, .cd_per = 10, .mana = 100, .dmg = 200, .dmg_per = 75, .ap = 0.80, .dtype = .magic, .range = K.r_r, .radius = K.r_r, .cc = .stun, .cc_dur = 1.5, .buff_dur = K.r_dur, .windup = 0.25, .recover = 0.15 },
    },
};

const q_rank_defs = blk: {
    var arr: [5]c.data.Ability = undefined;
    for (&arr, 0..) |*a, i| {
        a.* = def.abilities[0];
        a.cc = .root;
        a.cc_dur = 2.0 + 0.25 * @as(f32, @floatFromInt(i));
    }
    break :blk arr;
};
fn isSoulSiphonTarget(kind: c.data.UnitKind) bool {
    return switch (kind) {
        .hero, .siege, .blue_buff, .red_buff, .wolf_big, .turtle, .hen_big, .bug_big, .dragon, .baron => true,
        else => false,
    };
}
fn pickAlly(g: *c.Game, src: c.Entity, range: f32, cursor: ?c.Vec2) c.Entity {
    const my_team = c.teamOf(g, src);
    const my_pos = c.posOf(g, src);
    var best: c.Entity = src;
    var best_score: f32 = if (cursor) |cur| my_pos.dist(cur) else 2.0;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != my_team or u.kind != .hero or c.kits.realmIsolated(g, src, r.e)) continue;
        const p = r.get(.pos).p;
        if (p.dist(my_pos) > range + u.radius) continue;
        const score = if (cursor) |cur| p.dist(cur) else r.get(.health).hp / @max(1.0, r.get(.health).max);
        if (score < best_score) {
            best_score = score;
            best = r.e;
        }
    }
    return best;
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const my_team = c.teamOf(g, e);
    const my_pos = c.posOf(g, e);
    const owner_alive = g.aliveUnit(e) != null;
    if (h.cast.slot == 0) {
        if ((d.u[7] & 0x01) == 0) {
            d.u[7] |= 0x01;
            const q_dir = c.dirTo(my_pos, h.cast.at);
            g.fx(my_pos, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = def.abilities[0].range, .width = def.abilities[0].radius, .dir = q_dir.angle(), .to = my_pos.add(q_dir.mul(def.abilities[0].range)), .team = my_team, .color = c.style.vfx_pal.violet });
        }
    } else d.u[7] &= ~@as(u8, 0x01);
    if (h.cast.slot == 1) {
        if ((d.u[7] & 0x02) == 0) {
            d.u[7] |= 0x02;
            const delta = h.cast.at.sub(my_pos);
            const zone_p = g.nav.snap(if (delta.len() > K.w_r) my_pos.add(delta.norm().mul(K.w_r)) else h.cast.at);
            g.fx(zone_p, .{ .kind = .telegraph_ring, .dur = h.cast.t + c.dt, .radius = K.w_rad, .team = my_team, .color = c.style.vfx_pal.violet });
        }
    } else d.u[7] &= ~@as(u8, 0x02);
    if (h.cast.slot == 3) {
        if ((d.u[7] & 0x04) == 0) {
            d.u[7] |= 0x04;
            g.fx(my_pos, .{ .kind = .telegraph_ring, .dur = h.cast.t + c.dt, .radius = K.r_r, .team = my_team, .color = c.style.vfx_pal.violet });
        }
    } else d.u[7] &= ~@as(u8, 0x04);
    var uq = g.w.query(&.{ .unit, .buffs, .health });
    while (uq.next()) |r| {
        if (r.get(.unit).team != my_team) continue;
        const b = r.get(.buffs);
        if (b.has(.unstoppable) and (!b.has(.shield) or r.get(.health).shield <= 0)) {
            var changed = false;
            for (&b.list) |*x| if ((x.kind == .unstoppable or x.kind == .shield) and x.src.eql(e)) {
                x.* = .{};
                changed = true;
            };
            if (changed) b.settle();
        }
    }
    var r_active = false;
    for (&g.fields.list) |*f| {
        if (f.kind == .none or !f.owner.eql(e) or f.left <= 0) continue;
        if (f.kind == .ground_zone and f.tag == K.w_tag) {
            f.tick_acc += c.dt;
            if (f.tick_acc >= K.w_dt) {
                f.tick_acc -= K.w_dt;
                for (c.effect.queryCircle(g, e, f.team, f.p, f.radius, .{}).slice()) |dst| {
                    const hp = c.hp(g, dst) orelse continue;
                    const missing = c.std.math.clamp((hp.max - hp.hp) / @max(1.0, hp.max), 0.0, 1.0);
                    g.hit(.{ .src = e, .dst = dst, .amount = f.dmg * (1.0 + missing), .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
                }
            }
        } else if (f.kind == .ground_zone and f.tag == K.e_tag) {
            const b = c.buf(g, f.target);
            const hp = c.hp(g, f.target);
            if (g.aliveUnit(f.target) == null or b == null or hp == null or !b.?.has(.unstoppable) or !b.?.has(.shield) or hp.?.shield <= 0) {
                f.* = .{};
            } else f.p = c.posOf(g, f.target);
        } else if (f.kind == .tether and f.tag == K.r_tag) {
            const tu = if (owner_alive) g.aliveUnit(f.target) else null;
            if (tu == null or c.posOf(g, f.target).dist(my_pos) > f.radius + tu.?.radius) {
                f.* = .{};
                continue;
            }
            const tpos = c.posOf(g, f.target);
            if (f.left <= 0.2) {
                g.hit(.{ .src = e, .dst = f.target, .amount = f.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
                _ = c.applyCc(g, e, f.target, .stun, f.cc_dur, 0);
                g.emit(.{ .area = .{ .p = tpos, .dir = c.dirTo(my_pos, tpos).angle(), .radius = 220, .a = &def.abilities[3], .src = e } });
                f.* = .{};
            } else r_active = true;
        }
    }
    d.stacks.count = @intFromBool(r_active);
    d.u[0] = @intFromBool(r_active);
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, _: c.Entity, _: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    if (flags.ability and !flags.proc and dealt > 0 and isSoulSiphonTarget(tu.kind)) _ = c.healUnit(g, src, src, dealt * 0.18);
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const d = c.dyn(ctx.h);
    const r_idx = c.rankIdx(ctx.spell.rank, 5);
    switch (ctx.spell.origin_slot) {
        0 => _ = c.spawnLinear(g, e, ctx.cursor, &q_rank_defs[r_idx], ctx.dmg, .{ .speed = 1200, .range = K.q_r, .width = 70, .pierce = false, .color = ctx.spell.def.color }),
        1 => {
            const my_pos = c.posOf(g, e);
            const delta = ctx.cursor.sub(my_pos);
            const zone_p = g.nav.snap(if (delta.len() > K.w_r) my_pos.add(delta.norm().mul(K.w_r)) else ctx.cursor);
            const tick_dmg = 9.0 + 6.5 * @as(f32, @floatFromInt(r_idx)) + 0.10 * ctx.stats.ap;
            if (c.spawnZone(g, e, zone_p, K.w_rad, K.w_dur, .{ .dmg = tick_dmg, .slot = 1, .tag = K.w_tag })) |f| f.tick_acc = K.w_dt + c.dt * 0.5;
            g.emit(.{ .area = .{ .p = zone_p, .dir = c.dirTo(my_pos, zone_p).angle(), .radius = K.w_rad, .a = ctx.spell.def, .src = e } });
        },
        2 => {
            const ally = pickAlly(g, e, K.e_r, ctx.cursor);
            c.shieldUnit(g, ally, 100.0 + 55.0 * @as(f32, @floatFromInt(r_idx)) + 0.70 * ctx.stats.ap, K.e_dur);
            if (c.buf(g, ally)) |b| for (&b.list) |*bx| if (bx.kind == .shield and bx.src.isNone() and bx.time > 0 and bx.value > 0) {
                bx.src = e;
            };
            c.addBuff(g, ally, .{ .kind = .unstoppable, .value = 1, .time = K.e_dur, .src = e });
            for (&g.fields.list) |*f| if (f.kind == .ground_zone and f.owner.eql(e) and f.tag == K.e_tag and f.target.eql(ally)) {
                f.* = .{};
            };
            const ally_pos = c.posOf(g, ally);
            if (c.spawnZone(g, e, ally_pos, K.e_rad, K.e_dur, .{ .slot = 2, .tag = K.e_tag, .no_vfx = true })) |f| f.target = ally;
            g.emit(.{ .area = .{ .p = ally_pos, .dir = 0, .radius = K.e_rad, .a = ctx.spell.def, .src = e } });
        },
        3 => {
            const r_ult: f32 = @floatFromInt(c.rankIdx(ctx.spell.rank, 3));
            const r_dmg = 200.0 + 75.0 * r_ult + 0.80 * ctx.stats.ap;
            const stun_dur = 1.5 + 0.25 * r_ult;
            c.addBuff(g, e, .{ .kind = .ms, .value = 0.20 + 0.20 * r_ult, .time = K.r_dur, .src = e });
            const my_team = c.teamOf(g, e);
            const my_pos = c.posOf(g, e);
            var linked = false;
            for (c.effect.queryCircle(g, e, my_team, my_pos, K.r_r, .{ .heroes_only = true }).slice()) |tgt| {
                g.hit(.{ .src = e, .dst = tgt, .amount = r_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
                if (g.fields.spawnTether(e, tgt, my_team, my_pos, K.r_r, 3.2, r_dmg, .magic)) |idx| {
                    const f = &g.fields.list[idx];
                    f.follow_owner = true;
                    f.cc = .stun;
                    f.cc_dur = stun_dur;
                    f.slot = 3;
                    f.tag = K.r_tag;
                    linked = true;
                }
            }
            d.stacks.count = @intFromBool(linked);
            d.u[0] = @intFromBool(linked);
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    return switch (ctx.slot) {
        0 => c.aiLead(ctx, K.q_r * 0.92, 0.25),
        1 => c.aiLead(ctx, K.w_r * 0.94, 0.15),
        2 => blk: {
            const ally = pickAlly(ctx.g, ctx.e, K.e_r, null);
            const ahp = c.hp(ctx.g, ally) orelse break :blk false;
            break :blk if (ahp.hp < ahp.max * 0.85 or ctx.dist <= 650) ctx.cast(c.posOf(ctx.g, ally)) else false;
        },
        3 => c.aiTarget(ctx, K.r_r * 0.90),
        else => false,
    };
}
fn morgRig(fx: ?f32) !c.Rig {
    var r = try c.Rig.init(.morgana);
    r.maxFoe();
    if (fx) |x| r.foeAt(x, 7000);
    r.run(0.05);
    r.fullMp();
    return r;
}
fn hasMorgField(r: *const c.Rig, kind: c.field.Kind, tag: u8, slot: u8) bool {
    for (r.g.fields.list) |f| if (f.kind == kind and f.owner.eql(r.me) and f.tag == tag and f.slot == slot) return true;
    return false;
}
fn hasRingFx(r: *const c.Rig, rad: f32) bool {
    var fq = r.g.w.query(&.{.fx});
    while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == rad) return true;
    return false;
}
fn spawnCreep(r: *c.Rig, kind: c.data.UnitKind, x: f32, y: f32, rad: f32) void {
    _ = r.g.w.spawnWith(.{ .pos = c.comp.Position{ .p = .{ .x = x, .y = y }, .prev = .{ .x = x, .y = y } }, .unit = c.comp.Unit{ .kind = kind, .team = 1, .radius = rad }, .health = c.comp.Health{ .hp = 2000, .max = 2000 }, .stats = c.data.Stats{ .hp = 2000 }, .buffs = c.comp.Buffs{} });
}

test "morgana Q deals magic damage and roots for 3s at rank 5" {
    var r = try morgRig(6750);
    defer r.deinit();
    const foe_hp_before = r.foeHp(r.foe);
    r.cast(0, .{ .x = 6750, .y = 7000 });
    r.run(0.05);
    try c.std.testing.expect(r.hasFx(.telegraph_rect));
    r.run(0.65);
    r.stop();
    try c.std.testing.expect(r.foeHp(r.foe) < foe_hp_before and r.hasBuff(r.foe, .root));
    r.run(1.8);
    try c.std.testing.expect(r.hasBuff(r.foe, .root));
}
test "morgana W deals 10 ticks and amplifies damage on missing HP" {
    var r = try morgRig(6800);
    defer r.deinit();
    const fhp = c.hp(r.g, r.foe).?;
    const full_hp_before = fhp.hp;
    r.cast(1, .{ .x = 6800, .y = 7000 });
    r.run(0.05);
    try c.std.testing.expect(hasRingFx(&r, K.w_rad));
    r.run(0.30);
    try c.std.testing.expect(hasMorgField(&r, .ground_zone, K.w_tag, 1));
    r.run(4.75);
    r.stop();
    const dmg_full = full_hp_before - fhp.hp;
    try c.std.testing.expect(dmg_full > 150);
    r.run(8.0);
    r.fullMp();
    fhp.hp = fhp.max * 0.25;
    const low_hp_before = fhp.hp;
    r.cast(1, .{ .x = 6800, .y = 7000 });
    r.run(5.1);
    r.stop();
    try c.std.testing.expect(low_hp_before - fhp.hp > dmg_full * 1.4);
}
test "morgana E blocks all CC while shield holds and loses immunity when broken" {
    var r = try morgRig(6800);
    defer r.deinit();
    const expect = c.std.testing.expect;
    r.cast(2, r.myPos());
    r.run(0.3);
    try expect(c.hp(r.g, r.me).?.shield > 250 and hasMorgField(&r, .ground_zone, K.e_tag, 2));
    try expect(!c.applyCc(r.g, r.foe, r.me, .stun, 2.0, 0) and !c.applyCc(r.g, r.foe, r.me, .slow, 2.0, 0.5) and !r.hasBuff(r.me, .stun));
    r.g.hit(.{ .src = r.foe, .dst = r.me, .amount = 450, .dtype = .true_damage, .flags = .{ .ability = true } });
    r.run(0.05);
    try expect(!hasMorgField(&r, .ground_zone, K.e_tag, 2) and c.applyCc(r.g, r.foe, r.me, .slow, 1.5, 0.4) and r.hasBuff(r.me, .slow));
}
test "morgana R damages, grants MS, and stuns after 3s if target stays in range" {
    var r = try morgRig(6700);
    defer r.deinit();
    const expect = c.std.testing.expect;
    const base_ms = c.st(r.g, r.me).?.ms;
    const foe_hp_before = r.foeHp(r.foe);
    r.cast(3, r.foePos());
    r.run(0.05);
    try expect(hasRingFx(&r, K.r_r));
    r.run(0.40);
    const foe_hp_mid = r.foeHp(r.foe);
    try expect(foe_hp_mid < foe_hp_before and c.st(r.g, r.me).?.ms > base_ms * 1.4 and !r.hasBuff(r.foe, .stun) and c.hero(r.g, r.me).?.kit.dyn.stacks.count == 1 and hasMorgField(&r, .tether, K.r_tag, 3));
    r.run(3.1);
    try expect(r.foeHp(r.foe) < foe_hp_mid and r.hasBuff(r.foe, .stun) and c.hero(r.g, r.me).?.kit.dyn.stacks.count == 0);
}
test "morgana R tether breaks if target leaves 625 range" {
    var r = try morgRig(6700);
    defer r.deinit();
    r.cast(3, r.foePos());
    r.run(0.05);
    try c.std.testing.expect(hasRingFx(&r, K.r_r));
    r.run(0.40);
    const foe_hp_mid = r.foeHp(r.foe);
    r.foeAt(7600, 7000);
    r.run(3.0);
    try c.std.testing.expect(!r.hasBuff(r.foe, .stun) and r.foeHp(r.foe) >= foe_hp_mid - 1 and c.hero(r.g, r.me).?.kit.dyn.stacks.count == 0);
}
test "morgana passive Soul Siphon heals on siege minion and monster but not melee minion" {
    var r = try morgRig(null);
    defer r.deinit();
    spawnCreep(&r, .siege, 6800, 7000, 55.7);
    spawnCreep(&r, .melee, 6400, 7400, 35.7);
    r.run(0.05);
    const my_hp = c.hp(r.g, r.me).?;
    my_hp.hp = my_hp.max * 0.4;
    const hp_before_melee = my_hp.hp;
    r.fullMp();
    r.cast(0, .{ .x = 6400, .y = 7400 });
    r.run(0.7);
    r.stop();
    try c.std.testing.expect(my_hp.hp < hp_before_melee + 25);
    r.run(10.5);
    r.fullMp();
    my_hp.hp = my_hp.max * 0.4;
    const hp_before_siege = my_hp.hp;
    r.cast(0, .{ .x = 6800, .y = 7000 });
    r.run(0.7);
    r.stop();
    try c.std.testing.expect(my_hp.hp > hp_before_siege + 40);
}
