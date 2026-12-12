const c = @import("common.zig");

const K = .{ .q_tag = @as(u8, 41), .r_tag = @as(u8, 42), .rev_tag = @as(u8, 43), .q_del = @as(f32, 3.0), .q_fly = @as(f32, 0.40), .q_brad = @as(f32, 260), .q_arad = @as(f32, 130), .q_drad = @as(f32, 220), .r_dur = @as(f32, 5.0), .r_rev = @as(f32, 2.0) };

pub const def: c.data.HeroDef = .{
    .name = "基兰",
    .title = "时光守护者",
    .role = "法师 / 辅助",
    .lore = "超越时间流逝的守护者，以定时炸弹、时光倒流与加速操控战场节奏。",
    .passive = .{ "时光回溯", "脱离战斗后获得 10/15/20/25/30 移动速度加成（随等级提升）。" },
    .base = .{ .hp = 574, .mp = 452, .hp_regen = 1.1, .mp_regen = 2.27, .ad = 52, .armor = 24, .mr = 30, .attack_speed = 0.658, .ms = 335, .range = 550 },
    .per = .{ .hp = 96, .mp = 50, .hp_regen = 0.1, .mp_regen = 0.16, .ad = 3.0, .armor = 5.0, .mr = 1.3, .as_pct = 0.0213 },
    .projectile_speed = 1500,
    .visual_base = .fiora,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .ionian_boots, .liandrys, .zhonyas, .rylais, .rabadons, .void_staff },
    .abilities = .{
        .{ .name = "定时炸弹", .desc = "投掷定时炸弹，落地 3 秒后爆炸对范围内所有敌人造成 75/115/155/195/235 (+60% 法强) 魔法伤害；命中已有炸弹的单位或区域会引爆首枚炸弹并眩晕。", .kind = .special, .style = .zone_magic, .cd = 6.0, .mana = 40, .dmg = 75, .dmg_per = 40, .ap = 0.60, .dtype = .magic, .range = 550, .radius = K.q_brad, .windup = 0.25, .recover = 0.15 },
        .{ .name = "时光扭曲", .desc = "扭曲时间，减少定时炸弹与时光发条 10 秒冷却时间。", .kind = .special, .style = .buff_haste, .cd = 14.0, .cd_per = 1.5, .mana = 35, .windup = 0.05, .recover = 0.05 },
        .{ .name = "时光发条", .desc = "为自己或友军施加时间加速，或对敌人施加减速，移动速度变化 30/40/50/60/70%，持续 2.5/3/3.5/4/4.5 秒。", .kind = .special, .style = .buff_haste, .cd = 22.0, .cd_per = 2.0, .mana = 50, .range = 550, .ms_pct = 0.30, .buff_dur = 2.5, .windup = 0.10, .recover = 0.10 },
        .{ .name = "时光倒流", .desc = "为友军或自身施加 5 秒倒流保护；若目标期间死亡，凝滞 2 秒后以 30/50/70% 最大生命值复活。", .kind = .special, .style = .ult_control, .cd = 120.0, .cd_per = 30.0, .mana = 100, .range = 900, .buff_dur = K.r_dur, .windup = 0.15, .recover = 0.10 },
    },
};

fn tagCombat(h: *c.comp.Hero) void {
    const ticks: u16 = @intFromFloat(@min(65535.0, @ceil(@as(f32, 5.0) / c.dt)));
    c.dyn(h).u[0..2].* = .{ @truncate(ticks), @truncate(ticks >> 8) };
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (c.dynConst(h).u[0] == 0 and c.dynConst(h).u[1] == 0) s.ms += @as(f32, if (h.level >= 15) 30 else if (h.level >= 11) 25 else if (h.level >= 7) 20 else if (h.level >= 4) 15 else 10);
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    if (h.spell.overrides[slot].active) return c.spellbook.effectiveManaCost(c.spellbook.resolveSlot(h, slot));
    return ([4]f32{ 40, 35, 50, 100 })[slot] + ([4]f32{ 5, 0, 0, 50 })[slot] * @as(f32, @floatFromInt(@max(1, h.rank[slot]) - 1));
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, _: c.Entity) void {
    if (c.hero(g, e)) |h| tagCombat(h);
}
fn tryRevive(g: *c.Game, e: c.Entity, from_death: bool) void {
    for (&g.fields.list) |*f| if (f.kind == .ground_zone and f.tag == K.r_tag and f.target.eql(e) and f.left > 0) return beginChronoshiftRevive(g, f, from_death);
}
pub fn onHurt(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: f32, _: f32, _: c.data.DamageType) void {
    tagCombat(h);
    if (c.hp(g, e)) |hp| if (hp.hp <= 0) tryRevive(g, e, false);
}
pub fn onDamageDealt(_: *c.Game, _: c.Entity, _: c.Entity, h: *c.comp.Hero, _: *const c.comp.Unit, _: f32, _: c.comp.DamageFlags) void {
    tagCombat(h);
}
pub fn onDeath(g: *c.Game, e: c.Entity, _: *c.comp.Hero) void {
    tryRevive(g, e, true);
}
fn pickTarget(g: *c.Game, src: c.Entity, team: u8, self_pos: c.Vec2, cursor: c.Vec2, cast_range: f32, snap_radius: f32, allow_enemy: bool) struct { e: c.Entity, enemy: bool } {
    var best: c.Entity = src;
    var best_enemy = false;
    var best_dist: f32 = snap_radius;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.kind.structure()) continue;
        if (u.team != team) {
            if (!allow_enemy or !g.targetable(r.e, team)) continue;
        } else if (u.kind != .hero) continue;
        const p = r.get(.pos).p;
        if (p.dist(self_pos) <= cast_range + u.radius and p.dist(cursor) < best_dist) {
            best_dist = p.dist(cursor);
            best = r.e;
            best_enemy = (u.team != team);
        }
    }
    return .{ .e = best, .enemy = best_enemy };
}
fn detonateBomb(g: *c.Game, src: c.Entity, center: c.Vec2, dmg: f32, stun_dur: f32) void {
    const cc: c.data.Cc = if (stun_dur > 0) .stun else .none;
    _ = c.circleHit(g, src, center, K.q_brad, &def.abilities[0], dmg, .{ .kind = cc, .dur = stun_dur }, .{});
    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = K.q_brad, .a = &def.abilities[0], .src = src, .variant = @intFromBool(stun_dur > 0) } });
}
fn beginChronoshiftRevive(g: *c.Game, f: *c.field.Field, from_death: bool) void {
    f.tag = K.rev_tag;
    f.no_vfx = true;
    f.left = K.r_rev;
    f.dur = K.r_rev;
    f.p = c.posOf(g, f.target);
    if (c.unit(g, f.target)) |tu| tu.alive = true;
    if (c.hp(g, f.target)) |thp| thp.hp = @max(1.0, thp.hp);
    if (c.hero(g, f.target)) |th| {
        th.respawn = 0;
        if (from_death) th.deaths -|= 1;
        th.recall = 0;
    }
    if (c.ord(g, f.target)) |to| to.* = .{};
    if (c.mov(g, f.target)) |tm| c.movement.stop(tm);
    c.addBuff(g, f.target, .{ .kind = .stasis, .time = K.r_rev, .src = f.owner });
    g.emit(.{ .area = .{ .p = f.p, .dir = 0, .radius = 160, .a = &def.abilities[3], .src = f.owner, .variant = 1 } });
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const team = c.teamOf(ctx.g, ctx.e);
    const self_pos = c.posOf(ctx.g, ctx.e);
    const rank = @max(1, ctx.spell.rank);
    switch (ctx.slot) {
        0 => {
            const d = ctx.cursor.sub(self_pos);
            const cast_p = if (d.len() > 550.0) self_pos.add(d.norm().mul(550.0)) else ctx.cursor;
            const dir_v = cast_p.sub(self_pos);
            const dir = if (dir_v.len() > 1.0) dir_v.norm() else if (c.pos(ctx.g, ctx.e)) |ps| c.Vec2.fromAngle(ps.face) else c.Vec2.init(1, 0);
            const start_p = self_pos.add(dir.mul(20.0));
            const fly_dist = @max(10.0, cast_p.dist(start_p));
            _ = c.spawnLinear(ctx.g, ctx.e, cast_p, &def.abilities[0], 0, .{ .start = start_p, .dir = dir, .speed = fly_dist / K.q_fly, .range = fly_dist, .width = 36, .dtype = .magic, .color = c.style.gold, .arc_h = 2.3, .no_collide = true, .vfx_slot = 0 });
            ctx.g.fx(cast_p, .{ .kind = .telegraph_ring, .dur = K.q_fly, .radius = K.q_arad, .team = team, .color = c.style.vfx_pal.ember });
            if (c.spawnZone(ctx.g, ctx.e, cast_p, K.q_brad, K.q_fly + K.q_del, .{ .dmg = ctx.dmg, .slot = 0, .tag = K.q_tag, .arm_t = K.q_fly, .no_vfx = true })) |f| f.hp_ticks = rank;
        },
        1 => for ([_]u8{ 0, 2 }) |s| c.tickDown(&ctx.h.cd[s], 10.0),
        2 => {
            const rf: f32 = @floatFromInt(rank - 1);
            const pick = pickTarget(ctx.g, ctx.e, team, self_pos, ctx.cursor, 550.0, 220.0, true);
            if (pick.enemy) _ = c.applyCc(ctx.g, ctx.e, pick.e, .slow, 2.5 + 0.5 * rf, 0.30 + 0.10 * rf) else c.addBuff(ctx.g, pick.e, .{ .kind = .ms, .value = 0.30 + 0.10 * rf, .time = 2.5 + 0.5 * rf, .src = ctx.e });
            const tgt_pos = c.posOf(ctx.g, pick.e);
            if (!pick.e.eql(ctx.e)) if (ctx.g.fields.spawnTether(ctx.e, pick.e, team, self_pos, 1500.0, 0.22, 0, .magic)) |tidx| {
                ctx.g.fields.list[tidx].slot = 2;
                ctx.g.fields.list[tidx].resolve_pull = false;
            };
            ctx.g.emit(.{ .area = .{ .p = tgt_pos, .dir = c.dirTo(self_pos, tgt_pos).angle(), .radius = 100, .a = &def.abilities[2], .src = ctx.e, .variant = @intFromBool(pick.enemy) } });
        },
        3 => {
            const tgt = pickTarget(ctx.g, ctx.e, team, self_pos, ctx.cursor, 900.0, 250.0, false).e;
            for (&ctx.g.fields.list) |*f| if (f.kind == .ground_zone and f.tag == K.r_tag and f.target.eql(tgt)) {
                f.* = .{};
            };
            if (c.spawnZone(ctx.g, ctx.e, c.posOf(ctx.g, tgt), 155, K.r_dur, .{ .slot = 3, .tag = K.r_tag })) |f| {
                f.target = tgt;
                f.hp_ticks = rank;
            }
        },
        else => {},
    }
}
fn attachBomb(g: *c.Game, e: c.Entity, idx: usize, f: *c.field.Field) void {
    const pick = c.nearestEnemy(g, e, f.p, K.q_arad);
    if (pick.isNone()) return;
    f.target = pick;
    f.p = c.posOf(g, pick);
    for (&g.fields.list, 0..) |*o, oi| {
        if (oi == idx or o.kind != .ground_zone or !o.owner.eql(e) or o.tag != K.q_tag or o.arm_t > 0) continue;
        if ((!f.target.isNone() and o.target.eql(f.target)) or o.p.dist(f.p) <= K.q_drad) {
            detonateBomb(g, e, o.p, o.dmg, 1.1 + 0.1 * @as(f32, @floatFromInt(@max(1, o.hp_ticks) - 1)));
            o.* = .{};
        }
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    if (c.hp(g, e)) |hp| {
        if (hp.last_hit > g.time - c.dt * 2.0) tagCombat(h) else {
            const d = c.dyn(h);
            const cur = @as(u16, d.u[0]) | (@as(u16, d.u[1]) << 8);
            if (cur > 0) d.u[0..2].* = .{ @truncate(cur - 1), @truncate((cur - 1) >> 8) };
        }
    }
    for (&g.fields.list, 0..) |*f, idx| {
        if (f.kind != .ground_zone or !f.owner.eql(e)) continue;
        if (f.tag == K.q_tag) {
            if (f.arm_t > 0) {
                if (c.tickWindow(&f.arm_t)) {
                    f.no_vfx = false;
                    f.left = K.q_del;
                    f.dur = K.q_del;
                    f.charge_dur = K.q_del;
                    attachBomb(g, e, idx, f);
                }
                continue;
            }
            if (!f.target.isNone() and g.aliveUnit(f.target) != null) {
                f.p = c.posOf(g, f.target);
            } else {
                f.target = .none;
                attachBomb(g, e, idx, f);
            }
            if (f.left <= c.dt * 1.5) {
                detonateBomb(g, e, f.p, f.dmg, 0);
                f.* = .{};
            }
        } else if (f.tag == K.r_tag) {
            if (c.unit(g, f.target)) |tu| if (c.hp(g, f.target)) |thp| {
                if (!tu.alive or thp.hp <= 0) beginChronoshiftRevive(g, f, true) else f.p = c.posOf(g, f.target);
            };
        } else if (f.tag == K.rev_tag) {
            f.p = c.posOf(g, f.target);
            if (f.left <= c.dt * 1.5) {
                if (c.unit(g, f.target)) |tu| tu.alive = true;
                if (c.hp(g, f.target)) |thp| {
                    const target_hp = thp.max * (0.30 + 0.20 * @as(f32, @floatFromInt(@max(1, f.hp_ticks) - 1)));
                    if (thp.hp < target_hp) {
                        const healed = target_hp - thp.hp;
                        thp.hp = target_hp;
                        h.healing_done += healed;
                        g.emit(.{ .heal = .{ .p = f.p, .amount = healed } });
                    }
                    thp.last_hit = -100;
                }
                g.emit(.{ .area = .{ .p = f.p, .dir = 0, .radius = 180, .a = &def.abilities[3], .src = e, .variant = 0 } });
                f.* = .{};
            }
        }
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    switch (ctx.slot) {
        3 => {
            const team = c.teamOf(ctx.g, ctx.e);
            var low: c.Entity = .none;
            var low_frac: f32 = 0.35;
            var q = ctx.g.w.query(&.{ .hero, .unit, .pos, .health });
            while (q.next()) |r| {
                const u = r.get(.unit);
                if (!u.alive or u.team != team or r.get(.pos).p.dist(ctx.p) > 900.0 + u.radius) continue;
                const frac = r.get(.health).hp / @max(1.0, r.get(.health).max);
                if (frac < low_frac) {
                    low_frac = frac;
                    low = r.e;
                }
            }
            if (!low.isNone()) return ctx.cast(c.posOf(ctx.g, low));
        },
        0 => return c.aiLead(ctx, 550.0, 0.15),
        1 => if (ctx.dist <= 650.0 and (ctx.h.cd[0] > 0.5 or ctx.h.cd[2] > 0.5)) return ctx.cast(ctx.p),
        2 => if (ctx.dist <= 550.0) return ctx.cast(ctx.tp) else if (ctx.dist <= 750.0 or my_hp.hp < my_hp.max * 0.5) return ctx.cast(ctx.p),
        else => {},
    }
    return false;
}

const t = c.std.testing;
fn rigZil(with_foe: bool) !c.Rig {
    var r = try c.Rig.init(.zilean);
    if (with_foe) {
        r.maxFoe();
        r.foeAt(6700, 7000);
    }
    r.run(0.05);
    r.fullMp();
    return r;
}
fn goZil(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}
test "zilean passive out-of-combat MS and Q double-bomb stun + W cooldown reduction" {
    var r = try rigZil(true);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    const foe_hp = c.hp(r.g, r.foe).?;
    foe_hp.hp = c.st(r.g, r.foe).?.hp;
    foe_hp.max = foe_hp.hp;
    const ms_ooc = c.st(r.g, r.me).?.ms;
    try t.expect(ms_ooc >= 364.0);
    r.attack(r.foe);
    r.run(0.8);
    r.stop();
    const ms_combat = c.st(r.g, r.me).?.ms;
    try t.expect(ms_combat < ms_ooc - 25.0);
    r.run(5.2);
    try t.expect(c.st(r.g, r.me).?.ms > ms_combat + 25.0);
    const hp_before = foe_hp.hp;
    goZil(&r, 0, .{ .x = 6700, .y = 7000 }, 0.5);
    try t.expect(h.cd[0] > 4.5 and r.hasFx(.telegraph_ring));
    const q_cd0 = h.cd[0];
    goZil(&r, 1, .{ .x = 6400, .y = 7000 }, 0.2);
    try t.expect(h.cd[0] < q_cd0 - 0.8);
    r.run(3.1);
    try t.expect(foe_hp.hp < hp_before);
}
test "zilean E speed boost/slow and R chronoshift resurrection" {
    var r = try rigZil(true);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    const ms0 = c.st(r.g, r.me).?.ms;
    goZil(&r, 2, .{ .x = 6400, .y = 7000 }, 0.3);
    try t.expect(c.st(r.g, r.me).?.ms > ms0 * 1.5);
    const e_cd0 = h.cd[2];
    goZil(&r, 1, .{ .x = 6400, .y = 7000 }, 0.15);
    try t.expect(h.cd[2] < e_cd0 - 9.0);
    r.run(4.0);
    goZil(&r, 2, .{ .x = 6700, .y = 7000 }, 0.25);
    try t.expect(r.hasBuff(r.foe, .slow));
    goZil(&r, 3, .{ .x = 6400, .y = 7000 }, 0.35);
    r.g.hit(.{ .src = r.foe, .dst = r.me, .amount = 9999, .dtype = .true_damage });
    r.run(0.1);
    try t.expect(c.unit(r.g, r.me).?.alive and r.hasBuff(r.me, .stasis));
    r.run(2.1);
    try t.expect(c.unit(r.g, r.me).?.alive and !r.hasBuff(r.me, .stasis) and c.hp(r.g, r.me).?.hp >= c.hp(r.g, r.me).?.max * 0.68);
}
test "zilean Q double-bomb splash hits static creep dummies and stuns" {
    var r = try rigZil(false);
    defer r.deinit();
    const dummy = r.g.w.spawnWith(.{ .pos = c.comp.Position{ .p = .{ .x = 6650, .y = 7000 }, .prev = .{ .x = 6650, .y = 7000 } }, .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35.7 }, .health = c.comp.Health{ .hp = 2000, .max = 2000 }, .stats = c.data.Stats{ .hp = 2000 }, .buffs = c.comp.Buffs{} });
    r.tick();
    goZil(&r, 0, .{ .x = 6650, .y = 7000 }, 0.72);
    goZil(&r, 1, .{ .x = 6400, .y = 7000 }, 0.12);
    goZil(&r, 0, .{ .x = 6650, .y = 7000 }, 0.75);
    try t.expect(r.hasBuff(dummy, .stun) and r.foeHp(dummy) < 2000.0);
}
