const c = @import("common.zig");

const K = .{ .gloom_dur = @as(f32, 6.0), .q_slow = @as(f32, 600.0), .w_rad = @as(f32, 475.0), .e_delay = @as(f32, 0.50), .e_rad = @as(f32, 225.0), .r_w = @as(f32, 65.0), .r_win = @as(f32, 4.0), .gloom_val = @as(f32, 10.0), .r_val = @as(f32, 40.0) };
const gloom_f = [3]usize{ 2, 3, 6 };

pub const def: c.data.HeroDef = .{
    .name = "薇古丝",
    .title = "愁云使者",
    .role = "法师",
    .lore = "对热闹与激情厌倦透顶的约德尔法师，操控名为【暗影】的实体痛击一切冲向她的人。",
    .passive = .{ "沮丧与晦暗", "周期性获得【沮丧】强化下一次基础技能，击飞并恐惧敌人；技能E与附近位移的敌人会被标记【晦暗】，普攻或Q/W可引爆造成额外魔法伤害并返还25%沮丧冷却。" },
    .base = .{ .hp = 590, .mp = 490, .hp_regen = 6.5, .mp_regen = 8.0, .ad = 54, .armor = 23, .mr = 28, .attack_speed = 0.669, .ms = 335, .range = 550 },
    .per = .{ .hp = 104, .mp = 26, .hp_regen = 0.6, .mp_regen = 0.8, .ad = 2.8, .armor = 4.4, .mr = 1.3, .as_pct = 0.015 },
    .projectile_speed = 1600,
    .visual_base = .mordekaiser,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .zhonyas, .rabadons, .void_staff },
    .abilities = .{
        .{ .name = "迷雾之风", .desc = "向前方发射迷雾冲击波造成魔法伤害，飞行 500 单位后大幅加速。", .kind = .special, .style = .bolt_magic, .cd = 8, .cd_per = 1, .mana = 45, .dmg = 70, .dmg_per = 45, .ap = 0.70, .dtype = .magic, .range = 1200, .radius = 65, .speed = K.q_slow, .pierce = true, .windup = 0.20, .recover = 0.10 },
        .{ .name = "个人空间", .desc = "发出惊叫获得护盾，并对周围 475 范围内敌人造成魔法伤害。", .kind = .special, .style = .buff_shield, .cd = 16, .cd_per = 1, .mana = 75, .dmg = 80, .dmg_per = 40, .ap = 0.30, .dtype = .magic, .range = K.w_rad, .radius = K.w_rad, .shield = 50, .shield_per = 25, .windup = 0.15, .recover = 0.10 },
        .{ .name = "阴森之暗", .desc = "向目标位置投掷暗影，落地后造成魔法伤害、减速并标记【晦暗】。", .kind = .special, .style = .zone_magic, .cd = 13, .mana = 70, .dmg = 50, .dmg_per = 20, .ap = 0.40, .dtype = .magic, .range = 800, .radius = K.e_rad, .windup = 0.25, .recover = 0.10 },
        .{ .name = "暗影冲刺", .desc = "发射暗影标记命中的首位敌方英雄，可再次施放冲刺至目标处造成处决魔法伤害；参与击杀后刷新冷却。", .kind = .special, .style = .ult_burst, .cd = 140, .cd_per = 20, .mana = 100, .dmg = 75, .dmg_per = 50, .ap = 0.20, .dtype = .magic, .range = 2000, .radius = K.r_w, .speed = 1600.0, .windup = 0.25, .recover = 0.10 },
    },
};

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    const sp = c.spellbook.resolveSlot(h, slot);
    return switch (slot) {
        0 => c.manaLinear(sp.rank, 45.0, 5.0),
        2 => c.manaLinear(sp.rank, 70.0, 10.0),
        else => sp.def.mana,
    };
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    const d = c.dyn(h);
    if (slot != 3 or !d.recast.active()) return false;
    const tgt = d.ent[3];
    if (tgt.isNone() or g.aliveUnit(tgt) == null) return false;
    const pos = c.posOf(g, e);
    const tp = c.posOf(g, tgt);
    killSlotProj(g, e, 3);
    _ = c.dashUnit(g, e, .{ .cursor = tp, .range = tp.dist(pos) + 120.0, .speed = 2400.0, .slot = 255, .wall_mode = .free, .hide_body = true });
    g.emit(.{ .release = .{ .src = e, .slot = 3, .p = pos, .dir = tp.sub(pos).angle(), .a = &def.abilities[3], .variant = 2 } });
    d.u[4] = 1;
    d.f[5] = 6.0;
    d.recast.reset();
    return true;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const dir = c.dirTo(pos, ctx.cursor);
    const u = c.unit(g, e) orelse return;
    switch (ctx.slot) {
        0 => {
            d.u[0] = @intFromBool(consumeDoom(h));
            _ = c.spawnLinear(g, e, ctx.cursor, &def.abilities[0], ctx.dmg, .{ .start = pos.add(dir.mul(u.radius)), .dir = dir, .speed = K.q_slow, .range = ctx.spell.def.range, .width = ctx.spell.def.radius, .dtype = .magic, .pierce = true, .color = c.style.moon });
        },
        1 => {
            c.shieldUnit(g, e, c.manaLinear(ctx.spell.rank, 50.0, 25.0) + 0.75 * ctx.stats.ap, 2.5);
            const doom = consumeDoom(h);
            g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = K.w_rad, .a = &def.abilities[1], .src = e } });
            for (c.effect.queryCircle(g, e, c.teamOf(g, e), pos, K.w_rad, .{}).slice()) |dst| {
                if (c.kits.realmIsolated(g, e, dst)) continue;
                g.hit(.{ .src = e, .dst = dst, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .buff_shield });
                if (doom) applyDoomCc(g, e, pos, dst);
                tryDetonateGloom(g, e, h, ctx.stats, dst);
            }
        },
        2 => {
            const dist = @min(pos.dist(ctx.cursor), ctx.spell.def.range);
            d.pt[0] = pos.add(dir.mul(dist));
            d.f[1] = K.e_delay;
            d.u[1] = @intFromBool(consumeDoom(h));
            d.u[3] = ctx.spell.rank;
            g.fields.clearSlot(g, e, 2);
            if (c.spawnZone(g, e, d.pt[0], K.e_rad, K.e_delay, .{ .slot = 2, .charge_dur = K.e_delay })) |f| f.dir = dir.angle();
            if (dist > 30.0) _ = c.spawnLinear(g, e, ctx.cursor, &def.abilities[2], 0, .{ .start = pos.add(dir.mul(u.radius)), .dir = dir, .speed = dist / K.e_delay, .range = dist, .width = 30.0, .dtype = .magic, .flags = .{}, .blockable = false, .reflectable = false, .no_collide = true, .color = c.style.moon, .vfx_slot = 2 });
        },
        3 => {
            const r_rank = @max(1, ctx.spell.rank);
            const r_range = 2000.0 + 500.0 * @as(f32, @floatFromInt(r_rank - 1));
            markBuff(g, e, d.ent[3], K.r_val, 0);
            d.ent[3] = .none;
            killSlotProj(g, e, 3);
            const start = pos.add(dir.mul(u.radius));
            d.pt[1..3].* = .{ start, dir };
            d.f[4..6].* = .{ r_range, 0 };
            d.u[2] = 1;
            d.u[4] = 0;
            d.u[5] = r_rank;
            _ = c.spawnLinear(g, e, ctx.cursor, &def.abilities[3], 0, .{ .start = start, .dir = dir, .speed = 1600.0, .range = r_range, .width = K.r_w, .dtype = .magic, .flags = .{}, .blockable = false, .reflectable = false, .no_collide = true, .color = c.style.moon, .vfx_slot = 3 });
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const st = c.st(g, e).?.*;
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    if (h.cast.slot < 4 and h.cast.t > 0) {
        if (d.u[6] != h.cast.slot + 1) {
            d.u[6] = h.cast.slot + 1;
            const ab = &def.abilities[h.cast.slot];
            const dir = c.dirTo(pos, h.cast.at);
            const start = pos.add(dir.mul(c.radiusOf(g, e)));
            if (h.cast.slot == 1 or h.cast.slot == 2) g.fx(if (h.cast.slot == 1) pos else pos.add(dir.mul(@min(pos.dist(h.cast.at), ab.range))), .{ .kind = .telegraph_ring, .dur = h.cast.t + c.dt + if (h.cast.slot == 2) K.e_delay else 0, .radius = if (h.cast.slot == 1) K.w_rad else K.e_rad, .team = team, .color = if (h.cast.slot == 1) c.style.vfx_pal.aqua else c.style.vfx_pal.violet }) else {
                const rr = if (h.cast.slot == 0) ab.range else 2000.0 + 500.0 * @as(f32, @floatFromInt(@max(1, h.rank[3]) - 1));
                g.fx(start, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = rr, .width = ab.radius, .dir = dir.angle(), .to = start.add(dir.mul(rr)), .team = team, .color = if (h.cast.slot == 0) c.style.vfx_pal.violet else c.style.vfx_pal.magenta });
            }
        }
    } else d.u[6] = 0;
    c.tickDown(&d.f[0], c.dt);
    c.tickDown(&d.f[7], c.dt);
    const w5 = c.tickWindow(&d.f[5]);
    if ((d.recast.tick(c.dt) != null or w5) and !d.recast.active() and d.u[4] == 0 and d.f[5] <= 0) {
        markBuff(g, e, d.ent[3], K.r_val, 0);
        d.ent[3] = .none;
    }
    for (gloom_f, 0..) |fi, i| if (c.tickWindow(&d.f[fi])) {
        if (!d.ent[i].isNone()) markBuff(g, e, d.ent[i], K.gloom_val, 0);
        d.ent[i] = .none;
    };
    if (d.f[7] <= 0) for (g.heroes[1 - team]) |fe| {
        if (!g.aimable(fe, team) or c.posOf(g, fe).dist(pos) > 1000.0) continue;
        if (c.mov(g, fe)) |fm| if (fm.dash_t > 0) {
            addGloomMark(g, e, d, fe);
            d.f[7] = 1.5;
        };
    };
    var has_q_proj = false;
    var pq = g.w.query(&.{.proj});
    while (pq.next()) |r| {
        const p = r.get(.proj);
        if (p.src.eql(e) and p.ability == &def.abilities[0]) {
            has_q_proj = true;
            if (p.max_range - p.left >= 500.0) {
                p.speed = 2200.0;
                p.vfx_variant = 1;
            }
        }
    }
    if (!has_q_proj) d.u[0] = 0;
    if (c.tickWindow(&d.f[1])) {
        g.fields.clearSlot(g, e, 2);
        const ep = d.pt[0];
        const doom = d.u[1] == 1;
        d.u[1] = 0;
        const r_f: f32 = @floatFromInt(@max(1, d.u[3]) - 1);
        killSlotProj(g, e, 2);
        g.emit(.{ .area = .{ .p = ep, .dir = 0, .radius = K.e_rad, .a = &def.abilities[2], .src = e } });
        for (c.effect.queryCircle(g, e, team, ep, K.e_rad, .{}).slice()) |dst| {
            if (c.kits.realmIsolated(g, e, dst)) continue;
            g.hit(.{ .src = e, .dst = dst, .amount = 50.0 + 20.0 * r_f + (0.40 + 0.05 * r_f) * st.ap, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .zone_magic });
            _ = c.applyCc(g, e, dst, .slow, 2.0, 0.30 + 0.05 * r_f);
            if (doom) applyDoomCc(g, e, ep, dst);
            addGloomMark(g, e, d, dst);
        }
    }
    if (d.u[2] == 1) stepR1Missile(g, e, h, st, team);
    if (d.u[4] == 1) {
        const m = c.mov(g, e);
        const tgt = d.ent[3];
        if ((if (m) |mv| mv.dash_t <= 0 else true) or (!tgt.isNone() and g.aliveUnit(tgt) != null and pos.dist(c.posOf(g, tgt)) <= 120.0)) {
            d.u[4] = 0;
            if (m) |mv| mv.dash_t = 0;
            if (!tgt.isNone()) markBuff(g, e, tgt, K.r_val, 0);
            if (!tgt.isNone() and g.aliveUnit(tgt) != null) {
                g.hit(.{ .src = e, .dst = tgt, .amount = 150.0 + 100.0 * @as(f32, @floatFromInt(@max(1, d.u[5]) - 1)) + 0.50 * st.ap, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .ult_burst });
                g.emit(.{ .area = .{ .p = c.posOf(g, tgt), .dir = 0, .radius = 220, .a = &def.abilities[3], .src = e, .variant = 2 } });
            }
        }
    }
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (tu.kind.structure() or flags.proc) return;
    const st = c.st(g, src).?.*;
    if (flags.basic) return tryDetonateGloom(g, src, h, st, dst);
    if (flags.ability) {
        if (c.dyn(h).u[0] == 1) applyDoomCc(g, src, c.posOf(g, src), dst);
        tryDetonateGloom(g, src, h, st, dst);
    }
}
fn clearRActive(g: *c.Game, e: c.Entity, d: *c.kits.DynState) void {
    markBuff(g, e, d.ent[3], K.r_val, 0);
    d.ent[3] = .none;
    d.recast.reset();
    d.f[5] = 0;
    d.u[4] = 0;
}
pub fn onHeroTakedown(g: *c.Game, killer: c.Entity, victim: c.Entity) void {
    const h = c.hero(g, killer) orelse return;
    const d = c.dyn(h);
    if (!d.ent[3].isNone() and d.ent[3].eql(victim) and (d.recast.active() or d.f[5] > 0 or d.u[4] == 1)) {
        clearRActive(g, killer, d);
        h.cd[3] = 0;
    }
}
pub fn onDeath(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    g.fields.clearSlot(g, e, 2);
    killSlotProj(g, e, 2);
    stopR1(g, e, d);
    clearRActive(g, e, d);
    d.u[6] = 0;
    d.f[1] = 0;
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    return switch (ctx.slot) {
        1 => c.aiTarget(ctx, K.w_rad * 0.92),
        2, 0 => c.aiLead(ctx, ctx.a.range * 0.92, 0.20),
        3 => blk: {
            const d = c.dynConst(ctx.h);
            if (ctx.ehp.hp >= ctx.ehp.max * 0.75) break :blk false;
            if (d.recast.active() and !d.ent[3].isNone() and ctx.g.aliveUnit(d.ent[3]) != null) break :blk ctx.cast(ctx.tp);
            break :blk c.aiLead(ctx, (2000.0 + 500.0 * @as(f32, @floatFromInt(@max(1, ctx.h.rank[3]) - 1))) * 0.85, 0.15);
        },
        else => false,
    };
}
fn doomCooldown(level: u8) f32 {
    return if (level >= 16) 16.0 else if (level >= 11) 19.0 else if (level >= 6) 22.0 else 25.0;
}
fn consumeDoom(h: *c.comp.Hero) bool {
    const d = c.dyn(h);
    if (d.f[0] > 0) return false;
    d.f[0] = doomCooldown(h.level);
    return true;
}
fn applyDoomCc(g: *c.Game, src: c.Entity, origin: c.Vec2, dst: c.Entity) void {
    _ = c.applyCc(g, src, dst, .knockup, 0.15, 0);
    _ = c.applyCc(g, src, dst, .fear, 1.0, 0);
    c.displaceUnit(g, dst, origin, 50.0);
}
fn isMark(bx: c.comp.Buff, src: c.Entity, val: f32) bool {
    return bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - val) < 0.02;
}
fn markBuff(g: *c.Game, src: c.Entity, dst: c.Entity, val: f32, dur: f32) void {
    if (dst.isNone()) return;
    const bf = c.buf(g, dst) orelse return;
    var changed = false;
    for (&bf.list) |*bx| if (isMark(bx.*, src, val)) {
        bx.* = .{};
        changed = true;
    };
    if (changed) bf.settle();
    if (dur > 0) bf.add(.{ .kind = .stats, .value = val, .time = dur, .src = src });
}
fn killSlotProj(g: *c.Game, src: c.Entity, slot: u8) void {
    var pq = g.w.query(&.{.proj});
    while (pq.next()) |r| if (r.get(.proj).src.eql(src) and r.get(.proj).vfx_slot == slot) g.w.kill(r.e);
}
fn stopR1(g: *c.Game, e: c.Entity, d: *c.kits.DynState) void {
    killSlotProj(g, e, 3);
    d.u[2] = 0;
    d.f[4] = 0;
}
fn setGloomSlot(g: *c.Game, owner: c.Entity, d: *c.kits.DynState, idx: usize, dst: c.Entity) void {
    d.ent[idx] = dst;
    d.f[gloom_f[idx]] = K.gloom_dur;
    markBuff(g, owner, dst, K.gloom_val, K.gloom_dur);
}
fn addGloomMark(g: *c.Game, owner: c.Entity, d: *c.kits.DynState, dst: c.Entity) void {
    var empty: ?usize = null;
    var best: usize = 0;
    var best_score: f32 = 1e9;
    for (gloom_f, 0..) |fi, i| {
        if (d.ent[i].eql(dst)) return setGloomSlot(g, owner, d, i, dst);
        if (empty == null and (d.ent[i].isNone() or g.aliveUnit(d.ent[i]) == null or d.f[fi] <= 0)) empty = i;
        const sc = (if (g.w.has(d.ent[i], .hero)) @as(f32, 100.0) else 0.0) + d.f[fi];
        if (sc < best_score) {
            best_score = sc;
            best = i;
        }
    }
    if (empty) |ei| return setGloomSlot(g, owner, d, ei, dst);
    markBuff(g, owner, d.ent[best], K.gloom_val, 0);
    setGloomSlot(g, owner, d, best, dst);
}
fn tryDetonateGloom(g: *c.Game, src: c.Entity, h: *c.comp.Hero, st: c.data.Stats, dst: c.Entity) void {
    const d = c.dyn(h);
    for (gloom_f, 0..) |fi, i| if (d.ent[i].eql(dst) and d.f[fi] > 0) {
        d.f[fi] = 0;
        d.ent[i] = .none;
        markBuff(g, src, dst, K.gloom_val, 0);
        g.hit(.{ .src = src, .dst = dst, .amount = c.effect.levelLerp(h.level, 30.0, 180.0) + 0.25 * st.ap, .dtype = .magic, .flags = .{ .proc = true }, .style = .ult_burst });
        d.f[0] = @max(0.0, d.f[0] - doomCooldown(h.level) * 0.25);
        return;
    };
}
fn stepR1Missile(g: *c.Game, e: c.Entity, h: *c.comp.Hero, st: c.data.Stats, team: u8) void {
    const d = c.dyn(h);
    const from = d.pt[1];
    const step = @min(1600.0 * c.dt, d.f[4]);
    const next_p = from.add(d.pt[2].mul(step));
    if (g.fields.checkProjectile(team, from, next_p, K.r_w)) |hit| if (hit.kind == .block_proj or hit.kind == .intercept_first_proj) {
        g.emit(.{ .proj_interact = .{ .p = from, .src = e, .dst = hit.field_owner, .kind = if (hit.kind == .block_proj) .block else .intercept } });
        return stopR1(g, e, d);
    };
    var hit_hero: c.Entity = .none;
    var best_proj: f32 = c.std.math.floatMax(f32);
    for (g.heroes[1 - team]) |fe| {
        const fu = c.unit(g, fe) orelse continue;
        const fp = c.posOf(g, fe);
        if (!g.targetable(fe, team) or c.kits.realmIsolated(g, e, fe) or c.Vec2.segDist(fp, from, next_p) > K.r_w + fu.radius) continue;
        const along = fp.sub(from).dot(d.pt[2]);
        if (along < best_proj) {
            best_proj = along;
            hit_hero = fe;
        }
    }
    if (!hit_hero.isNone()) {
        const r_rank = @max(1, d.u[5]);
        stopR1(g, e, d);
        d.ent[3] = hit_hero;
        d.f[5] = 6.0;
        d.recast.arm(def.abilities[3].cooldown(r_rank, st), K.r_win, 2);
        markBuff(g, e, hit_hero, K.r_val, K.r_win + 0.5);
        g.emit(.{ .area = .{ .p = c.posOf(g, hit_hero), .dir = d.pt[2].angle(), .radius = 140, .a = &def.abilities[3], .src = e, .variant = 1 } });
        g.hit(.{ .src = e, .dst = hit_hero, .amount = 75.0 + 50.0 * @as(f32, @floatFromInt(r_rank - 1)) + 0.20 * st.ap, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .ult_burst });
        return;
    }
    d.pt[1] = next_p;
    d.f[4] -= step;
    if (d.f[4] <= 0) return stopR1(g, e, d);
    var pq = g.w.query(&.{ .proj, .pos });
    while (pq.next()) |r| if (r.get(.proj).src.eql(e) and r.get(.proj).vfx_slot == 3) {
        r.get(.pos).p = next_p;
    };
}

fn hasMarkBuff(g: *c.Game, src: c.Entity, dst: c.Entity, val: f32) bool {
    const bf = c.buf(g, dst) orelse return false;
    for (bf.list) |bx| if (isMark(bx, src, val)) return true;
    return false;
}
fn qProj(r: *const c.Rig) ?*c.comp.Projectile {
    var q = r.g.w.query(&.{.proj});
    while (q.next()) |pr| if (pr.get(.proj).src.eql(r.me) and pr.get(.proj).ability == &def.abilities[0]) return pr.get(.proj);
    return null;
}

test "vex kit" {
    const exp = c.std.testing.expect;
    var r = try c.Rig.init(.vex);
    defer r.deinit();
    r.maxFoe();
    r.fullMp();
    r.foeAt(6650, 7000);
    const h = c.hero(r.g, r.me).?;
    try exp(c.dynConst(h).f[0] <= 0);
    var hp0 = r.foeHp(r.foe);
    r.cast(2, r.foePos());
    r.run(0.35);
    try exp(r.hasFx(.telegraph_ring) and for (r.g.fields.list) |f| {
        if (f.kind == .ground_zone and f.owner.eql(r.me) and f.slot == 2) break true;
    } else false);
    r.run(0.50);
    try exp(c.dynConst(h).f[0] > 10.0 and r.foeHp(r.foe) < hp0 and r.hasBuff(r.foe, .fear) and c.dynConst(h).ent[0].eql(r.foe) and hasMarkBuff(r.g, r.me, r.foe, K.gloom_val));
    const cd0 = c.dynConst(h).f[0];
    r.attack(r.foe);
    r.run(1.0);
    try exp(c.dynConst(h).f[0] < cd0 - 2.0 and !hasMarkBuff(r.g, r.me, r.foe, K.gloom_val));
    r.stop();
    r.foeAt(6600, 7000);
    hp0 = r.foeHp(r.foe);
    r.cast(1, r.myPos());
    r.tick();
    try exp(r.hasFx(.telegraph_ring));
    r.run(0.25);
    try exp(c.hp(r.g, r.me).?.shield > 0 and r.foeHp(r.foe) < hp0);
    r.run(0.15);
    r.cast(0, .{ .x = 7600, .y = 7000 });
    r.run(0.25);
    const p1 = qProj(&r) orelse return error.TestUnexpectedResult;
    try exp(p1.speed < 1000.0 and p1.vfx_variant == 0);
    r.run(0.85);
    if (qProj(&r)) |p2| try exp(p2.speed > 1500.0 and p2.vfx_variant == 1);
    r.foeAt(7200, 7000);
    c.hp(r.g, r.foe).?.hp = 200.0;
    r.cast(3, r.foePos());
    r.run(0.85);
    if (r.g.aliveUnit(r.foe) != null and c.dynConst(h).recast.active()) {
        try exp(hasMarkBuff(r.g, r.me, r.foe, K.r_val));
        r.cast(3, r.foePos());
        r.run(0.60);
    }
    try exp(r.g.aliveUnit(r.foe) == null and h.cd[3] == 0);
}
