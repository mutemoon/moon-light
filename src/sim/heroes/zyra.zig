const c = @import("common.zig");

const K = .{ .t_plant = @as(u8, 1), .t_lash = @as(u8, 2), .t_seed = @as(u8, 10), .p_iv = @as(f32, 10.0), .p_ttl = @as(f32, 6.0), .s_ttl = @as(f32, 30.0), .max_pl = @as(u8, 8), .q_rng = @as(f32, 800), .q_hspan = @as(f32, 375), .q_hw = @as(f32, 110), .q_del = @as(f32, 0.625), .w_rng = @as(f32, 850), .w_spd = @as(f32, 3400), .e_rng = @as(f32, 1100), .e_hw = @as(f32, 70), .e_spd = @as(f32, 1150), .r_rng = @as(f32, 700), .r_rad = @as(f32, 500), .r_del = @as(f32, 2.0), .r_ku = @as(f32, 1.0) };

pub const def: c.data.HeroDef = .{
    .name = "婕拉",
    .title = "荆棘之兴",
    .role = "法师 / 辅助",
    .lore = "复苏的荆棘女王，将种子撒遍战场并以荆棘法术催生噬人花丛与缠绕蔓藤。",
    .passive = .{ "荆棘花园", "周期性在周围生长植物或种子，并在击杀敌人后于死亡位置生成持续 6 秒的植物。" },
    .base = .{ .hp = 574, .mp = 418, .hp_regen = 1.1, .mp_regen = 2.6, .ad = 53, .armor = 29, .mr = 30, .attack_speed = 0.625, .ms = 340, .range = 575 },
    .per = .{ .hp = 93, .mp = 25, .hp_regen = 0.10, .mp_regen = 0.08, .ad = 3.2, .armor = 4.2, .mr = 1.3, .as_pct = 0.021 },
    .projectile_speed = 1700,
    .visual_base = .irelia,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .rylais, .rabadons, .void_staff, .zhonyas },
    .abilities = .{
        .{ .name = "致命绽放", .desc = "在目标位置布下荆棘花阵，0.625 秒后沿横向矩形引爆并创造攻击敌人的植物，同时催生范围内的种子。", .kind = .special, .style = .zone_magic, .cd = 7.0, .cd_per = 0.5, .mana = 40, .dmg = 60, .dmg_per = 35, .ap = 0.50, .dtype = .magic, .range = K.q_rng, .radius = K.q_hspan, .windup = 0.25, .recover = 0.1 },
        .{ .name = "生长之种", .desc = "瞬发在目标位置种下一颗持续 30 秒的种子（上限 3-7 颗，充能基于 Q 等级），可被 Q/E 激活为植物。", .kind = .special, .style = .summon_cast, .cd = 0.5, .mana = 20, .dtype = .magic, .range = K.w_rng, .radius = 75, .windup = 0.0, .recover = 0.0 },
        .{ .name = "缠绕之根", .desc = "召唤向前蔓延的蔓藤弹道，造成伤害、禁锢敌人 1-2 秒并击退敌人与植物，同时催生沿途种子。", .kind = .special, .style = .ult_control, .cd = 14, .cd_per = 1, .mana = 70, .dmg = 60, .dmg_per = 45, .ap = 0.60, .dtype = .magic, .range = K.e_rng, .radius = K.e_hw, .speed = K.e_spd, .cc = .root, .cc_dur = 1.0, .windup = 0.25, .recover = 0.1 },
        .{ .name = "荆棘呼啸", .desc = "在目标区域召唤巨大荆棘丛林造成魔法伤害与种子催生，2 秒后蔓藤收束击飞敌人 1 秒并激怒范围内植物。", .kind = .special, .style = .ult_burst, .cd = 130, .cd_per = 15, .mana = 100, .dmg = 180, .dmg_per = 85, .ap = 0.70, .dtype = .magic, .range = K.r_rng, .radius = K.r_rad, .cc = .knockup, .cc_dur = K.r_ku, .windup = 0.25, .recover = 0.15 },
    },
};

const e_rank_defs = blk: {
    var arr: [5]c.data.Ability = undefined;
    for (&arr, 0..) |*a, i| {
        var base = def.abilities[2];
        base.cc = .root;
        base.cc_dur = 1.0 + 0.25 * @as(f32, @floatFromInt(i));
        a.* = base;
    }
    break :blk arr;
};

fn isPlantTag(tag: u8) bool {
    return tag == K.t_plant or tag == K.t_lash;
}
fn ensureWCharges(g: *const c.Game, e: c.Entity, h: *c.comp.Hero) void {
    if (h.rank[1] == 0) return;
    const base = 18.0 - 1.5 * @as(f32, @floatFromInt(@max(@as(u8, 1), h.rank[0]) - 1));
    const rech = base * 100.0 / (100.0 + c.statsOf(g, e).haste);
    if (h.spell.charges[1].max <= 1) c.spellbook.initCharges(h, 1, 2, rech, 2) else h.spell.charges[1].recharge = rech;
}
fn countSeeds(g: *const c.Game, owner: c.Entity) u8 {
    var n: u8 = 0;
    for (g.fields.list) |f| if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(owner) and f.tag == K.t_seed) {
        n +|= 1;
    };
    return n;
}
fn spawnSeed(g: *c.Game, owner: c.Entity, h: *const c.comp.Hero, at: c.Vec2) void {
    const cap = c.std.math.clamp(2 +| h.rank[1], 3, 7);
    while (countSeeds(g, owner) >= cap) {
        var oldest: ?usize = null;
        var min_left: f32 = c.std.math.floatMax(f32);
        for (g.fields.list, 0..) |f, i| if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(owner) and f.tag == K.t_seed and f.left < min_left) {
            min_left = f.left;
            oldest = i;
        };
        if (oldest) |idx| g.fields.list[idx] = .{} else break;
    }
    _ = c.spawnZone(g, owner, c.kits.clampPos(g, owner, g.nav.snap(at)), 75, K.s_ttl, .{ .slot = 1, .tag = K.t_seed });
}
fn spawnPlant(g: *c.Game, owner: c.Entity, h: *const c.comp.Hero, at: c.Vec2, melee: bool) void {
    const st = c.statsOf(g, owner);
    const lv: f32 = @floatFromInt(h.level);
    _ = c.summon.spawn(g, .{ .owner = owner, .team = c.teamOf(g, owner), .kind = .turret, .p = c.kits.clampPos(g, owner, g.nav.snap(at)), .hp = 200 + 20 * lv, .ad = 20 + 4 * lv + 0.15 * st.ap, .armor = 20, .mr = 20, .ms = 0, .range = if (melee) 425 else 575, .attack_speed = 0.85, .proj_speed = if (melee) 0 else 1300, .radius = 35, .ttl = K.p_ttl, .tag = if (melee) K.t_lash else K.t_plant });
    while (true) {
        var count: u8 = 0;
        var oldest: c.Entity = .none;
        var min_ttl: f32 = c.std.math.floatMax(f32);
        var q = g.w.query(&.{ .summon, .unit });
        while (q.next()) |r| {
            const s = r.get(.summon);
            if (!r.get(.unit).alive or !s.owner.eql(owner) or !isPlantTag(s.tag)) continue;
            count +|= 1;
            if (s.ttl < min_ttl) {
                min_ttl = s.ttl;
                oldest = r.e;
            }
        }
        if (count <= K.max_pl or oldest.isNone()) break;
        if (g.w.get(oldest, .summon)) |s| s.explode_dmg = 0;
        if (c.unit(g, oldest)) |u| u.alive = false;
        g.w.kill(oldest);
    }
}
fn pointInRect(pt: c.Vec2, origin: c.Vec2, dir: c.Vec2, length: f32, half_width: f32) bool {
    const rel = pt.sub(origin);
    const along = rel.dot(dir);
    return along >= -25 and along <= length + 25 and @abs(rel.dot(c.Vec2.init(-dir.y, dir.x))) <= half_width + 25;
}
fn bloomSeeds(g: *c.Game, owner: c.Entity, h: *const c.comp.Hero, melee: bool, at: c.Vec2, rad_or_len: f32, rect: ?struct { dir: c.Vec2, hw: f32 }) u8 {
    var count: u8 = 0;
    for (&g.fields.list) |*f| if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(owner) and f.tag == K.t_seed) {
        const hit = if (rect) |rc| pointInRect(f.p, at, rc.dir, rad_or_len, rc.hw) else f.p.dist(at) <= rad_or_len;
        if (!hit) continue;
        const sp = f.p;
        f.* = .{};
        spawnPlant(g, owner, h, sp, melee);
        count +|= 1;
    };
    return count;
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    const sp = c.spellbook.resolveSlot(h, slot);
    if (!sp.is_override and (slot == 0 or slot == 2)) return c.manaLinear(h.rank[slot], if (slot == 0) 40 else 70, 5);
    return c.spellbook.effectiveManaCost(sp);
}
pub fn canCast(_: *c.Game, _: c.Entity, h: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    return slot != 1 or h.spell.charges[1].max <= 1 or h.spell.charges[1].charges > 0;
}
pub fn onDeath(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    g.fields.clearSlot(g, e, 3);
    h.kit.dyn.f[1] = 0;
    h.kit.dyn.f[3] = 0;
    h.kit.dyn.f[5] = 0;
    h.kit.dyn.ent[0] = .none;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const p = c.posOf(ctx.g, ctx.e);
    const dir = c.dirTo(p, ctx.cursor);
    const a = ctx.spell.def;
    switch (ctx.spell.origin_slot) {
        0 => {
            const at = c.kits.clampPos(ctx.g, ctx.e, p.add(dir.mul(@min(K.q_rng, p.dist(ctx.cursor)))));
            const perp = c.Vec2.init(-dir.y, dir.x);
            const p_left = at.sub(perp.mul(K.q_hspan));
            d.pt[0..2].* = .{ at, dir };
            d.f[1..3].* = .{ K.q_del, ctx.dmg };
            ctx.g.fx(p_left, .{ .kind = .telegraph_rect, .dur = K.q_del, .radius = K.q_hspan * 2.0, .width = K.q_hw, .dir = perp.angle(), .to = at.add(perp.mul(K.q_hspan)), .team = c.teamOf(ctx.g, ctx.e), .color = c.style.vfx_pal.ember });
            for ([_]f32{ -240, -80, 80, 240 }) |off| ctx.g.emit(.{ .area = .{ .p = at.add(perp.mul(off)), .dir = dir.angle(), .radius = 90, .a = a, .src = ctx.e, .variant = 1 } });
        },
        1 => {
            ensureWCharges(ctx.g, ctx.e, ctx.h);
            if (d.f[3] > 0) spawnSeed(ctx.g, ctx.e, ctx.h, d.pt[2]);
            const at = c.kits.clampPos(ctx.g, ctx.e, ctx.g.nav.snap(p.add(dir.mul(@min(K.w_rng, p.dist(ctx.cursor))))));
            const fly_d = @max(1.0, p.dist(at));
            const land_dur = c.std.math.clamp(fly_d / K.w_spd, 0.08, 0.18);
            _ = c.spawnLinear(ctx.g, ctx.e, at, a, 0, .{ .start = p, .dir = c.dirTo(p, at), .speed = fly_d / land_dur, .range = fly_d, .width = 24, .dtype = .magic, .color = c.style.vfx_pal.rose, .blockable = false, .reflectable = false, .no_collide = true, .arc_h = 0.55 });
            d.pt[2] = at;
            d.f[3] = land_dur;
        },
        2 => {
            d.ent[0] = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, &e_rank_defs[c.rankIdx(ctx.spell.rank, e_rank_defs.len)], ctx.dmg, .{ .start = p.add(dir.mul(40)), .dir = dir, .speed = K.e_spd, .range = K.e_rng, .width = K.e_hw, .dtype = .magic, .pierce = true, .color = c.style.vfx_pal.venom, .size = K.e_hw });
            d.u[0] = 0;
        },
        3 => {
            const at = c.kits.clampPos(ctx.g, ctx.e, p.add(dir.mul(@min(K.r_rng, p.dist(ctx.cursor)))));
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 3);
            _ = c.spawnZone(ctx.g, ctx.e, at, K.r_rad, K.r_del, .{ .slot = 3 });
            _ = c.circleHit(ctx.g, ctx.e, at, K.r_rad, a, ctx.dmg, .{}, .{});
            _ = bloomSeeds(ctx.g, ctx.e, ctx.h, false, at, K.r_rad, null);
            d.pt[3] = at;
            d.f[5] = K.r_del;
            ctx.g.fx(at, .{ .kind = .telegraph_ring, .dur = K.r_del, .radius = K.r_rad, .team = c.teamOf(ctx.g, ctx.e), .color = c.style.vfx_pal.blood });
            ctx.g.emit(.{ .area = .{ .p = at, .dir = dir.angle(), .radius = K.r_rad, .a = a, .src = ctx.e, .variant = 1 } });
        },
        else => {},
    }
}
pub fn onKill(g: *c.Game, killer: c.Entity, kh: *c.comp.Hero, victim: c.Entity, _: c.data.UnitKind) void {
    spawnPlant(g, killer, kh, c.posOf(g, victim), false);
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    if (g.aliveUnit(e) == null) return;
    ensureWCharges(g, e, h);
    const my_pos = c.posOf(g, e);
    const my_team = c.teamOf(g, e);
    if (h.cast.slot == 2) {
        if ((h.kit.dyn.u[1] & 0x01) == 0) {
            h.kit.dyn.u[1] |= 0x01;
            const e_dir = c.dirTo(my_pos, h.cast.at);
            g.fx(my_pos, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = K.e_rng, .width = K.e_hw, .dir = e_dir.angle(), .to = my_pos.add(e_dir.mul(K.e_rng)), .team = my_team, .color = c.style.vfx_pal.rose });
        }
    } else h.kit.dyn.u[1] &= ~@as(u8, 0x01);
    if (c.tickWindow(&h.kit.dyn.f[1])) {
        const at = h.kit.dyn.pt[0];
        const dir = h.kit.dyn.pt[1];
        const perp = c.Vec2.init(-dir.y, dir.x);
        const p_left = at.sub(perp.mul(K.q_hspan));
        const qa = &def.abilities[0];
        _ = c.rectHit(g, e, p_left, perp.angle(), K.q_hspan * 2.0, K.q_hw, qa, h.kit.dyn.f[2], .{});
        if (bloomSeeds(g, e, h, false, p_left, K.q_hspan * 2.0, .{ .dir = perp, .hw = K.q_hw + 15 }) == 0) spawnPlant(g, e, h, at, false);
        g.emit(.{ .area = .{ .p = at, .dir = perp.angle(), .radius = K.q_hspan, .a = qa, .src = e, .variant = 0 } });
    }
    if (c.tickWindow(&h.kit.dyn.f[3])) {
        const at = h.kit.dyn.pt[2];
        spawnSeed(g, e, h, at);
        g.emit(.{ .area = .{ .p = at, .dir = 0, .radius = 75, .a = &def.abilities[1], .src = e } });
    }
    const pe = h.kit.dyn.ent[0];
    if (!pe.isNone()) {
        if (g.w.get(pe, .proj)) |pr| {
            const ppos = c.pos(g, pe).?;
            const seg_len = @max(ppos.p.sub(ppos.prev).len(), 1.0);
            const seg_dir = pr.dir;
            while (h.kit.dyn.u[0] < pr.nhits) : (h.kit.dyn.u[0] += 1) if (!pr.hits[h.kit.dyn.u[0]].isNone()) c.displaceUnit(g, pr.hits[h.kit.dyn.u[0]], pr.start_p, 60);
            var pq = g.w.query(&.{ .summon, .unit, .pos });
            while (pq.next()) |r| {
                const s = r.get(.summon);
                if (!r.get(.unit).alive or !s.owner.eql(e) or !isPlantTag(s.tag)) continue;
                const pos = r.get(.pos);
                if (pointInRect(pos.p, ppos.prev, seg_dir, seg_len, K.e_hw)) {
                    const pushed = c.kits.clampPos(g, r.e, g.nav.snap(pos.p.add(seg_dir.mul(65))));
                    pos.p = pushed;
                    pos.prev = pushed;
                }
            }
            _ = bloomSeeds(g, e, h, true, ppos.prev, seg_len, .{ .dir = seg_dir, .hw = K.e_hw });
        } else h.kit.dyn.ent[0] = .none;
    }
    if (c.tickWindow(&h.kit.dyn.f[5])) {
        g.fields.clearSlot(g, e, 3);
        const at = h.kit.dyn.pt[3];
        const ra = &def.abilities[3];
        _ = c.circleHit(g, e, at, K.r_rad, ra, 0, .{ .kind = .knockup, .dur = K.r_ku }, .{});
        _ = bloomSeeds(g, e, h, false, at, K.r_rad, null);
        var q = g.w.query(&.{ .summon, .unit, .pos });
        while (q.next()) |r| {
            const s = r.get(.summon);
            if (r.get(.unit).alive and s.owner.eql(e) and isPlantTag(s.tag) and r.get(.pos).p.dist(at) <= K.r_rad) {
                s.ttl = @max(s.ttl, 4.0);
                c.addBuff(g, r.e, .{ .kind = .stats, .time = 4.0, .stats = .{ .as_pct = 0.50 } });
            }
        }
        g.emit(.{ .area = .{ .p = at, .dir = 0, .radius = K.r_rad, .a = ra, .src = e, .variant = 0 } });
    }
    h.kit.dyn.f[0] += c.dt;
    if (h.kit.dyn.f[0] >= K.p_iv) {
        h.kit.dyn.f[0] -= K.p_iv;
        const foe = c.nearestEnemy(g, e, my_pos, 750);
        if (!foe.isNone()) spawnPlant(g, e, h, my_pos.add(c.dirTo(my_pos, c.posOf(g, foe)).mul(160)), false) else spawnSeed(g, e, h, my_pos.add(c.Vec2.fromAngle(if (c.pos(g, e)) |pos| pos.face else 0).mul(160)));
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    return c.standardAiCombo(ctx);
}

const t = c.std.testing;
fn goZyra(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}
fn rigZyra(foe_x: ?f32) !c.Rig {
    var r = try c.Rig.init(.zyra);
    r.fullMp();
    if (foe_x) |fx| r.foeAt(fx, 7000);
    return r;
}
test "zyra q emits telegraph_rect, delays 0.625s, damages enemy and creates attacking plant" {
    var r = try rigZyra(6800);
    defer r.deinit();
    const hp0 = r.foeHp(r.foe);
    goZyra(&r, 0, .{ .x = 6800, .y = 7000 }, 0.45);
    try t.expect(r.hasFx(.telegraph_rect) and hp0 == r.foeHp(r.foe));
    r.run(0.50);
    try t.expect(r.foeHp(r.foe) < hp0 and c.summon.countOwned(r.g, r.me, K.t_plant) >= 1);
    const hp_mid = r.foeHp(r.foe);
    r.run(2.0);
    try t.expect(r.foeHp(r.foe) < hp_mid);
}
test "zyra w plants seeds with slot 1 that q blooms into plants" {
    var r = try rigZyra(null);
    defer r.deinit();
    r.tick();
    goZyra(&r, 1, .{ .x = 6750, .y = 7000 }, 0.6);
    goZyra(&r, 1, .{ .x = 6780, .y = 7040 }, 0.3);
    try t.expectEqual(@as(u8, 2), countSeeds(r.g, r.me));
    for (r.g.fields.list) |f| if (f.kind == .ground_zone and f.tag == K.t_seed) try t.expectEqual(@as(u8, 1), f.slot);
    goZyra(&r, 0, .{ .x = 6765, .y = 7020 }, 1.0);
    try t.expect(countSeeds(r.g, r.me) == 0 and c.summon.countOwned(r.g, r.me, K.t_plant) == 2);
}
test "zyra e fires piercing projectile that roots and knocks back, and r delays 2s knockup" {
    var r = try rigZyra(6750);
    defer r.deinit();
    const start_x = r.foePos().x;
    const hp0 = r.foeHp(r.foe);
    goZyra(&r, 2, .{ .x = 6850, .y = 7000 }, 0.12);
    try t.expect(r.hasFx(.telegraph_rect));
    r.run(0.5);
    try t.expect(r.foeHp(r.foe) < hp0 and r.hasBuff(r.foe, .root) and r.foePos().x > start_x);
    r.run(0.3);
    const hp_pre_r = r.foeHp(r.foe);
    goZyra(&r, 3, r.foePos(), 0.5);
    try t.expect(r.foeHp(r.foe) < hp_pre_r and !r.hasBuff(r.foe, .knockup));
    var rfq = r.g.w.query(&.{.fx});
    try t.expect(while (rfq.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == K.r_rad) break true;
    } else false);
    r.run(1.9);
    try t.expect(r.hasBuff(r.foe, .knockup));
}
test "zyra passive spawns plant on enemy kill" {
    var r = try rigZyra(6750);
    defer r.deinit();
    c.hp(r.g, r.foe).?.hp = 50;
    goZyra(&r, 2, .{ .x = 6750, .y = 7000 }, 0.7);
    try t.expect(c.summon.countOwned(r.g, r.me, K.t_plant) >= 1);
}
