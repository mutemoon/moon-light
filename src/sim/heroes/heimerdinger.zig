const c = @import("common.zig");
pub const def: c.data.HeroDef = .{
    .name = "黑默丁格",
    .title = "大发明家",
    .role = "法师",
    .lore = "一位杰出的约德尔人发明家，用自动化海克斯炮台和火箭弹幕掌控着区域。",
    .passive = .{ "海克斯科技亲和", "在友方防御塔或自身炮台附近获得20%移速加成。" },
    .base = .{ .hp = 558, .mp = 385, .hp_regen = 7.0, .mp_regen = 8.0, .ad = 56, .armor = 19, .mr = 30, .attack_speed = 0.658, .ms = 340, .range = 550 },
    .per = .{ .hp = 101, .mp = 55, .hp_regen = 0.55, .mp_regen = 0.8, .ad = 2.7, .armor = 4.2, .mr = 1.3, .as_pct = 0.0136 },
    .projectile_speed = 1400,
    .visual_base = .camille,
    .abilities = .{
        .{ .name = "Q", .desc = "部署一座自动化炮台（3充能，最多3座），可发射光束与穿透电荷射线。", .kind = .special, .style = .summon_cast, .cd = 1.0, .mana = 20, .dmg = 7, .ap = 0.35, .dtype = .magic, .range = 350, .radius = 35, .windup = 0.20, .recover = 0.10 },
        .{ .name = "W", .desc = "发射5枚收敛火箭；被多枚火箭命中的目标在首枚之后会受到递减伤害。", .kind = .special, .style = .bolt_magic, .cd = 11, .cd_per = 1, .mana = 50, .dmg = 50, .dmg_per = 25, .ap = 0.55, .dtype = .magic, .range = 1150, .radius = 32, .speed = 1800, .windup = 0.25, .recover = 0.10 },
        .{ .name = "E", .desc = "投掷一颗手雷，眩晕中心敌人1.5秒，外圈减速35%，并为炮台充能。", .kind = .special, .style = .zone_magic, .cd = 11, .mana = 85, .dmg = 60, .dmg_per = 40, .ap = 0.60, .dtype = .magic, .range = 925, .radius = 250, .windup = 0.25, .recover = 0.10 },
        .{ .name = "R", .desc = "强化6秒内的下一个基础技能：巨型顶点炮台、4波火箭或三连弹跳手雷。", .kind = .special, .style = .ult_burst, .cd = 100, .cd_per = 15, .mana = 100, .dmg = 100, .dmg_per = 100, .ap = 0.60, .dtype = .magic, .range = 925, .windup = 0.0, .recover = 0.0 },
    },
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .rylais, .rabadons, .zhonyas, .void_staff, .riftmaker },
};

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot >= 4 or (slot < 3 and c.dynConst(h).recast.active())) return 0;
    return ([4]f32{ 20.0, c.manaLinear(h.rank[1], 50.0, 10.0), 85.0, 100.0 })[slot];
}
fn registerTurret(g: *c.Game, h: *c.comp.Hero, turret: c.Entity) void {
    const dyn = c.dyn(h);
    const slot = for (0..4) |i| {
        if (dyn.ent[i].isNone() or g.aliveUnit(dyn.ent[i]) == null) break i;
    } else 0;
    dyn.ent[slot] = turret;
    dyn.f[slot] = 100.0;
}
fn chargeAllTurrets(g: *c.Game, h: *c.comp.Hero, amount: f32) void {
    const dyn = c.dyn(h);
    for (0..4) |i| if (!dyn.ent[i].isNone() and g.aliveUnit(dyn.ent[i]) != null and dyn.f[i] < 100.0) {
        dyn.f[i] = @min(100.0, dyn.f[i] + amount);
    };
}
fn markWTarget(dyn: *c.kits.DynState, dst: c.Entity) bool {
    const code: u32 = @as(u32, dst.index) + 1;
    if (code >= 2048) return false;
    for ([_]*f32{ &dyn.f[10], &dyn.f[11] }) |slot| {
        const cur: u32 = @intFromFloat(@max(0.0, slot.*));
        const lo = cur % 2048;
        const hi = cur / 2048;
        if (lo == code or hi == code) return false;
        if (lo == 0 or hi == 0) {
            slot.* = @floatFromInt(if (lo == 0) hi * 2048 + code else code * 2048 + lo);
            return true;
        }
    }
    return true;
}
fn packBeamAngle(dyn: *c.kits.DynState, idx: usize, ang: f32) void {
    const tau = c.std.math.tau;
    const q: u32 = @min(@as(u32, 2047), @as(u32, @intFromFloat(@round(@mod(ang, tau) / tau * 2048.0))) % 2048);
    const slot = if (idx < 2) &dyn.pt[3].x else &dyn.pt[3].y;
    const cur: u32 = @intFromFloat(@max(0.0, slot.*));
    slot.* = @floatFromInt(if (idx % 2 == 0) ((cur / 2048) * 2048 + q) else (q * 2048 + (cur % 2048)));
}
fn readBeamAngle(dyn: *const c.kits.DynState, idx: usize) f32 {
    const cur: u32 = @intFromFloat(@max(0.0, if (idx < 2) dyn.pt[3].x else dyn.pt[3].y));
    return @as(f32, @floatFromInt(if (idx % 2 == 0) (cur % 2048) else (cur / 2048))) / 2048.0 * c.std.math.tau;
}
fn spawnRocketWave(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, cursor: c.Vec2, sub_dmg: f32, a: *const c.data.Ability, vfx_variant: u8) void {
    const p = c.posOf(g, e);
    const u = c.unit(g, e) orelse return;
    const aim_dist = c.std.math.clamp(cursor.sub(p).len(), 200.0, 1150.0);
    const fwd = c.dirTo(p, cursor);
    const perp = c.Vec2.init(-fwd.y, fwd.x);
    const converge_pt = p.add(fwd.mul(aim_dist));
    const col = if (vfx_variant == 1) c.style.vfx_pal.ice else c.data.hero(h.kind).color;
    g.emit(.{ .area = .{ .p = p.add(fwd.mul(u.radius)), .dir = fwd.angle(), .radius = 120, .a = a, .src = e, .variant = vfx_variant } });
    for (0..5) |i| {
        const offset: f32 = @as(f32, @floatFromInt(i)) - 2.0;
        const start = p.add(fwd.mul(24.0 + (1.0 - @abs(offset)) * 18.0)).add(perp.mul(offset * 68.0));
        _ = c.spawnLinear(g, e, converge_pt, a, sub_dmg, .{ .start = start, .dir = c.dirTo(start, converge_pt), .speed = 1800, .range = 1150, .width = 32, .dtype = .magic, .vfx_variant = vfx_variant, .color = col, .size = 24 });
    }
}
fn lobGrenade(g: *c.Game, e: c.Entity, start: c.Vec2, dir: c.Vec2, dist: f32, dur: f32, arc_h: f32, a: *const c.data.Ability, upgraded: bool) void {
    _ = c.spawnLinear(g, e, start, a, 0, .{ .start = start, .dir = dir, .speed = dist / dur, .range = dist, .width = 24, .flags = .{}, .blockable = false, .reflectable = false, .no_collide = true, .arc_h = arc_h, .vfx_variant = if (upgraded) 1 else 0, .color = if (upgraded) c.style.vfx_pal.ice else c.style.vfx_pal.violet, .size = 28 });
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const p = c.posOf(g, e);
    const u = c.unit(g, e) orelse return;
    const dyn = c.dyn(h);
    if (ctx.slot == 3) {
        dyn.recast.arm(0, 6.0, 2);
        dyn.u[6] = 1;
        return;
    }
    const upgraded = dyn.recast.active();
    if (upgraded) {
        dyn.recast.reset();
        dyn.u[6] = 0;
        h.cd[ctx.slot] = 0;
    }
    switch (ctx.slot) {
        0 => {
            if (dyn.u[5] == 0) {
                dyn.u[5] = 1;
                c.spellbook.initCharges(h, 0, 3, 20.0, if (upgraded) 3 else 2);
            } else if (upgraded and h.spell.charges[0].max > 1 and h.spell.charges[0].charges < h.spell.charges[0].max) h.spell.charges[0].charges += 1;
            const to = ctx.cursor.sub(p);
            const spawn_p = p.add(to.norm().mul(@min(to.len(), if (upgraded) @as(f32, 450.0) else 350.0)));
            c.summon.killOldest(g, e, if (upgraded) @as(u8, 2) else 1, if (upgraded) 0 else 2);
            const rf: f32 = @floatFromInt(@max(@as(u8, 1), h.rank[3]) - 1);
            const t = c.summon.spawn(g, .{ .owner = e, .team = u.team, .kind = .turret, .p = spawn_p, .hp = if (upgraded) 725.0 + 150.0 * rf + 0.50 * ctx.stats.ap else 150.0 + 18.0 * @as(f32, @floatFromInt(h.level)) + 0.25 * ctx.stats.ap, .ad = if (upgraded) 80.0 + 20.0 * rf + 0.35 * ctx.stats.ap else c.effect.levelLerp(h.level, 7.0, 23.0) + 0.35 * ctx.stats.ap, .armor = if (upgraded) 30 else 20, .mr = if (upgraded) 30 else 20, .ms = 0, .range = if (upgraded) 650 else 525, .attack_speed = if (upgraded) 1.4 else 1.25, .proj_speed = if (upgraded) 1500 else 1400, .radius = if (upgraded) 50 else 35, .ttl = if (upgraded) 8.0 else 120.0, .tag = if (upgraded) 2 else 1, .attack_vfx_slot = 0, .attack_vfx_variant = if (upgraded) 3 else 2, .attack_hit_style = .ult_burst, .attack_explode = if (upgraded) 150 else 0, .attack_dtype = .magic });
            registerTurret(g, h, t);
            g.emit(.{ .area = .{ .p = spawn_p, .dir = c.dirTo(p, spawn_p).angle(), .radius = if (upgraded) 120 else 75, .a = ctx.spell.def, .src = e, .variant = if (upgraded) 4 else 2 } });
        },
        1 => {
            dyn.f[10..12].* = .{ 0, 0 };
            const r_rank = @max(@as(u8, 1), h.rank[3]);
            const rf: f32 = @floatFromInt(if (upgraded) r_rank - 1 else c.rankIdx(ctx.spell.rank, 5));
            const sub_dmg = if (upgraded) 27.0 + 9.0 * rf + 0.09 * ctx.stats.ap else 10.0 + 5.0 * rf + 0.12 * ctx.stats.ap;
            dyn.f[5] = if (upgraded) 0.90 else 0.80;
            dyn.f[6] = if (upgraded) (135.0 + 45.0 * rf + 0.45 * ctx.stats.ap) - sub_dmg else @max(0.0, ctx.dmg - sub_dmg);
            dyn.u[1] = if (upgraded) 3 else 0;
            if (upgraded) {
                dyn.u[0] = r_rank;
                dyn.f[7] = 0.14;
                dyn.pt[2] = ctx.cursor;
            }
            spawnRocketWave(g, e, h, ctx.cursor, sub_dmg, ctx.spell.def, @intFromBool(upgraded));
        },
        2 => {
            const to = ctx.cursor.sub(p);
            const dist = @min(to.len(), 925.0);
            const at = p.add(to.norm().mul(dist));
            const flight_t = @max(c.dt, dist / 1200.0);
            const dir = c.dirTo(p, ctx.cursor);
            dyn.pt[0..2].* = .{ at, dir };
            dyn.f[8..10].* = .{ flight_t, if (upgraded) 100.0 + 100.0 * @as(f32, @floatFromInt(@max(@as(u8, 1), h.rank[3]) - 1)) + 0.60 * ctx.stats.ap else ctx.dmg };
            dyn.u[2..4].* = .{ if (upgraded) 3 else 1, if (upgraded) 1 else 0 };
            g.fx(at, .{ .kind = .telegraph_ring, .dur = flight_t, .radius = if (upgraded) 350 else 250, .inner = if (upgraded) 175 else 125, .team = u.team, .color = c.style.vfx_pal.ice });
            if (dist > 10.0) lobGrenade(g, e, p, dir, dist, flight_t, 2.4, ctx.spell.def, upgraded);
        },
        else => {},
    }
}
fn detonateGrenade(g: *c.Game, e: c.Entity, h: *c.comp.Hero, dyn: *c.kits.DynState) void {
    const u = c.unit(g, e) orelse return;
    const at = dyn.pt[0];
    const is_re = dyn.u[3] == 1;
    const outer_r: f32 = if (is_re) 350 else 250;
    const inner_r: f32 = if (is_re) 175 else 125;
    const e_def = &c.data.hero(h.kind).abilities[2];
    const targets = c.effect.queryCircle(g, e, u.team, at, outer_r, .{});
    g.emit(.{ .area = .{ .p = at, .dir = 0, .radius = outer_r, .a = e_def, .src = e, .variant = if (is_re) 1 else 0 } });
    for (targets.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        const du = c.unit(g, dst) orelse continue;
        const is_stun = c.posOf(g, dst).dist(at) <= inner_r + du.radius;
        _ = c.applyCc(g, e, dst, if (is_stun) .stun else .slow, if (is_stun) 1.5 else 2.0, if (is_stun) 1.0 else if (is_re) 0.50 else 0.35);
        g.hit(.{ .src = e, .dst = dst, .amount = dyn.f[9], .dtype = .magic, .flags = .{ .ability = true }, .style = e_def.style });
        dyn.u[4] +|= 1;
    }
    if (targets.len > 0) chargeAllTurrets(g, h, 100.0);
    if (dyn.u[2] > 1) {
        dyn.u[2] -= 1;
        const next_at = at.add(dyn.pt[1].mul(240.0));
        dyn.pt[0] = next_at;
        dyn.f[8] = 0.36;
        g.fx(next_at, .{ .kind = .telegraph_ring, .dur = 0.36, .radius = outer_r, .inner = inner_r, .team = u.team, .color = c.style.vfx_pal.ice });
        lobGrenade(g, e, at, dyn.pt[1], 240.0, 0.36, 1.45, e_def, true);
    } else dyn.u[2..4].* = .{ 0, 0 };
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const dyn = c.dyn(h);
    if (dyn.u[5] == 0 and h.rank[0] > 0) {
        dyn.u[5] = 1;
        c.spellbook.initCharges(h, 0, 3, 20.0, 3);
    }
    const u = c.unit(g, e) orelse return;
    const p = c.posOf(g, e);
    const st = c.st(g, e).?.*;
    dyn.u[4] = 0;
    _ = dyn.recast.tick(c.dt);
    dyn.u[6] = if (dyn.recast.active()) 1 else 0;
    if (c.tickWindow(&dyn.f[5])) {
        dyn.f[6] = 0;
        dyn.f[10..12].* = .{ 0, 0 };
    }
    if (dyn.u[1] > 0 and c.tickWindow(&dyn.f[7])) {
        dyn.u[1] -= 1;
        dyn.f[7] = 0.14;
        const sub_dmg = 27.0 + 9.0 * @as(f32, @floatFromInt(@max(@as(u8, 1), dyn.u[0]) - 1)) + 0.09 * st.ap;
        dyn.f[5] = 0.80;
        spawnRocketWave(g, e, h, dyn.pt[2], sub_dmg, &c.data.hero(h.kind).abilities[1], 1);
    }
    if (dyn.u[2] > 0) {
        dyn.f[8] -= c.dt;
        if (dyn.f[8] <= 0) detonateGrenade(g, e, h, dyn);
    }
    var q = g.w.query(&.{ .unit, .pos });
    while (q.next()) |r| {
        const ru = r.get(.unit);
        if (!ru.alive or ru.team != u.team) continue;
        const is_own = if (g.w.get(r.e, .summon)) |s| s.kind == .turret and s.owner.eql(e) else false;
        if ((ru.kind == .tower or is_own) and r.get(.pos).p.dist(p) <= 450.0 + ru.radius) {
            c.addBuff(g, e, .{ .kind = .ms, .value = 0.20, .time = 0.20 });
            break;
        }
    }
    const q_def = &c.data.hero(h.kind).abilities[0];
    for (0..4) |i| {
        const te = dyn.ent[i];
        if (te.isNone()) continue;
        if (g.aliveUnit(te) == null) {
            dyn.ent[i] = .none;
            dyn.f[i] = 0;
            continue;
        }
        const ts = g.w.get(te, .summon) orelse continue;
        const tu = c.unit(g, te) orelse continue;
        const tpos = c.posOf(g, te);
        const is_apex = ts.tag == 2;
        if (dyn.f[i] <= 100.0) {
            dyn.f[i] = @min(100.0, dyn.f[i] + (if (is_apex) @as(f32, 25.0) else @as(f32, 10.0)) * c.dt);
            if (dyn.f[i] < 100.0) continue;
            const tgt = c.effect.nearestTarget(g, e, u.team, tpos, if (is_apex) 650.0 else 525.0, .{});
            if (tgt.isNone()) continue;
            const dir = c.dirTo(tpos, c.posOf(g, tgt));
            const ang = dir.angle();
            packBeamAngle(dyn, i, ang);
            dyn.f[i] = 100.45;
            const beam_start = tpos.add(dir.mul(tu.radius));
            g.fx(beam_start, .{ .kind = .telegraph_laser, .dur = 0.45, .radius = 750.0, .width = 0, .dir = ang, .to = beam_start.add(dir.mul(750.0)), .team = u.team, .color = c.style.ui.bad, .up = if (is_apex) 0.94 else 0.68 });
            g.emit(.{ .area = .{ .p = tpos, .dir = ang, .radius = if (is_apex) 85.0 else 55.0, .a = q_def, .src = e, .variant = if (is_apex) 6 else 5 } });
            continue;
        }
        const rem = (dyn.f[i] - 100.0) - c.dt;
        dyn.f[i] = if (rem > 0) 100.0 + rem else 0;
        if (rem > 0) continue;
        const locked_ang = readBeamAngle(dyn, i);
        const beam_start = tpos.add(c.Vec2.fromAngle(locked_ang).mul(tu.radius));
        const beam_dmg: f32 = if (is_apex) 100.0 + 40.0 * @as(f32, @floatFromInt(@max(@as(u8, 1), h.rank[3]) - 1)) + 0.70 * st.ap else 40.0 + 15.0 * @as(f32, @floatFromInt(@max(@as(u8, 1), h.rank[0]) - 1)) + 0.55 * st.ap;
        for (c.effect.queryRect(g, e, u.team, beam_start, locked_ang, 750.0, if (is_apex) 65.0 else 45.0, .{}).slice()) |dst| if (!c.kits.realmIsolated(g, e, dst)) g.hit(.{ .src = e, .dst = dst, .amount = beam_dmg, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = q_def.style });
        g.emit(.{ .area = .{ .p = beam_start, .dir = locked_ang, .radius = 750.0, .a = q_def, .src = e, .variant = if (is_apex) 1 else 0 } });
    }
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (!flags.ability or flags.proc) return;
    const dyn = c.dyn(h);
    if (dyn.u[4] > 0) {
        dyn.u[4] -= 1;
        return;
    }
    if (dyn.f[5] <= 0) return;
    if (markWTarget(dyn, dst) and dyn.f[6] > 0) g.hit(.{ .src = src, .dst = dst, .amount = dyn.f[6], .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = c.data.hero(h.kind).abilities[1].style });
    if (tu.kind == .hero) chargeAllTurrets(g, h, 20.0);
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        3 => if (ctx.dist <= 900 and (ctx.ehp.hp < ctx.ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.85)) ctx.cast(ctx.p) else false,
        0 => if (ctx.dist <= 650) ctx.cast(ctx.p.add(c.dirTo(ctx.p, ctx.tp).mul(@min(ctx.dist * 0.5, 350.0)))) else false,
        2 => c.aiLead(ctx, 925 * 0.92, 0.25),
        1 => c.aiLead(ctx, 1150 * 0.92, 0.20),
        else => false,
    };
}
fn hasRing(r: *const c.Rig, outer: f32, inner: f32) bool {
    var fq = r.g.w.query(&.{.fx});
    while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == outer and fr.get(.fx).inner == inner) return true;
    return false;
}
fn goHeim(r: *c.Rig, slot: u8, x: f32, y: f32, dt: f32) void {
    r.cast(slot, .{ .x = x, .y = y });
    r.run(dt);
}
fn resetR(r: *c.Rig, h: *c.comp.Hero, slot: u8, x: f32, dt: f32) void {
    h.cd[3] = 0;
    h.cd[slot] = 0;
    r.fullMp();
    goHeim(r, 3, 6400, 7000, 0.1);
    goHeim(r, slot, x, 7000, dt);
}

test "heimerdinger P Q W E R" {
    const expect = c.std.testing.expect;
    var r = try c.Rig.init(.heimerdinger);
    defer r.deinit();
    r.maxFoe();
    const h = c.hero(r.g, r.me).?;
    const fhp = c.hp(r.g, r.foe).?;
    r.foeAt(6700, 7000);
    const base_ms = c.st(r.g, r.me).?.ms;
    const hp0 = fhp.hp;
    goHeim(&r, 0, 6500, 7000, 0.35);
    try expect(c.summon.countOwned(r.g, r.me, 1) == 1 and @abs(base_ms * 1.20 - c.st(r.g, r.me).?.ms) < 1.0 and r.hasFx(.telegraph_laser));
    r.run(0.70);
    try expect(fhp.hp < hp0);
    c.summon.killOldest(r.g, r.me, 1, 0);
    r.tick();
    r.foeAt(6800, 7000);
    r.fullMp();
    fhp.hp = fhp.max;
    const hp_w = fhp.hp;
    goHeim(&r, 1, 6800, 7000, 0.75);
    try expect(hp_w - fhp.hp > 140.0);
    goHeim(&r, 2, 6800, 7000, 0.35);
    try expect(hasRing(&r, 250, 125) and blk: {
        var pq = r.g.w.query(&.{.proj});
        while (pq.next()) |pr| if (pr.get(.proj).src.eql(r.me) and pr.get(.proj).arc_h > 0) break :blk true;
        break :blk false;
    });
    r.run(0.45);
    try expect(r.hasBuff(r.foe, .stun));
    r.run(1.5);
    h.cd[1] = 0;
    r.fullMp();
    fhp.hp = fhp.max;
    const hp_rw = fhp.hp;
    goHeim(&r, 3, 6400, 7000, 0.1);
    try expect(h.kit.dyn.u[6] == 1);
    goHeim(&r, 1, 6800, 7000, 1.2);
    try expect(hp_rw - fhp.hp > 350.0);
    resetR(&r, h, 0, 6600, 0.4);
    try expect(c.summon.countOwned(r.g, r.me, 2) == 1 and h.kit.dyn.u[6] == 0 and blk: {
        var sq = r.g.w.query(&.{.summon});
        while (sq.next()) |sr| if (sr.get(.summon).tag == 2 and sr.get(.summon).attack_vfx_slot == 0 and sr.get(.summon).attack_explode > 0) break :blk true;
        break :blk false;
    });
    resetR(&r, h, 2, 6800, 0.35);
    try expect(hasRing(&r, 350, 175));
}
