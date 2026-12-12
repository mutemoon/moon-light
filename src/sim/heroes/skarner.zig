const c = @import("common.zig");

const F = .{ .passive = 0, .q_t = 1, .w_t = 2, .w_dmg = 3, .e_t = 4, .e_dmg = 5, .r_t = 6, .q_lock = 7, .q2_t = 8, .q2_face = 9 };
const U = .{ .q_ch = 0, .q_rk = 1, .e_on = 2, .r_cnt = 3, .tele = 4, .q2_proj = 5 };
const K = .{ .q_dur = @as(f32, 5.0), .q2_r = @as(f32, 1000.0), .q2_spd = @as(f32, 1650.0), .q2_w = @as(f32, 110.0), .q2_exp = @as(f32, 275.0), .w_dur = @as(f32, 1.8), .e_dur = @as(f32, 2.75), .e_carry = @as(f32, 0.55), .e_spd = @as(f32, 520.0), .e_turn = @as(f32, 1.8), .r_dur = @as(f32, 1.5), .r_drag = @as(f32, 240.0), .r_spread = @as(f32, 95.0), .r_pull = @as(f32, 1500.0) };

pub const def: c.data.HeroDef = .{
    .name = "斯卡纳",
    .title = "斯卡纳",
    .role = "坦克 / 战士",
    .lore = "以绪塔尔的远古巨蝎，撕裂大地、驾驭地脉震荡并将猎物拖入绝境。",
    .passive = .{ "振动之链", "斯卡纳 攻击敌人时获得 55-75 移动速度加成（随等级提升），持续 1.5 秒。" },
    .base = .{ .hp = 610, .mp = 320, .hp_regen = 9.0, .mp_regen = 7.2, .ad = 60, .armor = 33, .mr = 32, .attack_speed = 0.625, .ms = 335, .range = 150 },
    .per = .{ .hp = 105, .mp = 40, .hp_regen = 0.85, .mp_regen = 0.6, .ad = 3.0, .armor = 4.8, .mr = 2.05, .as_pct = 0.02 },
    .projectile_speed = 0,
    .abilities = .{
        .{ .name = "破碎大地", .desc = "撕裂大地举起巨岩并强化接下来 3 次普攻（或再次施放掷出巨岩引发范围震爆减速 40%）：获得 20/25/30/35/40% 攻速，每次附带 10/20/30/40/50 (+90% 额外AD)(+3% 额外生命值) 物理伤害；第 3 次攻击猛砸地面造成范围伤害与目标 11% 最大生命值物理伤害。", .kind = .special, .style = .arc_slash, .cd = 8.0, .cd_per = 1.25, .mana = 30, .dmg = 10, .dmg_per = 10, .ad = 0.90, .dtype = .physical, .range = 300, .radius = K.q2_exp, .speed = K.q2_spd, .explode = K.q2_exp, .cc = .slow, .cc_amt = 0.40, .cc_dur = 1.0, .windup = 0.25, .recover = 0.08, .color = c.style.vfx_pal.sand },
        .{ .name = "地震壁垒", .desc = "重踏震击周围造成 50/70/90/110/130 (+80% AP) 魔法伤害并减速 20%（1 秒），同时获得 8% 最大生命值护盾（1.8 秒）。", .kind = .special, .style = .buff_shield, .cd = 10.0, .cd_per = 1.0, .mana = 60, .dmg = 50, .dmg_per = 20, .ap = 0.80, .dtype = .magic, .range = 700, .radius = 650, .cc = .slow, .cc_amt = 0.20, .cc_dur = 1.0, .windup = 0.25, .recover = 0.05, .color = c.style.vfx_pal.sand },
        .{ .name = "伊克斯塔尔之怒", .desc = "不可阻挡地向指针方向冲锋（最多 2.75 秒，可穿墙）；命中敌人后将其拖拽并在撞墙或结束时猛击，造成 30/60/90/120/150 (+120% 额外AD)(+6% 最大生命值) 物理伤害与 1.1 秒眩晕。", .kind = .special, .style = .dash_strike, .cd = 22.0, .cd_per = 1.0, .mana = 50, .dmg = 30, .dmg_per = 30, .ad = 1.20, .dtype = .physical, .range = 1400, .radius = 120, .cc = .stun, .cc_dur = 1.1, .windup = 0.22, .recover = 0.08, .color = c.style.vfx_pal.sand },
        .{ .name = "穿刺", .desc = "蓄力后向前方 625 范围穿刺最多 3 名敌人，造成 150/250/350 (+100% AP) 魔法伤害并压制拖拽 1.5 秒。", .kind = .special, .style = .ult_control, .cd = 120.0, .cd_per = 15.0, .mana = 100, .dmg = 150, .dmg_per = 100, .ap = 1.0, .dtype = .magic, .range = 625, .radius = 155, .cc = .suppress, .cc_dur = 1.5, .windup = 0.65, .recover = 0.15, .color = c.style.gold },
    },
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .steelcaps, .heartsteel, .sunfire_aegis, .black_cleaver, .jaksho, .steraks_gage },
};

fn bonusStats(h: *const c.comp.Hero, st: c.data.Stats) struct { ad: f32, hp: f32 } {
    const lv_steps: f32 = @floatFromInt(h.level -| 1);
    return .{ .ad = @max(0.0, st.ad - (def.base.ad + def.per.ad * lv_steps)), .hp = @max(0.0, st.hp - (def.base.hp + def.per.hp * lv_steps)) };
}
fn qRockDmg(h: *const c.comp.Hero, st: c.data.Stats, rank: u8) f32 {
    const b = bonusStats(h, st);
    return 10.0 + 10.0 * @as(f32, @floatFromInt(c.rankIdx(rank, 5))) + 0.90 * b.ad + 0.03 * b.hp;
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return switch (slot) {
        0 => 30.0,
        1 => c.manaLinear(@max(1, h.rank[1]), 60.0, 5.0),
        2 => c.manaLinear(@max(1, h.rank[2]), 50.0, 5.0),
        3 => 100.0,
        else => 0.0,
    };
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[F.passive] > 0) s.ms += c.effect.levelLerp(h.level, 55.0, 75.0);
    if (d.u[U.q_ch] > 0 and d.f[F.q_t] > 0) s.as_pct += 0.20 + 0.05 * @as(f32, @floatFromInt(c.rankIdx(d.u[U.q_rk], 5)));
}
pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return c.dynConst(h).u[U.q_ch] > 0 and c.dynConst(h).f[F.q_t] > 0;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    const d = c.dyn(h);
    if (d.u[U.q_ch] == 0 or d.f[F.q_t] <= 0) return .{};
    var extra = qRockDmg(h, if (c.st(g, e)) |sp| sp.* else def.base, d.u[U.q_rk]);
    const is_final = d.u[U.q_ch] == 1;
    if (is_final) {
        if (c.hp(g, target)) |thp| extra += thp.max * 0.11;
        d.u[U.q_ch], d.f[F.q_t], d.f[F.q_lock] = .{ 0, 0, 0 };
        const tgt_p = c.posOf(g, target);
        const face = c.dirTo(c.posOf(g, e), tgt_p).angle();
        for (c.effect.queryCircle(g, e, c.teamOf(g, e), tgt_p, K.q2_exp, .{}).slice()) |other| {
            if (other.eql(target)) continue;
            g.hit(.{ .src = e, .dst = other, .amount = extra, .dtype = .physical, .flags = .{ .ability = true }, .style = .zone_phys });
            _ = c.applyCc(g, e, other, .slow, 1.0, 0.40);
        }
        _ = c.applyCc(g, e, target, .slow, 1.0, 0.40);
        g.emit(.{ .area = .{ .p = tgt_p, .dir = face, .radius = K.q2_exp, .a = &def.abilities[0], .src = e } });
    } else d.u[U.q_ch] -= 1;
    return .{ .extra_phys = extra, .hit_style = if (is_final) .zone_phys else .arc_slash };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, _: c.Entity) void {
    if (c.hero(g, e)) |h| c.dyn(h).f[F.passive] = 1.5;
}
pub fn ghost(h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[F.r_t] > 0 or c.dynConst(h).u[U.e_on] > 0;
}
pub fn canCast(_: *c.Game, _: c.Entity, h: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    const d = c.dynConst(h);
    return !(d.u[U.e_on] > 0 and slot != 1) and !(d.f[F.r_t] > 0 and slot == 2);
}
pub fn onAbilityCast(_: *c.Game, _: c.Entity, h: *c.comp.Hero, slot: u8) void {
    c.dyn(h).u[U.tele] = slot + 1;
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    if (slot != 0) return false;
    const d = c.dyn(h);
    if (d.u[U.q_ch] == 0 or d.f[F.q_t] <= 0 or d.f[F.q_lock] > 0 or d.u[U.e_on] > 0) return false;
    const pos = c.pos(g, e) orelse return false;
    const u = c.unit(g, e) orelse return false;
    const q2_dmg = qRockDmg(h, if (c.st(g, e)) |sp| sp.* else def.base, d.u[U.q_rk]);
    d.u[U.q_ch], d.f[F.q_t], d.f[F.q_lock] = .{ 0, 0, 0 };
    const dir = c.dirTo(pos.p, cursor);
    const ang = dir.angle();
    pos.face, h.cast_lock = .{ ang, 0.20 };
    const start = pos.p.add(dir.mul(u.radius + 18.0));
    g.emit(.{ .release = .{ .src = e, .slot = 0, .p = pos.p, .dir = ang, .a = &def.abilities[0], .variant = 1 } });
    const proj_e = c.spawnLinear(g, e, cursor, &def.abilities[0], q2_dmg, .{ .start = start, .dir = dir, .speed = K.q2_spd, .range = K.q2_r, .width = K.q2_w, .dtype = .physical, .pierce = false, .explode = K.q2_exp, .size = 64, .vfx_slot = 0 });
    if (!proj_e.isNone()) {
        d.ent[0], d.u[U.q2_proj], d.pt[2] = .{ proj_e, 1, start };
        d.f[F.q2_t], d.f[F.q2_face] = .{ K.q2_r / K.q2_spd, ang };
    }
    return true;
}
pub fn aim(g: *c.Game, e: c.Entity, p: c.Vec2) void {
    if (c.hero(g, e)) |h| c.dyn(h).pt[1] = p;
}
pub fn onMoveOrder(g: *c.Game, e: c.Entity, p: c.Vec2) bool {
    const h = c.hero(g, e) orelse return false;
    const d = c.dyn(h);
    if (d.u[U.e_on] == 0) return false;
    d.pt[1] = p;
    return true;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const rk = c.rankIdx(ctx.spell.rank, 5);
    const my_pos = c.posOf(ctx.g, ctx.e);
    switch (ctx.slot) {
        0 => {
            d.u[U.q_ch], d.u[U.q_rk], d.f[F.q_t], d.f[F.q_lock] = .{ 3, @max(1, ctx.spell.rank), K.q_dur, 0.25 };
            if (c.atk(ctx.g, ctx.e)) |at| at.cd = 0;
        },
        1 => {
            c.shieldUnit(ctx.g, ctx.e, ctx.stats.hp * 0.08, K.w_dur);
            const w_dmg = 50.0 + 20.0 * @as(f32, @floatFromInt(rk)) + 0.80 * ctx.stats.ap;
            d.f[F.w_t], d.f[F.w_dmg] = .{ K.w_dur, w_dmg };
            detonateW(ctx.g, ctx.e, ctx.h, w_dmg);
        },
        2 => {
            const b = bonusStats(ctx.h, ctx.stats);
            const dir = c.dirTo(my_pos, ctx.cursor);
            d.u[U.q2_proj], d.u[U.e_on] = .{ 0, 1 };
            d.f[F.e_t], d.f[F.e_dmg] = .{ K.e_dur, 30.0 + 30.0 * @as(f32, @floatFromInt(rk)) + 1.20 * b.ad + 0.06 * ctx.stats.hp };
            d.pt[0..2].* = .{ dir, ctx.cursor };
            d.ent[0] = .none;
            c.addBuff(ctx.g, ctx.e, .{ .kind = .unstoppable, .time = K.e_dur, .src = ctx.e });
            if (c.ord(ctx.g, ctx.e)) |o| o.* = .{};
            if (c.mov(ctx.g, ctx.e)) |m| c.movement.stop(m);
            if (c.pos(ctx.g, ctx.e)) |pos| pos.face = dir.angle();
        },
        3 => {
            const r_dmg = 150.0 + 100.0 * @as(f32, @floatFromInt(c.rankIdx(ctx.spell.rank, 3))) + 1.0 * ctx.stats.ap;
            const dir = c.dirTo(my_pos, ctx.cursor);
            const hits = c.effect.queryRect(ctx.g, ctx.e, c.teamOf(ctx.g, ctx.e), my_pos, dir.angle(), ctx.spell.def.range, ctx.spell.def.radius, .{});
            ctx.g.emit(.{ .area = .{ .p = my_pos, .dir = dir.angle(), .radius = ctx.spell.def.range, .a = ctx.spell.def, .src = ctx.e } });
            var picked: [3]c.Entity = .{ .none, .none, .none };
            var n: u8 = 0;
            for ([_]bool{ true, false }) |heroes| for (hits.slice()) |tgt| {
                if (n >= 3) break;
                if ((if (c.unit(ctx.g, tgt)) |tu| tu.kind == .hero else false) != heroes) continue;
                picked[n] = tgt;
                n += 1;
            };
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 3);
            d.u[U.r_cnt], d.f[F.r_t] = .{ n, if (n > 0) K.r_dur else 0 };
            d.ent[1..4].* = .{ .none, .none, .none };
            const my_team = c.teamOf(ctx.g, ctx.e);
            for (0..n) |i| {
                const tgt = picked[i];
                d.ent[1 + i] = tgt;
                ctx.g.hit(.{ .src = ctx.e, .dst = tgt, .amount = r_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style });
                _ = c.applyCc(ctx.g, ctx.e, tgt, .suppress, K.r_dur, 0);
                if (ctx.g.fields.spawnTether(ctx.e, tgt, my_team, my_pos, 900.0, K.r_dur, 0, .magic)) |f_idx| {
                    const tf = &ctx.g.fields.list[f_idx];
                    tf.slot, tf.follow_owner, tf.resolve_pull = .{ 3, true, false };
                }
            }
        },
        else => {},
    }
}
fn finishCharge(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slam_target: c.Entity) void {
    const d = c.dyn(h);
    const pos = c.pos(g, e) orelse return;
    if (!slam_target.isNone() and g.aliveUnit(slam_target) != null) {
        g.hit(.{ .src = e, .dst = slam_target, .amount = d.f[F.e_dmg], .dtype = .physical, .flags = .{ .ability = true }, .style = .dash_strike });
        _ = c.applyCc(g, e, slam_target, .stun, 1.1, 0);
        g.emit(.{ .area = .{ .p = c.posOf(g, slam_target), .dir = d.pt[0].angle(), .radius = 220.0, .a = &def.abilities[2], .src = e } });
    }
    pos.p = c.kits.clampPos(g, e, g.nav.snap(pos.p));
    if (c.buf(g, e)) |b| b.remove(.unstoppable);
    d.u[U.e_on], d.f[F.e_t], d.ent[0] = .{ 0, 0, .none };
}
fn detonateW(g: *c.Game, e: c.Entity, h: *c.comp.Hero, dmg: f32) void {
    const a, const my_pos = .{ &def.abilities[1], c.posOf(g, e) };
    _ = c.circleHit(g, e, my_pos, a.radius, a, dmg, .{ .kind = .slow, .dur = 1.0, .amt = 0.20 }, .{});
    g.emit(.{ .area = .{ .p = my_pos, .dir = if (c.pos(g, e)) |ps| ps.face else 0, .radius = a.radius, .a = a, .src = e } });
    c.dyn(h).f[F.w_dmg] = 0;
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[U.tele] != 0) {
        const slot = d.u[U.tele] - 1;
        d.u[U.tele] = 0;
        var edge: u8 = 0;
        if (slot == 1) c.castTelegraph(g, e, h, 1, &edge, .{ .kind = .telegraph_ring, .ability = &def.abilities[1] }) else if (slot == 2) c.castTelegraph(g, e, h, 2, &edge, .{ .kind = .telegraph_rect, .range = 360.0, .ability = &def.abilities[2] }) else if (slot == 3) c.castTelegraph(g, e, h, 3, &edge, .{ .kind = .telegraph_rect, .ability = &def.abilities[3] });
    }
    c.tickDown(&d.f[F.passive], c.dt);
    c.tickDown(&d.f[F.q_lock], c.dt);
    if (c.tickWindow(&d.f[F.q_t])) d.u[U.q_ch] = 0;
    if (d.u[U.q2_proj] == 1) {
        if (d.u[U.e_on] > 0 or d.ent[0].isNone()) d.u[U.q2_proj] = 0 else if (c.pos(g, d.ent[0])) |pp| {
            d.pt[2] = pp.p;
            c.tickDown(&d.f[F.q2_t], c.dt);
        } else {
            d.u[U.q2_proj], d.ent[0] = .{ 0, .none };
            if (d.f[F.q2_t] <= c.dt * 2.5) {
                const a = &def.abilities[0];
                _ = c.circleHit(g, e, d.pt[2], K.q2_exp, a, qRockDmg(h, if (c.st(g, e)) |sp| sp.* else def.base, d.u[U.q_rk]), .{ .kind = .slow, .dur = 1.0, .amt = 0.40 }, .{});
                g.emit(.{ .area = .{ .p = d.pt[2], .dir = d.f[F.q2_face], .radius = K.q2_exp, .a = a, .src = e } });
            }
        }
    }
    if (d.f[F.w_t] > 0) {
        d.f[F.w_t] -= c.dt;
        if (d.f[F.w_t] <= 0 or (if (c.hp(g, e)) |hp| hp.shield <= 0.1 else false)) d.f[F.w_t] = 0;
    }
    if (d.u[U.e_on] > 0) {
        d.f[F.e_t] -= c.dt;
        const pos = c.pos(g, e) orelse return finishCharge(g, e, h, .none);
        const u = c.unit(g, e) orelse return finishCharge(g, e, h, .none);
        const cur_ang = d.pt[0].angle();
        const diff = c.math.lerpAngle(0, c.dirTo(pos.p, d.pt[1]).angle() - cur_ang, 1.0);
        d.pt[0] = c.Vec2.fromAngle(cur_ang + c.std.math.clamp(diff, -K.e_turn * c.dt, K.e_turn * c.dt));
        pos.face = d.pt[0].angle();
        pos.p = c.kits.clampPos(g, e, pos.p.add(d.pt[0].mul(K.e_spd * c.dt)));
        if (c.mov(g, e)) |m| c.movement.stop(m);
        if (c.ord(g, e)) |o| o.* = .{};
        if (d.u[U.e_on] == 1) {
            var hit_tgt = c.nearestHero(g, e, pos.p, u.radius + 50.0);
            if (hit_tgt.isNone()) hit_tgt = c.nearestEnemy(g, e, pos.p, u.radius + 50.0);
            if (!hit_tgt.isNone()) {
                d.u[U.e_on], d.ent[0], d.f[F.e_t] = .{ 2, hit_tgt, @min(d.f[F.e_t], K.e_carry) };
                _ = c.applyCc(g, e, hit_tgt, .suppress, K.e_carry, 0);
            } else if (d.f[F.e_t] <= 0) finishCharge(g, e, h, .none);
        } else {
            const tgt = d.ent[0];
            if (g.aliveUnit(tgt) == null) finishCharge(g, e, h, .none) else {
                if (c.pos(g, tgt)) |tp| tp.p = c.kits.clampPos(g, tgt, g.nav.snap(pos.p.add(d.pt[0].mul(70.0))));
                if (c.mov(g, tgt)) |tm| c.movement.stop(tm);
                if ((d.f[F.e_t] <= K.e_carry - 0.10 and !g.nav.walkable(pos.p.add(d.pt[0].mul(55.0)))) or d.f[F.e_t] <= 0) finishCharge(g, e, h, tgt);
            }
        }
    }
    if (d.f[F.r_t] > 0) {
        d.f[F.r_t] -= c.dt;
        if (c.pos(g, e)) |pos| {
            const fwd = c.Vec2.fromAngle(pos.face);
            const perp = c.Vec2.init(-fwd.y, fwd.x);
            const n = d.u[U.r_cnt];
            const mid: f32 = @as(f32, @floatFromInt(n -| 1)) * 0.5;
            for (0..n) |i| {
                const tgt = d.ent[1 + i];
                if (g.aliveUnit(tgt) == null or !(if (c.buf(g, tgt)) |tb| tb.has(.suppress) else false)) continue;
                const drag_p = pos.p.add(fwd.mul(K.r_drag)).add(perp.mul((@as(f32, @floatFromInt(i)) - mid) * K.r_spread));
                if (c.pos(g, tgt)) |tp| {
                    const target_p = c.kits.clampPos(g, tgt, g.nav.snap(drag_p));
                    const delta = target_p.sub(tp.p);
                    const dist = delta.len();
                    const max_step = K.r_pull * c.dt;
                    tp.p = if (dist > max_step) c.kits.clampPos(g, tgt, g.nav.snap(tp.p.add(delta.mul(max_step / dist)))) else target_p;
                }
                if (c.mov(g, tgt)) |tm| c.movement.stop(tm);
            }
        }
        if (d.f[F.r_t] <= 0) {
            d.f[F.r_t], d.u[U.r_cnt] = .{ 0, 0 };
            d.ent[1..4].* = .{ .none, .none, .none };
            g.fields.clearSlot(g, e, 3);
        }
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const d = c.dynConst(ctx.h);
    return switch (ctx.slot) {
        3 => c.aiLead(ctx, ctx.a.range * 0.9, 0.15),
        2 => c.aiBand(ctx, 220, 1150, ctx.tp.add(ctx.vel.mul(0.25))),
        0 => if (d.u[U.q_ch] > 0 and d.f[F.q_lock] <= 0) c.aiBand(ctx, 260, K.q2_r * 0.9, ctx.tp.add(ctx.vel.mul(0.20))) else if (d.u[U.q_ch] == 0) c.aiSelf(ctx, ctx.a.range + 60) else false,
        1 => c.aiSelf(ctx, ctx.a.radius * 0.9),
        else => false,
    };
}
fn hasFxRad(r: *const c.Rig, kind: c.comp.FxKind, rad: f32) bool {
    var fq = r.g.w.query(&.{.fx});
    while (fq.next()) |fr| if (fr.get(.fx).kind == kind and fr.get(.fx).radius == rad) return true;
    return false;
}

test "skarner P/Q/W/E/R mechanics" {
    var r = try c.Rig.init(.skarner);
    defer r.deinit();
    const expect = c.std.testing.expect;
    r.maxFoe();
    r.run(0.05);
    const h = c.hero(r.g, r.me).?;
    r.fullMp();
    c.hp(r.g, r.foe).?.hp = c.hp(r.g, r.foe).?.max;
    const dummy = r.g.w.spawnWith(.{ .pos = c.comp.Position{ .p = .{ .x = 6520, .y = 7000 }, .prev = .{ .x = 6520, .y = 7000 } }, .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 40 }, .health = c.comp.Health{ .hp = 2000, .max = 2000 }, .stats = c.data.Stats{ .hp = 2000 } });
    r.foeAt(6650, 7000);
    const base_ms, const base_as, const d_before = .{ c.st(r.g, r.me).?.ms, c.st(r.g, r.me).?.as_pct, r.foeHp(dummy) };
    r.cast(0, .{ .x = 6520, .y = 7000 });
    r.run(0.30);
    try expect(c.st(r.g, r.me).?.as_pct > base_as + 0.35 and c.kits.empoweredAttack(r.g, r.me));
    r.attack(dummy);
    r.run(2.8);
    r.stop();
    try expect(r.foeHp(dummy) < d_before - 300.0 and c.st(r.g, r.me).?.ms >= base_ms + 70.0);
    r.run(1.6);
    try expect(c.st(r.g, r.me).?.ms < base_ms + 5.0);
    h.cd[0] = 0;
    r.fullMp();
    const d_before_q2 = r.foeHp(dummy);
    r.cast(0, .{ .x = 6520, .y = 7000 });
    r.run(0.60);
    r.cast(0, .{ .x = 6520, .y = 7000 });
    r.run(0.35);
    try expect(r.foeHp(dummy) < d_before_q2 and !c.kits.empoweredAttack(r.g, r.me));
    r.g.w.kill(dummy);
    r.tick();
    r.fullMp();
    const foe_before_w = r.foeHp(r.foe);
    r.foeAt(6650, 7000);
    r.cast(1, r.myPos());
    r.run(0.12);
    try expect(hasFxRad(&r, .telegraph_ring, def.abilities[1].radius));
    r.run(0.20);
    try expect(c.hp(r.g, r.me).?.shield > 100.0 and r.foeHp(r.foe) < foe_before_w and r.hasBuff(r.foe, .slow));
    r.fullMp();
    r.meAt(6400, 7000);
    r.foeAt(6680, 7000);
    const foe_before_e = r.foeHp(r.foe);
    r.cast(2, .{ .x = 6800, .y = 7000 });
    r.run(0.10);
    try expect(r.hasFx(.telegraph_rect));
    r.run(0.20);
    try expect(r.hasBuff(r.me, .unstoppable));
    r.run(1.35);
    try expect(r.foeHp(r.foe) < foe_before_e and r.hasBuff(r.foe, .stun));
    r.fullMp();
    r.run(1.2);
    r.meAt(6400, 7000);
    r.foeAt(6600, 7000);
    const foe_before_r = r.foeHp(r.foe);
    r.cast(3, r.foePos());
    r.run(0.25);
    try expect(hasFxRad(&r, .telegraph_rect, def.abilities[3].range));
    r.run(0.50);
    var saw_r_tether = false;
    for (r.g.fields.list) |fld| saw_r_tether = saw_r_tether or (fld.kind == .tether and fld.slot == 3 and fld.target.eql(r.foe));
    try expect(r.foeHp(r.foe) < foe_before_r and r.hasBuff(r.foe, .suppress) and saw_r_tether);
    const foe_x_before_drag = r.foePos().x;
    r.g.command(r.me, .{ .move = .{ .x = 6100, .y = 7000 } });
    r.run(0.5);
    try expect(r.foePos().x < foe_x_before_drag);
}
