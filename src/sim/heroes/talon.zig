const c = @import("common.zig");

const K = .{ .w_dur = @as(f32, 6.0), .w_spd = @as(f32, 2500.0), .w_ret = @as(f32, 3200.0), .w_r = @as(f32, 900.0), .w_w = @as(f32, 40.0), .w_ret_t = @as(f32, 900.0 / 2500.0) + @as(f32, 0.58), .w_win = @as(f32, 2.40), .e_r = @as(f32, 725.0), .r_dur = @as(f32, 2.5), .r_r = @as(f32, 550.0) };

pub const def: c.data.HeroDef = .{
    .name = "泰隆",
    .title = "刀锋之影",
    .role = "刺客",
    .lore = "潜行于阴影与高墙之间的致命刺客，三道伤口即是死期。",
    .passive = .{ "刀锋之末", "技能命中叠加至多3层伤口（持续6秒）；对3层伤口的敌人普攻引爆重度物理流血。" },
    .visual_base = .fiora,
    .resource = .mana,
    .projectile_speed = 0,
    .base = .{ .hp = 658, .mp = 400, .hp_regen = 1.7, .mp_regen = 1.5, .ad = 68, .armor = 30, .mr = 39, .attack_speed = 0.625, .ms = 335, .range = 125 },
    .per = .{ .hp = 109, .mp = 37, .hp_regen = 0.15, .mp_regen = 0.16, .ad = 3.1, .armor = 4.7, .mr = 2.05, .as_pct = 0.029 },
    .skill_order = .{ 1, 0, 2 },
    .build = &.{ .dorans_blade, .ionian_boots, .eclipse, .bastionbreaker, .deaths_dance, .bloodthirster },
    .abilities = .{
        .{ .name = "诺克萨斯外交", .desc = "突刺至目标造成物理伤害；近战贴身改为1.5倍必爆。击杀目标返还50%冷却并治疗自身。", .kind = .special, .style = .dash_strike, .cd = 8, .cd_per = 0.5, .mana = 40, .dmg = 65, .dmg_per = 20, .dtype = .physical, .range = 575, .windup = 0.12, .recover = 0.08 },
        .{ .name = "锄爪", .desc = "扇形掷出三枚飞刀，去程与返程均造成物理伤害；返程命中造成高额减速。", .kind = .special, .style = .bolt_phys, .cd = 9, .cd_per = 0.5, .mana = 50, .dmg = 50, .dmg_per = 10, .dtype = .physical, .range = K.w_r, .radius = K.w_w, .speed = K.w_spd, .pierce = true, .windup = 0.22, .recover = 0.08 },
        .{ .name = "刺客之道", .desc = "翻越指针方向上的地形墙体；每段墙体在翻越后进入独立长冷却。", .kind = .special, .style = .dash_strike, .cd = 2, .mana = 0, .dtype = .physical, .range = K.e_r, .windup = 0, .recover = 0.08 },
        .{ .name = "暗影袭击", .desc = "散出刀阵造成伤害并进入2.5秒隐身与加速；普攻、Q或再次施放将刀阵聚拢至目标。", .kind = .special, .style = .ult_burst, .cd = 100, .cd_per = 20, .mana = 100, .dmg = 90, .dmg_per = 45, .dtype = .physical, .range = K.r_r, .radius = K.r_r, .ms_pct = 0.40, .buff_dur = K.r_dur, .windup = 0, .recover = 0.05 },
    },
};

fn bonusAd(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return @max(0.0, st.ad - (c.data.hero(h.kind).base.ad + c.data.hero(h.kind).per.ad * @as(f32, @floatFromInt(h.level - 1))));
}
fn findVault(g: *const c.Game, pos: c.Vec2, cursor: c.Vec2) ?[2]c.Vec2 {
    const dir = c.dirTo(pos, cursor);
    var d: f32 = 25.0;
    while (d <= K.e_r) : (d += 25.0) if (!g.nav.walkable(pos.add(dir.mul(d)))) {
        var d2: f32 = d + 25.0;
        while (d2 <= @min(d + 825.0, 1100.0)) : (d2 += 25.0) {
            const land = pos.add(dir.mul(d2));
            if (g.nav.walkable(land)) return .{ pos.add(dir.mul(d)).lerp(pos.add(dir.mul(d2 - 25.0)), 0.5), land };
        }
        return null;
    };
    return null;
}
fn isWallOnCd(h: *const c.comp.Hero, wall: c.Vec2) bool {
    for (0..3) |i| if (c.dynConst(h).f[6 + i] > 0 and c.dynConst(h).pt[1 + i].dist(wall) <= 350.0) return true;
    return false;
}
fn findQTarget(g: *c.Game, e: c.Entity, pos: c.Vec2, cursor: ?c.Vec2) c.Entity {
    const team = c.teamOf(g, e);
    if (cursor) |cur| {
        var best: c.Entity = .none;
        var best_score: f32 = c.std.math.floatMax(f32);
        var q = g.w.query(&.{ .unit, .pos, .health });
        while (q.next()) |r| {
            const tp = r.get(.pos).p;
            if (!r.get(.unit).kind.structure() and g.aimable(r.e, team) and !c.kits.realmIsolated(g, e, r.e) and tp.dist(pos) - r.get(.unit).radius <= def.abilities[0].range and tp.dist(cur) < best_score) {
                best_score = tp.dist(cur);
                best = r.e;
            }
        }
        if (!best.isNone()) return best;
    }
    return c.nearestEnemy(g, e, pos, def.abilities[0].range);
}
fn syncWoundBuff(g: *c.Game, src: c.Entity, target: c.Entity, val: u8, dur: f32) void {
    const bf = c.buf(g, target) orelse return;
    for (&bf.list) |*bx| if (bx.kind == .stats and bx.src.eql(src)) {
        if (val == 0) {
            bx.kind = .none;
            bf.settle();
        } else bx.* = .{ .kind = .stats, .value = @floatFromInt(val), .time = dur, .src = src };
        return;
    };
    if (val > 0) bf.add(.{ .kind = .stats, .value = @floatFromInt(val), .time = dur, .src = src });
}
fn addWound(g: *c.Game, src: c.Entity, h: *c.comp.Hero, target: c.Entity) void {
    const dyn = c.dyn(h);
    var evict_idx: usize = 0;
    var lowest: f32 = c.std.math.floatMax(f32);
    const idx = for (0..3) |i| {
        if (dyn.ent[i].eql(target)) {
            if (dyn.u[i] == 4) return;
            dyn.u[i] = @min(@as(u8, 3), dyn.u[i] + 1);
            break i;
        }
        const score: f32 = if (dyn.u[i] == 0) -1.0 else if (dyn.u[i] == 4) 1000.0 + dyn.f[i] else @as(f32, @floatFromInt(dyn.u[i])) * 10.0 + dyn.f[i];
        if (score < lowest) {
            lowest = score;
            evict_idx = i;
        }
    } else blk: {
        if (!dyn.ent[evict_idx].isNone() and dyn.u[evict_idx] > 0) syncWoundBuff(g, src, dyn.ent[evict_idx], 0, 0);
        dyn.ent[evict_idx] = target;
        dyn.u[evict_idx] = 1;
        dyn.f[3 + evict_idx] = 0;
        break :blk evict_idx;
    };
    dyn.f[idx] = K.w_dur;
    syncWoundBuff(g, src, target, dyn.u[idx], K.w_dur);
}
fn findWoundSlot(h: *const c.comp.Hero, target: c.Entity) ?usize {
    for (0..3) |i| if (c.dynConst(h).u[i] > 0 and c.dynConst(h).ent[i].eql(target)) return i;
    return null;
}
fn convergeR2(g: *c.Game, e: c.Entity, h: *c.comp.Hero, converge_pos: c.Vec2, converge_target: c.Entity) void {
    const dyn = c.dyn(h);
    if (dyn.u[4] == 0) return;
    const r_center = dyn.pt[0];
    dyn.u[4] = 0;
    dyn.recast.reset();
    if (c.unit(g, e)) |u| u.stealth = .none;
    if (c.buf(g, e)) |b| b.remove(.ms);
    const dmg = c.manaLinear(if (dyn.u[6] > 0) dyn.u[6] else @max(1, h.rank[3]), 90.0, 45.0) + bonusAd(h, c.st(g, e).?.*);
    dyn.f[9] = g.time;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        const tp = r.get(.pos).p;
        if (!tu.kind.structure() and g.targetable(r.e, c.teamOf(g, e)) and !c.kits.realmIsolated(g, e, r.e) and (tp.dist(converge_pos) <= 450.0 + tu.radius or tp.dist(r_center) <= K.r_r + tu.radius or c.Vec2.segDist(tp, r_center, converge_pos) <= 250.0 + tu.radius)) g.hit(.{ .src = e, .dst = r.e, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .ult_burst });
    }
    const track = !converge_target.isNone() and g.aliveUnit(converge_target) != null;
    var pq = g.w.query(&.{ .proj, .pos });
    while (pq.next()) |pr| {
        const p = pr.get(.proj);
        if (!p.src.eql(e) or p.vfx_slot != 3) continue;
        p.no_collide = true;
        p.speed = 4400.0;
        p.vfx_variant = 2;
        p.mode = if (track) .homing else .boomerang_back;
        p.target = if (track) converge_target else .none;
    }
    g.emit(.{ .area = .{ .p = converge_pos, .dir = 0, .radius = 450, .a = c.abilityOf(h, 3), .src = e, .variant = 2 } });
}
fn deliverQHit(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity, dmg: f32, is_crit: bool) void {
    const dyn = c.dyn(h);
    if (g.aliveUnit(target) == null or c.kits.realmIsolated(g, e, target)) return;
    const tp = c.posOf(g, target);
    dyn.f[10] = g.time;
    dyn.ent[3] = target;
    g.hit(.{ .src = e, .dst = target, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true, .crit = is_crit }, .style = if (is_crit) .arc_slash else .dash_strike });
    g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(c.posOf(g, e), tp).angle(), .radius = 180, .a = c.abilityOf(h, 0), .src = e, .variant = if (is_crit) 2 else 1 } });
    if (c.atk(g, e)) |at| at.cd = 0;
    if (dyn.u[4] > 0) convergeR2(g, e, h, tp, target);
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    return if (slot == 1) c.manaLinear(h.rank[1], 50.0, 5.0) else c.abilityOf(h, slot).mana;
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    const pos = c.posOf(g, e);
    if (slot == 0) return !findQTarget(g, e, pos, cursor).isNone();
    if (slot == 2) return if (cursor) |cur| if (findVault(g, pos, cur)) |v| !isWallOnCd(h, v[0]) else false else true;
    return true;
}
pub fn onAbilityCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8) void {
    if (c.dyn(h).u[4] == 1 and (slot == 1 or slot == 2)) {
        c.dyn(h).u[4] = 2;
        if (c.unit(g, e)) |u| u.stealth = .none;
    }
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    if (slot != 3 or c.dyn(h).u[4] == 0) return false;
    if (c.buf(g, e)) |b| if (c.effect.blocksCast(b)) return false;
    convergeR2(g, e, h, c.posOf(g, e), .none);
    return true;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const dyn = c.dyn(ctx.h);
    const pos = c.posOf(ctx.g, ctx.e);
    const u = c.unit(ctx.g, ctx.e).?;
    const b_ad = bonusAd(ctx.h, ctx.stats);
    switch (ctx.slot) {
        0 => {
            const target = findQTarget(ctx.g, ctx.e, pos, ctx.cursor);
            if (target.isNone()) return;
            const tp = c.posOf(ctx.g, target);
            const tu = c.unit(ctx.g, target).?;
            const dmg = c.manaLinear(ctx.spell.rank, 65.0, 20.0) + b_ad;
            if (pos.dist(tp) - u.radius - tu.radius <= 175.0) {
                deliverQHit(ctx.g, ctx.e, ctx.h, target, dmg * 1.5, true);
            } else if (c.dashUnit(ctx.g, ctx.e, .{ .cursor = tp, .range = @min(ctx.spell.def.range, @max(pos.dist(tp) - u.radius - tu.radius * 0.55, 25.0)), .speed = 1650.0, .slot = 0, .wall_mode = .cross_if_landable, .arc_h = 1.4 })) {
                dyn.u[3] = ctx.spell.rank;
                dyn.ent[3] = target;
                dyn.f[11] = dmg;
            } else deliverQHit(ctx.g, ctx.e, ctx.h, target, dmg, false);
        },
        1 => {
            for ([3]f32{ -0.22, 0.0, 0.22 }) |off| _ = c.spawnBoomerang(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, c.manaLinear(ctx.spell.rank, 50.0, 10.0) + 0.40 * b_ad, .{ .dir = c.Vec2.fromAngle(c.dirTo(pos, ctx.cursor).angle() + off), .speed = K.w_spd, .range = K.w_r, .width = K.w_w, .return_dmg = c.manaLinear(ctx.spell.rank, 60.0, 30.0) + 0.90 * b_ad, .dtype = .physical, .return_dtype = .physical, .color = c.data.hero(ctx.h.kind).color, .vfx_slot = 1 });
            dyn.u[5] = ctx.spell.rank;
            dyn.u[7] = 0;
            dyn.stacks.timer = K.w_win;
        },
        2 => {
            if (c.buf(ctx.g, ctx.e)) |b| if (c.effect.blocksDash(b)) return;
            const v = findVault(ctx.g, pos, ctx.cursor) orelse return;
            if (isWallOnCd(ctx.h, v[0])) return;
            const m = c.mov(ctx.g, ctx.e).?;
            c.movement.dashTo(m, pos, c.kits.clampPos(ctx.g, ctx.e, v[1]), 1250.0, 2);
            m.dash_arc_h = 2.4;
            c.pos(ctx.g, ctx.e).?.face = v[1].sub(pos).angle();
            dyn.u[3] = 0;
            dyn.stacks.count = 1;
            const wall_cd = (160.0 - 25.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1))) * 100.0 / (100.0 + ctx.stats.haste);
            var best: usize = 0;
            for (0..3) |i| {
                if (dyn.f[6 + i] <= 0 or dyn.pt[1 + i].dist(v[0]) <= 350.0) {
                    best = i;
                    break;
                }
                if (dyn.f[6 + i] < dyn.f[6 + best]) best = i;
            }
            dyn.pt[1 + best] = v[0];
            dyn.f[6 + best] = wall_cd;
            ctx.g.fx(v[0], .{ .kind = .wall_contour, .dur = wall_cd, .radius = 880.0, .color = c.style.vfx_pal.blood });
        },
        3 => {
            dyn.u[4] = 1;
            dyn.u[6] = ctx.spell.rank;
            dyn.pt[0] = pos;
            dyn.f[9] = ctx.g.time;
            dyn.recast.arm(ctx.h.cd[3], K.r_dur, 2);
            u.stealth = .invisible;
            u.reveal = 0;
            c.addMs(ctx.g, ctx.e, c.manaLinear(ctx.spell.rank, 0.40, 0.15), K.r_dur, false);
            for (0..12) |bi| {
                const pe = c.spawnBoomerang(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, 0, .{ .dir = c.Vec2.fromAngle(@as(f32, @floatFromInt(bi)) * (c.std.math.tau / 12.0)), .speed = 3400.0, .range = K.r_r, .width = 36, .dtype = .physical, .return_dtype = .physical, .blockable = false, .reflectable = false, .color = c.data.hero(ctx.h.kind).color, .vfx_slot = 3 });
                if (ctx.g.w.get(pe, .proj)) |pr| pr.no_collide = true;
            }
            _ = c.circleHit(ctx.g, ctx.e, pos, K.r_r, ctx.spell.def, c.manaLinear(ctx.spell.rank, 90.0, 45.0) + b_ad, .{}, .{});
            ctx.g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = K.r_r, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });
        },
        else => {},
    }
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    const dyn = c.dyn(h);
    if (c.unit(g, target)) |tu| if (!tu.kind.structure()) if (findWoundSlot(h, target)) |idx| {
        if (dyn.u[idx] >= 3 and dyn.u[idx] < 4) {
            dyn.u[idx] = 4;
            dyn.f[idx] = 2.0;
            dyn.f[3 + idx] = (c.effect.levelLerp(h.level, 80.0, 303.0) + 2.10 * bonusAd(h, c.st(g, e).?.*)) / 2.0;
            syncWoundBuff(g, e, target, 4, 2.0);
            g.fx(c.posOf(g, target), .{ .kind = .burst, .dur = 0.35, .radius = 120, .color = c.style.vfx_pal.blood });
        } else if (dyn.u[idx] < 4) {
            dyn.f[idx] = K.w_dur;
            syncWoundBuff(g, e, target, dyn.u[idx], K.w_dur);
        }
    };
    if (dyn.u[4] > 0) convergeR2(g, e, h, c.posOf(g, target), target);
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    if (!flags.ability or flags.proc or tu.kind.structure() or dealt <= 0) return;
    const dyn = c.dyn(h);
    const w_is_return = (K.w_win - dyn.stacks.timer) >= K.w_ret_t - 0.02;
    if (!((dyn.f[9] > 0 and g.time - dyn.f[9] <= c.dt * 1.5) or (dyn.f[10] > 0 and g.time - dyn.f[10] <= c.dt * 1.5)) and dyn.stacks.timer > 0 and dyn.u[5] > 0) {
        const shift: u3 = if (w_is_return) 4 else 0;
        if (findWoundSlot(h, dst)) |slot| if ((dyn.u[7] & (@as(u8, 1) << (shift + @as(u3, @intCast(slot))))) != 0) return;
        addWound(g, src, h, dst);
        if (findWoundSlot(h, dst)) |slot| dyn.u[7] |= @as(u8, 1) << (shift + @as(u3, @intCast(slot)));
        if (w_is_return) _ = c.applyCc(g, src, dst, .slow, 1.0, c.manaLinear(dyn.u[5], 0.40, 0.05));
    } else addWound(g, src, h, dst);
}
pub fn onKill(g: *c.Game, killer: c.Entity, kh: *c.comp.Hero, victim: c.Entity, _: c.data.UnitKind) void {
    const dyn = c.dyn(kh);
    if (victim.eql(dyn.ent[3]) and g.time - dyn.f[10] <= 0.15) {
        kh.cd[0] *= 0.5;
        _ = c.healUnit(g, killer, killer, c.effect.levelLerp(kh.level, 9.0, 60.0));
        dyn.ent[3] = .none;
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const dyn = c.dyn(h);
    const caster_pos = c.posOf(g, e);
    dyn.stacks.tick(c.dt);
    if (dyn.stacks.timer > 0 and dyn.u[5] > 0) {
        const w_elapsed = K.w_win - dyn.stacks.timer;
        const ret = w_elapsed >= K.w_ret_t;
        const spin_cue_fire = !ret and w_elapsed >= K.w_ret_t - 0.22 and (dyn.u[7] & 0x08) == 0;
        var pq = g.w.query(&.{ .proj, .pos });
        while (pq.next()) |pr| {
            const p = pr.get(.proj);
            if (!p.src.eql(e) or p.vfx_slot != 1 or p.mode != .boomerang_back) continue;
            p.speed = if (ret) K.w_ret else 0.0;
            p.no_collide = !ret;
            p.vfx_variant = if (ret) 3 else if (w_elapsed < K.w_ret_t - 0.22) 1 else 2;
            if (!ret) {
                pr.get(.pos).face = p.dir.angle() + c.std.math.pi;
                if (spin_cue_fire) g.emit(.{ .area = .{ .p = pr.get(.pos).p, .dir = pr.get(.pos).face, .radius = 56.0, .a = c.abilityOf(h, 1), .src = e, .variant = 2 } });
            } else if ((dyn.u[7] & 0x80) == 0 and pr.get(.pos).p.dist(caster_pos) <= 85.0) {
                dyn.u[7] |= 0x80;
                g.emit(.{ .area = .{ .p = caster_pos, .dir = pr.get(.pos).face, .radius = 120, .a = c.abilityOf(h, 1), .src = e, .variant = 1 } });
            }
        }
        if (spin_cue_fire) dyn.u[7] |= 0x08;
    }
    for (dyn.f[6..9]) |*t| c.tickDown(t, c.dt);
    if (c.mov(g, e).?.dash_t <= 0) {
        if (dyn.stacks.count > 0) {
            dyn.stacks.count = 0;
            g.emit(.{ .area = .{ .p = caster_pos, .dir = c.pos(g, e).?.face, .radius = 120, .a = c.abilityOf(h, 2), .src = e, .variant = 1 } });
        }
        if (dyn.u[3] > 0) {
            const target = dyn.ent[3];
            const dmg = dyn.f[11];
            dyn.u[3] = 0;
            dyn.f[11] = 0;
            deliverQHit(g, e, h, target, dmg, false);
        }
    }
    for (0..3) |i| {
        if (dyn.u[i] == 0) continue;
        const target = dyn.ent[i];
        if (g.aliveUnit(target) != null) {
            if (dyn.u[i] == 4) g.hit(.{ .src = e, .dst = target, .amount = dyn.f[3 + i] * c.dt, .dtype = .physical, .flags = .{ .proc = true }, .style = .arc_slash });
            if (!c.tickWindow(&dyn.f[i])) continue;
            syncWoundBuff(g, e, target, 0, 0);
        }
        dyn.u[i] = 0;
        dyn.f[i] = 0;
        dyn.f[3 + i] = 0;
        dyn.ent[i] = .none;
    }
    if (dyn.u[4] > 0) {
        if (dyn.u[4] == 1) if (c.unit(g, e)) |u| {
            u.stealth = .invisible;
            u.reveal = 0;
        };
        const prev_r_t = dyn.recast.timer;
        const r_expired = dyn.recast.tick(c.dt) != null;
        var rpq = g.w.query(&.{ .proj, .pos });
        while (rpq.next()) |pr| {
            const p = pr.get(.proj);
            if (!p.src.eql(e) or p.vfx_slot != 3 or p.mode != .boomerang_back) continue;
            p.speed = 0.0;
            p.vfx_variant = if (dyn.recast.timer > 0.55) 1 else 3;
            if (prev_r_t > 0.55 and dyn.recast.timer <= 0.55 and !r_expired) g.emit(.{ .area = .{ .p = pr.get(.pos).p, .dir = pr.get(.pos).face, .radius = 48.0, .a = c.abilityOf(h, 3), .src = e, .variant = 3 } });
        }
        if (r_expired) convergeR2(g, e, h, caster_pos, .none);
    }
}

fn castRun(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) f32 {
    const hp0 = r.foeHp(r.foe);
    r.cast(slot, at);
    r.run(sec);
    return hp0;
}
test "talon kit" {
    var r = try c.Rig.init(.talon);
    defer r.deinit();
    const t = c.std.testing;
    r.maxFoe();
    r.meAt(7000, 7000);
    r.foeAt(7340, 7000);
    const h = c.hero(r.g, r.me).?;
    const hp0 = castRun(&r, 1, r.foePos(), 1.65);
    try t.expect(r.foeHp(r.foe) < hp0 and c.dynConst(h).u[findWoundSlot(h, r.foe).?] == 2);
    _ = castRun(&r, 0, r.foePos(), 0.45);
    try t.expectEqual(@as(u8, 3), c.dynConst(h).u[findWoundSlot(h, r.foe).?]);
    const hp_before_pop = r.foeHp(r.foe);
    r.attack(r.foe);
    r.run(2.2);
    try t.expect(r.foeHp(r.foe) < hp_before_pop - 150.0);
    h.cd[0] = 0;
    h.mp = 400;
    r.meAt(7000, 7000);
    r.foeAt(7120, 7000);
    const hp_q = castRun(&r, 0, r.foePos(), 0.25);
    try t.expect(r.foeHp(r.foe) < hp_q - 100.0);
    c.hp(r.g, r.foe).?.hp = c.hp(r.g, r.foe).?.max;
    _ = castRun(&r, 3, r.foePos(), c.dt);
    try t.expectEqual(c.comp.Stealth.invisible, c.unit(r.g, r.me).?.stealth);
    const hp_r = castRun(&r, 3, r.foePos(), 0.2);
    try t.expect(c.unit(r.g, r.me).?.stealth == .none and r.foeHp(r.foe) < hp_r);
    var y: f32 = 4000;
    const pair: [2]c.Vec2 = outer: while (y < 10000) : (y += 100) {
        var x: f32 = 4000;
        while (x < 10000) : (x += 100) if (r.g.nav.walkable(.{ .x = x, .y = y }) and findVault(r.g, .{ .x = x, .y = y }, .{ .x = x + 600, .y = y }) != null) break :outer .{ .{ .x = x, .y = y }, .{ .x = x + 600, .y = y } };
    } else return error.TestExpectedVaultWall;
    r.meAt(pair[0].x, pair[0].y);
    _ = castRun(&r, 2, pair[1], 1.0);
    try t.expect(r.myPos().dist(pair[0]) > 150.0 and r.hasFx(.wall_contour));
    const after_vault = r.myPos();
    h.cd[2] = 0;
    _ = castRun(&r, 2, pair[0], 0.25);
    try t.expect(r.myPos().dist(after_vault) < 10.0);
}
