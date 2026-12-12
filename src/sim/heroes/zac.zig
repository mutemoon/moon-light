const c = @import("common.zig");

const K = .{ .fq = @as(usize, 0), .fec = @as(usize, 1), .feku = @as(usize, 2), .fed = @as(usize, 3), .frt = @as(usize, 4), .frb = @as(usize, 5), .frv = @as(usize, 6), .fcs = @as(usize, 7), .uqs = @as(usize, 0), .uqr = @as(usize, 1), .ues = @as(usize, 2), .urb = @as(usize, 3), .urr = @as(usize, 4), .urv = @as(usize, 5), .upc = @as(usize, 6), .chunk = @as(u8, 88), .blob = @as(u8, 77), .e_dur = @as(f32, 1.00), .r_iv = @as(f32, 0.82), .r_dur = @as(f32, 2.50), .p_cd = @as(f32, 300.0) };

pub const def: c.data.HeroDef = .{
    .name = "扎克",
    .title = "扎克",
    .role = "坦克 / 战士",
    .lore = "祖安生化炼金实验诞生的魔像，可分裂重组、以弹弓般的躯体突袭战场。",
    .passive = .{ "细胞分裂", "技能命中敌人会掉落黏液碎片，拾取回复生命并减少 W 1 秒冷却；受到致命伤害时分裂为 4 个细胞体，4-8 秒后若有细胞体存活则复活。" },
    .base = .{ .hp = 615, .mp = 0, .hp_regen = 8.0, .mp_regen = 0, .ad = 60, .armor = 33, .mr = 32, .attack_speed = 0.736, .ms = 340, .range = 175 },
    .per = .{ .hp = 109, .mp = 0, .hp_regen = 0.8, .mp_regen = 0, .ad = 3.4, .armor = 4.7, .mr = 2.05, .as_pct = 0.016 },
    .projectile_speed = 0,
    .resource = .none,
    .skill_order = .{ 2, 1, 0 },
    .build = &.{ .ionian_boots, .sunfire_aegis, .spirit_visage, .unending_despair, .jaksho, .thornmail },
    .abilities = .{
        .{ .name = "拉伸打击", .desc = "消耗 8% 当前生命，伸出双臂命中目标造成 60/90/120/150/180 (+30% AP) 魔法伤害与 40% 减速，并将敌人拉近。", .kind = .special, .style = .bolt_magic, .cd = 14.0, .cd_per = 1.5, .mana = 0, .dmg = 60, .dmg_per = 30, .ap = 0.30, .dtype = .magic, .range = 800, .radius = 55, .speed = 1800, .cc = .slow, .cc_amt = 0.40, .cc_dur = 1.0, .windup = 0.25, .recover = 0.08 },
        .{ .name = "不稳定物质", .desc = "消耗 4% 当前生命，在周围 350 范围爆炸造成 40/50/60/70/80 (+4-8% 目标最大生命值) 魔法伤害；拾取碎片可减少 1 秒冷却。", .kind = .special, .style = .zone_magic, .cd = 5.0, .cd_per = 0, .mana = 0, .dmg = 40, .dmg_per = 10, .dtype = .magic, .range = 350, .radius = 350, .windup = 0.0, .recover = 0.0 },
        .{ .name = "弹性弹弓", .desc = "消耗 4% 当前生命蓄力后越墙弹射（射程 1200-1800），落地造成 60/105/150/195/240 (+80% AP) 魔法伤害并击飞 0.5-1 秒。", .kind = .special, .style = .dash_strike, .cd = 22.0, .cd_per = 3.0, .mana = 0, .dmg = 60, .dmg_per = 45, .ap = 0.80, .dtype = .magic, .range = 1800, .radius = 260, .speed = 1800, .cc = .knockup, .cc_dur = 0.8, .windup = 0.0, .recover = 0.05 },
        .{ .name = "弹跳!", .desc = "在 2.5 秒内连续弹跳 4 次，首跳造成 120/190/260 (+40% AP) 魔法伤害并击飞，后续弹跳各造成半额伤害并减速 20%（总计 300/475/650 + 100% AP）。", .kind = .special, .style = .ult_control, .cd = 120.0, .cd_per = 15.0, .mana = 0, .dmg = 120, .dmg_per = 70, .ap = 0.40, .dtype = .magic, .range = 300, .radius = 300, .cc = .slow, .cc_amt = 0.20, .cc_dur = 1.0, .windup = 0.12, .recover = 0.08 },
    },
};

fn stOrBase(g: *const c.Game, e: c.Entity) c.data.Stats {
    return if (c.st(g, e)) |sp| sp.* else def.base;
}
fn payHealthCost(g: *c.Game, e: c.Entity, frac: f32) void {
    const hp = c.hp(g, e) orelse return;
    if (hp.hp > 1.0) hp.hp = @max(1.0, hp.hp - hp.hp * frac);
}
fn spawnChunk(g: *c.Game, e: c.Entity, h: *c.comp.Hero, near_pos: c.Vec2) void {
    const d = c.dyn(h);
    const hp = c.hp(g, e) orelse return;
    d.f[K.fcs] += 2.1;
    const drop_p = c.kits.clampPos(g, e, g.nav.snap(near_pos.add(c.Vec2.fromAngle(d.f[K.fcs]).mul(165.0))));
    const heal_amt = hp.max * (0.04 + 0.01 * @as(f32, @floatFromInt(h.rank[3])));
    if (g.fields.spawnPickup(e, c.teamOf(g, e), drop_p, 55.0, 8.0, heal_amt, 255, 0.0, K.chunk)) |pidx| {
        g.fields.list[pidx].slot = 1;
        d.u[K.upc] +|= 1;
    }
}
fn stopMob(g: *c.Game, e: c.Entity) void {
    if (c.ord(g, e)) |o| o.* = .{};
    if (c.mov(g, e)) |m| c.movement.stop(m);
}
fn faceOf(g: *const c.Game, e: c.Entity) f32 {
    return if (c.pos(g, e)) |ps| ps.face else 0.0;
}
fn bindTether(g: *c.Game, e: c.Entity, tgt: c.Entity, origin: c.Vec2, rng: f32, dur: f32, slot: u8, p2: ?c.Vec2) void {
    if (g.fields.spawnTether(e, tgt, c.teamOf(g, e), origin, rng, dur, 0, .magic)) |ti| {
        const f = &g.fields.list[ti];
        f.slot = slot;
        f.follow_owner = true;
        f.resolve_pull = false;
        if (p2) |pt| {
            f.p2 = pt;
            f.static_target = true;
        }
    }
}
fn clearQ(g: *c.Game, e: c.Entity, d: *c.kits.DynState) void {
    d.u[K.uqs] = 0;
    d.f[K.fq] = 0;
    d.ent[0] = .none;
    g.fields.clearSlot(g, e, 0);
}
fn triggerCellDivision(g: *c.Game, e: c.Entity, h: *c.comp.Hero) bool {
    const d = c.dyn(h);
    if (d.perm_f > 0 or d.u[K.urv] == 1) return false;
    const u = c.unit(g, e) orelse return false;
    const hp = c.hp(g, e) orelse return false;
    const pos = c.pos(g, e) orelse return false;
    const st = stOrBase(g, e);
    const revive_dur = c.effect.levelLerp(h.level, 8.0, 4.0);
    d.u[K.urv] = 1;
    d.f[K.frv] = revive_dur;
    d.perm_f = K.p_cd;
    d.u[K.uqs] = 0;
    d.u[K.ues .. K.urb + 1].* = .{ 0, 0 };
    d.f[K.frt] = 0;
    d.channel = .{};
    for ([2]u8{ 0, 2 }) |s| g.fields.clearSlot(g, e, s);
    stopMob(g, e);
    u.alive = true;
    h.respawn = 0;
    hp.hp = 1.0;
    hp.shield = 0;
    c.addBuff(g, e, .{ .kind = .stasis, .time = revive_dur, .src = e });
    const blob_hp = @max(80.0, hp.max * 0.12);
    for ([4]f32{ 0.7854, 2.3562, 3.9270, 5.4978 }) |ang| _ = c.summon.spawn(g, .{ .owner = e, .team = u.team, .kind = .soldier, .p = c.kits.clampPos(g, e, g.nav.snap(pos.p.add(c.Vec2.fromAngle(ang).mul(220.0)))), .hp = blob_hp, .ad = 0, .armor = st.armor * 0.5, .mr = st.mr * 0.5, .ms = 90.0, .range = 0, .radius = 35.0, .ttl = revive_dur + 0.5, .tag = K.blob });
    g.fx(pos.p, .{ .kind = .burst, .dur = 0.6, .radius = 250, .color = def.color });
    return true;
}
fn doBounce(g: *c.Game, e: c.Entity, h: *c.comp.Hero, is_first: bool) void {
    const a = &def.abilities[3];
    const full_dmg = 120.0 + 70.0 * @as(f32, @floatFromInt(c.rankIdx(c.dyn(h).u[K.urr], 3))) + 0.40 * stOrBase(g, e).ap;
    const my_pos = c.posOf(g, e);
    const targets = c.effect.queryCircle(g, e, c.teamOf(g, e), my_pos, a.radius, .{});
    for (targets.slice()) |tgt| {
        g.hit(.{ .src = e, .dst = tgt, .amount = if (is_first) full_dmg else full_dmg * 0.5, .dtype = .magic, .flags = .{ .ability = true }, .style = a.style });
        if (is_first) {
            _ = c.applyCc(g, e, tgt, .knockup, 0.6, 0);
            c.displaceUnit(g, tgt, my_pos, 150.0);
        } else _ = c.applyCc(g, e, tgt, .slow, 1.0, 0.20);
    }
    if (targets.len > 0) spawnChunk(g, e, h, my_pos);
    g.emit(.{ .area = .{ .p = my_pos, .dir = faceOf(g, e), .radius = a.radius, .a = a, .src = e, .variant = if (is_first) 1 else 2 } });
}
pub fn canCastDuringDash(_: *const c.comp.Hero, slot: u8) bool {
    return slot == 1;
}
pub fn canCast(_: *c.Game, _: c.Entity, h: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    const d = c.dynConst(h);
    return d.u[K.urv] != 1 and !((d.u[K.ues] > 0 or d.f[K.frt] > 0) and slot != 1);
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (c.dynConst(h).f[K.frt] > 0) s.ms += 110.0;
}
pub fn extraRange(h: *const c.comp.Hero) f32 {
    const d = c.dynConst(h);
    return if (d.u[K.uqs] == 2 and d.f[K.fq] > 0) 125.0 else 0.0;
}
pub fn empoweredAttack(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    const d = c.dynConst(h);
    return d.u[K.uqs] == 2 and d.f[K.fq] > 0;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    const d = c.dyn(h);
    if (d.u[K.uqs] != 2 or d.f[K.fq] <= 0) return .{};
    const slam_dmg = 60.0 + 30.0 * @as(f32, @floatFromInt(c.rankIdx(d.u[K.uqr], 5))) + 0.30 * stOrBase(g, e).ap;
    const my_pos = c.posOf(g, e);
    const t1 = d.ent[0];
    clearQ(g, e, d);
    if (!t1.isNone() and !t1.eql(target) and g.aliveUnit(t1) != null) {
        const p1 = c.posOf(g, t1);
        const p2 = c.posOf(g, target);
        if (p1.dist(p2) <= 1000.0) {
            const mid = p1.add(p2).mul(0.5);
            for ([_]c.Entity{ t1, target }) |yt| {
                bindTether(g, e, yt, my_pos, 1000.0, 0.28, 0, null);
                c.displaceUnit(g, yt, mid, -180.0);
                _ = c.applyCc(g, e, yt, .knockup, 0.5, 0);
            }
            g.hit(.{ .src = e, .dst = t1, .amount = slam_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = def.abilities[0].style });
            g.emit(.{ .area = .{ .p = mid, .dir = p2.sub(p1).angle(), .radius = 180.0, .a = &def.abilities[0], .src = e, .variant = 2 } });
        }
    } else if (!target.isNone()) {
        bindTether(g, e, target, my_pos, 1000.0, 0.22, 0, null);
        c.displaceUnit(g, target, my_pos, -180.0);
        _ = c.applyCc(g, e, target, .slow, 1.0, 0.40);
        const tp = c.posOf(g, target);
        g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(my_pos, tp).angle(), .radius = 140.0, .a = &def.abilities[0], .src = e, .variant = 2 } });
    }
    spawnChunk(g, e, h, c.posOf(g, target));
    return .{ .magic_bonus = slam_dmg, .hit_style = .zone_magic };
}
pub fn blocksDamage(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero, _: c.Entity) bool {
    return c.dynConst(h).u[K.urv] == 1;
}
pub fn untargetable(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return c.dynConst(h).u[K.urv] == 1;
}
pub fn onHurt(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: f32, _: f32, _: c.data.DamageType) void {
    if (c.hp(g, e)) |hp| if (hp.hp <= 0) {
        _ = triggerCellDivision(g, e, h);
    };
}
pub fn onDeath(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    if (triggerCellDivision(g, e, h)) h.deaths -|= 1;
}
pub fn aim(g: *c.Game, e: c.Entity, p: c.Vec2) void {
    const d = c.dyn(c.hero(g, e) orelse return);
    if (d.u[K.ues] != 1) return;
    d.channel.cursor = p;
    d.pt[1] = p;
    if (c.pos(g, e)) |ps| {
        ps.face = c.dirTo(ps.p, p).angle();
        const anchor = ps.p.add(c.Vec2.fromAngle(ps.face).mul(130.0));
        for (&g.fields.list) |*f| if (f.kind == .tether and f.owner.eql(e) and f.slot == 2) {
            f.p2 = anchor;
        };
    }
}
pub fn onChannelEnd(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2, _: c.Entity) void {
    const d = c.dyn(h);
    if (slot != 2 or d.u[K.ues] != 1) return;
    g.fields.clearSlot(g, e, 2);
    const frac = c.std.math.clamp(d.f[K.fec] / K.e_dur, 0.25, 1.0);
    const rk = c.rankIdx(h.rank[2], 5);
    d.f[K.feku] = 0.5 + 0.5 * frac;
    d.f[K.fed] = 60.0 + 45.0 * @as(f32, @floatFromInt(rk)) + 0.80 * stOrBase(g, e).ap;
    if (c.dashUnit(g, e, .{ .cursor = cursor, .range = (1200.0 + 150.0 * @as(f32, @floatFromInt(rk))) * (0.4 + 0.6 * frac), .speed = 1800.0, .slot = 255, .wall_mode = .cross_if_landable, .arc_h = 4.2 })) {
        d.u[K.ues] = 2;
        if (c.mov(g, e)) |m| g.fx(c.posOf(g, e).add(m.dash_vel.mul(m.dash_t)), .{ .kind = .telegraph_ring, .dur = @max(m.dash_t, 0.15), .radius = 260.0, .team = c.teamOf(g, e), .color = def.abilities[2].color });
    } else d.u[K.ues] = 0;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const rk = c.rankIdx(ctx.spell.rank, 5);
    const my_pos = c.posOf(ctx.g, ctx.e);
    switch (ctx.slot) {
        0 => {
            payHealthCost(ctx.g, ctx.e, 0.08);
            d.u[K.uqs] = 1;
            d.u[K.uqr] = @max(1, ctx.spell.rank);
            d.f[K.fq] = 0.6;
            d.ent[1] = c.fireBolt(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, 60.0 + 30.0 * @as(f32, @floatFromInt(rk)) + 0.30 * ctx.stats.ap, 1800.0, 800.0, 55.0, false);
            d.pt[0] = my_pos;
        },
        1 => {
            payHealthCost(ctx.g, ctx.e, 0.04);
            const hits = c.effect.queryCircle(ctx.g, ctx.e, c.teamOf(ctx.g, ctx.e), my_pos, 350.0, .{});
            for (hits.slice()) |tgt| ctx.g.hit(.{ .src = ctx.e, .dst = tgt, .amount = (40.0 + 10.0 * @as(f32, @floatFromInt(rk))) + (0.04 + 0.01 * @as(f32, @floatFromInt(rk))) * (if (c.hp(ctx.g, tgt)) |thp| thp.max else 0.0), .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style });
            if (hits.len > 0) spawnChunk(ctx.g, ctx.e, ctx.h, my_pos);
            ctx.g.emit(.{ .area = .{ .p = my_pos, .dir = faceOf(ctx.g, ctx.e), .radius = 350.0, .a = ctx.spell.def, .src = ctx.e } });
        },
        2 => {
            payHealthCost(ctx.g, ctx.e, 0.04);
            d.u[K.ues] = 1;
            d.f[K.fec] = 0;
            d.pt[1] = ctx.cursor;
            stopMob(ctx.g, ctx.e);
            const face = c.dirTo(my_pos, ctx.cursor).angle();
            if (c.pos(ctx.g, ctx.e)) |ps| ps.face = face;
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 2);
            bindTether(ctx.g, ctx.e, .none, my_pos, 1200.0, K.e_dur + 0.1, 2, my_pos.add(c.Vec2.fromAngle(face).mul(130.0)));
            c.startChannel(ctx.h, 2, K.e_dur, ctx.cursor, .none, false);
        },
        3 => {
            d.u[K.urr] = @max(1, ctx.spell.rank);
            d.f[K.frt] = K.r_dur;
            d.f[K.frb] = 0;
            d.u[K.urb] = 3;
            c.addBuff(ctx.g, ctx.e, .{ .kind = .unstoppable, .time = K.r_dur, .src = ctx.e });
            doBounce(ctx.g, ctx.e, ctx.h, true);
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    var cur_total: u8 = 0;
    var cur_unexpired: u8 = 0;
    for (g.fields.list) |f| if (f.kind == .pickup and f.owner.eql(e) and f.tag == K.chunk) {
        cur_total +|= 1;
        if (f.left > 0.25) cur_unexpired +|= 1;
    };
    if (d.u[K.upc] > cur_total) h.cd[1] = @max(0.0, h.cd[1] - @as(f32, @floatFromInt(d.u[K.upc] - cur_total)) * 1.0);
    d.u[K.upc] = cur_unexpired;
    if (d.u[K.urv] == 1) {
        d.f[K.frv] -= c.dt;
        const pos = c.pos(g, e) orelse return;
        var sq = g.w.query(&.{ .summon, .unit, .order });
        while (sq.next()) |sr| {
            const s = sr.get(.summon);
            if (sr.get(.unit).alive and s.owner.eql(e) and s.tag == K.blob) sr.get(.order).* = .{ .kind = .move, .point = pos.p };
        }
        const alive_blobs = c.summon.countOwned(g, e, K.blob);
        if (alive_blobs == 0 or d.f[K.frv] <= 0) {
            d.u[K.urv] = 0;
            d.f[K.frv] = 0;
            if (c.buf(g, e)) |b| b.remove(.stasis);
            if (alive_blobs == 0) {
                const hp = c.hp(g, e);
                g.hit(.{ .src = if (hp) |p| p.last_src else .none, .dst = e, .amount = (if (hp) |p| p.max else 1000.0) * 10.0, .dtype = .true_damage, .flags = .{ .proc = true } });
            } else {
                if (c.hp(g, e)) |hp| hp.hp = @min(hp.max, hp.max * (0.125 * @as(f32, @floatFromInt(alive_blobs))));
                c.summon.killOldest(g, e, K.blob, 0);
                g.fx(pos.p, .{ .kind = .burst, .dur = 0.5, .radius = 220, .color = def.color });
            }
        }
        return;
    } else c.tickDown(&d.perm_f, c.dt);
    if (d.u[K.uqs] == 1) {
        d.f[K.fq] -= c.dt;
        if (!d.ent[1].isNone()) {
            if (c.pos(g, d.ent[1])) |ppos| d.pt[0] = ppos.p else {
                const hit_tgt = c.nearestEnemy(g, e, d.pt[0], 130.0);
                if (!hit_tgt.isNone() and if (c.hp(g, hit_tgt)) |thp| thp.last_src.eql(e) and thp.last_hit >= g.time - 0.12 else false) {
                    d.u[K.uqs] = 2;
                    d.f[K.fq] = 3.5;
                    d.ent[0] = hit_tgt;
                    const my_pos = c.posOf(g, e);
                    const tp = c.posOf(g, hit_tgt);
                    g.fields.clearSlot(g, e, 0);
                    bindTether(g, e, hit_tgt, my_pos, 1000.0, 3.5, 0, null);
                    c.displaceUnit(g, hit_tgt, my_pos, -100.0);
                    spawnChunk(g, e, h, tp);
                    g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(my_pos, tp).angle(), .radius = 110.0, .a = &def.abilities[0], .src = e, .variant = 1 } });
                } else d.u[K.uqs] = 0;
                d.ent[1] = .none;
            }
        } else if (d.f[K.fq] <= 0) d.u[K.uqs] = 0;
    } else if (d.u[K.uqs] == 2) {
        d.f[K.fq] -= c.dt;
        if (d.f[K.fq] <= 0 or d.ent[0].isNone() or g.aliveUnit(d.ent[0]) == null) clearQ(g, e, d);
    }
    if (d.u[K.ues] == 1) {
        if (!d.channel.active) {
            d.u[K.ues] = 0;
            d.f[K.fec] = 0;
            g.fields.clearSlot(g, e, 2);
        } else d.f[K.fec] += c.dt;
    } else if (d.u[K.ues] == 2) {
        if ((if (c.mov(g, e)) |m| m.dash_t else 0.0) <= 0) {
            d.u[K.ues] = 0;
            const my_pos = c.posOf(g, e);
            const a = &def.abilities[2];
            if (c.circleHit(g, e, my_pos, 260.0, a, d.f[K.fed], .{ .kind = .knockup, .dur = d.f[K.feku] }, .{}) > 0) spawnChunk(g, e, h, my_pos);
            g.emit(.{ .area = .{ .p = my_pos, .dir = faceOf(g, e), .radius = 260.0, .a = a, .src = e } });
        }
    }
    if (d.f[K.frt] > 0) {
        d.f[K.frb] += c.dt;
        while (d.u[K.urb] > 0 and d.f[K.frb] >= K.r_iv) {
            d.f[K.frb] -= K.r_iv;
            d.u[K.urb] -= 1;
            doBounce(g, e, h, false);
        }
        if (c.tickWindow(&d.f[K.frt])) {
            d.u[K.urb] = 0;
            if (c.buf(g, e)) |b| b.remove(.unstoppable);
        }
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    return switch (ctx.slot) {
        2 => c.aiBand(ctx, 320, 1350, ctx.tp.add(ctx.vel.mul(0.25))),
        3 => c.aiSelf(ctx, ctx.a.radius * 0.9),
        0 => c.aiLead(ctx, ctx.a.range * 0.9, 0.2),
        1 => c.aiSelf(ctx, ctx.a.radius * 0.95),
        else => false,
    };
}

fn zacField(r: *const c.Rig, kind: c.field.Kind, slot: u8) ?c.Vec2 {
    for (r.g.fields.list) |f| if (f.kind == kind and f.owner.eql(r.me) and f.slot == slot and (kind == .pickup or (f.left > 0 and !f.resolve_pull and (slot != 2 or f.static_target)))) return f.p;
    return null;
}
fn moveCastZac(r: *c.Rig, mx: f32, fx: f32, fy: f32, slot: u8, sec: f32) void {
    r.meAt(mx, 7000);
    r.foeAt(fx, fy);
    r.cast(slot, r.foePos());
    r.run(sec);
}
test "zac P/Q/W/E/R mechanics" {
    var r = try c.Rig.init(.zac);
    defer r.deinit();
    const expect = c.std.testing.expect;
    r.maxFoe();
    r.run(0.05);
    const h = c.hero(r.g, r.me).?;
    const php = c.hp(r.g, r.me).?;
    const fhp = c.hp(r.g, r.foe).?;
    php.hp = php.max;
    fhp.hp = fhp.max;
    const dummy = r.g.w.spawnWith(.{ .pos = c.comp.Position{ .p = .{ .x = 6560, .y = 7000 }, .prev = .{ .x = 6560, .y = 7000 } }, .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 40 }, .health = c.comp.Health{ .hp = 3000, .max = 3000 }, .stats = c.data.Stats{ .hp = 3000 } });
    const dhp = c.hp(r.g, dummy).?;
    const d_before_w = dhp.hp;
    const hp_before_w = php.hp;
    moveCastZac(&r, 6400, 6900, 7000, 1, 0.2);
    try expect(php.hp < hp_before_w and dhp.hp < d_before_w - 250.0);
    const chunk_p = zacField(&r, .pickup, 1);
    try expect(chunk_p != null);
    const cd_before_pick = h.cd[1];
    r.meAt(chunk_p.?.x, chunk_p.?.y);
    r.run(0.15);
    try expect(h.cd[1] < cd_before_pick - 0.9);
    var pre = fhp.hp;
    moveCastZac(&r, 6400, 6400, 7380, 0, 0.6);
    try expect(fhp.hp < pre and c.kits.empoweredAttack(r.g, r.me) and zacField(&r, .tether, 0) != null);
    r.attack(dummy);
    r.run(1.5);
    r.stop();
    try expect(!c.kits.empoweredAttack(r.g, r.me));
    pre = fhp.hp;
    moveCastZac(&r, 6000, 6800, 7000, 2, 0.25);
    try expect(zacField(&r, .tether, 2) != null);
    r.run(0.90);
    try expect(c.mov(r.g, r.me).?.dash_arc_h > 1.0);
    var fq_e = r.g.w.query(&.{.fx});
    try expect(while (fq_e.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == 260.0) break true;
    } else false);
    r.run(0.6);
    try expect(fhp.hp < pre and r.myPos().dist(r.foePos()) < 350.0);
    pre = fhp.hp;
    moveCastZac(&r, 6800, 6850, 7000, 3, 0.25);
    try expect(r.hasBuff(r.me, .unstoppable));
    r.run(2.4);
    try expect(fhp.hp < pre - 200.0);
    r.meAt(6400, 7000);
    r.g.hit(.{ .src = r.foe, .dst = r.me, .amount = php.max * 5.0, .dtype = .true_damage });
    r.run(0.1);
    try expect(r.g.aliveUnit(r.me) != null and c.summon.countOwned(r.g, r.me, K.blob) == 4 and c.kits.untargetable(r.g, r.me));
    r.run(4.2);
    try expect(r.g.aliveUnit(r.me) != null and !c.kits.untargetable(r.g, r.me) and php.hp > php.max * 0.4 and c.summon.countOwned(r.g, r.me, K.blob) == 0);
}
