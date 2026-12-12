const c = @import("common.zig");

const K = .{ .dirty = @as(f32, 9101.0), .scoundrel = @as(f32, 9102.0) };

pub const def: c.data.HeroDef = .{
    .name = "阿克尚",
    .title = "影哨",
    .role = "射手 / 刺客",
    .lore = "带着对危险的一抹挑衅，阿克尚以潇洒的魅力、正义的复仇和标志性的不羁对抗邪恶。",
    .passive = .{ "恩怨相报", "基础攻击会连击第二枪造成50%AD伤害（对小兵100%）；取消第二枪可获得移速。每3次命中造成额外魔法伤害并获得护盾。" },
    .base = .{ .hp = 630, .mp = 350, .hp_regen = 3.75, .mp_regen = 8.2, .ad = 52, .armor = 26, .mr = 30, .attack_speed = 0.638, .ms = 330, .range = 500 },
    .per = .{ .hp = 107, .mp = 40, .hp_regen = 0.65, .mp_regen = 0.7, .ad = 3.0, .armor = 4.7, .mr = 1.3, .as_pct = 0.04 },
    .projectile_speed = 2400,
    .abilities = .{
        .{ .name = "去而复返", .desc = "掷出回旋镖造成物理伤害并显形敌人，每命中一个敌人会延长飞行距离。", .kind = .special, .style = .bolt_phys, .cd = 9, .cd_per = 1, .mana = 60, .dmg = 45, .dmg_per = 30, .dtype = .physical, .range = 850, .radius = 75, .speed = 1500, .pierce = true, .windup = 0.25, .recover = 0.15 },
        .{ .name = "焦点防御", .desc = "被动：击杀友军的敌人会成为恶人，击杀恶人可复活死去友军。主动：靠近地形或草丛时进行伪装，并获得朝向恶人的移速。", .kind = .special, .style = .buff_haste, .cd = 18, .cd_per = 4, .mana = 40, .range = 2500, .windup = 0, .recover = 0 },
        .{ .name = "英雄登场", .desc = "钩住地形并在弧形轨迹上荡跃，同时向最近的被标记敌人倾泻物理射击。参与击杀英雄可重置冷却时间。", .kind = .special, .style = .dash_strike, .cd = 18, .cd_per = 1.5, .mana = 70, .dmg = 8, .dmg_per = 8, .ad = 0.25, .dtype = .physical, .range = 800, .radius = 650, .windup = 0.1, .recover = 0.1 },
        .{ .name = "恩怨相决", .desc = "引导2.5秒锁敌并射出5-7发子弹造成基于已损失生命值的物理伤害，会被第一个单位或建筑阻挡。", .kind = .special, .style = .ult_burst, .cd = 100, .cd_per = 15, .mana = 100, .dmg = 25, .dmg_per = 10, .ad = 0.15, .dtype = .physical, .range = 2500, .radius = 35, .windup = 0.15, .recover = 0.1 },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .berserkers, .eclipse, .infinity_edge, .botrk, .bastionbreaker },
};

fn bonusAd(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return @max(0.0, st.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level - 1))));
}
fn markBuf(b: *c.comp.Buffs, src: c.Entity, tag: f32) ?*c.comp.Buff {
    for (&b.list) |*x| if (x.kind == .stats and x.dur == tag and x.src.eql(src) and x.time > 0) return x;
    return null;
}
fn markSet(b: *c.comp.Buffs, src: c.Entity, tag: f32, val: f32, dur: f32) void {
    const cur = markBuf(b, src, tag);
    if (dur <= 0) {
        if (cur) |x| {
            x.* = .{};
            b.settle();
        }
    } else if (cur) |x| {
        x.value = val;
        x.time = dur;
    } else b.add(.{ .kind = .stats, .value = val, .time = dur, .dur = tag, .src = src });
}
fn clearDoubleShot(d: *c.kits.DynState) void {
    d.u[0] = 0;
    d.f[0] = 0;
    d.ent[0] = .none;
}
fn clearCamo(u: *c.comp.Unit, d: *c.kits.DynState) void {
    d.f[3] = 0;
    u.stealth = .none;
}
fn setAllyKillerSlot(perm_u: *u16, ally_idx: usize, val: u8) void {
    const shift: u4 = @intCast(ally_idx * 3);
    perm_u.* = (perm_u.* & ~(@as(u16, 0x7) << shift)) | (@as(u16, val & 0x7) << shift);
}
fn findKillerOfSlainAlly(g: *const c.Game, ally: c.Entity, team: u8) ?u8 {
    var i: usize = g.events.items.len;
    while (i > 0) {
        i -= 1;
        const ev = g.events.items[i];
        if (ev == .kill and ev.kill.victim.eql(ally)) {
            if (c.unit(g, ev.kill.killer)) |ku| if (ku.team == 1 - team and ku.kind == .hero) {
                if (c.hero(g, ev.kill.killer)) |kh| return kh.slot;
            };
            break;
        }
    }
    const killer = if (c.hp(g, ally)) |hp| hp.last_src else return null;
    const ku = c.unit(g, killer) orelse return null;
    return if (ku.team == 1 - team and ku.kind == .hero) if (c.hero(g, killer)) |kh| kh.slot else null else null;
}
fn scanSlainAllies(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const team = c.teamOf(g, e);
    for (g.heroes[team], 0..) |ally, i| {
        if (ally.eql(e) or g.hollow(ally)) continue;
        const au = c.unit(g, ally) orelse continue;
        const prev: u8 = @intCast((h.kit.dyn.perm_u >> @intCast(i * 3)) & 0x7);
        if (au.alive and prev != 0) setAllyKillerSlot(&h.kit.dyn.perm_u, i, 0) else if (!au.alive and prev == 0) {
            if (findKillerOfSlainAlly(g, ally, team)) |kslot| {
                setAllyKillerSlot(&h.kit.dyn.perm_u, i, kslot + 1);
                const killer_e = g.heroes[1 - team][kslot];
                if (g.aliveUnit(killer_e) != null) if (c.buf(g, killer_e)) |kb| markSet(kb, e, K.scoundrel, 10.0, 60.0);
            } else setAllyKillerSlot(&h.kit.dyn.perm_u, i, 6);
        }
    }
}
fn hasScoundrelInRange(g: *c.Game, e: c.Entity, my_team: u8, p: c.Vec2, max_dist: f32) bool {
    for (g.heroes[1 - my_team]) |fe| {
        if (g.aliveUnit(fe) == null) continue;
        const fb = c.buf(g, fe) orelse continue;
        if (markBuf(fb, e, K.scoundrel) != null and c.posOf(g, fe).dist(p) <= max_dist) return true;
    }
    return false;
}
fn findSwingAnchor(start: c.Vec2, cursor: c.Vec2, max_range: f32) c.Vec2 {
    const dir = c.dirTo(start, cursor);
    var dist: f32 = 120.0;
    while (dist <= max_range) : (dist += 25.0) {
        const pt = start.add(dir.mul(dist));
        if (c.game.map.wall(pt)) return pt;
    }
    const desired = @min(max_range, @max(220.0, start.dist(cursor)));
    const tip = start.add(dir.mul(desired));
    var r: f32 = 50.0;
    while (r <= 300.0) : (r += 50.0) for (0..8) |i| {
        const probe = tip.add(c.Vec2.fromAngle(@as(f32, @floatFromInt(i)) * (c.std.math.pi * 0.25)).mul(r));
        if (c.game.map.wall(probe) and probe.dist(start) <= max_range) return probe;
    };
    return start.add(dir.mul(desired * 0.55)).add(c.Vec2.init(-dir.y, dir.x).mul(240.0));
}
fn nearestSwingTarget(g: *c.Game, e: c.Entity, center: c.Vec2, range: f32) c.Entity {
    const team = c.teamOf(g, e);
    var best: [3]c.Entity = @splat(.none);
    var best_d: [3]f32 = @splat(c.std.math.floatMax(f32));
    var q = g.w.query(&.{ .unit, .pos, .health, .buffs });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.aimable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const d = r.get(.pos).p.dist(center) - tu.radius;
        if (d > range) continue;
        const slot: usize = if (tu.kind != .hero) 2 else if (markBuf(r.get(.buffs), e, K.dirty) != null or markBuf(r.get(.buffs), e, K.scoundrel) != null) 0 else 1;
        if (d < best_d[slot]) {
            best_d[slot] = d;
            best[slot] = r.e;
        }
    }
    for (best) |be| if (!be.isNone()) return be;
    return .none;
}
fn nearestHeroToCursor(g: *c.Game, e: c.Entity, p: c.Vec2, cursor: c.Vec2, range: f32) c.Entity {
    const team = c.teamOf(g, e);
    var best: c.Entity = .none;
    var bd: f32 = c.std.math.floatMax(f32);
    for (g.heroes[1 - team]) |fe| {
        if (!g.aimable(fe, team) or c.kits.realmIsolated(g, e, fe)) continue;
        const fp = c.posOf(g, fe);
        if (fp.dist(p) > range) continue;
        const dc = fp.dist(cursor);
        if (dc < bd) {
            bd = dc;
            best = fe;
        }
    }
    return best;
}
fn fireComeuppanceBullet(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity, rank: u8, variant: u8) void {
    const u = g.aliveUnit(e) orelse return;
    if (g.aliveUnit(target) == null) return;
    const from = c.posOf(g, e);
    const to_raw = c.posOf(g, target);
    const dir = c.dirTo(from, to_raw);
    const to = from.add(dir.mul(@min(2500.0, from.dist(to_raw) + 120.0)));
    const a = c.abilityOf(h, 3);
    var hit_e: c.Entity = .none;
    var best_proj: f32 = c.std.math.floatMax(f32);
    var hit_pos = to;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (!tu.alive or tu.team == u.team or (!tu.kind.structure() and !g.targetable(r.e, u.team)) or c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        if (c.Vec2.segDist(tp, from, to) > 35.0 + tu.radius) continue;
        const proj_d = tp.sub(from).dot(dir);
        if (proj_d >= -tu.radius and proj_d < best_proj) {
            best_proj = proj_d;
            hit_e = r.e;
            hit_pos = tp;
        }
    }
    const muzzle = from.add(dir.mul(u.radius));
    g.emit(.{ .area = .{ .p = muzzle, .dir = dir.angle(), .radius = 120, .a = a, .src = e, .variant = variant } });
    if (!hit_e.isNone() and g.targetable(hit_e, u.team)) {
        const ehp = c.hp(g, hit_e) orelse return;
        _ = c.spawnHoming(g, e, hit_e, a, (c.manaLinear(rank, 25.0, 10.0) + 0.15 * c.st(g, e).?.ad) * (1.0 + 3.0 * c.std.math.clamp((ehp.max - ehp.hp) / @max(1.0, ehp.max), 0.0, 1.0)), .{ .start = muzzle, .speed = 4000, .dtype = .physical });
    } else _ = c.spawnLinear(g, e, to, a, 0, .{ .start = muzzle, .dir = dir, .speed = 4000, .range = @max(60.0, from.dist(hit_pos) - u.radius), .width = 35, .no_collide = true, .dtype = .physical, .size = 24 });
}
fn endSwing(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    d.u[2] = 0;
    d.f[7] = 0;
    if (d.u[0] == 0) d.ent[0] = .none;
    if (!d.ent[3].isNone() and g.w.get(d.ent[3], .proj) != null) g.w.kill(d.ent[3]);
    d.ent[3] = .none;
    g.fields.clearSlot(g, e, 2);
    const ps = c.pos(g, e) orelse return;
    if (!g.nav.walkable(ps.p)) ps.p = c.kits.clampPos(g, e, g.nav.snap(ps.p));
}
fn fireComeuppanceVolley(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity, charge_frac: f32) void {
    if (g.aliveUnit(target) == null) return;
    const d = c.dyn(h);
    const rank = @max(@as(u8, 1), h.rank[3]);
    d.u[4..6].* = .{ @max(@as(u8, 1), @as(u8, @intFromFloat(@round(@as(f32, @floatFromInt(4 + rank)) * charge_frac)))), rank };
    d.ent[2] = target;
    fireComeuppanceBullet(g, e, h, target, rank, 1);
    d.u[4] -|= 1;
    d.f[10] = 0.08;
}
fn tickSwing(g: *c.Game, e: c.Entity, h: *c.comp.Hero, ps: *c.comp.Position, st: c.data.Stats, m: *c.comp.Mover) void {
    const d = c.dyn(h);
    const u = c.unit(g, e).?;
    if (c.effect.blocksDash(c.buf(g, e).?) or (d.u[2] == 1 and d.f[7] <= 0)) return endSwing(g, e, h);
    c.movement.stop(m);
    d.f[7] -= c.dt;
    if (d.u[2] == 2) {
        if (!d.ent[3].isNone() and g.w.get(d.ent[3], .proj) != null) {
            if (d.f[7] > 0) return;
            g.w.kill(d.ent[3]);
        }
        d.ent[3] = .none;
        const anchor = d.pt[0];
        const from_anchor = ps.p.sub(anchor);
        const base_angle = from_anchor.angle();
        const radial = from_anchor.norm();
        d.f[4..10].* = .{ base_angle, c.std.math.clamp(ps.p.dist(anchor), 150.0, 780.0), if (d.pt[1].sub(ps.p).dot(c.Vec2.init(-radial.y, radial.x)) >= 0) @as(f32, 1.0) else -1.0, 1.4, 0, 0.05 };
        d.u[2] = 1;
        if (g.fields.spawnTether(e, .none, u.team, anchor, 1200.0, 1.45, 0, .physical)) |idx| {
            const f = &g.fields.list[idx];
            f.p2 = anchor;
            f.slot = 2;
            f.static_target = true;
            f.resolve_pull = false;
        }
        return g.emit(.{ .area = .{ .p = anchor, .dir = base_angle, .radius = 90, .a = c.abilityOf(h, 2), .src = e } });
    }
    d.f[8] += c.dt;
    const rad = @max(120.0, d.f[5]);
    const next_ang = d.f[4] + (((900.0 + st.ms * 0.5) / rad) * d.f[6]) * c.dt;
    const next_p = d.pt[0].add(c.Vec2.fromAngle(next_ang).mul(rad));
    if (!g.nav.walkable(next_p) and d.f[8] < 0.45) return endSwing(g, e, h);
    ps.face = next_p.sub(ps.p).angle();
    ps.p = c.kits.clampPos(g, e, next_p);
    d.f[4] = next_ang;
    const tgt = nearestSwingTarget(g, e, ps.p, 650.0);
    if (!d.channel.active and d.u[0] == 0) d.ent[0] = tgt;
    d.f[9] -= c.dt;
    if (d.f[9] <= 0) {
        d.f[9] += 0.14;
        if (!tgt.isNone()) _ = c.spawnHoming(g, e, tgt, c.abilityOf(h, 2), c.manaLinear(@max(@as(u8, 1), d.u[3]), 8.0, 8.0) + 0.25 * st.ad, .{ .start = ps.p, .speed = 2400, .dtype = .physical, .size = 18 });
    }
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    const base = c.abilityOf(h, slot).mana;
    if (slot == 0) return c.manaLinear(h.rank[0], base, 5.0);
    if (slot == 1) return if (c.dynConst(h).f[3] > 0) 0 else @max(0.0, 40.0 - 10.0 * @as(f32, @floatFromInt(h.rank[1] -| 1)));
    return base;
}
pub fn canCastDuringDash(_: *const c.comp.Hero, slot: u8) bool {
    return slot == 0 or slot == 3;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[2] > 0) s.ms += c.effect.levelLerp(h.level, 20.0, 81.47);
    if (d.f[3] > 0 and d.u[6] > 0) s.ms += c.manaLinear(d.u[6], 80.0, 10.0);
}
pub fn onAbilityCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8) void {
    const d = c.dyn(h);
    if (slot != 1 and d.f[3] > 0) if (c.unit(g, e)) |u| clearCamo(u, d);
    if (d.u[0] == 1 and (slot == 0 or slot == 2 or slot == 3)) clearDoubleShot(d);
}
pub fn modifyBasicAttack(_: *c.Game, _: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    const d = c.dyn(h);
    d.u[0] = 1;
    d.f[0] = 0.14;
    d.ent[0] = target;
    return .{};
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (!tu.alive or tu.kind.structure() or flags.proc or (!flags.basic and !flags.ability)) return;
    const d = c.dyn(h);
    if (flags.ability) if (g.w.get(d.ent[1], .proj)) |pr| if (pr.src.eql(src) and pr.ability != null and pr.ability.?.style == .bolt_phys and tu.kind == .hero) {
        if (c.unit(g, dst)) |du| du.reveal = @max(du.reveal, 2.0);
        c.addMs(g, src, 0.40, 1.0, true);
    };
    const db = c.buf(g, dst) orelse return;
    const next = (if (markBuf(db, src, K.dirty)) |x| x.value else 0.0) + 1.0;
    if (next < 3.0) return markSet(db, src, K.dirty, next, 4.0);
    markSet(db, src, K.dirty, 0, 0);
    const st = c.st(g, src).?.*;
    const proc_base: f32 = if (h.level >= 16) 150.0 else if (h.level >= 11) 80.0 else if (h.level >= 6) 40.0 else 15.0;
    g.hit(.{ .src = src, .dst = dst, .amount = proc_base + 0.60 * st.ap, .dtype = .magic, .flags = .{ .proc = true }, .style = .bolt_magic });
    if (tu.kind == .hero and d.f[1] <= 0) {
        c.shieldUnit(g, src, c.effect.levelLerp(h.level, 40.0, 317.62) + 0.35 * bonusAd(h, st), 2.0);
        d.f[1] = if (h.level >= 16) 4.0 else if (h.level >= 11) 8.0 else if (h.level >= 6) 12.0 else 16.0;
    }
}
pub fn onHeroTakedown(g: *c.Game, killer: c.Entity, victim: c.Entity) void {
    const kh = c.hero(g, killer) orelse return;
    const ku = c.unit(g, killer) orelse return;
    kh.cd[2] = 0;
    if (!ku.alive) return;
    scanSlainAllies(g, killer, kh);
    const vb = c.buf(g, victim) orelse return;
    if (markBuf(vb, killer, K.scoundrel) == null) return;
    markSet(vb, killer, K.scoundrel, 0, 0);
    const vslot = (c.hero(g, victim) orelse return).slot;
    g.giveGold(killer, 100, c.posOf(g, victim));
    const team = ku.team;
    const w_ab = c.abilityOf(kh, 1);
    var revived_any = false;
    for (g.heroes[team], 0..) |ally, i| {
        if (ally.eql(killer) or g.hollow(ally) or ((kh.kit.dyn.perm_u >> @intCast(i * 3)) & 0x7) != vslot + 1) continue;
        if (c.unit(g, ally)) |au| if (!au.alive) {
            const ah = c.hero(g, ally) orelse continue;
            const ahp = c.hp(g, ally) orelse continue;
            au.alive = true;
            ah.respawn = 0;
            ahp.hp = ahp.max;
            ah.mp = c.st(g, ally).?.mp;
            ahp.last_hit = -100;
            const spawn_pt = c.Game.spawnPoint(team, ah.slot);
            g.teleport(ally, spawn_pt);
            g.emit(.{ .area = .{ .p = spawn_pt, .dir = 0, .radius = 140, .a = w_ab, .src = killer } });
            revived_any = true;
        };
        setAllyKillerSlot(&kh.kit.dyn.perm_u, i, 0);
    }
    if (revived_any) g.emit(.{ .area = .{ .p = c.posOf(g, victim), .dir = 0, .radius = 160, .a = w_ab, .src = killer, .variant = 1 } });
}
pub fn canCast(g: *c.Game, e: c.Entity, _: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    if (slot != 3) return true;
    const p = c.posOf(g, e);
    return !nearestHeroToCursor(g, e, p, cursor orelse p, 2500.0).isNone();
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    const d = c.dyn(h);
    if (slot == 2 and (d.u[2] == 1 or d.u[2] == 2)) {
        endSwing(g, e, h);
        _ = c.dashUnit(g, e, .{ .cursor = cursor, .range = 380, .speed = 1250, .wall_mode = .cross_if_landable });
        return true;
    }
    if (slot == 3 and d.channel.active and d.channel.slot == 3) {
        const ch = d.channel;
        const elapsed = ch.dur - ch.t;
        if (elapsed < 0.4) return true;
        d.channel = .{};
        fireComeuppanceVolley(g, e, h, ch.target, c.std.math.clamp(elapsed / ch.dur, 0.2, 1.0));
        return true;
    }
    return false;
}
pub fn onChannelEnd(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2, target: c.Entity) void {
    if (slot == 3) fireComeuppanceVolley(g, e, h, target, 1.0);
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const u = c.unit(ctx.g, ctx.e).?;
    const p = c.posOf(ctx.g, ctx.e);
    switch (ctx.slot) {
        0 => {
            const dir = c.dirTo(p, ctx.cursor);
            d.ent[1] = c.spawnBoomerang(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, c.manaLinear(ctx.spell.rank, 45.0, 30.0) + 0.70 * bonusAd(ctx.h, ctx.stats), .{ .dir = dir, .start = p.add(dir.mul(u.radius)), .speed = 1500, .range = 850, .width = 75, .dtype = .physical, .size = 42 });
            d.u[1] = 0;
            d.f[11] = 0;
        },
        1 => {
            if (d.f[3] > 0) return clearCamo(u, d);
            u.reveal = 0;
            u.stealth = .camouflage;
            d.f[3] = 2.0;
            d.u[6] = ctx.spell.rank;
        },
        2 => {
            const anchor = findSwingAnchor(p, ctx.cursor, 800.0);
            const hook_dir = c.dirTo(p, anchor);
            d.pt[0..2].* = .{ anchor, ctx.cursor };
            d.f[7] = 0.45;
            d.u[2..4].* = .{ 2, ctx.spell.rank };
            if (d.u[0] == 0) d.ent[0] = .none;
            c.movement.stop(c.mov(ctx.g, ctx.e).?);
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 2);
            d.ent[3] = c.spawnLinear(ctx.g, ctx.e, anchor, ctx.spell.def, 0, .{ .start = p.add(hook_dir.mul(u.radius)), .dir = hook_dir, .speed = 2800, .range = @max(60.0, p.dist(anchor) - u.radius), .width = 30, .no_collide = true, .blockable = false, .reflectable = false, .dtype = .physical, .size = 24, .vfx_variant = 1 });
        },
        3 => {
            const tgt = nearestHeroToCursor(ctx.g, ctx.e, p, ctx.cursor, 2500.0);
            if (tgt.isNone()) return;
            clearDoubleShot(d);
            d.u[7] = 1;
            if (c.pos(ctx.g, ctx.e)) |ep| ep.face = c.dirTo(p, c.posOf(ctx.g, tgt)).angle();
            c.startChannel(ctx.h, 3, 2.5, ctx.cursor, tgt, true);
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const u = g.aliveUnit(e) orelse return;
    const ps = c.pos(g, e) orelse return;
    const st = c.st(g, e).?.*;
    const m = c.mov(g, e).?;
    const d = c.dyn(h);
    c.tickDown(&d.f[1], c.dt);
    c.tickDown(&d.f[2], c.dt);
    scanSlainAllies(g, e, h);
    if (d.u[0] == 1) {
        if (c.ord(g, e).?.kind == .move) {
            clearDoubleShot(d);
            d.f[2] = 1.0;
        } else {
            d.f[0] -= c.dt;
            if (d.f[0] <= 0) {
                const tgt = d.ent[0];
                d.u[0] = 0;
                d.ent[0] = .none;
                const b = c.buf(g, e).?;
                if (!c.effect.blocksAttack(b) and !b.has(.blind) and g.aimable(tgt, u.team)) {
                    const tu = c.unit(g, tgt).?;
                    if (c.posOf(g, tgt).dist(ps.p) <= st.range + u.radius + tu.radius + 160.0) _ = c.spawnHoming(g, e, tgt, null, st.ad * (if (tu.kind == .melee or tu.kind == .ranged or tu.kind == .siege) @as(f32, 1.0) else 0.5), .{ .start = ps.p, .speed = 2400, .dtype = .physical, .flags = .{ .basic = true }, .color = c.data.hero(h.kind).color, .size = 18 });
                }
            }
        }
    }
    if (!d.ent[1].isNone()) {
        if (g.w.get(d.ent[1], .proj)) |pr| {
            if (pr.mode == .boomerang_out and pr.src.eql(e) and pr.nhits > d.u[1]) {
                const ext = 500.0 * @as(f32, @floatFromInt(pr.nhits - d.u[1]));
                pr.left += ext;
                pr.max_range += ext;
                d.u[1] = pr.nhits;
            } else if (pr.mode == .boomerang_back and pr.src.eql(e) and d.f[11] == 0) {
                d.f[11] = 1;
                if (c.pos(g, d.ent[1])) |qp| g.emit(.{ .area = .{ .p = qp.p, .dir = qp.face, .radius = 90, .a = c.abilityOf(h, 0), .src = e, .variant = 1 } });
            }
        } else {
            d.ent[1] = .none;
            d.u[1] = 0;
            d.f[11] = 0;
        }
    }
    if (d.f[3] > 0) {
        if (u.reveal > 0 or u.stealth != .camouflage) clearCamo(u, d) else {
            var near = u.brush > 0;
            for (0..8) |i| near = near or c.game.map.wall(ps.p.add(c.Vec2.fromAngle(@as(f32, @floatFromInt(i)) * (c.std.math.pi * 0.25)).mul(175.0)));
            if (near) d.f[3] = 2.0 else if (c.tickWindow(&d.f[3])) u.stealth = .none;
            if (hasScoundrelInRange(g, e, u.team, ps.p, 3500.0)) h.mp = @min(st.mp, h.mp + @max(0.0, st.mp - h.mp) * 0.12 * c.dt);
        }
    }
    if (d.u[2] > 0) tickSwing(g, e, h, ps, st, m);
    if (d.channel.active and d.channel.slot == 3) {
        const ch = d.channel;
        if (!m.moving and g.aliveUnit(ch.target) != null) ps.face = c.dirTo(ps.p, c.posOf(g, ch.target)).angle();
        d.u[7] = @max(@as(u8, 1), @as(u8, @intFromFloat(@ceil(@as(f32, @floatFromInt(4 + @max(@as(u8, 1), h.rank[3]))) * c.std.math.clamp(@max(0.0, ch.dur - ch.t) / @max(ch.dur, 0.01), 0.15, 1.0)))));
    } else d.u[7] = d.u[4];
    if (d.u[4] > 0) {
        d.f[10] -= c.dt;
        if (d.f[10] <= 0) {
            d.f[10] += 0.08;
            fireComeuppanceBullet(g, e, h, d.ent[2], d.u[5], 0);
            d.u[4] -|= 1;
        }
    }
}

fn rigAkshan(fx: f32) !c.Rig {
    var r = try c.Rig.init(.akshan);
    r.maxFoe();
    r.foeAt(fx, 7000);
    return r;
}
test "akshan Q extends range on hit and passive 3-stack procs magic damage + shield" {
    var r = try rigAkshan(6700);
    defer r.deinit();
    const hp0 = r.foeHp(r.foe);
    r.cast(0, .{ .x = 6700, .y = 7000 });
    r.run(0.6);
    try c.std.testing.expect(r.foeHp(r.foe) < hp0);
    r.attack(r.foe);
    r.run(1.0);
    try c.std.testing.expect(c.hp(r.g, r.me).?.shield > 0 or c.dynConst(c.hero(r.g, r.me).?).f[1] > 0);
}
test "akshan E swing deals damage and resets on takedown; W marks scoundrel and revives ally" {
    var r = try rigAkshan(6700);
    defer r.deinit();
    const t = c.std.testing;
    r.g.teleport(r.ally, .{ .x = 6550, .y = 7000 });
    c.hp(r.g, r.ally).?.hp = 1;
    r.g.hit(.{ .src = r.foe, .dst = r.ally, .amount = 500, .dtype = .true_damage });
    r.tick();
    try t.expect(!c.unit(r.g, r.ally).?.alive);
    r.cast(2, .{ .x = 6700, .y = 7000 });
    r.run(0.6);
    var has_tether = false;
    for (r.g.fields.list) |f| has_tether = has_tether or (f.kind == .tether and f.owner.eql(r.me) and f.slot == 2 and f.static_target and !f.resolve_pull);
    try t.expect(c.hero(r.g, r.me).?.cd[2] > 0 and has_tether);
    r.g.events.clearRetainingCapacity();
    c.hp(r.g, r.foe).?.hp = 1;
    r.g.hit(.{ .src = r.me, .dst = r.foe, .amount = 500, .dtype = .true_damage });
    r.tick();
    var w_areas: usize = 0;
    for (r.g.events.items) |ev| w_areas += @intFromBool(ev == .area and c.std.mem.eql(u8, ev.area.a.name, def.abilities[1].name));
    try t.expect(c.hero(r.g, r.me).?.cd[2] == 0 and c.unit(r.g, r.ally).?.alive and w_areas >= 2);
}
test "akshan R channels and fires executing bullets" {
    var r = try rigAkshan(7600);
    defer r.deinit();
    const t = c.std.testing;
    const ehp = c.hp(r.g, r.foe).?;
    ehp.hp = ehp.max * 0.4;
    r.g.events.clearRetainingCapacity();
    r.cast(3, .{ .x = 7600, .y = 7000 });
    r.run(1.5);
    try t.expect(c.dynConst(c.hero(r.g, r.me).?).u[7] >= 3);
    r.run(2.2);
    var r_areas: usize = 0;
    for (r.g.events.items) |ev| r_areas += @intFromBool(ev == .area and c.std.mem.eql(u8, ev.area.a.name, def.abilities[3].name));
    try t.expect(ehp.hp < ehp.max * 0.4 and c.dynConst(c.hero(r.g, r.me).?).u[7] == 0 and r_areas >= 5);
}
