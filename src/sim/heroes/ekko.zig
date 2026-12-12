const c = @import("common.zig");

const K = .{ .q_spd = 1650.0, .q_dur = 1.5, .q_r = 175.0, .w_delay = 3.0, .w_r = 375.0, .w_ign = 1.75, .r_dt = 0.90, .r_r = 375.0, .tag = @as(u8, 1) };

pub const def: c.data.HeroDef = .{
    .name = "艾克",
    .title = "时间刺客",
    .role = "刺客",
    .lore = "来自祖安错综复杂小巷的少年天才，能让时间倒流，将每次失误化作反击契机。",
    .passive = .{ "Z型驱动共振", "对同一目标每三次普攻或技能命中会造成额外魔法伤害；对英雄触发时会获得巨幅移速爆发。" },
    .base = .{ .hp = 655, .mp = 280, .hp_regen = 9.0, .mp_regen = 1.6, .ad = 58, .armor = 32, .mr = 32, .attack_speed = 0.688, .ms = 340, .range = 125 },
    .per = .{ .hp = 99, .mp = 70, .hp_regen = 0.9, .mp_regen = 0.8, .ad = 3.0, .armor = 4.2, .mr = 2.05, .as_pct = 0.033 },
    .projectile_speed = 0,
    .visual_base = .fiora,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .rabadons, .zhonyas, .riftmaker, .void_staff },
    .abilities = .{
        .{ .name = "Q", .desc = "掷出时间装置造成魔法伤害，在最大射程展开1.5秒减速场，随后收回并造成更高魔法伤害。", .kind = .special, .style = .bolt_magic, .cd = 9, .cd_per = 0.5, .mana = 50, .dmg = 80, .dmg_per = 15, .ap = 0.30, .dtype = .magic, .range = 1000, .radius = 65, .speed = K.q_spd, .pierce = true, .windup = 0.25, .recover = 0.08 },
        .{ .name = "W", .desc = "被动：普攻对生命值低于30%的目标造成已损失生命值魔法伤害。主动：开启3秒延迟减速领域，身处其中引爆时会为艾克提供护盾并眩晕敌人2.25秒。", .kind = .special, .style = .zone_magic, .cd = 22, .cd_per = 2, .mana = 30, .dtype = .magic, .range = 1600, .radius = K.w_r, .delay = K.w_delay, .windup = 0.25, .recover = 0.08 },
        .{ .name = "E", .desc = "向光标方向突进325码，并强化下一次普攻，使其能闪现至425额外射程内目标身旁造成额外魔法伤害。", .kind = .special, .style = .dash_strike, .cd = 9, .cd_per = 0.5, .mana = 40, .dmg = 50, .dmg_per = 25, .ap = 0.40, .dtype = .magic, .range = 325, .speed = 1150, .windup = 0.05, .recover = 0.05 },
        .{ .name = "R", .desc = "短暂进入不可选中状态，沿时间线回溯4秒，根据近期受到的伤害恢复生命值，并对附近敌人造成巨额魔法伤害。", .kind = .special, .style = .ult_burst, .cd = 110, .cd_per = 30, .mana = 100, .dmg = 200, .dmg_per = 150, .ap = 1.75, .dtype = .magic, .radius = K.r_r, .windup = 0.25, .recover = 0.1 },
    },
};

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot == 3) return 100.0;
    if (slot > 3) return 0.0;
    return c.manaLinear(h.rank[slot], ([3]f32{ 50, 30, 40 })[slot], ([3]f32{ 10, 5, 5 })[slot]);
}
pub fn extraRange(h: *const c.comp.Hero) f32 {
    return if (c.dynConst(h).f[7] > 0) 425 else 0;
}
pub fn empoweredAttack(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[7] > 0;
}
pub fn untargetable(g: *const c.Game, e: c.Entity, h: *const c.comp.Hero) bool {
    return c.unit(g, e).?.alive and h.cast.slot == 3;
}
pub fn onIncomingCc(_: *const c.Game, _: c.Entity, h: *c.comp.Hero, _: c.data.Cc) bool {
    return h.cast.slot == 3;
}
pub fn onHurt(_: *c.Game, _: c.Entity, h: *c.comp.Hero, _: f32, dealt: f32, _: c.data.DamageType) void {
    c.dyn(h).recast.full_cd += dealt;
}
pub fn onDeath(_: *c.Game, _: c.Entity, h: *c.comp.Hero) void {
    c.dyn(h).* = .{};
}
fn getRing(d: *const c.kits.DynState, idx: usize) c.Vec2 {
    const i = idx % 4;
    return if (i < 2) d.pt[2 + i] else c.Vec2.init(d.f[4 + i * 2], d.f[5 + i * 2]);
}
fn setRing(d: *c.kits.DynState, idx: usize, p: c.Vec2) void {
    const i = idx % 4;
    if (i < 2) d.pt[2 + i] = p else {
        d.f[4 + i * 2] = p.x;
        d.f[5 + i * 2] = p.y;
    }
}
fn ensureRingInit(d: *c.kits.DynState, p: c.Vec2) void {
    if ((d.u[7] & 0x80) != 0) return;
    for (0..4) |i| setRing(d, i, p);
    d.u[7] = 0x80;
    d.stacks.timer = K.r_dt;
    d.recast.full_cd = 0;
}
fn ghostDest(d: *const c.kits.DynState) c.Vec2 {
    const idx: usize = d.u[7] & 0x03;
    return getRing(d, idx).lerp(getRing(d, (idx + 1) % 4), c.std.math.clamp(1.0 - d.stacks.timer / K.r_dt, 0.0, 1.0));
}
fn setPassiveMark(g: *c.Game, src: c.Entity, dst: c.Entity, stacks: u8) void {
    const bf = c.buf(g, dst) orelse return;
    for (&bf.list) |*x| if (x.kind == .stats and x.src.eql(src)) {
        if (stacks > 0 and stacks < 3) {
            x.value = @floatFromInt(stacks);
            x.time = 4.0;
        } else {
            x.* = .{};
            bf.settle();
        }
        return;
    };
    if (stacks > 0 and stacks < 3) bf.add(.{ .kind = .stats, .value = @floatFromInt(stacks), .time = 4.0, .src = src });
}
fn clearMarkSlot(d: *c.kits.DynState, i: usize) void {
    d.ent[i] = .none;
    d.u[i] = 0;
    d.f[i] = 0;
}
fn clearQState(g: *c.Game, e: c.Entity, d: *c.kits.DynState) void {
    g.fields.clearSlot(g, e, 0);
    d.u[4] = 0;
    d.f[4] = 0;
}
fn stopAt(g: *c.Game, e: c.Entity, pos: *c.comp.Position, dest: c.Vec2) void {
    pos.p = dest;
    pos.prev = dest;
    if (c.mov(g, e)) |m| c.movement.stop(m);
}
fn snapBackQProj(p: *c.comp.Projectile, dmg: f32) void {
    p.no_collide = false;
    p.speed = 1800;
    p.width = 75;
    p.dmg = dmg;
    p.nhits = 0;
    p.hits = @splat(.none);
    p.vfx_variant = 1;
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const pos = c.pos(g, e).?;
    ensureRingInit(d, pos.p);
    d.recast.full_cd = @max(0.0, d.recast.full_cd * (1.0 - c.dt * 0.25));
    d.stacks.timer -= c.dt;
    if (d.stacks.timer <= 0) {
        d.stacks.timer += K.r_dt;
        const idx: usize = d.u[7] & 0x03;
        setRing(d, idx, pos.p);
        d.u[7] = (d.u[7] & ~@as(u8, 0x03)) | @as(u8, @intCast((idx + 1) % 4));
    }
    d.pt[1] = if (h.rank[3] > 0 and h.cd[3] <= 0) ghostDest(d) else .{};
    if (h.cast.slot == 0 and h.cast.t > 0) {
        if ((d.u[7] & 0x20) == 0) {
            d.u[7] |= 0x20;
            const q_abi = c.abilityOf(h, 0);
            const dir = c.dirTo(pos.p, h.cast.at);
            g.fx(pos.p, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = q_abi.range, .width = q_abi.radius, .dir = dir.angle(), .to = pos.p.add(dir.mul(q_abi.range)), .team = c.teamOf(g, e), .color = c.style.vfx_pal.ice });
        }
    } else d.u[7] &= ~@as(u8, 0x20);
    if (h.cast.slot != 1 and d.u[6] == 0) c.summon.killOldest(g, e, K.tag, 0);
    for (0..4) |i| if (d.u[i] > 0) {
        d.f[i] -= c.dt;
        if (d.f[i] <= 0 or g.aliveUnit(d.ent[i]) == null) {
            if (g.aliveUnit(d.ent[i]) != null) setPassiveMark(g, e, d.ent[i], 0);
            clearMarkSlot(d, i);
        }
    };
    c.tickDown(&d.f[7], c.dt);
    if (d.u[4] >= 1 and d.u[4] <= 3) {
        var found_proj = false;
        var q = g.w.query(&.{ .proj, .pos });
        const q_abi = c.abilityOf(h, 0);
        while (q.next()) |r| {
            const p = r.get(.proj);
            if (!p.src.eql(e) or p.vfx_slot == 1) continue;
            if (p.mode == .boomerang_out) {
                found_proj = true;
                break;
            }
            if (p.mode == .boomerang_back) {
                found_proj = true;
                if (d.u[4] == 3) break;
                const proj_p = r.get(.pos).p;
                if (d.u[4] == 1) {
                    d.u[4] = 2;
                    d.f[4] = K.q_dur;
                    p.speed = 0;
                    p.dmg = 0;
                    p.no_collide = true;
                    p.nhits = @intCast(p.hits.len);
                    g.fields.clearSlot(g, e, 0);
                    _ = c.spawnZone(g, e, proj_p, K.q_r, K.q_dur, .{ .slot = 0, .charge_dur = K.q_dur });
                    g.emit(.{ .area = .{ .p = proj_p, .dir = p.dir.angle(), .radius = K.q_r, .a = q_abi, .src = e, .variant = 0 } });
                } else {
                    const slow_amt = 0.40 + 0.05 * @as(f32, @floatFromInt(d.u[5] -| 1));
                    for (c.effect.queryCircle(g, e, c.teamOf(g, e), proj_p, K.q_r, .{}).slice()) |tgt| _ = c.applyCc(g, e, tgt, .slow, 0.25, slow_amt);
                    if (c.tickWindow(&d.f[4])) {
                        snapBackQProj(p, d.f[5]);
                        g.fields.clearSlot(g, e, 0);
                        g.emit(.{ .area = .{ .p = proj_p, .dir = p.dir.angle(), .radius = K.q_r, .a = q_abi, .src = e, .variant = 1 } });
                        d.u[4] = 3;
                    }
                }
                break;
            }
        }
        if (!found_proj) {
            if (d.u[4] == 3) g.emit(.{ .area = .{ .p = pos.p, .dir = pos.face, .radius = 95, .a = q_abi, .src = e, .variant = 2 } });
            clearQState(g, e, d);
        }
    }
    if (d.u[6] > 0) {
        d.f[6] -= c.dt;
        const w_abi = c.abilityOf(h, 1);
        var clone_pos: ?c.Vec2 = null;
        if (c.summon.findOwned(g, e, K.tag)) |clone_e| {
            if (c.ord(g, clone_e)) |ord| ord.* = .{};
            if (c.pos(g, clone_e)) |cp| {
                clone_pos = cp.p;
                cp.face = c.dirTo(cp.p, d.pt[0]).angle();
            }
        }
        if ((d.u[7] & 0x40) == 0 and d.f[6] <= K.w_delay - 0.65) {
            d.u[7] |= 0x40;
            const orb_start = clone_pos orelse pos.p.sub(c.Vec2.fromAngle(pos.face).mul(40.0));
            const orb_dist = @max(20.0, orb_start.dist(d.pt[0]));
            _ = c.spawnLinear(g, e, d.pt[0], w_abi, 0, .{ .start = orb_start, .dir = c.dirTo(orb_start, d.pt[0]), .speed = orb_dist / 1.10, .range = orb_dist, .width = 30, .blockable = false, .reflectable = false, .no_collide = true, .arc_h = 2.8, .vfx_slot = 1, .color = c.style.vfx_pal.ice });
        }
        if ((d.u[7] & 0x10) == 0 and d.f[6] <= K.w_delay - K.w_ign) {
            d.u[7] |= 0x10;
            g.emit(.{ .area = .{ .p = d.pt[0], .dir = 0, .radius = K.w_r, .a = w_abi, .src = e, .variant = 2 } });
        }
        for (c.effect.queryCircle(g, e, c.teamOf(g, e), d.pt[0], K.w_r, .{}).slice()) |tgt| _ = c.applyCc(g, e, tgt, .slow, 0.25, 0.40);
        if (d.f[6] <= 0) {
            const w_rank = d.u[6];
            d.u[6] = 0;
            d.f[6] = 0;
            g.fields.clearSlot(g, e, 1);
            c.summon.killOldest(g, e, K.tag, 0);
            const inside = pos.p.dist(d.pt[0]) <= K.w_r + c.unit(g, e).?.radius;
            g.emit(.{ .area = .{ .p = d.pt[0], .dir = 0, .radius = K.w_r, .a = w_abi, .src = e, .variant = if (inside) 1 else 0 } });
            if (inside) {
                c.shieldUnit(g, e, 100.0 + 20.0 * @as(f32, @floatFromInt(w_rank -| 1)) + 1.50 * c.st(g, e).?.ap, 2.0);
                _ = c.circleHit(g, e, d.pt[0], K.w_r, w_abi, 0, .{ .kind = .stun, .dur = 2.25 }, .{});
            }
        }
    }
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    var mod: c.kit_api.BasicAttackMod = .{};
    const tu = c.unit(g, target) orelse return mod;
    if (tu.kind.structure()) return mod;
    const st = c.st(g, e).?.*;
    if (h.rank[1] > 0) if (c.hp(g, target)) |thp| if (thp.hp < thp.max * 0.30) {
        var bonus = @max(15.0, (thp.max - thp.hp) * (0.03 + 0.03 * (st.ap / 100.0)));
        if (tu.kind.wild()) bonus = @min(bonus, 150.0);
        mod.magic_bonus += bonus;
    };
    if (c.dynConst(h).f[7] > 0) {
        mod.magic_bonus += 50.0 + 25.0 * @as(f32, @floatFromInt(h.rank[2] -| 1)) + 0.40 * st.ap;
        mod.hit_style = .dash_strike;
    }
    return mod;
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    const d = c.dyn(h);
    if (d.f[7] <= 0) return;
    d.f[7] = 0;
    const tp = c.pos(g, target) orelse return;
    const pos = c.pos(g, e) orelse return;
    const u = c.unit(g, e) orelse return;
    const tu = c.unit(g, target) orelse return;
    const e_abi = c.abilityOf(h, 2);
    const gap = u.radius + tu.radius + 20.0;
    if (pos.p.dist(tp.p) > gap + 20.0) {
        const origin = pos.p;
        const dest = c.kits.clampPos(g, e, g.nav.snap(tp.p.add(c.dirTo(tp.p, origin).mul(gap))));
        const blink_dir = c.dirTo(origin, tp.p).angle();
        stopAt(g, e, pos, dest);
        pos.face = c.dirTo(dest, tp.p).angle();
        g.emit(.{ .area = .{ .p = origin, .dir = blink_dir, .radius = @max(60.0, origin.dist(dest)), .a = e_abi, .src = e, .variant = 1 } });
    } else pos.face = c.dirTo(pos.p, tp.p).angle();
    g.emit(.{ .area = .{ .p = tp.p, .dir = pos.face, .radius = 155, .a = e_abi, .src = e, .variant = 0 } });
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (flags.proc or tu.kind.structure() or (!flags.basic and !flags.ability)) return;
    const d = c.dyn(h);
    var slot: ?usize = null;
    var free: ?usize = null;
    var non_hero: ?usize = null;
    for (0..4) |i| {
        if (d.ent[i].eql(dst)) {
            slot = i;
            break;
        }
        if (d.u[i] == 0 or d.ent[i].isNone()) free = free orelse i else if (tu.kind == .hero and non_hero == null and (c.unit(g, d.ent[i]) == null or c.unit(g, d.ent[i]).?.kind != .hero)) non_hero = i;
    }
    const idx = slot orelse free orelse (if (tu.kind == .hero) (non_hero orelse 0) else return);
    if (!d.ent[idx].eql(dst)) {
        if (g.aliveUnit(d.ent[idx]) != null) setPassiveMark(g, src, d.ent[idx], 0);
        clearMarkSlot(d, idx);
        d.ent[idx] = dst;
    }
    if (d.u[idx] >= 3) return;
    d.u[idx] += 1;
    if (d.u[idx] < 3) {
        d.f[idx] = 4.0;
        setPassiveMark(g, src, dst, d.u[idx]);
        return;
    }
    d.f[idx] = 5.0;
    setPassiveMark(g, src, dst, 0);
    var bonus = c.effect.levelLerp(h.level, 30.0, 150.0) + 0.80 * c.st(g, src).?.ap;
    if (tu.kind.wild()) bonus = @min(bonus * 2.0, 600.0);
    g.hit(.{ .src = src, .dst = dst, .amount = bonus, .dtype = .magic, .flags = .{ .proc = true }, .style = .bolt_magic });
    if (tu.kind == .hero) c.addMs(g, src, c.effect.levelLerp(h.level, 0.50, 0.80), c.effect.levelLerp(h.level, 2.0, 3.0), false);
}
pub fn onAbilityCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8) void {
    const d = c.dyn(h);
    const p = c.posOf(g, e);
    if (slot == 1) {
        c.summon.killOldest(g, e, K.tag, 0);
        const face = if (c.pos(g, e)) |ps| ps.face else 0;
        const fwd = c.Vec2.fromAngle(face);
        const clone = c.summon.spawn(g, .{ .owner = e, .team = c.teamOf(g, e), .kind = .clone, .p = c.kits.clampPos(g, e, p.sub(fwd.mul(42.0)).add(c.Vec2.init(-fwd.y, fwd.x).mul(36.0))), .hp = 1000, .ad = 0, .armor = 0, .mr = 0, .ms = 0, .range = 0, .attack_speed = 0.01, .radius = 40, .ttl = 1.9, .leash = 0, .untargetable = true, .tag = K.tag });
        if (c.pos(g, clone)) |cp| cp.face = face;
        return;
    }
    if (slot != 3) return;
    ensureRingInit(d, p);
    g.fx(c.kits.clampPos(g, e, g.nav.snap(ghostDest(d))), .{ .kind = .telegraph_ring, .dur = c.abilityOf(h, 3).windup, .radius = K.r_r, .inner = 0, .team = c.teamOf(g, e), .color = c.style.vfx_pal.ice });
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const p = c.posOf(ctx.g, ctx.e);
    const a = ctx.spell.def;
    if (ctx.slot == 0) {
        if (d.u[4] == 2) {
            var q = ctx.g.w.query(&.{ .proj, .pos });
            while (q.next()) |r| if (r.get(.proj).src.eql(ctx.e) and r.get(.proj).mode == .boomerang_back and r.get(.proj).speed <= 0) snapBackQProj(r.get(.proj), d.f[5]);
            clearQState(ctx.g, ctx.e, d);
        }
        const r = ctx.spell.rank;
        const ret_dmg = 40.0 + 25.0 * @as(f32, @floatFromInt(r -| 1)) + 0.60 * ctx.stats.ap;
        d.u[4] = 1;
        d.u[5] = r;
        d.f[5] = ret_dmg;
        _ = c.spawnBoomerang(ctx.g, ctx.e, ctx.cursor, a, ctx.dmg, .{ .speed = K.q_spd, .return_dmg = ret_dmg, .dtype = .magic, .return_dtype = .magic });
    } else if (ctx.slot == 1) {
        const to = ctx.cursor.sub(p);
        const dir = to.norm();
        const target_p = c.kits.clampPos(ctx.g, ctx.e, p.add(dir.mul(@min(to.len(), a.range))));
        d.pt[0] = target_p;
        d.f[6] = K.w_delay;
        d.u[6] = ctx.spell.rank;
        d.u[7] &= ~@as(u8, 0x50);
        if (c.summon.findOwned(ctx.g, ctx.e, K.tag)) |clone_e| {
            const gp = c.kits.clampPos(ctx.g, ctx.e, ctx.g.nav.snap(p.sub(dir.mul(45.0)).add(c.Vec2.init(-dir.y, dir.x).mul(36.0))));
            if (c.pos(ctx.g, clone_e)) |cp| {
                cp.p = gp;
                cp.prev = gp;
                cp.face = c.dirTo(gp, target_p).angle();
            }
        }
        ctx.g.fx(target_p, .{ .kind = .telegraph_ring, .dur = K.w_delay, .radius = K.w_r, .inner = 0, .team = c.teamOf(ctx.g, ctx.e), .color = c.style.ui.sprout });
        ctx.g.fields.clearSlot(ctx.g, ctx.e, 1);
        _ = c.spawnZone(ctx.g, ctx.e, target_p, K.w_r, K.w_delay, .{ .slot = 1, .charge_dur = K.w_ign });
    } else if (ctx.slot == 2) {
        _ = c.dashUnit(ctx.g, ctx.e, .{ .cursor = ctx.cursor, .range = 325, .speed = 1150, .wall_mode = .cross_if_landable });
        d.f[7] = 3.0;
        if (c.atk(ctx.g, ctx.e)) |at| at.cd = 0;
    } else if (ctx.slot == 3) {
        ensureRingInit(d, p);
        const dest = c.kits.clampPos(ctx.g, ctx.e, ctx.g.nav.snap(ghostDest(d)));
        const pos = c.pos(ctx.g, ctx.e).?;
        const origin = pos.p;
        stopAt(ctx.g, ctx.e, pos, dest);
        if (origin.dist(dest) > 25.0) ctx.g.emit(.{ .area = .{ .p = origin, .dir = c.dirTo(origin, dest).angle(), .radius = origin.dist(dest), .a = a, .src = ctx.e, .variant = 1 } });
        const base_heal = 100.0 + 50.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + 0.60 * ctx.stats.ap;
        const hp_max = if (c.hp(ctx.g, ctx.e)) |hp| hp.max else 1000.0;
        _ = c.healUnit(ctx.g, ctx.e, ctx.e, base_heal * (1.0 + 3.0 * @min(1.0, d.recast.full_cd / @max(1.0, hp_max))));
        _ = c.burstHit(ctx.g, ctx.e, dest, K.r_r, a, ctx.dmg, .{});
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    if (ctx.slot == 3) {
        const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
        const ghost_hit = ctx.tp.dist(ghostDest(c.dynConst(ctx.h))) <= K.r_r * 0.9;
        return if (my_hp.hp < my_hp.max * 0.45 or (ghost_hit and ctx.ehp.hp < ctx.ehp.max * 0.75)) ctx.cast(ctx.p) else false;
    }
    return c.standardAiCombo(ctx);
}

fn chkEkko(g: *c.Game, me: c.Entity, tag: f32) bool {
    if (tag < 0) {
        var pq = g.w.query(&.{.proj});
        while (pq.next()) |pr| if (pr.get(.proj).src.eql(me) and pr.get(.proj).vfx_slot == 1 and pr.get(.proj).arc_h > 0) return true;
    } else if (tag < 10) {
        for (g.fields.list) |f| if (f.kind == .ground_zone and f.owner.eql(me) and f.slot == @as(u8, @intFromFloat(tag)) and f.left > 0) return true;
    } else {
        var fq = g.w.query(&.{.fx});
        while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == tag) return true;
    }
    return false;
}
test "ekko kit mechanics: passive resonance, Q boomerang field, W stun/shield, E blink, R rewind" {
    var r = try c.Rig.init(.ekko);
    defer r.deinit();
    r.maxFoe();
    const spot = r.myPos();
    r.foeAt(spot.x + 400, spot.y);
    const foe_hp = c.hp(r.g, r.foe).?;
    var hp0 = foe_hp.hp;
    r.cast(0, r.foePos());
    r.run(0.10);
    try c.std.testing.expect(r.hasFx(.telegraph_rect));
    r.run(0.90);
    try c.std.testing.expect(foe_hp.hp < hp0);
    hp0 = foe_hp.hp;
    r.g.teleport(r.foe, spot.add(.{ .x = 1000, .y = 0 }));
    r.run(0.3);
    try c.std.testing.expect(r.hasBuff(r.foe, .slow) and chkEkko(r.g, r.me, 0));
    r.run(1.8);
    try c.std.testing.expect(foe_hp.hp < hp0);
    r.foeAt(spot.x + 550, spot.y);
    hp0 = foe_hp.hp;
    r.cast(2, spot.add(.{ .x = 300, .y = 0 }));
    r.run(0.4);
    r.attack(r.foe);
    r.run(0.6);
    try c.std.testing.expect(foe_hp.hp < hp0 and r.hasBuff(r.me, .ms));
    const anchor = r.myPos();
    r.g.teleport(r.foe, anchor.add(.{ .x = 120, .y = 0 }));
    r.cast(1, anchor);
    r.run(0.5);
    try c.std.testing.expect(c.summon.countOwned(r.g, r.me, K.tag) == 1 and chkEkko(r.g, r.me, K.w_r) and chkEkko(r.g, r.me, 1));
    r.run(0.5);
    try c.std.testing.expect(chkEkko(r.g, r.me, -1));
    r.run(2.5);
    try c.std.testing.expect(r.hasBuff(r.me, .shield) and r.hasBuff(r.foe, .stun));
    const rew = r.myPos();
    r.run(0.5);
    const dyn = &c.hero(r.g, r.me).?.kit.dyn;
    try c.std.testing.expect(dyn.pt[1].x != 0 or dyn.pt[1].y != 0);
    r.g.teleport(r.foe, rew.add(.{ .x = 80, .y = 0 }));
    r.g.teleport(r.me, rew.add(.{ .x = 900, .y = 0 }));
    const php = c.hp(r.g, r.me).?;
    r.g.hit(.{ .src = r.foe, .dst = r.me, .amount = 600, .dtype = .magic, .flags = .{ .ability = true } });
    r.tick();
    const hp_hurt = php.hp;
    hp0 = foe_hp.hp;
    r.cast(3, rew);
    r.run(0.10);
    try c.std.testing.expect(chkEkko(r.g, r.me, K.r_r));
    r.run(0.35);
    try c.std.testing.expect(r.myPos().dist(rew) < 120 and php.hp > hp_hurt and foe_hp.hp < hp0 and dyn.pt[1].x == 0 and dyn.pt[1].y == 0);
}
