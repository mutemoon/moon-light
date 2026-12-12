const c = @import("common.zig");

const K = .{ .q_rng = @as(f32, 450.0), .q_hw = @as(f32, 75.0), .q_dur = @as(f32, 6.0), .q3_rng = @as(f32, 1050.0), .q3_spd = @as(f32, 1500.0), .q3_w = @as(f32, 110.0), .q3_dash = @as(f32, 450.0), .q3_ku = @as(f32, 0.75), .w_rng = @as(f32, 600.0), .w_ang = @as(f32, 0.70), .w_sh = @as(f32, 1.5), .e_dash = @as(f32, 300.0), .e_spd = @as(f32, 1200.0), .e_dur = @as(f32, 5.0), .e_mark = @as(f32, 701.0), .e_lethal = @as(f32, 702.0), .r_rng = @as(f32, 1000.0), .r_hw = @as(f32, 112.5), .r_ku = @as(f32, 1.0) };

pub const def: c.data.HeroDef = .{
    .name = "永恩",
    .title = "封魔剑魂",
    .role = "战士、刺客",
    .lore = "双刃在手，一刃斩魂、一刃诛魔的复苏剑客，循灵体追猎命定之敌。",
    .passive = .{ "狩人之道", "暴击率翻倍（超出100%转化为攻击力）；每第二次普攻造成50%物理与50%魔法混合伤害。" },
    .visual_base = .fiora,
    .resource = .none,
    .projectile_speed = 0,
    .base = .{ .hp = 620, .mp = 0, .hp_regen = 1.5, .ad = 60, .armor = 33, .mr = 32, .attack_speed = 0.625, .ms = 345, .range = 175 },
    .per = .{ .hp = 105, .hp_regen = 0.15, .ad = 2.0, .armor = 4.6, .mr = 2.05, .as_pct = 0.035 },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .berserkers, .botrk, .infinity_edge, .deaths_dance, .bloodthirster },
    .abilities = .{
        .{ .name = "致命钢刺", .desc = "向前突刺并叠加旋风烈斩；2层时冲刺并击出穿透旋风击飞敌人。冷却与前摇随攻速缩短。", .kind = .special, .style = .arc_slash, .cd = 4, .mana = 0, .dmg = 25, .dmg_per = 25, .ad = 1.10, .dtype = .physical, .range = K.q_rng, .radius = K.q_hw, .windup = 0.35, .recover = 0.08 },
        .{ .name = "灵魂斩裂", .desc = "大范围锥形横斩，造成最大生命值混合伤害并获得护盾；命中英雄时护盾翻倍。", .kind = .special, .style = .arc_slash, .cd = 14, .mana = 0, .dmg = 10, .dmg_per = 10, .dtype = .magic, .range = K.w_rng, .radius = K.w_ang, .windup = 0.30, .recover = 0.08 },
        .{ .name = "灵魂游离", .desc = "向前突进进入灵魂形态，获得递增移速并记录伤害；5秒后或再次施放回归灵体并引爆真实伤害。", .kind = .special, .style = .dash_strike, .cd = 22, .cd_per = 3, .mana = 0, .dtype = .true_damage, .range = K.e_dash, .windup = 0, .recover = 0.05 },
        .{ .name = "命运之锁", .desc = "短暂蓄力后沿直线闪现斩击，将沿途所有敌人拉向终点并击飞1秒。", .kind = .special, .style = .ult_control, .cd = 120, .cd_per = 20, .mana = 0, .dmg = 200, .dmg_per = 200, .dtype = .physical, .range = K.r_rng, .radius = K.r_hw, .windup = 0.75, .recover = 0.12 },
    },
};

fn bonusAd(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    const d = c.data.hero(h.kind);
    return @max(0.0, st.ad - (d.base.ad + d.per.ad * @as(f32, @floatFromInt(h.level - 1))));
}
fn scaledCd(as_pct: f32, base: f32, floor: f32, k: f32) f32 {
    return @max(floor, base * (1.0 - c.std.math.clamp(as_pct / 1.20, 0.0, 1.0) * k));
}
fn markBuff(bf: *c.comp.Buffs, src: c.Entity) ?*c.comp.Buff {
    for (&bf.list) |*bx| if (bx.kind == .stats and bx.src.eql(src) and (@abs(bx.value - K.e_mark) < 0.02 or @abs(bx.value - K.e_lethal) < 0.02)) return bx;
    return null;
}
fn setEMarkBuff(g: *c.Game, src: c.Entity, dst: c.Entity, stored: f32, rem: f32) void {
    if (rem <= 0 or g.aliveUnit(dst) == null) return;
    const bf = c.buf(g, dst) orelse return;
    const tag_val = if (stored >= (c.hp(g, dst) orelse return).hp) K.e_lethal else K.e_mark;
    if (markBuff(bf, src)) |bx| {
        bx.value = tag_val;
        bx.time = rem;
        bx.dur = K.e_dur;
    } else bf.add(.{ .kind = .stats, .value = tag_val, .time = rem, .dur = K.e_dur, .src = src });
}
fn clearEMarkBuff(g: *c.Game, src: c.Entity, dst: c.Entity) void {
    const bf = c.buf(g, dst) orelse return;
    var removed = false;
    while (markBuff(bf, src)) |bx| {
        bx.* = .{};
        removed = true;
    }
    if (removed) bf.settle();
}
fn warpPos(g: *c.Game, e: c.Entity, to: c.Vec2, face: ?f32) void {
    if (c.pos(g, e)) |p| {
        p.p = to;
        p.prev = to;
        if (face) |ang| p.face = ang;
    }
    if (c.mov(g, e)) |m| m.* = .{};
}
fn hitSplit(g: *c.Game, src: c.Entity, dst: c.Entity, amt: f32, st: c.data.Style, v0: u8) void {
    g.hit(.{ .src = src, .dst = dst, .amount = amt * 0.5, .dtype = .physical, .flags = .{ .ability = true }, .style = st, .variant = v0 });
    g.hit(.{ .src = src, .dst = dst, .amount = amt * 0.5, .dtype = .magic, .flags = .{ .ability = true }, .style = st, .variant = 99 });
}
fn snapBackE(g: *c.Game, e: c.Entity, h: *c.comp.Hero, full_cd: f32) void {
    const d = c.dyn(h);
    if (!d.recast.active()) return;
    const anchor = d.pt[0];
    const targets = d.ent;
    const marks = d.f[0..4].*;
    d.ent = @splat(.none);
    d.f[0..4].* = @splat(0);
    d.recast.reset();
    d.pt[0] = .{};
    d.f[7] = 0;
    g.fields.clearSlot(g, e, 2);
    h.cd[2] = full_cd;
    h.cd_max[2] = full_cd;
    if (c.pos(g, e)) |pos| {
        const dest = c.kits.clampPos(g, e, g.nav.snap(anchor));
        const back_dir = c.dirTo(pos.p, dest).angle();
        g.emit(.{ .area = .{ .p = pos.p, .dir = back_dir, .radius = @max(pos.p.dist(dest), 60.0), .a = &def.abilities[2], .src = e, .variant = 1 } });
        warpPos(g, e, dest, null);
        g.emit(.{ .area = .{ .p = dest, .dir = back_dir, .radius = 120.0, .a = &def.abilities[2], .src = e, .variant = 3 } });
    } else warpPos(g, e, anchor, null);
    for (targets, marks) |dst, amt| {
        if (!dst.isNone()) clearEMarkBuff(g, e, dst);
        if (g.aliveUnit(dst) != null and !c.kits.realmIsolated(g, e, dst)) {
            g.emit(.{ .area = .{ .p = c.posOf(g, dst), .dir = 0, .radius = 140.0, .a = &def.abilities[2], .src = e, .variant = 2 } });
            if (amt >= 1.0) g.hit(.{ .src = e, .dst = dst, .amount = amt, .dtype = .true_damage, .flags = .{ .proc = true }, .style = .dash_strike, .variant = 2 });
        }
    }
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    s.crit *= 2.0;
    if (s.crit > 1.0) {
        s.ad += (s.crit - 1.0) * 50.0;
        s.crit = 1.0;
    }
    const d = c.dynConst(h);
    if (d.recast.active()) s.ms *= (1.0 + (0.10 + 0.20 * c.std.math.clamp(d.recast.elapsed / K.e_dur, 0.0, 1.0)));
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    if (c.dyn(h).u[1] == 0) return .{};
    const tu = c.unit(g, target) orelse return .{};
    if (tu.kind.structure()) return .{};
    const st = c.st(g, e).?.*;
    return .{ .bonus = -st.ad * 0.5, .magic_bonus = st.ad * 0.5 * (if (st.crit >= 1.0) 1.75 + st.crit_dmg else 1.0), .hit_style = .arc_slash };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, _: c.Entity) void {
    const d = c.dyn(c.hero(g, e) orelse return);
    d.u[1] = if (d.u[1] == 0) 1 else 0;
}
pub fn castVariant(h: *const c.comp.Hero, slot: u8) u8 {
    return if (slot == 0 and c.dynConst(h).stacks.count >= 2) 1 else 0;
}
pub fn onAbilityCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8) void {
    const st = c.st(g, e).?.*;
    if (slot > 1) return;
    const cd = if (slot == 0) scaledCd(st.as_pct, 4.0, 1.33, 0.6675) else scaledCd(st.as_pct, 14.0, 6.0, 0.5715);
    h.cd[slot] = cd;
    h.cd_max[slot] = cd;
    if (slot == 0) c.dyn(h).u[0] = 1;
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    const d = c.dyn(h);
    if (slot != 2 or !d.recast.active()) return false;
    if (c.buf(g, e)) |b| if (c.effect.blocksCast(b)) return false;
    snapBackE(g, e, h, d.recast.full_cd);
    return true;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const u = c.unit(g, e).?;
    const dir = c.dirTo(pos, ctx.cursor);
    switch (ctx.slot) {
        0 => if (d.stacks.count >= 2) {
            _ = d.stacks.consume(2);
            d.u[3] = d.stacks.count;
            d.f[4] = 0.78;
            _ = c.dashUnit(g, e, .{ .cursor = ctx.cursor, .range = K.q3_dash, .speed = K.q3_spd, .wall_mode = .cross_if_landable });
            _ = c.spawnLinear(g, e, ctx.cursor, ctx.spell.def, ctx.dmg, .{ .start = pos.sub(dir.mul(20.0)), .dir = dir, .speed = K.q3_spd, .range = K.q3_rng + 20.0, .width = K.q3_w, .dtype = .physical, .pierce = true, .vfx_slot = 0, .color = c.style.vfx_pal.ice });
            g.emit(.{ .area = .{ .p = pos, .dir = dir.angle(), .radius = K.q3_dash, .a = ctx.spell.def, .src = e, .variant = 1 } });
        } else {
            if (c.rectHit(g, e, pos, dir.angle(), K.q_rng, K.q_hw, ctx.spell.def, ctx.dmg, .{}) > 0) _ = d.stacks.add(2, K.q_dur);
            d.u[3] = d.stacks.count;
            g.emit(.{ .area = .{ .p = pos, .dir = dir.angle(), .radius = K.q_rng, .a = ctx.spell.def, .src = e, .variant = 0 } });
        },
        1 => {
            d.f[5] = g.time;
            const targets = c.effect.queryCone(g, e, u.team, pos, dir.angle(), K.w_rng, K.w_ang, .{});
            const pct = 0.08 + 0.01 * @as(f32, @floatFromInt(ctx.spell.rank -| 1));
            const flat = 10.0 * @as(f32, @floatFromInt(ctx.spell.rank));
            var hero_hits: u8 = 0;
            for (targets.slice()) |dst| if (!c.kits.realmIsolated(g, e, dst)) {
                hitSplit(g, e, dst, flat + c.hp(g, dst).?.max * pct, .arc_slash, 1);
                if (c.unit(g, dst).?.kind == .hero) hero_hits += 1;
            };
            if (targets.len > 0) {
                var shield = c.effect.levelLerp(h.level, 40.0, 95.0) + 0.65 * bonusAd(h, ctx.stats);
                if (hero_hits > 0) shield *= 2.0 + 0.25 * @as(f32, @floatFromInt(hero_hits - 1));
                c.shieldUnit(g, e, shield, K.w_sh);
                d.f[6] = K.w_sh;
            }
            g.emit(.{ .area = .{ .p = pos, .dir = dir.angle(), .radius = K.w_rng, .a = ctx.spell.def, .src = e } });
        },
        2 => {
            d.pt[0] = pos;
            d.u[2] = ctx.spell.rank;
            d.f[7] = K.e_dur;
            d.ent = @splat(.none);
            d.f[0..4].* = @splat(0);
            d.recast.arm(h.cd[2], K.e_dur, 2);
            h.cd[2] = 0;
            g.fields.clearSlot(g, e, 2);
            if (c.spawnZone(g, e, pos, 65.0, K.e_dur, .{ .dtype = .true_damage, .slot = 2 })) |fz| fz.dir = dir.angle();
            if (g.fields.spawnTether(e, e, u.team, pos, 0, K.e_dur, 0, .true_damage)) |tidx| {
                g.fields.list[tidx].slot = 2;
                g.fields.list[tidx].resolve_pull = false;
            }
            _ = c.dashUnit(g, e, .{ .cursor = ctx.cursor, .range = K.e_dash, .speed = K.e_spd, .wall_mode = .cross_if_landable });
            g.emit(.{ .area = .{ .p = pos, .dir = dir.angle(), .radius = K.e_dash, .a = ctx.spell.def, .src = e, .variant = 0 } });
        },
        3 => {
            d.f[5] = g.time;
            const targets = c.effect.queryRect(g, e, u.team, pos, dir.angle(), K.r_rng, K.r_hw, .{});
            var max_hero_d: f32 = -1.0;
            for (targets.slice()) |dst| if (c.unit(g, dst).?.kind == .hero) {
                max_hero_d = @max(max_hero_d, c.posOf(g, dst).sub(pos).dot(dir));
            };
            const blink_d = if (max_hero_d >= 0) @min(K.r_rng, max_hero_d + 150.0) else K.r_rng;
            const blink_to = c.kits.clampPos(g, e, g.nav.snap(pos.add(dir.mul(blink_d))));
            const pull_pt = pos.add(dir.mul(@max(0.0, blink_d - 120.0)));
            const total = 200.0 * @as(f32, @floatFromInt(ctx.spell.rank)) + 0.80 * bonusAd(h, ctx.stats);
            for (targets.slice()) |dst| if (!c.kits.realmIsolated(g, e, dst)) {
                hitSplit(g, e, dst, total, .ult_control, 0);
                _ = c.applyCc(g, e, dst, .knockup, K.r_ku, 0);
                const pull_dist = c.posOf(g, dst).dist(pull_pt);
                if (pull_dist > 60.0) c.displaceUnit(g, dst, pull_pt, -@min(650.0, pull_dist));
            };
            warpPos(g, e, blink_to, dir.angle());
            g.emit(.{ .area = .{ .p = pos, .dir = dir.angle(), .radius = blink_d, .a = ctx.spell.def, .src = e, .variant = 1 } });
            g.emit(.{ .area = .{ .p = pull_pt, .dir = dir.angle(), .radius = 260.0, .a = ctx.spell.def, .src = e, .variant = 2 } });
        },
        else => {},
    }
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    const d = c.dyn(h);
    if (flags.ability and !flags.proc and !tu.kind.structure() and d.f[4] > 0 and g.time != d.f[5]) _ = c.applyCc(g, src, dst, .knockup, K.q3_ku, 0);
    if (!d.recast.active() or tu.kind.structure() or dealt <= 0) return;
    const add = dealt * (0.25 + 0.025 * @as(f32, @floatFromInt((if (d.u[2] > 0) d.u[2] else @max(1, h.rank[2])) -| 1)));
    if (add <= 0) return;
    var free_idx: ?usize = null;
    var min_idx: usize = 0;
    var min_val: f32 = c.std.math.floatMax(f32);
    for (0..4) |i| {
        if (d.ent[i].eql(dst)) {
            d.f[i] += add;
            return setEMarkBuff(g, src, dst, d.f[i], d.recast.timer);
        }
        if (d.ent[i].isNone() and free_idx == null) free_idx = i;
        if (d.f[i] < min_val) {
            min_val = d.f[i];
            min_idx = i;
        }
    }
    const idx = free_idx orelse min_idx;
    if (!d.ent[idx].isNone() and !d.ent[idx].eql(dst)) clearEMarkBuff(g, src, d.ent[idx]);
    d.ent[idx] = dst;
    d.f[idx] = add;
    setEMarkBuff(g, src, dst, add, d.recast.timer);
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[0] == 1) {
        d.u[0] = 0;
        if (h.cast.slot == 0) {
            const saved = @max(0.0, 0.35 - @max(0.133, 0.35 - c.st(g, e).?.*.as_pct * 0.18));
            h.cast.t = @max(0.0, h.cast.t - saved);
            h.cast_lock = @max(0.0, h.cast_lock - saved);
        }
    }
    if (h.cast.slot < 4 and h.cast.t > 0) {
        if (d.u[4] == 0) {
            d.u[4] = 1;
            const my_p = c.posOf(g, e);
            const c_dir = c.dirTo(my_p, h.cast.at);
            const dur = h.cast.t + c.dt;
            if (h.cast.slot == 1) {
                g.fx(my_p, .{ .kind = .telegraph_cone, .dur = dur, .radius = K.w_rng, .width = K.w_ang, .dir = c_dir.angle(), .team = c.teamOf(g, e), .color = c.style.vfx_pal.blood });
            } else if (h.cast.slot == 0 or h.cast.slot == 3) {
                const len = if (h.cast.slot == 3) K.r_rng else if (h.cast.cast_variant == 1) K.q3_rng else K.q_rng;
                const hw = if (h.cast.slot == 3) K.r_hw else if (h.cast.cast_variant == 1) K.q3_w else K.q_hw;
                g.fx(my_p, .{ .kind = .telegraph_rect, .dur = dur, .radius = len, .width = hw, .dir = c_dir.angle(), .to = my_p.add(c_dir.mul(len)), .team = c.teamOf(g, e), .color = if (h.cast.slot == 3) c.style.vfx_pal.rose else c.style.vfx_pal.ice });
            }
        }
        d.u[5] = @intFromBool(h.cast.slot == 3);
    } else d.u[4..6].* = .{ 0, 0 };
    d.stacks.tick(c.dt);
    d.u[3] = d.stacks.count;
    c.tickDown(&d.f[4], c.dt);
    if (d.f[6] > 0) {
        c.tickDown(&d.f[6], c.dt);
        if (c.buf(g, e)) |bf| if (!bf.has(.shield)) {
            d.f[6] = 0;
        };
    }
    if (d.recast.tick(c.dt)) |full_cd| {
        d.recast.stage = 1;
        d.recast.timer = c.dt;
        snapBackE(g, e, h, full_cd);
    } else if (d.recast.active()) {
        d.f[7] = d.recast.timer;
        for (0..4) |i| if (!d.ent[i].isNone() and d.f[i] > 0) setEMarkBuff(g, e, d.ent[i], d.f[i], d.recast.timer);
    } else d.f[7] = 0;
}

const t = c.std.testing;
fn goYone(r: *c.Rig, slot: u8, at: ?c.Vec2, sec: f32) void {
    r.cast(slot, at orelse r.foePos());
    if (sec == 0) r.tick() else r.run(sec);
}
fn hasYoneField(r: *const c.Rig, kind: ?c.field.Kind) bool {
    for (r.g.fields.list) |fld| if (fld.owner.eql(r.me) and fld.slot == 2 and fld.left > 0 and (kind == null or fld.kind == kind.?)) return true;
    return false;
}
fn resetYone(r: *c.Rig, fhp: *c.comp.Health, spot: c.Vec2, dx: f32) void {
    fhp.hp = fhp.max;
    r.meAt(spot.x, spot.y);
    r.foeAt(spot.x + dx, spot.y);
}
test "yone kit" {
    var r = try c.Rig.init(.yone);
    defer r.deinit();
    r.maxFoe();
    const spot: c.Vec2 = .{ .x = 7000, .y = 7000 };
    const h = c.hero(r.g, r.me).?;
    const fhp = c.hp(r.g, r.foe).?;
    resetYone(&r, fhp, spot, 150);
    r.g.giveGold(r.me, 5000, null);
    r.g.command(r.me, .{ .buy = .infinity_edge });
    r.tick();
    try t.expect(c.st(r.g, r.me).?.crit >= 0.49);
    r.attack(r.foe);
    r.run(1.5);
    resetYone(&r, fhp, spot, 220);
    goYone(&r, 0, null, 0);
    try t.expect(r.hasFx(.telegraph_rect));
    r.run(0.5);
    try t.expectEqual(@as(u8, 1), c.dynConst(h).stacks.count);
    for ([2]struct { dx: f32, sec: f32, exp_stk: u8, var0: u8, ku: bool }{
        .{ .dx = 220, .sec = 0.5, .exp_stk = 2, .var0 = 1, .ku = false },
        .{ .dx = 550, .sec = 0.7, .exp_stk = 0, .var0 = 0, .ku = true },
    }) |step| {
        h.cd[0] = 0;
        r.foeAt(spot.x + step.dx, spot.y);
        goYone(&r, 0, null, step.sec);
        try t.expect(c.dynConst(h).stacks.count == step.exp_stk and castVariant(h, 0) == step.var0 and (!step.ku or r.hasBuff(r.foe, .knockup)));
    }
    resetYone(&r, fhp, spot, 250);
    var hp0 = fhp.hp;
    goYone(&r, 1, null, 0);
    try t.expect(r.hasFx(.telegraph_cone));
    r.run(0.45);
    try t.expect(fhp.hp < hp0 and c.hp(r.g, r.me).?.shield > 100.0 and c.dynConst(h).f[6] > 0.0);
    goYone(&r, 2, null, 0.35);
    try t.expect(c.dynConst(h).recast.active() and hasYoneField(&r, .ground_zone) and hasYoneField(&r, .tether));
    r.attack(r.foe);
    r.run(0.8);
    try t.expect(r.hasBuff(r.foe, .stats));
    hp0 = fhp.hp;
    goYone(&r, 2, spot, 0.15);
    try t.expect(!c.dynConst(h).recast.active() and r.myPos().dist(spot) < 80.0 and fhp.hp < hp0 and !hasYoneField(&r, null));
    for (c.buf(r.g, r.foe).?.list) |bx| try t.expect(!(bx.kind == .stats and bx.src.eql(r.me)));
    resetYone(&r, fhp, spot, 400);
    hp0 = fhp.hp;
    goYone(&r, 3, spot.add(.{ .x = 800, .y = 0 }), 0);
    var fq_r = r.g.w.query(&.{.fx});
    try t.expect(while (fq_r.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_rect and fr.get(.fx).radius == K.r_rng) break true;
    } else false);
    r.run(0.95);
    try t.expect(fhp.hp < hp0 and r.hasBuff(r.foe, .knockup) and r.myPos().x > spot.x + 450.0);
}
