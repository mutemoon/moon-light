const c = @import("common.zig");
const map = c.game.map;

const F = .{ .r_dmg = 3, .r_heal = 7, .e_t = 8, .e_cd = 9, .r_wave = 10, .r_dist = 11 };
const U = .{ .q_rk = 0, .w_rk = 1, .e_rk = 2, .e_stk = 3, .e_mov = 4, .w_tel = 5, .r_tel = 6, .r_heal = 7 };
const M = .{ .burn = @as(f32, 43.0), .r_hit = @as(f32, 44.0), .exec = @as(f32, 45.0), .e_ret = @as(f32, 46.0) };
const K = .{ .q_r = @as(f32, 600.0), .q_spl = @as(f32, 180.0), .q_burn = @as(f32, 3.0), .e_dur = @as(f32, 1.25), .e_r = @as(f32, 700.0), .w_exp = @as(f32, 240.0), .r_back = @as(f32, 600.0), .r_len = @as(f32, 2600.0), .r_spd = @as(f32, 1800.0), .r_hw = @as(f32, 320.0), .r_chw = @as(f32, 120.0) };

pub const def: c.data.HeroDef = .{
    .name = "斯莫德",
    .title = "炽炎雏龙",
    .role = "射手",
    .lore = "不断用龙息磨砺技艺的年幼皇室巨龙，每积累一层龙族研习便让烈焰愈发致命。",
    .passive = .{ "龙族研习", "技能命中敌方英雄或用Q击杀单位时永久获得层数，全面提升技能伤害并解锁Q进化。" },
    .base = .{ .hp = 575, .mp = 300, .hp_regen = 3.0, .mp_regen = 8.5, .ad = 57, .armor = 26, .mr = 30, .attack_speed = 0.638, .ms = 330, .range = 550 },
    .per = .{ .hp = 100, .mp = 40, .hp_regen = 0.5, .mp_regen = 0.7, .ad = 2.3, .armor = 4.7, .mr = 1.3, .as_pct = 0.02 },
    .projectile_speed = 1900,
    .visual_base = .aatrox,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .berserkers, .trinity_force, .spear_shojin, .infinity_edge, .bloodthirster },
    .abilities = .{
        .{ .name = "超级灼热吐息", .desc = "喷吐锁定火球；25层溅射范围伤害，125层分裂额外火球，225层附加真伤灼烧与6.5%+生命处决。", .kind = .special, .style = .bolt_magic, .cd = 5.5, .cd_per = 0.5, .mana = 25, .dmg = 20, .dmg_per = 15, .ad = 1.0, .dtype = .physical, .range = 600, .speed = 2000, .windup = 0.25, .recover = 0.08, .color = c.style.vfx_pal.ember },
        .{ .name = "啊啾！", .desc = "喷出黏稠龙涕直线穿透并减速敌人，命中敌方英雄时额外引发范围爆炸。", .kind = .special, .style = .bolt_magic, .cd = 14, .cd_per = 1, .mana = 60, .dmg = 50, .dmg_per = 30, .ad = 0.25, .ap = 0.80, .dtype = .magic, .range = 1350, .radius = 75, .speed = 1500, .pierce = true, .cc = .slow, .cc_amt = 0.35, .cc_dur = 1.5, .windup = 0.25, .recover = 0.10, .color = c.style.vfx_pal.ember },
        .{ .name = "扑棱，扑棱，扑棱", .desc = "振翅飞行1.25秒，获得无视单位碰撞与高额移速，并向范围内生命值最低的敌人倾泻无视阻挡的追踪火球。", .kind = .special, .style = .buff_haste, .cd = 24, .cd_per = 1.5, .mana = 65, .dmg = 15, .dmg_per = 5, .ad = 0.12, .dtype = .physical, .range = 700, .ms_pct = 0.75, .buff_dur = 1.25, .windup = 0, .recover = 0, .color = c.style.vfx_pal.ember },
        .{ .name = "妈呀呀呀！", .desc = "召唤母龙沿宽阔矩形天降龙焰，治疗自身；中心强击区敌人承受更高伤害并被减速。", .kind = .special, .style = .ult_burst, .cd = 120, .cd_per = 10, .mana = 100, .dmg = 200, .dmg_per = 100, .ad = 1.10, .ap = 1.0, .dtype = .magic, .range = 2200, .radius = 320, .windup = 0.65, .recover = 0.15, .color = c.style.vfx_pal.ember },
    },
};

fn qBaseDamage(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return (20.0 + 15.0 * @as(f32, @floatFromInt(c.dynConst(h).u[U.q_rk] -| 1)) + 1.0 * st.ad + 0.40 * @as(f32, @floatFromInt(c.dynConst(h).perm_u))) * (1.0 + 0.75 * st.crit);
}
fn executeThreshold(stacks: u16) f32 {
    return if (stacks < 225) 0 else @min(0.15, 0.065 + 0.00025 * @as(f32, @floatFromInt(stacks - 225)));
}
fn qVfxVariant(stacks: u16) u8 {
    return if (stacks >= 225) 2 else if (stacks >= 125) 1 else 0;
}
fn modMark(g: *c.Game, src: c.Entity, dst: c.Entity, val: f32, dur: f32) void {
    const b = c.buf(g, dst) orelse return;
    var changed = false;
    for (&b.list) |*x| if (x.kind == .stats and x.src.eql(src) and @abs(x.value - val) < 0.02) {
        if (dur > 0) {
            x.time, x.dur = .{ dur, dur };
            return;
        }
        x.* = .{};
        changed = true;
    };
    if (dur > 0) b.add(.{ .kind = .stats, .value = val, .time = dur, .dur = dur, .src = src }) else if (changed) b.settle();
}
fn hasMarkBuff(g: *const c.Game, src: c.Entity, dst: c.Entity, val: f32) bool {
    const b = c.buf(g, dst) orelse return false;
    for (b.list) |x| if (x.kind == .stats and x.src.eql(src) and @abs(x.value - val) < 0.02 and x.time > 0) return true;
    return false;
}
fn addBurnTarget(g: *c.Game, src: c.Entity, h: *c.comp.Hero, dst: c.Entity, dps: f32) void {
    const d = c.dyn(h);
    modMark(g, src, dst, M.burn, K.q_burn);
    var slot: usize = 0;
    var oldest_t: f32 = 999.0;
    for (0..3) |i| {
        if (d.ent[i].eql(dst) or d.f[i] <= 0 or d.ent[i].isNone()) {
            d.ent[i], d.f[i], d.f[4 + i] = .{ dst, K.q_burn, dps };
            return;
        }
        if (d.f[i] < oldest_t) {
            oldest_t = d.f[i];
            slot = i;
        }
    }
    if (!d.ent[slot].isNone()) modMark(g, src, d.ent[slot], M.burn, 0);
    d.ent[slot], d.f[slot], d.f[4 + slot] = .{ dst, K.q_burn, dps };
}
fn triggerElderExecute(g: *c.Game, src: c.Entity, tgt: c.Entity, thp_hp: f32) void {
    if (hasMarkBuff(g, src, tgt, M.exec)) return;
    modMark(g, src, tgt, M.exec, 0.5);
    modMark(g, src, tgt, M.burn, 0);
    const tp = c.posOf(g, tgt);
    g.hit(.{ .src = src, .dst = tgt, .amount = thp_hp + 50.0, .dtype = .true_damage, .flags = .{ .basic = true, .ability = true, .proc = true }, .style = .ult_burst });
    g.fx(tp, .{ .kind = .sky_drop, .dur = 0.26, .radius = 140, .to = tp.add(.{ .x = 220, .y = 120 }), .up = 13.0, .color = c.style.vfx_pal.blood });
    g.emit(.{ .area = .{ .p = tp, .dir = 0, .radius = 180, .a = &def.abilities[0], .src = src, .variant = 3 } });
}
fn pickTarget(g: *c.Game, src: c.Entity, center: c.Vec2, range: f32, cursor: ?c.Vec2) c.Entity {
    const u = c.unit(g, src) orelse return .none;
    var best: c.Entity, var best_score: f32 = .{ .none, if (cursor != null) 250.0 else c.std.math.floatMax(f32) };
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const eu = r.get(.unit);
        if (eu.kind.structure() or !g.targetable(r.e, u.team) or c.kits.realmIsolated(g, src, r.e)) continue;
        const ep = r.get(.pos).p;
        if (ep.dist(center) - eu.radius > range) continue;
        const score = if (cursor) |cur| ep.dist(cur) else r.get(.health).hp;
        if (score < best_score) {
            best_score, best = .{ score, r.e };
        }
    }
    return if (cursor != null and best.isNone()) c.nearestEnemy(g, src, center, range) else best;
}
fn fireEBolt(g: *c.Game, src: c.Entity, h: *c.comp.Hero) void {
    const tgt = pickTarget(g, src, c.posOf(g, src), K.e_r, null);
    if (tgt.isNone()) return;
    const st = c.st(g, src).?.*;
    const dmg = 15.0 + 5.0 * @as(f32, @floatFromInt(c.dynConst(h).u[U.e_rk] -| 1)) + 0.12 * st.ad + 0.12 * @as(f32, @floatFromInt(c.dynConst(h).perm_u));
    _ = c.spawnHoming(g, src, tgt, null, dmg, .{ .speed = 1800, .dtype = .physical, .flags = .{ .ability = true, .proc = true }, .color = c.data.hero(h.kind).color, .size = 24, .blockable = false, .reflectable = false, .vfx_slot = 2, .hit_style = .buff_haste });
}
fn endE(g: *c.Game, e: c.Entity, d: *c.kits.DynState, pos: *c.comp.Position, m: *c.comp.Mover) void {
    d.u[U.e_mov] = 0;
    if (!d.ent[3].isNone()) {
        modMark(g, e, d.ent[3], M.e_ret, 0);
        d.ent[3] = .none;
    }
    if (!g.nav.walkable(pos.p)) {
        m.dash_t = 0;
        pos.p = g.nav.snap(pos.p);
    }
}
pub fn ghost(h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[F.e_t] > 0;
}
pub fn canCastDuringDash(h: *const c.comp.Hero, slot: u8) bool {
    return c.dynConst(h).f[F.e_t] > 0 and slot != 2;
}
fn clampMapPos(p: c.Vec2) c.Vec2 {
    return .{ .x = c.std.math.clamp(p.x, 50.0, map.wf - 50.0), .y = c.std.math.clamp(p.y, 50.0, map.hf - 50.0) };
}
pub fn onMoveOrder(g: *c.Game, e: c.Entity, p: c.Vec2) bool {
    const h = c.hero(g, e) orelse return false;
    const d = c.dyn(h);
    if (d.f[F.e_t] <= 0) return false;
    const pos = c.pos(g, e) orelse return false;
    const clamped = clampMapPos(p);
    if (!g.nav.los(pos.p, clamped) or map.wall(pos.p) or map.wall(clamped)) {
        d.pt[0], d.u[U.e_mov] = .{ clamped, 1 };
        return true;
    }
    d.u[U.e_mov] = 0;
    return false;
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const st = c.st(g, e).?.*;
    const u = c.unit(g, e) orelse return;
    const pos = c.pos(g, e) orelse return;
    const m = c.mov(g, e) orelse return;
    const b = c.buf(g, e) orelse return;
    if (h.cast.slot == 1 and d.u[U.w_tel] == 0) {
        d.u[U.w_tel] = 1;
        const a, const dir = .{ &def.abilities[1], c.dirTo(pos.p, h.cast.at) };
        g.fx(pos.p, .{ .kind = .telegraph_rect, .dur = a.windup, .radius = a.range, .width = a.radius, .dir = dir.angle(), .to = pos.p.add(dir.mul(a.range)), .team = u.team, .color = a.color });
    } else if (h.cast.slot == 3 and d.u[U.r_tel] == 0) {
        d.u[U.r_tel] = 1;
        const a, const dir = .{ &def.abilities[3], c.dirTo(pos.p, h.cast.at) };
        const origin = pos.p.sub(dir.mul(K.r_back));
        g.fx(origin, .{ .kind = .telegraph_rect, .dur = a.windup + 0.30, .radius = K.r_len, .width = K.r_hw, .dir = dir.angle(), .to = origin.add(dir.mul(K.r_len)), .team = u.team, .color = a.color });
    } else if (h.cast.slot >= 4) {
        d.u[U.w_tel], d.u[U.r_tel] = .{ 0, 0 };
    }
    if (d.f[F.e_t] > 0) {
        if (c.effect.blocksMove(b)) {
            d.f[F.e_t] = 0;
            endE(g, e, d, pos, m);
        } else {
            c.tickDown(&d.f[F.e_t], c.dt);
            const cur_tgt = pickTarget(g, e, pos.p, K.e_r, null);
            if (!d.ent[3].isNone() and !d.ent[3].eql(cur_tgt)) modMark(g, e, d.ent[3], M.e_ret, 0);
            d.ent[3] = cur_tgt;
            if (!cur_tgt.isNone()) modMark(g, e, cur_tgt, M.e_ret, 0.20);
            d.f[F.e_cd] -= c.dt;
            if (d.f[F.e_cd] <= 0) {
                d.f[F.e_cd] = K.e_dur / (5.0 + @as(f32, @floatFromInt(d.u[U.e_rk])) + @floor(st.crit * 4.0));
                fireEBolt(g, e, h);
            }
            if (d.u[U.e_mov] != 0) {
                const dest = d.pt[0];
                const delta = dest.sub(pos.p);
                const spd = st.ms;
                if (delta.len() <= @max(15.0, spd * c.dt) and g.nav.walkable(dest) and !map.wall(dest)) {
                    d.u[U.e_mov], m.dash_t = .{ 0, 0 };
                } else if (delta.len() <= spd * c.dt) {
                    pos.p, d.u[U.e_mov] = .{ dest, 0 };
                    m.dash_t, m.dash_vel, m.dash_slot = .{ c.dt * 2.0, c.Vec2.fromAngle(pos.face).mul(0.01), 255 };
                } else if (g.nav.walkable(pos.p) and g.nav.walkable(dest) and !map.wall(dest) and g.nav.los(pos.p, dest)) {
                    d.u[U.e_mov], m.dash_t = .{ 0, 0 };
                    if (c.ord(g, e)) |o| if (o.kind == .idle) {
                        o.* = .{ .kind = .move, .point = dest };
                    };
                } else m.dash_t, m.dash_vel, m.dash_slot = .{ c.dt * 2.0, delta.norm().mul(spd), 255 };
            } else if (!g.nav.walkable(pos.p)) m.dash_t, m.dash_vel, m.dash_slot = .{ c.dt * 2.0, c.Vec2.fromAngle(pos.face).mul(0.01), 255 };
            if (d.f[F.e_t] <= 0) endE(g, e, d, pos, m);
        }
    }
    if (d.f[F.r_wave] > 0) {
        const origin, const dir = .{ d.pt[1], d.pt[2] };
        const perp = c.Vec2.init(-dir.y, dir.x);
        const prev_dist = d.f[F.r_dist];
        const next_dist = @min(K.r_len, prev_dist + K.r_spd * c.dt);
        d.f[F.r_dist] = next_dist;
        c.tickDown(&d.f[F.r_wave], c.dt);
        if (d.u[U.r_heal] == 0 and next_dist >= K.r_back) {
            d.u[U.r_heal] = 1;
            _ = c.healUnit(g, e, e, d.f[F.r_heal]);
            g.emit(.{ .area = .{ .p = pos.p, .dir = dir.angle(), .radius = 140, .a = &def.abilities[3], .src = e, .variant = 0 } });
        }
        const seg_a, const seg_b = .{ origin.add(dir.mul(@max(0.0, prev_dist - 40.0))), origin.add(dir.mul(next_dist)) };
        var tq = g.w.query(&.{ .unit, .pos, .health });
        while (tq.next()) |tr| {
            const du = tr.get(.unit);
            if (du.kind.structure() or !g.targetable(tr.e, u.team) or c.kits.realmIsolated(g, e, tr.e) or hasMarkBuff(g, e, tr.e, M.r_hit)) continue;
            const dp = tr.get(.pos).p;
            if (c.Vec2.segDist(dp, seg_a, seg_b) > K.r_hw + du.radius) continue;
            modMark(g, e, tr.e, M.r_hit, 1.8);
            const in_center = @abs(dp.sub(origin).dot(perp)) <= K.r_chw + du.radius;
            g.hit(.{ .src = e, .dst = tr.e, .amount = if (in_center) d.f[F.r_dmg] * 1.5 else d.f[F.r_dmg], .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .ult_burst });
            if (in_center) _ = c.applyCc(g, e, tr.e, .slow, 2.0, 0.40);
            if (du.kind == .hero) {
                d.perm_u +|= 1;
                g.emit(.{ .area = .{ .p = dp, .dir = dir.angle(), .radius = 180, .a = &def.abilities[3], .src = e, .variant = 1 } });
            }
        }
    }
    const exec_frac = executeThreshold(d.perm_u);
    for (0..3) |i| {
        if (d.f[i] <= 0 or d.ent[i].isNone()) continue;
        const tgt = d.ent[i];
        if (g.aliveUnit(tgt) == null) {
            d.f[i], d.ent[i] = .{ 0, .none };
            continue;
        }
        c.tickDown(&d.f[i], c.dt);
        g.hit(.{ .src = e, .dst = tgt, .amount = d.f[4 + i] * c.dt, .dtype = .true_damage, .flags = .{ .basic = true, .ability = true, .proc = true }, .style = .bolt_magic });
        if (exec_frac > 0) if (c.hp(g, tgt)) |thp| if (!c.unit(g, tgt).?.kind.structure() and thp.hp > 0 and thp.hp <= thp.max * exec_frac) {
            triggerElderExecute(g, e, tgt, thp.hp);
            d.f[i], d.ent[i] = .{ 0, .none };
            continue;
        };
        if (d.f[i] <= 0) {
            modMark(g, e, tgt, M.burn, 0);
            d.ent[i] = .none;
        }
    }
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g, const e, const h = .{ ctx.g, ctx.e, ctx.h };
    const d, const a, const p = .{ c.dyn(h), ctx.spell.def, c.posOf(g, e) };
    const stacks = d.perm_u;
    switch (ctx.slot) {
        0 => {
            d.u[U.q_rk] = ctx.spell.rank;
            const q_dmg, const q_var = .{ qBaseDamage(h, ctx.stats), qVfxVariant(stacks) };
            const tgt = pickTarget(g, e, p, K.q_r, ctx.cursor);
            if (!tgt.isNone()) _ = c.spawnHoming(g, e, tgt, null, q_dmg, .{ .speed = a.speed, .dtype = .physical, .flags = .{ .basic = true, .ability = true }, .color = a.color, .size = 34, .vfx_slot = 0, .vfx_variant = q_var, .hit_style = .bolt_magic }) else _ = c.spawnLinear(g, e, ctx.cursor, null, q_dmg, .{ .speed = a.speed, .range = a.range, .width = 60, .dtype = .physical, .flags = .{ .basic = true, .ability = true }, .color = a.color, .size = 34, .vfx_slot = 0, .vfx_variant = q_var, .hit_style = .bolt_magic });
        },
        1 => {
            d.u[U.w_rk] = ctx.spell.rank;
            _ = c.spawnLinear(g, e, ctx.cursor, a, ctx.dmg + 0.55 * @as(f32, @floatFromInt(stacks)), .{ .pierce = true, .size = 42, .vfx_slot = 1 });
        },
        2 => {
            d.f[F.e_t], d.f[F.e_cd], d.u[U.e_rk], d.u[U.e_stk] = .{ K.e_dur, 0, ctx.spell.rank, 0 };
            if (ctx.cursor.dist(p) > 25.0) {
                d.pt[0], d.u[U.e_mov] = .{ clampMapPos(ctx.cursor), 1 };
            } else d.u[U.e_mov] = 0;
            c.addBuff(g, e, .{ .kind = .ms, .value = a.ms_pct, .time = K.e_dur, .src = e });
        },
        3 => {
            const dir = c.dirTo(p, ctx.cursor);
            const origin = p.sub(dir.mul(K.r_back));
            d.pt[1..3].* = .{ origin, dir };
            d.f[F.r_wave], d.f[F.r_dist] = .{ K.r_len / K.r_spd, 0 };
            d.f[F.r_dmg] = ctx.dmg + 0.50 * @as(f32, @floatFromInt(stacks));
            d.f[F.r_heal] = 100.0 + 35.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + 0.50 * ctx.stats.ad + 0.75 * ctx.stats.ap;
            d.u[U.r_heal] = 0;
            _ = c.spawnLinear(g, e, ctx.cursor, a, 0, .{ .start = origin, .dir = dir, .speed = K.r_spd, .range = K.r_len, .width = K.r_hw, .dtype = .magic, .flags = .{}, .size = 120, .blockable = false, .reflectable = false, .no_collide = true, .vfx_slot = 3, .vfx_variant = 0 });
            _ = c.spawnLinear(g, e, ctx.cursor, a, 0, .{ .start = origin.sub(dir.mul(40.0)), .dir = dir, .speed = K.r_spd, .range = K.r_len + 40.0, .width = K.r_chw, .dtype = .magic, .flags = .{}, .color = c.style.vfx_pal.violet, .size = 90, .blockable = false, .reflectable = false, .no_collide = true, .vfx_slot = 3, .vfx_variant = 1 });
        },
        else => {},
    }
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    const d = c.dyn(h);
    const su = c.unit(g, src) orelse return;
    const st = c.st(g, src).?.*;
    if (flags.basic and flags.ability) {
        const stacks = d.perm_u;
        if (if (c.hp(g, dst)) |thp| thp.hp <= 0 else false) d.perm_u +|= 1;
        if (!flags.proc) {
            if (dealt > 0 and tu.kind == .hero) d.perm_u +|= 1;
            const dst_pos = c.posOf(g, dst);
            const q_dmg = qBaseDamage(h, st);
            const base_dir = c.dirTo(c.posOf(g, src), dst_pos);
            if (stacks >= 25) {
                g.emit(.{ .area = .{ .p = dst_pos, .dir = base_dir.angle(), .radius = K.q_spl, .a = &def.abilities[0], .src = src, .variant = if (stacks >= 225) 2 else 1 } });
                for (c.effect.queryCircle(g, src, su.team, dst_pos, K.q_spl, .{ .exclude = dst }).slice()) |other| {
                    g.hit(.{ .src = src, .dst = other, .amount = q_dmg, .dtype = .physical, .flags = .{ .basic = true, .ability = true, .proc = true }, .style = .bolt_magic });
                    if (if (c.unit(g, other)) |ou| ou.kind == .hero else false) d.perm_u +|= 1;
                }
            }
            if (stacks >= 125) {
                const q_var, const count: usize = .{ qVfxVariant(stacks), @min(4, 1 + @as(usize, stacks / 125)) };
                const start_p = dst_pos.add(base_dir.mul(tu.radius + 16.0));
                for (0..count) |i| {
                    const offset = (@as(f32, @floatFromInt(i)) - @as(f32, @floatFromInt(count - 1)) * 0.5) * 0.28;
                    _ = c.spawnLinear(g, src, start_p, null, q_dmg * 0.75, .{ .start = start_p, .dir = c.Vec2.fromAngle(base_dir.angle() + offset), .speed = 1800, .range = 420, .width = 65, .dtype = .physical, .flags = .{ .basic = true, .ability = true, .proc = true }, .pierce = true, .color = c.data.hero(h.kind).color, .size = 28, .vfx_slot = 0, .vfx_variant = q_var, .hit_style = .bolt_magic });
                }
            }
            if (stacks >= 225) {
                g.hit(.{ .src = src, .dst = dst, .amount = q_dmg * 0.35 + @as(f32, @floatFromInt(stacks)) * 0.15, .dtype = .true_damage, .flags = .{ .basic = true, .ability = true, .proc = true }, .style = .bolt_magic });
                if (c.hp(g, dst)) |thp| addBurnTarget(g, src, h, dst, (0.04 + 0.0002 * @as(f32, @floatFromInt(stacks))) * thp.max / K.q_burn);
            }
        }
        if (stacks >= 225 and !tu.kind.structure()) if (c.hp(g, dst)) |thp| if (thp.hp > 0 and thp.hp <= thp.max * executeThreshold(stacks)) triggerElderExecute(g, src, dst, thp.hp);
        return;
    }
    if (!flags.basic and flags.ability and !flags.proc and tu.kind == .hero) {
        d.perm_u +|= 1;
        const exp_dmg = 50.0 + 25.0 * @as(f32, @floatFromInt(d.u[U.w_rk] -| 1)) + 0.65 * st.ad + 0.80 * st.ap + 0.55 * @as(f32, @floatFromInt(d.perm_u));
        const dst_pos = c.posOf(g, dst);
        g.emit(.{ .area = .{ .p = dst_pos, .dir = c.dirTo(c.posOf(g, src), dst_pos).angle(), .radius = K.w_exp, .a = &def.abilities[1], .src = src } });
        for (c.effect.queryCircle(g, src, su.team, dst_pos, K.w_exp, .{}).slice()) |other| {
            g.hit(.{ .src = src, .dst = other, .amount = exp_dmg, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .zone_magic });
            _ = c.applyCc(g, src, other, .slow, 1.5, 0.35);
        }
    } else if (!flags.basic and flags.ability and flags.proc and dealt > 0 and tu.kind == .hero and d.f[F.e_t] > 0 and d.u[U.e_stk] == 0) {
        d.u[U.e_stk] = 1;
        d.perm_u +|= 1;
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        0 => c.aiTarget(ctx, K.q_r * 0.95),
        1 => c.aiLead(ctx, ctx.a.range * 0.90, 0.25),
        2 => if (ctx.ehp.hp < ctx.ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.75) c.aiSelf(ctx, K.e_r * 0.90) else false,
        3 => if (ctx.ehp.hp < ctx.ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.85) c.aiLead(ctx, 1600, 0.2) else false,
        else => false,
    };
}

test "smolder dragon practice stacks, Q evolutions, W glob explosion, E flight, and R barrage" {
    var r = try c.Rig.init(.smolder);
    defer r.deinit();
    const expect = c.std.testing.expect;
    r.maxFoe();
    r.foeAt(6850, 7000);
    const foe_hp0, const sh = .{ r.foeHp(r.foe), c.hero(r.g, r.me).? };
    r.cast(0, r.foePos());
    r.run(0.8);
    try expect(r.foeHp(r.foe) < foe_hp0 and sh.kit.dyn.perm_u >= 1);
    const m = r.g.spawnMinion(.melee, 1, 1, .{ .x = 6950, .y = 7050 }, false);
    const m_hp0 = r.foeHp(m);
    r.cast(1, r.foePos());
    r.run(0.1);
    try expect(r.hasFx(.telegraph_rect));
    r.run(0.8);
    try expect(r.foeHp(m) < m_hp0);
    sh.kit.dyn.perm_u = 225;
    sh.cd[0] = 0;
    const fhp = c.hp(r.g, r.foe).?;
    fhp.hp = fhp.max * 0.05;
    r.cast(0, r.foePos());
    r.run(0.8);
    try expect(!c.unit(r.g, r.foe).?.alive);
    const m2 = r.g.spawnMinion(.melee, 1, 1, .{ .x = 6700, .y = 7000 }, false);
    const m2_hp0 = r.foeHp(m2);
    r.cast(2, r.myPos());
    r.run(1.4);
    if (c.hp(r.g, m2)) |hp2| try expect(hp2.hp < m2_hp0);
    const php = c.hp(r.g, r.me).?;
    php.hp = php.max * 0.5;
    const p_hp_before = php.hp;
    const m3 = r.g.spawnMinion(.melee, 1, 1, .{ .x = 7100, .y = 7000 }, false);
    const m3_hp0 = r.foeHp(m3);
    r.cast(3, .{ .x = 7100, .y = 7000 });
    r.run(0.2);
    var saw_r_tele = false;
    var rfq = r.g.w.query(&.{.fx});
    while (rfq.next()) |fr| saw_r_tele = saw_r_tele or (fr.get(.fx).kind == .telegraph_rect and fr.get(.fx).width == K.r_hw);
    r.run(1.5);
    try expect(saw_r_tele and r.myHp() > p_hp_before);
    if (c.hp(r.g, m3)) |hp3| try expect(hp3.hp < m3_hp0);
}
