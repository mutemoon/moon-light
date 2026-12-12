const c = @import("common.zig");

const K = .{ .tag_w = @as(u8, 33), .tag_qp = @as(u8, 34), .tag_qf = @as(u8, 35), .m_p = @as(f32, 31.0), .m_w = @as(f32, 32.0), .m_e = @as(f32, 33.0), .m_r = @as(f32, 34.0), .m_qd = @as(f32, 35.0), .m_rl = @as(f32, 36.0), .q_rng = @as(f32, 1122), .q_spd = @as(f32, 1800), .q_w = @as(f32, 80), .w_dur = @as(f32, 6.0), .w_rad = @as(f32, 250), .e_rad = @as(f32, 350), .r_rng = @as(f32, 825), .r_spd = @as(f32, 800), .r_w = @as(f32, 120) };
pub const def: c.data.HeroDef = .{
    .name = "诺提勒斯",
    .title = "深海泰坦",
    .role = "坦克 / 辅助",
    .lore = "沉入深海的重装巨人，挥舞巨锚拖拽并击飞敌人。",
    .passive = .{ "猛冲重击", "普攻造成 14–128 额外物理伤害并击飞 0.75–1.5 秒（对同一目标 6 秒冷却）。" },
    .base = .{ .hp = 646, .mp = 400, .hp_regen = 8.5, .mp_regen = 8.6, .ad = 61, .armor = 39, .mr = 32, .attack_speed = 0.706, .ms = 325, .range = 175 },
    .per = .{ .hp = 100, .mp = 47, .hp_regen = 0.55, .mp_regen = 0.5, .ad = 3.3, .armor = 4.95, .mr = 2.05, .as_pct = 0.01 },
    .projectile_speed = 0,
    .visual_base = .warden,
    .skill_order = .{ 2, 1, 0 },
    .build = &.{ .dorans_shield, .merc_treads, .heartsteel, .sunfire_aegis, .thornmail, .jaksho },
    .abilities = .{
        .{ .name = "疏浚之线", .desc = "投掷巨锚，命中敌人造成 85/130/175/220/265 (+90% AP) 魔法伤害、眩晕 1 秒并双向拖拽；命中地形返还 50% 冷却与法力。", .kind = .special, .style = .bolt_magic, .cd = 14, .cd_per = 1, .mana = 60, .dmg = 85, .dmg_per = 45, .ap = 0.90, .dtype = .magic, .range = K.q_rng, .radius = K.q_w, .speed = K.q_spd, .windup = 0.25, .recover = 0.15, .cc = .stun, .cc_dur = 1.0 },
        .{ .name = "泰坦的愤怒", .desc = "获得 50–90 (+8–12% 最大生命) 护盾，持续期间普攻对目标周围 250 造成 30–70 (+40% AP) 持续魔法伤害。", .kind = .special, .style = .buff_shield, .cd = 12, .mana = 60, .dmg = 30, .dmg_per = 10, .ap = 0.40, .dtype = .magic, .range = K.w_rad, .radius = K.w_rad, .shield = 50, .shield_per = 10, .buff_dur = K.w_dur, .windup = 0, .recover = 0.05 },
        .{ .name = "潮汐", .desc = "发出三波水浪爆炸，造成 55/90/125/160/195 (+50% AP) 魔法伤害并减速 30–50%，持续 1.5 秒。", .kind = .special, .style = .zone_magic, .cd = 7, .cd_per = 0.5, .mana = 50, .dmg = 55, .dmg_per = 35, .ap = 0.50, .dtype = .magic, .range = K.e_rad, .radius = K.e_rad, .windup = 0.25, .recover = 0.15, .cc = .slow, .cc_amt = 0.30, .cc_dur = 1.5 },
        .{ .name = "深渊处刑", .desc = "发射深渊导弹追踪敌方目标，沿途造成 125/175/225 (+40% AP) 魔法伤害，命中主目标造成 150/275/400 (+80% AP) 魔法伤害并击飞 1/1.5/2 秒。", .kind = .special, .style = .ult_control, .cd = 120, .cd_per = 20, .mana = 100, .dmg = 150, .dmg_per = 125, .ap = 0.80, .dtype = .magic, .range = K.r_rng, .radius = K.r_w, .speed = K.r_spd, .windup = 0.35, .recover = 0.15, .cc = .knockup, .cc_dur = 1.0 },
    },
};

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    const sp = c.spellbook.resolveSlot(h, slot);
    if (sp.is_override) return c.spellbook.effectiveManaCost(sp);
    return if (slot == 2) c.manaLinear(h.rank[2], 50, 10) else def.abilities[slot].mana;
}
fn hasBuffMarker(g: *const c.Game, owner: c.Entity, dst: c.Entity, marker: f32) bool {
    const b = c.buf(g, dst) orelse return false;
    for (b.list) |x| if (x.kind == .stats and x.time > 0 and x.src.eql(owner) and @abs(x.value - marker) < 0.25) return true;
    return false;
}
fn addBuffMarker(g: *c.Game, owner: c.Entity, dst: c.Entity, marker: f32, dur: f32, payload: f32) void {
    c.addBuff(g, dst, .{ .kind = .stats, .value = marker, .time = dur, .dur = payload, .src = owner });
}
fn clearBuffMarker(g: *c.Game, owner: c.Entity, dst: c.Entity, marker: f32) void {
    const b = c.buf(g, dst) orelse return;
    for (&b.list) |*x| if (x.kind == .stats and x.src.eql(owner) and @abs(x.value - marker) < 0.25) {
        x.* = .{};
    };
    b.settle();
}
fn spawnNautTether(g: *c.Game, e: c.Entity, target: c.Entity, team: u8, p: c.Vec2, max_d: f32, dur: f32, tag: u8, p2: ?c.Vec2) bool {
    const ti = g.fields.spawnTether(e, target, team, p, max_d, dur, 0, .magic) orelse return false;
    const tf = &g.fields.list[ti];
    tf.slot = 0;
    tf.tag = tag;
    tf.resolve_pull = false;
    tf.static_target = p2 != null;
    if (p2) |pt| tf.p2 = pt;
    return true;
}
fn findWActive(g: *const c.Game, e: c.Entity) ?f32 {
    const hp = c.hp(g, e) orelse return null;
    if (hp.shield <= 0) return null;
    for (g.fields.list) |f| if (f.kind == .ground_zone and f.left > 0 and f.tag == K.tag_w and f.owner.eql(e)) return f.heal;
    return null;
}
fn findRTarget(g: *c.Game, src: c.Entity, cursor: ?c.Vec2, range: f32) c.Entity {
    const origin = c.posOf(g, src);
    const team = c.teamOf(g, src);
    const ref_p = cursor orelse origin;
    var best = [2]c.Entity{ .none, .none };
    var dist = [2]f32{ c.std.math.floatMax(f32), c.std.math.floatMax(f32) };
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        const p = r.get(.pos).p;
        if (u.kind.structure() or !g.targetable(r.e, team) or c.kits.realmIsolated(g, src, r.e) or p.dist(origin) - u.radius > range) continue;
        const idx: usize = @intFromBool(u.kind != .hero);
        const d = p.dist(ref_p);
        if (d < dist[idx]) {
            dist[idx] = d;
            best[idx] = r.e;
        }
    }
    return if (!best[0].isNone()) best[0] else best[1];
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    return !(slot == 3 and !c.spellbook.resolveSlot(h, slot).is_override and findRTarget(g, e, cursor, K.r_rng).isNone());
}
pub fn empoweredAttack(g: *const c.Game, e: c.Entity, _: *const c.comp.Hero) bool {
    if (findWActive(g, e) != null) return true;
    return if (c.atk(g, e)) |at| !at.target.isNone() and !hasBuffMarker(g, e, at.target, K.m_p) else false;
}
fn isProjKilled(g: *const c.Game, proj: c.Entity) bool {
    if (proj.isNone()) return false;
    for (g.w.dead.items) |de| if (de.eql(proj)) return true;
    return false;
}
fn isProjGone(g: *const c.Game, proj: c.Entity) bool {
    return g.w.get(proj, .proj) == null or isProjKilled(g, proj);
}
fn projNear(g: *const c.Game, proj: c.Entity, dst: c.Entity, rad: f32) bool {
    return isProjKilled(g, proj) and if (c.pos(g, proj)) |pp| pp.p.dist(c.posOf(g, dst)) <= rad else false;
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (flags.proc or tu.kind.structure()) return;
    if (!flags.basic) {
        if (flags.ability) {
            if (h.kit.dyn.u[0] == 1 and projNear(g, h.kit.dyn.ent[0], dst, K.q_w + tu.radius + K.q_spd * c.dt + 4.0)) h.kit.dyn.ent[3] = dst;
            if (h.kit.dyn.u[1] == 1 and dst.eql(h.kit.dyn.ent[2]) and projNear(g, h.kit.dyn.ent[1], dst, K.r_spd * c.dt + 4.0)) h.kit.dyn.f[7] = 1;
        }
        return;
    }
    if (!hasBuffMarker(g, src, dst, K.m_p)) {
        g.hit(.{ .src = src, .dst = dst, .amount = c.effect.levelLerp(h.level, 14.0, 128.0), .dtype = .physical, .flags = .{ .proc = true } });
        _ = c.applyCc(g, src, dst, .knockup, c.effect.levelLerp(h.level, 0.75, 1.5), 0);
        addBuffMarker(g, src, dst, K.m_p, 6.0, 0);
        g.fx(c.posOf(g, dst), .{ .kind = .burst, .dur = 0.3, .radius = 85, .color = c.data.hero(.nautilus).color });
    }
    if (findWActive(g, src)) |dot_total| {
        const center = c.posOf(g, dst);
        for (c.effect.queryCircle(g, src, c.teamOf(g, src), center, K.w_rad, .{}).slice()) |t| {
            g.hit(.{ .src = src, .dst = t, .amount = dot_total * 0.5, .dtype = .magic, .flags = .{ .proc = true }, .style = .buff_shield });
            clearBuffMarker(g, src, t, K.m_w);
            addBuffMarker(g, src, t, K.m_w, 1.0 + 2.0 * c.dt, dot_total * 0.5);
        }
        g.emit(.{ .area = .{ .p = center, .dir = c.dirTo(c.posOf(g, src), center).angle(), .radius = K.w_rad, .a = &def.abilities[1], .src = src } });
    }
}
fn triggerEWave(g: *c.Game, e: c.Entity, team: u8, center: c.Vec2, inner_r: f32, outer_r: f32, dmg: f32, slow_amt: f32, variant: u8) void {
    for (c.effect.queryRing(g, e, team, center, inner_r, outer_r, .{}).slice()) |dst| {
        const repeat = hasBuffMarker(g, e, dst, K.m_e);
        g.hit(.{ .src = e, .dst = dst, .amount = if (repeat) dmg * 0.5 else dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
        _ = c.applyCc(g, e, dst, .slow, 1.5, slow_amt);
        if (!repeat) addBuffMarker(g, e, dst, K.m_e, 0.75, 0);
    }
    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = outer_r, .a = &def.abilities[2], .src = e, .variant = variant } });
}
fn hitsStructure(g: *c.Game, p: c.Vec2) bool {
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| if (r.get(.unit).alive and r.get(.unit).kind.structure() and r.get(.pos).p.dist(p) <= r.get(.unit).radius + 30.0) return true;
    return false;
}
fn emitCastTelegraph(g: *c.Game, e: c.Entity, h: *c.comp.Hero, team: u8, origin: c.Vec2) void {
    const d = c.dyn(h);
    if (h.cast.slot >= 4) {
        d.u[3] = 0;
        if (d.u[1] == 0 and !d.ent[2].isNone()) {
            clearBuffMarker(g, e, d.ent[2], K.m_rl);
            d.ent[2] = .none;
        }
    } else if (d.u[3] != h.cast.slot + 1 and h.cast.t > 0) {
        d.u[3] = h.cast.slot + 1;
        const dur = h.cast.t + c.dt;
        const col = c.data.hero(.nautilus).color;
        switch (h.cast.slot) {
            0 => {
                const dir = c.dirTo(origin, h.cast.at);
                g.fx(origin, .{ .kind = .telegraph_rect, .dur = dur, .radius = K.q_rng, .width = K.q_w, .dir = dir.angle(), .to = origin.add(dir.mul(K.q_rng)), .team = team, .color = col });
            },
            2 => g.fx(origin, .{ .kind = .telegraph_ring, .dur = dur, .radius = K.e_rad, .team = team, .color = col }),
            3 => {
                const tgt = findRTarget(g, e, h.cast.at, K.r_rng + 200.0);
                if (tgt.isNone()) return;
                d.ent[2] = tgt;
                addBuffMarker(g, e, tgt, K.m_rl, dur + 2.5, 0);
                g.fx(c.posOf(g, tgt), .{ .kind = .telegraph_ring, .dur = dur, .radius = 120, .inner = 58, .team = team, .color = col });
            },
            else => {},
        }
    }
}
fn hitRTarget(g: *c.Game, e: c.Entity, dst: c.Entity, dmg: f32, knock: f32, mark: bool) void {
    g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
    _ = c.applyCc(g, e, dst, .knockup, knock, 0);
    if (mark) addBuffMarker(g, e, dst, K.m_r, 2.5, 0);
}
fn findDmgEventDst(g: *const c.Game, src: c.Entity, style: c.data.Style, match_dst: ?c.Entity) c.Entity {
    for (g.events.items) |ev| if (ev == .damage and ev.damage.src.eql(src) and ev.damage.style == style and (match_dst == null or ev.damage.dst.eql(match_dst.?))) return ev.damage.dst;
    return .none;
}
fn finishQ(g: *c.Game, e: c.Entity, d: *c.kits.DynState, target: c.Entity, team: u8, mid: c.Vec2, dur: f32, p2: ?c.Vec2, area_p: c.Vec2, dir: f32, rad: f32) void {
    g.fields.clearSlot(g, e, 0);
    if (spawnNautTether(g, e, target, team, mid, 2500.0, dur, K.tag_qp, p2)) d.u[5] = 1;
    g.emit(.{ .area = .{ .p = area_p, .dir = dir, .radius = rad, .a = &def.abilities[0], .src = e } });
    d.u[0] = 0;
    d.ent[0] = .none;
    d.ent[3] = .none;
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const team = c.teamOf(g, e);
    const origin = c.posOf(g, e);
    const my_hp = c.hp(g, e);
    const d = c.dyn(h);
    emitCastTelegraph(g, e, h, team, origin);
    var has_q_tether = false;
    var has_w_field = false;
    for (&g.fields.list) |*f| if (f.owner.eql(e) and f.left > 0) {
        if (f.kind == .ground_zone and f.tag == K.tag_w) {
            if (my_hp == null or my_hp.?.shield <= 0) f.* = .{} else has_w_field = true;
        } else if (f.kind == .tether and ((f.tag == K.tag_qp and (f.left <= c.dt * 1.5 or (!f.static_target and g.aliveUnit(f.target) == null))) or (f.tag == K.tag_qf and (f.left <= c.dt * 1.5 or d.u[0] != 1 or isProjGone(g, d.ent[0]))))) {
            f.* = .{};
        } else if (f.kind == .tether and f.tag == K.tag_qp) has_q_tether = true;
    };
    d.u[4..6].* = .{ if (has_w_field) 4 else 0, @intFromBool(has_q_tether) };
    var bq = g.w.query(&.{ .unit, .buffs });
    while (bq.next()) |br| {
        if (!br.get(.unit).alive) continue;
        const bs = br.get(.buffs);
        var rem_dot: ?f32 = null;
        for (&bs.list) |*bx| if (bx.kind == .stats and bx.src.eql(e) and @abs(bx.value - K.m_w) < 0.25 and bx.time <= c.dt + 1e-4) {
            rem_dot = bx.dur;
            bx.* = .{};
        };
        if (rem_dot) |amt| {
            bs.settle();
            if (amt > 0) g.hit(.{ .src = e, .dst = br.e, .amount = amt, .dtype = .magic, .flags = .{ .proc = true }, .style = .buff_shield });
        }
    }
    for ([2]struct { bit: u8, fi: usize, ir: f32, or_: f32, v: u8 }{ .{ .bit = 1, .fi = 1, .ir = 150, .or_ = 265, .v = 2 }, .{ .bit = 2, .fi = 2, .ir = 240, .or_ = K.e_rad, .v = 3 } }) |w| {
        if ((d.u[2] & w.bit) != 0) {
            d.f[w.fi] -= c.dt;
            if (d.f[w.fi] <= 0) {
                d.u[2] &= ~w.bit;
                triggerEWave(g, e, team, d.pt[2], w.ir, w.or_, d.f[3], d.f[4], w.v);
            }
        }
    }
    if (d.u[0] == 1) {
        const q_proj = d.ent[0];
        const dir = d.pt[0];
        if (!isProjGone(g, q_proj)) {
            const to = c.posOf(g, q_proj);
            const from = d.pt[1];
            const seg_len = to.dist(from);
            var hit_wall = false;
            var last_walkable = from;
            var s_dist: f32 = 20.0;
            while (s_dist <= seg_len + 0.1) : (s_dist += 20.0) {
                const sample = from.add(dir.mul(@min(s_dist, seg_len)));
                if (d.f[0] + @min(s_dist, seg_len) >= 75.0 and (!g.nav.walkable(sample) or hitsStructure(g, sample))) {
                    hit_wall = true;
                    break;
                }
                last_walkable = sample;
            }
            if (hit_wall) {
                g.w.kill(q_proj);
                d.ent[0] = .none;
                d.u[0] = 0;
                g.fields.clearSlot(g, e, 0);
                const pull_d = origin.dist(last_walkable);
                if (pull_d > 30.0) {
                    _ = c.dashUnit(g, e, .{ .cursor = last_walkable, .range = pull_d, .speed = 1600.0, .wall_mode = .stop_at_wall });
                    if (spawnNautTether(g, e, .none, team, origin.lerp(last_walkable, 0.5), 2500.0, @max(0.12, pull_d / 1600.0) + c.dt, K.tag_qp, last_walkable)) d.u[5] = 1;
                }
                h.cd[0] *= 0.5;
                h.mp = @min(if (c.st(g, e)) |st| st.mp else h.mp + 30.0, h.mp + 30.0);
                g.emit(.{ .area = .{ .p = last_walkable, .dir = dir.angle(), .radius = 90, .a = &def.abilities[0], .src = e } });
            } else {
                d.pt[1] = to;
                d.f[0] += seg_len;
                for (&g.fields.list) |*f| if (f.kind == .tether and f.owner.eql(e) and f.tag == K.tag_qf and f.left > 0) {
                    f.p2 = to;
                    break;
                };
            }
        } else {
            g.fields.clearSlot(g, e, 0);
            const hooked = if (!d.ent[3].isNone()) d.ent[3] else findDmgEventDst(g, e, .bolt_magic, null);
            if (!hooked.isNone() and g.aliveUnit(hooked) != null) {
                const tp = c.posOf(g, hooked);
                const half = origin.dist(tp) * 0.5;
                const speed = @max(1200.0, half / 0.35);
                if (half > 30.0) {
                    c.displaceUnit(g, hooked, origin, -half);
                    _ = c.dashUnit(g, e, .{ .cursor = tp, .range = half, .speed = speed, .wall_mode = .stop_at_wall });
                    const pull_dur = @max(0.25, @min(0.45, half / @min(speed, 1500.0)));
                    addBuffMarker(g, e, hooked, K.m_qd, pull_dur + 0.08, 0);
                    finishQ(g, e, d, hooked, team, origin.lerp(tp, 0.5), pull_dur + c.dt, null, tp, dir.angle(), 120);
                } else g.emit(.{ .area = .{ .p = tp, .dir = dir.angle(), .radius = 120, .a = &def.abilities[0], .src = e } });
            }
            d.u[0] = 0;
            d.ent[0] = .none;
            d.ent[3] = .none;
        }
    }
    if (d.u[1] == 1) {
        const tgt = d.ent[2];
        if (!isProjGone(g, d.ent[1])) {
            const cur_p = c.posOf(g, d.ent[1]);
            var uq = g.w.query(&.{ .unit, .pos, .health });
            while (uq.next()) |ur| {
                const u = ur.get(.unit);
                if (ur.e.eql(tgt) or u.kind.structure() or !g.targetable(ur.e, team) or c.kits.realmIsolated(g, e, ur.e)) continue;
                if (c.Vec2.segDist(ur.get(.pos).p, d.pt[3], cur_p) <= K.r_w + u.radius and !hasBuffMarker(g, e, ur.e, K.m_r)) hitRTarget(g, e, ur.e, d.f[5], d.f[6], true);
            }
            d.pt[3] = cur_p;
        } else {
            const hit_main = d.f[7] > 0.5 or !findDmgEventDst(g, e, .ult_control, tgt).isNone();
            if (hit_main and g.w.valid(tgt) and g.w.has(tgt, .pos)) {
                const tp = c.posOf(g, tgt);
                if (g.aliveUnit(tgt) != null) _ = c.applyCc(g, e, tgt, .knockup, d.f[6], 0);
                for (c.effect.queryCircle(g, e, team, tp, 200.0, .{ .exclude = tgt }).slice()) |stgt| if (!hasBuffMarker(g, e, stgt, K.m_r)) hitRTarget(g, e, stgt, d.f[5], d.f[6], false);
                g.emit(.{ .area = .{ .p = tp, .dir = 0, .radius = 200.0, .a = &def.abilities[3], .src = e } });
            }
            if (g.w.valid(tgt)) clearBuffMarker(g, e, tgt, K.m_rl);
            d.u[1] = 0;
            d.ent[1..3].* = .{ .none, .none };
            d.f[7] = 0;
        }
    }
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const d = c.dyn(ctx.h);
    const team = c.teamOf(g, e);
    const origin = c.posOf(g, e);
    const u = c.unit(g, e) orelse return;
    const r_idx = c.rankIdx(ctx.spell.rank, 5);
    switch (ctx.spell.origin_slot) {
        0 => {
            const dir = c.dirTo(origin, ctx.cursor);
            const start = origin.add(dir.mul(u.radius));
            d.ent[0] = c.spawnLinear(g, e, ctx.cursor, &def.abilities[0], ctx.dmg, .{ .start = start, .dir = dir, .speed = K.q_spd, .range = K.q_rng, .width = K.q_w, .dtype = .magic, .pierce = false, .color = ctx.spell.def.color, .size = 44, .stop_on_wall = false });
            d.ent[3] = .none;
            d.u[0] = 1;
            d.pt[0..2].* = .{ dir, start };
            d.f[0] = 0;
            g.fields.clearSlot(g, e, 0);
            _ = spawnNautTether(g, e, .none, team, origin.lerp(start, 0.5), K.q_rng + 400.0, K.q_rng / K.q_spd + 0.15, K.tag_qf, start);
        },
        1 => {
            const max_hp = if (c.hp(g, e)) |hp| hp.max else ctx.stats.hp;
            const r_f: f32 = @floatFromInt(r_idx);
            c.shieldUnit(g, e, (50.0 + 10.0 * r_f) + (0.08 + 0.01 * r_f) * max_hp, K.w_dur);
            if (c.buf(g, e)) |bf| for (&bf.list) |*bx| if (bx.kind == .shield and bx.src.isNone() and bx.time > 0) {
                bx.src = e;
            };
            g.fields.clearSlot(g, e, 1);
            if (c.spawnZone(g, e, origin, 130.0, K.w_dur, .{ .tick_interval = 999.0, .slot = 1, .tag = K.tag_w, .follow_owner = true })) |zf| zf.heal = ctx.dmg;
            d.u[4] = 4;
            if (c.atk(g, e)) |at| at.cd = 0;
        },
        2 => {
            const slow_amt = 0.30 + 0.05 * @as(f32, @floatFromInt(r_idx));
            triggerEWave(g, e, team, origin, 0, 175, ctx.dmg, slow_amt, 1);
            d.pt[2] = origin;
            d.f[1..5].* = .{ 0.25, 0.50, ctx.dmg, slow_amt };
            d.u[2] = 0b11;
        },
        3 => {
            const tgt = findRTarget(g, e, ctx.cursor, K.r_rng + 200.0);
            if (tgt.isNone()) return;
            const r3: f32 = @floatFromInt(c.rankIdx(ctx.spell.rank, 3));
            d.ent[1..3].* = .{ c.spawnHoming(g, e, tgt, &def.abilities[3], ctx.dmg, .{ .start = origin, .speed = K.r_spd, .dtype = .magic, .flags = .{ .basic = true }, .color = ctx.spell.def.color, .size = 60, .blockable = false, .reflectable = false }), tgt };
            d.u[1] = 1;
            d.pt[3] = origin;
            d.f[5..8].* = .{ 125.0 + 50.0 * r3 + 0.40 * ctx.stats.ap, 1.0 + 0.5 * r3, 0 };
            clearBuffMarker(g, e, tgt, K.m_rl);
            addBuffMarker(g, e, tgt, K.m_rl, 4.0, 0);
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        3 => if (ctx.dist <= ctx.a.range * 0.95 and (ctx.ehp.hp < ctx.ehp.max * 0.9 or my_hp.hp < my_hp.max * 0.7)) ctx.cast(ctx.tp) else false,
        0 => if (ctx.dist > 200) c.aiLead(ctx, ctx.a.range * 0.92, ctx.dist / K.q_spd) else false,
        1 => if (ctx.dist <= 350 or my_hp.hp < my_hp.max * 0.8) ctx.cast(ctx.p) else false,
        2 => c.aiSelf(ctx, ctx.a.range * 0.9),
        else => false,
    };
}

const expect = c.std.testing.expect;
const eq = c.std.testing.expectEqual;
fn punch(r: *c.Rig, dur: f32) void {
    r.attack(r.foe);
    r.run(dur);
    r.stop();
}
fn watch(r: *c.Rig, dur: f32, area_name: ?[]const u8, need_static: ?bool) usize {
    var res: usize = 0;
    const end = r.g.time + dur;
    while (r.g.time < end) {
        r.g.events.clearRetainingCapacity();
        r.tick();
        if (area_name) |nm| for (r.g.events.items) |ev| {
            res += @intFromBool(ev == .area and c.std.mem.eql(u8, ev.area.a.name, nm));
        };
        if (need_static) |ns| res = for (r.g.fields.list) |f| {
            if (f.kind == .tether and f.owner.eql(r.me) and f.tag == K.tag_qp and f.slot == 0 and (!ns or f.static_target) and !f.resolve_pull) break @as(usize, 1);
        } else res;
    }
    return res;
}

test "nautilus P Q W E R" {
    var r = try c.Rig.init(.nautilus);
    defer r.deinit();
    r.maxFoe();
    const h = c.hero(r.g, r.me).?;
    r.foeAt(6520, 7000);
    r.run(0.05);
    r.fullMp();
    const hp_p = r.foeHp(r.foe);
    punch(&r, 0.6);
    try expect(r.foeHp(r.foe) < hp_p and r.hasBuff(r.foe, .knockup));
    r.run(1.7);
    try expect(!r.hasBuff(r.foe, .knockup));
    punch(&r, 0.6);
    try expect(!r.hasBuff(r.foe, .knockup));
    r.run(4.2);
    punch(&r, 0.6);
    try expect(r.hasBuff(r.foe, .knockup));
    const dummy = r.g.w.spawnWith(.{ .pos = c.comp.Position{ .p = .{ .x = 6580, .y = 7080 }, .prev = .{ .x = 6580, .y = 7080 } }, .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35.7 }, .health = c.comp.Health{ .hp = 2000, .max = 2000 }, .stats = c.data.Stats{ .hp = 2000, .ms = 0 }, .buffs = c.comp.Buffs{} });
    r.tick();
    r.run(1.6);
    r.fullMp();
    try eq(@as(f32, 0), def.abilities[1].windup);
    const dummy_hp0 = r.foeHp(dummy);
    r.cast(1, r.myPos());
    r.run(0.25);
    var has_w = false;
    for (r.g.fields.list) |f| has_w = has_w or (f.kind == .ground_zone and f.owner.eql(r.me) and f.tag == K.tag_w and f.slot == 1 and f.follow_owner);
    try expect(c.hp(r.g, r.me).?.shield > 150 and has_w and h.kit.dyn.u[4] == 4);
    punch(&r, 1.25);
    try expect(r.foeHp(dummy) < dummy_hp0);
    r.g.w.kill(dummy);
    r.tick();
    r.foeAt(6650, 7000);
    const foe_hp_e = r.foeHp(r.foe);
    r.cast(2, r.myPos());
    try eq(@as(usize, 3), watch(&r, 0.95, def.abilities[2].name, null));
    try expect(r.foeHp(r.foe) < foe_hp_e and r.hasBuff(r.foe, .slow));
    r.run(2.0);
    r.foeAt(7000, 7000);
    const foe_hp_r = r.foeHp(r.foe);
    r.cast(3, .{ .x = 7000, .y = 7000 });
    try eq(@as(usize, 1), watch(&r, 1.4, def.abilities[3].name, null));
    try expect(r.foeHp(r.foe) < foe_hp_r and r.hasBuff(r.foe, .knockup));
    r.meAt(6400, 7000);
    r.foeAt(7000, 7000);
    c.hp(r.g, r.foe).?.hp = c.hp(r.g, r.foe).?.max;
    r.fullMp();
    h.cd[0] = 0;
    const foe_hp_q = r.foeHp(r.foe);
    r.cast(0, .{ .x = 7000, .y = 7000 });
    try expect(watch(&r, 1.0, null, false) == 1 and r.foeHp(r.foe) < foe_hp_q and r.myPos().x > 6450 and r.foePos().x < 6950);
    r.run(10.5);
    r.fullMp();
    const wpts = find_wall: for (0..16) |ang| {
        const dir = c.Vec2.fromAngle(@as(f32, @floatFromInt(ang)) * c.std.math.pi * 0.125);
        var d: f32 = 150;
        while (d < 3000) : (d += 60) {
            const wp = c.Vec2.init(6400, 7000).add(dir.mul(d));
            const sp = wp.sub(dir.mul(240));
            if (!r.g.nav.walkable(wp) and r.g.nav.walkable(sp) and r.g.nav.walkable(wp.sub(dir.mul(120)))) break :find_wall .{ sp, wp };
        }
    } else return error.TestUnexpectedResult;
    r.meAt(wpts[0].x, wpts[0].y);
    const mp0 = h.mp;
    r.cast(0, wpts[1]);
    try expect(watch(&r, 0.8, null, true) == 1 and h.mp > mp0 - 45.0 and h.cd[0] < 6.0);
}
