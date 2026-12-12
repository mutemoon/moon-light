const c = @import("common.zig");

const K = .{ .plasma_dur = @as(f32, 4.0), .q_r = @as(f32, 600.0), .r_leap = @as(f32, 525.0), .r_sh_dur = @as(f32, 2.5), .proj_v = @as(f32, 2200.0) };
pub const def: c.data.HeroDef = .{
    .name = "卡莎",
    .title = "虚空之女",
    .role = "远程 · 射手",
    .lore = "自虚空裂隙归来的猎手，以活体甲壳将威胁化作漫天暴雨与致命突袭。",
    .passive = .{ "第二层皮肤", "普攻与W叠加等离子，5层引爆已损生命魔法伤害；额外攻击/法强/攻速达标进化Q/W/E" },
    .base = .{ .hp = 640, .mp = 345, .hp_regen = 1.7, .mp_regen = 1.6, .ad = 59, .armor = 25, .mr = 30, .attack_speed = 0.644, .ms = 335, .range = 525 },
    .per = .{ .hp = 102, .mp = 40, .hp_regen = 0.14, .mp_regen = 0.14, .ad = 3.0, .armor = 4.2, .mr = 1.3, .as_pct = 0.027 },
    .projectile_speed = K.proj_v,
    .abilities = .{
        .{ .name = "艾卡西亚暴雨", .desc = "向周围敌人齐射6枚追踪导弹（进化Q发射12枚），对低血量小兵造成双倍伤害", .kind = .special, .style = .bolt_phys, .cd = 10, .cd_per = 1, .mana = 55, .dmg = 40, .dmg_per = 15, .ad = 0.55, .ap = 0.20, .dtype = .physical, .range = K.q_r, .radius = K.q_r, .speed = 1650, .windup = 0, .recover = 0 },
        .{ .name = "虚空探寻", .desc = "发射远程虚空射线造成混合伤害并施加2层等离子；进化W施加3层且命中英雄返还75%冷却", .kind = .bolt, .style = .bolt_magic, .cd = 22, .cd_per = 2, .mana = 60, .dmg = 30, .dmg_per = 25, .ad = 1.30, .ap = 0.45, .dtype = .magic, .range = 3000, .radius = 100, .speed = 1750, .windup = 0.40, .recover = 0.10 },
        .{ .name = "超级充能", .desc = "短时蓄力提升移速并进入幽灵状态，随后获得持续攻速爆发；进化E蓄力初获得0.5秒隐身", .kind = .special, .style = .buff_haste, .cd = 16, .cd_per = 1.5, .mana = 30, .buff_dur = 4.0, .windup = 0, .recover = 0 },
        .{ .name = "杀手本能", .desc = "获得高额护盾并高速突进至远距离被等离子标记的敌方英雄身旁", .kind = .special, .style = .ult_burst, .cd = 130, .cd_per = 30, .mana = 100, .ad = 0.90, .ap = 1.20, .range = 2000, .radius = K.r_leap, .speed = 3800, .shield = 70, .shield_per = 20, .buff_dur = 2.5, .windup = 0, .recover = 0 },
    },
    .visual_base = .irelia,
    .resource = .mana,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .berserkers, .botrk, .infinity_edge, .bloodthirster, .rabadons, .zhonyas },
};

fn evolved(h: *const c.comp.Hero, slot: u8) bool {
    var t = ([3]f32{ def.per.ad, def.per.ap, def.per.as_pct })[slot] * @as(f32, @floatFromInt(h.level -| 1));
    for (h.items) |it| t += if (slot == 0) c.data.item(it).stats.ad else if (slot == 1) c.data.item(it).stats.ap else c.data.item(it).stats.as_pct;
    if (slot == 1 and h.hasPassive(.rabadons)) t *= 1.30;
    return t >= if (slot == 2) @as(f32, 1.0) else 100.0;
}
fn hasPlasma(h: *const c.comp.Hero, target: c.Entity) bool {
    const d = c.dynConst(h);
    for (0..4) |i| if (d.ent[i].eql(target) and d.u[i] > 0 and d.f[i] > 0) return true;
    return false;
}
fn updatePlasmaMark(g: *c.Game, src: c.Entity, dst: c.Entity, stacks: ?u8) void {
    const b = c.buf(g, dst) orelse return;
    var changed = false;
    for (&b.list) |*x| if (x.kind == .stats and x.src.eql(src) and @abs(x.dur - K.plasma_dur) < 0.01) {
        if (stacks) |sv| {
            x.value = @floatFromInt(sv);
            x.time = K.plasma_dur;
            return;
        }
        x.* = .{};
        changed = true;
    };
    if (stacks) |sv| b.add(.{ .kind = .stats, .value = @floatFromInt(sv), .time = K.plasma_dur, .dur = K.plasma_dur, .src = src }) else if (changed) b.settle();
}
fn applyPlasma(g: *c.Game, src: c.Entity, h: *c.comp.Hero, dst: c.Entity, tu: *const c.comp.Unit, stacks: u8) void {
    if (tu.kind.structure() or !tu.alive) return;
    const st = c.st(g, src) orelse return;
    const thp = c.hp(g, dst) orelse return;
    const d = c.dyn(h);
    var empty: ?usize = null;
    var oldest_i: usize = 0;
    var oldest_t: f32 = c.std.math.floatMax(f32);
    const slot = for (0..4) |i| {
        if (d.ent[i].eql(dst)) break i;
        if (d.ent[i].isNone() or d.u[i] == 0 or g.aliveUnit(d.ent[i]) == null) {
            if (empty == null) empty = i;
        } else if (d.f[i] < oldest_t) {
            oldest_t = d.f[i];
            oldest_i = i;
        }
    } else empty orelse oldest_i;
    if (!d.ent[slot].eql(dst)) {
        d.ent[slot] = dst;
        d.u[slot] = 0;
        d.f[slot] = 0;
    }
    const caustic_dmg = (c.effect.levelLerp(h.level, 4.0, 26.35) + 0.12 * st.ap) + (c.effect.levelLerp(h.level, 1.0, 6.59) + 0.03 * st.ap) * @as(f32, @floatFromInt(@min(d.u[slot], 4)));
    if (caustic_dmg > 0) g.hit(.{ .src = src, .dst = dst, .amount = caustic_dmg, .dtype = .magic, .flags = .{ .proc = true } });
    const next = d.u[slot] +| stacks;
    if (next >= 5) {
        d.u[slot] = 0;
        d.f[slot] = 0;
        d.ent[slot] = .none;
        updatePlasmaMark(g, src, dst, null);
        var rupture_dmg = @max(0.0, thp.max - thp.hp) * (0.15 + 0.0006 * st.ap);
        if (tu.kind.wild()) rupture_dmg = @min(rupture_dmg, 400.0);
        if (rupture_dmg > 0) g.hit(.{ .src = src, .dst = dst, .amount = rupture_dmg, .dtype = .magic, .flags = .{ .proc = true }, .style = .ult_burst });
        return;
    }
    d.u[slot] = next;
    d.ent[slot] = dst;
    d.f[slot] = K.plasma_dur;
    updatePlasmaMark(g, src, dst, next);
}
pub fn ghost(h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[5] > 0;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[6] > 0) s.as_pct += 0.40 + 0.10 * @as(f32, @floatFromInt(@max(@as(u8, 1), d.u[5]) - 1));
}
pub fn castVariant(h: *const c.comp.Hero, slot: u8) u8 {
    return if (slot < 3) @intFromBool(evolved(h, slot)) else 0;
}
pub fn modifyBasicAttack(_: *c.Game, _: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    return if (c.dynConst(h).f[6] > 0) .{ .vfx_slot = 2, .vfx_variant = 1 } else .{};
}
fn qTargets(g: *c.Game, e: c.Entity, targets: *[32]c.Entity) usize {
    const u = c.unit(g, e) orelse return 0;
    const pos = c.posOf(g, e);
    var n: usize = 0;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (!tu.kind.structure() and g.aimable(r.e, u.team) and !c.kits.realmIsolated(g, e, r.e) and r.get(.pos).p.dist(pos) <= K.q_r + tu.radius and n < targets.len) {
            targets[n] = r.e;
            n += 1;
        }
    }
    return n;
}
fn fireQSalvoPair(g: *c.Game, e: c.Entity, h: *c.comp.Hero, count: u8) void {
    const st = c.st(g, e) orelse return;
    const pos = c.posOf(g, e);
    const fwd = c.Vec2.fromAngle(if (c.pos(g, e)) |ps| ps.face else 0);
    const side = c.Vec2.init(-fwd.y, fwd.x);
    var targets: [32]c.Entity = @splat(.none);
    const n = qTargets(g, e, &targets);
    if (n == 0) return;
    const bonus_ad = @max(0.0, st.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1))));
    const base_missile_dmg = 40.0 + 15.0 * @as(f32, @floatFromInt(@max(@as(u8, 1), h.rank[0]) -| 1)) + 0.55 * bonus_ad + 0.20 * st.ap;
    const evo: u8 = @intFromBool(evolved(h, 0));
    const d = c.dyn(h);
    var fired: u8 = 0;
    while (fired < count and d.u[6] > 0) : (fired += 1) {
        const mi = d.u[7];
        d.u[7] +|= 1;
        d.u[6] -= 1;
        const tgt = targets[mi % n];
        const prior = mi / n;
        const tu = c.unit(g, tgt) orelse continue;
        const thp = c.hp(g, tgt) orelse continue;
        const is_minion = tu.kind == .melee or tu.kind == .ranged or tu.kind == .siege;
        const mdmg = base_missile_dmg * (if (is_minion and thp.hp < thp.max * 0.35) @as(f32, 2.0) else 1.0) * (if (!is_minion and prior > 0) @as(f32, 0.25) else 1.0);
        const pod_sign: f32 = if (mi % 2 == 0) 1.0 else -1.0;
        const tier_f: f32 = @floatFromInt((mi / 2) % 3);
        const wave_f: f32 = @floatFromInt((mi / 6) % 2);
        const start = pos.sub(fwd.mul(22.0)).add(side.mul(pod_sign * (28.0 + tier_f * 10.0)));
        _ = c.spawnHoming(g, e, tgt, null, mdmg, .{ .start = start, .speed = 1600.0 + @as(f32, @floatFromInt(mi % 4)) * 60.0, .dtype = .physical, .flags = .{ .ability = true, .proc = true }, .color = c.style.moon, .size = 18, .arc_h = 1.15 + tier_f * 0.42 + wave_f * 0.22, .curve = pod_sign * (155.0 + tier_f * 52.0 + wave_f * 20.0), .vfx_slot = 0, .vfx_variant = evo, .hit_style = .bolt_phys });
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const face = if (c.pos(g, e)) |ps| ps.face else 0;
    const u_opt = c.unit(g, e);
    for (0..4) |i| {
        if (d.ent[i].isNone() or d.u[i] == 0) continue;
        d.f[i] -= c.dt;
        if (d.f[i] <= 0 or g.aliveUnit(d.ent[i]) == null) {
            if (!d.ent[i].isNone()) updatePlasmaMark(g, e, d.ent[i], null);
            d.ent[i] = .none;
            d.u[i] = 0;
            d.f[i] = 0;
        }
    }
    if (h.cast.slot == 1 and h.cast.t > 0) {
        if ((d.u[4] & 1) == 0) {
            d.u[4] |= 1;
            if (u_opt) |u| {
                const a = &def.abilities[1];
                const dir = h.cast.at.sub(pos).norm().angle();
                g.fx(pos, .{ .kind = .telegraph_rect, .dur = @max(0.05, h.cast.t), .radius = a.range, .width = a.radius, .dir = dir, .to = pos.add(c.Vec2.fromAngle(dir).mul(a.range)), .team = u.team, .color = c.style.vfx_pal.magenta });
            }
        }
    } else d.u[4] &= ~@as(u8, 1);
    if (d.u[6] > 0 and c.tickWindow(&d.f[9])) {
        fireQSalvoPair(g, e, h, 2);
        if (d.u[6] > 0) d.f[9] = 0.045;
    }
    if (c.tickWindow(&d.f[5])) {
        if (c.buf(g, e)) |b| b.remove(.disarm);
        d.f[6] = 4.0;
        g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = 120, .a = &def.abilities[2], .src = e, .variant = 0 } });
    }
    c.tickDown(&d.f[6], c.dt);
    if (c.atk(g, e)) |at| at.proj_speed = if (d.f[6] > 0) 2500.0 else K.proj_v;
    if (c.tickWindow(&d.f[7])) {
        if (u_opt) |u| {
            if (u.stealth == .invisible) u.stealth = .none;
            g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = 110, .a = &def.abilities[2], .src = e, .variant = 1 } });
        }
    } else if (d.f[7] > 0) if (u_opt) |u| {
        u.stealth = .invisible;
        u.reveal = 0;
    };
    if (c.tickWindow(&d.f[10])) d.pt[0] = .{};
    if ((d.u[4] & 2) != 0 and (if (c.mov(g, e)) |mv| mv.dash_t <= 0 else true)) {
        d.u[4] &= ~@as(u8, 2);
        d.f[8] = K.r_sh_dur;
        g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = 160, .a = &def.abilities[3], .src = e } });
    }
    if (c.tickWindow(&d.f[8]) or (d.f[8] > 0 and !(if (c.buf(g, e)) |bf| bf.has(.shield) else false))) d.f[8] = 0;
}
pub fn onAbilityCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8) void {
    if (slot == 2) return;
    c.dyn(h).f[7] = 0;
    if (c.unit(g, e)) |u| u.stealth = if (u.stealth == .invisible) .none else u.stealth;
}
pub fn onDeath(_: *c.Game, _: c.Entity, h: *c.comp.Hero) void {
    c.dyn(h).* = .{};
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (flags.proc) return;
    if (flags.basic) {
        if (!tu.kind.structure()) applyPlasma(g, src, h, dst, tu, 1);
        c.tickDown(&h.cd[2], 0.5);
    } else if (flags.ability) {
        const evo = evolved(h, 1);
        if (!tu.kind.structure()) {
            applyPlasma(g, src, h, dst, tu, if (evo) 3 else 2);
            if (c.unit(g, dst)) |dtu| dtu.reveal = @max(dtu.reveal, 4.0);
        }
        if (evo and tu.kind == .hero) h.cd[1] *= 0.25;
        const dp = c.posOf(g, dst);
        g.emit(.{ .area = .{ .p = dp, .dir = c.dirTo(c.posOf(g, src), dp).angle(), .radius = 120, .a = &def.abilities[1], .src = src, .variant = if (evo) 1 else 0 } });
    }
}
fn findRTarget(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, cursor: ?c.Vec2) c.Entity {
    const pos = c.posOf(g, e);
    const u = c.unit(g, e) orelse return .none;
    const range = 2000.0 + 500.0 * @as(f32, @floatFromInt(@max(@as(u8, 1), h.rank[3]) -| 1));
    const ref = cursor orelse pos;
    var best: c.Entity = .none;
    var best_dist: f32 = c.std.math.floatMax(f32);
    for (g.heroes[1 - u.team]) |foe| {
        if (!g.aimable(foe, u.team) or c.kits.realmIsolated(g, e, foe) or !hasPlasma(h, foe)) continue;
        const fp = c.posOf(g, foe);
        if (fp.dist(pos) > range) continue;
        const d = fp.dist(ref);
        if (d < best_dist) {
            best_dist = d;
            best = foe;
        }
    }
    return best;
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    if (slot == 0) {
        var targets: [32]c.Entity = undefined;
        return qTargets(g, e, &targets) > 0;
    }
    return if (slot == 3) !findRTarget(g, e, h, cursor).isNone() else true;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const u = c.unit(ctx.g, ctx.e) orelse return;
    const pos = c.posOf(ctx.g, ctx.e);
    const d = c.dyn(ctx.h);
    switch (ctx.spell.origin_slot) {
        0 => {
            const evo: u8 = @intFromBool(evolved(ctx.h, 0));
            ctx.g.emit(.{ .area = .{ .p = pos, .dir = if (c.pos(ctx.g, ctx.e)) |ps| ps.face else 0, .radius = K.q_r, .a = ctx.spell.def, .src = ctx.e, .variant = evo } });
            d.u[6] = if (evo == 1) 12 else 6;
            d.u[7] = 0;
            d.f[9] = 0.045;
            fireQSalvoPair(ctx.g, ctx.e, ctx.h, 2);
        },
        2 => {
            const scale = @min(1.0, @max(0.0, ctx.stats.as_pct));
            const charge_dur = c.std.math.clamp(1.2 - 0.6 * scale, 0.6, 1.2);
            const ms_bonus = (0.55 + 0.05 * @as(f32, @floatFromInt(ctx.spell.rank -| 1))) * (1.0 + scale);
            d.f[5] = charge_dur;
            d.u[5] = ctx.spell.rank;
            c.addBuff(ctx.g, ctx.e, .{ .kind = .disarm, .value = 1, .time = charge_dur, .src = ctx.e });
            c.addBuff(ctx.g, ctx.e, .{ .kind = .ms, .value = ms_bonus, .time = charge_dur, .src = ctx.e });
            if (evolved(ctx.h, 2)) {
                d.f[7] = 0.5;
                u.stealth = .invisible;
                u.reveal = 0;
            }
        },
        3 => {
            const tgt = findRTarget(ctx.g, ctx.e, ctx.h, ctx.cursor);
            if (tgt.isNone()) return;
            const tp = c.posOf(ctx.g, tgt);
            const rel = ctx.cursor.sub(tp);
            const dist_from_tgt = rel.len();
            const dir = if (dist_from_tgt < 1.0) c.dirTo(tp, pos) else rel.mul(1.0 / dist_from_tgt);
            const landing = tp.add(dir.mul(c.std.math.clamp(dist_from_tgt, 140.0, K.r_leap)));
            d.pt[0] = pos;
            d.f[10] = 0.32;
            d.u[4] |= 2;
            ctx.g.fx(landing, .{ .kind = .telegraph_ring, .dur = @max(0.08, landing.dist(pos) / 3800.0), .radius = 130, .team = u.team, .color = c.style.vfx_pal.magenta });
            _ = c.dashUnit(ctx.g, ctx.e, .{ .cursor = landing, .range = (2000.0 + 500.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1))) + K.r_leap, .speed = 3800.0, .wall_mode = .cross_if_landable });
            const r_idx: f32 = @floatFromInt(ctx.spell.rank -| 1);
            c.shieldUnit(ctx.g, ctx.e, 70.0 + 20.0 * r_idx + (0.90 + 0.45 * r_idx) * ctx.stats.ad + 1.20 * ctx.stats.ap, K.r_sh_dur);
            if (c.buf(ctx.g, ctx.e)) |b| for (&b.list) |*x| if (x.kind == .shield and x.src.isNone() and @abs(x.time - K.r_sh_dur) < 0.05) {
                x.src = ctx.e;
                break;
            };
        },
        else => {},
    }
}
fn kstep(r: *c.Rig, s: u8, sec: f32) f32 {
    const pre = r.foeHp(r.foe);
    r.cast(s, r.foePos());
    if (sec <= 0) r.tick() else r.run(sec);
    return pre - r.foeHp(r.foe);
}
test "kaisa plasma 5th stack rupture and living weapon evolutions" {
    const t = c.std.testing;
    var r = try c.Rig.init(.kaisa);
    defer r.deinit();
    r.maxFoe();
    r.foeAt(6750, 7000);
    const hp0 = r.foeHp(r.foe);
    r.attack(r.foe);
    r.run(3.0);
    try t.expect(r.foeHp(r.foe) < hp0);
    const h = c.hero(r.g, r.me).?;
    h.gold = 20000;
    for ([_]c.data.ItemId{ .berserkers, .botrk, .infinity_edge, .rabadons }) |it| r.g.command(r.me, .{ .buy = it });
    r.tick();
    try t.expect(evolved(h, 0) and evolved(h, 1) and evolved(h, 2));
    _ = kstep(&r, 1, 0);
    try t.expect(r.hasFx(.telegraph_rect));
    r.run(0.9);
    try t.expect(hasPlasma(h, r.foe) and r.hasBuff(r.foe, .stats));
    _ = kstep(&r, 0, 0);
    var saw_q_curve = false;
    var pq_q = r.g.w.query(&.{.proj});
    while (pq_q.next()) |pr_row| saw_q_curve = saw_q_curve or (pr_row.get(.proj).vfx_slot == 0 and @abs(pr_row.get(.proj).curve) >= 150.0);
    const hp_pre_q = r.foeHp(r.foe);
    try t.expect(c.dynConst(h).u[6] > 0 and saw_q_curve);
    r.run(0.6);
    try t.expect(c.dynConst(h).u[6] == 0 and r.foeHp(r.foe) < hp_pre_q);
    _ = kstep(&r, 2, 0);
    try t.expectEqual(c.comp.Stealth.invisible, c.unit(r.g, r.me).?.stealth);
    r.run(1.3);
    try t.expect(c.dynConst(h).f[6] > 0);
    _ = kstep(&r, 3, 0);
    var has_sourced_shield = false;
    for (c.buf(r.g, r.me).?.list) |bx| has_sourced_shield = has_sourced_shield or (bx.kind == .shield and bx.src.eql(r.me));
    try t.expect(c.hp(r.g, r.me).?.shield > 0 and has_sourced_shield and c.dynConst(h).f[10] > 0 and r.hasFx(.telegraph_ring));
}
