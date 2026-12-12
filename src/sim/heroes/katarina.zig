const c = @import("common.zig");

const K = .{ .dag_tag = @as(u8, 77), .dag_r = @as(f32, 100), .spin_r = @as(f32, 340), .q_r = @as(f32, 625), .q_v = @as(f32, 1600), .ring_r = @as(f32, 140), .e_r = @as(f32, 725), .e_dmg_r = @as(f32, 250), .r_r = @as(f32, 550) };
pub const def: c.data.HeroDef = .{
    .name = "卡特琳娜",
    .title = "不祥之刃",
    .role = "刺客",
    .lore = "诺克萨斯最致命的刺客，拾起旋转落地的匕首在敌阵中瞬间收割。",
    .passive = .{ "贪婪", "参与击杀英雄使所有技能当前冷却减少 15 秒；拾取匕首横扫周围造成魔法伤害并大幅返还瞬步冷却。" },
    .base = .{ .hp = 672, .mp = 0, .hp_regen = 1.5, .mp_regen = 0, .armor = 28, .ad = 58, .mr = 32, .ms = 335, .range = 125, .attack_speed = 0.658 },
    .per = .{ .hp = 108, .mp = 0, .hp_regen = 0.14, .mp_regen = 0, .armor = 4.7, .ad = 3.2, .mr = 2.05, .as_pct = 0.0274 },
    .projectile_speed = 0,
    .visual_base = .fiora,
    .resource = .none,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .riftmaker, .liandrys, .rabadons, .void_staff },
    .abilities = .{
        .{ .name = "弹射之刃", .desc = "向目标敌人投掷匕首造成 80/115/150/185/220(+40% AP) 魔法伤害，弹射至多 2 名额外敌人，并在首个目标后方落下一把匕首。", .kind = .special, .style = .bolt_magic, .cd = 11, .cd_per = 1, .mana = 0, .dmg = 80, .dmg_per = 35, .ap = 0.40, .dtype = .magic, .range = K.q_r, .radius = 450, .speed = K.q_v, .windup = 0.25, .recover = 0.08 },
        .{ .name = "准备", .desc = "向空中抛出一把匕首，获得 1.25 秒持续衰减的 50/60/70/80/90% 移速与幽灵状态，1.25 秒后匕首落地。", .kind = .special, .style = .buff_haste, .cd = 15, .cd_per = 1, .mana = 0, .ms_pct = 0.50, .buff_dur = 1.25, .windup = 0, .recover = 0 },
        .{ .name = "瞬步", .desc = "闪烁至匕首、敌人或友军位置，重置普攻并对最近敌人造成 20/30/40/50/60(+40% AD)(+25% AP) 魔法伤害并触发攻击特效。", .kind = .special, .style = .dash_strike, .cd = 12, .cd_per = 1, .mana = 0, .dmg = 20, .dmg_per = 10, .ad = 0.40, .ap = 0.25, .dtype = .magic, .range = K.e_r, .radius = K.e_dmg_r, .windup = 0.06, .recover = 0.05 },
        .{ .name = "死亡莲花", .desc = "原地引导 2.5 秒向周围至多 3 名敌方英雄急速投掷匕首，造成魔法、额外攻速物理与攻击特效伤害，并施加 60% 重伤 3 秒。", .kind = .special, .style = .ult_burst, .cd = 75, .cd_per = 15, .mana = 0, .dmg = 25, .dmg_per = 12.5, .ap = 0.19, .dtype = .magic, .range = K.r_r, .radius = K.r_r, .windup = 0, .recover = 0 },
    },
};

fn eRefundFrac(level: u8) f32 {
    return if (level >= 16) 0.96 else if (level >= 11) 0.90 else if (level >= 6) 0.84 else 0.78;
}
fn bonusAdOf(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    const hd = c.data.hero(h.kind);
    return @max(0, st.ad - (hd.base.ad + hd.per.ad * @as(f32, @floatFromInt(h.level - 1))));
}
fn cancelRChannel(d: *c.kits.DynState) void {
    if (d.channel.active and d.channel.slot == 3) {
        d.channel = .{};
        d.u[3] = 0;
    }
}
pub fn ghost(h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[0] > 0;
}
pub fn onHeroTakedown(g: *c.Game, killer: c.Entity, _: c.Entity) void {
    const h = c.hero(g, killer) orelse return;
    for (h.cd[0..4]) |*cd| cd.* = @max(0, cd.* - 15.0);
}
pub fn onAbilityCast(_: *c.Game, _: c.Entity, h: *c.comp.Hero, slot: u8) void {
    if (slot != 3) cancelRChannel(c.dyn(h));
}
pub fn onMoveOrder(g: *c.Game, e: c.Entity, _: c.Vec2) bool {
    if (c.hero(g, e)) |h| cancelRChannel(c.dyn(h));
    return false;
}
fn spawnDagger(g: *c.Game, e: c.Entity, h: *c.comp.Hero, at: c.Vec2) void {
    const d = c.dyn(h);
    const pos = g.nav.snap(at);
    const idx = g.fields.spawnPickup(e, c.teamOf(g, e), pos, K.dag_r, 4.0, 0, 2, eRefundFrac(h.level), K.dag_tag) orelse return;
    g.fields.list[idx].slot = 0;
    var slot: usize = d.u[7];
    for (0..3) |i| if (d.u[4 + i] == 0) {
        slot = i;
        break;
    };
    d.u[4 + slot] = @intCast(idx + 1);
    d.f[3 + slot] = g.time + 4.0 - 0.02;
    d.f[6 + 2 * slot] = pos.x;
    d.f[7 + 2 * slot] = pos.y;
    d.u[7] = @intCast((slot + 1) % 3);
}
fn spawnVisualDaggerBolt(g: *c.Game, e: c.Entity, from: c.Vec2, target: c.Entity, speed: f32, vfx_slot: u8, a: *const c.data.Ability) void {
    _ = c.spawnHoming(g, e, target, a, 0, .{ .start = from, .speed = speed, .dtype = .physical, .flags = .{}, .color = a.color, .size = 22, .blockable = false, .reflectable = false, .no_collide = true, .vfx_slot = vfx_slot, .vfx_variant = 0 });
}
fn spinSinisterSteel(g: *c.Game, e: c.Entity, h: *c.comp.Hero, center: c.Vec2) void {
    const st = c.st(g, e).?.*;
    const ap_ratio: f32 = if (h.level >= 16) 1.0 else if (h.level >= 11) 0.9 else if (h.level >= 6) 0.8 else 0.7;
    const dmg = c.effect.levelLerp(h.level, 68.0, 275.0) + 0.60 * bonusAdOf(h, st) + ap_ratio * st.ap;
    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = K.spin_r, .a = c.abilityOf(h, 0), .src = e, .variant = 2 } });
    for (c.effect.queryCircle(g, e, c.teamOf(g, e), center, K.spin_r, .{}).slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        const tu = c.unit(g, dst) orelse continue;
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true, .basic = (tu.kind == .hero) }, .style = .arc_slash });
    }
}
fn findQUnit(g: *c.Game, e: c.Entity, from: c.Vec2, ref: c.Vec2, max_d: f32, by_range: bool, excl: []const c.Entity) c.Entity {
    const my_team = c.teamOf(g, e);
    var best: c.Entity = .none;
    var best_d: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.aimable(r.e, my_team) or c.kits.realmIsolated(g, e, r.e)) continue;
        var skip = false;
        for (excl) |hit_e| skip = skip or hit_e.eql(r.e);
        if (skip) continue;
        const tp = r.get(.pos).p;
        const range_d = tp.dist(from) - u.radius;
        if (range_d > max_d) continue;
        const score = if (by_range) range_d else tp.dist(ref);
        if (score < best_d) {
            best_d = score;
            best = r.e;
        }
    }
    return best;
}
const ShunpoTarget = struct { kind: enum { none, dagger, unit } = .none, pos: c.Vec2 = .{}, field_idx: usize = 0 };
fn findShunpoTarget(g: *c.Game, e: c.Entity, pos: c.Vec2, cursor: c.Vec2) ShunpoTarget {
    const my_team = c.teamOf(g, e);
    const Slot = struct { ok: bool = false, kind: @TypeOf(@as(ShunpoTarget, .{}).kind) = .none, pos: c.Vec2 = .{}, d: f32 = c.std.math.floatMax(f32), idx: usize = 0 };
    var b: [4]Slot = @splat(.{});
    for (g.fields.list, 0..) |f, i| {
        if (f.kind != .pickup or f.left <= 0 or !f.owner.eql(e) or f.tag != K.dag_tag or f.p.dist(pos) > K.e_r) continue;
        const d = f.p.dist(cursor);
        if (d < b[0].d) b[0] = .{ .ok = true, .kind = .dagger, .pos = f.p, .d = d, .idx = i };
    }
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.kind.structure() or r.e.eql(e) or c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(pos) - u.radius > K.e_r) continue;
        if (u.team != my_team and !g.aimable(r.e, my_team)) continue;
        const idx: usize = if (u.team == my_team) 3 else if (u.kind == .hero) 1 else 2;
        const d = tp.dist(cursor);
        if (d < b[idx].d) b[idx] = .{ .ok = true, .kind = .unit, .pos = tp, .d = d };
    }
    for (0..4) |k| if (b[k].ok and (b[k].d <= 220 or for (k + 1..4) |m| {
        if (b[m].ok) break false;
    } else true)) return .{ .kind = b[k].kind, .pos = b[k].pos, .field_idx = b[k].idx };
    for (b[0..3]) |s| if (s.ok) return .{ .kind = s.kind, .pos = s.pos, .field_idx = s.idx };
    return .{};
}
fn hasEnemyHeroInRange(g: *c.Game, e: c.Entity, range: f32) bool {
    const pos = c.posOf(g, e);
    const my_team = c.teamOf(g, e);
    for (g.heroes[1 - my_team]) |fe| if (!c.kits.realmIsolated(g, e, fe) and g.targetable(fe, my_team) and c.posOf(g, fe).dist(pos) <= range) return true;
    return false;
}
pub fn canCast(g: *c.Game, e: c.Entity, _: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    const pos = c.posOf(g, e);
    return switch (slot) {
        0 => !findQUnit(g, e, pos, cursor orelse pos, K.q_r, false, &.{}).isNone(),
        2 => (c.buf(g, e) == null or !c.effect.blocksDash(c.buf(g, e).?)) and findShunpoTarget(g, e, pos, cursor orelse pos).kind != .none,
        3 => hasEnemyHeroInRange(g, e, K.r_r),
        else => true,
    };
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const pos = c.posOf(ctx.g, ctx.e);
    switch (ctx.slot) {
        0 => {
            const target = findQUnit(ctx.g, ctx.e, pos, ctx.cursor, K.q_r, false, &.{});
            if (target.isNone()) return;
            d.u[0..3].* = .{ 1, 0, 1 };
            d.f[2] = ctx.dmg;
            d.pt[0..2].* = .{ pos, pos };
            d.ent = .{ target, .none, .none, target };
            spawnVisualDaggerBolt(ctx.g, ctx.e, pos, target, K.q_v, 0, ctx.spell.def);
        },
        1 => {
            d.f[0] = 1.25;
            d.pt[2] = pos;
            c.addMs(ctx.g, ctx.e, 0.50 + 0.10 * @as(f32, @floatFromInt(c.rankIdx(ctx.h.rank[1], 5))), 1.25, true);
            ctx.g.fx(pos, .{ .kind = .telegraph_ring, .dur = 1.25, .radius = K.ring_r, .team = c.teamOf(ctx.g, ctx.e), .color = c.style.vfx_pal.blood });
            const toss_dir = if (c.pos(ctx.g, ctx.e)) |ps| c.Vec2.fromAngle(ps.face) else c.Vec2.init(1, 0);
            _ = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, 0, .{ .start = pos, .dir = toss_dir, .speed = 8.0 / 1.25, .range = 8.0, .width = 16, .dtype = .magic, .flags = .{}, .color = c.style.vfx_pal.blood, .blockable = false, .reflectable = false, .arc_h = 3.2, .no_collide = true, .vfx_slot = 1, .vfx_variant = 0 });
        },
        2 => {
            const tgt = findShunpoTarget(ctx.g, ctx.e, pos, ctx.cursor);
            if (tgt.kind == .none) return;
            _ = c.dashUnit(ctx.g, ctx.e, .{ .cursor = tgt.pos, .range = 775, .speed = 30000, .wall_mode = .cross_if_landable });
            const m = c.mov(ctx.g, ctx.e).?;
            const land = if (m.dash_t > 0) pos.add(m.dash_vel.mul(m.dash_t)) else pos;
            const delta = land.sub(pos);
            const blink_dist = delta.len();
            const blink_dir = if (blink_dist > 1.0) delta.angle() else c.pos(ctx.g, ctx.e).?.face;
            if (blink_dist > 200.0) ctx.g.emit(.{ .area = .{ .p = pos, .dir = blink_dir, .radius = blink_dist, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });
            ctx.g.emit(.{ .area = .{ .p = land, .dir = blink_dir, .radius = K.e_dmg_r, .a = ctx.spell.def, .src = ctx.e, .variant = 0 } });
            if (c.atk(ctx.g, ctx.e)) |at| {
                at.cd = 0;
                at.windup = 0;
            }
            const nearest = c.nearestHero(ctx.g, ctx.e, land, K.e_dmg_r);
            const hit_tgt = if (!nearest.isNone()) nearest else c.nearestEnemy(ctx.g, ctx.e, land, K.e_dmg_r);
            if (!hit_tgt.isNone()) ctx.g.hit(.{ .src = ctx.e, .dst = hit_tgt, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true, .basic = (c.unit(ctx.g, hit_tgt).?.kind == .hero) }, .style = .dash_strike });
            if (tgt.kind != .dagger) return;
            const idx = tgt.field_idx;
            if (idx < ctx.g.fields.list.len and ctx.g.fields.list[idx].kind == .pickup and ctx.g.fields.list[idx].owner.eql(ctx.e) and ctx.g.fields.list[idx].tag == K.dag_tag) {
                const dp = ctx.g.fields.list[idx].p;
                ctx.g.fields.list[idx] = .{};
                for (0..3) |i| d.u[4 + i] = if (d.u[4 + i] == idx + 1) 0 else d.u[4 + i];
                ctx.h.cd[2] = @max(0, ctx.h.cd[2] - ctx.h.cd_max[2] * eRefundFrac(ctx.h.level));
                spinSinisterSteel(ctx.g, ctx.e, ctx.h, dp);
            }
        },
        3 => {
            c.startChannel(ctx.h, 3, 2.5, ctx.cursor, .none, false);
            d.u[3] = 0;
            d.f[1] = 0;
            fireDeathLotusPulse(ctx.g, ctx.e, ctx.h);
        },
        else => {},
    }
}
fn fireDeathLotusPulse(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const my_team = c.teamOf(g, e);
    const st = c.st(g, e).?.*;
    const a = c.abilityOf(h, 3);
    const mag_dmg = a.damage(@max(1, h.rank[3]), st);
    const phys_dmg = bonusAdOf(h, st) * (0.16 + 0.50 * st.as_pct);
    const apply_onhit = (d.u[3] % 3) == 0;
    d.u[3] +|= 1;
    const Pick = struct { e: c.Entity = .none, d: f32 = c.std.math.floatMax(f32) };
    var chosen: [3]Pick = @splat(.{});
    var count: usize = 0;
    for (g.heroes[1 - my_team]) |fe| {
        if (!g.targetable(fe, my_team) or c.kits.realmIsolated(g, e, fe)) continue;
        const dist = c.posOf(g, fe).dist(pos);
        if (dist > K.r_r) continue;
        if (count < 3) {
            chosen[count] = .{ .e = fe, .d = dist };
            count += 1;
        } else {
            var worst: usize = 0;
            for (1..3) |j| worst = if (chosen[j].d > chosen[worst].d) j else worst;
            if (dist < chosen[worst].d) chosen[worst] = .{ .e = fe, .d = dist };
        }
    }
    if (count == 0) return;
    g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = K.r_r, .a = a, .src = e } });
    for (chosen[0..count]) |pick| {
        spawnVisualDaggerBolt(g, e, pos, pick.e, 2400, 3, a);
        g.hit(.{ .src = e, .dst = pick.e, .amount = mag_dmg, .dtype = .magic, .flags = .{ .ability = true, .basic = (apply_onhit and phys_dmg <= 0) }, .style = .ult_burst });
        if (phys_dmg > 0) g.hit(.{ .src = e, .dst = pick.e, .amount = phys_dmg, .dtype = .physical, .flags = .{ .ability = true, .basic = apply_onhit }, .style = .ult_burst });
        c.addBuff(g, pick.e, .{ .kind = .grievous, .value = 0.60, .time = 3.0, .src = e });
    }
}
fn stopQ(d: *c.kits.DynState) void {
    d.u[0] = 0;
}
fn stepQBounce(g: *c.Game, e: c.Entity, h: *c.comp.Hero, d: *c.kits.DynState, my_team: u8) void {
    if (d.u[0] == 0) return;
    const tgt = d.ent[3];
    if (g.aliveUnit(tgt) == null) return stopQ(d);
    const tp = c.posOf(g, tgt);
    const from = d.pt[0];
    const dist = tp.dist(from);
    const step = K.q_v * c.dt;
    const next_p = if (dist <= step) tp else from.add(c.dirTo(from, tp).mul(step));
    if (g.fields.checkProjectile(my_team, from, next_p, 20)) |hit| if (hit.kind == .block_proj or hit.kind == .intercept_first_proj) return stopQ(d);
    d.pt[0] = next_p;
    if (dist > step) return;
    const a0 = c.abilityOf(h, 0);
    g.hit(.{ .src = e, .dst = tgt, .amount = d.f[2], .dtype = .magic, .flags = .{ .ability = true }, .style = .bolt_magic });
    if (d.u[0] == 1) {
        const drop_p = g.nav.snap(tp.add(c.dirTo(d.pt[1], tp).mul(350)));
        if (d.perm_f > 0) spawnDagger(g, e, h, d.pt[3]);
        d.pt[3] = drop_p;
        d.perm_f = 0.65;
        g.fx(drop_p, .{ .kind = .telegraph_ring, .dur = 0.65, .radius = K.ring_r, .team = my_team, .color = c.style.vfx_pal.blood });
        const drop_dist = @max(1.0, drop_p.dist(tp));
        _ = c.spawnLinear(g, e, drop_p, a0, 0, .{ .start = tp, .dir = c.dirTo(tp, drop_p), .speed = drop_dist / 0.65, .range = drop_dist, .width = 20, .flags = .{}, .color = c.style.vfx_pal.blood, .blockable = false, .reflectable = false, .arc_h = 2.6, .no_collide = true, .vfx_slot = 0, .vfx_variant = 1 });
    }
    if (d.u[1] >= 2 or d.u[2] >= 3) return stopQ(d);
    const next = findQUnit(g, e, tp, tp, 450, true, d.ent[0..d.u[2]]);
    if (next.isNone()) return stopQ(d);
    d.ent[d.u[2]] = next;
    d.u[2] += 1;
    d.u[1] += 1;
    d.u[0] = 2;
    d.ent[3] = next;
    spawnVisualDaggerBolt(g, e, tp, next, K.q_v, 0, a0);
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const my_team = c.teamOf(g, e);
    for ([_]struct { t: *f32, p: c.Vec2, slot: u8, v: u8 }{ .{ .t = &d.f[0], .p = d.pt[2], .slot = 1, .v = 0 }, .{ .t = &d.perm_f, .p = d.pt[3], .slot = 0, .v = 1 } }) |dr| if (c.tickWindow(dr.t)) {
        spawnDagger(g, e, h, dr.p);
        g.emit(.{ .area = .{ .p = dr.p, .dir = 0, .radius = K.ring_r, .a = c.abilityOf(h, dr.slot), .src = e, .variant = dr.v } });
    };
    for (0..3) |i| {
        const tag_idx = d.u[4 + i];
        if (tag_idx == 0) continue;
        const f = g.fields.list[tag_idx - 1];
        if (f.kind == .pickup and f.owner.eql(e) and f.tag == K.dag_tag) continue;
        d.u[4 + i] = 0;
        const dp = c.Vec2.init(d.f[6 + 2 * i], d.f[7 + 2 * i]);
        if (g.time < d.f[3 + i] and pos.dist(dp) <= K.dag_r + 65) spinSinisterSteel(g, e, h, dp);
    }
    stepQBounce(g, e, h, d, my_team);
    if (d.channel.active and d.channel.slot == 3) {
        if (c.mov(g, e)) |m| c.movement.stop(m);
        if (c.atk(g, e)) |at| at.windup = 0;
        c.unit(g, e).?.reveal = 1.2;
        d.f[1] += c.dt;
        while (d.f[1] >= 2.4 / 14.0) {
            d.f[1] -= 2.4 / 14.0;
            fireDeathLotusPulse(g, e, h);
        }
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const d = c.dynConst(ctx.h);
    if (d.channel.active and d.channel.slot == 3) return false;
    return switch (ctx.slot) {
        0 => c.aiTarget(ctx, K.q_r),
        1 => c.aiSelf(ctx, 450),
        2 => if (ctx.dist <= K.e_r and ctx.ehp.hp < ctx.ehp.max * 0.85) blk: {
            var aim_p = ctx.tp;
            for (ctx.g.fields.list) |f| if (f.kind == .pickup and f.left > 0 and f.owner.eql(ctx.e) and f.tag == K.dag_tag and f.p.dist(ctx.p) <= K.e_r and f.p.dist(ctx.tp) <= K.spin_r) {
                aim_p = f.p;
                break;
            };
            break :blk ctx.cast(aim_p);
        } else false,
        3 => if (ctx.dist <= 480 and ctx.ehp.hp < ctx.ehp.max * 0.80) ctx.cast(ctx.p) else false,
        else => false,
    };
}
fn kstep(r: *c.Rig, s: u8, at: c.Vec2, sec: f32) f32 {
    const pre = r.foeHp(r.foe);
    r.cast(s, at);
    if (sec <= 0) r.tick() else r.run(sec);
    return pre - r.foeHp(r.foe);
}
test "katarina P Q W E R" {
    const t = c.std.testing;
    var r = try c.Rig.init(.katarina);
    defer r.deinit();
    r.maxFoe();
    const h = c.hero(r.g, r.me).?;
    _ = kstep(&r, 1, r.myPos(), 0);
    try t.expect(c.kits.ghost(h));
    r.run(1.35);
    try t.expect(!c.kits.ghost(h));
    r.foeAt(r.myPos().x + 200, r.myPos().y);
    try t.expect(kstep(&r, 3, r.foePos(), 1.0) > 0 and r.hasBuff(r.foe, .grievous));
    h.cd = .{ 16, 16, 16, 30 };
    c.kits.onHeroTakedown(r.g, r.me, r.foe);
    try t.expectApproxEqAbs(@as(f32, 1.0), h.cd[0], 0.01);
    try t.expectApproxEqAbs(@as(f32, 15.0), h.cd[3], 0.01);
    h.cd = @splat(0);
    c.hp(r.g, r.foe).?.hp = c.hp(r.g, r.foe).?.max;
    try t.expectEqual(@as(f32, 0), h.mp);
    const start = r.myPos();
    r.foeAt(start.x + 300, start.y);
    const m2 = r.g.spawnMinion(.melee, 1, 1, start.add(.{ .x = 450, .y = 0 }), false);
    const foe_hp0 = r.foeHp(r.foe);
    const m2_hp0 = r.foeHp(m2);
    _ = kstep(&r, 0, r.foePos(), 0.55);
    var saw_q_ring = false;
    var fq = r.g.w.query(&.{.fx});
    while (fq.next()) |fr| saw_q_ring = saw_q_ring or (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == K.ring_r);
    try t.expect(r.foeHp(r.foe) < foe_hp0 and r.foeHp(r.foe) > 0 and r.foeHp(m2) < m2_hp0 and saw_q_ring);
    r.run(0.65);
    var dagger_pos: ?c.Vec2 = null;
    for (r.g.fields.list) |f| if (f.kind == .pickup and f.owner.eql(r.me)) {
        try t.expectEqual(@as(u8, 0), f.slot);
        dagger_pos = f.p;
        break;
    };
    try t.expect(dagger_pos != null);
    r.foeAt(dagger_pos.?.x + 80, dagger_pos.?.y);
    try t.expect(kstep(&r, 2, dagger_pos.?, 0.25) > 0 and h.cd[2] < 2.0);
}
