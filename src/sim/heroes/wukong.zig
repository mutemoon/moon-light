const c = @import("common.zig");

const K = .{ .p_rng = @as(f32, 125), .w_tag = @as(u8, 1), .e_tag = @as(u8, 2), .e_spd = @as(f32, 1550), .r_rad = @as(f32, 325) };

pub const def: c.data.HeroDef = .{
    .name = "悟空",
    .title = "齐天大圣",
    .role = "近战 · 战士",
    .lore = "金箍镇海，筋斗穿云；千变万化间真假难辨。",
    .passive = .{ "旗开得胜", "攻击获得 +125 射程、4-10% 目标当前生命物理伤，并可叠加削减 10-25% 护甲（3 秒）" },
    .base = .{ .hp = 610, .mp = 0, .hp_regen = 1.6, .mp_regen = 0, .ad = 68, .armor = 34, .mr = 32, .attack_speed = 0.71, .ms = 345, .range = 175 },
    .per = .{ .hp = 100, .mp = 0, .hp_regen = 0.14, .mp_regen = 0, .ad = 4.5, .armor = 4.5, .mr = 2.0, .as_pct = 0.03 },
    .projectile_speed = 0,
    .visual_base = .sett,
    .resource = .none,
    .abilities = .{
        .{ .style = .arc_slash, .windup = 0, .recover = 0, .name = "粉碎打击", .desc = "重置普攻，下次攻击造成额外物理伤害并削减目标 20-30%（+5%/100 攻击）护甲 3 秒", .kind = .special, .cd = 9, .cd_per = 1, .mana = 0, .dmg = 60, .dmg_per = 25, .ad = 0.9, .range = 300, .radius = 300 },
        .{ .style = .buff_haste, .windup = 0, .recover = 0.08, .name = "金蝉脱壳", .desc = "隐身并向目标方向跳跃 100-350 码（可穿墙），原地留下攻击敌人的分身（持续 2 秒）", .kind = .special, .cd = 20, .cd_per = 2, .mana = 0, .range = 350, .radius = 350, .speed = 1600 },
        .{ .style = .dash_strike, .windup = 0, .recover = 0.08, .name = "腾云突击", .desc = "突进至目标（含小兵/眼位/友军），对至多 4 名敌人造成伤害并获 40-60% 攻速 4 秒", .kind = .special, .cd = 8, .cd_per = 1, .mana = 0, .dmg = 75, .dmg_per = 40, .ad = 0.6, .range = 650, .radius = 260, .speed = K.e_spd, .buff_dur = 4.0 },
        .{ .style = .ult_control, .windup = 0, .recover = 0, .name = "旋风", .desc = "伸展金箍棒旋转 2 秒（8 秒内可再施放一次），击飞周围敌人 0.75 秒并随命中叠至多 50% 移速", .kind = .special, .cd = 120, .cd_per = 20, .mana = 0, .dmg = 20, .dmg_per = 15, .ad = 0.12, .radius = K.r_rad, .cc = .knockup, .cc_amt = 1, .cc_dur = 0.75 },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .boots, .trinity_force, .steelcaps, .black_cleaver, .sundered_sky, .deaths_dance, .steraks_gage },
};

fn scaleRank(rank: u8, base: f32, dmg_step: f32, ad_base: f32, ad_step: f32, st: c.data.Stats) f32 {
    const r: f32 = @floatFromInt(@max(1, rank) - 1);
    return base + dmg_step * r + (ad_base + ad_step * r) * st.ad;
}
fn findShred(b: *c.comp.Buffs, src: c.Entity, min_v: f32, max_v: f32) ?*c.comp.Buff {
    for (&b.list) |*x| if (x.kind == .stats and x.src.eql(src) and x.value >= min_v and x.value <= max_v) return x;
    return null;
}
fn setArmorShredBuff(b: *c.comp.Buffs, dst_st: *c.data.Stats, src: c.Entity, existing: ?*c.comp.Buff, tag_val: f32, pct: f32) void {
    const base_armor = if (existing) |x| @max(0.0, dst_st.armor - x.stats.armor) else dst_st.armor;
    const delta = -(base_armor * pct);
    if (existing) |x| {
        x.value = tag_val;
        x.time = 3.0;
        x.stats.armor = delta;
    } else b.add(.{ .kind = .stats, .value = tag_val, .time = 3.0, .stats = .{ .armor = delta }, .src = src });
    dst_st.armor = @max(0.0, base_armor + delta);
}
fn applyPassiveOnTarget(g: *c.Game, src: c.Entity, dst: c.Entity, level: u8, dmg_scale: f32) void {
    if ((g.aliveUnit(dst) orelse return).kind.structure()) return;
    if (c.hp(g, dst)) |thp| {
        const extra = thp.hp * c.effect.levelLerp(level, 0.04, 0.10) * dmg_scale;
        if (extra > 0) g.hit(.{ .src = src, .dst = dst, .amount = extra, .dtype = .physical, .flags = .{ .basic = true, .proc = true } });
    }
    const b = c.buf(g, dst) orelse return;
    const dst_st = c.st(g, dst) orelse return;
    const base_pct = 0.10 + 0.05 * @as(f32, @floatFromInt(@min(3, (level -| 1) / 5)));
    const found = findShred(b, src, 1.0, 3.0);
    const stacks = if (found) |x| @min(3.0, x.value + 1.0) else 1.0;
    setArmorShredBuff(b, dst_st, src, found, stacks, @min(@min(0.45, base_pct + 0.10), base_pct + 0.05 * (stacks - 1.0)));
}
fn clearStealth(g: *c.Game, e: c.Entity) void {
    if (c.buf(g, e)) |b| b.remove(.stealth);
    if (c.unit(g, e)) |u| u.stealth = .none;
}
fn dashEnded(g: *c.Game, e: c.Entity) bool {
    const m = c.mov(g, e);
    return m == null or m.?.dash_t <= 0;
}
pub fn extraRange(_: *const c.comp.Hero) f32 {
    return K.p_rng;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[1] > 0 and d.u[1] > 0) s.ms *= 1.0 + 0.05 * @as(f32, @floatFromInt(@min(@as(u8, 10), d.u[1])));
}
pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[0] > 0;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    const d = c.dyn(h);
    var mod: c.kit_api.BasicAttackMod = .{};
    if (d.f[0] > 0) {
        mod.bonus = scaleRank(d.u[0], 60.0, 25.0, 0.9, 0.1, c.statsOf(g, e));
        mod.hit_style = .arc_slash;
    }
    if (c.unit(g, target)) |tu| if (!tu.kind.structure()) if (c.hp(g, target)) |thp| {
        mod.extra_phys = thp.hp * c.effect.levelLerp(h.level, 0.04, 0.10);
    };
    return mod;
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    const d = c.dyn(h);
    clearStealth(g, e);
    if (c.unit(g, target)) |tu| if (!tu.kind.structure()) {
        applyPassiveOnTarget(g, e, target, h.level, 0);
        if (d.f[0] > 0) if (c.buf(g, target)) |b| if (c.st(g, target)) |dst_st| {
            const pct = @min(0.65, 0.20 + 0.025 * @as(f32, @floatFromInt(@max(1, d.u[0]) - 1)) + 0.05 * (c.st(g, e).?.ad / 100.0));
            setArmorShredBuff(b, dst_st, e, findShred(b, e, 10.0, 10.0), 10.0, pct);
        };
    };
    if (d.f[0] > 0) if (c.pos(g, target)) |tpos| g.emit(.{ .area = .{ .p = tpos.p, .dir = c.dirTo(c.posOf(g, e), tpos.p).angle(), .radius = 160, .a = &def.abilities[0], .src = e } });
    d.f[0] = 0;
}
pub fn onAbilityCast(g: *c.Game, e: c.Entity, _: *c.comp.Hero, slot: u8) void {
    if (slot != 1) clearStealth(g, e);
}
pub fn canCast(_: *c.Game, _: c.Entity, h: *const c.comp.Hero, _: u8, _: ?c.Vec2) bool {
    return c.dynConst(h).f[1] <= 0;
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    const d = c.dyn(h);
    if (slot != 3 or !d.recast.active() or d.f[1] > 0 or h.cd[3] > 0 or h.cast_lock > 0 or h.rank[3] == 0) return false;
    if (c.buf(g, e)) |b| if (c.effect.blocksCast(b)) return false;
    _ = d.recast.advance(0);
    h.cd[3] = def.abilities[3].cooldown(@max(1, h.rank[3]), c.st(g, e).?.*);
    h.cd_max[3] = @max(1.0, h.cd[3]);
    const pos = c.pos(g, e) orelse return false;
    g.emit(.{ .cast = .{ .src = e, .slot = 3, .p = pos.p, .dir = pos.face, .a = &def.abilities[3] } });
    startCyclone(g, e, h);
    return true;
}
fn findETarget(g: *c.Game, e: c.Entity, team: u8, from: c.Vec2, cursor: c.Vec2, range: f32) struct { dst: c.Entity, point: c.Vec2 } {
    var enemy_e: c.Entity = .none;
    var enemy_d: f32 = 300;
    var ally_e: c.Entity = .none;
    var ally_d: f32 = 260;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        const tp = r.get(.pos).p;
        if (tu.kind.structure() or tp.dist(from) - tu.radius > range) continue;
        const cd = tp.dist(cursor);
        if (g.aimable(r.e, team) and !c.kits.realmIsolated(g, e, r.e) and cd < enemy_d) {
            enemy_d = cd;
            enemy_e = r.e;
        } else if (tu.alive and tu.team == team and !r.e.eql(e) and cd < ally_d) {
            ally_d = cd;
            ally_e = r.e;
        }
    }
    if (!enemy_e.isNone()) return .{ .dst = enemy_e, .point = c.posOf(g, enemy_e) };
    if (!ally_e.isNone()) return .{ .dst = ally_e, .point = c.posOf(g, ally_e) };
    var ward_best: ?c.Vec2 = null;
    var ward_d: f32 = 260;
    for (g.wards.list) |w| if (w.active and w.p.dist(from) <= range and w.p.dist(cursor) < ward_d) {
        ward_d = w.p.dist(cursor);
        ward_best = w.p;
    };
    if (ward_best) |wp| return .{ .dst = .none, .point = wp };
    const delta = cursor.sub(from);
    return .{ .dst = .none, .point = from.add(delta.norm().mul(@min(delta.len(), range))) };
}
fn deliverEImpact(g: *c.Game, e: c.Entity, h: *c.comp.Hero, rank: u8, primary: c.Entity) void {
    const u = c.unit(g, e) orelse return;
    const p = c.posOf(g, e);
    const dmg = scaleRank(rank, 75.0, 40.0, 0.6, 0.1, c.statsOf(g, e));
    var hit_count: u8 = 0;
    var hit_list: [4]c.Entity = @splat(.none);
    if (!primary.isNone() and g.targetable(primary, u.team) and !c.kits.realmIsolated(g, e, primary) and c.posOf(g, primary).dist(p) <= 360) {
        g.hit(.{ .src = e, .dst = primary, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .dash_strike });
        hit_list[0] = primary;
        hit_count = 1;
    }
    for (c.effect.queryCircle(g, e, u.team, p, 260, .{}).slice()) |dst| {
        if (hit_count >= 4) break;
        var dup = false;
        for (hit_list[0..hit_count]) |prev| dup = dup or prev.eql(dst);
        if (dup) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .dash_strike });
        hit_list[hit_count] = dst;
        hit_count += 1;
    }
    g.emit(.{ .area = .{ .p = p, .dir = 0, .radius = 260, .a = &c.data.hero(h.kind).abilities[2], .src = e } });
}
fn cyclonePulse(g: *c.Game, e: c.Entity, h: *c.comp.Hero, is_initial: bool) void {
    const u = c.unit(g, e) orelse return;
    const p = c.posOf(g, e);
    const a = &c.data.hero(h.kind).abilities[3];
    const dmg = scaleRank(@max(1, h.rank[3]), 20.0, 15.0, 0.12, 0.03, c.statsOf(g, e));
    const d = c.dyn(h);
    for (c.effect.queryCircle(g, e, u.team, p, a.radius, .{}).slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .ult_control });
        var seen = false;
        for (d.ent) |prev| seen = seen or prev.eql(dst);
        if (!seen) {
            var recorded = false;
            for (&d.ent) |*slot_e| if (slot_e.isNone()) {
                slot_e.* = dst;
                recorded = true;
                break;
            };
            if (is_initial or recorded) _ = c.applyCc(g, e, dst, .knockup, 0.75, 1);
        }
        if (d.u[1] < 10) d.u[1] += 1;
    }
    if (is_initial) g.emit(.{ .area = .{ .p = p, .dir = 0, .radius = a.radius, .a = a, .src = e } });
}
fn startCyclone(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    d.f[1..3].* = .{ 2.0, 0 };
    d.u[1..3].* = .{ 0, 0 };
    d.ent = @splat(.none);
    cyclonePulse(g, e, h, true);
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const rank = @max(1, ctx.spell.rank);
    const u = c.unit(g, e) orelse return;
    const pos = c.pos(g, e) orelse return;
    const b = c.buf(g, e) orelse return;
    switch (ctx.slot) {
        0 => {
            d.f[0] = 5.0;
            d.u[0] = rank;
            if (c.atk(g, e)) |at| {
                at.cd = 0;
                at.windup = 0;
            }
        },
        1 => {
            _ = c.summon.spawn(g, .{ .owner = e, .team = u.team, .kind = .clone, .p = pos.p, .hp = @max(200.0, ctx.stats.hp * 0.5), .ad = @max(1.0, ctx.stats.ad * c.manaLinear(rank, 0.20, 0.05)), .armor = ctx.stats.armor, .mr = ctx.stats.mr, .ms = 0, .range = ctx.stats.range + K.p_rng, .attack_speed = ctx.stats.attack_speed * (1.0 + ctx.stats.as_pct), .radius = u.radius, .ttl = 2.0, .leash = 2500, .tag = K.w_tag });
            d.u[4] = 1;
            d.pt[1] = pos.p;
            _ = c.dashUnit(g, e, .{ .cursor = ctx.cursor, .range = 350, .min_dist = 100, .speed = 1600, .wall_mode = .cross_if_landable, .arc_h = 0.12 });
            u.reveal = 0;
            u.stealth = .invisible;
            b.add(.{ .kind = .stealth, .value = 1, .time = c.manaLinear(rank, 1.5, 0.5) });
        },
        2 => {
            const tgt = findETarget(g, e, u.team, pos.p, ctx.cursor, 650);
            b.add(.{ .kind = .stats, .stats = .{ .as_pct = c.manaLinear(rank, 0.40, 0.05) }, .time = 4.0 });
            d.f[3] = 4.0;
            d.ent[1..3].* = .{ .none, .none };
            const main_dir = c.dirTo(pos.p, tgt.point);
            const main_perp = c.Vec2.init(-main_dir.y, main_dir.x);
            var ci: usize = 0;
            for (c.effect.queryCircle(g, e, u.team, tgt.point, 300, .{ .exclude = tgt.dst }).slice()) |sec_e| {
                if (ci >= 2) break;
                const sec_p = c.posOf(g, sec_e);
                const sd = sec_p.sub(tgt.point).dot(main_perp);
                const sgn: f32 = if (sd > 1.0) 1.0 else if (sd < -1.0) -1.0 else if (ci == 0) 1.0 else -1.0;
                const cand = pos.p.add(main_perp.mul(95.0 * sgn));
                const c_start = if (g.nav.walkable(cand)) cand else pos.p;
                const ce = c.summon.spawn(g, .{ .owner = e, .team = u.team, .kind = .clone, .p = c_start, .hp = 200, .ad = 0, .ms = @max(1.0, ctx.stats.ms), .range = 0, .attack_speed = 0.1, .radius = u.radius, .ttl = @max(c_start.dist(sec_p) / K.e_spd, c.dt) + 0.05, .leash = 2500, .untargetable = true, .tag = K.e_tag });
                if (c.dashUnit(g, ce, .{ .cursor = sec_p, .range = 750, .speed = K.e_spd, .wall_mode = .cross_if_landable, .arc_h = 0.20 })) {
                    d.ent[1 + ci] = ce;
                    ci += 1;
                }
            }
            if (c.dashUnit(g, e, .{ .cursor = tgt.point, .range = 650, .speed = K.e_spd, .wall_mode = .cross_if_landable, .arc_h = 0.20 })) {
                d.u[2..4].* = .{ 1, rank };
                d.ent[0] = tgt.dst;
                d.pt[0] = tgt.point;
            } else deliverEImpact(g, e, h, rank, tgt.dst);
        },
        3 => {
            startCyclone(g, e, h);
            const full_cd = ctx.spell.def.cooldown(rank, ctx.stats);
            d.recast.arm(full_cd, 8.0, 2);
            h.cd[3] = 0.5;
            h.cd_max[3] = @max(1.0, full_cd);
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const u = c.unit(g, e) orelse return;
    const b = c.buf(g, e) orelse return;
    c.tickDown(&d.f[0], c.dt);
    c.tickDown(&d.f[3], c.dt);
    if (b.has(.stealth)) u.stealth = .invisible else if (u.stealth == .invisible) u.stealth = .none;
    if (c.summon.findOwned(g, e, K.w_tag)) |clone_e| {
        d.pt[1] = c.posOf(g, clone_e);
        if (c.atk(g, clone_e)) |cat| if (cat.anim >= 0.99 and !cat.target.isNone()) applyPassiveOnTarget(g, e, cat.target, h.level, c.manaLinear(@max(1, h.rank[1]), 0.20, 0.05));
    } else if (d.u[4] == 1) {
        d.u[4] = 0;
        g.emit(.{ .area = .{ .p = d.pt[1], .dir = 0, .radius = 120, .a = &def.abilities[1], .src = e } });
    }
    if (d.u[2] == 1 and dashEnded(g, e)) {
        d.u[2] = 0;
        deliverEImpact(g, e, h, d.u[3], d.ent[0]);
        d.ent[0] = .none;
    }
    if (d.f[1] <= 0) for (1..3) |ci| {
        const ce = d.ent[ci];
        if (ce.isNone()) continue;
        if (g.aliveUnit(ce) == null) {
            d.ent[ci] = .none;
        } else if (dashEnded(g, ce)) {
            g.emit(.{ .area = .{ .p = c.posOf(g, ce), .dir = 0, .radius = 130, .a = &def.abilities[2], .src = e, .variant = 1 } });
            if (g.w.get(ce, .summon)) |cs| cs.ttl = @min(cs.ttl, 0.03);
            d.ent[ci] = .none;
        }
    };
    if (d.f[1] > 0) {
        if (c.atk(g, e)) |at| {
            at.windup = 0;
            at.cd = @max(at.cd, 0.1);
        }
        d.f[1] -= c.dt;
        d.f[2] += c.dt;
        if (d.f[2] >= 0.25) {
            d.f[2] -= 0.25;
            cyclonePulse(g, e, h, false);
        }
        if (d.f[1] <= 0) {
            d.f[1..3].* = .{ 0, 0 };
            d.u[1] = 0;
            d.ent = @splat(.none);
            if (c.atk(g, e)) |at| at.cd = 0;
            if (d.recast.active()) h.cd[3] = 0;
        }
    }
    if (d.recast.tick(c.dt)) |cd| {
        h.cd[3] = @max(0.0, cd - 8.0);
        h.cd_max[3] = @max(1.0, cd);
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    if (c.dynConst(ctx.h).f[1] > 0) return false;
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        2 => c.aiBand(ctx, ctx.st.range * 0.6, ctx.a.range, ctx.tp),
        0 => c.aiTarget(ctx, ctx.st.range + K.p_rng + 80),
        1 => if (ctx.dist < 380 and my_hp.hp < my_hp.max * 0.75) ctx.cast(ctx.p.add(c.dirTo(ctx.tp, ctx.p).mul(250))) else if (ctx.dist < 450 and ctx.ehp.hp < ctx.ehp.max * 0.55) ctx.cast(ctx.p.add(c.dirTo(ctx.p, ctx.tp).mul(250))) else false,
        3 => c.aiTarget(ctx, ctx.a.radius * 1.15),
        else => false,
    };
}

const exp = c.std.testing.expect;
fn resetFoe(r: *c.Rig, dx: f32) void {
    r.run(3.1);
    c.hp(r.g, r.foe).?.hp = c.hp(r.g, r.foe).?.max;
    r.foeAt(r.myPos().x + dx, r.myPos().y);
    r.run(0.05);
}
fn atkStop(r: *c.Rig, sec: f32) void {
    r.attack(r.foe);
    r.run(sec);
    r.stop();
    r.run(0.05);
}
fn go(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}

test "wukong kit" {
    var r = try c.Rig.init(.wukong);
    defer r.deinit();
    r.maxFoe();
    r.foeAt(r.myPos().x + 280, r.myPos().y);
    r.run(0.05);
    const h = c.hero(r.g, r.me).?;
    try c.std.testing.expectEqual(@as(f32, 125), extraRange(h));
    var armor0 = c.st(r.g, r.foe).?.armor;
    var hp0 = r.foeHp(r.foe);
    atkStop(&r, 0.5);
    const armor1 = c.st(r.g, r.foe).?.armor;
    try exp(r.foeHp(r.foe) < hp0 and armor1 < armor0 * 0.80);
    atkStop(&r, 1.4);
    try exp(c.st(r.g, r.foe).?.armor < armor1);
    resetFoe(&r, 200);
    const at = c.atk(r.g, r.me).?;
    at.cd = 0.8;
    r.cast(0, r.foePos());
    try exp(at.cd <= 0 and empoweredAttack(h));
    armor0 = c.st(r.g, r.foe).?.armor;
    hp0 = r.foeHp(r.foe);
    atkStop(&r, 0.4);
    try exp(!empoweredAttack(h) and r.foeHp(r.foe) < hp0 - 200 and c.st(r.g, r.foe).?.armor < armor0 * 0.60);
    resetFoe(&r, 180);
    const p0 = r.myPos();
    armor0 = c.st(r.g, r.foe).?.armor;
    hp0 = r.foeHp(r.foe);
    go(&r, 1, p0.add(.{ .x = 0, .y = -320 }), 0.15);
    try exp(c.unit(r.g, r.me).?.stealth == .invisible and !r.g.seen(r.me, 1) and r.myPos().dist(p0) > 100 and c.summon.countOwned(r.g, r.me, K.w_tag) == 1);
    r.run(1.3);
    try exp(r.foeHp(r.foe) < hp0 and c.st(r.g, r.foe).?.armor < armor0);
    r.run(1.0);
    try exp(c.summon.countOwned(r.g, r.me, K.w_tag) == 0);
    r.meAt(6400, 7000);
    h.cd = @splat(0);
    resetFoe(&r, 500);
    const tp = r.foePos();
    var minions: [4]c.Entity = undefined;
    for (0..4) |i| {
        const mp = tp.add(.{ .x = @as(f32, @floatFromInt(i)) * 40 - 60, .y = 40 });
        minions[i] = r.g.w.spawnWith(.{ .pos = c.comp.Position{ .p = mp, .prev = mp }, .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35 }, .health = c.comp.Health{ .hp = 1000, .max = 1000 }, .stats = c.data.Stats{ .hp = 1000 } });
    }
    r.run(0.05);
    const as0 = c.st(r.g, r.me).?.as_pct;
    go(&r, 2, tp, 0.5);
    try exp(r.myPos().dist(tp) < 120 and c.st(r.g, r.me).?.as_pct > as0 + 0.5);
    var damaged: u8 = @intFromBool(r.foeHp(r.foe) < c.hp(r.g, r.foe).?.max);
    for (minions) |me| damaged += @intFromBool(r.foeHp(me) < 1000);
    try exp(damaged == 4);
    const wp = r.myPos().add(.{ .x = 0, .y = 450 });
    r.g.command(r.me, .{ .place_ward = wp });
    h.cd[2] = 0;
    go(&r, 2, wp, 0.5);
    try exp(r.myPos().dist(wp) < 120);
    r.run(4.1);
    r.foeAt(r.myPos().x + 120, r.myPos().y);
    r.run(0.05);
    const ms0 = c.st(r.g, r.me).?.ms;
    hp0 = r.foeHp(r.foe);
    go(&r, 3, r.foePos(), 0.05);
    try exp(r.hasBuff(r.foe, .knockup) and r.foeHp(r.foe) < hp0 and c.st(r.g, r.me).?.ms > ms0 and !canCast(r.g, r.me, h, 0, null));
    const p1 = r.myPos();
    r.g.command(r.me, .{ .move = p1.add(.{ .x = 0, .y = 300 }) });
    r.run(0.5);
    try exp(r.myPos().y > p1.y + 50);
    r.run(1.6);
    try exp(canCast(r.g, r.me, h, 0, null) and c.dynConst(h).recast.active());
    r.run(0.5);
    go(&r, 3, r.foePos(), 0.05);
    try exp(r.hasBuff(r.foe, .knockup) and !canCast(r.g, r.me, h, 0, null) and !c.dynConst(h).recast.active() and h.cd[3] > 20.0);
    r.run(2.1);
    try exp(canCast(r.g, r.me, h, 0, null));
}
