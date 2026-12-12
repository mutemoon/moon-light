const c = @import("common.zig");

const K = .{ .w_rad = @as(f32, 750), .w_dur = @as(f32, 8.0), .e_rng = @as(f32, 1000), .e_slow_r = @as(f32, 260), .e_dur = @as(f32, 6.0), .r_rng = @as(f32, 650), .r_dur = @as(f32, 8.0), .r_dot = @as(f32, 4.0), .r_tick = @as(f32, 0.5), .p_rng = @as(f32, 1400), .q_dur = @as(f32, 5.0), .q_tag = @as(f32, 1.0), .r_tag = @as(f32, 2.0) };

pub const def: c.data.HeroDef = .{
    .name = "特朗德尔",
    .title = "巨魔之王",
    .role = "战士 / 坦克",
    .lore = "寒冰巨魔之王挥舞不化冰棒，吸取强敌之力以碾碎一切防线。",
    .passive = .{ "国王的贡献", "附近1400码内敌人死亡时，回复目标最大生命值1.8%-5.94%（随等级提升）的生命值。" },
    .base = .{ .hp = 650, .mp = 340, .hp_regen = 1.4, .mp_regen = 1.5, .ad = 68, .armor = 37, .mr = 32, .attack_speed = 0.67, .ms = 350, .range = 175 },
    .per = .{ .hp = 110, .mp = 45, .hp_regen = 0.17, .mp_regen = 0.12, .ad = 4.0, .armor = 4.5, .mr = 2.05, .as_pct = 0.029 },
    .projectile_speed = 0,
    .visual_base = .sett,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .ravenous_hydra, .merc_treads, .trinity_force, .steraks_gage, .spirit_visage, .jaksho },
    .abilities = .{
        .{ .name = "咬", .desc = "强化下次普攻附加10/30/50/70/90(+15%-55%总AD)物理伤害与短暂75%减速，并从目标偷取AD。", .kind = .special, .style = .arc_slash, .cd = 3.5, .mana = 20, .dtype = .physical, .range = 175, .windup = 0, .recover = 0 },
        .{ .name = "冰霜领域", .desc = "在目标位置展开8秒冰霜领域，在其中获得30%-90%攻速、20%-52%移速与25%治疗效果提升。", .kind = .special, .style = .buff_haste, .cd = 18, .cd_per = 1, .mana = 40, .dtype = .physical, .range = 750, .radius = 750, .windup = 0, .recover = 0 },
        .{ .name = "冰柱", .desc = "在目标位置立起持续6秒的冰柱地形，击退225码并减速周围敌人34%-50%。", .kind = .special, .style = .wall_field, .cd = 21, .cd_per = 1.5, .mana = 75, .dtype = .physical, .range = 1000, .radius = 260, .windup = 0.25, .recover = 0.1 },
        .{ .name = "压榨", .desc = "吸取敌方英雄20%/25%/30%(+2%/100AP)最大生命值并等量治疗自己，同时偷取其40%护甲与魔抗持续8秒。", .kind = .special, .style = .ult_control, .cd = 120, .cd_per = 20, .mana = 100, .dtype = .magic, .range = 650, .windup = 0.25, .recover = 0.1 },
    },
};

fn rank5(rank: u8, base: f32, step: f32) f32 {
    return base + step * @as(f32, @floatFromInt(c.rankIdx(rank, 5)));
}
fn setUniqueStatDebuff(b: *c.comp.Buffs, src: c.Entity, tag: f32, stat_delta: c.data.Stats, dur: f32) void {
    for (&b.list) |*x| if (x.kind == .stats and x.src.eql(src) and x.value == tag) {
        x.stats = stat_delta;
        x.time = dur;
        x.dur = 0;
        b.settle();
        return;
    };
    b.add(.{ .kind = .stats, .value = tag, .time = dur, .stats = stat_delta, .src = src });
}
fn clampRange(origin: c.Vec2, target: c.Vec2, max_range: f32) c.Vec2 {
    const d = target.sub(origin);
    return if (d.len() > max_range) origin.add(d.norm().mul(max_range)) else target;
}
fn healFromTribute(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, victim_max_hp: f32) void {
    _ = c.healUnit(g, e, e, victim_max_hp * c.effect.levelLerp(h.level, 0.018, 0.0594));
}
fn heroAliveMask(g: *c.Game, team: u8) u8 {
    var mask: u8 = 0;
    for (g.heroes[team], 0..) |foe, i| if (g.aliveUnit(foe) != null and !g.hollow(foe)) {
        mask |= @as(u8, 1) << @intCast(i);
    };
    return mask;
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const u = c.unit(g, e) orelse return;
    const pos = c.posOf(g, e);
    const enemy_team: u8 = 1 - u.team;
    if (d.u[0] == 0) {
        d.u[0] = 1;
        d.u[1] = heroAliveMask(g, enemy_team);
    } else {
        const cur_mask = heroAliveMask(g, enemy_team);
        const died_mask = d.u[1] & ~cur_mask;
        d.u[1] = cur_mask;
        for (g.heroes[enemy_team], 0..) |foe, i| if (((died_mask >> @intCast(i)) & 1) != 0) if (c.hp(g, foe)) |fhp| if (c.posOf(g, foe).dist(pos) <= K.p_rng) healFromTribute(g, e, h, fhp.max);
    }
    for (g.w.dead.items, 0..) |dead_e, idx| {
        if (for (g.w.dead.items[0..idx]) |prev| {
            if (prev.eql(dead_e)) break true;
        } else false) continue;
        const du = c.unit(g, dead_e) orelse continue;
        if (du.alive or du.kind == .hero or du.kind.structure() or du.team == u.team) continue;
        if (c.hp(g, dead_e)) |dhp| if (c.posOf(g, dead_e).dist(pos) <= K.p_rng) healFromTribute(g, e, h, dhp.max);
    }
    if (h.cast.slot == 2) {
        if (d.u[6] == 0) {
            d.u[6] = 1;
            g.fx(clampRange(pos, h.cast.at, K.e_rng), .{ .kind = .telegraph_ring, .dur = h.cast.t + c.dt, .radius = K.e_slow_r, .inner = 95, .team = u.team, .color = c.style.vfx_pal.ice });
        }
    } else d.u[6] = 0;
    d.u[7] = @intFromBool(h.cast.slot == 3);
    c.tickDown(&d.f[0], c.dt);
    c.tickDown(&d.f[1], c.dt);
    c.tickDown(&d.f[2], c.dt);
    d.u[4] = @intFromBool(d.f[2] > 0 and pos.dist(d.pt[0]) <= K.w_rad);
    if (d.f[3] > 0) {
        d.f[3] = @max(0, d.f[3] - c.dt);
        if (d.f[3] > 0) {
            const slow_amt = rank5(d.u[5], 0.34, 0.04);
            for (c.effect.queryCircle(g, e, u.team, d.pt[1], K.e_slow_r, .{}).slice()) |dst| _ = c.applyCc(g, e, dst, .slow, 0.25, slow_amt);
        }
    }
    if (d.f[4] > 0) {
        d.f[4] = @max(0, d.f[4] - c.dt);
        if (d.f[7] > 0 and !d.ent[0].isNone() and g.aliveUnit(d.ent[0]) != null) {
            d.f[8] -= c.dt;
            if (d.f[8] <= 0) {
                d.f[8] += K.r_tick;
                const chunk = @min(d.f[7], (d.f[9] * 0.5) / (K.r_dot / K.r_tick));
                d.f[7] = @max(0, d.f[7] - chunk);
                g.hit(.{ .src = e, .dst = d.ent[0], .amount = chunk, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
                if (c.st(g, d.ent[0])) |dst_st| if (c.st(g, e)) |my_st| {
                    _ = c.healUnit(g, e, e, c.combat.mitigate(chunk, .magic, my_st.*, dst_st.*));
                };
            }
        }
        if (d.f[4] <= 0) {
            d.f[5..10].* = @splat(0);
            d.ent[0] = .none;
        }
    }
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[1] > 0) s.ad += rank5(d.u[2], 20.0, 5.0);
    if (d.u[4] == 1) {
        s.as_pct += rank5(d.u[3], 0.30, 0.15);
        s.ms *= 1.0 + rank5(d.u[3], 0.20, 0.08);
    }
    if (d.f[4] > 0) {
        s.armor += d.f[5];
        s.mr += d.f[6];
    }
}
pub fn extraRange(h: *const c.comp.Hero) f32 {
    return if (c.dynConst(h).f[0] > 0) 25.0 else 0;
}
pub fn healAmp(h: *const c.comp.Hero) f32 {
    return if (c.dynConst(h).u[4] == 1) 1.25 else 1.0;
}
pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[0] > 0;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    const d = c.dynConst(h);
    if (d.f[0] <= 0) return .{};
    const st = c.st(g, e) orelse return .{};
    const rf: f32 = @floatFromInt(c.rankIdx(d.u[2], 5));
    return .{ .extra_phys = (10.0 + 20.0 * rf) + (0.15 + 0.10 * rf) * st.ad, .hit_style = .arc_slash, .instant = true, .vfx_slot = 0 };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    const d = c.dyn(h);
    if (d.f[0] <= 0) return;
    d.f[0] = 0;
    d.f[1] = K.q_dur;
    _ = c.applyCc(g, e, target, .slow, 0.1, 0.75);
    if (c.buf(g, target)) |tb| setUniqueStatDebuff(tb, e, K.q_tag, .{ .ad = -rank5(d.u[2], 10.0, 2.5) }, K.q_dur);
}
pub fn canCast(g: *c.Game, e: c.Entity, _: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    return slot != 3 or !c.nearestHero(g, e, c.posOf(g, e), K.r_rng).isNone();
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const d = c.dyn(ctx.h);
    const u = c.unit(g, ctx.e) orelse return;
    const pos = c.posOf(g, ctx.e);
    switch (ctx.spell.origin_slot) {
        0 => {
            d.f[0] = 6.0;
            d.u[2] = ctx.spell.rank;
            if (c.atk(g, ctx.e)) |at| at.cd = 0;
        },
        1 => {
            const center = clampRange(pos, ctx.cursor, K.w_rad);
            d.pt[0] = center;
            d.f[2] = K.w_dur;
            d.u[3] = ctx.spell.rank;
            d.u[4] = @intFromBool(pos.dist(center) <= K.w_rad);
            g.fields.clearSlot(g, ctx.e, 1);
            _ = c.spawnZone(g, ctx.e, center, K.w_rad, K.w_dur, .{ .slot = 1, .dtype = .physical });
            g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = K.w_rad, .a = ctx.spell.def, .src = ctx.e } });
        },
        2 => {
            const center = clampRange(pos, ctx.cursor, K.e_rng);
            g.fields.clearSlot(g, ctx.e, 2);
            if (g.fields.spawnTerrainWall(g, ctx.e, u.team, center, 95, K.e_dur)) |w_idx| {
                g.fields.list[w_idx].slot = 2;
                g.fields.list[w_idx].no_vfx = true;
            }
            _ = c.spawnZone(g, ctx.e, center, K.e_slow_r, K.e_dur, .{ .slot = 2, .dtype = .physical });
            d.pt[1] = center;
            d.f[3] = K.e_dur;
            d.u[5] = ctx.spell.rank;
            for (c.effect.queryCircle(g, ctx.e, u.team, center, 200, .{}).slice()) |dst| c.kits.displace(g, dst, center, 225);
            const slow_amt = rank5(ctx.spell.rank, 0.34, 0.04);
            for (c.effect.queryCircle(g, ctx.e, u.team, center, K.e_slow_r, .{}).slice()) |dst| _ = c.applyCc(g, ctx.e, dst, .slow, 0.35, slow_amt);
            g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = K.e_slow_r, .a = ctx.spell.def, .src = ctx.e, .push = 225 } });
        },
        3 => {
            var tgt = c.nearestHero(g, ctx.e, ctx.cursor, 250);
            if (!tgt.isNone() and c.posOf(g, tgt).dist(pos) > K.r_rng + (c.unit(g, tgt) orelse return).radius) tgt = .none;
            if (tgt.isNone()) tgt = c.nearestHero(g, ctx.e, pos, K.r_rng);
            if (tgt.isNone()) return;
            const dst_hp = c.hp(g, tgt) orelse return;
            const dst_st = (c.st(g, tgt) orelse return).*;
            const total_dmg = dst_hp.max * (0.20 + 0.05 * @as(f32, @floatFromInt(c.rankIdx(ctx.spell.rank, 3))) + 0.02 * (ctx.stats.ap / 100.0));
            const immediate_dmg = total_dmg * 0.5;
            g.hit(.{ .src = ctx.e, .dst = tgt, .amount = immediate_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style });
            _ = c.healUnit(g, ctx.e, ctx.e, c.combat.mitigate(immediate_dmg, .magic, ctx.stats, dst_st));
            const steal_ar = dst_st.armor * 0.40;
            const steal_mr = dst_st.mr * 0.40;
            if (c.buf(g, tgt)) |tb| setUniqueStatDebuff(tb, ctx.e, K.r_tag, .{ .armor = -steal_ar, .mr = -steal_mr }, K.r_dur);
            d.f[4..10].* = .{ K.r_dur, steal_ar, steal_mr, total_dmg * 0.5, K.r_tick, total_dmg };
            d.ent[0] = tgt;
            const tgt_pos = c.posOf(g, tgt);
            g.fields.clearSlot(g, ctx.e, 3);
            if (g.fields.spawnTether(ctx.e, tgt, u.team, pos, 0, K.r_dot, 0, .magic)) |t_idx| {
                g.fields.list[t_idx].slot = 3;
                g.fields.list[t_idx].resolve_pull = false;
            }
            const delta = pos.sub(tgt_pos);
            const dist = @max(delta.len(), 120.0);
            const fwd = delta.norm();
            const right = c.Vec2.init(-fwd.y, fwd.x);
            const mid_base = tgt_pos.lerp(pos, 0.45);
            for ([_][4]f32{ .{ -0.46, 18.0, 1.05, 0.44 }, .{ -0.20, 16.0, 1.32, 0.40 }, .{ 0.20, 16.0, 1.32, 0.40 }, .{ 0.46, 18.0, 1.05, 0.44 }, .{ 0.0, 14.0, 1.18, 0.46 } }, [_][3]f32{ c.style.ui.mp, c.style.vfx_pal.ice, c.style.vfx_pal.ice, c.style.ui.mp, c.style.vfx_pal.blood }) |bw, col| g.fx(tgt_pos, .{ .kind = .bezier_arc, .dur = bw[3], .radius = dist, .width = bw[1], .up = bw[2], .mid = mid_base.add(right.mul(dist * bw[0])), .to = pos, .color = col });
            g.emit(.{ .area = .{ .p = tgt_pos, .dir = c.dirTo(tgt_pos, pos).angle(), .radius = K.r_rng * 0.35, .a = ctx.spell.def, .src = ctx.e } });
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        3 => ctx.dist <= ctx.a.range and (ctx.ehp.hp > ctx.ehp.max * 0.25 or my_hp.hp < my_hp.max * 0.85) and ctx.cast(ctx.tp),
        2 => ctx.dist <= ctx.a.range * 0.92 and ctx.dist > ctx.st.range + 40 and ctx.cast(ctx.tp.add(ctx.vel.mul(0.2)).add(c.dirTo(ctx.p, ctx.tp).mul(110))),
        1 => c.dynConst(ctx.h).f[2] <= 0 and ctx.dist <= K.w_rad and ctx.cast(ctx.p.lerp(ctx.tp, 0.5)),
        0 => ctx.dist <= ctx.st.range + 150 and ctx.cast(ctx.tp),
        else => false,
    };
}

const t = c.std.testing;
fn rigTrundle(dx: f32) !c.Rig {
    var r = try c.Rig.init(.trundle);
    r.maxFoe();
    r.fullMp();
    if (dx > 0) r.g.teleport(r.foe, r.myPos().add(.{ .x = dx, .y = 0 }));
    r.run(0.05);
    return r;
}
fn go(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}
fn hasField(r: *const c.Rig, kind: c.field.Kind, slot: u8, rad: f32) bool {
    for (r.g.fields.list) |f| if (f.kind == kind and f.slot == slot and f.left > 0 and (rad <= 0 or f.radius == rad) and (kind != .terrain_wall or f.no_vfx) and (kind != .tether or !f.resolve_pull)) return true;
    return false;
}
test "trundle passive heals when nearby enemy dies" {
    var r = try c.Rig.init(.trundle);
    defer r.deinit();
    const hp = c.hp(r.g, r.me).?;
    hp.hp = hp.max * 0.5;
    const before_hp = hp.hp;
    const minion = r.g.spawnMinion(.melee, 1, 1, r.myPos().add(.{ .x = 300, .y = 0 }), false);
    r.tick();
    const mhp = c.hp(r.g, minion).?.max;
    r.g.hit(.{ .src = r.foe, .dst = minion, .amount = 9999, .dtype = .true_damage });
    r.run(0.1);
    try t.expect(hp.hp > before_hp + mhp * 0.04);
}
test "trundle Q empowers attack, slows, and steals AD" {
    var r = try rigTrundle(140);
    defer r.deinit();
    const p_ad0 = c.st(r.g, r.me).?.ad;
    const f_ad0 = c.st(r.g, r.foe).?.ad;
    const f_hp0 = r.foeHp(r.foe);
    r.cast(0, r.foePos());
    r.attack(r.foe);
    r.run(0.5);
    r.stop();
    r.run(0.05);
    try t.expect(r.foeHp(r.foe) < f_hp0 and @abs(c.st(r.g, r.me).?.ad - (p_ad0 + 40.0)) <= 0.5 and @abs(c.st(r.g, r.foe).?.ad - (f_ad0 - 20.0)) <= 0.5);
}
test "trundle W grants AS, MS, and +25% heal amp inside domain" {
    var r = try rigTrundle(0);
    defer r.deinit();
    const spot = r.myPos();
    const as0 = c.st(r.g, r.me).?.as_pct;
    const ms0 = c.st(r.g, r.me).?.ms;
    go(&r, 1, spot, 0.1);
    try t.expect(hasField(&r, .ground_zone, 1, 0) and @abs(c.st(r.g, r.me).?.as_pct - (as0 + 0.90)) <= 0.01 and @abs(c.st(r.g, r.me).?.ms - ms0 * 1.52) <= 1.0 and @abs(c.kits.healAmp(c.hero(r.g, r.me).?) - 1.25) <= 0.01);
    r.meAt(spot.x + 900, spot.y);
    r.run(0.05);
    try t.expect(@abs(c.st(r.g, r.me).?.as_pct - as0) <= 0.01 and @abs(c.kits.healAmp(c.hero(r.g, r.me).?) - 1.0) <= 0.01);
}
test "trundle E emits windup telegraph, spawns slotted terrain pillar & slow zone, knocks back, and slows" {
    var r = try rigTrundle(320);
    defer r.deinit();
    const foe_start = r.foePos();
    go(&r, 2, r.myPos().add(.{ .x = 240, .y = 0 }), 0.1);
    var fq = r.g.w.query(&.{.fx});
    try t.expect(while (fq.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == K.e_slow_r) break true;
    } else false);
    r.run(0.4);
    try t.expect(r.foePos().x > foe_start.x + 80 and r.hasBuff(r.foe, .slow) and hasField(&r, .terrain_wall, 2, 0) and hasField(&r, .ground_zone, 2, K.e_slow_r));
}
test "trundle R spawns drain tether & bezier arcs, heals, and steals 40% armor and MR" {
    var r = try rigTrundle(300);
    defer r.deinit();
    const p_hp = c.hp(r.g, r.me).?;
    p_hp.hp = p_hp.max * 0.4;
    const p_hp0 = p_hp.hp;
    const p0 = c.st(r.g, r.me).?.*;
    const f0 = c.st(r.g, r.foe).?.*;
    const f_hp0 = r.foeHp(r.foe);
    go(&r, 3, r.foePos(), 0.35);
    var bez: usize = 0;
    var fq = r.g.w.query(&.{.fx});
    while (fq.next()) |fr| bez += @intFromBool(fr.get(.fx).kind == .bezier_arc);
    const pn = c.st(r.g, r.me).?.*;
    try t.expect(bez == 5 and hasField(&r, .tether, 3, 0) and r.foeHp(r.foe) < f_hp0 and p_hp.hp > p_hp0 and @abs(pn.armor - (p0.armor + f0.armor * 0.40)) <= 0.5 and @abs(pn.mr - (p0.mr + f0.mr * 0.40)) <= 0.5 and @abs(c.st(r.g, r.foe).?.armor - f0.armor * 0.60) <= 0.5 and @abs(c.st(r.g, r.foe).?.mr - f0.mr * 0.60) <= 0.5);
}
