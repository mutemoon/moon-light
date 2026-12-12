const c = @import("common.zig");

const K = .{ .p_dur = @as(f32, 4.0), .p_r = @as(f32, 325.0), .q_del = @as(f32, 0.60), .q_det = @as(f32, 180.0), .q_off = @as(f32, 65.0), .q_hw = @as(f32, 48.0), .e_win = @as(f32, 3.5), .e2_win = @as(f32, 0.12), .e2_r = @as(f32, 800.0), .e2_spd = @as(f32, 1600.0), .e2_w = @as(f32, 65.0), .e2_stun = @as(f32, 0.5), .r_r = @as(f32, 950.0) };
const e2_chain_def: c.data.Ability = .{ .name = "潜逃 / 强掳", .desc = "锁链命中首位敌人将其拉近并眩晕", .kind = .bolt, .style = .bolt_magic, .cd = 0, .mana = 0, .dtype = .magic, .range = K.e2_r, .radius = K.e2_w, .speed = K.e2_spd, .cc = .stun, .cc_dur = K.e2_stun };

pub const def: c.data.HeroDef = .{
    .name = "塞拉斯",
    .title = "解脱者",
    .role = "法刺 / 近战",
    .lore = "曾被禁魔石枷锁囚禁的法师，将沉重锁链化为撕裂虚伪秩序的武器。",
    .passive = .{ "破禁之链", "施放技能最多充能 3 层，获得攻速加成并在下次普攻时挥链造成范围魔法伤害。" },
    .base = .{ .hp = 600, .mp = 400, .hp_regen = 1.8, .mp_regen = 1.6, .ad = 61, .armor = 29, .mr = 32, .attack_speed = 0.645, .ms = 340, .range = 175 },
    .per = .{ .hp = 115, .mp = 70, .hp_regen = 0.18, .mp_regen = 0.15, .ad = 3.0, .armor = 4.8, .mr = 2.0, .as_pct = 0.032 },
    .projectile_speed = 0,
    .visual_base = .sett,
    .resource = .mana,
    .skill_order = .{ 1, 2, 0 },
    .build = &.{ .dorans_ring, .sorc_shoes, .riftmaker, .zhonyas, .rabadons, .void_staff, .liandrys },
    .abilities = .{
        .{ .name = "锁链鞭打", .desc = "甩出双链交叉鞭打并减速，0.6 秒后在交汇点引爆造成高额魔法伤害。", .kind = .special, .style = .arc_slash, .cd = 10, .cd_per = 1, .mana = 55, .dmg = 50, .dmg_per = 20, .ap = 0.75, .dtype = .magic, .range = 775, .radius = 90, .windup = 0.25, .recover = 0.10, .cc = .slow, .cc_amt = 0.30, .cc_dur = 2.0 },
        .{ .name = "弑君突刺", .desc = "向目标突进造成魔法伤害，命中敌方英雄时依据已损失生命值治疗自身。", .kind = .special, .style = .dash_strike, .cd = 12, .cd_per = 1.5, .mana = 55, .dmg = 60, .dmg_per = 35, .ap = 0.50, .dtype = .magic, .range = 400, .radius = 150, .speed = 1500, .windup = 0.10, .recover = 0.10 },
        .{ .name = "潜逃 / 强掳", .desc = "一段短距冲刺并获得护盾；二段掷出锁链拉近自己与首位命中敌人并眩晕。", .kind = .special, .style = .bolt_magic, .cd = 13, .cd_per = 1.0, .mana = 40, .dmg = 60, .dmg_per = 25, .ap = 0.40, .dtype = .magic, .range = 400, .radius = K.e2_w, .speed = 1350, .windup = 0.08, .recover = 0.08, .cc = .stun, .cc_dur = K.e2_stun },
        .{ .name = "其人之道", .desc = "窃取目标敌方英雄的终极技能，在 90 秒内施放一次其大招。", .kind = .special, .style = .ult_control, .cd = 80, .cd_per = 25, .mana = 50, .range = K.r_r, .radius = K.r_r, .windup = 0.15, .recover = 0.10 },
    },
};

fn passiveDamage(g: *const c.Game, e: c.Entity, h: *const c.comp.Hero) f32 {
    return c.effect.levelLerp(h.level, 20.0, 60.0) + c.statsOf(g, e).ap * 0.25;
}
fn findStealTarget(g: *c.Game, e: c.Entity, cursor: ?c.Vec2) c.Entity {
    const team = c.teamOf(g, e);
    const pos = c.posOf(g, e);
    var best: c.Entity = .none;
    var best_d: f32 = c.std.math.floatMax(f32);
    for (g.heroes[1 - team]) |fe| {
        if (!g.aimable(fe, team) or c.kits.realmIsolated(g, e, fe) or c.posOf(g, fe).dist(pos) > K.r_r) continue;
        const d = c.posOf(g, fe).dist(cursor orelse pos);
        if (d < best_d) {
            best_d = d;
            best = fe;
        }
    }
    return best;
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    d.stacks.tick(c.dt);
    if (d.recast.tick(c.dt)) |full_cd| {
        h.cd[2] = full_cd;
        h.cd_max[2] = full_cd;
    }
    if (h.cast.slot == 0 and h.cast.t > 0 and !h.cast.is_override) {
        if (d.u[3] == 0) {
            d.u[3] = 1;
            const pos = c.posOf(g, e);
            const dir = c.dirTo(pos, h.cast.at);
            const perp = c.Vec2.init(-dir.y, dir.x);
            const target_pt = pos.add(dir.mul(@min(pos.dist(h.cast.at), def.abilities[0].range)));
            const team = c.teamOf(g, e);
            for ([_]f32{ K.q_off, -K.q_off }) |off| {
                const start = pos.add(perp.mul(off));
                const delta = target_pt.sub(start);
                g.fx(start, .{ .kind = .telegraph_rect, .dur = h.cast.t, .radius = delta.len(), .width = 16.0, .dir = delta.angle(), .to = target_pt, .team = team, .color = c.style.gold });
            }
        }
    } else d.u[3] = 0;
    if (d.u[0] != 0) {
        d.f[0] -= c.dt;
        if (d.f[0] <= 0) {
            d.u[0] = 0;
            _ = c.circleHit(g, e, d.pt[0], K.q_det, &def.abilities[0], d.f[2], .{ .kind = .slow, .dur = 1.0, .amt = 0.30 }, .{});
            g.emit(.{ .area = .{ .p = d.pt[0], .dir = d.f[3], .radius = K.q_det, .a = &def.abilities[0], .src = e, .variant = 2 } });
        }
    }
    if (d.u[2] != 0) {
        d.f[5] -= c.dt;
        const m = c.mov(g, e);
        if ((m == null or m.?.dash_t <= 0) or d.f[5] <= 0 or (!d.ent[1].isNone() and if (g.aliveUnit(d.ent[1])) |tu| c.posOf(g, e).dist(c.posOf(g, d.ent[1])) <= c.radiusOf(g, e) + tu.radius + 55.0 else true)) {
            d.u[2] = 0;
            const tgt_lock = d.ent[1];
            d.ent[1] = .none;
            if (g.aliveUnit(e) != null) {
                const pos = c.posOf(g, e);
                const team = c.teamOf(g, e);
                const hit_tgt = if (!tgt_lock.isNone() and g.aimable(tgt_lock, team) and !c.kits.realmIsolated(g, e, tgt_lock)) tgt_lock else c.effect.nearestTarget(g, e, team, pos, 150.0, .{});
                if (!hit_tgt.isNone()) {
                    g.hit(.{ .src = e, .dst = hit_tgt, .amount = d.f[4], .dtype = .magic, .flags = .{ .ability = true }, .style = def.abilities[1].style });
                    if (c.unit(g, hit_tgt)) |tu| if (tu.kind == .hero) if (c.hp(g, e)) |hp| {
                        _ = c.healUnit(g, e, e, d.f[8] + (d.f[9] - d.f[8]) * c.std.math.clamp((1.0 - c.hpFrac(hp)) / 0.60, 0.0, 1.0));
                        g.emit(.{ .area = .{ .p = pos, .dir = if (c.pos(g, e)) |p| p.face else 0, .radius = 120.0, .a = &def.abilities[1], .src = e } });
                    };
                }
            }
        }
    }
    if (d.u[4] != 0) {
        d.f[6] -= c.dt;
        if (d.f[6] <= 0) {
            d.u[4] = 0;
            if (g.aliveUnit(e) != null and !(if (c.buf(g, e)) |b| c.effect.blocksCast(b) else false)) if (c.pos(g, e)) |pos| if (c.unit(g, e)) |u| if (c.st(g, e)) |st| {
                const dir = c.dirTo(pos.p, d.pt[2]);
                pos.face = dir.angle();
                g.emit(.{ .release = .{ .src = e, .slot = 2, .p = pos.p, .dir = pos.face, .a = &def.abilities[2] } });
                d.ent[0] = c.spawnLinear(g, e, d.pt[2], &e2_chain_def, def.abilities[2].damage(@max(1, h.rank[2]), st.*), .{ .start = pos.p.add(dir.mul(u.radius)), .dir = dir, .speed = K.e2_spd, .range = K.e2_r, .width = K.e2_w, .pierce = false, .color = def.abilities[2].color });
            };
        }
    }
    if (!d.ent[0].isNone() and g.w.get(d.ent[0], .proj) == null) d.ent[0] = .none;
    if (d.u[6] != 0 and (c.mov(g, e) == null or c.mov(g, e).?.dash_t <= 0)) {
        d.u[6] = 0;
        g.fields.clearSlot(g, e, 2);
        g.emit(.{ .area = .{ .p = d.pt[3], .dir = c.posOf(g, e).sub(d.pt[3]).angle(), .radius = K.e2_w, .a = &def.abilities[2], .src = e, .variant = 2 } });
    }
    if (d.u[5] != 0) {
        d.f[7] -= c.dt;
        if (d.ent[2].isNone() or g.w.get(d.ent[2], .proj) == null or d.f[7] <= 0) {
            d.u[5] = 0;
            d.ent[2] = .none;
            if (g.aliveUnit(d.ent[3]) != null) {
                const tp = c.posOf(g, d.ent[3]);
                const sp = c.posOf(g, e);
                const seg = sp.sub(tp);
                g.emit(.{ .area = .{ .p = tp, .dir = seg.angle(), .radius = @max(seg.len(), 155.0), .a = &def.abilities[3], .src = e, .variant = 1 } });
                g.emit(.{ .area = .{ .p = sp, .dir = seg.angle() + c.std.math.pi, .radius = 120.0, .a = &def.abilities[3], .src = e, .variant = 2 } });
            }
            d.ent[3] = .none;
        }
    }
    if (d.u[1] != 0 and !h.spell.overrides[3].active) {
        d.u[1] = 0;
        const cd = @max(h.cd[3], d.f[1]);
        h.cd[3] = cd;
        h.cd_max[3] = @max(1.0, cd);
        d.f[1] = 0;
    }
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (c.dynConst(h).stacks.count > 0) s.as_pct += 0.30;
}
pub fn canCastDuringDash(h: *const c.comp.Hero, slot: u8) bool {
    return slot == 2 and c.dynConst(h).recast.active();
}
pub fn onAbilityCast(_: *c.Game, _: c.Entity, h: *c.comp.Hero, _: u8) void {
    _ = c.dyn(h).stacks.add(3, K.p_dur);
}
pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return c.dynConst(h).stacks.count > 0;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    return if (c.dynConst(h).stacks.count == 0) .{} else .{ .magic_bonus = passiveDamage(g, e, h), .hit_style = .cleave };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    if (c.dyn(h).stacks.consume(1) == 0) return;
    const pos = c.posOf(g, e);
    const dmg = passiveDamage(g, e, h);
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), pos, K.p_r, .{ .exclude = target }).slice()) |dst| g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .proc = true }, .style = .cleave });
    g.fx(pos, .{ .kind = .ring, .dur = 0.25, .radius = K.p_r, .color = def.abilities[0].color });
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    return !(slot == 3 and !h.spell.overrides[3].active and findStealTarget(g, e, cursor).isNone());
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    if (slot == 3 and h.spell.overrides[3].active) return false;
    const d = c.dyn(h);
    if (slot != 2 or !d.recast.active()) return false;
    if (c.buf(g, e)) |b| if (c.effect.blocksCast(b)) return false;
    _ = d.recast.advance(0);
    const a = &def.abilities[2];
    const cd = a.cooldown(@max(1, h.rank[2]), c.st(g, e).?.*);
    h.cd[2] = cd;
    h.cd_max[2] = cd;
    h.queued = null;
    h.recall = 0;
    h.cast_lock = K.e2_win;
    if (c.mov(g, e)) |m| c.movement.stop(m);
    const pos = c.pos(g, e).?;
    c.unit(g, e).?.reveal = 1.2;
    pos.face = c.dirTo(pos.p, cursor).angle();
    _ = d.stacks.add(3, K.p_dur);
    d.u[4] = 1;
    d.f[6] = K.e2_win;
    d.pt[2] = cursor;
    g.emit(.{ .area = .{ .p = pos.p, .dir = pos.face, .radius = K.e2_w, .a = a, .src = e, .variant = 1 } });
    return true;
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (!flags.ability or flags.proc or tu.kind.structure()) return;
    const d = c.dyn(h);
    const pe = d.ent[0];
    if (pe.isNone()) return;
    if (c.pos(g, pe)) |ppos| if (g.w.get(pe, .proj)) |pproj| {
        const dst_pos = c.posOf(g, dst);
        if (c.Vec2.segDist(dst_pos, ppos.prev, ppos.p) > pproj.width + tu.radius + 4.0) return;
        d.ent[0] = .none;
        const sylas_pos = c.posOf(g, src);
        _ = c.dashUnit(g, src, .{ .cursor = dst_pos, .range = K.e2_r + 100.0, .speed = 1800.0, .wall_mode = .cross_if_landable });
        const pull_dur = if (c.mov(g, src)) |m| @max(m.dash_t, 0.12) else 0.25;
        g.fields.clearSlot(g, src, 2);
        if (g.fields.allocSlot()) |fi| g.fields.list[fi] = .{ .kind = .tether, .owner = src, .target = dst, .team = c.teamOf(g, src), .p = sylas_pos, .radius = K.e2_r + 400.0, .left = pull_dur + 0.05, .dur = pull_dur + 0.05, .slot = 2, .resolve_pull = false, .follow_owner = true };
        d.u[6] = 1;
        d.pt[3] = dst_pos;
        c.displaceUnit(g, dst, sylas_pos, -120.0);
        _ = c.applyCc(g, src, dst, .stun, K.e2_stun, 0);
        return;
    };
    d.ent[0] = .none;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const rank = @max(1, ctx.spell.rank);
    const pos = c.posOf(ctx.g, ctx.e);
    if (c.unit(ctx.g, ctx.e) == null) return;
    const team = c.teamOf(ctx.g, ctx.e);
    const d = c.dyn(ctx.h);
    switch (ctx.slot) {
        0 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const perp = c.Vec2.init(-dir.y, dir.x);
            const target_pt = pos.add(dir.mul(@min(pos.dist(ctx.cursor), ctx.spell.def.range)));
            var seen: [32]c.Entity = @splat(.none);
            var seen_n: usize = 0;
            const starts = [2]c.Vec2{ pos.add(perp.mul(K.q_off)), pos.sub(perp.mul(K.q_off)) };
            for (starts) |start| {
                const delta = target_pt.sub(start);
                outer: for (c.effect.queryRect(ctx.g, ctx.e, team, start, delta.angle(), delta.len() + 30.0, K.q_hw, .{}).slice()) |dst| {
                    for (seen[0..seen_n]) |s| if (s.eql(dst)) continue :outer;
                    if (seen_n < seen.len) {
                        seen[seen_n] = dst;
                        seen_n += 1;
                    }
                    if (c.kits.realmIsolated(ctx.g, ctx.e, dst)) continue;
                    ctx.g.hit(.{ .src = ctx.e, .dst = dst, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style });
                    _ = c.applyCc(ctx.g, ctx.e, dst, .slow, ctx.spell.def.cc_dur, c.manaLinear(rank, 0.25, 0.05));
                }
            }
            for (starts) |start| {
                const delta = target_pt.sub(start);
                ctx.g.emit(.{ .area = .{ .p = start, .dir = delta.angle(), .radius = @max(delta.len(), 155.0), .a = ctx.spell.def, .src = ctx.e, .variant = 3 } });
            }
            ctx.g.emit(.{ .area = .{ .p = target_pt, .dir = dir.angle(), .radius = K.q_det, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });
            ctx.g.fx(target_pt, .{ .kind = .telegraph_ring, .dur = K.q_del, .radius = K.q_det, .team = team, .color = c.style.vfx_pal.shadow });
            d.u[0] = 1;
            d.f[0] = K.q_del;
            d.f[2..4].* = .{ c.manaLinear(rank, 70.0, 30.0) + ctx.stats.ap * 0.75, dir.angle() };
            d.pt[0] = target_pt;
        },
        1 => {
            var best: [2]c.Entity = @splat(.none);
            var bd: [2]f32 = @splat(320.0);
            var q = ctx.g.w.query(&.{ .unit, .pos, .health });
            while (q.next()) |r| {
                const u = r.get(.unit);
                const dc = r.get(.pos).p.dist(ctx.cursor) - u.radius;
                if (u.kind.structure() or !ctx.g.aimable(r.e, team) or c.kits.realmIsolated(ctx.g, ctx.e, r.e) or r.get(.pos).p.dist(pos) - u.radius > ctx.spell.def.range + 60.0 or dc > 320.0) continue;
                const s: usize = @intFromBool(u.kind != .hero);
                if (dc < bd[s]) {
                    bd[s] = dc;
                    best[s] = r.e;
                }
            }
            const tgt = if (!best[0].isNone()) best[0] else best[1];
            _ = c.dashUnit(ctx.g, ctx.e, .{ .cursor = if (!tgt.isNone()) c.posOf(ctx.g, tgt) else ctx.cursor, .range = ctx.spell.def.range, .speed = ctx.spell.def.speed, .wall_mode = .cross_if_landable });
            const r_f: f32 = @floatFromInt(rank -| 1);
            d.u[2] = 1;
            d.ent[1] = tgt;
            d.f[4..6].* = .{ ctx.dmg, 0.35 };
            d.f[8..10].* = .{ 20.0 + 10.0 * r_f + ctx.stats.ap * 0.20, 80.0 + 40.0 * r_f + ctx.stats.ap * 0.60 };
            d.pt[1] = ctx.cursor;
            if (c.atk(ctx.g, ctx.e)) |at| at.cd = 0;
        },
        2 => {
            _ = c.dashUnit(ctx.g, ctx.e, .{ .cursor = ctx.cursor, .range = ctx.spell.def.range, .speed = ctx.spell.def.speed, .wall_mode = .cross_if_landable });
            c.shieldUnit(ctx.g, ctx.e, c.manaLinear(rank, 60.0, 20.0) + ctx.stats.ap * 0.50, 2.5);
            d.recast.arm(ctx.spell.def.cooldown(rank, ctx.stats), K.e_win, 2);
            ctx.h.cd[2] = 0;
            ctx.h.cd_max[2] = 1.0;
        },
        3 => {
            const tgt = findStealTarget(ctx.g, ctx.e, ctx.cursor);
            const th = if (!tgt.isNone()) c.hero(ctx.g, tgt) else null;
            if (th == null) {
                ctx.h.cd[3] = 0;
                return;
            }
            c.spellbook.stealAbility(ctx.h, 3, th.?.kind, 3, @max(1, rank), 90.0, true);
            d.f[1] = @max(10.0 - 2.0 * @as(f32, @floatFromInt(rank -| 1)), ctx.spell.def.cooldown(rank, ctx.stats));
            d.u[1] = 1;
            ctx.h.cd[3] = 0;
            ctx.h.cd_max[3] = 1.0;
            d.ent[2..4].* = .{ c.spawnHoming(ctx.g, ctx.e, tgt, ctx.spell.def, 0, .{ .start = pos, .speed = 2600.0, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .size = 30.0, .blockable = false, .reflectable = false }), tgt };
            d.u[5] = 1;
            d.f[7] = 0.45;
        },
        else => {},
    }
}

test "sylas kit" {
    _ = c.kit_api.build(@This());
    const t = c.std.testing;
    try t.expect(def.abilities.len == 4 and def.base.hp > 0 and def.build.len > 0);
    var r = try c.Rig.init(.sylas);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    const p0 = r.myPos();
    r.foeAt(p0.x + 220, p0.y);
    const foe_hp0 = r.foeHp(r.foe);
    for ([_]u8{ 0, 1, 2, 0 }) |sl| onAbilityCast(r.g, r.me, h, sl);
    try t.expectEqual(@as(u8, 3), c.dynConst(h).stacks.count);
    try t.expect(empoweredAttack(h));
    var st = c.st(r.g, r.me).?.*;
    const base_as = st.as_pct;
    stats(h, &st);
    try t.expect(st.as_pct > base_as and modifyBasicAttack(r.g, r.me, h, r.foe).magic_bonus > 0);
    onBasicAttack(r.g, r.me, r.foe);
    try t.expectEqual(@as(u8, 2), c.dynConst(h).stacks.count);
    r.cast(0, r.foePos());
    r.tick();
    try t.expect(r.hasFx(.telegraph_rect));
    r.run(0.35);
    try t.expect(r.hasFx(.telegraph_ring));
    r.run(0.70);
    try t.expect(r.foeHp(r.foe) < foe_hp0);
    const mhp = c.hp(r.g, r.me).?;
    mhp.hp = mhp.max * 0.35;
    const hp_before_w = mhp.hp;
    special(.{ .g = r.g, .e = r.me, .h = h, .slot = 1, .spell = .{ .def = &def.abilities[1], .owner_kind = h.kind, .origin_slot = 1, .rank = 5 }, .dmg = def.abilities[1].damage(5, st), .cursor = r.foePos(), .stats = st });
    r.run(0.15);
    try t.expect(mhp.hp > hp_before_w);
    special(.{ .g = r.g, .e = r.me, .h = h, .slot = 2, .spell = .{ .def = &def.abilities[2], .owner_kind = h.kind, .origin_slot = 2, .rank = 5 }, .dmg = 0, .cursor = p0.add(.{ .x = -120, .y = 0 }), .stats = st });
    try t.expect(c.dynConst(h).recast.active() and canCastDuringDash(h, 2));
    try t.expect(intercept(r.g, r.me, h, 2, r.foePos()) and !c.dynConst(h).recast.active());
    r.run(0.45);
    try t.expect(r.hasBuff(r.foe, .stun) and canCast(r.g, r.me, h, 3, r.foePos()));
    special(.{ .g = r.g, .e = r.me, .h = h, .slot = 3, .spell = .{ .def = &def.abilities[3], .owner_kind = h.kind, .origin_slot = 3, .rank = 3 }, .dmg = 0, .cursor = r.foePos(), .stats = st });
    try t.expect(h.spell.overrides[3].active and h.spell.overrides[3].origin_slot == 3 and !intercept(r.g, r.me, h, 3, r.foePos()));
    r.run(0.35);
    try t.expect(h.spell.overrides[3].active);
}
