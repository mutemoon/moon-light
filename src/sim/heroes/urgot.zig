const c = @import("common.zig");

const K = .{ .q_rad = @as(f32, 250.0), .q_slow = [5]f32{ 0.40, 0.45, 0.50, 0.55, 0.60 }, .w_mana = [5]f32{ 40.0, 30.0, 20.0, 10.0, 0.0 }, .w_drain = [5]f32{ 8.0, 6.0, 4.0, 2.0, 0.0 }, .w_dmg = [5]f32{ 20.0, 45.0, 70.0, 95.0, 120.0 }, .w_rate = [5]f32{ 3.0, 3.25, 3.5, 3.75, 4.0 }, .w_rng = @as(f32, 490.0), .w_lock = @as(f32, 82.0), .e_mana = [5]f32{ 60.0, 70.0, 80.0, 90.0, 100.0 }, .e_shield = [5]f32{ 80.0, 130.0, 180.0, 230.0, 280.0 }, .e_dmg = [5]f32{ 60.0, 100.0, 140.0, 180.0, 220.0 }, .r_thresh = [3]f32{ 0.25, 0.30, 0.35 }, .r_win = @as(f32, 4.0), .r_impale = @as(f32, 83.0), .r_drag = @as(f32, 84.0) };

pub const def: c.data.HeroDef = .{
    .name = "乌加斯",
    .title = "重装战士",
    .role = "战士 · 射手",
    .lore = "钢铁与炼金毒火铸就的庞然躯壳，越陷重围越显碾压之威。",
    .passive = .{ "碾核重锤", "技能命中会标记敌人 5 秒；后续普攻与 W 扫射对已标记目标附加基于已损失生命值的额外魔法伤害" },
    .base = .{ .hp = 655, .mp = 340, .hp_regen = 1.5, .mp_regen = 1.5, .ad = 63, .armor = 36, .mr = 32, .attack_speed = 0.625, .ms = 330, .range = 350 },
    .per = .{ .hp = 102, .mp = 45, .hp_regen = 0.14, .mp_regen = 0.16, .ad = 4.0, .armor = 4.6, .mr = 2.05, .as_pct = 0.037 },
    .projectile_speed = 2200,
    .visual_base = .warden,
    .skill_order = .{ 1, 2, 0 },
    .build = &.{ .dorans_blade, .boots, .black_cleaver, .steelcaps, .steraks_gage, .deaths_dance, .jaksho, .heartsteel },
    .abilities = .{
        .{ .style = .zone_phys, .windup = 0.20, .recover = 0.12, .name = "腐蚀性电荷", .desc = "向目标区域发射腐蚀弹，造成范围物理伤害与短暂强减速，命中后可用 W 取消后摇", .kind = .special, .cd = 10, .cd_per = 0.5, .mana = 70, .dmg = 40, .dmg_per = 30, .ad = 0.60, .range = 800, .radius = 250, .dtype = .physical },
        .{ .style = .buff_haste, .windup = 0, .recover = 0, .name = "净化", .desc = "切换机枪扫射周围敌人并优先攻击被技能命中的英雄（自降 25% 移速），满级无消耗且可永久开启", .kind = .special, .cd = 12, .cd_per = 3, .mana = 40, .range = 490, .dtype = .physical },
        .{ .style = .dash_strike, .windup = 0.42, .recover = 0.14, .name = "蔑视", .desc = "获得护盾并向前冲刺（可穿薄墙），踩踏非英雄；撞到敌方英雄即停下并将其向后甩出", .kind = .special, .cd = 16, .cd_per = 0.5, .mana = 60, .dmg = 60, .dmg_per = 40, .ad = 1.0, .range = 475, .radius = 120, .dtype = .physical },
        .{ .style = .ult_burst, .windup = 0.45, .recover = 0.15, .name = "超越死亡的恐惧", .desc = "射出化学钻头穿刺首位敌方英雄；生命值低于阈值时直接拖入处决，恐惧周围敌人并大幅加速 3 秒", .kind = .special, .cd = 100, .cd_per = 15, .mana = 100, .dmg = 150, .dmg_per = 150, .ad = 1.0, .range = 2500, .radius = 80, .dtype = .physical },
    },
};

fn faceOf(g: *const c.Game, e: c.Entity) f32 {
    return if (c.pos(g, e)) |ep| ep.face else 0;
}
fn setFace(g: *c.Game, e: c.Entity, ang: f32) void {
    if (c.pos(g, e)) |ep| ep.face = ang;
}
fn wInterval(h: *const c.comp.Hero) f32 {
    return 1.0 / K.w_rate[c.rankIdx(h.rank[1], 5)];
}
fn startW(h: *c.comp.Hero, d: *c.kits.DynState) void {
    d.u[0] = 1;
    d.f[4..6].* = .{ wInterval(h), 0 };
    h.cd[1] = 0;
}
fn stopW(g: *c.Game, e: c.Entity, h: *c.comp.Hero, d: *c.kits.DynState, st: c.data.Stats) void {
    d.u[0] = 0;
    clearMarkBuffAll(g, e, K.w_lock);
    h.cd[1] = def.abilities[1].cooldown(@max(@as(u8, 1), h.rank[1]), st);
    h.cd_max[1] = @max(1.0, h.cd[1]);
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return if (slot == 1) K.w_mana[c.rankIdx(h.rank[1], 5)] else if (slot == 2) K.e_mana[c.rankIdx(h.rank[2], 5)] else def.abilities[slot].mana;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (c.dynConst(h).u[0] == 1) s.ms *= 0.75;
}
pub fn empoweredAttack(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    const d = c.dynConst(h);
    return d.u[0] == 1 or for (0..3) |i| {
        if (d.f[i] > 0 and !d.ent[i].isNone()) break true;
    } else false;
}
fn isMarked(d: *const c.kits.DynState, target: c.Entity) bool {
    for (0..3) |i| if (d.f[i] > 0 and d.ent[i].eql(target)) return true;
    return false;
}
fn addMark(g: *const c.Game, d: *c.kits.DynState, target: c.Entity) void {
    var pick: usize = 0;
    var best: f32 = 1e9;
    for (0..3) |i| {
        if (d.ent[i].eql(target)) {
            d.f[i] = 5.0;
            return;
        }
        const score: f32 = if (d.f[i] <= 0 or d.ent[i].isNone()) -100.0 + @as(f32, @floatFromInt(i)) else d.f[i] + if (c.unit(g, d.ent[i])) |u| (if (u.kind == .hero) @as(f32, 100.0) else 0.0) else 0.0;
        if (score < best) {
            best = score;
            pick = i;
        }
    }
    d.ent[pick] = target;
    d.f[pick] = 5.0;
}
fn passiveMagicDmg(g: *const c.Game, h: *const c.comp.Hero, st: c.data.Stats, target: c.Entity) f32 {
    const base = c.effect.levelLerp(h.level, 10.0, 50.0) + 0.25 * st.ad;
    const thp = c.hp(g, target) orelse return base;
    return base * (1.0 + c.std.math.clamp((thp.max - thp.hp) / @max(1.0, thp.max), 0.0, 1.0));
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    if (!isMarked(c.dyn(h), target) or (c.unit(g, target) orelse return .{}).kind.structure()) return .{};
    return .{ .magic_bonus = passiveMagicDmg(g, h, (c.st(g, e) orelse return .{}).*, target), .hit_style = .zone_magic };
}
pub fn onDamageDealt(g: *c.Game, _: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    if (dealt > 0 and !tu.kind.structure() and flags.ability and !flags.proc) addMark(g, c.dyn(h), dst);
}
fn refreshMarkBuff(g: *c.Game, src: c.Entity, dst: c.Entity, val: f32, dur: f32) void {
    const tb = c.buf(g, dst) orelse return;
    for (&tb.list) |*bx| if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - val) < 0.02) {
        bx.time = dur;
        bx.dur = dur;
        return;
    };
    tb.add(.{ .kind = .stats, .value = val, .time = dur, .dur = dur, .src = src });
}
fn clearMarkBuffAll(g: *c.Game, src: c.Entity, val: f32) void {
    var q = g.w.query(&.{.buffs});
    while (q.next()) |r| {
        const bs = r.get(.buffs);
        var changed = false;
        for (&bs.list) |*bx| if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - val) < 0.02) {
            bx.* = .{};
            changed = true;
        };
        if (changed) bs.settle();
    }
}
fn clearRState(g: *c.Game, e: c.Entity, d: *c.kits.DynState, clear_drag: bool) void {
    d.u[5..7].* = .{ 0, 0 };
    d.f[9] = 0;
    d.ent[3] = .none;
    g.fields.clearSlot(g, e, 3);
    clearMarkBuffAll(g, e, K.r_impale);
    if (clear_drag) clearMarkBuffAll(g, e, K.r_drag);
}
pub fn onAbilityCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8) void {
    if (slot == 2) if (c.st(g, e)) |st| c.shieldUnit(g, e, K.e_shield[c.rankIdx(@max(@as(u8, 1), h.rank[2]), 5)] + 0.80 * st.ad, 1.25 + 0.42);
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    const d = c.dyn(h);
    if (d.f[11] > 0 or (c.unit(g, target) orelse return).kind.structure()) return;
    d.f[11] = 1.5;
    const pos = c.posOf(g, e);
    g.emit(.{ .area = .{ .p = pos, .dir = c.dirTo(pos, c.posOf(g, target)).angle(), .radius = 360.0, .a = &def.abilities[1], .src = e, .variant = 1 } });
}
pub fn onHeroTakedown(g: *c.Game, killer: c.Entity, victim: c.Entity) void {
    const h = c.hero(g, killer) orelse return;
    const d = c.dyn(h);
    if (d.u[5] >= 2 and d.ent[3].eql(victim)) {
        clearRState(g, killer, d, true);
        c.addBuff(g, killer, .{ .kind = .ms, .value = 0.50, .time = 3.0 });
    }
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    const d = c.dyn(h);
    const b = c.buf(g, e) orelse return false;
    if (b.has(.stasis)) return false;
    if (slot == 3) {
        if (d.u[5] != 2 or d.ent[3].isNone() or g.aliveUnit(d.ent[3]) == null) return false;
        const fhp = c.hp(g, d.ent[3]) orelse return false;
        if (fhp.hp / @max(1.0, fhp.max) > K.r_thresh[c.rankIdx(d.u[2], 3)]) return false;
        startRReelIn(g, e, d, c.posOf(g, e));
        return true;
    }
    if (slot != 1) return false;
    if (d.u[0] == 1) {
        d.f[4..6].* = .{ 0, 0 };
        stopW(g, e, h, d, c.st(g, e).?.*);
        return true;
    }
    if (!(h.cast_lock > 0 and h.cast.slot >= 4 and c.abilities.ready(h, 1))) return false;
    if ((c.mov(g, e) orelse return false).dash_t > 0 or c.effect.blocksCast(b)) return false;
    h.cast_lock = 0;
    h.mp -= manaCost(h, 1);
    startW(h, d);
    h.recall = 0;
    c.unit(g, e).?.reveal = 1.2;
    g.emit(.{ .release = .{ .src = e, .slot = 1, .p = c.posOf(g, e), .dir = faceOf(g, e), .a = &def.abilities[1] } });
    return true;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const pos = c.posOf(ctx.g, ctx.e);
    const rank = @max(@as(u8, 1), ctx.spell.rank);
    switch (ctx.slot) {
        0 => {
            const delta = ctx.cursor.sub(pos);
            d.pt[0] = ctx.g.nav.snap(pos.add(delta.norm().mul(@min(delta.len(), 800.0))));
            d.u[3] = rank;
            d.f[6] = 0.45;
            d.f[10] = ctx.dmg;
            ctx.g.fx(d.pt[0], .{ .kind = .telegraph_ring, .dur = 0.45, .radius = K.q_rad, .team = c.teamOf(ctx.g, ctx.e), .color = c.style.ui.sprout });
            const q_delta = d.pt[0].sub(pos);
            const q_dist = q_delta.len();
            if (q_dist > 15.0) _ = c.spawnLinear(ctx.g, ctx.e, d.pt[0], &def.abilities[0], 0, .{ .start = pos, .dir = q_delta.norm(), .speed = q_dist / 0.42, .range = q_dist, .width = 28.0, .dtype = .physical, .flags = .{}, .no_collide = true, .blockable = false, .reflectable = false, .arc_h = 2.4, .vfx_slot = 0, .color = ctx.spell.def.color, .size = 42.0 });
        },
        1 => startW(ctx.h, d),
        2 => {
            d.pt[3] = pos;
            d.u[4] = rank;
            d.u[1] = @intFromBool(c.dashUnit(ctx.g, ctx.e, .{ .cursor = ctx.cursor, .range = 350.0, .speed = 1150.0, .wall_mode = .cross_if_landable }));
        },
        3 => {
            if (d.u[5] == 1 and !d.ent[3].isNone()) ctx.g.w.kill(d.ent[3]);
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 3);
            const dir = c.dirTo(pos, ctx.cursor);
            const start_p = pos.add(dir.mul(if (c.unit(ctx.g, ctx.e)) |u| u.radius else 65.0));
            d.pt[1..3].* = .{ start_p, dir };
            d.f[7..9].* = .{ 2500.0, ctx.dmg };
            d.u[2] = @intCast(c.rankIdx(rank, 3) + 1);
            d.u[5..7].* = .{ 1, 0 };
            d.ent[3] = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, &def.abilities[3], 0, .{ .start = start_p, .dir = dir, .speed = 2200.0, .range = 2500.0, .width = 80.0, .dtype = .physical, .flags = .{}, .no_collide = true, .blockable = false, .reflectable = false, .vfx_slot = 3, .color = ctx.spell.def.color, .size = 56.0 });
            ctx.g.emit(.{ .shot = .{ .src = ctx.e, .p = pos, .dir = dir.angle() } });
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const st = c.st(g, e).?.*;
    const u = c.unit(g, e).?;
    const pos = c.posOf(g, e);
    const b = c.buf(g, e).?;
    for (0..3) |i| if (c.tickWindow(&d.f[i])) {
        d.ent[i] = .none;
    };
    c.tickDown(&d.f[3], c.dt);
    c.tickDown(&d.f[11], c.dt);
    if (c.tickWindow(&d.f[6])) {
        _ = c.circleHit(g, e, d.pt[0], K.q_rad, &def.abilities[0], d.f[10], .{ .kind = .slow, .dur = 0.25, .amt = K.q_slow[c.rankIdx(d.u[3], 5)] }, .{});
        g.emit(.{ .area = .{ .p = d.pt[0], .dir = 0, .radius = K.q_rad, .a = &def.abilities[0], .src = e } });
    }
    if (d.u[1] == 1) tickEDash(g, e, d, st, u, pos);
    if (d.u[0] == 1) tickWPurge(g, e, h, d, st, u, pos, b);
    if (d.u[5] == 1) tickRDrill(g, e, d, u) else if (d.u[5] >= 2) tickRImpale(g, e, d, pos, b);
}
fn tickEDash(g: *c.Game, e: c.Entity, d: *c.kits.DynState, st: c.data.Stats, u: *const c.comp.Unit, pos: c.Vec2) void {
    const m = c.mov(g, e) orelse return;
    const dmg = K.e_dmg[c.rankIdx(d.u[4], 5)] + 1.0 * st.ad;
    const ea = &def.abilities[2];
    var hit_hero: c.Entity = .none;
    var best_d: f32 = 1e9;
    for (g.heroes[1 - u.team]) |foe| {
        if (!g.targetable(foe, u.team) or c.kits.realmIsolated(g, e, foe)) continue;
        const fu = c.unit(g, foe) orelse continue;
        const dist = c.posOf(g, foe).dist(pos);
        if (dist <= u.radius + fu.radius + 25.0 and dist < best_d) {
            best_d = dist;
            hit_hero = foe;
        }
    }
    if (hit_hero.isNone() and m.dash_t > 0) return;
    const dash_dir = if (m.dash_vel.len() > 1e-3) m.dash_vel.norm() else c.Vec2.fromAngle(faceOf(g, e));
    if (!hit_hero.isNone()) {
        m.dash_t = 0;
        m.dash_slot = 255;
        c.movement.stop(m);
    }
    d.u[1] = 0;
    const trample_delta = pos.sub(d.pt[3]);
    if (trample_delta.len() > 1.0) for (c.effect.queryRect(g, e, u.team, d.pt[3], trample_delta.angle(), trample_delta.len(), 90.0, .{ .exclude = hit_hero }).slice()) |dst| {
        if (!(c.unit(g, dst) orelse continue).kind.structure() and c.unit(g, dst).?.kind != .hero) g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = ea.style });
    };
    if (!hit_hero.isNone()) {
        g.hit(.{ .src = e, .dst = hit_hero, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = ea.style });
        _ = c.applyCc(g, e, hit_hero, .stun, 0.75, 1);
        flingBehind(g, hit_hero, pos, dash_dir);
        g.emit(.{ .area = .{ .p = c.posOf(g, hit_hero), .dir = dash_dir.angle(), .radius = ea.radius, .a = ea, .src = e } });
    }
}
fn flingBehind(g: *c.Game, dst: c.Entity, urgot_pos: c.Vec2, dash_dir: c.Vec2) void {
    const du = g.aliveUnit(dst) orelse return;
    if (du.kind.structure()) return;
    if (c.buf(g, dst)) |db| if (db.has(.unstoppable) or db.has(.stasis)) return;
    const dm = c.mov(g, dst) orelse return;
    const dpos = c.pos(g, dst) orelse return;
    const back_dir = dash_dir.mul(-1.0);
    var dist: f32 = 300.0;
    while (dist > 30.0 and !g.nav.walkable(urgot_pos.add(back_dir.mul(dist)))) dist -= 25.0;
    const target_p = c.kits.clampPos(g, dst, g.nav.snap(urgot_pos.add(back_dir.mul(dist))));
    if (target_p.dist(dpos.p) > 10.0) {
        c.movement.dashTo(dm, dpos.p, target_p, 1500.0, 254);
        dm.dash_arc_h = 1.85;
    }
}
fn tickWPurge(g: *c.Game, e: c.Entity, h: *c.comp.Hero, d: *c.kits.DynState, st: c.data.Stats, u: *c.comp.Unit, pos: c.Vec2, b: *const c.comp.Buffs) void {
    if (c.effect.blocksAttack(b) or b.has(.stasis)) return;
    const wi = c.rankIdx(h.rank[1], 5);
    const drain = K.w_drain[wi] * c.dt;
    if (drain > 0 and h.mp < drain) {
        h.mp = 0;
        return stopW(g, e, h, d, st);
    }
    if (drain > 0) h.mp -= drain;
    if (c.atk(g, e)) |at| {
        at.cd = @max(at.cd, 0.1);
        at.windup = 0;
    }
    d.f[4] += c.dt;
    const interval = wInterval(h);
    if (d.f[4] < interval) return;
    d.f[4] -= interval;
    const primary = pickWTarget(g, e, d, u.team, pos, u.radius);
    if (primary.isNone()) return;
    const shot_dmg = K.w_dmg[wi] + 0.40 * st.ad;
    u.reveal = 1.2;
    const dir_v = c.dirTo(pos, c.posOf(g, primary));
    const ang = dir_v.angle();
    const muzzle = pos.add(dir_v.mul(52.0));
    setFace(g, e, ang);
    refreshMarkBuff(g, e, primary, K.w_lock, interval + 0.18);
    const wa = &c.data.hero(h.kind).abilities[1];
    _ = c.spawnHoming(g, e, primary, null, 0, .{ .start = muzzle, .speed = 2600.0, .dtype = .physical, .flags = .{}, .no_collide = true, .blockable = false, .reflectable = false, .vfx_slot = 1, .color = wa.color, .size = 18.0 });
    g.emit(.{ .shot = .{ .src = e, .p = pos, .dir = ang } });
    g.emit(.{ .area = .{ .p = muzzle, .dir = ang, .radius = 90.0, .a = wa, .src = e, .variant = 0 } });
    if (d.f[11] <= 0) {
        d.f[11] = 1.5;
        g.emit(.{ .area = .{ .p = pos, .dir = ang, .radius = 360.0, .a = wa, .src = e, .variant = 1 } });
    }
    g.hit(.{ .src = e, .dst = primary, .amount = shot_dmg, .dtype = .physical, .flags = .{ .basic = true }, .style = wa.style });
    if (isMarked(d, primary) and d.f[3] <= 0) {
        d.f[3] = 0.5;
        g.hit(.{ .src = e, .dst = primary, .amount = passiveMagicDmg(g, h, st, primary), .dtype = .magic, .flags = .{ .proc = true }, .style = .zone_magic });
    }
    for (c.effect.queryCircle(g, e, u.team, pos, K.w_rng + u.radius, .{ .exclude = primary }).slice()) |dst| g.hit(.{ .src = e, .dst = dst, .amount = shot_dmg * 0.5, .dtype = .physical, .flags = .{ .basic = true, .proc = true }, .style = wa.style });
}
fn pickWTarget(g: *c.Game, e: c.Entity, d: *const c.kits.DynState, team: u8, pos: c.Vec2, self_r: f32) c.Entity {
    var best: [4]c.Entity = @splat(.none);
    var best_d: [4]f32 = @splat(1e9);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (!g.aimable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const dist = r.get(.pos).p.dist(pos) - tu.radius - self_r;
        if (dist > K.w_rng) continue;
        const slot: usize = if (tu.kind == .hero) 0 else if (!tu.kind.structure()) 2 else 3;
        if (slot < 3 and isMarked(d, r.e) and dist < best_d[slot]) {
            best_d[slot] = dist;
            best[slot] = r.e;
        }
        const any_slot = slot + @intFromBool(slot < 3);
        if ((slot < 3 or best[3].isNone()) and dist < best_d[any_slot]) {
            best_d[any_slot] = dist;
            best[any_slot] = r.e;
        }
    }
    for (best) |cand| if (!cand.isNone()) return cand;
    return .none;
}
fn killDrill(g: *c.Game, d: *c.kits.DynState) void {
    if (!d.ent[3].isNone()) g.w.kill(d.ent[3]);
    d.ent[3] = .none;
    d.u[5] = 0;
}
fn tickRDrill(g: *c.Game, e: c.Entity, d: *c.kits.DynState, u: *const c.comp.Unit) void {
    const from = d.pt[1];
    const step = @min(2200.0 * c.dt, d.f[7]);
    const next_p = from.add(d.pt[2].mul(step));
    d.pt[1] = next_p;
    d.f[7] -= step;
    if (g.fields.checkProjectile(u.team, from, next_p, 80.0)) |fhit| if (fhit.kind == .block_proj or fhit.kind == .intercept_first_proj) {
        g.emit(.{ .proj_interact = .{ .p = from, .src = e, .dst = fhit.field_owner, .kind = if (fhit.kind == .block_proj) .block else .intercept } });
        d.f[7] = 0;
        return killDrill(g, d);
    };
    var first_hero: c.Entity = .none;
    var best_proj_d: f32 = 1e9;
    for (g.heroes[1 - u.team]) |foe| {
        if (!g.targetable(foe, u.team) or c.kits.realmIsolated(g, e, foe)) continue;
        const fu = c.unit(g, foe) orelse continue;
        const fp = c.posOf(g, foe);
        if (c.Vec2.segDist(fp, from, next_p) > 80.0 + fu.radius) continue;
        const proj_d = fp.sub(from).dot(d.pt[2]);
        if (proj_d < best_proj_d) {
            best_proj_d = proj_d;
            first_hero = foe;
        }
    }
    if (first_hero.isNone()) {
        if (d.f[7] <= 0) killDrill(g, d);
        return;
    }
    if (!d.ent[3].isNone()) g.w.kill(d.ent[3]);
    d.f[7] = 0;
    const ra = &def.abilities[3];
    g.hit(.{ .src = e, .dst = first_hero, .amount = d.f[8], .dtype = .physical, .flags = .{ .ability = true }, .style = ra.style });
    _ = c.applyCc(g, e, first_hero, .slow, K.r_win, 0.50);
    if (c.unit(g, first_hero)) |fu| fu.reveal = K.r_win;
    refreshMarkBuff(g, e, first_hero, K.r_impale, K.r_win);
    g.emit(.{ .area = .{ .p = c.posOf(g, first_hero), .dir = d.pt[2].angle(), .radius = 120.0, .a = ra, .src = e, .variant = 0 } });
    g.fields.clearSlot(g, e, 3);
    d.ent[3] = first_hero;
    d.u[5..7].* = .{ 2, 0 };
    d.f[9] = K.r_win;
}
fn startRReelIn(g: *c.Game, e: c.Entity, d: *c.kits.DynState, pos: c.Vec2) void {
    const foe = d.ent[3];
    if (foe.isNone() or g.aliveUnit(foe) == null) return;
    d.u[5..7].* = .{ 3, 0 };
    d.f[9] = 0.38;
    const fp = c.posOf(g, foe);
    const face = if (fp.dist(pos) > 5.0) fp.sub(pos).angle() else faceOf(g, e);
    setFace(g, e, face);
    g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = 140.0, .a = &def.abilities[3], .src = e, .variant = 3 } });
}
fn pinFoe(g: *c.Game, e: c.Entity, foe: c.Entity, dur: f32) void {
    if (c.mov(g, foe)) |fm| c.movement.stop(fm);
    _ = c.applyCc(g, e, foe, .suppress, dur, 1);
}
fn pinDrag(g: *c.Game, e: c.Entity, foe: c.Entity, cc_dur: f32, mark_dur: f32) void {
    pinFoe(g, e, foe, cc_dur);
    refreshMarkBuff(g, e, foe, K.r_drag, mark_dur);
}
fn tickRImpale(g: *c.Game, e: c.Entity, d: *c.kits.DynState, pos: c.Vec2, b: *c.comp.Buffs) void {
    d.f[9] -= c.dt;
    const foe = d.ent[3];
    if (foe.isNone() or g.aliveUnit(foe) == null) return clearRState(g, e, d, true);
    if (c.unit(g, foe)) |fu| fu.reveal = @max(fu.reveal, 1.5);
    const ra = &def.abilities[3];
    if (d.u[5] == 2) {
        const fhp = c.hp(g, foe) orelse return;
        if (fhp.hp / @max(1.0, fhp.max) <= K.r_thresh[c.rankIdx(d.u[2], 3)] and (K.r_win - d.f[9] >= 0.12)) return startRReelIn(g, e, d, pos);
        if (d.f[9] <= 0) clearRState(g, e, d, false);
    } else if (d.u[5] == 3) {
        const fp = c.posOf(g, foe);
        const to_f = fp.sub(pos);
        const dist = to_f.len();
        const face = if (dist > 5.0) to_f.angle() else faceOf(g, e);
        setFace(g, e, face);
        refreshMarkBuff(g, e, foe, K.r_impale, 0.40);
        if (d.u[6] == 0 and (0.38 - d.f[9] >= 0.20)) {
            d.u[6] = 1;
            const launch_p = pos.add((if (dist > 5.0) to_f.norm() else c.Vec2.fromAngle(face)).mul(45.0));
            g.emit(.{ .area = .{ .p = launch_p, .dir = face, .radius = 130.0, .a = ra, .src = e, .variant = 5 } });
            _ = c.spawnHoming(g, e, foe, ra, 0, .{ .start = launch_p, .speed = @max(60.0, fp.dist(launch_p)) / 0.18, .dtype = .physical, .flags = .{}, .no_collide = true, .blockable = false, .reflectable = false, .vfx_slot = 3, .vfx_variant = 1, .size = 36.0 });
        }
        if (d.f[9] <= 0) {
            d.u[5] = 4;
            d.f[9] = 1.8;
            const drag_dist = @max(0.0, dist - 95.0);
            d.f[5] = @max(320.0, drag_dist / @max(0.75, drag_dist / 820.0));
            clearMarkBuffAll(g, e, K.r_impale);
            refreshMarkBuff(g, e, foe, K.r_drag, 1.8);
            _ = c.applyCc(g, e, foe, .suppress, 0.25, 1);
            if (c.mov(g, foe)) |fm| c.movement.stop(fm);
            g.emit(.{ .area = .{ .p = fp, .dir = face, .radius = 110.0, .a = ra, .src = e, .variant = 4 } });
            if (g.fields.spawnTether(e, foe, c.teamOf(g, e), pos, 0, 3.0, 0, .physical)) |fidx| {
                g.fields.list[fidx].slot = 3;
                g.fields.list[fidx].resolve_pull = false;
                g.fields.list[fidx].follow_owner = true;
            }
        }
    } else if (d.u[5] == 4) {
        const fpos = c.posOf(g, foe);
        const to_u = pos.sub(fpos);
        const dist = to_u.len();
        if (dist > 5.0) setFace(g, e, fpos.sub(pos).angle());
        if (dist <= 95.0 or d.f[9] <= 0) {
            d.u[5] = 5;
            d.f[9] = 0.45;
            const face = faceOf(g, e);
            const grind_p = pos.add(c.Vec2.fromAngle(face).mul(55.0));
            if (c.pos(g, foe)) |fc| fc.p = grind_p;
            pinDrag(g, e, foe, 0.55, 0.55);
            g.emit(.{ .area = .{ .p = grind_p, .dir = face, .radius = 160.0, .a = ra, .src = e, .variant = 1 } });
            return;
        }
        const spd = if (d.f[5] > 1.0) d.f[5] else 820.0;
        if (c.pos(g, foe)) |fc| fc.p = c.kits.clampPos(g, foe, fpos.add(to_u.norm().mul(@min(spd * c.dt, @max(0.0, dist - 80.0)))));
        pinDrag(g, e, foe, 0.20, 0.30);
    } else if (d.u[5] == 5) {
        const face = faceOf(g, e);
        if (c.pos(g, foe)) |fc| fc.p = pos.add(c.Vec2.fromAngle(face).mul(55.0));
        pinFoe(g, e, foe, 0.15);
        if (d.f[9] <= 0) {
            clearRState(g, e, d, true);
            g.hit(.{ .src = e, .dst = foe, .amount = 9999.0, .dtype = .true_damage, .flags = .{ .ability = true, .proc = true }, .style = .ult_burst });
            b.add(.{ .kind = .ms, .value = 0.50, .time = 3.0 });
            for (c.effect.queryCircle(g, e, c.teamOf(g, e), pos, 375.0, .{ .exclude = foe }).slice()) |other| _ = c.applyCc(g, e, other, .fear, 1.5, 1);
            g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = 375.0, .a = ra, .src = e, .variant = 2 } });
        }
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const d = c.dynConst(ctx.h);
    return switch (ctx.slot) {
        0 => ctx.dist <= 800.0 * 0.92 and ctx.cast(ctx.tp.add(ctx.vel.mul(0.25))),
        1 => if (d.u[0] == 0 and ctx.dist <= K.w_rng * 0.95) ctx.cast(ctx.p) else d.u[0] == 1 and ctx.dist > K.w_rng + 150 and ctx.cast(ctx.p),
        2 => ctx.dist <= 450.0 and ctx.cast(ctx.tp),
        3 => if (d.u[5] == 0 and ctx.dist <= 2500.0 * 0.85 and ctx.ehp.hp < ctx.ehp.max * 0.45) ctx.cast(ctx.tp.add(ctx.vel.mul(0.2))) else d.u[5] == 2 and ctx.ehp.hp <= ctx.ehp.max * K.r_thresh[c.rankIdx(d.u[2], 3)] and ctx.cast(ctx.tp),
        else => false,
    };
}

const t = c.std.testing;
fn rigUrgot(fx: f32) !c.Rig {
    var r = try c.Rig.init(.urgot);
    r.maxFoe();
    r.run(0.05);
    r.fullMp();
    r.foeAt(fx, 7000);
    return r;
}
fn go(r: *c.Rig, slot: u8, x: f32, sec: f32) void {
    r.cast(slot, .{ .x = x, .y = 7000 });
    r.run(sec);
}
test "urgot P: ability hit marks target for missing-HP bonus magic damage on basic attack" {
    var r = try rigUrgot(6650);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    go(&r, 0, 6650, 0.72);
    const fhp = c.hp(r.g, r.foe).?;
    fhp.hp = fhp.max * 0.4;
    const hp0 = fhp.hp;
    try t.expect(isMarked(&h.kit.dyn, r.foe) and modifyBasicAttack(r.g, r.me, h, r.foe).magic_bonus > 70);
    r.attack(r.foe);
    r.run(0.5);
    r.stop();
    try t.expect(fhp.hp < hp0);
}
test "urgot Q: delayed AoE physical damage and brief slow with telegraph_ring" {
    var r = try rigUrgot(6900);
    defer r.deinit();
    const hp0 = r.foeHp(r.foe);
    go(&r, 0, 6900, 0.30);
    var fq = r.g.w.query(&.{.fx});
    try t.expect(while (fq.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == K.q_rad) break true;
    } else false);
    r.run(0.42);
    try t.expect(r.foeHp(r.foe) < hp0 - 50 and r.hasBuff(r.foe, .slow));
}
test "urgot W: toggle rapid fire, self-slow 25%, priority on marked hero, and cancels Q lock" {
    var r = try rigUrgot(6700);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    const ms0 = c.st(r.g, r.me).?.ms;
    go(&r, 0, 6700, 0.24);
    go(&r, 1, 6700, 0.10);
    try t.expect(h.kit.dyn.u[0] == 1 and @abs(c.st(r.g, r.me).?.ms - ms0 * 0.75) < 1.0);
    const hp0 = r.foeHp(r.foe);
    r.run(0.8);
    try t.expect(r.foeHp(r.foe) < hp0 - 200);
    go(&r, 1, 6700, 0.05);
    try t.expect(h.kit.dyn.u[0] == 0 and @abs(c.st(r.g, r.me).?.ms - ms0) < 1.0);
}
test "urgot E: windup shield, dash, stop on enemy hero, stun and fling behind" {
    var r = try rigUrgot(6600);
    defer r.deinit();
    const hp0 = r.foeHp(r.foe);
    go(&r, 2, 6800, 0.20);
    try t.expect(c.hp(r.g, r.me).?.shield > 150);
    r.run(0.75);
    try t.expect(r.foeHp(r.foe) < hp0 - 50 and r.hasBuff(r.foe, .stun) and r.foePos().x < r.myPos().x);
}
test "urgot R: drill impales hero, reels in with tether, executes below threshold, fears nearby, and grants 50% MS" {
    var r = try rigUrgot(7200);
    defer r.deinit();
    const foe2 = r.g.heroes[1][1];
    r.g.teleport(foe2, .{ .x = 6250, .y = 7000 });
    r.tick();
    const fhp = c.hp(r.g, r.foe).?;
    fhp.hp = fhp.max * 0.30;
    const ms0 = c.st(r.g, r.me).?.ms;
    go(&r, 3, 7200, 1.35);
    try t.expect(for (r.g.fields.list) |f| {
        if (f.kind == .tether and f.owner.eql(r.me) and f.slot == 3 and !f.resolve_pull) break true;
    } else false);
    r.run(1.35);
    try t.expect(!c.unit(r.g, r.foe).?.alive and r.hasBuff(foe2, .fear) and r.hasBuff(r.me, .ms) and c.st(r.g, r.me).?.ms > ms0 * 1.4);
}
