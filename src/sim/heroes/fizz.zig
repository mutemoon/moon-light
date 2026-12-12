const c = @import("common.zig");

const K = .{ .q_r = 550.0, .e_r = 400.0, .e2_r = 300.0, .e2_rad = 225.0, .r_r = 1300.0, .r_spd = 1300.0, .r_w = 60.0 };

pub const def: c.data.HeroDef = .{
    .name = "菲兹",
    .title = "潮汐海灵",
    .role = "刺客",
    .lore = "来自水下的灵巧约德尔海灵，手持海皇三叉戟在潮汐与锋芒之间穿梭。",
    .passive = .{ "灵活战士", "永久幽灵状态；减少所有受到的伤害 4(+1% AP)（至多 50%，对野怪为 14(+1% AP)）。" },
    .base = .{ .hp = 640, .mp = 317, .hp_regen = 1.6, .mp_regen = 1.2, .armor = 26, .ad = 58, .mr = 32, .ms = 335, .range = 175, .attack_speed = 0.658 },
    .per = .{ .hp = 110.19, .mp = 54, .hp_regen = 0.146, .mp_regen = 0.168, .armor = 4.78, .ad = 3.11, .mr = 2.13, .as_pct = 0.031 },
    .projectile_speed = 0,
    .visual_base = .fiora,
    .resource = .mana,
    .skill_order = .{ 2, 1, 0 },
    .build = &.{ .dorans_ring, .sorc_shoes, .riftmaker, .zhonyas, .rabadons, .void_staff },
    .abilities = .{
        .{ .name = "海石冲刺", .desc = "穿过目标敌人冲刺固定距离，造成 10/25/40/55/70(+55% AP) 魔法伤害与 100% AD 物理伤害，并触发攻击特效。", .kind = .special, .style = .dash_strike, .cd = 8, .cd_per = 0.5, .mana = 50, .dmg = 10, .dmg_per = 15, .ap = 0.55, .dtype = .magic, .range = K.q_r, .speed = 1450, .windup = 0, .recover = 0.12 },
        .{ .name = "海皇三叉戟", .desc = "被动：普攻在 3 秒内造成 30/45/60/75/90(+25% AP) 魔法伤害。主动：强化下次普攻并重置攻击，造成额外 50/75/100/125/150(+45% AP) 魔法伤害；击杀目标则返还法力并将冷却设为 1 秒。", .kind = .special, .style = .buff_haste, .cd = 7, .cd_per = 1, .mana = 30, .dmg = 50, .dmg_per = 25, .ap = 0.45, .dtype = .magic, .windup = 0, .recover = 0 },
        .{ .name = "顽皮 / 古灵精怪", .desc = "跃上三叉戟不可选取 0.75 秒并可控制落点，落地造成 80/130/180/230/280(+95% AP) 魔法伤害与 40–60% 减速；可提前再次施放缩小范围且无减速。", .kind = .special, .style = .zone_magic, .cd = 16, .cd_per = 2, .mana = 75, .dmg = 80, .dmg_per = 50, .ap = 0.95, .dtype = .magic, .range = K.e_r, .radius = 375, .windup = 0, .recover = 0.1 },
        .{ .name = "深海之噬", .desc = "投出诱饵附着敌方英雄或落地，2 秒后鲨鱼破水造成 80/120/160(+60% AP)（随距离放大）魔法伤害、击飞击退并减速 2 秒。", .kind = .special, .style = .ult_control, .cd = 120, .cd_per = 20, .mana = 100, .dmg = 80, .dmg_per = 40, .ap = 0.60, .dtype = .magic, .range = K.r_r, .radius = 350, .speed = K.r_spd, .windup = 0.25, .recover = 0.12 },
    },
};

pub fn ghost(_: *const c.comp.Hero) bool {
    return true;
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    return ([4]f32{ 50, 30, 75, 100 })[slot] + ([4]f32{ 0, 10, 5, 0 })[slot] * @as(f32, @floatFromInt(c.rankIdx(h.rank[slot], 5)));
}
pub fn extraRange(h: *const c.comp.Hero) f32 {
    return if (c.dynConst(h).f[0] > 0) 50 else 0;
}
pub fn canCastDuringDash(_: *const c.comp.Hero, slot: u8) bool {
    return slot == 1 or slot == 3;
}
pub fn empoweredAttack(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[0] > 0;
}
pub fn untargetable(g: *const c.Game, e: c.Entity, h: *const c.comp.Hero) bool {
    const u = c.unit(g, e) orelse return false;
    const d = c.dynConst(h);
    return u.alive and d.u[0] != 0 and d.f[3] > 0;
}
pub fn onHurt(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: f32, dealt: f32, _: c.data.DamageType) void {
    if (dealt <= 0) return;
    const hp = c.hp(g, e) orelse return;
    const ap: f32 = if (c.st(g, e)) |st| st.ap else 0;
    const is_wild = if (c.unit(g, hp.last_src)) |su| su.kind.wild() else false;
    const red = @min((if (is_wild) @as(f32, 14.0) else @as(f32, 4.0)) + 0.01 * ap, dealt * 0.5);
    hp.hp = @min(hp.max, hp.hp + red);
    h.damage_taken = @max(0, h.damage_taken - red);
}
fn findQTarget(g: *c.Game, e: c.Entity, pos: c.Vec2, cursor: ?c.Vec2) c.Entity {
    const my_team = c.teamOf(g, e);
    var best: c.Entity = .none;
    var best_d: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.aimable(r.e, my_team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(pos) - u.radius > K.q_r) continue;
        const score = if (cursor) |cur| tp.dist(cur) else tp.dist(pos);
        if (score < best_d) {
            best_d = score;
            best = r.e;
        }
    }
    return best;
}
pub fn canCast(g: *c.Game, e: c.Entity, _: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    if (slot == 0 or slot == 2) if (c.buf(g, e)) |b| if (c.effect.blocksDash(b)) return false;
    if (slot == 0) return !findQTarget(g, e, c.posOf(g, e), cursor).isNone();
    return true;
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    const d = c.dyn(h);
    if (slot != 2 or d.u[0] != 1 or d.f[3] <= 0 or d.f[4] < 0.15) return false;
    if (c.buf(g, e)) |b| if (c.effect.blocksDash(b)) return false;
    const pos = c.posOf(g, e);
    d.u[0] = 2;
    d.u[2] = 0;
    d.u[5] = 0;
    _ = c.dashUnit(g, e, .{ .cursor = cursor, .range = K.e2_r, .speed = 1600, .min_dist = 75, .wall_mode = .cross_if_landable, .arc_h = 0.95 });
    const m = c.mov(g, e).?;
    d.f[3] = if (m.dash_t > 0) m.dash_t else c.dt;
    g.emit(.{ .release = .{ .src = e, .slot = 2, .p = pos, .dir = c.dirTo(pos, cursor).angle(), .a = c.abilityOf(h, 2) } });
    return true;
}
fn wDmg(h: *const c.comp.Hero, st: c.data.Stats, base: f32, step: f32, ap: f32) f32 {
    return base + step * @as(f32, @floatFromInt(c.rankIdx(h.rank[1], 5))) + ap * st.ap;
}
fn wOnHit(h: *const c.comp.Hero, st: c.data.Stats, tu: *const c.comp.Unit) f32 {
    if (tu.kind.structure()) return 0;
    const d = c.dynConst(h);
    const wild: f32 = if (tu.kind.wild()) 90 else 0;
    if (d.f[0] > 0) return wDmg(h, st, 50.0, 25.0, 0.45) + wild;
    if (d.f[2] > 0) return wDmg(h, st, 20.0, 5.0, 0.30) + wild;
    return 0;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    const tu = c.unit(g, target) orelse return .{};
    const magic = wOnHit(h, c.st(g, e).?.*, tu);
    return if (magic > 0) .{ .magic_bonus = magic, .hit_style = .buff_haste } else .{};
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    const tu = c.unit(g, target) orelse return;
    const d = c.dyn(h);
    const st = c.st(g, e).?.*;
    if (h.rank[1] > 0 and !tu.kind.structure()) c.addBuff(g, target, .{ .kind = .burn, .value = wDmg(h, st, 30.0, 15.0, 0.25) / 3.0, .time = 3.0, .src = e });
    if (d.f[0] > 0) {
        d.f[0] = 0;
        if (tu.kind.structure()) {
            g.hit(.{ .src = e, .dst = target, .amount = wDmg(h, st, 50.0, 25.0, 0.45) * 0.5, .dtype = .magic, .flags = .{ .proc = true }, .style = .buff_haste });
        } else {
            d.ent[0] = target;
            d.f[1] = c.dt * 1.5;
        }
    }
}
pub fn onKill(g: *c.Game, killer: c.Entity, kh: *c.comp.Hero, victim: c.Entity, _: c.data.UnitKind) void {
    const d = c.dyn(kh);
    if (d.f[1] > 0 and !d.ent[0].isNone() and victim.eql(d.ent[0])) {
        kh.cd[1] = @min(kh.cd[1], 1.0);
        kh.mp = @min(c.st(g, killer).?.mp, kh.mp + manaCost(kh, 1));
        d.f[1] = 0;
        d.f[2] = 0;
        d.ent[0] = .none;
    }
}
fn strikeQTarget(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) void {
    const d = c.dyn(h);
    d.u[4] = 0;
    d.ent[2] = .none;
    if (target.isNone() or g.aliveUnit(target) == null) return;
    const tu = c.unit(g, target) orelse return;
    const st = c.st(g, e).?.*;
    g.hit(.{ .src = e, .dst = target, .amount = c.abilityOf(h, 0).damage(@max(1, h.rank[0]), st), .dtype = .magic, .flags = .{ .ability = true }, .style = .dash_strike });
    g.hit(.{ .src = e, .dst = target, .amount = st.ad, .dtype = .physical, .flags = .{ .basic = true }, .style = .dash_strike });
    const wb = wOnHit(h, st, tu);
    if (wb > 0) g.hit(.{ .src = e, .dst = target, .amount = wb, .dtype = .magic, .flags = .{ .proc = true }, .style = .buff_haste });
    onBasicAttack(g, e, target);
}
fn killRProj(g: *c.Game, d: *c.kits.DynState) void {
    if (!d.ent[3].isNone() and g.w.get(d.ent[3], .proj) != null) g.w.kill(d.ent[3]);
    d.ent[3] = .none;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const pos = c.posOf(ctx.g, ctx.e);
    if (ctx.slot == 0) {
        const target = findQTarget(ctx.g, ctx.e, pos, ctx.cursor);
        if (target.isNone()) return;
        _ = c.dashUnit(ctx.g, ctx.e, .{ .cursor = pos.add(c.dirTo(pos, c.posOf(ctx.g, target)).mul(K.q_r)), .range = K.q_r, .speed = 1450, .min_dist = K.q_r, .wall_mode = .cross_if_landable, .arc_h = 0.15 });
        d.u[3] = 1;
        d.u[4] = 1;
        d.ent[2] = target;
    } else if (ctx.slot == 1) {
        d.f[0] = 4.0;
        if (c.atk(ctx.g, ctx.e)) |at| {
            at.cd = 0;
            at.windup = 0;
        }
    } else if (ctx.slot == 2) {
        d.u[0] = 1;
        d.u[2] = 1;
        d.f[3] = 0.75;
        d.f[4] = 0;
        _ = c.dashUnit(ctx.g, ctx.e, .{ .cursor = ctx.cursor, .range = K.e_r, .speed = 1600, .min_dist = 25, .wall_mode = .cross_if_landable, .arc_h = 1.65 });
        d.u[5] = if ((if (c.mov(ctx.g, ctx.e)) |m| m.dash_t else 0) > 0) 1 else 2;
        c.addMs(ctx.g, ctx.e, 0.50, 0.75, false);
    } else if (ctx.slot == 3) {
        killRProj(ctx.g, d);
        ctx.g.fields.clearSlot(ctx.g, ctx.e, 3);
        const delta = ctx.cursor.sub(pos);
        const len = @min(delta.len(), K.r_r);
        const dir = if (len < 1.0) c.Vec2.fromAngle(c.pos(ctx.g, ctx.e).?.face) else delta.mul(1.0 / delta.len());
        const throw_len = @max(100.0, len);
        d.u[1] = 1;
        d.pt[0] = pos;
        d.pt[1] = pos;
        d.pt[2] = dir;
        d.f[5] = throw_len;
        d.f[6] = throw_len;
        d.f[7] = 2.0;
        d.ent[1] = .none;
        d.ent[3] = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, 0, .{ .start = pos, .dir = dir, .speed = K.r_spd, .range = throw_len, .width = K.r_w, .size = 36, .reflectable = false, .arc_h = 0.85, .no_collide = true, .vfx_slot = 3 });
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    c.tickDown(&d.f[0], c.dt);
    c.tickDown(&d.f[2], c.dt);
    if (c.tickWindow(&d.f[1]) and !d.ent[0].isNone()) {
        d.f[2] = 5.0;
        d.ent[0] = .none;
    }
    if (d.u[3] != 0) {
        const dash_t = if (c.mov(g, e)) |m| m.dash_t else 0;
        if (d.u[4] != 0) {
            const tgt = d.ent[2];
            const hit_now = if (tgt.isNone() or g.aliveUnit(tgt) == null) true else (c.posOf(g, e).dist(c.posOf(g, tgt)) <= (if (c.unit(g, e)) |u| u.radius else 65) + (if (c.unit(g, tgt)) |tu| tu.radius else 65) + 55.0 or dash_t <= 0);
            if (hit_now) strikeQTarget(g, e, h, tgt);
        }
        if (dash_t <= 0) {
            if (d.u[4] != 0) strikeQTarget(g, e, h, d.ent[2]);
            d.u[3] = 0;
        }
    }
    if (d.u[0] != 0) {
        d.f[4] += c.dt;
        d.f[3] -= c.dt;
        if (d.u[0] == 1 and d.u[5] == 1 and (if (c.mov(g, e)) |m| m.dash_t else 0) <= 0) d.u[5] = 2;
        if (c.atk(g, e)) |at| {
            at.windup = 0;
            at.cd = @max(at.cd, c.dt * 2);
        }
        if (d.f[3] <= 0) {
            const is_wide = d.u[2] != 0;
            const a = c.abilityOf(h, 2);
            const slow_amt: f32 = if (is_wide) 0.40 + 0.05 * @as(f32, @floatFromInt(c.rankIdx(h.rank[2], 5))) else 0;
            d.u[0] = 0;
            d.u[5] = 0;
            d.f[3] = 0;
            d.f[4] = 0;
            _ = c.burstHit(g, e, c.posOf(g, e), if (is_wide) 375 else K.e2_rad, a, a.damage(h.rank[2], c.st(g, e).?.*), .{ .variant = if (is_wide) 0 else 1, .cc = .{ .kind = if (slow_amt > 0) .slow else .none, .dur = if (slow_amt > 0) 2.0 else 0, .amt = slow_amt } });
        }
    }
    if (d.u[1] == 1) {
        const my_team = c.teamOf(g, e);
        const step = @min(K.r_spd * c.dt, d.f[5]);
        const from = d.pt[1];
        const next_p = from.add(d.pt[2].mul(step));
        d.pt[1] = next_p;
        d.f[5] -= step;
        if (g.fields.checkProjectile(my_team, from, next_p, K.r_w)) |hit| if (hit.kind == .block_proj or hit.kind == .intercept_first_proj) {
            killRProj(g, d);
            d.u[1] = 0;
            return;
        };
        const attached: c.Entity = for (g.heroes[1 - my_team]) |fe| {
            if (g.aimable(fe, my_team) and !c.kits.realmIsolated(g, e, fe) and c.Vec2.segDist(c.posOf(g, fe), from, next_p) <= K.r_w + c.unit(g, fe).?.radius) break fe;
        } else .none;
        if (!attached.isNone() or d.f[5] <= 0) {
            killRProj(g, d);
            if (!attached.isNone()) {
                d.ent[1] = attached;
                d.pt[1] = c.posOf(g, attached);
            }
            d.f[6] = d.pt[0].dist(d.pt[1]);
            d.u[1] = 2;
            const radius = 200.0 + 150.0 * c.std.math.clamp(d.f[6] / 910.0, 0.0, 1.0);
            g.fields.clearSlot(g, e, 3);
            _ = c.spawnZone(g, e, d.pt[1], radius, d.f[7], .{ .slot = 3, .charge_dur = 2.0 });
            if (d.ent[1].isNone()) g.fx(d.pt[1], .{ .kind = .telegraph_ring, .dur = d.f[7], .radius = radius, .team = my_team, .color = c.abilityOf(h, 3).color });
        }
    } else if (d.u[1] == 2) {
        if (!d.ent[1].isNone() and g.aliveUnit(d.ent[1]) != null) d.pt[1] = c.posOf(g, d.ent[1]) else d.ent[1] = .none;
        for (&g.fields.list) |*fld| if (fld.kind == .ground_zone and fld.owner.eql(e) and fld.slot == 3) {
            fld.p = d.pt[1];
        };
        d.f[7] -= c.dt;
        if (d.f[7] <= 0) {
            const center = d.pt[1];
            const t = c.std.math.clamp(d.f[6] / 910.0, 0.0, 1.0);
            const radius = 200.0 + 150.0 * t;
            const knock_dist = 150.0 + 300.0 * t;
            const a = c.abilityOf(h, 3);
            const dmg = a.damage(@max(1, h.rank[3]), c.st(g, e).?.*) * (1.0 + 1.0 * t);
            g.fields.clearSlot(g, e, 3);
            d.u[1] = 0;
            d.ent[1] = .none;
            g.emit(.{ .area = .{ .p = center, .dir = d.pt[2].angle(), .radius = radius, .a = a, .src = e, .push = knock_dist, .variant = if (t < 0.35) 0 else if (t < 0.75) 1 else 2 } });
            for (c.effect.queryCircle(g, e, c.teamOf(g, e), center, radius, .{}).slice()) |dst| {
                g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
                _ = c.applyCc(g, e, dst, .knockup, 0.75 + 0.50 * t, 0);
                _ = c.applyCc(g, e, dst, .slow, 2.0, 0.40 + 0.40 * t);
                c.displaceUnit(g, dst, center, knock_dist);
            }
        }
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    const d = c.dynConst(ctx.h);
    if (ctx.slot == 3) return if (ctx.ehp.hp < ctx.ehp.max * 0.92) c.aiLead(ctx, 1150, 0.25) else false;
    if (ctx.slot == 0) return c.aiTarget(ctx, K.q_r);
    if (ctx.slot == 1) return c.aiSelf(ctx, 280);
    return if (ctx.slot == 2 and ((d.u[0] == 1 and d.f[4] >= 0.15 and ctx.dist <= K.e2_r + K.e2_rad) or (d.u[0] == 0 and ctx.dist <= K.e_r + 150 and (ctx.ehp.hp < ctx.ehp.max * 0.8 or my_hp.hp < my_hp.max * 0.55)))) ctx.cast(ctx.tp) else false;
}

fn fizzDuel() !c.Rig {
    var r = try c.Rig.init(.fizz);
    r.maxFoe();
    return r;
}
fn hasR(g: *c.Game, proj: bool) bool {
    if (proj) {
        var pq = g.w.query(&.{.proj});
        while (pq.next()) |pr| if (pr.get(.proj).vfx_slot == 3) return true;
        return false;
    }
    for (g.fields.list) |fld| if (fld.kind == .ground_zone and fld.slot == 3) return true;
    return false;
}
test "Fizz P ghost and flat damage reduction + W kill reset" {
    var r = try fizzDuel();
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    try c.std.testing.expect(c.kits.ghost(h));
    const hp0 = r.myHp();
    r.g.hit(.{ .src = r.foe, .dst = r.me, .amount = 100, .dtype = .true_damage, .flags = .{ .ability = true } });
    r.tick();
    try c.std.testing.expectApproxEqAbs(@as(f32, 96.0), hp0 - r.myHp(), 1.0);
    const m = r.g.spawnMinion(.melee, 1, 1, r.myPos().add(.{ .x = 100, .y = 0 }), false);
    c.hp(r.g, m).?.hp = 10;
    const mp0 = h.mp;
    r.cast(1, r.myPos());
    r.attack(m);
    r.run(0.5);
    try c.std.testing.expect(h.cd[1] <= 1.05 and h.mp >= mp0 - 1.0);
}
test "Fizz Q dash, E untargetable + slow, and R distance-scaled shark" {
    var r = try fizzDuel();
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    const start = r.myPos();
    r.foeAt(start.x + 300, start.y);
    var hp0 = r.foeHp(r.foe);
    r.cast(0, r.foePos());
    r.run(0.5);
    try c.std.testing.expect(r.myPos().x > start.x + 350 and r.foeHp(r.foe) < hp0 and h.kit.dyn.u[3] == 0);
    r.cast(1, r.myPos());
    r.tick();
    try c.std.testing.expectEqual(c.data.Style.buff_haste, modifyBasicAttack(r.g, r.me, h, r.foe).hit_style.?);
    h.kit.dyn.f[0] = 0;
    r.g.teleport(r.foe, r.myPos().add(.{ .x = 200, .y = 0 }));
    hp0 = r.foeHp(r.foe);
    r.cast(2, r.foePos());
    r.run(0.35);
    try c.std.testing.expect(c.kits.untargetable(r.g, r.me) and h.kit.dyn.u[5] == 2);
    r.run(0.55);
    try c.std.testing.expect(!c.kits.untargetable(r.g, r.me) and h.kit.dyn.u[5] == 0 and r.foeHp(r.foe) < hp0 and r.hasBuff(r.foe, .slow));
    r.g.teleport(r.foe, r.myPos().add(.{ .x = 950, .y = 0 }));
    hp0 = r.foeHp(r.foe);
    r.cast(3, r.foePos());
    r.run(0.40);
    try c.std.testing.expect(hasR(r.g, true));
    r.run(0.85);
    try c.std.testing.expect(hasR(r.g, false));
    r.run(2.1);
    try c.std.testing.expect(hp0 - r.foeHp(r.foe) > 200 and !hasR(r.g, false));
}
