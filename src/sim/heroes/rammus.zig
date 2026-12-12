const c = @import("common.zig");

const K = .{ .q_tag = @as(f32, 702.0), .w_tag = @as(f32, 701.0), .q_dur = @as(f32, 6.0), .w_dur = @as(f32, 6.0), .q_hit_r = @as(f32, 100.0), .q_ramp = @as(u8, 45), .r_rad = @as(f32, 325.0), .r_inner = @as(f32, 130.0), .r_spd = @as(f32, 1200.0), .r_arc = @as(f32, 3.8), .r_dur = @as(f32, 3.5), .r_iv = @as(f32, 1.0), .r_cnt = @as(u8, 3), .q_ms = [5]f32{ 230, 260, 290, 320, 350 }, .q_slow = [5]f32{ 0.40, 0.50, 0.60, 0.70, 0.80 }, .w_arm = [5]f32{ 27, 32, 37, 42, 47 }, .w_mr = [5]f32{ 20, 25, 30, 35, 40 }, .w_pct = [5]f32{ 0.30, 0.375, 0.45, 0.525, 0.60 }, .e_taunt = [5]f32{ 1.2, 1.4, 1.6, 1.8, 2.0 }, .r_slow = [3]f32{ 0.30, 0.40, 0.50 } };

pub const def: c.data.HeroDef = .{
    .name = "拉莫斯",
    .title = "披甲龙龟",
    .role = "坦克 · 辅助",
    .lore = "披坚执锐的沙漠甲兽，翻滚碾压战阵并以尖刺外壳反制来犯之敌。",
    .passive = .{ "尖刺外壳", "获得相当于 15% 护甲与 15% 魔抗的额外攻击力。" },
    .base = .{ .hp = 640, .mp = 310, .hp_regen = 8.0, .mp_regen = 7.0, .ad = 55, .armor = 40, .mr = 32, .attack_speed = 0.656, .ms = 335, .range = 140 },
    .per = .{ .hp = 105, .mp = 45, .hp_regen = 0.6, .mp_regen = 0.5, .ad = 3.5, .armor = 5.2, .mr = 2.05, .as_pct = 0.022 },
    .projectile_speed = 0,
    .visual_base = .warden,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .steelcaps, .thornmail, .sunfire_aegis, .jaksho, .unending_despair, .spirit_visage },
    .abilities = .{
        .{ .name = "动力球", .desc = "缩成滚动甲球加速冲锋，撞击敌人造成 80/120/160/200/240(+100%法强)魔法伤害、0.4秒击飞与 40-80% 减速。", .kind = .special, .style = .buff_haste, .color = c.style.vfx_pal.sand, .cd = 12, .cd_per = 1.5, .mana = 60, .dmg = 80, .dmg_per = 40, .ap = 1.0, .dtype = .magic, .range = 250, .radius = 250, .windup = 0.10, .recover = 0.05, .cc = .knockup, .cc_dur = 0.4, .cc_amt = 1.0 },
        .{ .name = "防御姿态", .desc = "进入防御姿态 6 秒，获 27-47(+30-60%护甲)护甲与 20-40(+30-60%魔抗)魔抗，受击反弹 15(+10%护甲+10%魔抗)魔法伤害。", .kind = .special, .style = .buff_shield, .color = c.style.vfx_pal.ember, .cd = 7, .mana = 40, .windup = 0.08, .recover = 0.05, .buff_dur = K.w_dur },
        .{ .name = "狂乱嘲讽", .desc = "嘲讽目标 1.2/1.4/1.6/1.8/2 秒强迫其攻击自己；对野怪造成 80/100/120/140/160(+70%法强)魔法伤害。", .kind = .special, .style = .ult_control, .color = c.style.vfx_pal.blood, .cd = 12, .mana = 50, .dmg = 80, .dmg_per = 20, .ap = 0.70, .dtype = .magic, .range = 325, .radius = 325, .windup = 0.12, .recover = 0.08, .cc = .taunt, .cc_dur = 1.2, .cc_amt = 1.0 },
        .{ .name = "冲天一击", .desc = "跃向目标区域落地重击，造成 150/250/350(+60%法强)魔法伤害并减速 30/40/50% 持续 1.5 秒。", .kind = .special, .style = .ult_burst, .color = c.style.vfx_pal.flame, .cd = 120, .cd_per = 15, .mana = 100, .dmg = 150, .dmg_per = 100, .ap = 0.60, .dtype = .magic, .range = 800, .radius = K.r_rad, .speed = K.r_spd, .windup = 0.15, .recover = 0.10, .cc = .slow, .cc_dur = 1.5, .cc_amt = 0.30 },
    },
};

fn hasMarker(b: *const c.comp.Buffs, tag: f32) bool {
    for (b.list) |x| if (x.kind == .stats and x.value == tag and x.time > 0) return true;
    return false;
}
fn setMarker(b: *c.comp.Buffs, tag: f32, dur: f32) void {
    var changed = false;
    for (&b.list) |*x| if (x.kind == .stats and x.value == tag) {
        x.* = .{};
        changed = true;
    };
    if (changed) b.settle();
    if (dur > 0) b.add(.{ .kind = .stats, .value = tag, .time = dur });
}
fn cancelQ(h: *c.comp.Hero, b: ?*c.comp.Buffs) void {
    const d = c.dyn(h);
    d.u[0..2].* = .{ 0, 0 };
    d.ent[0] = .none;
    d.pt[1] = .{};
    if (b) |buffs| setMarker(buffs, K.q_tag, 0);
}
fn findTauntTarget(g: *c.Game, src: c.Entity, cursor: c.Vec2) c.Entity {
    const my_pos = c.posOf(g, src);
    const my_team = c.teamOf(g, src);
    var best: [2]c.Entity = .{ .none, .none };
    var best_d: [2]f32 = .{ 1e9, 1e9 };
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.targetable(r.e, my_team) or c.kits.realmIsolated(g, src, r.e)) continue;
        const p = r.get(.pos).p;
        if (p.dist(my_pos) - u.radius > 325.0) continue;
        const k: usize = @intFromBool(u.kind != .hero);
        const d = p.dist(cursor);
        if (d < best_d[k]) {
            best_d[k] = d;
            best[k] = r.e;
        }
    }
    return if (!best[0].isNone()) best[0] else best[1];
}
fn detonatePowerball(g: *c.Game, e: c.Entity, h: *c.comp.Hero, st: *const c.data.Stats, pos: c.Vec2) void {
    const chase_tgt = c.dynConst(h).ent[0];
    cancelQ(h, c.buf(g, e));
    if (!chase_tgt.isNone() and g.aliveUnit(chase_tgt) != null) if (c.ord(g, e)) |ord| {
        ord.* = .{ .kind = .attack, .target = chase_tgt };
    };
    const idx = c.rankIdx(h.rank[0], 5);
    const a = &def.abilities[0];
    const dmg = a.damage(h.rank[0], st.*);
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), pos, a.radius, .{}).slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = a.style });
        _ = c.applyCc(g, e, dst, .knockup, 0.4, 1.0);
        _ = c.applyCc(g, e, dst, .slow, 1.0, K.q_slow[idx]);
    }
    g.emit(.{ .area = .{ .p = pos, .dir = if (c.pos(g, e)) |ps| ps.face else 0, .radius = a.radius, .a = a, .src = e } });
}
fn resolveSlam(g: *c.Game, e: c.Entity, h: *c.comp.Hero, rank: u8, st: *const c.data.Stats, pos: c.Vec2, q_combo: bool) void {
    const a = &def.abilities[3];
    _ = c.circleHit(g, e, pos, K.r_rad, a, a.damage(rank, st.*), .{ .kind = .slow, .dur = 1.5, .amt = K.r_slow[c.rankIdx(rank, 3)] }, .{});
    if (q_combo) {
        const qa = &def.abilities[0];
        _ = c.circleHit(g, e, pos, K.r_inner, qa, qa.damage(h.rank[0], st.*), .{ .kind = .knockup, .dur = 0.4, .amt = 1.0 }, .{});
        _ = c.circleHit(g, e, pos, K.r_inner, qa, 0, .{ .kind = .slow, .dur = 1.0, .amt = K.q_slow[c.rankIdx(h.rank[0], 5)] }, .{});
    }
    const face = if (c.pos(g, e)) |ps| ps.face else 0;
    g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = K.r_rad, .a = a, .src = e, .variant = 0 } });
    if (q_combo) g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = K.r_inner, .a = &def.abilities[0], .src = e } });
    g.fields.clearSlot(g, e, 3);
    _ = c.spawnZone(g, e, pos, K.r_rad, K.r_dur, .{ .slot = 3 });
    const d = c.dyn(h);
    d.u[5] = K.r_cnt;
    d.f[0] = K.r_iv;
    d.pt[0] = pos;
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.u[0] == 1) {
        const ramp = @as(f32, @floatFromInt(@min(d.u[1], K.q_ramp))) / @as(f32, @floatFromInt(K.q_ramp));
        s.ms += 100.0 + (K.q_ms[c.rankIdx(h.rank[0], 5)] - 100.0) * ramp;
    }
    if (d.u[2] == 1) {
        const idx = c.rankIdx(h.rank[1], 5);
        s.armor += K.w_arm[idx] + s.armor * K.w_pct[idx];
        s.mr += K.w_mr[idx] + s.mr * K.w_pct[idx];
    }
    s.ad += 0.15 * s.armor + 0.15 * s.mr;
}
pub fn canCast(g: *c.Game, e: c.Entity, _: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    return if (slot == 2) !findTauntTarget(g, e, cursor orelse c.posOf(g, e)).isNone() else true;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const b = c.buf(ctx.g, ctx.e);
    switch (ctx.slot) {
        0 => {
            d.u[2] = 0;
            if (b) |buffs| setMarker(buffs, K.w_tag, 0);
            d.u[0..2].* = .{ 1, 0 };
            if (b) |buffs| setMarker(buffs, K.q_tag, K.q_dur);
        },
        1 => {
            cancelQ(ctx.h, b);
            d.u[2] = 1;
            if (b) |buffs| setMarker(buffs, K.w_tag, K.w_dur);
        },
        2 => {
            const tgt = findTauntTarget(ctx.g, ctx.e, ctx.cursor);
            if (tgt.isNone()) return;
            if (c.applyCc(ctx.g, ctx.e, tgt, .taunt, K.e_taunt[c.rankIdx(ctx.spell.rank, 5)], 1.0)) if (c.ord(ctx.g, tgt)) |ord| {
                ord.* = .{ .kind = .attack, .target = ctx.e };
            };
            if (c.unit(ctx.g, tgt)) |tu| if (tu.kind.wild() and ctx.dmg > 0) ctx.g.hit(.{ .src = ctx.e, .dst = tgt, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style });
            const tpos = c.posOf(ctx.g, tgt);
            ctx.g.emit(.{ .area = .{ .p = tpos, .dir = tpos.sub(c.posOf(ctx.g, ctx.e)).angle(), .radius = 140.0, .a = ctx.spell.def, .src = ctx.e } });
        },
        3 => {
            const was_q = d.u[0] == 1;
            cancelQ(ctx.h, b);
            d.u[4] = ctx.spell.rank;
            if (b) |buffs| buffs.add(.{ .kind = .unstoppable, .value = 1.0, .time = 0.8 });
            const start_pos = c.posOf(ctx.g, ctx.e);
            if (c.dashUnit(ctx.g, ctx.e, .{ .cursor = ctx.cursor, .range = 800, .speed = K.r_spd, .slot = 3, .wall_mode = .cross_if_landable, .arc_h = K.r_arc })) {
                d.u[3] = if (was_q) 2 else 1;
                if (c.mov(ctx.g, ctx.e)) |mv| ctx.g.fx(start_pos.add(mv.dash_vel.mul(mv.dash_dur)), .{ .kind = .telegraph_ring, .dur = mv.dash_dur, .radius = K.r_rad, .inner = K.r_inner, .team = c.teamOf(ctx.g, ctx.e), .color = ctx.spell.def.color });
            } else {
                if (b) |buffs| buffs.remove(.unstoppable);
                resolveSlam(ctx.g, ctx.e, ctx.h, ctx.spell.rank, &ctx.stats, start_pos, was_q);
            }
        },
        else => {},
    }
}
pub fn onHurt(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: f32, dealt: f32, dtype: c.data.DamageType) void {
    if (dealt <= 0 or c.dynConst(h).u[2] == 0 or dtype != .physical) return;
    const attacker = (c.hp(g, e) orelse return).last_src;
    if (attacker.isNone() or attacker.eql(e)) return;
    const au = g.aliveUnit(attacker) orelse return;
    if (au.kind.structure() or au.team == c.teamOf(g, e)) return;
    const st = c.st(g, e) orelse return;
    g.hit(.{ .src = e, .dst = attacker, .amount = 15.0 + 0.10 * st.armor + 0.10 * st.mr, .dtype = .magic, .flags = .{ .proc = true }, .style = def.abilities[1].style });
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (g.aliveUnit(e) == null) {
        cancelQ(h, null);
        d.u[2..4].* = .{ 0, 0 };
        d.u[5] = 0;
        d.f[0] = 0;
        return;
    }
    const b = c.buf(g, e);
    const pos = c.posOf(g, e);
    const st = c.st(g, e) orelse return;
    if (d.u[2] == 1 and (b == null or !hasMarker(b.?, K.w_tag))) d.u[2] = 0;
    if (d.u[0] == 1) {
        const interrupted = if (b) |buffs| buffs.has(.stun) or buffs.has(.knockup) or buffs.has(.silence) or buffs.has(.suppress) or buffs.has(.polymorph) else false;
        if (interrupted or b == null or !hasMarker(b.?, K.q_tag)) cancelQ(h, b) else {
            if (d.u[1] < K.q_ramp) d.u[1] += 1;
            if (c.ord(g, e)) |ord| {
                if (ord.kind == .attack and !ord.target.isNone() and g.aliveUnit(ord.target) != null) {
                    if (c.atk(g, e)) |at| at.windup = 0;
                    const tp = c.posOf(g, ord.target);
                    d.ent[0] = ord.target;
                    d.pt[1] = tp;
                    ord.* = .{ .kind = .move, .point = tp };
                } else if (ord.kind == .move and !d.ent[0].isNone() and ord.point.dist(d.pt[1]) < 1.0 and g.aliveUnit(d.ent[0]) != null) {
                    const tp = c.posOf(g, d.ent[0]);
                    d.pt[1] = tp;
                    ord.point = tp;
                } else {
                    d.ent[0] = .none;
                    d.pt[1] = .{};
                }
            }
            if (!c.nearestEnemy(g, e, pos, K.q_hit_r).isNone()) detonatePowerball(g, e, h, st, pos);
        }
    }
    if (d.u[3] >= 1) {
        const m = c.mov(g, e) orelse {
            d.u[3] = 0;
            return;
        };
        if (m.dash_t <= 0) {
            const was_q = d.u[3] == 2;
            d.u[3] = 0;
            if (b) |buffs| buffs.remove(.unstoppable);
            resolveSlam(g, e, h, @max(1, d.u[4]), st, pos, was_q);
        }
    }
    if (d.u[5] > 0) {
        d.f[0] -= c.dt;
        if (d.f[0] <= 0) {
            d.u[5] -= 1;
            d.f[0] = if (d.u[5] > 0) K.r_iv else 0;
            g.emit(.{ .area = .{ .p = d.pt[0], .dir = if (c.pos(g, e)) |ps| ps.face else 0, .radius = K.r_rad, .a = &def.abilities[3], .src = e, .variant = 1 } });
        }
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const d = c.dynConst(ctx.h);
    return switch (ctx.slot) {
        0 => if (d.u[0] == 0) c.aiBand(ctx, 150, 950, ctx.tp.add(ctx.vel.mul(0.2))) else false,
        3 => if (ctx.dist > 220 and ctx.dist <= 800 and (ctx.ehp.hp < ctx.ehp.max * 0.9 or ctx.dist > 380)) ctx.cast(ctx.tp.add(ctx.vel.mul(0.2))) else false,
        2 => if (d.u[0] == 0) c.aiTarget(ctx, 325) else false,
        1 => if (d.u[0] == 0 and d.u[2] == 0) c.aiSelf(ctx, 260) else false,
        else => false,
    };
}

fn castRun(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}
fn prep(r: *c.Rig, foe_x: f32) void {
    r.stop();
    r.g.command(r.foe, .stop);
    r.meAt(6400, 7000);
    r.foeAt(foe_x, 7000);
    c.hero(r.g, r.me).?.cd = .{ 0, 0, 0, 0 };
    r.fullMp();
    c.hero(r.g, r.foe).?.mp = c.st(r.g, r.foe).?.mp;
}
test "rammus P W Q E R" {
    const expect = c.std.testing.expect;
    var r = try c.Rig.init(.rammus);
    defer r.deinit();
    r.maxFoe();
    r.run(0.05);
    prep(&r, 7500);
    const creep = r.g.w.spawnWith(.{ .pos = c.comp.Position{ .p = .{ .x = 6780, .y = 7000 }, .prev = .{ .x = 6780, .y = 7000 } }, .unit = c.comp.Unit{ .kind = .wolf_big, .team = 2, .radius = 70 }, .health = c.comp.Health{ .hp = 2000, .max = 2000 }, .stats = c.data.Stats{ .hp = 2000 }, .buffs = c.comp.Buffs{} });
    const pre_ms = c.st(r.g, r.me).?.ms;
    castRun(&r, 0, .{ .x = 6780, .y = 7000 }, 0.25);
    try expect(c.st(r.g, r.me).?.ms > pre_ms + 50.0);
    const creep_hp0 = r.foeHp(creep);
    r.g.command(r.me, .{ .move = .{ .x = 6780, .y = 7000 } });
    r.run(0.8);
    r.stop();
    try expect(r.foeHp(creep) < creep_hp0 and r.hasBuff(creep, .slow));
    const creep_hp_e = r.foeHp(creep);
    castRun(&r, 2, c.posOf(r.g, creep), 0.30);
    try expect(r.hasBuff(creep, .taunt) and r.foeHp(creep) < creep_hp_e);
    const foe_hp_r = r.foeHp(r.foe);
    castRun(&r, 3, r.foePos(), 0.25);
    var fq = r.g.w.query(&.{.fx});
    var saw_ring = false;
    while (fq.next()) |fr| saw_ring = saw_ring or (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == K.r_rad and fr.get(.fx).inner == K.r_inner);
    try expect(c.mov(r.g, r.me).?.dash_arc_h > 3.0 and saw_ring);
    r.run(0.70);
    r.stop();
    var has_z = false;
    for (r.g.fields.list) |f| has_z = has_z or (f.kind == .ground_zone and f.slot == 3 and f.left > 0);
    try expect(r.foeHp(r.foe) < foe_hp_r and r.hasBuff(r.foe, .slow) and has_z);
    const h = c.hero(r.g, r.me).?;
    try expect(h.kit.dyn.u[5] == K.r_cnt);
    r.run(3.1);
    try expect(h.kit.dyn.u[5] == 0);
    r.g.w.kill(creep);
    prep(&r, 7500);
    r.meAt(6900, 7000);
    castRun(&r, 0, r.foePos(), 0.15);
    castRun(&r, 3, r.foePos(), 0.80);
    try expect(r.hasBuff(r.foe, .knockup));
    r.stop();
    r.g.command(r.foe, .stop);
    r.run(1.6);
    prep(&r, 6500);
    const base_st = c.st(r.g, r.me).?.*;
    try expect(base_st.ad > def.base.ad + def.per.ad * 17.0 + 10.0);
    castRun(&r, 1, r.myPos(), 0.25);
    const w_st = c.st(r.g, r.me).?.*;
    try expect(w_st.armor > base_st.armor + 60.0 and w_st.mr > base_st.mr + 45.0 and w_st.ad > base_st.ad + 15.0);
    const foe_hp_before = r.foeHp(r.foe);
    r.g.command(r.foe, .{ .attack = r.me });
    r.run(0.9);
    r.g.command(r.foe, .stop);
    r.stop();
    try expect(r.foeHp(r.foe) < foe_hp_before);
}
