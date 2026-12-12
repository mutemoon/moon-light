const c = @import("common.zig");

const K = .{ .salv_r = @as(f32, 2500), .q_r = @as(f32, 800), .q_rad = @as(f32, 235), .q_min_t = @as(f32, 0.25), .q_max_t = @as(f32, 0.60), .rejuv_dur = @as(f32, 2.5), .w_r = @as(f32, 550), .w_tether = @as(f32, 0.36), .e_r = @as(f32, 925), .e_rad = @as(f32, 260), .e_delay = @as(f32, 1.5) };
const T = .{ .rejuv = @as(u8, 20), .equinox = @as(u8, 21), .starcall = @as(u8, 22) };

pub const def: c.data.HeroDef = .{
    .name = "索拉卡",
    .title = "众星之子",
    .role = "辅助 · 法师",
    .lore = "以星辰之力续航队友，在消耗自身生命与星界回复的取舍中守护全队。",
    .passive = .{ "救赎", "面向附近 40% 生命值以下的友军移动或朝向其方向时，获得 90% 移动速度加成。" },
    .base = .{ .hp = 605, .mp = 425, .hp_regen = 2.5, .mp_regen = 11.5, .ad = 50, .armor = 32, .mr = 30, .attack_speed = 0.625, .ms = 325, .range = 550 },
    .per = .{ .hp = 88, .mp = 40, .hp_regen = 0.5, .mp_regen = 0.4, .ad = 3.0, .armor = 5.0, .mr = 1.3, .as_pct = 0.021 },
    .projectile_speed = 1000,
    .abilities = .{
        .{ .name = "星界诅咒", .desc = "召唤星辰对目标区域造成 85/120/155/190/225 (+35% 法强) 魔法伤害并减速 30%；命中英雄获得回复效果与移速加成。", .kind = .special, .style = .zone_magic, .cd = 8, .cd_per = 1, .mana = 45, .dmg = 85, .dmg_per = 35, .ap = 0.35, .dtype = .magic, .range = K.q_r, .radius = K.q_rad, .cc = .slow, .cc_amt = 0.30, .cc_dur = 1.5, .windup = 0.25, .recover = 0.15 },
        .{ .name = "星之灌注", .desc = "消耗 10% 最大生命治疗友军 90/110/130/150/170 (+50% 法强) 生命；回复期间生命消耗降低 80-100% 并传递回复效果。", .kind = .special, .style = .mend, .cd = 6, .cd_per = 1, .mana = 40, .range = K.w_r, .radius = K.w_r, .windup = 0.15, .recover = 0.10 },
        .{ .name = "星体结界", .desc = "创造结界造成 70/95/120/145/170 (+40% 法强) 魔法伤害并沉默区域敌人；1.5 秒后爆发造成等额伤害并定身 1-2 秒。", .kind = .special, .style = .zone_magic, .cd = 20, .cd_per = 1, .mana = 70, .dmg = 70, .dmg_per = 25, .ap = 0.40, .dtype = .magic, .range = K.e_r, .radius = K.e_rad, .delay = K.e_delay, .windup = 0.20, .recover = 0.15 },
        .{ .name = "祈愿", .desc = "全图治疗所有友军 150/250/350 (+50% 法强) 生命；对 40% 血量以下目标额外提升 50% 治疗量。", .kind = .special, .style = .ult_burst, .cd = 150, .cd_per = 15, .mana = 100, .range = 20000, .radius = 20000, .windup = 0.25, .recover = 0.15 },
    },
    .skill_order = .{ 1, 0, 2 },
    .build = &.{ .dorans_ring, .ionian_boots, .spirit_visage, .rylais, .zhonyas, .rabadons, .liandrys },
};

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return if (slot < 3) ([3]f32{ 45, 40, 70 })[slot] + 5 * @as(f32, @floatFromInt(c.rankIdx(h.rank[slot], 5))) else if (slot == 3) 100 else 0;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (c.dynConst(h).u[0] != 0) s.ms *= 1.90;
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    if (slot != 1) return true;
    if (findWTarget(g, e, cursor).isNone()) return false;
    const hp = c.hp(g, e) orelse return false;
    return (hasRejuv(g, e) and @max(@as(u8, 1), h.rank[1]) >= 5) or hp.hp > hp.max * 0.05;
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    updateSalvation(g, e, h);
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or !f.owner.eql(e)) continue;
        switch (f.tag) {
            T.rejuv => {
                if (g.aliveUnit(f.target) == null or f.left <= 0.10) {
                    f.* = .{};
                    continue;
                }
                _ = c.healUnit(g, e, f.target, (f.dmg / K.rejuv_dur) * c.dt);
            },
            T.starcall => if (f.left <= 0.10) {
                const center, const dmg, const rank: u8, const ap = .{ f.p, f.dmg, @as(u8, @intFromFloat(@max(1.0, f.arm_t))), f.cc_amt };
                f.* = .{};
                if (g.aliveUnit(e) != null) detonateQ(g, e, center, dmg, rank, ap);
            },
            T.equinox => if (f.left <= 0.10) {
                const center, const dmg, const root_dur = .{ f.p, f.dmg, f.cc_dur };
                f.* = .{};
                if (g.aliveUnit(e) != null) {
                    _ = c.circleHit(g, e, center, K.e_rad, &def.abilities[2], dmg, .{ .kind = .root, .dur = root_dur, .amt = 1.0 }, .{});
                    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = K.e_rad, .a = &def.abilities[2], .src = e } });
                }
            } else {
                for (c.effect.queryCircle(g, e, c.teamOf(g, e), f.p, K.e_rad, .{}).slice()) |dst| _ = c.applyCc(g, e, dst, .silence, 0.25, 1.0);
            },
            else => {},
        }
    }
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const rank = @max(@as(u8, 1), ctx.spell.rank);
    const p, const team = .{ c.posOf(ctx.g, ctx.e), c.teamOf(ctx.g, ctx.e) };
    switch (ctx.slot) {
        0 => {
            const center = clampTarget(p, ctx.cursor, K.q_r);
            const dmg = 85.0 + 35.0 * @as(f32, @floatFromInt(rank - 1)) + 0.35 * ctx.stats.ap;
            const flight_t = c.std.math.clamp(K.q_min_t + center.dist(p) / 2400.0, K.q_min_t, K.q_max_t);
            ctx.g.fx(center, .{ .kind = .telegraph_ring, .dur = flight_t, .radius = K.q_rad, .team = team, .color = c.style.gold });
            ctx.g.fx(center, .{ .kind = .sky_drop, .dur = flight_t / 0.82, .radius = K.q_rad * 0.28, .to = p, .up = 6.8, .color = c.style.gold });
            _ = c.spawnZone(ctx.g, ctx.e, center, K.q_rad, flight_t + 0.10, .{ .dmg = dmg, .tag = T.starcall, .arm_t = @floatFromInt(rank), .cc_amt = ctx.stats.ap, .no_vfx = true });
        },
        1 => {
            const ally = findWTarget(ctx.g, ctx.e, ctx.cursor);
            if (ally.isNone()) return;
            const hp = c.hp(ctx.g, ctx.e) orelse return;
            const rejuv_active = hasRejuv(ctx.g, ctx.e);
            const hp_cost = hp.max * 0.10 * (if (rejuv_active) (1.0 - (0.80 + 0.05 * @as(f32, @floatFromInt(rank - 1)))) else 1.0);
            if (hp_cost > 0) hp.hp = @max(1.0, hp.hp - hp_cost);
            _ = c.healUnit(ctx.g, ctx.e, ally, 90.0 + 20.0 * @as(f32, @floatFromInt(rank - 1)) + 0.50 * ctx.stats.ap);
            if (rejuv_active) grantRejuv(ctx.g, ctx.e, ally, @max(@as(u8, 1), ctx.h.rank[0]), ctx.stats.ap);
            const ap = c.posOf(ctx.g, ally);
            if (ctx.g.fields.spawnTether(ctx.e, ally, team, p, 0, K.w_tether, 0, .magic)) |idx| ctx.g.fields.list[idx].slot, ctx.g.fields.list[idx].resolve_pull, ctx.g.fields.list[idx].follow_owner = .{ 1, false, true };
            ctx.g.emit(.{ .area = .{ .p = ap, .dir = c.dirTo(p, ap).angle(), .radius = 135, .a = &def.abilities[1], .src = ctx.e } });
        },
        2 => {
            const center = clampTarget(p, ctx.cursor, K.e_r);
            const dmg = 70.0 + 25.0 * @as(f32, @floatFromInt(rank - 1)) + 0.40 * ctx.stats.ap;
            const root_dur = 1.0 + 0.25 * @as(f32, @floatFromInt(rank - 1));
            _ = c.circleHit(ctx.g, ctx.e, center, K.e_rad, &def.abilities[2], dmg, .{ .kind = .silence, .dur = 0.35, .amt = 1.0 }, .{});
            ctx.g.fx(p, .{ .kind = .bezier_arc, .mid = p.lerp(center, 0.5), .to = center, .dur = 0.20, .radius = p.dist(center), .width = 10, .up = 1.15, .color = c.style.vfx_pal.violet });
            ctx.g.fx(center, .{ .kind = .telegraph_ring, .dur = K.e_delay, .radius = K.e_rad, .team = team, .color = c.style.vfx_pal.violet });
            _ = c.spawnZone(ctx.g, ctx.e, center, K.e_rad, K.e_delay + 0.10, .{ .dmg = dmg, .tag = T.equinox, .slot = 2, .cc_dur = root_dur });
        },
        3 => {
            const base_heal = 150.0 + 100.0 * @as(f32, @floatFromInt(rank - 1)) + 0.50 * ctx.stats.ap;
            for (ctx.g.heroes[team]) |ally| {
                if (ctx.g.aliveUnit(ally) == null) continue;
                const ahp = c.hp(ctx.g, ally) orelse continue;
                _ = c.healUnit(ctx.g, ctx.e, ally, if (ahp.hp / @max(1.0, ahp.max) <= 0.40) base_heal * 1.5 else base_heal);
                ctx.g.emit(.{ .area = .{ .p = c.posOf(ctx.g, ally), .dir = 0, .radius = 180, .a = &def.abilities[3], .src = ctx.e } });
            }
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const team = c.teamOf(ctx.g, ctx.e);
    return switch (ctx.slot) {
        3 => for (ctx.g.heroes[team]) |ally| {
            if (ctx.g.aliveUnit(ally) == null) continue;
            if (c.hp(ctx.g, ally)) |ahp| if (ahp.hp < ahp.max * 0.40) break ctx.cast(ctx.p);
        } else false,
        1 => blk: {
            if (!canCast(ctx.g, ctx.e, ctx.h, 1, null)) break :blk false;
            var best: c.Entity, var best_ratio: f32 = .{ .none, 0.80 };
            for (ctx.g.heroes[team]) |ally| {
                if (ally.eql(ctx.e) or ctx.g.aliveUnit(ally) == null or c.posOf(ctx.g, ally).dist(ctx.p) > K.w_r) continue;
                const ahp = c.hp(ctx.g, ally) orelse continue;
                const ratio = ahp.hp / @max(1.0, ahp.max);
                if (ratio < best_ratio) {
                    best_ratio, best = .{ ratio, ally };
                }
            }
            break :blk if (!best.isNone()) ctx.cast(c.posOf(ctx.g, best)) else false;
        },
        0 => c.aiLead(ctx, K.q_r * 0.92, 0.20),
        2 => c.aiLead(ctx, K.e_r * 0.90, 0.15),
        else => false,
    };
}
fn clampTarget(origin: c.Vec2, cursor: c.Vec2, max_range: f32) c.Vec2 {
    const d = cursor.sub(origin);
    const l = d.len();
    return if (l <= max_range or l < 1e-4) cursor else origin.add(d.mul(max_range / l));
}
fn updateSalvation(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const ps = c.pos(g, e) orelse return;
    const face_dir, const o = .{ c.Vec2.fromAngle(ps.face), c.ord(g, e) };
    const has_move = if (o) |ord| ord.kind == .move else false;
    const move_dir = if (o) |ord| c.dirTo(ps.p, ord.point) else c.Vec2{};
    var active = false;
    for (g.heroes[c.teamOf(g, e)]) |ally| {
        if (ally.eql(e) or g.aliveUnit(ally) == null) continue;
        const ap = c.posOf(g, ally);
        if (ap.dist(ps.p) > K.salv_r) continue;
        const ahp = c.hp(g, ally) orelse continue;
        if (ahp.hp / @max(1.0, ahp.max) > 0.40) continue;
        const to_ally = c.dirTo(ps.p, ap);
        if (face_dir.dot(to_ally) > 0.35 or (has_move and move_dir.dot(to_ally) > 0.35)) {
            active = true;
            break;
        }
    }
    c.dyn(h).u[0] = @intFromBool(active);
}
fn findWTarget(g: *c.Game, e: c.Entity, cursor: ?c.Vec2) c.Entity {
    const p = c.posOf(g, e);
    const u = c.unit(g, e) orelse return .none;
    var best: c.Entity, var best_score: f32 = .{ .none, c.std.math.floatMax(f32) };
    for (g.heroes[u.team]) |ally| {
        if (ally.eql(e) or g.aliveUnit(ally) == null) continue;
        const ap = c.posOf(g, ally);
        if (ap.dist(p) > K.w_r + u.radius) continue;
        const score = if (cursor) |cur| ap.dist(cur) else ap.dist(p);
        if (score < best_score) {
            best_score, best = .{ score, ally };
        }
    }
    return best;
}
fn hasRejuv(g: *const c.Game, e: c.Entity) bool {
    for (g.fields.list) |f| if (f.kind == .ground_zone and f.owner.eql(e) and f.tag == T.rejuv and f.target.eql(e) and f.left > 0.10) return true;
    return false;
}
fn grantRejuv(g: *c.Game, src: c.Entity, target: c.Entity, rank: u8, ap: f32) void {
    const rf: f32 = @floatFromInt(rank - 1);
    const total_heal = 60.0 + 15.0 * rf + 0.30 * ap;
    c.addBuff(g, target, .{ .kind = .ms, .value = 0.20 + 0.025 * rf, .time = K.rejuv_dur, .src = src });
    for (&g.fields.list) |*f| if (f.kind == .ground_zone and f.owner.eql(src) and f.tag == T.rejuv and f.target.eql(target)) {
        f.left, f.dur, f.dmg, f.arm_t = .{ K.rejuv_dur + 0.10, K.rejuv_dur + 0.10, total_heal, @floatFromInt(rank) };
        return;
    };
    if (c.spawnZone(g, src, c.posOf(g, target), 10, K.rejuv_dur + 0.10, .{ .dmg = total_heal, .tag = T.rejuv, .no_vfx = true })) |f| f.target, f.arm_t = .{ target, @floatFromInt(rank) };
}
fn detonateQ(g: *c.Game, e: c.Entity, center: c.Vec2, dmg: f32, rank: u8, ap: f32) void {
    var hit_hero = false;
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), center, K.q_rad, .{}).slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
        _ = c.applyCc(g, e, dst, .slow, 1.5, 0.30);
        if (c.unit(g, dst)) |tu| hit_hero = hit_hero or tu.kind == .hero;
    }
    g.emit(.{ .area = .{ .p = center, .dir = c.dirTo(c.posOf(g, e), center).angle(), .radius = K.q_rad, .a = &def.abilities[0], .src = e } });
    if (hit_hero) {
        grantRejuv(g, e, e, rank, ap);
        _ = c.spawnHoming(g, e, e, &def.abilities[0], 0, .{ .start = center, .speed = 1150, .dtype = .physical, .flags = .{}, .color = c.style.gold, .size = 24, .blockable = false, .reflectable = false, .no_collide = true, .vfx_slot = 0 });
    }
}
fn sorakaRig(fx: f32) !c.Rig {
    var r = try c.Rig.init(.soraka);
    c.hero(r.g, r.me).?.mp = 9999;
    r.maxFoe();
    r.foeAt(fx, 7000);
    return r;
}
fn hasTelRing(r: *const c.Rig, rad: f32) bool {
    var fq = r.g.w.query(&.{.fx});
    while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == rad) return true;
    return false;
}

test "soraka Salvation passive MS and Q Rejuvenation + W transfer and cost reduction" {
    var r = try sorakaRig(6850);
    defer r.deinit();
    const expect = c.std.testing.expect;
    r.g.teleport(r.ally, .{ .x = 6700, .y = 7000 });
    r.tick();
    const ms_base, const ahp, const my_hp = .{ c.st(r.g, r.me).?.ms, c.hp(r.g, r.ally).?, c.hp(r.g, r.me).? };
    ahp.hp = ahp.max * 0.30;
    c.pos(r.g, r.me).?.face = 0;
    r.run(0.15);
    try expect(c.st(r.g, r.me).?.ms > ms_base * 1.5);
    const hp_before_w, const ally_before_w = .{ my_hp.hp, ahp.hp };
    r.cast(1, .{ .x = 6700, .y = 7000 });
    r.run(0.28);
    var saw_tether = false;
    for (r.g.fields.list) |f| saw_tether = saw_tether or (f.kind == .tether and f.owner.eql(r.me) and f.slot == 1 and !f.resolve_pull);
    try expect(saw_tether);
    r.run(0.15);
    try expect(ahp.hp > ally_before_w and my_hp.hp < hp_before_w - my_hp.max * 0.05);
    const foe_before_q = r.foeHp(r.foe);
    r.cast(0, .{ .x = 6850, .y = 7000 });
    r.run(0.35);
    try expect(hasTelRing(&r, K.q_rad) and r.hasFx(.sky_drop) and foe_before_q == r.foeHp(r.foe));
    r.run(0.45);
    var saw_orb = false;
    var pq = r.g.w.query(&.{.proj});
    while (pq.next()) |pr| saw_orb = saw_orb or (pr.get(.proj).src.eql(r.me) and pr.get(.proj).target.eql(r.me) and pr.get(.proj).vfx_slot == 0);
    try expect(r.foeHp(r.foe) < foe_before_q and r.hasBuff(r.foe, .slow) and hasRejuv(r.g, r.me) and saw_orb);
    c.hero(r.g, r.me).?.cd[1] = 0;
    const hp_during_rejuv = my_hp.hp;
    r.cast(1, .{ .x = 6700, .y = 7000 });
    r.run(0.45);
    try expect(my_hp.hp >= hp_during_rejuv and r.hasBuff(r.ally, .ms));
}
test "soraka E silences then roots after 1.5s, R globally heals with low-hp bonus" {
    var r = try sorakaRig(6900);
    defer r.deinit();
    const expect = c.std.testing.expect;
    const far_ally = r.g.heroes[0][2];
    r.maxLevel(far_ally);
    r.g.teleport(far_ally, .{ .x = 1200, .y = 1200 });
    r.maxLevel(r.ally);
    r.g.teleport(r.ally, .{ .x = 6600, .y = 7000 });
    r.tick();
    const hp_before_e = r.foeHp(r.foe);
    r.cast(2, .{ .x = 6900, .y = 7000 });
    r.run(0.45);
    const hp_after_silence = r.foeHp(r.foe);
    var saw_e_field = false;
    for (r.g.fields.list) |f| saw_e_field = saw_e_field or (f.kind == .ground_zone and f.owner.eql(r.me) and f.tag == T.equinox and f.slot == 2);
    try expect(hp_after_silence < hp_before_e and r.hasBuff(r.foe, .silence) and hasTelRing(&r, K.e_rad) and saw_e_field);
    r.run(1.4);
    try expect(r.foeHp(r.foe) < hp_after_silence and r.hasBuff(r.foe, .root));
    const far_hp, const near_hp = .{ c.hp(r.g, far_ally).?, c.hp(r.g, r.ally).? };
    far_hp.hp = far_hp.max * 0.25;
    near_hp.hp = near_hp.max * 0.60;
    const far_before, const near_before = .{ far_hp.hp, near_hp.hp };
    r.cast(3, r.myPos());
    r.run(0.5);
    const far_healed, const near_healed = .{ far_hp.hp - far_before, near_hp.hp - near_before };
    try expect(near_healed > 100 and far_healed > near_healed * 1.3);
}
