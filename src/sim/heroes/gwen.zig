const c = @import("common.zig");
pub const def: c.data.HeroDef = .{
    .name = "格温",
    .title = "灵罗娃娃",
    .role = "魔法 · 战士/刺客",
    .lore = "银剪裁雾，金针引线；灵罗娃娃以圣光迷雾护身，千刃剪碎一切阻拦。",
    .passive = .{ "千刃", "普攻与技能附带目标最大生命值魔法伤害，命中英雄时回复造成伤害的 50%" },
    .base = .{ .hp = 620, .mp = 330, .hp_regen = 1.8, .mp_regen = 1.6, .ad = 63, .armor = 36, .mr = 32, .attack_speed = 0.69, .ms = 340, .range = 150 },
    .per = .{ .hp = 109, .mp = 40, .hp_regen = 0.18, .mp_regen = 0.14, .ad = 3.0, .armor = 4.9, .mr = 2.05, .as_pct = 0.0225 },
    .projectile_speed = 0,
    .visual_base = .fiora,
    .resource = .mana,
    .abilities = .{
        .{ .name = "剪刀连击", .desc = "消耗普攻积攒的层数连剪 2-6 次，最后一剪造成高额伤害；中轴线半数转为真实伤害", .kind = .special, .style = .arc_slash, .cd = 6.5, .cd_per = 0.75, .mana = 40, .dmg = 10, .dmg_per = 3.5, .ap = 0.05, .dtype = .magic, .range = 450, .radius = 0.55, .windup = 0.45, .recover = 0.10 },
        .{ .name = "圣光迷雾", .desc = "召唤圣光迷雾持续 4 秒，身处其中获得双抗与移速加成，且圈外敌人无法选取或伤害自身", .kind = .special, .style = .wall_field, .cd = 22, .cd_per = 1, .mana = 60, .radius = 450, .windup = 0, .recover = 0, .buff_dur = 4.0 },
        .{ .name = "踏跳斩", .desc = "向前突进并强化 4 秒内普攻，获得攻速、额外射程与附带魔法伤害；首击命中返还半数冷却", .kind = .special, .style = .dash_strike, .cd = 13, .cd_per = 0.5, .mana = 35, .dmg = 15, .dmg_per = 0, .ap = 0.20, .dtype = .magic, .range = 400, .speed = 1350, .windup = 0, .recover = 0.05 },
        .{ .name = "穿针引线", .desc = "6 秒内最多激活三次，依次射出 1/3/5 枚穿透针刺造成魔法伤害与减速，并触发千刃", .kind = .special, .style = .ult_burst, .cd = 120, .cd_per = 20, .mana = 100, .dmg = 30, .dmg_per = 20, .ap = 0.10, .dtype = .magic, .range = 1350, .radius = 70, .speed = 1800, .windup = 0.20, .recover = 0.10, .cc = .slow, .cc_amt = 0.45, .cc_dur = 1.5 },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .boots, .riftmaker, .ionian_boots, .rabadons, .zhonyas, .void_staff, .liandrys },
};

fn applyThousandCuts(g: *c.Game, src: c.Entity, dst: c.Entity, st: c.data.Stats) void {
    const tu = c.unit(g, dst) orelse return;
    if (!tu.alive or tu.kind.structure() or !g.targetable(dst, c.teamOf(g, src))) return;
    if (c.kits.blocksDamage(g, dst, src) or c.kits.realmIsolated(g, src, dst)) return;
    const thp = c.hp(g, dst) orelse return;
    var raw = thp.max * (0.01 + 0.00006 * st.ap);
    if (tu.kind.wild()) raw = @min(raw, 10.0 + 0.15 * st.ap);
    if (raw <= 0) return;
    g.hit(.{ .src = src, .dst = dst, .amount = raw, .dtype = .magic, .flags = .{ .proc = true }, .style = .arc_slash });
    if (tu.kind == .hero) {
        var dst_st = (c.st(g, dst) orelse return).*;
        dst_st.mr = @max(0.0, dst_st.mr - c.items.flatMagicPen(c.hero(g, src)));
        _ = c.healUnit(g, src, src, c.combat.mitigate(raw, .magic, st, dst_st) * c.kits.damageMult(g, dst, .magic) * 0.50);
    }
}
fn deliverQSnip(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[5] == 0) return;
    const is_final = d.u[5] == 1;
    const snip_variant: u8 = if (is_final) 2 else @intCast(d.u[5] % 2);
    d.u[5] -= 1;
    d.f[2] = if (d.u[5] > 0) 0.065 else 0;
    const a = &def.abilities[0];
    const p = c.posOf(g, e);
    const angle = d.f[3];
    const dir = c.Vec2.fromAngle(angle);
    const perp = c.Vec2.init(-dir.y, dir.x);
    const dmg = if (is_final) d.f[5] else d.f[4];
    for (c.effect.queryCone(g, e, c.teamOf(g, e), p, angle, a.range, a.radius, .{}).slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        const du = c.unit(g, dst) orelse continue;
        if (@abs(c.posOf(g, dst).sub(p).dot(perp)) <= 65.0 + du.radius) {
            g.hit(.{ .src = e, .dst = dst, .amount = dmg * 0.5, .dtype = .magic, .flags = .{ .ability = true }, .style = a.style });
            g.hit(.{ .src = e, .dst = dst, .amount = dmg * 0.5, .dtype = .true_damage, .flags = .{ .ability = true, .proc = true }, .style = a.style });
        } else g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = a.style });
    }
    g.emit(.{ .area = .{ .p = p, .dir = angle, .radius = a.range, .a = a, .src = e, .left = d.u[5], .variant = snip_variant } });
}
fn fireNeedles(g: *c.Game, src: c.Entity, cursor: c.Vec2, a: *const c.data.Ability, dmg: f32, count: u8, vfx_variant: u8) void {
    const base_angle = c.dirTo(c.posOf(g, src), cursor).angle();
    const half: f32 = @as(f32, @floatFromInt(count - 1)) * 0.5;
    for (0..count) |i| {
        const dir = c.Vec2.fromAngle(base_angle + (@as(f32, @floatFromInt(i)) - half) * 0.065);
        _ = c.spawnLinear(g, src, cursor, a, dmg, .{ .dir = dir, .pierce = true, .size = 32, .vfx_variant = vfx_variant, .vfx_slot = 3 });
    }
}
fn emitRTelegraph(g: *c.Game, e: c.Entity, pos: c.Vec2, dir_ang: f32, dur: f32) void {
    const a = &def.abilities[3];
    g.fx(pos, .{ .kind = .telegraph_rect, .dur = dur, .radius = a.range, .width = a.radius, .dir = dir_ang, .to = pos.add(c.Vec2.fromAngle(dir_ang).mul(a.range)), .team = c.teamOf(g, e), .color = c.style.vfx_pal.ice });
}
fn repositionMist(g: *c.Game, e: c.Entity, d: *c.kits.DynState, p: c.Vec2) void {
    d.u[7] = 1;
    d.pt[0] = p;
    d.u[1] = 1;
    for (&g.fields.list) |*f| if (f.kind == .ground_zone and f.slot == 1 and f.owner.eql(e) and f.left > 0) {
        f.p = p;
    };
    g.emit(.{ .area = .{ .p = p, .dir = 0, .radius = 450.0, .a = &def.abilities[1], .src = e, .variant = 1 } });
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const p = c.posOf(g, e);
    const team = c.teamOf(g, e);
    d.stacks.tick(c.dt);
    if (d.recast.tick(c.dt)) |_| d.u[6] = 0;
    if (h.cast.slot == 0) {
        if (d.f[10] == 0) {
            d.f[10] = 1;
            const a = &def.abilities[0];
            const q_ang = c.dirTo(p, h.cast.at).angle();
            const dur = h.cast.t + c.dt;
            g.fx(p, .{ .kind = .telegraph_cone, .dur = dur, .radius = a.range, .width = a.radius, .dir = q_ang, .team = team, .color = c.style.vfx_pal.ice });
            g.fx(p, .{ .kind = .telegraph_rect, .dur = dur, .radius = a.range, .width = 65.0, .dir = q_ang, .to = p.add(c.Vec2.fromAngle(q_ang).mul(a.range)), .team = team, .color = c.style.moon });
        }
    } else d.f[10] = 0;
    if (h.cast.slot == 3) {
        if (d.f[11] == 0) {
            d.f[11] = 1;
            emitRTelegraph(g, e, p, c.dirTo(p, h.cast.at).angle(), h.cast.t + c.dt);
        }
    } else d.f[11] = 0;
    if (d.f[6] > 0) {
        if ((c.unit(g, e) == null or !c.unit(g, e).?.alive) or (c.buf(g, e) != null and c.effect.blocksCast(c.buf(g, e).?))) {
            d.f[6] = 0;
            d.f[9] = 0;
        } else if (c.tickWindow(&d.f[6])) {
            const count: u8 = @intFromFloat(@round(d.f[9]));
            const dir = d.f[7];
            const sp = c.spellbook.resolveSlot(h, 3);
            const vfx_var: u8 = if (count == 3) 1 else 2;
            g.emit(.{ .release = .{ .src = e, .slot = 3, .p = p, .dir = dir, .a = sp.def, .variant = vfx_var } });
            fireNeedles(g, e, p.add(c.Vec2.fromAngle(dir).mul(500.0)), sp.def, d.f[8], count, vfx_var);
            d.u[6] = if (count == 3) 5 else 0;
        }
    }
    if (d.u[0] == 1) {
        if (c.tickWindow(&d.f[0])) {
            d.u[0..2].* = .{ 0, 0 };
            d.u[7] = 0;
            g.fields.clearSlot(g, e, 1);
        } else if (p.dist(d.pt[0]) > 450.0) {
            if (d.u[7] == 0) repositionMist(g, e, d, p) else d.u[1] = 0;
        } else d.u[1] = 1;
    }
    if (d.f[1] > 0) {
        if (d.u[4] == 2) if (c.mov(g, e)) |mv| if (mv.dash_t <= 0) {
            d.u[4] = 1;
            g.emit(.{ .area = .{ .p = p, .dir = if (c.pos(g, e)) |ps| ps.face else 0, .radius = 180.0, .a = &def.abilities[2], .src = e, .variant = 2 } });
        };
        if (c.tickWindow(&d.f[1])) d.u[4] = 0;
    }
    if (d.u[5] > 0) {
        if (c.buf(g, e)) |b| if (b.has(.stasis)) {
            d.u[5] = 0;
            d.f[2] = 0;
            return;
        };
        if (c.tickWindow(&d.f[2])) deliverQSnip(g, e, h);
    }
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.u[0] == 1 and d.u[1] == 1) {
        const resist = 22.0 + 2.0 * @as(f32, @floatFromInt(c.rankIdx(d.u[2], 5))) + 0.07 * s.ap;
        s.armor += resist;
        s.mr += resist;
        s.ms *= 1.15;
    }
    if (d.f[1] > 0) s.as_pct += ([5]f32{ 0.20, 0.35, 0.50, 0.65, 0.80 })[c.rankIdx(d.u[3], 5)];
}
pub fn extraRange(h: *const c.comp.Hero) f32 {
    return if (c.dynConst(h).f[1] > 0) 75.0 else 0.0;
}
pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[1] > 0;
}
pub fn untargetable(g: *const c.Game, e: c.Entity, h: *const c.comp.Hero) bool {
    const d = c.dynConst(h);
    if (d.u[0] == 0 or d.u[1] == 0) return false;
    const u = c.unit(g, e) orelse return false;
    for (g.heroes[1 - u.team]) |fe| if (c.unit(g, fe)) |fu| if (fu.alive and c.posOf(g, fe).dist(d.pt[0]) <= 450.0) return false;
    return true;
}
pub fn blocksDamage(g: *const c.Game, _: c.Entity, h: *const c.comp.Hero, src: c.Entity) bool {
    const d = c.dynConst(h);
    if (d.u[0] == 0 or d.u[1] == 0 or src.isNone()) return false;
    return (c.pos(g, src) orelse return false).p.dist(d.pt[0]) > 450.0;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    return if (c.dynConst(h).f[1] <= 0) .{} else .{ .magic_bonus = 15.0 + 0.20 * c.statsOf(g, e).ap, .hit_style = .dash_strike };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    const d = c.dyn(h);
    _ = d.stacks.add(4, 6.0);
    if (d.f[1] > 0) {
        if (d.u[4] >= 1) {
            d.u[4] = 0;
            h.cd[2] *= 0.50;
        }
        const p = c.posOf(g, e);
        g.emit(.{ .area = .{ .p = p, .dir = c.dirTo(p, c.posOf(g, target)).angle(), .radius = 225.0, .a = &def.abilities[2], .src = e, .variant = 1 } });
    }
    applyThousandCuts(g, e, target, c.statsOf(g, e));
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, _: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (flags.ability and !flags.proc and !tu.kind.structure()) applyThousandCuts(g, src, dst, c.statsOf(g, src));
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    const d = c.dyn(h);
    if (slot == 1) {
        if (d.u[0] != 1 or d.u[7] != 0) return false;
        repositionMist(g, e, d, c.posOf(g, e));
        return true;
    }
    if (slot != 3 or !d.recast.active()) return false;
    if (c.buf(g, e)) |b| if (c.effect.blocksCast(b)) return false;
    if (h.cast.slot < 4 or h.cast_lock > 0 or d.f[6] > 0) {
        h.queued = .{ .slot = slot, .at = cursor, .until = g.time + 0.35 };
        return true;
    }
    const stage = d.recast.advance(6.0);
    const sp = c.spellbook.resolveSlot(h, 3);
    const p = c.posOf(g, e);
    const dir_ang = c.dirTo(p, cursor).angle();
    if (c.pos(g, e)) |pc| pc.face = dir_ang;
    h.cast_lock = 0.30;
    d.f[6..10].* = .{ 0.20, dir_ang, c.spellbook.computeDamage(sp, c.statsOf(g, e)), @floatFromInt(if (stage == 1) @as(u8, 3) else @as(u8, 5)) };
    g.emit(.{ .cast = .{ .src = e, .slot = 3, .p = p, .dir = dir_ang, .a = sp.def, .variant = stage } });
    emitRTelegraph(g, e, p, dir_ang, 0.20 + c.dt);
    return true;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const p = c.posOf(ctx.g, ctx.e);
    switch (ctx.spell.origin_slot) {
        0 => {
            const bonus = d.stacks.consume(4);
            d.f[3..6].* = .{ c.dirTo(p, ctx.cursor).angle(), ctx.dmg, ([5]f32{ 60, 85, 110, 135, 160 })[c.rankIdx(ctx.spell.rank, 5)] + 0.35 * ctx.stats.ap };
            d.u[5] = 2 + bonus;
            deliverQSnip(ctx.g, ctx.e, ctx.h);
        },
        1 => {
            d.pt[0] = p;
            d.f[0] = 4.0;
            d.u[0..3].* = .{ 1, 1, ctx.spell.rank };
            d.u[7] = 0;
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 1);
            _ = c.spawnZone(ctx.g, ctx.e, p, 450.0, 4.0, .{ .slot = 1 });
        },
        2 => {
            _ = c.dashUnit(ctx.g, ctx.e, .{ .cursor = ctx.cursor, .range = ctx.spell.def.range, .speed = ctx.spell.def.speed, .wall_mode = .cross_if_landable });
            if (c.atk(ctx.g, ctx.e)) |at| at.cd = 0;
            d.f[1] = 4.0;
            d.u[3..5].* = .{ ctx.spell.rank, 2 };
        },
        3 => {
            fireNeedles(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, ctx.dmg, 1, 0);
            d.recast.arm(ctx.spell.def.cooldown(ctx.spell.rank, ctx.stats), 6.0, 3);
            d.u[6] = 3;
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const d = c.dynConst(ctx.h);
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        0 => if (d.stacks.count >= 2 or ctx.dist <= 280) c.aiLead(ctx, ctx.a.range * 0.88, 0.1) else false,
        1 => if (d.u[0] == 0 and ctx.dist <= 600 and (my_hp.hp < my_hp.max * 0.80 or ctx.dist > ctx.st.range + 100)) ctx.cast(ctx.p) else false,
        2 => c.aiBand(ctx, ctx.st.range * 0.5, ctx.a.range + ctx.st.range + 75.0, ctx.tp),
        3 => if (d.recast.active()) c.aiLead(ctx, ctx.a.range * 0.92, 0.2) else if (ctx.ehp.hp < ctx.ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.75) c.aiLead(ctx, ctx.a.range * 0.90, 0.2) else false,
        else => false,
    };
}
fn go(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}
fn prepFoe(r: *c.Rig, dx: f32) f32 {
    r.foeAt(r.myPos().x + dx, r.myPos().y);
    r.run(0.05);
    r.fullMp();
    const fhp = c.hp(r.g, r.foe).?;
    fhp.hp = fhp.max;
    return fhp.hp;
}
fn hitFoe(r: *c.Rig) void {
    r.attack(r.foe);
    r.run(0.45);
    r.stop();
}

test "gwen P Q W E R" {
    const expect = c.std.testing.expect;
    var r = try c.Rig.init(.gwen);
    defer r.deinit();
    r.maxFoe();
    const h = c.hero(r.g, r.me).?;
    const php = c.hp(r.g, r.me).?;
    const fhp = c.hp(r.g, r.foe).?;
    var hp_prev = prepFoe(&r, 500);
    go(&r, 3, r.foePos(), 0.10);
    try expect(r.hasFx(.telegraph_rect));
    for ([_]struct { sec: f32, drop: f32, active: bool, cnt: u8, slow: bool }{
        .{ .sec = 0.55, .drop = 40.0, .active = true, .cnt = 3, .slow = true },
        .{ .sec = 0.65, .drop = 120.0, .active = true, .cnt = 5, .slow = false },
        .{ .sec = 0.65, .drop = 200.0, .active = false, .cnt = 0, .slow = false },
    }) |st| {
        if (!st.slow) r.cast(3, r.foePos());
        r.run(st.sec);
        try expect(fhp.hp < hp_prev - st.drop and (!st.slow or r.hasBuff(r.foe, .slow)) and c.dynConst(h).recast.active() == st.active and c.dynConst(h).u[6] == st.cnt);
        hp_prev = fhp.hp;
    }
    r.run(1.6);
    const hp_q = prepFoe(&r, 220);
    for (0..4) |_| {
        _ = c.dyn(h).stacks.add(4, 6.0);
    }
    try expect(c.dynConst(h).stacks.count == 4);
    go(&r, 0, r.foePos(), 0.10);
    try expect(r.hasFx(.telegraph_cone) and blk: {
        var fq = r.g.w.query(&.{.fx});
        while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect and fr.get(.fx).width == 65.0) break :blk true;
        break :blk false;
    });
    r.run(0.85);
    try expect(c.dynConst(h).stacks.count == 0 and fhp.hp < hp_q - 200.0);
    _ = prepFoe(&r, 450);
    const p_e0 = r.myPos();
    const as0 = c.st(r.g, r.me).?.as_pct;
    go(&r, 2, r.foePos(), 0.40);
    try expect(r.myPos().dist(p_e0) > 200.0 and extraRange(h) >= 75.0 and c.st(r.g, r.me).?.as_pct >= as0 + 0.79);
    const cd0 = h.cd[2];
    hitFoe(&r);
    try expect(h.cd[2] < cd0 * 0.65);
    r.run(4.0);
    const fhp_p0 = prepFoe(&r, 120);
    php.hp = php.max * 0.5;
    const hp_p0 = php.hp;
    hitFoe(&r);
    r.run(0.05);
    try expect(fhp.hp < fhp_p0 - 50.0 and php.hp > hp_p0 + 5.0 and c.dynConst(h).stacks.count >= 1);
    _ = prepFoe(&r, 650);
    const w0 = r.myPos();
    const base_armor = c.st(r.g, r.me).?.armor;
    const base_mr = c.st(r.g, r.me).?.mr;
    go(&r, 1, w0, 0.05);
    try expect(c.st(r.g, r.me).?.armor >= base_armor + 29.0 and c.st(r.g, r.me).?.mr >= base_mr + 29.0 and untargetable(r.g, r.me, h) and blocksDamage(r.g, r.me, h, r.foe) and for (r.g.fields.list) |f| {
        if (f.kind == .ground_zone and f.slot == 1 and f.owner.eql(r.me) and f.left > 0) break true;
    } else false);
    r.foeAt(w0.x + 150, w0.y);
    try expect(!untargetable(r.g, r.me, h) and !blocksDamage(r.g, r.me, h, r.foe));
    const w1 = w0.add(.{ .x = 500, .y = 500 });
    r.meAt(w1.x, w1.y);
    try expect(c.dynConst(h).u[7] == 1 and c.dynConst(h).pt[0].dist(w1) < 1.0 and untargetable(r.g, r.me, h));
}
