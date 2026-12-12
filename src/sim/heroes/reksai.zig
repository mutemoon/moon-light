const c = @import("common.zig");

const K = .{ .marks = @as(usize, 3), .fury_cap = @as(f32, 100.0), .fury_hit = @as(f32, 25.0), .fury_idle = @as(f32, 5.0), .fury_decay = @as(f32, 20.0), .fury_drain = @as(f32, 33.3334), .mark_dur = @as(f32, 5.0), .prey_val = @as(f32, 51.0), .tremor_r = @as(f32, 1500.0), .tremor_iv = @as(f32, 0.65), .unburrow_r = @as(f32, 225.0), .bite_r = @as(f32, 225.0), .q_r = @as(f32, 325.0), .tun_r = @as(f32, 800.0), .tun_spd = @as(f32, 1100.0), .tun_rad = @as(f32, 75.0), .tun_dur = @as(f32, 120.0), .max_tun = @as(usize, 8), .tag_tun = @as(u8, 1), .r_range = @as(f32, 1500.0), .r_dive = @as(f32, 0.55), .r_leap = @as(f32, 0.24) };

pub const def: c.data.HeroDef = .{
    .name = "雷克塞",
    .title = "虚空遁地兽",
    .role = "战士 · 打野",
    .lore = "潜行于虚空沙海的掠食巨兽，循震动而动，破土夺命。",
    .passive = .{ "虚空之怒", "攻击与技能命中积攒怒气（上限100）；潜地时消耗怒气治疗 9%–21% 最大生命值" },
    .base = .{ .hp = 640, .mp = 100, .hp_regen = 1.6, .mp_regen = 0, .ad = 64, .armor = 36, .mr = 32, .attack_speed = 0.67, .ms = 340, .range = 175 },
    .per = .{ .hp = 104, .mp = 0, .hp_regen = 0.15, .mp_regen = 0, .ad = 3.8, .armor = 4.4, .mr = 2.05, .as_pct = 0.025 },
    .projectile_speed = 0,
    .color = c.style.vfx_pal.violet,
    .visual_base = .sett,
    .resource = .fury,
    .abilities = .{
        .{ .name = "女皇之怒", .desc = "重置普攻并强化接下来 3 次普攻，提供 35% 攻速并造成额外 30/35/40/45/50% AD 范围物理伤害", .kind = .special, .style = .arc_slash, .color = c.style.vfx_pal.violet, .cd = 4.0, .cd_per = 0.5, .mana = 0, .dmg = 0, .ad = 0.30, .dtype = .physical, .range = K.q_r, .radius = K.q_r, .windup = 0, .recover = 0 },
        .{ .name = "潜土", .desc = "潜入地下获得 5/10/15/20/25 移速加成，感知 1500 码内移动的敌人并消耗怒气治疗", .kind = .special, .style = .buff_haste, .color = c.style.vfx_pal.shadow, .cd = 4.0, .cd_per = 0, .mana = 0, .range = K.tremor_r, .radius = K.unburrow_r, .windup = 0, .recover = 0.10 },
        .{ .name = "狂野之咬", .desc = "撕咬目标造成 80/108/136/164/192 (+64% 额外AD) 物理伤害；满怒消耗全部怒气造成 125% 真实伤害", .kind = .special, .style = .bolt_phys, .color = c.style.vfx_pal.magenta, .cd = 6.0, .cd_per = 0, .mana = 0, .dmg = 80, .dmg_per = 28, .ad = 0.64, .dtype = .physical, .range = K.bite_r, .radius = K.bite_r, .windup = 0.14, .recover = 0.10 },
        .{ .name = "虚空冲刺", .desc = "冲向带有「猎物标记」的目标，落地造成 150/250/350 (+100% 额外AD) (+15/20/25% 目标最大生命值) 物理伤害", .kind = .special, .style = .ult_burst, .color = c.style.vfx_pal.ice, .cd = 120.0, .cd_per = 20.0, .mana = 0, .dmg = 150, .dmg_per = 100, .ad = 1.0, .dtype = .physical, .range = K.r_range, .radius = 250, .windup = 0.15, .recover = 0.10 },
    },
    .alt_abilities = .{
        .{ .name = "猎物搜寻", .desc = "潜地射出虚空冲击波，命中爆炸造成伤害并施加「猎物标记」", .kind = .special, .style = .bolt_magic, .color = c.style.vfx_pal.magenta, .cd = 10.0, .cd_per = 1.0, .mana = 0, .dmg = 60, .dmg_per = 35, .ad = 0.50, .ap = 0.70, .dtype = .magic, .range = 1500, .radius = 65, .speed = 1800, .explode = 160, .windup = 0.18, .recover = 0.12 },
        .{ .name = "破土而出", .desc = "破土击飞周围敌人 1 秒并造成物理伤害，同时施加「猎物标记」", .kind = .special, .style = .ult_control, .color = c.style.vfx_pal.violet, .cd = 4.0, .cd_per = 0, .mana = 0, .dmg = 50, .dmg_per = 25, .ad = 0.50, .dtype = .physical, .range = K.unburrow_r, .radius = K.unburrow_r, .cc = .knockup, .cc_amt = 1, .cc_dur = 1.0, .windup = 0, .recover = 0.10 },
        .{ .name = "挖掘隧道", .desc = "潜地向前方掘进突进 800 码，可穿越墙体", .kind = .special, .style = .dash_strike, .color = c.style.vfx_pal.shadow, .cd = 18.0, .cd_per = 1.5, .mana = 0, .range = 800, .radius = 120, .speed = 1100, .windup = 0.08, .recover = 0.12 },
        .{ .name = "虚空冲刺", .desc = "冲向带有「猎物标记」的目标，落地造成 150/250/350 (+100% 额外AD) (+15/20/25% 目标最大生命值) 物理伤害", .kind = .special, .style = .ult_burst, .color = c.style.vfx_pal.ice, .cd = 120.0, .cd_per = 20.0, .mana = 0, .dmg = 150, .dmg_per = 100, .ad = 1.0, .dtype = .physical, .range = K.r_range, .radius = 250, .windup = 0.15, .recover = 0.10 },
    },
    .alt_form = .{ .stats = .{} },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .boots, .stridebreaker, .steelcaps, .black_cleaver, .sundered_sky, .steraks_gage, .deaths_dance },
};

fn bonusAd(h: *const c.comp.Hero, total_ad: f32) f32 {
    return @max(0.0, total_ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1))));
}
fn gainFury(h: *c.comp.Hero, amount: f32) void {
    h.mp = @min(K.fury_cap, h.mp + amount);
    h.kit.dyn.f[1] = 0;
}
fn setPreyBuff(g: *c.Game, src: c.Entity, target: c.Entity, mark: bool) void {
    const bf = c.buf(g, target) orelse return;
    var removed = false;
    for (&bf.list) |*bx| if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - K.prey_val) < 0.02) {
        if (mark) {
            bx.time = K.mark_dur;
            bx.dur = K.mark_dur;
            return;
        }
        bx.* = .{};
        removed = true;
    };
    if (mark) bf.add(.{ .kind = .stats, .value = K.prey_val, .time = K.mark_dur, .dur = K.mark_dur, .src = src }) else if (removed) bf.settle();
}
fn markPrey(g: *c.Game, src: c.Entity, h: *c.comp.Hero, target: c.Entity) void {
    if (target.isNone()) return;
    const d = c.dyn(h);
    var slot: usize = 0;
    var best_t: f32 = c.std.math.floatMax(f32);
    for (0..K.marks) |i| {
        if (d.ent[i].eql(target)) {
            slot = i;
            break;
        }
        const t = if (d.ent[i].isNone() or d.f[4 + i] <= 0) @as(f32, -1.0) else d.f[4 + i];
        if (t < best_t) {
            best_t = t;
            slot = i;
        }
    }
    if (!d.ent[slot].isNone() and !d.ent[slot].eql(target) and d.f[4 + slot] > 0) setPreyBuff(g, src, d.ent[slot], false);
    d.ent[slot] = target;
    d.f[4 + slot] = K.mark_dur;
    setPreyBuff(g, src, target, true);
}
fn clearPreyMark(g: *c.Game, src: c.Entity, h: *c.comp.Hero, target: c.Entity) void {
    const d = c.dyn(h);
    for (0..K.marks) |i| if (d.ent[i].eql(target)) {
        d.ent[i] = .none;
        d.f[4 + i] = 0;
    };
    setPreyBuff(g, src, target, false);
}
pub fn hasPreyMark(h: *const c.comp.Hero, target: c.Entity) bool {
    if (target.isNone()) return false;
    const d = c.dynConst(h);
    for (0..K.marks) |i| if (d.ent[i].eql(target) and d.f[4 + i] > 0) return true;
    return false;
}
fn findMarkedTarget(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, cursor: ?c.Vec2) c.Entity {
    const u = c.unit(g, e) orelse return .none;
    const pos = c.pos(g, e) orelse return .none;
    const d = c.dynConst(h);
    var best: c.Entity = .none;
    var best_score: f32 = c.std.math.floatMax(f32);
    for (d.ent[0..K.marks], d.f[4 .. 4 + K.marks]) |tgt, t| {
        if (tgt.isNone() or t <= 0 or !g.targetable(tgt, u.team) or c.kits.realmIsolated(g, e, tgt)) continue;
        const tp = c.pos(g, tgt) orelse continue;
        const score = tp.p.dist(cursor orelse pos.p);
        if (tp.p.dist(pos.p) <= K.r_range and score < best_score) {
            best_score = score;
            best = tgt;
        }
    }
    return best;
}
fn toggleBurrowForm(h: *c.comp.Hero) void {
    h.spell.form = if (h.spell.form == 0) 1 else 0;
    c.std.mem.swap([4]f32, &h.cd, &h.spell.alt_cd);
    c.std.mem.swap([4]f32, &h.cd_max, &h.spell.alt_cd_max);
    h.cd[3] = @max(h.cd[3], h.spell.alt_cd[3]);
    h.spell.alt_cd[3] = h.cd[3];
    h.cd_max[3] = @max(h.cd_max[3], h.spell.alt_cd_max[3]);
    h.spell.alt_cd_max[3] = h.cd_max[3];
    const d = c.dyn(h);
    d.u[5] = @intFromBool(h.spell.form == 1 and d.u[3] == 0);
}
fn unburrow(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    if (h.spell.form != 1) return;
    const pos = c.pos(g, e) orelse return;
    const st = c.st(g, e) orelse return;
    toggleBurrowForm(h);
    const cd = 4.0 * 100.0 / (100.0 + st.haste);
    h.cd[1] = cd;
    h.cd_max[1] = cd;
    const a = &def.alt_abilities.?[1];
    g.emit(.{ .area = .{ .p = pos.p, .dir = pos.face, .radius = K.unburrow_r, .a = a, .src = e, .variant = 1 } });
    if (c.circleHit(g, e, pos.p, K.unburrow_r, a, a.damage(@max(1, h.rank[1]), st.*), .{ .kind = .knockup, .dur = 1.0, .amt = 1.0 }, .{}) > 0) gainFury(h, K.fury_hit);
}
fn spawnTunnel(g: *c.Game, e: c.Entity, start_p: c.Vec2, end_p: c.Vec2) void {
    var count: usize = 0;
    var oldest_idx: ?usize = null;
    var oldest_left: f32 = c.std.math.floatMax(f32);
    for (g.fields.list, 0..) |f, i| if (f.kind == .ground_zone and f.slot == 2 and f.tag == K.tag_tun and f.owner.eql(e) and f.left > 0) {
        count += 1;
        if (f.left < oldest_left) {
            oldest_left = f.left;
            oldest_idx = i;
        }
    };
    if (count >= K.max_tun and oldest_idx != null) g.fields.list[oldest_idx.?] = .{};
    if (c.spawnZone(g, e, start_p, K.tun_rad, K.tun_dur, .{ .dtype = .physical, .slot = 2, .tag = K.tag_tun })) |f| {
        f.shape = .segment;
        f.half_width = K.tun_rad;
        f.p2 = end_p;
        f.dir = end_p.sub(start_p).angle();
    }
}
fn findBiteTarget(g: *c.Game, e: c.Entity, pos: c.Vec2, my_rad: f32, cursor: c.Vec2) c.Entity {
    const reach = K.bite_r + my_rad;
    const team = c.teamOf(g, e);
    var best: c.Entity = .none;
    var best_score: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.targetable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(pos) - tu.radius > reach) continue;
        const score = tp.dist(cursor);
        if (score < best_score) {
            best_score = score;
            best = r.e;
        }
    }
    return best;
}
fn tickBurrowEffects(g: *c.Game, e: c.Entity, h: *c.comp.Hero, d: *c.kits.DynState) void {
    const pos = c.pos(g, e) orelse return;
    const team = c.teamOf(g, e);
    if (h.mp > 0) if (c.hp(g, e)) |hp| if (hp.hp < hp.max) {
        const spend = @min(h.mp, K.fury_drain * c.dt);
        h.mp -= spend;
        _ = c.healUnit(g, e, e, hp.max * c.effect.levelLerp(h.level, 0.09, 0.21) * (spend / K.fury_cap));
    };
    c.tickDown(&d.f[9], c.dt);
    const emit_ping = d.f[9] <= 0;
    var sensed: f32 = 0;
    var q = g.w.query(&.{ .unit, .pos, .mover });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (!tu.alive or tu.team == team or tu.kind.structure()) continue;
        const tp = r.get(.pos);
        if (tp.p.dist(pos.p) > K.tremor_r) continue;
        if (r.get(.mover).moving or tp.p.dist(tp.prev) > 0.5) {
            tu.reveal = @max(tu.reveal, 0.25);
            if (emit_ping) g.emit(.{ .area = .{ .p = tp.p, .dir = 0, .radius = 130.0, .a = &def.abilities[1], .src = e, .variant = 2 } });
            sensed += 1;
        }
    }
    if (sensed > 0 and emit_ping) d.f[9] = K.tremor_iv;
    d.f[8] = sensed;
}
fn tickUltFlight(g: *c.Game, e: c.Entity, h: *c.comp.Hero, d: *c.kits.DynState) void {
    const tgt = d.ent[3];
    if (g.aliveUnit(tgt) == null) {
        if (c.mov(g, e)) |m| m.dash_t = 0;
        d.u[3] = 0;
        d.ent[3] = .none;
        h.cast_lock = 0;
        return;
    }
    const pos = c.pos(g, e) orelse return;
    const tpos = c.pos(g, tgt) orelse return;
    const dir = tpos.p.sub(pos.p).norm();
    pos.face = dir.angle();
    d.f[2] -= c.dt;
    if (d.f[2] > 0) return;
    if (d.u[3] == 1) {
        const emerge_p = c.kits.clampPos(g, e, g.nav.snap(tpos.p.sub(dir.mul(240.0))));
        pos.p = emerge_p;
        pos.prev = emerge_p;
        if (h.spell.form == 1) toggleBurrowForm(h);
        const leap_dir = tpos.p.sub(emerge_p).norm();
        pos.face = leap_dir.angle();
        g.emit(.{ .area = .{ .p = emerge_p, .dir = pos.face, .radius = 140.0, .a = &def.abilities[3], .src = e, .variant = 2 } });
        const land_pos = c.kits.clampPos(g, e, g.nav.snap(tpos.p.sub(leap_dir.mul(95.0))));
        const leap_dist = emerge_p.dist(land_pos);
        _ = c.dashUnit(g, e, .{ .cursor = land_pos, .range = @max(leap_dist + 20.0, 100.0), .speed = @max(800.0, leap_dist / K.r_leap), .wall_mode = .free, .arc_h = 1.65 });
        d.u[3] = 2;
        d.f[2] = K.r_leap;
        return;
    }
    if (c.mov(g, e)) |m| m.dash_t = 0;
    pos.p = c.kits.clampPos(g, e, g.nav.snap(tpos.p.sub(dir.mul(95.0))));
    pos.prev = pos.p;
    if (h.spell.form == 1) toggleBurrowForm(h);
    d.u[3] = 0;
    h.cast_lock = 0;
    const thp = c.hp(g, tgt) orelse {
        d.ent[3] = .none;
        return;
    };
    const total_dmg = d.f[3] + thp.max * (0.15 + 0.05 * @as(f32, @floatFromInt(@max(1, d.u[4]) -| 1)));
    const a = &def.abilities[3];
    g.emit(.{ .area = .{ .p = tpos.p, .dir = pos.face, .radius = a.radius, .a = a, .src = e, .variant = 1 } });
    g.hit(.{ .src = e, .dst = tgt, .amount = total_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .ult_burst });
    clearPreyMark(g, e, h, tgt);
    d.u[7] = 1;
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (h.spell.form == 0 and d.u[1] > 0 and d.f[0] > 0) s.as_pct += 0.35;
    if (h.spell.form == 1 and h.rank[1] > 0) s.ms += 5.0 * @as(f32, @floatFromInt(h.rank[1]));
}
pub fn castVariant(h: *const c.comp.Hero, slot: u8) u8 {
    if (slot < 3 and h.spell.form == 1) return 1;
    return if (slot == 2 and h.spell.form == 0 and h.mp >= K.fury_cap) 2 else 0;
}
pub fn untargetable(g: *const c.Game, e: c.Entity, h: *const c.comp.Hero) bool {
    return (c.unit(g, e) orelse return false).alive and h.kit.dyn.u[3] != 0;
}
pub fn empoweredAttack(g: *const c.Game, e: c.Entity, h: *const c.comp.Hero) bool {
    const d = c.dynConst(h);
    return (c.unit(g, e) orelse return false).alive and h.spell.form == 0 and d.u[1] > 0 and d.f[0] > 0;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    const d = c.dynConst(h);
    if (h.spell.form != 0 or d.u[1] == 0 or d.f[0] <= 0) return .{};
    const st = c.st(g, e) orelse return .{};
    return .{ .extra_phys = st.ad * (0.30 + 0.05 * @as(f32, @floatFromInt(@max(1, d.u[2]) -| 1))), .hit_style = .arc_slash };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    markPrey(g, e, h, target);
    if (h.spell.form == 1) return unburrow(g, e, h);
    gainFury(h, K.fury_hit);
    const d = c.dyn(h);
    if (d.u[1] > 0 and d.f[0] > 0) {
        d.u[1] -= 1;
        if (d.u[1] == 0) d.f[0] = 0;
        if (c.st(g, e)) |st| {
            const pos = c.pos(g, e) orelse return;
            const splash_dmg = st.ad * (0.30 + 0.05 * @as(f32, @floatFromInt(@max(1, d.u[2]) -| 1)));
            const a = &def.abilities[0];
            g.emit(.{ .area = .{ .p = pos.p, .dir = pos.face, .radius = K.q_r, .a = a, .src = e, .variant = 2 + d.u[6] } });
            d.u[6] ^= 1;
            _ = c.circleHit(g, e, c.posOf(g, target), K.q_r, a, splash_dmg, .{}, .{ .exclude = target });
        }
    }
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    if (dealt <= 0) return;
    const d = c.dyn(h);
    if (d.u[7] != 0 and flags.ability and !flags.basic and !flags.proc and d.ent[3].eql(dst)) {
        d.u[7] = 0;
        d.ent[3] = .none;
        return;
    }
    if (!tu.kind.structure()) markPrey(g, src, h, dst);
    if (flags.ability and !flags.proc and !tu.kind.structure()) gainFury(h, K.fury_hit * 0.5);
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    if (slot == 3) return !findMarkedTarget(g, e, h, cursor).isNone();
    if (slot == 2 and h.spell.form == 0) return !c.nearestEnemy(g, e, (c.pos(g, e) orelse return false).p, K.bite_r + (c.unit(g, e) orelse return false).radius).isNone();
    return true;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    switch (ctx.slot) {
        0 => if (h.spell.form == 0) {
            d.u[1..3].* = .{ 3, @max(1, ctx.spell.rank) };
            d.f[0] = 3.0;
            if (c.atk(g, e)) |at| at.cd = 0;
        } else {
            _ = c.spawnLinear(g, e, ctx.cursor, ctx.spell.def, ctx.dmg, .{ .vfx_variant = 1, .vfx_slot = 0 });
        },
        1 => if (h.spell.form == 0) {
            toggleBurrowForm(h);
            h.cd[1] = 0.75;
            h.cd_max[1] = 0.75;
        } else unburrow(g, e, h),
        2 => if (h.spell.form == 0) {
            const pos = c.pos(g, e) orelse return;
            const u = c.unit(g, e) orelse return;
            const tgt = findBiteTarget(g, e, pos.p, u.radius, ctx.cursor);
            if (tgt.isNone()) return;
            var dmg = 80.0 + 28.0 * @as(f32, @floatFromInt(@max(1, ctx.spell.rank) -| 1)) + 0.64 * bonusAd(h, ctx.stats.ad);
            var dtype: c.data.DamageType = .physical;
            const was_emp = h.mp >= K.fury_cap;
            if (was_emp) {
                h.mp = 0;
                dmg *= 1.25;
                dtype = .true_damage;
            } else gainFury(h, K.fury_hit);
            markPrey(g, e, h, tgt);
            const tpos = c.posOf(g, tgt);
            const bite_v: u8 = if (was_emp) 2 else 0;
            g.emit(.{ .area = .{ .p = tpos, .dir = tpos.sub(pos.p).angle(), .radius = 120.0, .a = ctx.spell.def, .src = e, .variant = bite_v } });
            g.hit(.{ .src = e, .dst = tgt, .amount = dmg, .dtype = dtype, .flags = .{ .ability = true, .proc = true }, .style = ctx.spell.def.style, .variant = bite_v });
        } else {
            const start_p = c.posOf(g, e);
            if (c.dashUnit(g, e, .{ .cursor = ctx.cursor, .range = K.tun_r, .speed = K.tun_spd, .wall_mode = .cross_if_landable, .slot = 2 })) {
                const mv = c.mov(g, e) orelse return;
                const end_p = start_p.add(mv.dash_vel.mul(mv.dash_t));
                spawnTunnel(g, e, start_p, end_p);
                g.emit(.{ .area = .{ .p = start_p, .dir = end_p.sub(start_p).angle(), .radius = K.tun_rad, .a = ctx.spell.def, .src = e, .variant = 1 } });
            }
        },
        3 => {
            const tgt = findMarkedTarget(g, e, h, ctx.cursor);
            if (tgt.isNone()) return;
            const rank = @max(1, ctx.spell.rank);
            d.u[3..5].* = .{ 1, rank };
            d.u[5] = 0;
            d.ent[3] = tgt;
            d.f[2..4].* = .{ K.r_dive, 150.0 + 100.0 * @as(f32, @floatFromInt(rank -| 1)) + bonusAd(h, ctx.stats.ad) };
            if (c.mov(g, e)) |m| c.movement.stop(m);
            h.cast_lock = K.r_dive + K.r_leap;
            if (c.pos(g, e)) |pos| {
                const u = c.unit(g, e) orelse return;
                if (g.fields.spawnTether(e, tgt, u.team, pos.p, K.r_range + 500.0, 0.24, 0, .physical)) |ti| {
                    g.fields.list[ti].slot = 3;
                    g.fields.list[ti].resolve_pull = false;
                }
                g.emit(.{ .area = .{ .p = c.posOf(g, tgt), .dir = pos.face, .radius = 120.0, .a = ctx.spell.def, .src = e, .variant = 4 } });
                g.emit(.{ .area = .{ .p = pos.p, .dir = pos.face, .radius = 160.0, .a = ctx.spell.def, .src = e, .variant = 3 } });
            }
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[0] == 0) {
        d.u[0] = 1;
        h.mp = 0;
    }
    if (c.tickWindow(&d.f[0])) d.u[1] = 0;
    for (0..K.marks) |i| if (c.tickWindow(&d.f[4 + i]) or (d.f[4 + i] > 0 and g.aliveUnit(d.ent[i]) == null)) {
        d.f[4 + i] = 0;
        d.ent[i] = .none;
    };
    if (d.u[3] != 0) tickUltFlight(g, e, h, d) else if (d.u[7] != 0) {
        d.u[7] = 0;
        d.ent[3] = .none;
    }
    d.u[5] = @intFromBool(h.spell.form == 1 and d.u[3] == 0);
    if (h.spell.form == 1) tickBurrowEffects(g, e, h, d) else {
        d.f[8..10].* = .{ 0, 0 };
        d.f[1] += c.dt;
        if (d.f[1] >= K.fury_idle and h.mp > 0) h.mp = @max(0.0, h.mp - K.fury_decay * c.dt);
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    const d = c.dynConst(ctx.h);
    if (ctx.slot == 3) return if (ctx.dist <= K.r_range and canCast(ctx.g, ctx.e, ctx.h, 3, ctx.tp) and (ctx.ehp.hp < ctx.ehp.max * 0.65 or ctx.dist > ctx.st.range + 200.0)) ctx.cast(ctx.tp) else false;
    return if (ctx.h.spell.form == 0) switch (ctx.slot) {
        0 => c.aiTarget(ctx, K.q_r),
        2 => if (ctx.dist <= K.bite_r + 65.0 and (ctx.h.mp >= K.fury_cap or ctx.ehp.hp < ctx.ehp.max * 0.40 or d.u[1] == 0)) ctx.cast(ctx.tp) else false,
        1 => if ((ctx.dist > 450.0 and ctx.dist < 1300.0) or (my_hp.hp < my_hp.max * 0.55 and ctx.h.mp >= 50.0)) ctx.cast(ctx.p) else false,
        else => false,
    } else switch (ctx.slot) {
        0 => c.aiLead(ctx, 1400.0, 0.2),
        2 => c.aiBand(ctx, 280.0, 850.0, ctx.tp),
        1 => c.aiTarget(ctx, K.unburrow_r + 40.0),
        else => false,
    };
}

fn castRun(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}
fn aaRun(r: *c.Rig, sec: f32) void {
    r.attack(r.foe);
    r.run(sec);
    r.stop();
}
fn resetRound(r: *c.Rig, h: *c.comp.Hero, foe_x: f32) void {
    r.meAt(6400, 7000);
    r.foeAt(foe_x, 7000);
    h.mp = 0;
    h.cd = .{ 0, 0, 0, 0 };
    h.spell.alt_cd = .{ 0, 0, 0, 0 };
    c.hp(r.g, r.foe).?.hp = c.hp(r.g, r.foe).?.max;
}
test "Rek'Sai P/Q/W/E/E2/R" {
    const expect = c.std.testing.expect;
    var r = try c.Rig.init(.reksai);
    defer r.deinit();
    r.maxFoe();
    r.foeAt(7100, 7000);
    const h = c.hero(r.g, r.me).?;
    const php = c.hp(r.g, r.me).?;
    const fhp = c.hp(r.g, r.foe).?;
    try expect(!canCast(r.g, r.me, h, 3, .{ .x = 7100, .y = 7000 }));
    castRun(&r, 3, .{ .x = 7100, .y = 7000 }, 0.1);
    try expect(h.kit.dyn.u[3] == 0);
    castRun(&r, 1, .{ .x = 6400, .y = 7000 }, 0.15);
    try expect(h.spell.form == 1 and h.kit.dyn.u[5] == 1);
    const start_p = r.myPos();
    castRun(&r, 2, .{ .x = start_p.x + 600.0, .y = start_p.y }, 0.85);
    var has_tun = false;
    for (r.g.fields.list) |f| if (f.kind == .ground_zone and f.shape == .segment and f.slot == 2 and f.tag == K.tag_tun and f.owner.eql(r.me)) {
        has_tun = f.p.dist(start_p) < 5.0 and f.p2.x > start_p.x + 400.0;
    };
    try expect(r.myPos().x > start_p.x + 400.0 and has_tun);
    r.meAt(6400, 7000);
    castRun(&r, 0, .{ .x = 7100, .y = 7000 }, 0.8);
    try expect(hasPreyMark(h, r.foe));
    const hp_before_r = fhp.hp;
    castRun(&r, 3, .{ .x = 7100, .y = 7000 }, 0.25);
    try expect(c.kits.untargetable(r.g, r.me));
    r.run(0.9);
    try expect(!c.kits.untargetable(r.g, r.me) and h.spell.form == 0 and fhp.hp < hp_before_r - 300.0 and r.myPos().dist(r.foePos()) < 250.0 and !hasPreyMark(h, r.foe));
    r.tick();
    r.g.fields.clearSlot(r.g, r.me, 2);
    resetRound(&r, h, 6550);
    try expect(h.mp == 0);
    aaRun(&r, 0.6);
    try expect(h.mp >= 25.0);
    h.mp = 100.0;
    php.hp = php.max * 0.5;
    const hp_before = php.hp;
    castRun(&r, 1, .{ .x = 6400, .y = 7000 }, 3.2);
    try expect(h.spell.form == 1 and h.mp < 5.0 and php.hp > hp_before + php.max * 0.15);
    r.foeAt(7500, 7000);
    castRun(&r, 1, .{ .x = 6400, .y = 7000 }, 4.1);
    resetRound(&r, h, 6550);
    const splash_dummy = r.g.w.spawnWith(.{ .pos = c.comp.Position{ .p = .{ .x = 6650, .y = 7000 }, .prev = .{ .x = 6650, .y = 7000 } }, .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35 }, .health = c.comp.Health{ .hp = 2000, .max = 2000 }, .stats = c.data.Stats{ .hp = 2000 }, .buffs = c.comp.Buffs{} });
    r.tick();
    const at = c.atk(r.g, r.me).?;
    const st = c.st(r.g, r.me).?;
    const base_as = st.as_pct;
    at.cd = 0.8;
    castRun(&r, 0, .{ .x = 6550, .y = 7000 }, 0.05);
    try expect(at.cd <= 0 and st.as_pct >= base_as + 0.34 and h.kit.dyn.u[1] == 3);
    const splash_hp0 = r.foeHp(splash_dummy);
    aaRun(&r, 0.6);
    try expect(h.kit.dyn.u[1] < 3 and r.foeHp(splash_dummy) < splash_hp0);
    r.foeAt(6900, 7000);
    r.run(3.1);
    const ms_before = st.ms;
    castRun(&r, 1, .{ .x = 6400, .y = 7000 }, 0.05);
    try expect(h.spell.form == 1 and st.ms >= ms_before + 24.0);
    r.g.command(r.foe, .{ .move = .{ .x = 6700, .y = 7000 } });
    r.run(0.25);
    try expect(h.kit.dyn.f[8] >= 1.0);
    r.g.command(r.foe, .stop);
    r.foeAt(6520, 7000);
    r.run(0.8);
    const foe_hp0 = r.foeHp(r.foe);
    castRun(&r, 1, .{ .x = 6520, .y = 7000 }, 0.15);
    try expect(h.spell.form == 0 and r.hasBuff(r.foe, .knockup) and r.foeHp(r.foe) < foe_hp0 and hasPreyMark(h, r.foe));
    r.foeAt(6550, 7000);
    h.mp = 0;
    const hp0 = fhp.hp;
    castRun(&r, 2, .{ .x = 6550, .y = 7000 }, 0.35);
    const phys_dmg = hp0 - fhp.hp;
    try expect(phys_dmg > 50.0);
    r.run(6.2);
    h.mp = 100.0;
    h.kit.dyn.f[1] = 0;
    const hp1 = fhp.hp;
    castRun(&r, 2, .{ .x = 6550, .y = 7000 }, 0.35);
    const true_dmg = hp1 - fhp.hp;
    try expect(h.mp == 0 and true_dmg > phys_dmg * 1.5);
    try c.std.testing.expectApproxEqAbs(@as(f32, 240.0), true_dmg, 5.0);
}
