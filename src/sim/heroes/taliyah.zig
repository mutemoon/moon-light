const c = @import("common.zig");

const K = .{ .t_wg = @as(u8, 71), .t_e = @as(u8, 72), .wg_r = @as(f32, 250), .wg_dur = @as(f32, 25.0), .q_r = @as(f32, 1000), .q_spd = @as(f32, 1800), .q_w = @as(f32, 55), .w_del = @as(f32, 0.792), .w_r = @as(f32, 225), .w_kb = @as(f32, 400), .e_dur = @as(f32, 4.0), .e_r = @as(f32, 800), .e_hw = @as(f32, 220), .r_dur = @as(f32, 4.5), .r_win = @as(f32, 4.2) };
const boulder_abilities = blk: {
    var arr: [5]c.data.Ability = undefined;
    for (&arr, 0..) |*a, i| a.* = .{ .name = "石穿", .desc = "强化石穿巨石", .kind = .bolt, .style = .bolt_magic, .cd = 0, .mana = 0, .dtype = .magic, .color = c.style.gold, .cc = .slow, .cc_dur = 2.0, .cc_amt = 0.20 + 0.05 * @as(f32, @floatFromInt(i)) };
    break :blk arr;
};

pub const def: c.data.HeroDef = .{
    .name = "塔莉垭",
    .title = "岩雀",
    .role = "法师",
    .lore = "以意念编织岩石与大地、穿行山脊之间的织石者。",
    .passive = .{ "岩石滑行", "在地形附近获得 10–40% 移动速度加成，离开地形后在 3 秒内衰减。" },
    .base = .{ .hp = 550, .mp = 470, .hp_regen = 1.4, .mp_regen = 1.6, .ad = 58, .armor = 21, .mr = 30, .attack_speed = 0.625, .ms = 335, .range = 525 },
    .per = .{ .hp = 104, .mp = 30, .hp_regen = 0.14, .mp_regen = 0.16, .ad = 3.3, .armor = 4.7, .mr = 1.3, .as_pct = 0.0136 },
    .projectile_speed = 1400,
    .visual_base = .riven,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .rylais, .zhonyas, .rabadons, .void_staff },
    .abilities = .{
        .{ .name = "石穿", .desc = "投掷 5 个石碎片各造成 50–120 (+50% AP) 魔法伤害并留下掘石场；在掘石场上施放变为巨石，造成 90–216 (+90% AP) 魔法伤害并减速 20–40%。", .kind = .special, .style = .bolt_magic, .cd = 7, .cd_per = 1, .mana = 55, .dmg = 50, .dmg_per = 17.5, .ap = 0.50, .dtype = .magic, .range = K.q_r, .radius = K.q_w, .speed = K.q_spd, .color = c.style.vfx_pal.sand, .windup = 0.25, .recover = 0.1 },
        .{ .name = "地震推", .desc = "延迟 0.792 秒后创造地震，将目标区域敌人击飞并击退 400 单位。", .kind = .special, .style = .zone_magic, .cd = 14, .cd_per = 1.5, .mana = 40, .dtype = .magic, .range = 900, .radius = K.w_r, .delay = K.w_del, .push = K.w_kb, .color = c.style.vfx_pal.ember, .cc = .knockup, .cc_dur = 0.5, .windup = 0.2, .recover = 0.1 },
        .{ .name = "破碎大地", .desc = "创造持续 4 秒、至多 18 颗碎石的岩石地带，造成 60–240 (+60% AP) 魔法伤害与 20% 减速；位移触碰岩石时引爆并眩晕 0.75–2 秒。", .kind = .special, .style = .zone_magic, .cd = 14, .mana = 90, .dmg = 60, .dmg_per = 45, .ap = 0.60, .dtype = .magic, .range = K.e_r, .radius = K.e_hw, .color = c.style.vfx_pal.ember, .cc = .slow, .cc_amt = 0.20, .cc_dur = 2.0, .windup = 0.25, .recover = 0.1 },
        .{ .name = "织墙者", .desc = "在 2500/4500/6500 范围内织出持续 4.5 秒的岩石墙，二段可骑墙飞跃并穿墙。", .kind = .special, .style = .wall_field, .cd = 180, .cd_per = 30, .mana = 100, .range = 2500, .radius = 140, .color = c.style.ui.mp, .windup = 0.90, .recover = 0.1 },
    },
};

fn findOwnZone(g: *const c.Game, owner: c.Entity, tag: u8, within: ?c.Vec2) ?usize {
    for (g.fields.list, 0..) |f, i| if (f.kind == .ground_zone and f.left > 0 and f.tag == tag and f.owner.eql(owner) and (within == null or within.?.dist(f.p) <= f.radius)) return i;
    return null;
}
fn rRange(rank: u8) f32 {
    return 2500.0 + 2000.0 * @as(f32, @floatFromInt(c.rankIdx(rank, 3)));
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    const sp = c.spellbook.resolveSlot(h, slot);
    if (sp.is_override) return c.spellbook.effectiveManaCost(sp);
    if (sp.origin_slot >= 4) return sp.def.mana;
    return @max(0.0, c.manaLinear(sp.rank, ([4]f32{ 55, 40, 90, 100 })[sp.origin_slot], ([4]f32{ 5, -10, 0, 0 })[sp.origin_slot]));
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const ms = c.dynConst(h).f[1];
    if (ms > 0) s.ms *= (1.0 + ms);
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    const d = c.dyn(h);
    if (slot != 3 or !d.recast.active()) return false;
    _ = d.recast.advance(K.r_win);
    const pos = c.posOf(g, e);
    const dir = c.dirTo(pos, cursor);
    var ride_at = cursor;
    if (!g.nav.walkable(ride_at)) {
        var step: f32 = 40.0;
        while (step <= 360.0) : (step += 40.0) if (g.nav.walkable(cursor.add(dir.mul(step)))) {
            ride_at = cursor.add(dir.mul(step));
            break;
        };
    }
    if (c.dashUnit(g, e, .{ .cursor = ride_at, .range = 1400, .speed = 1500, .wall_mode = .cross_if_landable, .surf_y = 1.25, .arc_h = 0.40 })) {
        if (c.unit(g, e)) |u| u.reveal = 1.2;
        d.u[5] = 1;
        g.emit(.{ .area = .{ .p = pos, .dir = dir.angle(), .radius = 120.0, .a = &def.abilities[3], .src = e, .variant = 1 } });
    }
    return true;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const team = c.teamOf(ctx.g, ctx.e);
    const pos = c.posOf(ctx.g, ctx.e);
    const rank = @max(@as(u8, 1), ctx.spell.rank);
    switch (ctx.spell.origin_slot) {
        0 => if (findOwnZone(ctx.g, ctx.e, K.t_wg, pos)) |wg_idx| {
            const wg_pos = ctx.g.fields.list[wg_idx].p;
            ctx.g.fields.list[wg_idx] = .{};
            const r_idx = c.rankIdx(rank, 5);
            const dir = c.dirTo(pos, ctx.cursor);
            _ = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, &boulder_abilities[r_idx], 90.0 + 31.5 * @as(f32, @floatFromInt(r_idx)) + 0.90 * ctx.stats.ap, .{ .dir = dir, .speed = K.q_spd, .range = K.q_r, .width = 75, .pierce = false, .explode = 150, .color = ctx.spell.def.color, .size = 56, .vfx_variant = 1 });
            ctx.g.emit(.{ .area = .{ .p = wg_pos, .dir = dir.angle(), .radius = K.wg_r, .a = ctx.spell.def, .src = ctx.e, .variant = 2 } });
        } else {
            _ = c.spawnZone(ctx.g, ctx.e, pos, K.wg_r, K.wg_dur, .{ .slot = 0, .tag = K.t_wg });
            _ = c.fireBolt(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, ctx.dmg, K.q_spd, K.q_r, K.q_w, false);
            d.u[0] = 4;
            d.f[2..4].* = .{ 0.25, ctx.dmg };
            d.pt[0] = ctx.cursor;
        },
        1 => {
            const delta = ctx.cursor.sub(pos);
            const l = delta.len();
            const target = if (l <= ctx.spell.def.range or l < 1e-5) ctx.cursor else pos.add(delta.mul(ctx.spell.def.range / l));
            d.pt[1..3].* = .{ target, pos };
            d.f[4] = K.w_del;
            d.u[3] = 1;
            ctx.g.fx(target, .{ .kind = .telegraph_ring, .dur = K.w_del, .radius = K.w_r, .team = team, .color = c.style.vfx_pal.ember });
            ctx.g.fx(target, .{ .kind = .telegraph_cone, .dur = K.w_del, .radius = K.w_r * 1.02, .width = 0.22, .dir = c.dirTo(pos, target).angle(), .team = team, .color = c.style.vfx_pal.flame });
        },
        2 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const ang = dir.angle();
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 2);
            if (ctx.g.fields.allocSlot()) |fi| ctx.g.fields.list[fi] = .{ .kind = .ground_zone, .shape = .segment, .owner = ctx.e, .team = team, .p = pos, .p2 = pos.add(dir.mul(K.e_r)), .radius = K.e_r * 0.5, .half_width = K.e_hw, .left = K.e_dur, .dur = K.e_dur, .slot = 2, .tag = K.t_e, .dir = ang, .grid_rows = 6, .grid_cols = 3, .grid_wave_dur = 0.45 };
            d.pt[3] = pos;
            d.f[5..8].* = .{ K.e_dur, ctx.dmg, ang };
            d.u[1..3].* = .{ 18, rank };
            d.ent = @splat(.none);
            _ = c.rectHit(ctx.g, ctx.e, pos, ang, K.e_r, K.e_hw, ctx.spell.def, ctx.dmg, .{ .kind = .slow, .dur = 2.0, .amt = 0.20 });
            ctx.g.emit(.{ .area = .{ .p = pos.add(dir.mul(K.e_r * 0.5)), .dir = ang, .radius = K.e_hw, .a = ctx.spell.def, .src = ctx.e, .variant = 0 } });
        },
        3 => {
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 3);
            const dist = c.std.math.clamp(ctx.cursor.sub(pos).len(), 600.0, rRange(rank));
            const dir = c.dirTo(pos, ctx.cursor);
            const p_start = pos.add(dir.mul(80.0));
            if (ctx.g.fields.spawnTerrainWallSegment(ctx.g, ctx.e, team, p_start, pos.add(dir.mul(dist)), 105.0, K.r_dur)) |w_idx| {
                ctx.g.fields.list[w_idx].slot = 3;
                d.u[6] = 1;
            }
            d.recast.arm(ctx.spell.def.cooldown(rank, ctx.stats), K.r_win, 2);
            ctx.g.emit(.{ .area = .{ .p = p_start, .dir = dir.angle(), .radius = 120.0, .a = ctx.spell.def, .src = ctx.e, .variant = 0 } });
        },
        else => {},
    }
}
fn recordESeen(ents: *[4]c.Entity, dst: c.Entity) bool {
    for (ents) |s| if (s.eql(dst)) return false;
    for (ents) |*slot| if (slot.isNone()) {
        slot.* = dst;
        return true;
    };
    return true;
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const max_ms = c.effect.levelLerp(h.level, 0.10, 0.40);
    if (c.game.map.terrain.wall(pos.mul(1.0 / c.game.map.unit_per_m)) <= 2.4 or for (g.fields.list) |f| {
        if (f.kind == .terrain_wall and f.left > 0 and pos.dist(f.p) <= f.radius + 240.0) break true;
    } else false) {
        d.f[0..2].* = .{ 3.0, max_ms };
    } else if (d.f[0] > 0) {
        c.tickDown(&d.f[0], c.dt);
        d.f[1] = max_ms * (d.f[0] / 3.0);
    } else d.f[1] = 0;
    if (d.u[0] > 0) {
        d.f[2] -= c.dt;
        if (d.f[2] <= 0) {
            d.f[2] += 0.25;
            d.u[0] -= 1;
            _ = c.fireBolt(g, e, d.pt[0], &def.abilities[0], d.f[3], K.q_spd, K.q_r, K.q_w, false);
        }
    }
    if (d.u[3] != 0 and c.tickWindow(&d.f[4])) {
        d.u[3] = 0;
        const push_dir = c.dirTo(d.pt[2], d.pt[1]);
        g.fields.clearSlot(g, e, 1);
        if (c.spawnZone(g, e, d.pt[1], K.w_r, 0.62, .{ .slot = 1 })) |f| f.dir = push_dir.angle();
        for (c.effect.queryCircle(g, e, team, d.pt[1], K.w_r, .{}).slice()) |dst| {
            _ = c.applyCc(g, e, dst, .knockup, 0.5, 0);
            c.displaceUnit(g, dst, c.posOf(g, dst).sub(push_dir.mul(100.0)), K.w_kb);
        }
        g.emit(.{ .area = .{ .p = d.pt[1], .dir = push_dir.angle(), .radius = K.w_r, .a = &def.abilities[1], .src = e, .push = K.w_kb } });
    }
    if (d.f[5] > 0) {
        c.tickDown(&d.f[5], c.dt);
        const ef_idx = findOwnZone(g, e, K.t_e, null);
        for (c.effect.queryRect(g, e, team, d.pt[3], d.f[7], K.e_r, K.e_hw, .{}).slice()) |dst| {
            _ = c.applyCc(g, e, dst, .slow, 0.25, 0.20);
            if (d.u[1] == 0 or (c.mov(g, dst) orelse continue).dash_t <= 0) continue;
            const dp = c.posOf(g, dst);
            var popped: u8 = 0;
            if (ef_idx) |fi| {
                const ef = &g.fields.list[fi];
                const fw = c.Vec2.fromAngle(d.f[7]);
                for (0..6) |ri| for (0..3) |ci| {
                    const bit = @as(u32, 1) << @intCast(ri * 3 + ci);
                    if ((ef.grid_mask & bit) != 0) continue;
                    const rp = d.pt[3].add(fw.mul((@as(f32, @floatFromInt(ri)) + 0.5) / 6.0 * K.e_r)).add(c.Vec2.init(-fw.y, fw.x).mul(((@as(f32, @floatFromInt(ci)) + 0.5 + (if (ri % 2 == 1) @as(f32, 0.2) else -0.2)) / 3.0 - 0.5) * K.e_hw * 2.0));
                    if (rp.dist(dp) <= 165.0) {
                        ef.grid_mask |= bit;
                        d.u[1] -|= 1;
                        popped += 1;
                        g.emit(.{ .area = .{ .p = rp, .dir = d.f[7], .radius = 115.0, .a = &def.abilities[2], .src = e, .variant = 1 } });
                    }
                };
            }
            if (recordESeen(&d.ent, dst)) {
                if (popped == 0) d.u[1] -|= 1;
                g.hit(.{ .src = e, .dst = dst, .amount = d.f[6] * 0.5, .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
                _ = c.applyCc(g, e, dst, .stun, 0.75 + 0.3125 * @as(f32, @floatFromInt(c.rankIdx(d.u[2], 5))), 0);
                if (popped == 0) g.emit(.{ .area = .{ .p = dp, .dir = d.f[7], .radius = 125.0, .a = &def.abilities[2], .src = e, .variant = 1 } });
            }
        }
        if (d.f[5] <= 0) {
            const had_rocks = d.u[1] > 0;
            d.u[1] = 0;
            d.ent = @splat(.none);
            g.fields.clearSlot(g, e, 2);
            if (had_rocks) for ([_]f32{ 0.18, 0.45, 0.72, 0.92 }) |frac| g.emit(.{ .area = .{ .p = d.pt[3].add(c.Vec2.fromAngle(d.f[7]).mul(K.e_r * frac)), .dir = d.f[7], .radius = K.e_hw, .a = &def.abilities[2], .src = e, .variant = 2 } });
        }
    }
    if (d.u[6] != 0) d.u[6] = for (g.fields.list) |f| {
        if (f.kind == .terrain_wall and f.slot == 3 and f.owner.eql(e) and f.left > 0) {
            if (f.left <= 0.22) {
                for ([_]f32{ 0.2, 0.5, 0.8 }) |frac| g.emit(.{ .area = .{ .p = f.p.lerp(f.p2, frac), .dir = f.dir, .radius = 160.0, .a = &def.abilities[3], .src = e, .variant = 2 } });
                break 0;
            }
            break 1;
        }
    } else 0;
    if (d.u[5] != 0 and (c.mov(g, e) == null or c.mov(g, e).?.dash_t <= 0)) d.u[5] = 0;
    if (h.cast.slot == 3 and h.cast.t > 0) {
        if (d.u[4] == 0) {
            d.u[4] = 1;
            const dist = c.std.math.clamp(h.cast.at.sub(pos).len(), 600.0, rRange(@max(@as(u8, 1), h.cast.rank)));
            const dir = c.dirTo(pos, h.cast.at);
            g.fx(pos, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = dist, .width = 60.0, .dir = dir.angle(), .to = pos.add(dir.mul(dist)), .team = team, .color = c.style.ui.mp });
        }
    } else d.u[4] = 0;
    _ = d.recast.tick(c.dt);
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    if (ctx.slot == 3) return c.dynConst(ctx.h).recast.active() and ctx.ehp.hp < ctx.ehp.max * 0.6 and ctx.cast(ctx.tp);
    return c.standardAiCombo(ctx);
}

const t = c.std.testing;
fn castRun(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) f32 {
    const hp0 = r.foeHp(r.foe);
    r.cast(slot, at);
    r.run(sec);
    return hp0;
}
test "taliyah passive rock surfing grants ms near terrain and decays over 3s" {
    var r = try c.Rig.init(.taliyah);
    defer r.deinit();
    c.hero(r.g, r.me).?.mp = 1000;
    r.meAt(7400, 7400);
    r.run(3.2);
    const base_ms = c.st(r.g, r.me).?.ms;
    _ = r.g.fields.spawnTerrainWall(r.g, r.me, 0, .{ .x = 7550, .y = 7400 }, 100, 1.0);
    r.run(0.05);
    const surf_ms = c.st(r.g, r.me).?.ms;
    try t.expect(surf_ms > base_ms * 1.35);
    r.run(2.5);
    try t.expect(c.st(r.g, r.me).?.ms > base_ms and c.st(r.g, r.me).?.ms < surf_ms);
    r.run(2.0);
    try t.expect(@abs(c.st(r.g, r.me).?.ms - base_ms) < 1.0);
}
test "taliyah q creates worked ground and empowers second q into slowing boulder" {
    var r = try c.Rig.init(.taliyah);
    defer r.deinit();
    c.hero(r.g, r.me).?.mp = 1000;
    r.foeAt(r.myPos().x + 500, r.myPos().y);
    const hp0 = castRun(&r, 0, r.foePos(), 1.5);
    try t.expect(r.foeHp(r.foe) < hp0 - 150.0 and r.g.fields.list[findOwnZone(r.g, r.me, K.t_wg, r.myPos()) orelse return error.TestExpectedWorkedGround].slot == 0);
    r.run(2.0);
    c.hero(r.g, r.me).?.mp = 1000;
    const hp_before = castRun(&r, 0, r.foePos(), 0.7);
    try t.expect(r.foeHp(r.foe) < hp_before - 100.0 and r.hasBuff(r.foe, .slow) and findOwnZone(r.g, r.me, K.t_wg, r.myPos()) == null);
}
test "taliyah w knocks back after delay and e stuns displaced enemy" {
    var r = try c.Rig.init(.taliyah);
    defer r.deinit();
    c.hero(r.g, r.me).?.mp = 1000;
    const foe_start = r.myPos().add(c.Vec2.init(1, 1).norm().mul(350));
    r.foeAt(foe_start.x, foe_start.y);
    _ = castRun(&r, 2, foe_start, 0.35);
    try t.expect(r.hasBuff(r.foe, .slow) and findOwnZone(r.g, r.me, K.t_e, null) != null);
    _ = castRun(&r, 1, foe_start, 0.35);
    var fq = r.g.w.query(&.{.fx});
    try t.expect(r.hasFx(.telegraph_cone) and while (fq.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == K.w_r) break true;
    } else false);
    r.run(1.2);
    try t.expect(r.foePos().dist(foe_start) > 200.0 and r.hasBuff(r.foe, .stun));
}
test "taliyah r spawns terrain wall and r2 rides across" {
    var r = try c.Rig.init(.taliyah);
    defer r.deinit();
    c.hero(r.g, r.me).?.mp = 1000;
    r.meAt(6500, 6500);
    const start = r.myPos();
    const dest = c.Vec2.init(start.x + 650, start.y + 650);
    _ = castRun(&r, 3, dest, 0.12);
    try t.expect(r.hasFx(.telegraph_rect));
    r.run(0.90);
    var wall_count: usize = 0;
    for (r.g.fields.list) |f| wall_count += @intFromBool(f.kind == .terrain_wall and f.owner.eql(r.me) and f.slot == 3 and f.shape == .segment);
    try t.expect(wall_count == 1 and c.dynConst(c.hero(r.g, r.me).?).recast.active());
    _ = castRun(&r, 3, dest, 0.9);
    try t.expect(r.myPos().dist(start) > 400.0);
}
