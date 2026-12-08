//! Soraka (索拉卡): Salvation, Q Starcall (Rejuvenation), W Astral Infusion, E Equinox, R Wish.
const c = @import("common.zig");
const style = @import("../../style.zig");
const std = c.std;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

const salvation_range: f32 = 2500;
const q_range: f32 = 800;
const q_radius: f32 = 235;
const q_min_flight: f32 = 0.25;
const q_max_flight: f32 = 0.60;
const rejuv_dur: f32 = 2.5;
const w_range: f32 = 550;
const w_tether_dur: f32 = 0.36;
const e_range: f32 = 925;
const e_radius: f32 = 260;
const e_delay: f32 = 1.5;

const tag_rejuv: u8 = 20;
const tag_equinox: u8 = 21;
const tag_starcall: u8 = 22;

pub const def: c.data.HeroDef = .{
    .name = "索拉卡",
    .title = "众星之子",
    .role = "辅助 · 法师",
    .lore = "以星辰之力续航队友，在消耗自身生命与星界回复的取舍中守护全队。",
    .passive = .{ "救赎", "面向附近 40% 生命值以下的友军移动或朝向其方向时，获得 90% 移动速度加成。" },
    .base = .{
        .hp = 605,
        .mp = 425,
        .hp_regen = 2.5,
        .mp_regen = 11.5,
        .ad = 50,
        .armor = 32,
        .mr = 30,
        .attack_speed = 0.625,
        .ms = 325,
        .range = 550,
    },
    .per = .{
        .hp = 88,
        .mp = 40,
        .hp_regen = 0.5,
        .mp_regen = 0.4,
        .ad = 3.0,
        .armor = 5.0,
        .mr = 1.3,
        .as_pct = 0.021,
    },
    .projectile_speed = 1000,
    .abilities = .{
        .{
            .name = "星界诅咒",
            .desc = "召唤星辰对目标区域造成 85/120/155/190/225 (+35% 法强) 魔法伤害并减速 30%；命中英雄获得回复效果与移速加成。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 8,
            .cd_per = 1,
            .mana = 45,
            .dmg = 85,
            .dmg_per = 35,
            .ap = 0.35,
            .dtype = .magic,
            .range = q_range,
            .radius = q_radius,
            .cc = .slow,
            .cc_amt = 0.30,
            .cc_dur = 1.5,
            .windup = 0.25,
            .recover = 0.15,
        },
        .{
            .name = "星之灌注",
            .desc = "消耗 10% 最大生命治疗友军 90/110/130/150/170 (+50% 法强) 生命；回复期间生命消耗降低 80-100% 并传递回复效果。",
            .kind = .special,
            .style = .mend,
            .cd = 6,
            .cd_per = 1,
            .mana = 40,
            .range = w_range,
            .radius = w_range,
            .windup = 0.15,
            .recover = 0.10,
        },
        .{
            .name = "星体结界",
            .desc = "创造结界造成 70/95/120/145/170 (+40% 法强) 魔法伤害并沉默区域敌人；1.5 秒后爆发造成等额伤害并定身 1-2 秒。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 20,
            .cd_per = 1,
            .mana = 70,
            .dmg = 70,
            .dmg_per = 25,
            .ap = 0.40,
            .dtype = .magic,
            .range = e_range,
            .radius = e_radius,
            .delay = e_delay,
            .windup = 0.20,
            .recover = 0.15,
        },
        .{
            .name = "祈愿",
            .desc = "全图治疗所有友军 150/250/350 (+50% 法强) 生命；对 40% 血量以下目标额外提升 50% 治疗量。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 150,
            .cd_per = 15,
            .mana = 100,
            .range = 20000,
            .radius = 20000,
            .windup = 0.25,
            .recover = 0.15,
        },
    },
    .skill_order = .{ 1, 0, 2 },
    .build = &.{ .dorans_ring, .ionian_boots, .spirit_visage, .rylais, .zhonyas, .rabadons, .liandrys },
};

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return switch (slot) {
        0 => 45 + 5 * @as(f32, @floatFromInt(c.rankIdx(h.rank[0], 5))),
        1 => 40 + 5 * @as(f32, @floatFromInt(c.rankIdx(h.rank[1], 5))),
        2 => 70 + 5 * @as(f32, @floatFromInt(c.rankIdx(h.rank[2], 5))),
        3 => 100,
        else => 0,
    };
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (c.dynConst(h).u[0] != 0) s.ms *= 1.90;
}

pub fn canCast(g: *Game, e: Entity, h: *const c.comp.Hero, slot: u8, cursor: ?Vec2) bool {
    if (slot != 1) return true;
    const ally = findWTarget(g, e, cursor);
    if (ally.isNone()) return false;
    const hp = g.w.get(e, .health) orelse return false;
    const rank = @max(@as(u8, 1), h.rank[1]);
    if (hasRejuv(g, e) and rank >= 5) return true;
    return hp.hp > hp.max * 0.05;
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    updateSalvation(g, e, h);

    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or !f.owner.eql(e)) continue;
        switch (f.tag) {
            tag_rejuv => {
                if (g.aliveUnit(f.target) == null or f.left <= 0.10) {
                    f.* = .{};
                    continue;
                }
                _ = c.effect.healUnit(g, e, f.target, (f.dmg / rejuv_dur) * c.dt);
            },
            tag_starcall => {
                if (f.left <= 0.10) {
                    const center = f.p;
                    const dmg = f.dmg;
                    const rank: u8 = @intFromFloat(@max(1.0, f.arm_t));
                    const ap = f.cc_amt;
                    f.* = .{};
                    if (g.aliveUnit(e) == null) continue;
                    detonateQ(g, e, center, dmg, rank, ap);
                }
            },
            tag_equinox => {
                if (f.left <= 0.10) {
                    const center = f.p;
                    const dmg = f.dmg;
                    const root_dur = f.cc_dur;
                    f.* = .{};
                    if (g.aliveUnit(e) == null) continue;
                    _ = c.circleHit(g, e, center, e_radius, &def.abilities[2], dmg, .root, root_dur, 1.0, .{});
                    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = e_radius, .a = &def.abilities[2], .src = e } });
                } else {
                    const team = c.teamOf(g, e);
                    const inside = c.effect.queryCircle(g, e, team, f.p, e_radius, .{});
                    for (inside.slice()) |dst| {
                        _ = c.effect.applyCc(g, e, dst, .silence, 0.25, 1.0);
                    }
                }
            },
            else => {},
        }
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const rank = @max(@as(u8, 1), ctx.spell.rank);
    switch (ctx.slot) {
        0 => fireQ(ctx.g, ctx.e, rank, ctx.cursor, ctx.stats),
        1 => fireW(ctx.g, ctx.e, ctx.h, rank, ctx.cursor, ctx.stats),
        2 => fireE(ctx.g, ctx.e, rank, ctx.cursor, ctx.stats),
        3 => fireR(ctx.g, ctx.e, rank, ctx.stats),
        else => {},
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *c.comp.Hero, st: *c.data.Stats, p: Vec2, slot: u8, a: *const c.data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    _ = st;
    _ = a;
    _ = ehp;
    const team = c.teamOf(g, e);
    return switch (slot) {
        3 => blk: {
            var need_wish = false;
            for (g.heroes[team]) |ally| {
                if (g.aliveUnit(ally) == null) continue;
                if (g.w.get(ally, .health)) |ahp| {
                    if (ahp.hp < ahp.max * 0.40) {
                        need_wish = true;
                        break;
                    }
                }
            }
            if (need_wish) {
                g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
                break :blk true;
            }
            break :blk false;
        },
        1 => blk: {
            if (!canCast(g, e, h, 1, null)) break :blk false;
            var best: Entity = .none;
            var best_ratio: f32 = 0.80;
            for (g.heroes[team]) |ally| {
                if (ally.eql(e) or g.aliveUnit(ally) == null) continue;
                if (c.posOf(g, ally).dist(p) > w_range) continue;
                if (g.w.get(ally, .health)) |ahp| {
                    const ratio = ahp.hp / @max(1.0, ahp.max);
                    if (ratio < best_ratio) {
                        best_ratio = ratio;
                        best = ally;
                    }
                }
            }
            if (!best.isNone()) {
                g.command(e, .{ .cast = .{ .slot = 1, .at = c.posOf(g, best) } });
                break :blk true;
            }
            break :blk false;
        },
        0 => blk: {
            if (dist <= q_range * 0.92) {
                g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.20)) } });
                break :blk true;
            }
            break :blk false;
        },
        2 => blk: {
            if (dist <= e_range * 0.90) {
                g.command(e, .{ .cast = .{ .slot = 2, .at = tp.add(vel.mul(0.15)) } });
                break :blk true;
            }
            break :blk false;
        },
        else => false,
    };
}

fn clampTarget(origin: Vec2, cursor: Vec2, max_range: f32) Vec2 {
    const d = cursor.sub(origin);
    const l = d.len();
    if (l <= max_range or l < 1e-4) return cursor;
    return origin.add(d.mul(max_range / l));
}

fn updateSalvation(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const pos = g.w.get(e, .pos) orelse return;
    const team = c.teamOf(g, e);
    const face_dir = Vec2.fromAngle(pos.face);
    const ord = g.w.get(e, .order);
    const has_move = if (ord) |o| o.kind == .move else false;
    const move_dir = if (ord) |o| c.dirTo(pos.p, o.point) else Vec2{};

    var active = false;
    for (g.heroes[team]) |ally| {
        if (ally.eql(e) or g.aliveUnit(ally) == null) continue;
        const ap = c.posOf(g, ally);
        if (ap.dist(pos.p) > salvation_range) continue;
        const ahp = g.w.get(ally, .health) orelse continue;
        if (ahp.hp / @max(1.0, ahp.max) > 0.40) continue;
        const to_ally = c.dirTo(pos.p, ap);
        if (face_dir.dot(to_ally) > 0.35 or (has_move and move_dir.dot(to_ally) > 0.35)) {
            active = true;
            break;
        }
    }
    c.dyn(h).u[0] = if (active) 1 else 0;
}

fn findWTarget(g: *Game, e: Entity, cursor: ?Vec2) Entity {
    const p = c.posOf(g, e);
    const u = g.w.get(e, .unit) orelse return .none;
    const max_d = w_range + u.radius;
    var best: Entity = .none;
    var best_score: f32 = std.math.floatMax(f32);
    for (g.heroes[u.team]) |ally| {
        if (ally.eql(e) or g.aliveUnit(ally) == null) continue;
        const ap = c.posOf(g, ally);
        if (ap.dist(p) > max_d) continue;
        const score = if (cursor) |cur| ap.dist(cur) else ap.dist(p);
        if (score < best_score) {
            best_score = score;
            best = ally;
        }
    }
    return best;
}

fn hasRejuv(g: *const Game, e: Entity) bool {
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.owner.eql(e) and f.tag == tag_rejuv and f.target.eql(e) and f.left > 0.10) {
            return true;
        }
    }
    return false;
}

fn grantRejuv(g: *Game, src: Entity, target: Entity, rank: u8, ap: f32) void {
    const total_heal = 60.0 + 15.0 * @as(f32, @floatFromInt(rank - 1)) + 0.30 * ap;
    const ms_pct = 0.20 + 0.025 * @as(f32, @floatFromInt(rank - 1));
    if (g.w.get(target, .buffs)) |b| {
        b.add(.{ .kind = .ms, .value = ms_pct, .time = rejuv_dur, .src = src });
    }
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.owner.eql(src) and f.tag == tag_rejuv and f.target.eql(target)) {
            f.left = rejuv_dur + 0.10;
            f.dur = rejuv_dur + 0.10;
            f.dmg = total_heal;
            f.arm_t = @floatFromInt(rank);
            return;
        }
    }
    const team = c.teamOf(g, src);
    if (g.fields.spawnGroundZone(src, team, c.posOf(g, target), 10, rejuv_dur + 0.10, 0, total_heal, .magic)) |idx| {
        g.fields.list[idx].tag = tag_rejuv;
        g.fields.list[idx].target = target;
        g.fields.list[idx].arm_t = @floatFromInt(rank);
        g.fields.list[idx].no_vfx = true;
    }
}

fn fireQ(g: *Game, e: Entity, rank: u8, cursor: Vec2, st: c.data.Stats) void {
    const p = c.posOf(g, e);
    const center = clampTarget(p, cursor, q_range);
    const team = c.teamOf(g, e);
    const dmg = 85.0 + 35.0 * @as(f32, @floatFromInt(rank - 1)) + 0.35 * st.ap;
    const dist = center.dist(p);
    const flight_t = std.math.clamp(q_min_flight + dist / 2400.0, q_min_flight, q_max_flight);

    g.fx(center, .{ .kind = .telegraph_ring, .dur = flight_t, .radius = q_radius, .team = team, .color = style.gold });
    g.fx(center, .{ .kind = .sky_drop, .dur = flight_t / 0.82, .radius = q_radius * 0.28, .to = p, .up = 6.8, .color = style.gold });
    if (g.fields.spawnGroundZone(e, team, center, q_radius, flight_t + 0.10, 0, dmg, .magic)) |idx| {
        g.fields.list[idx].tag = tag_starcall;
        g.fields.list[idx].arm_t = @floatFromInt(rank);
        g.fields.list[idx].cc_amt = st.ap;
        g.fields.list[idx].no_vfx = true;
    }
}

fn detonateQ(g: *Game, e: Entity, center: Vec2, dmg: f32, rank: u8, ap: f32) void {
    const team = c.teamOf(g, e);
    const targets = c.effect.queryCircle(g, e, team, center, q_radius, .{});
    var hit_hero = false;
    for (targets.slice()) |dst| {
        g.hit(.{
            .src = e,
            .dst = dst,
            .amount = dmg,
            .dtype = .magic,
            .flags = .{ .ability = true },
            .style = .zone_magic,
        });
        _ = c.effect.applyCc(g, e, dst, .slow, 1.5, 0.30);
        if (g.w.get(dst, .unit)) |tu| {
            if (tu.kind == .hero) hit_hero = true;
        }
    }
    const dir = c.dirTo(c.posOf(g, e), center).angle();
    g.emit(.{ .area = .{ .p = center, .dir = dir, .radius = q_radius, .a = &def.abilities[0], .src = e } });
    if (hit_hero) {
        grantRejuv(g, e, e, rank, ap);
        _ = c.projectile.spawnHoming(g, .{
            .src = e,
            .team = team,
            .start = center,
            .target = e,
            .speed = 1150,
            .dmg = 0,
            .flags = .{},
            .ability = &def.abilities[0],
            .color = style.gold,
            .size = 24,
            .blockable = false,
            .reflectable = false,
            .no_collide = true,
            .vfx_slot = 0,
        });
    }
}

fn fireW(g: *Game, e: Entity, h: *c.comp.Hero, rank: u8, cursor: Vec2, st: c.data.Stats) void {
    const ally = findWTarget(g, e, cursor);
    if (ally.isNone()) return;
    const hp = g.w.get(e, .health) orelse return;
    const rejuv_active = hasRejuv(g, e);
    const reduction = 0.80 + 0.05 * @as(f32, @floatFromInt(rank - 1));
    const hp_cost = hp.max * 0.10 * (if (rejuv_active) (1.0 - reduction) else 1.0);
    if (hp_cost > 0) hp.hp = @max(1.0, hp.hp - hp_cost);

    const heal_amt = 90.0 + 20.0 * @as(f32, @floatFromInt(rank - 1)) + 0.50 * st.ap;
    _ = c.effect.healUnit(g, e, ally, heal_amt);
    if (rejuv_active) {
        const q_rank = @max(@as(u8, 1), h.rank[0]);
        grantRejuv(g, e, ally, q_rank, st.ap);
    }
    const team = c.teamOf(g, e);
    const ap = c.posOf(g, ally);
    if (g.fields.spawnTether(e, ally, team, c.posOf(g, e), 0, w_tether_dur, 0, .magic)) |idx| {
        g.fields.list[idx].slot = 1;
        g.fields.list[idx].resolve_pull = false;
        g.fields.list[idx].follow_owner = true;
    }
    const dir = c.dirTo(c.posOf(g, e), ap).angle();
    g.emit(.{ .area = .{ .p = ap, .dir = dir, .radius = 135, .a = &def.abilities[1], .src = e } });
}

fn fireE(g: *Game, e: Entity, rank: u8, cursor: Vec2, st: c.data.Stats) void {
    const p = c.posOf(g, e);
    const center = clampTarget(p, cursor, e_range);
    const team = c.teamOf(g, e);
    const dmg = 70.0 + 25.0 * @as(f32, @floatFromInt(rank - 1)) + 0.40 * st.ap;
    const root_dur = 1.0 + 0.25 * @as(f32, @floatFromInt(rank - 1));

    _ = c.circleHit(g, e, center, e_radius, &def.abilities[2], dmg, .silence, 0.35, 1.0, .{});
    g.fx(p, .{ .kind = .bezier_arc, .mid = p.lerp(center, 0.5), .to = center, .dur = 0.20, .radius = p.dist(center), .width = 10, .up = 1.15, .color = style.vfx_pal.violet });
    g.fx(center, .{ .kind = .telegraph_ring, .dur = e_delay, .radius = e_radius, .team = team, .color = style.vfx_pal.violet });
    if (g.fields.spawnGroundZone(e, team, center, e_radius, e_delay + 0.10, 0, dmg, .magic)) |idx| {
        g.fields.list[idx].tag = tag_equinox;
        g.fields.list[idx].slot = 2;
        g.fields.list[idx].cc_dur = root_dur;
    }
}

fn fireR(g: *Game, e: Entity, rank: u8, st: c.data.Stats) void {
    const team = c.teamOf(g, e);
    const base_heal = 150.0 + 100.0 * @as(f32, @floatFromInt(rank - 1)) + 0.50 * st.ap;
    for (g.heroes[team]) |ally| {
        if (g.aliveUnit(ally) == null) continue;
        const ahp = g.w.get(ally, .health) orelse continue;
        const low = ahp.hp / @max(1.0, ahp.max) <= 0.40;
        const final_heal = if (low) base_heal * 1.5 else base_heal;
        _ = c.effect.healUnit(g, e, ally, final_heal);
        g.emit(.{ .area = .{ .p = c.posOf(g, ally), .dir = 0, .radius = 180, .a = &def.abilities[3], .src = e } });
    }
}

test "soraka Salvation passive MS and Q Rejuvenation + W transfer and cost reduction" {
    const g = try c.testDuel(.soraka);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    h.mp = 9999;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6850, .y = 7000 });
    const ally = g.heroes[0][1];
    g.teleport(ally, .{ .x = 6700, .y = 7000 });
    g.tick();

    const ms_base = g.w.get(g.player, .stats).?.ms;
    const ahp = g.w.get(ally, .health).?;
    ahp.hp = ahp.max * 0.30;
    // Face toward ally (+x)
    g.w.get(g.player, .pos).?.face = 0;
    c.runSim(g, 0.15);
    try std.testing.expect(g.w.get(g.player, .stats).?.ms > ms_base * 1.5);

    // W without Rejuvenation costs 10% max HP and spawns slot-1 healing tether
    const my_hp = g.w.get(g.player, .health).?;
    const hp_before_w = my_hp.hp;
    const ally_before_w = ahp.hp;
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.28);
    var saw_w_tether = false;
    for (g.fields.list) |f| {
        if (f.kind == .tether and f.owner.eql(g.player) and f.slot == 1 and !f.resolve_pull) saw_w_tether = true;
    }
    try std.testing.expect(saw_w_tether);
    c.runSim(g, 0.15);
    try std.testing.expect(ahp.hp > ally_before_w);
    try std.testing.expect(my_hp.hp < hp_before_w - my_hp.max * 0.05);

    // Q emits telegraph_ring + sky_drop in flight, then hits foe -> grants Rejuvenation + return orb
    const fhp = g.w.get(foe, .health).?;
    const foe_before_q = fhp.hp;
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = .{ .x = 6850, .y = 7000 } } });
    c.runSim(g, 0.35);
    var saw_q_ring = false;
    var saw_q_drop = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| {
        const fx = fr.get(.fx);
        if (fx.kind == .telegraph_ring and fx.radius == q_radius) saw_q_ring = true;
        if (fx.kind == .sky_drop) saw_q_drop = true;
    }
    try std.testing.expect(saw_q_ring);
    try std.testing.expect(saw_q_drop);
    try std.testing.expectEqual(foe_before_q, fhp.hp);

    c.runSim(g, 0.45);
    try std.testing.expect(fhp.hp < foe_before_q);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
    try std.testing.expect(hasRejuv(g, g.player));
    var saw_rejuv_orb = false;
    var pq = g.w.query(&.{.proj});
    while (pq.next()) |pr| {
        const prj = pr.get(.proj);
        if (prj.src.eql(g.player) and prj.target.eql(g.player) and prj.vfx_slot == 0) saw_rejuv_orb = true;
    }
    try std.testing.expect(saw_rejuv_orb);

    // W rank 5 during Rejuvenation has 100% HP cost reduction and transfers Rejuvenation to ally
    h.cd[1] = 0;
    const hp_during_rejuv = my_hp.hp;
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.45);
    try std.testing.expect(my_hp.hp >= hp_during_rejuv);
    try std.testing.expect(g.w.get(ally, .buffs).?.has(.ms));
}

test "soraka E silences then roots after 1.5s, R globally heals with low-hp bonus" {
    const g = try c.testDuel(.soraka);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    h.mp = 9999;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6900, .y = 7000 });
    const far_ally = g.heroes[0][2];
    while (g.w.get(far_ally, .hero).?.level < 18) g.giveXp(far_ally, 1000);
    g.teleport(far_ally, .{ .x = 1200, .y = 1200 });
    const near_ally = g.heroes[0][1];
    while (g.w.get(near_ally, .hero).?.level < 18) g.giveXp(near_ally, 1000);
    g.teleport(near_ally, .{ .x = 6600, .y = 7000 });
    g.tick();

    const fhp = g.w.get(foe, .health).?;
    const hp_before_e = fhp.hp;
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = .{ .x = 6900, .y = 7000 } } });
    c.runSim(g, 0.45);
    const hp_after_silence = fhp.hp;
    try std.testing.expect(hp_after_silence < hp_before_e);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.silence));
    var saw_e_ring = false;
    var efq = g.w.query(&.{.fx});
    while (efq.next()) |fr| {
        const fx = fr.get(.fx);
        if (fx.kind == .telegraph_ring and fx.radius == e_radius) saw_e_ring = true;
    }
    try std.testing.expect(saw_e_ring);
    var saw_e_field = false;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.owner.eql(g.player) and f.tag == tag_equinox and f.slot == 2) saw_e_field = true;
    }
    try std.testing.expect(saw_e_field);

    // Wait past 1.5s Equinox detonation -> second damage burst + root
    c.runSim(g, 1.4);
    try std.testing.expect(fhp.hp < hp_after_silence);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.root));

    // Global R heals far low-HP ally 50% more than near healthy ally
    const far_hp = g.w.get(far_ally, .health).?;
    const near_hp = g.w.get(near_ally, .health).?;
    far_hp.hp = far_hp.max * 0.25;
    near_hp.hp = near_hp.max * 0.60;
    const far_before = far_hp.hp;
    const near_before = near_hp.hp;
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.5);
    const far_healed = far_hp.hp - far_before;
    const near_healed = near_hp.hp - near_before;
    try std.testing.expect(near_healed > 100);
    try std.testing.expect(far_healed > near_healed * 1.3);
}
