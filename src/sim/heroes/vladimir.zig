const c = @import("common.zig");

const K = .{ .tag_r = @as(u8, 1), .buff_r = @as(f32, 37.0), .q_r = @as(f32, 600), .w_rad = @as(f32, 350), .w_dur = @as(f32, 2.0), .e_rad = @as(f32, 600), .r_rad = @as(f32, 375), .r_dur = @as(f32, 4.0) };

pub const def: c.data.HeroDef = .{
    .name = "弗拉基米尔",
    .title = "猩红收割者",
    .role = "法师",
    .lore = "操纵鲜血与生命契约的猩红法师，法强与生命值相互转化并借血池与瘟疫主宰团战。",
    .passive = .{ "血色契约", "额外生命值转化为3.3%法术强度，法术强度转化为160%额外生命值。" },
    .base = .{ .hp = 607, .mp = 0, .hp_regen = 1.4, .mp_regen = 0, .ad = 55, .armor = 27, .mr = 30, .attack_speed = 0.658, .ms = 330, .range = 450 },
    .per = .{ .hp = 110, .mp = 0, .hp_regen = 0.12, .mp_regen = 0, .ad = 3.0, .armor = 4.5, .mr = 1.3, .as_pct = 0.02 },
    .projectile_speed = 1600,
    .visual_base = .aatrox,
    .resource = .none,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .ionian_boots, .riftmaker, .liandrys, .rabadons, .zhonyas, .spirit_visage },
    .abilities = .{
        .{ .name = "吸血", .desc = "吸取目标生命造成魔法伤害并回复自身生命；叠满两层触发血红脉冲大幅强化伤害与治疗。", .kind = .special, .style = .bolt_magic, .cd = 9.0, .cd_per = 1.1, .mana = 0, .dmg = 80, .dmg_per = 20, .ap = 0.60, .dtype = .magic, .range = K.q_r, .windup = 0.25, .recover = 0.1 },
        .{ .name = "血池", .desc = "消耗15%当前生命化为血池2秒，期间不可选中并减速且持续伤害周围敌人。", .kind = .special, .style = .buff_haste, .cd = 28, .cd_per = 3, .mana = 0, .dmg = 20, .dmg_per = 13.75, .dtype = .magic, .radius = K.w_rad, .windup = 0, .recover = 0, .cc = .slow, .cc_amt = 0.40, .cc_dur = 0.6 },
        .{ .name = "血之潮汐", .desc = "消耗最大生命值蓄力释放鲜血波浪，蓄力越久伤害越高并减速敌人。", .kind = .special, .style = .zone_magic, .cd = 13, .cd_per = 2, .mana = 0, .dmg = 30, .dmg_per = 15, .ap = 0.35, .dtype = .magic, .range = K.e_rad, .radius = K.e_rad, .windup = 0, .recover = 0 },
        .{ .name = "血之瘟疫", .desc = "感染区域内敌人使其受到伤害提高10%，4秒后引爆造成魔法伤害并治疗弗拉基米尔。", .kind = .special, .style = .ult_burst, .cd = 120, .cd_per = 0, .mana = 0, .dmg = 150, .dmg_per = 100, .ap = 0.70, .dtype = .magic, .range = 625, .radius = K.r_rad, .windup = 0.2, .recover = 0.1 },
    },
};

fn bonusHp(h: *const c.comp.Hero, hp_val: f32) f32 {
    return @max(0.0, hp_val - (def.base.hp + def.per.hp * @as(f32, @floatFromInt(h.level -| 1))));
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const base_ap = @max(0.0, s.ap);
    s.ap += bonusHp(h, s.hp) * 0.033;
    s.hp += base_ap * 1.60;
}
pub fn untargetable(h: *const c.comp.Hero) bool {
    return h.spell.alt_cd[1] > 0;
}
pub fn ghost(h: *const c.comp.Hero) bool {
    return h.spell.alt_cd[1] > 0;
}
pub fn castVariant(h: *const c.comp.Hero, slot: u8) u8 {
    return @intFromBool(slot == 0 and h.kit.dyn.u[0] >= 2);
}
fn updateEFx(g: *c.Game, team: u8, pos: ?c.Vec2) void {
    var fq = g.w.query(&.{ .fx, .pos });
    while (fq.next()) |fr| {
        if (fr.get(.fx).kind != .telegraph_ring or fr.get(.fx).radius != K.e_rad or fr.get(.fx).team != team) continue;
        if (pos) |p| {
            fr.get(.pos).p = p;
            fr.get(.pos).prev = p;
        } else g.w.kill(fr.e);
    }
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    if (h.spell.alt_cd[1] > 0 or (h.kit.dyn.channel.active and h.kit.dyn.channel.slot == 2 and (slot == 0 or slot == 3))) return false;
    return slot != 0 or !c.nearestEnemy(g, e, c.posOf(g, e), K.q_r).isNone();
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    if (slot == 2 and h.kit.dyn.channel.active and h.kit.dyn.channel.slot == 2) {
        releaseE(g, e, h);
        return true;
    }
    return false;
}
pub fn onChannelEnd(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2, _: c.Entity) void {
    if (slot == 2) releaseE(g, e, h);
}
fn isPlagued(g: *const c.Game, owner: c.Entity, dst: c.Entity) bool {
    for (g.fields.list) |f| if (f.kind == .ground_zone and f.tag == K.tag_r and f.left > 0 and f.owner.eql(owner) and f.target.eql(dst)) return true;
    return false;
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, _: *c.comp.Hero, _: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    if (!flags.proc and dealt > 0 and isPlagued(g, src, dst)) g.hit(.{ .src = src, .dst = dst, .amount = dealt * 0.10, .dtype = .true_damage, .flags = .{ .proc = true } });
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const my_pos = c.posOf(g, e);
    if (d.u[0] >= 2 and h.spell.alt_cd[0] <= 0) d.u[0] = 0;
    c.tickDown(&d.f[2], c.dt);
    if (c.tickWindow(&d.f[4])) d.f[2] = 0.40;
    if (c.tickWindow(&d.f[5])) d.f[6] = 0.28;
    c.tickDown(&d.f[6], c.dt);
    if (h.cast.slot == 3) {
        if (d.f[3] <= 0) {
            d.f[3] = 1.0;
            g.fx(g.nav.snap(clampCastPos(my_pos, h.cast.at, 625)), .{ .kind = .telegraph_ring, .dur = @max(h.cast.t, c.dt), .radius = K.r_rad, .team = c.teamOf(g, e), .color = c.style.vfx_pal.blood });
        }
    } else if (d.f[3] > 0) d.f[3] = 0;
    if (h.spell.alt_cd[1] > 0) {
        d.u[3] = if (h.spell.alt_cd[1] > K.w_dur - 0.12) 1 else 2;
        if (h.spell.alt_cd[2] <= 0 and d.u[2] < 4) {
            d.u[2] += 1;
            h.spell.alt_cd[2] = 0.5;
            if (c.unit(g, e)) |u| if (c.st(g, e)) |st| {
                const dmg = 20.0 + 13.75 * @as(f32, @floatFromInt(@max(@as(u8, 1), d.u[1]) - 1)) + 0.0375 * bonusHp(h, st.hp);
                const cnt = c.strikeList(g, e, c.effect.queryCircle(g, e, u.team, my_pos, K.w_rad, .{}), &def.abilities[1], dmg, .{ .kind = .slow, .dur = 0.6, .amt = 0.40 });
                if (cnt > 0) _ = c.healUnit(g, e, e, dmg * 0.30 * @as(f32, @floatFromInt(cnt)));
            };
        }
    } else if (d.u[1] != 0) {
        d.u[1..4].* = .{ 0, 0, 0 };
        g.fields.clearSlot(g, e, 1);
        g.emit(.{ .area = .{ .p = my_pos, .dir = 0, .radius = K.w_rad * 0.5, .a = &def.abilities[1], .src = e, .variant = 1 } });
    }
    if (d.channel.active and d.channel.slot == 2) {
        d.f[1] = c.std.math.clamp(1.0 - d.channel.t, 0.01, 1.0);
        updateEFx(g, c.teamOf(g, e), my_pos);
        if (c.hp(g, e)) |hp| hp.hp = @max(1.0, hp.hp - hp.max * 0.06 * c.dt);
    }
    var healed_hero = false;
    var min_r_flight: f32 = 99.0;
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or f.tag != K.tag_r or !f.owner.eql(e) or f.left <= 0 or f.left > c.dt + 1e-4) continue;
        if (g.aliveUnit(f.target) != null) {
            const tp = c.posOf(g, f.target);
            g.hit(.{ .src = e, .dst = f.target, .amount = f.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = def.abilities[3].style });
            var hm: f32 = 0.4;
            if (f.hp_ticks > 0) {
                hm = if (healed_hero) 0.5 else 1.0;
                healed_hero = true;
            }
            _ = c.healUnit(g, e, e, f.dmg * hm);
            g.emit(.{ .area = .{ .p = tp, .dir = 0, .radius = 150, .a = &def.abilities[3], .src = e, .variant = 1 } });
            _ = c.spawnHoming(g, e, e, &def.abilities[3], 0, .{ .start = tp, .speed = 1850, .dtype = .magic, .flags = .{}, .color = c.style.vfx_pal.blood, .size = 34, .blockable = false, .reflectable = false, .no_collide = true, .curve = 45, .vfx_slot = 3 });
            const flight_t = @max(c.dt, tp.dist(my_pos) / 1850.0);
            if (flight_t < min_r_flight) min_r_flight = flight_t;
        }
        f.* = .{};
    }
    if (min_r_flight < 90.0) d.f[4] = min_r_flight;
}
fn releaseE(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const charge = if (d.channel.dur > 0) c.std.math.clamp(1.0 - d.channel.t / d.channel.dur, 0.0, 1.0) else 1.0;
    d.channel = .{};
    d.f[1] = 0;
    updateEFx(g, c.teamOf(g, e), null);
    const rank = @max(1, h.rank[2]);
    const st = c.st(g, e).?.*;
    h.cd[2] = def.abilities[2].cooldown(rank, st);
    h.cd_max[2] = h.cd[2];
    const rank_i: f32 = @floatFromInt(rank - 1);
    const dmg = (30.0 + 15.0 * rank_i) * (1.0 + charge) + st.hp * (0.015 + 0.045 * charge) + st.ap * (0.35 + 0.45 * charge);
    const pos = c.posOf(g, e);
    const ev_var: u8 = @intFromBool(charge >= 0.5);
    _ = c.circleHit(g, e, pos, K.e_rad, &def.abilities[2], dmg, .{ .kind = if (charge >= 0.5) .slow else .none, .dur = if (charge >= 0.5) 1.0 else 0.0, .amt = 0.40 + 0.05 * rank_i }, .{});
    g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = K.e_rad, .a = &def.abilities[2], .src = e, .variant = ev_var } });
    for (0..12) |bi| {
        const dir_v = c.Vec2.fromAngle(@as(f32, @floatFromInt(bi)) / 12.0 * c.std.math.tau);
        _ = c.spawnLinear(g, e, pos, &def.abilities[2], 0, .{ .start = pos.add(dir_v.mul(45)), .dir = dir_v, .speed = 2100, .range = K.e_rad - 45, .width = 45, .dtype = .magic, .flags = .{}, .pierce = true, .color = c.style.vfx_pal.blood, .size = 42, .blockable = false, .reflectable = false, .no_collide = true, .vfx_slot = 2, .vfx_variant = ev_var });
    }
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
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    switch (ctx.slot) {
        0 => {
            const tgt = findTargetNearCursor(g, e, ctx.cursor, K.q_r);
            if (tgt.isNone()) return;
            const rush = d.u[0] >= 2;
            const variant: u8 = @intFromBool(rush);
            g.hit(.{ .src = e, .dst = tgt, .amount = if (rush) ctx.dmg * 1.85 else ctx.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style, .variant = variant });
            var heal = c.manaLinear(ctx.spell.rank, 20.0, 5.0) + 0.35 * ctx.stats.ap;
            if (rush) {
                d.u[0] = 0;
                h.spell.alt_cd[0] = 0;
                if (c.hp(g, e)) |hp| {
                    var bh = c.effect.levelLerp(h.level, 30, 200) + @max(0.0, hp.max - hp.hp) * (0.05 + 0.04 * (ctx.stats.ap / 100.0));
                    if (c.unit(g, tgt)) |tu| if (tu.kind != .hero) {
                        bh *= 0.35;
                    };
                    heal += bh;
                }
            } else {
                d.u[0] += 1;
                if (d.u[0] >= 2) {
                    h.spell.alt_cd[0] = 2.5;
                    c.addMs(g, e, 0.10, 2.5, false);
                }
            }
            _ = c.healUnit(g, e, e, heal);
            const tgt_pos = c.posOf(g, tgt);
            g.emit(.{ .area = .{ .p = tgt_pos, .dir = tgt_pos.sub(pos).angle(), .radius = if (rush) 115 else 85, .a = ctx.spell.def, .src = e, .variant = variant } });
            const spd: f32 = if (rush) 1250 else 1100;
            d.f[5] = @max(c.dt, tgt_pos.dist(pos) / spd);
            for ([_]f32{ -115, 25, 115 }) |cv| _ = c.spawnHoming(g, e, e, ctx.spell.def, 0, .{ .start = tgt_pos, .speed = spd, .dtype = .magic, .flags = .{}, .color = c.style.vfx_pal.blood, .size = if (rush) 36 else 28, .blockable = false, .reflectable = false, .no_collide = true, .curve = cv, .vfx_slot = 0, .vfx_variant = variant });
        },
        1 => {
            if (c.hp(g, e)) |hp| hp.hp = @max(1.0, hp.hp - hp.hp * 0.15);
            h.spell.alt_cd[1..3].* = .{ K.w_dur, 0 };
            d.u[1..4].* = .{ ctx.spell.rank, 0, 1 };
            g.fields.clearSlot(g, e, 1);
            _ = c.spawnZone(g, e, pos, K.w_rad, K.w_dur, .{ .slot = 1, .follow_owner = true });
            g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = K.w_rad, .a = ctx.spell.def, .src = e, .variant = 0 } });
            c.addMs(g, e, 0.30, 1.0, true);
        },
        2 => {
            if (c.hp(g, e)) |hp| hp.hp = @max(1.0, hp.hp - hp.max * 0.02);
            c.startChannel(h, 2, 1.0, ctx.cursor, .none, true);
            h.cd[2] = 0;
            d.f[1] = 0.01;
            g.fx(pos, .{ .kind = .telegraph_ring, .dur = 1.0, .radius = K.e_rad, .team = c.teamOf(g, e), .color = c.style.vfx_pal.blood });
        },
        3 => {
            const center = g.nav.snap(clampCastPos(pos, ctx.cursor, 625));
            for (c.effect.queryCircle(g, e, c.teamOf(g, e), center, K.r_rad, .{}).slice()) |dst| {
                if (c.spawnZone(g, e, c.posOf(g, dst), K.r_rad, K.r_dur + c.dt, .{ .dmg = ctx.dmg, .slot = 3, .tag = K.tag_r, .no_vfx = true })) |f| {
                    f.target = dst;
                    f.hp_ticks = if (c.unit(g, dst)) |tu| @intFromBool(tu.kind == .hero) else 0;
                }
                c.addBuff(g, dst, .{ .kind = .stats, .value = K.buff_r, .time = K.r_dur, .dur = K.r_dur, .src = e });
            }
            g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = K.r_rad, .a = ctx.spell.def, .src = e, .variant = 0 } });
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const h = ctx.h;
    if (h.spell.alt_cd[1] > 0) return false;
    if (ctx.slot == 1) return c.aiLowHp(ctx, K.w_rad, 0.45);
    if (ctx.slot == 2) {
        if (h.kit.dyn.channel.active and h.kit.dyn.channel.slot == 2) return if (h.kit.dyn.channel.t <= 0.35) c.aiSelf(ctx, K.e_rad * 0.92) else false;
        return c.aiSelf(ctx, K.e_rad * 0.85);
    }
    return c.standardAiCombo(ctx);
}

const exp = c.std.testing.expect;
fn hasWField(r: *const c.Rig) bool {
    for (r.g.fields.list) |f| if (f.kind == .ground_zone and f.slot == 1 and f.owner.eql(r.me) and f.left > 0) return true;
    return false;
}
fn go(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}

test "vladimir kit" {
    var r = try c.Rig.init(.vladimir);
    defer r.deinit();
    r.maxFoe();
    const h = c.hero(r.g, r.me).?;
    const st0 = c.st(r.g, r.me).?.*;
    r.foeAt(6600, 7000);
    const hp_w = r.foeHp(r.foe);
    go(&r, 1, r.myPos(), 0.5);
    try exp(untargetable(h) and r.foeHp(r.foe) < hp_w and hasWField(&r));
    r.run(1.7);
    try exp(!untargetable(h) and !hasWField(&r));
    const hp_e = r.foeHp(r.foe);
    go(&r, 2, r.foePos(), 0.6);
    try exp(r.hasFx(.telegraph_ring));
    go(&r, 2, r.foePos(), 0.4);
    try exp(r.foeHp(r.foe) < hp_e);
    const hp_r = r.foeHp(r.foe);
    go(&r, 3, r.foePos(), 0.1);
    try exp(r.hasFx(.telegraph_ring));
    r.run(0.3);
    try exp(isPlagued(r.g, r.me, r.foe) and for (c.buf(r.g, r.foe).?.list) |bx| {
        if (bx.kind == .stats and bx.src.eql(r.me) and bx.value == K.buff_r) break true;
    } else false);
    r.run(4.1);
    try exp(r.foeHp(r.foe) < hp_r - 100.0);
    r.g.giveGold(r.me, 5000, null);
    r.g.command(r.me, .{ .buy = .rabadons });
    r.g.command(r.me, .{ .buy = .ruby_crystal });
    r.tick();
    const st1 = c.st(r.g, r.me).?.*;
    try exp(st1.hp > st0.hp + 150.0 + 130.0 * 1.5 and st1.ap > st0.ap + 130.0);
    c.hp(r.g, r.foe).?.hp = c.hp(r.g, r.foe).?.max;
    r.foeAt(6750, 7000);
    const php = c.hp(r.g, r.me).?;
    php.hp = php.max * 0.5;
    const fhp0 = r.foeHp(r.foe);
    for ([_]u8{ 1, 2, 0 }) |want_u| {
        h.cd[0] = 0;
        const hp_b = php.hp;
        go(&r, 0, r.foePos(), 0.4);
        try exp(h.kit.dyn.u[0] == want_u and (want_u != 1 or r.foeHp(r.foe) < fhp0) and (want_u != 0 or php.hp > hp_b));
    }
}
