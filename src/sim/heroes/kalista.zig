const c = @import("common.zig");

const K = .{ .rend_dur = @as(f32, 4.0), .rend_r = @as(f32, 1100.0), .q_r = @as(f32, 1200.0), .q_w = @as(f32, 40.0), .q_v = @as(f32, 2400.0), .r_r = @as(f32, 1200.0), .rend_max = @as(f32, 10.5), .soul_v = @as(f32, 11.0), .spot_v = @as(f32, 21.0) };
pub const def: c.data.HeroDef = .{
    .name = "卡莉丝塔",
    .title = "复仇之矛",
    .role = "远程 · 射手",
    .lore = "誓约铸矛，步步生风；背叛者的血债终将以千矛撕裂清偿。",
    .passive = .{ "武术姿态", "普攻与Q期间输入移动指令可短距跃步；长矛刺入目标可供撕裂引爆" },
    .base = .{ .hp = 580, .mp = 300, .hp_regen = 0.8, .mp_regen = 1.3, .ad = 59, .armor = 24, .mr = 30, .attack_speed = 0.694, .ms = 330, .range = 525 },
    .per = .{ .hp = 114, .mp = 45, .hp_regen = 0.11, .mp_regen = 0.08, .ad = 4.25, .armor = 5.2, .mr = 1.3, .as_pct = 0.045 },
    .projectile_speed = 2400,
    .abilities = .{
        .{ .name = "穿透", .desc = "掷出长矛造成物理伤害并嵌入长矛；击杀目标则穿透并携带所有撕裂层数飞向下一目标", .kind = .special, .style = .bolt_phys, .cd = 8, .cd_per = 0, .mana = 65, .dmg = 10, .dmg_per = 65, .ad = 1.05, .dtype = .physical, .range = K.q_r, .radius = K.q_w, .speed = K.q_v, .windup = 0.25, .recover = 0.08 },
        .{ .name = "哨兵", .desc = "被动灵魂标记连续命中同一英雄附加最大生命百分比魔伤；主动派出哨兵侦察视野", .kind = .special, .style = .summon_cast, .cd = 30, .cd_per = 3, .mana = 20, .range = 2500.0, .radius = 450, .windup = 0.25, .recover = 0.08 },
        .{ .name = "撕裂", .desc = "拔出周围目标身上所有长矛造成叠加物理伤害并减速；击杀任意目标重置冷却并返还法力", .kind = .special, .style = .ult_burst, .cd = 10, .cd_per = 0.5, .mana = 30, .dmg = 5, .dmg_per = 10, .ad = 0.70, .ap = 0.65, .dtype = .physical, .range = K.rend_r, .radius = K.rend_r, .cc = .slow, .cc_amt = 0.26, .cc_dur = 2.0, .windup = 0.25, .recover = 0.08 },
        .{ .name = "命运之召", .desc = "拉回最近友方英雄使其免疫控制，随后向目标方向撞击敌人并击飞1.5秒", .kind = .special, .style = .ult_control, .cd = 160, .cd_per = 20, .mana = 100, .dmg = 200, .dmg_per = 100, .ad = 2.0, .dtype = .physical, .range = K.r_r, .radius = 250, .speed = 1800, .cc = .knockup, .cc_amt = 1, .cc_dur = 1.5, .windup = 0, .recover = 0 },
    },
    .visual_base = .irelia,
    .resource = .mana,
    .skill_order = .{ 2, 0, 1 },
    .build = &.{ .dorans_blade, .berserkers, .botrk, .bloodthirster, .infinity_edge },
};

fn markStats(g: *c.Game, src: c.Entity, target: c.Entity, val: f32, dur: f32, lo: f32, hi: f32) void {
    const bf = c.buf(g, target) orelse return;
    var changed = false;
    for (&bf.list) |*x| if (x.kind == .stats and x.src.eql(src) and x.value >= lo and x.value <= hi) {
        x.* = .{};
        changed = true;
    };
    if (changed) bf.settle();
    if (dur > 0) bf.add(.{ .kind = .stats, .value = val, .time = dur, .src = src });
}
fn hasStatsMark(g: *const c.Game, src: c.Entity, target: c.Entity, lo: f32, hi: f32) bool {
    const bf = c.buf(g, target) orelse return false;
    for (bf.list) |x| if (x.kind == .stats and x.src.eql(src) and x.value >= lo and x.value <= hi) return true;
    return false;
}
fn killSlotProj(g: *c.Game, src: c.Entity, slot: u8) void {
    var pq = g.w.query(&.{.proj});
    while (pq.next()) |r| if (r.get(.proj).src.eql(src) and r.get(.proj).vfx_slot == slot) g.w.kill(r.e);
}
fn clearRendSlot(g: *c.Game, src: c.Entity, d: *c.kits.DynState, i: usize) void {
    markStats(g, src, d.ent[i], 0, 0, 0.5, K.rend_max);
    d.ent[i] = .none;
    d.u[i] = 0;
    d.f[i] = 0;
}
fn embedRend(g: *c.Game, src: c.Entity, h: *c.comp.Hero, target: c.Entity, tu: *const c.comp.Unit, stacks: u8) usize {
    if (tu.kind.structure() or !tu.alive or stacks == 0) return 0;
    const d = c.dyn(h);
    var empty: ?usize = null;
    var oldest_i: usize = 0;
    var oldest_t: f32 = c.std.math.floatMax(f32);
    const hit_slot = for (0..3) |i| {
        if (d.ent[i].eql(target)) break i;
        if (d.ent[i].isNone() or d.u[i] == 0 or g.aliveUnit(d.ent[i]) == null) {
            if (empty == null) empty = i;
        } else if (d.f[i] < oldest_t) {
            oldest_t = d.f[i];
            oldest_i = i;
        }
    } else null;
    const slot = hit_slot orelse (empty orelse oldest_i);
    if (hit_slot == null) {
        if (!d.ent[slot].isNone() and d.u[slot] > 0) {
            markStats(g, src, d.ent[slot], 0, 0, 0.5, K.rend_max);
            if (d.u[3] == slot + 1) markStats(g, src, d.ent[slot], 0, 0, K.soul_v - 0.5, K.soul_v + 0.5);
        }
        if (d.u[3] == slot + 1) d.u[3] = 0;
    }
    d.ent[slot] = target;
    d.u[slot] = @min(254, (if (hit_slot != null) d.u[slot] else 0) +| stacks);
    d.f[slot] = K.rend_dur;
    markStats(g, src, target, @floatFromInt(@min(d.u[slot], 10)), K.rend_dur, 0.5, K.rend_max);
    return slot;
}
fn performPoiseHop(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) void {
    const d = c.dyn(h);
    if (d.f[4] > g.time) return;
    if (c.buf(g, e)) |b| if (c.effect.blocksDash(b)) return;
    const p = c.pos(g, e) orelse return;
    const st = c.st(g, e) orelse return;
    const o = c.ord(g, e) orelse return;
    const tpos = if (!target.isNone() and g.aliveUnit(target) != null) c.posOf(g, target) else null;
    const to_tgt = if (tpos) |tp| c.dirTo(p.p, tp) else c.Vec2.fromAngle(p.face);
    const hop_dir = if (d.f[5] > 0) blk: {
        d.f[5] = 0;
        break :blk c.dirTo(p.p, d.pt[0]);
    } else if (o.kind == .attack_move and o.point.dist(p.p) > 40.0) c.dirTo(p.p, o.point) else blk: {
        d.u[6] = 1 - d.u[6];
        const sign: f32 = if (d.u[6] == 0) 1.0 else -1.0;
        const perp = c.Vec2.init(-to_tgt.y * sign, to_tgt.x * sign);
        const dist_to_tgt = if (tpos) |tp| p.p.dist(tp) else 450.0;
        break :blk perp.sub(to_tgt.mul(if (dist_to_tgt < 350.0) @as(f32, 0.55) else 0.15)).norm();
    };
    var tier: u8 = 0;
    for (h.items) |it| tier = if (c.data.item(it).tier != .boots) tier else if (it == .boots) @max(tier, 1) else 2;
    const ms_extra = @max(0.0, st.ms - 330.0);
    const hop_dist = ([3]f32{ 240.0, 263.0, 300.0 })[tier] - ([3]f32{ 100.0, 110.0, 125.0 })[tier] * @abs(hop_dir.dot(to_tgt)) + ms_extra * 0.25;
    if (c.dashUnit(g, e, .{ .cursor = p.p.add(hop_dir.mul(hop_dist)), .range = hop_dist, .speed = ([3]f32{ 1025.0, 1100.0, 1160.0 })[tier] + ms_extra * 2.5 + st.as_pct * 150.0, .wall_mode = .stop_at_wall })) d.f[4] = g.time + 0.01;
}
pub fn empoweredAttack(g: *const c.Game, e: c.Entity, _: *const c.comp.Hero) bool {
    return (if (c.unit(g, e)) |u| u.alive else false) and (if (c.atk(g, e)) |at| at.windup > 0 else false);
}
pub fn onMoveOrder(g: *c.Game, e: c.Entity, p: c.Vec2) bool {
    const h = c.hero(g, e) orelse return false;
    const at = c.atk(g, e) orelse return false;
    const d = c.dyn(h);
    const in_windup = at.windup > 0 or h.cast.slot == 0;
    if (!in_windup and d.f[3] <= 0) return false;
    d.pt[0] = p;
    d.f[5] = 0.45;
    if (!in_windup) {
        d.f[3] = 0;
        performPoiseHop(g, e, h, at.target);
    }
    return true;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    c.dyn(h).f[3] = 0.30;
    performPoiseHop(g, e, h, target);
    return .{};
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    c.dyn(h).f[3] = 0.30;
    performPoiseHop(g, e, h, target);
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (flags.proc or !flags.basic or tu.kind.structure() or !tu.alive) return;
    const slot = embedRend(g, src, h, dst, tu, 1);
    if (h.rank[1] == 0) return;
    const d = c.dyn(h);
    const su = c.unit(g, src) orelse return;
    const pos = c.posOf(g, src);
    var ally_near = false;
    for (g.heroes[su.team]) |ally| ally_near = ally_near or (!ally.eql(src) and g.aliveUnit(ally) != null and c.posOf(g, ally).dist(pos) <= 1100.0);
    const same_hero = tu.kind == .hero and d.u[3] == @as(u8, @intCast(slot + 1));
    if (d.f[7] <= 0 and (ally_near or same_hero)) {
        markStats(g, src, dst, 0, 0, K.soul_v - 0.5, K.soul_v + 0.5);
        if (c.hp(g, dst)) |thp| {
            const r_idx: f32 = @floatFromInt(h.rank[1] - 1);
            var sm_dmg = thp.max * (0.10 + 0.02 * r_idx);
            if (tu.kind != .hero) sm_dmg = @min(sm_dmg, 100.0 + 25.0 * r_idx);
            if (sm_dmg > 0) g.hit(.{ .src = src, .dst = dst, .amount = sm_dmg, .dtype = .magic, .flags = .{ .proc = true }, .style = c.abilityOf(h, 1).style });
            d.f[7] = 10.0;
            d.u[3] = 0;
        }
    } else if (tu.kind == .hero) {
        d.u[3] = @intCast(slot + 1);
        markStats(g, src, dst, K.soul_v, K.rend_dur, K.soul_v - 0.5, K.soul_v + 0.5);
    }
}
pub fn onKill(g: *c.Game, killer: c.Entity, kh: *c.comp.Hero, _: c.Entity, _: c.data.UnitKind) void {
    const d = c.dyn(kh);
    if (d.u[5] == 1) {
        d.u[5] = 0;
        kh.cd[2] = 0;
        if (c.st(g, killer)) |st| kh.mp = @min(st.mp, kh.mp + d.f[9]);
    }
}
fn rAllyEntity(g: *const c.Game, e: c.Entity, h: *const c.comp.Hero) ?c.Entity {
    const u = c.unit(g, e) orelse return null;
    const slot_p1 = c.dynConst(h).perm_u & 0x00FF;
    return if (slot_p1 == 0 or slot_p1 - 1 >= c.types.team_size) null else g.heroes[u.team][slot_p1 - 1];
}
fn pinAlly(g: *c.Game, ae: c.Entity, p: c.Vec2) void {
    if (c.pos(g, ae)) |ap| {
        ap.p = p;
        ap.prev = p;
    }
    if (c.ord(g, ae)) |ao| ao.* = .{};
}
fn setUnstoppable(g: *c.Game, e: c.Entity, ally: c.Entity, val: f32, dur: f32) void {
    if (c.buf(g, ally)) |ab| {
        ab.remove(.unstoppable);
        ab.add(.{ .kind = .unstoppable, .value = val, .time = dur, .src = e });
    }
}
fn stopDash(g: *c.Game, ae: c.Entity) void {
    if (c.mov(g, ae)) |am| {
        am.dash_t = 0;
        c.movement.stop(am);
    }
}
fn stopPierce(g: *c.Game, e: c.Entity, d: *c.kits.DynState) void {
    d.f[6] = 0;
    d.u[4] = 0;
    killSlotProj(g, e, 0);
}
fn resetOath(d: *c.kits.DynState) void {
    d.u[7] = 0;
    d.perm_u &= 0xFF00;
    d.f[10] = 0;
}
fn launchOathAlly(g: *c.Game, e: c.Entity, h: *c.comp.Hero, cursor: c.Vec2) void {
    const d = c.dyn(h);
    d.pt[3] = cursor;
    g.fields.clearSlot(g, e, 3);
    const ally = rAllyEntity(g, e, h) orelse return resetOath(d);
    if (g.aliveUnit(ally) == null) return resetOath(d);
    const start = c.posOf(g, e);
    pinAlly(g, ally, start);
    const dist = @min(1000.0, @max(220.0, start.dist(cursor)));
    setUnstoppable(g, e, ally, 3.0, 1.5);
    _ = c.dashUnit(g, ally, .{ .cursor = start.add(c.dirTo(start, cursor).mul(dist)), .range = dist, .speed = 1800.0, .wall_mode = .cross_if_landable });
    d.u[7] = 3;
    d.f[10] = dist / 1800.0 + 0.08;
}
pub fn onDeath(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    if (rAllyEntity(g, e, h)) |ally| if (c.buf(g, ally)) |ab| ab.remove(.unstoppable);
    g.fields.clearSlot(g, e, 3);
    killSlotProj(g, e, 0);
    c.dyn(h).* = .{};
}
pub fn aim(g: *c.Game, e: c.Entity, p: c.Vec2) void {
    const h = c.hero(g, e) orelse return;
    const d = c.dyn(h);
    if (d.u[7] == 1 or d.u[7] == 2) d.pt[3] = p;
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    if (slot != 3) return false;
    const d = c.dyn(h);
    if (d.u[7] == 1) d.pt[3] = cursor else if (d.u[7] == 2) launchOathAlly(g, e, h, cursor) else return false;
    return true;
}
fn stepPierceQ(g: *c.Game, e: c.Entity, h: *c.comp.Hero, u: *const c.comp.Unit, d: *c.kits.DynState) void {
    if (!d.ent[3].isNone()) {
        const hit_e = d.ent[3];
        d.ent[3] = .none;
        if (g.aliveUnit(hit_e)) |htu| {
            _ = embedRend(g, e, h, hit_e, htu, 1 +| d.u[4]);
            return stopPierce(g, e, d);
        }
        for (0..3) |i| if (d.ent[i].eql(hit_e)) {
            d.u[4] = @min(254, d.u[4] +| d.u[i]);
            clearRendSlot(g, e, d, i);
            break;
        };
        g.emit(.{ .area = .{ .p = d.pt[1], .dir = d.pt[2].angle(), .radius = 120.0, .a = c.abilityOf(h, 0), .src = e } });
    }
    if (d.f[6] <= 0) return;
    const from = d.pt[1];
    const step = @min(K.q_v * c.dt, d.f[6]);
    const next_p = from.add(d.pt[2].mul(step));
    if (g.fields.checkProjectile(u.team, from, next_p, K.q_w)) |fhit| if (fhit.kind == .block_proj or fhit.kind == .intercept_first_proj) return stopPierce(g, e, d);
    var first: c.Entity = .none;
    var best_proj: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.targetable(r.e, u.team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        if (c.Vec2.segDist(tp, from, next_p) > K.q_w + tu.radius) continue;
        const proj_d = tp.sub(from).dot(d.pt[2]);
        if (proj_d < best_proj) {
            best_proj = proj_d;
            first = r.e;
        }
    }
    if (!first.isNone()) {
        const hit_p = c.posOf(g, first);
        d.pt[1] = hit_p;
        d.f[6] = @max(0.0, d.f[6] - from.dist(hit_p));
        g.hit(.{ .src = e, .dst = first, .amount = d.f[8], .dtype = .physical, .flags = .{ .ability = true }, .style = .bolt_phys });
        d.ent[3] = first;
        return;
    }
    d.pt[1] = next_p;
    d.f[6] -= step;
    if (d.f[6] <= 0) stopPierce(g, e, d);
}
fn stepOath(g: *c.Game, e: c.Entity, h: *c.comp.Hero, u: *const c.comp.Unit, d: *c.kits.DynState) void {
    if (d.u[7] < 1 or d.u[7] > 3) return;
    const ae = rAllyEntity(g, e, h) orelse c.Entity.none;
    if (ae.isNone() or g.aliveUnit(ae) == null) {
        if (d.u[7] == 1) g.fields.clearSlot(g, e, 3);
        return resetOath(d);
    }
    const pos = c.posOf(g, e);
    d.f[10] -= c.dt;
    if (d.u[7] == 1) {
        if (c.posOf(g, ae).dist(pos) <= 95.0 or d.f[10] <= 0) {
            g.fields.clearSlot(g, e, 3);
            pinAlly(g, ae, pos);
            stopDash(g, ae);
            setUnstoppable(g, e, ae, 2.0, 4.0);
            d.u[7] = 2;
            d.f[10] = 1.4;
        }
    } else if (d.u[7] == 2) {
        pinAlly(g, ae, pos);
        if (d.f[10] <= 0) launchOathAlly(g, e, h, d.pt[3]);
    } else {
        const ap = c.posOf(g, ae);
        const dashing = if (c.mov(g, ae)) |m| m.dash_t > 0 else false;
        const hit_hero = for (g.heroes[1 - u.team]) |eh| {
            const eu = g.aliveUnit(eh) orelse continue;
            if (g.targetable(eh, u.team) and !c.kits.realmIsolated(g, e, eh) and c.posOf(g, eh).dist(ap) <= 95.0 + eu.radius) break eh;
        } else c.Entity.none;
        if (!hit_hero.isNone() or !dashing or d.f[10] <= 0) {
            const launch_dir = c.dirTo(pos, ap);
            if (!hit_hero.isNone()) {
                stopDash(g, ae);
                _ = c.dashUnit(g, ae, .{ .cursor = ap.sub(launch_dir.mul(110.0)), .range = 110.0, .speed = 900.0, .wall_mode = .stop_at_wall });
            }
            if (c.buf(g, ae)) |ab| ab.remove(.unstoppable);
            const r_ab = c.abilityOf(h, 3);
            _ = c.circleHit(g, e, ap, 250.0, r_ab, 200.0 + 100.0 * @max(@as(f32, 0.0), d.f[11] - 1.0) + 2.0 * c.st(g, e).?.ad, .{ .kind = .knockup, .dur = 1.5, .amt = 1.0 }, .{});
            g.emit(.{ .area = .{ .p = ap, .dir = launch_dir.angle(), .radius = 250.0, .a = r_ab, .src = e } });
            resetOath(d);
        }
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const u = c.unit(g, e) orelse return;
    var q_vis: u8 = @intCast((d.perm_u >> 8) & 1);
    c.castTelegraph(g, e, h, 0, &q_vis, .{ .origin_offset = u.radius });
    d.perm_u = (d.perm_u & 0xFF) | (@as(u16, q_vis) << 8);
    if (d.u[5] == 1) {
        var killed = false;
        for (0..3) |i| if (!d.ent[i].isNone() and d.u[i] == 0 and g.aliveUnit(d.ent[i]) == null) {
            killed = true;
            d.ent[i] = .none;
        };
        d.u[5] = 0;
        if (killed) {
            h.cd[2] = 0;
            if (c.st(g, e)) |st| h.mp = @min(st.mp, h.mp + d.f[9]);
        }
    }
    for (0..3) |i| {
        if (d.ent[i].isNone() or d.u[i] == 0) continue;
        d.f[i] -= c.dt;
        if (d.f[i] <= 0 or g.aliveUnit(d.ent[i]) == null) {
            if (d.u[3] == @as(u8, @intCast(i + 1))) {
                markStats(g, e, d.ent[i], 0, 0, K.soul_v - 0.5, K.soul_v + 0.5);
                d.u[3] = 0;
            }
            clearRendSlot(g, e, d, i);
        }
    }
    for ([_]usize{ 3, 5, 7 }) |i| c.tickDown(&d.f[i], c.dt);
    var sq = g.w.query(&.{ .summon, .unit, .pos, .order });
    while (sq.next()) |sr| {
        const sm = sr.get(.summon);
        if (!sm.owner.eql(e) or sm.tag != 1 or !sr.get(.unit).alive) continue;
        const smp = sr.get(.pos);
        const smo = sr.get(.order);
        var spotted = false;
        for (g.heroes[1 - u.team]) |eh| {
            const eu = g.aliveUnit(eh) orelse continue;
            if (c.kits.realmIsolated(g, e, eh)) continue;
            const dv = c.posOf(g, eh).sub(smp.p);
            const dist = dv.len();
            if (dist > 450.0 + eu.radius or (dist > 90.0 and @abs(c.math.lerpAngle(0, dv.angle() - smp.face, 1)) > 0.72)) continue;
            const newly_spotted = !hasStatsMark(g, e, eh, K.spot_v - 0.5, K.spot_v + 0.5);
            spotted = true;
            smo.* = .{ .kind = .move, .point = c.posOf(g, eh) };
            eu.reveal = @max(eu.reveal, 4.0);
            markStats(g, e, eh, K.spot_v, 4.0, K.spot_v - 0.5, K.spot_v + 0.5);
            if (newly_spotted) g.emit(.{ .area = .{ .p = smp.p, .dir = dv.angle(), .radius = 140.0, .a = c.abilityOf(h, 1), .src = e } });
            break;
        }
        if (!spotted and smo.kind == .idle) {
            const back_p = g.nav.snap(smp.p.sub(c.Vec2.fromAngle(smp.face).mul(650.0)));
            if (back_p.dist(smp.p) > 40.0) smo.* = .{ .kind = .move, .point = back_p };
        }
    }
    stepPierceQ(g, e, h, u, d);
    stepOath(g, e, h, u, d);
}
fn nearestOathAlly(g: *c.Game, e: c.Entity, team: u8) c.Entity {
    const pos = c.posOf(g, e);
    var best: c.Entity = .none;
    var best_dist: f32 = c.std.math.floatMax(f32);
    for (g.heroes[team]) |ally| {
        if (ally.eql(e) or g.aliveUnit(ally) == null or c.kits.realmIsolated(g, e, ally)) continue;
        const d = c.posOf(g, ally).dist(pos);
        if (d <= K.r_r and d < best_dist) {
            best_dist = d;
            best = ally;
        }
    }
    return best;
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    const u = c.unit(g, e) orelse return false;
    if (slot == 2) {
        const pos = c.posOf(g, e);
        const d = c.dynConst(h);
        for (0..3) |i| {
            if (d.ent[i].isNone() or d.u[i] == 0 or d.f[i] <= 0) continue;
            const tu = g.aliveUnit(d.ent[i]) orelse continue;
            if (c.posOf(g, d.ent[i]).dist(pos) <= K.rend_r + tu.radius) return true;
        }
        return false;
    }
    return if (slot == 3) !nearestOathAlly(g, e, u.team).isNone() else true;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const u = c.unit(ctx.g, ctx.e) orelse return;
    const pos = c.posOf(ctx.g, ctx.e);
    const d = c.dyn(ctx.h);
    switch (ctx.spell.origin_slot) {
        0 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const start = pos.add(dir.mul(u.radius));
            d.pt[1..3].* = .{ start, dir };
            d.f[6] = K.q_r;
            d.f[8] = ctx.dmg;
            d.u[4] = 0;
            d.ent[3] = .none;
            killSlotProj(ctx.g, ctx.e, 0);
            _ = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, 0, .{ .start = start, .dir = dir, .speed = K.q_v, .range = K.q_r, .width = K.q_w, .dtype = .magic, .color = ctx.spell.def.color, .no_collide = true, .blockable = false, .reflectable = false, .vfx_slot = 0 });
            if (d.f[5] > 0) performPoiseHop(ctx.g, ctx.e, ctx.h, .none);
        },
        1 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const start_p = ctx.g.nav.snap(pos.add(dir.mul(70.0)));
            const spot = ctx.g.nav.snap(pos.add(dir.mul(@min(2500.0, @max(260.0, pos.dist(ctx.cursor))))));
            c.summon.killOldest(ctx.g, ctx.e, 1, 1);
            const sm_e = c.summon.spawn(ctx.g, .{ .owner = ctx.e, .team = u.team, .kind = .soldier, .p = start_p, .hp = 150, .ad = 0, .ms = 350, .range = 0, .radius = 28, .ttl = 12.0, .tag = 1 });
            if (c.ord(ctx.g, sm_e)) |smo| smo.* = .{ .kind = .move, .point = spot };
            if (c.mov(ctx.g, sm_e)) |smm| c.movement.moveTo(ctx.g, smm, start_p, spot);
        },
        2 => {
            const r_idx: f32 = @floatFromInt(ctx.spell.rank -| 1);
            const base_dmg = 5.0 + 10.0 * r_idx + 0.70 * ctx.stats.ad + 0.65 * ctx.stats.ap;
            const per_stack = (7.0 + 7.0 * r_idx) + (0.20 + 0.075 * r_idx) * ctx.stats.ad + 0.50 * ctx.stats.ap;
            d.f[9] = 10.0 + 5.0 * r_idx;
            var hit_any = false;
            for (0..3) |i| {
                const tgt = d.ent[i];
                const cnt = d.u[i];
                if (tgt.isNone() or cnt == 0) continue;
                const tu = ctx.g.aliveUnit(tgt) orelse {
                    clearRendSlot(ctx.g, ctx.e, d, i);
                    continue;
                };
                const tgt_pos = c.posOf(ctx.g, tgt);
                if (tgt_pos.dist(pos) > K.rend_r + tu.radius) continue;
                var total_dmg = base_dmg + per_stack * @as(f32, @floatFromInt(cnt - 1));
                if (tu.kind == .dragon or tu.kind == .baron) total_dmg *= 0.50;
                ctx.g.hit(.{ .src = ctx.e, .dst = tgt, .amount = total_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = ctx.spell.def.style });
                _ = c.applyCc(ctx.g, ctx.e, tgt, .slow, 2.0, @min(0.80, 0.10 + 0.08 * r_idx + 0.0005 * ctx.stats.ap));
                markStats(ctx.g, ctx.e, tgt, 0, 0, 0.5, K.rend_max);
                ctx.g.emit(.{ .area = .{ .p = tgt_pos, .dir = pos.sub(tgt_pos).norm().angle(), .radius = 220.0, .a = ctx.spell.def, .src = ctx.e } });
                d.u[i] = 0;
                d.f[i] = 0;
                hit_any = true;
            }
            if (hit_any) d.u[5] = 1;
        },
        3 => {
            const ally = nearestOathAlly(ctx.g, ctx.e, u.team);
            if (ally.isNone()) return;
            const ah = c.hero(ctx.g, ally) orelse return;
            setUnstoppable(ctx.g, ctx.e, ally, 1.0, 3.0);
            if (c.ord(ctx.g, ally)) |ao| ao.* = .{};
            _ = c.dashUnit(ctx.g, ally, .{ .cursor = pos, .range = K.r_r, .speed = 1800.0, .wall_mode = .free });
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 3);
            if (ctx.g.fields.spawnTether(ctx.e, ally, u.team, pos, K.r_r + 400.0, 0.55, 0, .magic)) |tidx| {
                ctx.g.fields.list[tidx].slot = 3;
                ctx.g.fields.list[tidx].resolve_pull = false;
            }
            d.perm_u = (d.perm_u & 0xFF00) | (ah.slot + 1);
            d.pt[3] = ctx.cursor;
            d.u[7] = 1;
            d.f[10..12].* = .{ 0.52, @floatFromInt(ctx.spell.rank) };
        },
        else => {},
    }
}
fn kstep(r: *c.Rig, s: u8, at: c.Vec2, sec: f32) void {
    r.cast(s, at);
    r.run(sec);
}
test "kalista martial poise hop, pierce, sentinel, rend, and fates call" {
    var r = try c.Rig.init(.kalista);
    defer r.deinit();
    r.maxFoe();
    r.foeAt(6750, 7000);
    const p0 = r.myPos();
    const hp0 = r.foeHp(r.foe);
    r.attack(r.foe);
    r.run(1.5);
    try c.std.testing.expect(r.myPos().dist(p0) > 10.0 and r.foeHp(r.foe) < hp0);
    kstep(&r, 2, r.foePos(), 0.4);
    try c.std.testing.expect(r.hasBuff(r.foe, .slow));
    r.stop();
    r.run(0.25);
    kstep(&r, 0, r.foePos(), 0.1);
    try c.std.testing.expect(r.hasFx(.telegraph_rect));
    r.run(0.45);
    kstep(&r, 1, r.foePos(), 0.8);
    try c.std.testing.expect(c.summon.countOwned(r.g, r.me, 1) >= 1 and hasStatsMark(r.g, r.me, r.foe, K.spot_v - 0.5, K.spot_v + 0.5));
    r.g.teleport(r.ally, .{ .x = 6100, .y = 7000 });
    r.tick();
    kstep(&r, 3, r.foePos(), 0.35);
    kstep(&r, 3, r.foePos(), 0.6);
    try c.std.testing.expect(r.hasBuff(r.foe, .knockup));
}
