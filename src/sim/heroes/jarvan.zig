const c = @import("common.zig");

const K = .{ .flag_tag = @as(u8, 1), .q_r = @as(f32, 785.0), .q_w = @as(f32, 90.0), .r_rad = @as(f32, 350.0), .r_ring = @as(f32, 330.0) };
pub const def: c.data.HeroDef = .{
    .name = "嘉文四世",
    .title = "德玛西亚皇子",
    .role = "战士 · 坦克",
    .lore = "德玛西亚王室的枪盾统帅，插旗突进挑飞敌阵，并以天崩地裂将猎物困死于环形岩壁之中。",
    .passive = .{ "战争律动", "普攻对目标造成当前生命值 8% 的额外物理伤害（最低 20，对非英雄上限 400），同一目标每 6/5/4/3 秒只能触发一次。" },
    .base = .{ .hp = 640, .mp = 300, .hp_regen = 8.0, .mp_regen = 6.5, .ad = 64, .armor = 36, .mr = 32, .attack_speed = 0.658, .ms = 340, .range = 175 },
    .per = .{ .hp = 104, .mp = 55, .hp_regen = 0.7, .mp_regen = 0.45, .ad = 3.0, .armor = 4.8, .mr = 2.05, .as_pct = 0.025 },
    .projectile_speed = 0,
    .visual_base = .warden,
    .abilities = .{
        .{ .name = "龙之打击", .desc = "向前伸出长矛造成物理伤害并削减命中敌人 10–26% 护甲 3 秒；若命中德玛西亚旗帜则突进至旗帜并击飞沿途敌人 0.75 秒。", .kind = .special, .style = .dash_strike, .cd = 10, .cd_per = 1, .mana = 45, .dmg = 90, .dmg_per = 40, .dtype = .physical, .range = 785, .radius = 90, .windup = 0.34, .recover = 0.12 },
        .{ .name = "黄金圣盾", .desc = "减速周围 600 范围敌人 15–35% 持续 2 秒，自身获得 4 秒护盾并按命中敌方英雄数额外增加最大生命值护盾。", .kind = .special, .style = .buff_shield, .cd = 9, .mana = 30, .dtype = .physical, .range = 600, .radius = 600, .windup = 0, .recover = 0.05 },
        .{ .name = "德玛西亚旗帜", .desc = "被动提供 20–30% 攻速；主动投掷旗帜造成魔法伤害，存在 8 秒为周围友方英雄提供攻速光环并可配合 Q 突进。", .kind = .special, .style = .zone_magic, .cd = 12, .cd_per = 0.5, .mana = 55, .dmg = 80, .dmg_per = 40, .ap = 0.80, .dtype = .magic, .range = 860, .radius = 200, .windup = 0, .recover = 0.05 },
        .{ .name = "毁灭之刃", .desc = "以位移免疫状态在 0.35 秒内跃向目标造成 200/325/450 (+180% 额外 AD) 物理伤害并筑起 3.5 秒环形障碍；0.75 秒后可再次施放摧毁障碍。", .kind = .special, .style = .ult_burst, .cd = 120, .cd_per = 15, .mana = 100, .dmg = 200, .dmg_per = 125, .dtype = .physical, .range = 650, .radius = 350, .windup = 0, .recover = 0.10 },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .eclipse, .steelcaps, .black_cleaver, .sundered_sky, .steraks_gage, .deaths_dance },
};

fn baseAd(h: *const c.comp.Hero) f32 {
    return def.base.ad + def.per.ad * rankF(h.level);
}
fn rankF(rank: u8) f32 {
    return @floatFromInt(rank -| 1);
}
fn martialTargetReady(h: *const c.comp.Hero, target: c.Entity) bool {
    const d = c.dynConst(h);
    for (0..3) |i| if (!d.ent[1 + i].isNone() and d.ent[1 + i].eql(target) and d.f[i] > 0) return false;
    return true;
}
fn eAttackSpeed(rank: u8) f32 {
    return if (rank == 0) 0 else 0.20 + 0.025 * @as(f32, @floatFromInt(rank - 1));
}
fn applyFlagAura(g: *c.Game, flag: c.Entity, flag_pos: c.Vec2, team: u8, as_bonus: f32) void {
    if (as_bonus <= 0) return;
    for (g.heroes[team]) |ally| {
        if (g.aliveUnit(ally) == null or c.posOf(g, ally).dist(flag_pos) > 1000.0) continue;
        const b = c.buf(g, ally) orelse continue;
        for (&b.list) |*x| {
            if (x.kind == .stats and x.src.eql(flag)) {
                x.stats.as_pct = as_bonus;
                x.time = 0.25;
                break;
            }
        } else b.add(.{ .kind = .stats, .stats = .{ .as_pct = as_bonus }, .time = 0.25, .src = flag });
    }
}
fn clearCataclysmWalls(g: *c.Game, owner: c.Entity) void {
    for (&g.fields.list) |*f| if (f.kind == .terrain_wall and f.owner.eql(owner)) {
        if (f.nav_added) g.nav.circle(f.p, f.radius, false);
        f.* = .{};
    };
    g.fields.clearSlot(g, owner, 3);
}
fn cataclysmImpact(g: *c.Game, e: c.Entity, h: *c.comp.Hero, st: c.data.Stats) void {
    const u = c.unit(g, e) orelse return;
    const center = c.posOf(g, e);
    const dmg = 200.0 + 125.0 * @as(f32, @floatFromInt(@max(@as(u8, 1), h.rank[3]) - 1)) + 1.80 * @max(0.0, st.ad - baseAd(h));
    for (c.effect.queryCircle(g, e, u.team, center, K.r_rad, .{}).slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .ult_burst });
        c.kits.displace(g, dst, center, if (c.posOf(g, dst).dist(center) > 220.0) 140.0 else -80.0);
    }
    clearCataclysmWalls(g, e);
    for (0..12) |i| {
        const ang = @as(f32, @floatFromInt(i)) * (c.std.math.tau / 12.0);
        if (g.fields.spawnTerrainWall(g, e, u.team, center.add(c.Vec2.fromAngle(ang).mul(K.r_ring)), 70.0, 3.5)) |fidx| {
            g.fields.list[fidx].slot = 3;
            g.fields.list[fidx].dir = ang + 0.55 * @sin(@as(f32, @floatFromInt(i)) * 2.17);
        }
    }
    const d = c.dyn(h);
    d.recast.arm(h.cd_max[3], 3.5, 2);
    d.f[5] = 0.75;
    d.pt[2] = center;
    d.f[10] = 3.5;
    d.u[3] = 1;
    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = K.r_rad, .a = &def.abilities[3], .src = e, .variant = 0 } });
}
fn shatterWalls(g: *c.Game, e: c.Entity, d: *c.kits.DynState) void {
    clearCataclysmWalls(g, e);
    if (d.u[3] != 0) {
        d.u[3] = 0;
        d.f[10] = 0;
        g.emit(.{ .area = .{ .p = d.pt[2], .dir = 0, .radius = K.r_rad, .a = &def.abilities[3], .src = e, .variant = 1 } });
    }
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    const sp = c.spellbook.resolveSlot(h, slot);
    return if (sp.free_mana) 0 else sp.def.mana + if (sp.origin_slot == 0) 5.0 * rankF(sp.rank) else 0;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    s.as_pct += eAttackSpeed(h.rank[2]);
}
pub fn canCastDuringDash(_: *const c.comp.Hero, _: u8) bool {
    return true;
}
pub fn empoweredAttack(g: *const c.Game, e: c.Entity, h: *const c.comp.Hero) bool {
    const at = c.atk(g, e) orelse return false;
    return !at.target.isNone() and martialTargetReady(h, at.target);
}
pub fn modifyBasicAttack(g: *c.Game, _: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    if (!martialTargetReady(h, target)) return .{};
    const thp = c.hp(g, target) orelse return .{};
    const tu = c.unit(g, target) orelse return .{};
    var extra = @max(20.0, thp.hp * 0.08);
    if (tu.kind != .hero) extra = @min(400.0, extra);
    return .{ .extra_phys = extra, .hit_style = .sunder };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    if (!martialTargetReady(h, target)) return;
    const d = c.dyn(h);
    const cd: f32 = if (h.level >= 16) 3.0 else if (h.level >= 11) 4.0 else if (h.level >= 6) 5.0 else 6.0;
    var slot: usize = 0;
    var min_t: f32 = c.std.math.floatMax(f32);
    for (0..3) |i| {
        if (d.ent[1 + i].eql(target) or d.ent[1 + i].isNone() or d.f[i] <= 0) {
            slot = i;
            break;
        }
        if (d.f[i] < min_t) {
            min_t = d.f[i];
            slot = i;
        }
    }
    d.ent[1 + slot] = target;
    d.f[slot] = cd;
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    const d = c.dyn(h);
    if (slot != 3 or !d.recast.active() or d.f[5] > 0) return false;
    d.recast.reset();
    shatterWalls(g, e, d);
    return true;
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const u = g.aliveUnit(e) orelse return;
    for (0..3) |i| {
        d.f[i] = @max(0.0, d.f[i] - c.dt);
        if (d.f[i] <= 0) d.ent[1 + i] = .none;
    }
    c.tickDown(&d.f[4], c.dt);
    c.tickDown(&d.f[5], c.dt);
    c.castTelegraph(g, e, h, 0, &d.u[1], .{ .kind = .telegraph_rect, .range = K.q_r, .width = K.q_w, .color = c.style.gold });
    if (d.u[0] != 0) {
        d.f[9] -= c.dt;
        if (d.f[9] <= 0 or (if (c.hp(g, e)) |hp| hp.shield <= 0.5 else true) or (if (c.buf(g, e)) |b| !b.has(.shield) else true)) {
            d.u[0] = 0;
            d.f[9] = 0;
        }
    }
    if (d.u[2] != 0 and c.tickWindow(&d.f[7])) {
        d.u[2] = 0;
        _ = c.circleHit(g, e, d.pt[1], 200.0, &def.abilities[2], d.f[8], .{}, .{});
        c.summon.killOldest(g, e, K.flag_tag, 0);
        g.fields.clearSlot(g, e, 2);
        const flag = c.summon.spawn(g, .{ .owner = e, .team = u.team, .kind = .soldier, .p = d.pt[1], .hp = 9999, .ms = 0, .range = 0, .radius = 28, .ttl = 8.0, .leash = 0, .untargetable = true, .tag = K.flag_tag });
        _ = c.spawnZone(g, e, d.pt[1], 200.0, 8.0, .{ .slot = 2 });
        d.ent[0] = flag;
        d.f[6] = 0.15;
        applyFlagAura(g, flag, d.pt[1], u.team, eAttackSpeed(h.rank[2]));
        g.emit(.{ .area = .{ .p = d.pt[1], .dir = 0, .radius = 200.0, .a = &def.abilities[2], .src = e } });
    }
    if (d.recast.active()) {
        d.recast.timer -= c.dt;
        if (d.recast.timer <= 0) d.recast.reset();
    }
    if (d.u[3] != 0 and c.tickWindow(&d.f[10])) shatterWalls(g, e, d);
    if (d.f[3] > 0 and (c.tickWindow(&d.f[3]) or (if (c.mov(g, e)) |m| m.dash_t <= 0 else true))) {
        d.f[3] = 0;
        if (c.st(g, e)) |st| cataclysmImpact(g, e, h, st.*);
    }
    if (!d.ent[0].isNone()) {
        if (g.aliveUnit(d.ent[0]) != null) {
            if (c.tickWindow(&d.f[6])) {
                d.f[6] = 0.15;
                applyFlagAura(g, d.ent[0], c.posOf(g, d.ent[0]), u.team, eAttackSpeed(h.rank[2]));
            }
        } else {
            d.ent[0] = .none;
            g.fields.clearSlot(g, e, 2);
        }
    }
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const u = c.unit(ctx.g, ctx.e) orelse return;
    const pos = c.posOf(ctx.g, ctx.e);
    const rf = rankF(ctx.spell.rank);
    switch (ctx.slot) {
        0 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const angle = dir.angle();
            const dmg = 90.0 + 40.0 * rf + 1.45 * @max(0.0, ctx.stats.ad - baseAd(ctx.h));
            const pct = 0.10 + 0.04 * rf;
            for (c.effect.queryRect(ctx.g, ctx.e, u.team, pos, angle, K.q_r, K.q_w, .{}).slice()) |dst| {
                ctx.g.hit(.{ .src = ctx.e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .dash_strike });
                const b = c.buf(ctx.g, dst) orelse continue;
                const st = c.st(ctx.g, dst) orelse continue;
                for (&b.list) |*x| {
                    if (x.kind == .stats and x.src.eql(ctx.e) and x.stats.armor < 0) {
                        x.stats.armor = -@max(0.0, st.armor - x.stats.armor) * pct;
                        x.time = 3.0;
                        break;
                    }
                } else b.add(.{ .kind = .stats, .stats = .{ .armor = -@max(0.0, st.armor) * pct }, .time = 3.0, .src = ctx.e });
            }
            ctx.g.emit(.{ .area = .{ .p = pos, .dir = angle, .radius = K.q_w, .a = ctx.spell.def, .src = ctx.e, .variant = 0 } });
            const flag = d.ent[0];
            if (!flag.isNone() and ctx.g.aliveUnit(flag) != null) {
                const fp = c.posOf(ctx.g, flag);
                if (c.Vec2.segDist(fp, pos, pos.add(dir.mul(K.q_r))) <= 180.0) {
                    const dash_dist = pos.dist(fp);
                    _ = c.dashUnit(ctx.g, ctx.e, .{ .cursor = fp, .range = K.q_r + 200.0, .speed = 1800.0, .wall_mode = .cross_if_landable });
                    const eq_ang = c.dirTo(pos, fp).angle();
                    for (c.effect.queryRect(ctx.g, ctx.e, u.team, pos, eq_ang, dash_dist + 120.0, 180.0, .{}).slice()) |dst| _ = c.applyCc(ctx.g, ctx.e, dst, .knockup, 0.75, 0);
                    for (c.effect.queryCircle(ctx.g, ctx.e, u.team, fp, 180.0, .{}).slice()) |dst| _ = c.applyCc(ctx.g, ctx.e, dst, .knockup, 0.75, 0);
                    ctx.g.emit(.{ .area = .{ .p = fp, .dir = eq_ang, .radius = 180.0, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });
                }
            }
        },
        1 => {
            _ = c.circleHit(ctx.g, ctx.e, pos, 600.0, ctx.spell.def, 0, .{ .kind = .slow, .dur = 2.0, .amt = 0.15 + 0.05 * rf }, .{});
            const hero_hits = c.effect.queryCircle(ctx.g, ctx.e, u.team, pos, 600.0, .{ .heroes_only = true });
            c.shieldUnit(ctx.g, ctx.e, 60.0 + 20.0 * rf + 0.70 * @max(0.0, ctx.stats.ad - baseAd(ctx.h)) + @as(f32, @floatFromInt(hero_hits.len)) * 0.01 * ctx.stats.hp, 4.0);
            d.u[0] = 1;
            d.f[9] = 4.0;
            ctx.g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = 600.0, .a = ctx.spell.def, .src = ctx.e } });
        },
        2 => {
            const to = ctx.cursor.sub(pos);
            const drop_p = ctx.g.nav.snap(pos.add(to.norm().mul(@min(to.len(), 860.0))));
            const dist = @max(pos.dist(drop_p), 10.0);
            ctx.g.fx(drop_p, .{ .kind = .telegraph_ring, .dur = 0.27, .radius = 200.0, .team = u.team, .color = c.style.gold });
            _ = c.spawnLinear(ctx.g, ctx.e, drop_p, ctx.spell.def, 0, .{ .start = pos, .dir = c.dirTo(pos, drop_p), .speed = dist / 0.27, .range = dist, .width = 40.0, .vfx_slot = 2, .color = c.style.gold, .blockable = false, .reflectable = false, .arc_h = 3.6, .no_collide = true });
            d.pt[1] = drop_p;
            d.f[7..9].* = .{ 0.27, 80.0 + 40.0 * rf + 0.80 * ctx.stats.ap };
            d.u[2] = 1;
        },
        3 => {
            const to = ctx.cursor.sub(pos);
            const clamped = pos.add(to.norm().mul(@min(to.len(), 650.0)));
            const lock_hero = c.nearestHero(ctx.g, ctx.e, clamped, 220.0);
            const landing = if (!lock_hero.isNone() and c.posOf(ctx.g, lock_hero).dist(pos) <= 730.0) c.posOf(ctx.g, lock_hero) else clamped;
            c.addBuff(ctx.g, ctx.e, .{ .kind = .unstoppable, .time = 0.40 });
            if (c.dashUnit(ctx.g, ctx.e, .{ .cursor = landing, .range = 750.0, .speed = @max(600.0, pos.dist(landing) / 0.35), .wall_mode = .cross_if_landable, .arc_h = 2.6 })) {
                d.pt[0] = landing;
                d.f[3] = if (c.mov(ctx.g, ctx.e)) |m| m.dash_t else 0.35;
                ctx.g.fx(landing, .{ .kind = .telegraph_ring, .dur = d.f[3] + c.dt, .radius = K.r_rad, .inner = K.r_ring, .team = u.team, .color = c.style.gold });
            } else cataclysmImpact(ctx.g, ctx.e, ctx.h, ctx.stats);
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    return switch (ctx.slot) {
        3 => if (!c.dynConst(ctx.h).recast.active() and ctx.dist <= 650.0 and ctx.ehp.hp < ctx.ehp.max * 0.75) ctx.cast(ctx.tp) else false,
        2 => c.aiCast(ctx, 820.0, ctx.tp.add(c.dirTo(ctx.p, ctx.tp).mul(60.0))),
        0 => blk: {
            const flag = c.dynConst(ctx.h).ent[0];
            const aim_p = if (!flag.isNone() and ctx.g.aliveUnit(flag) != null and c.posOf(ctx.g, flag).dist(ctx.p) <= K.q_r) c.posOf(ctx.g, flag) else ctx.tp.add(ctx.vel.mul(0.1));
            break :blk c.aiCast(ctx, K.q_r, aim_p);
        },
        1 => c.aiSelf(ctx, 540.0),
        else => false,
    };
}
fn hasArea(g: *c.Game, sty: c.data.Style, variant: ?u8) bool {
    for (g.events.items) |ev| if (ev == .area and ev.area.a.style == sty and (variant == null or ev.area.variant == variant.?)) return true;
    return false;
}
fn jstep(r: *c.Rig, s: u8, at: c.Vec2, sec: f32) void {
    r.g.events.clearRetainingCapacity();
    r.cast(s, at);
    r.run(sec);
}
test "jarvan P Q W E R" {
    const expect = c.std.testing.expect;
    var r = try c.Rig.init(.jarvan);
    defer r.deinit();
    r.maxFoe();
    c.hp(r.g, r.foe).?.hp = c.st(r.g, r.foe).?.hp;
    r.fullMp();
    const ph = c.hero(r.g, r.me).?;
    r.foeAt(6650, 7000);
    jstep(&r, 1, r.myPos(), 0.15);
    try expect(hasArea(r.g, .buff_shield, null) and c.dynConst(ph).u[0] == 1 and c.hp(r.g, r.me).?.shield > 140.0 and r.hasBuff(r.foe, .slow));
    r.foeAt(6700, 7000);
    const armor0 = c.st(r.g, r.foe).?.armor;
    const q_hp0 = r.foeHp(r.foe);
    jstep(&r, 0, r.foePos(), 0.10);
    try expect(r.hasFx(.telegraph_rect) and r.foeHp(r.foe) == q_hp0);
    r.run(0.35);
    try expect(hasArea(r.g, .dash_strike, null) and r.foeHp(r.foe) < q_hp0 - 80.0 and c.st(r.g, r.foe).?.armor < armor0 * 0.80);
    r.foeAt(6550, 7000);
    try expect(martialTargetReady(ph, r.foe) and modifyBasicAttack(r.g, r.me, ph, r.foe).extra_phys > 100.0);
    r.attack(r.foe);
    r.run(0.45);
    r.stop();
    try expect(!martialTargetReady(ph, r.foe));
    r.run(3.1);
    try expect(martialTargetReady(ph, r.foe));
    ph.cd[0] = 0;
    r.fullMp();
    r.foeAt(6750, 7000);
    const base_as = c.st(r.g, r.me).?.as_pct;
    jstep(&r, 2, .{ .x = 6850, .y = 7000 }, 0.08);
    var flag_arc = false;
    var pq = r.g.w.query(&.{.proj});
    while (pq.next()) |pr| flag_arc = flag_arc or (pr.get(.proj).src.eql(r.me) and pr.get(.proj).arc_h > 1.0 and pr.get(.proj).arc_h < 10.0);
    try expect(r.hasFx(.telegraph_ring) and flag_arc);
    r.run(0.25);
    try expect(c.summon.countOwned(r.g, r.me, K.flag_tag) == 1 and c.st(r.g, r.me).?.as_pct > base_as + 0.15);
    jstep(&r, 0, .{ .x = 6850, .y = 7000 }, 0.55);
    try expect(r.myPos().x > 6700.0 and r.hasBuff(r.foe, .knockup));
    r.run(1.0);
    c.summon.killOldest(r.g, r.me, K.flag_tag, 0);
    r.g.fields.clearSlot(r.g, r.me, 2);
    r.meAt(6500, 7000);
    r.foeAt(6800, 7000);
    c.hp(r.g, r.foe).?.hp = c.st(r.g, r.foe).?.hp;
    r.fullMp();
    const r_hp0 = r.foeHp(r.foe);
    r.g.events.clearRetainingCapacity();
    r.cast(3, r.foePos());
    try expect(r.hasBuff(r.me, .unstoppable) and c.mov(r.g, r.me).?.dash_arc_h > 1.0);
    r.run(0.50);
    var wall_count: usize = 0;
    for (r.g.fields.list) |f| wall_count += @intFromBool(f.kind == .terrain_wall and f.owner.eql(r.me) and f.slot == 3);
    try expect(hasArea(r.g, .ult_burst, 0) and r.foeHp(r.foe) < r_hp0 - 200.0 and !r.g.nav.walkable(r.myPos().add(.{ .x = K.r_ring, .y = 0 })) and c.dynConst(ph).recast.active() and wall_count == 12);
    r.run(0.85);
    jstep(&r, 3, r.foePos(), 0.05);
    try expect(hasArea(r.g, .ult_burst, 1) and !c.dynConst(ph).recast.active() and r.g.nav.walkable(r.myPos().add(.{ .x = K.r_ring, .y = 0 })));
}
